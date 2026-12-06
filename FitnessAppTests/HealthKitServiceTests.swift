import Foundation
import SwiftData
import XCTest
@testable import FitnessApp

private final class SpyHealthSnapshotDataSource: HealthSnapshotDataSource, @unchecked Sendable {
    var available = true
    var rawMetrics = HealthRawDayMetrics()
    private(set) var authCallCount = 0
    private(set) var fetchCallCount = 0
    private(set) var lastStartDate: Date?
    private(set) var lastEndDateExclusive: Date?

    func isHealthDataAvailable() -> Bool { available }

    func requestReadAuthorization() async throws {
        authCallCount += 1
    }

    func fetchRawMetrics(
        startDate: Date,
        endDateExclusive: Date,
        timeZone: TimeZone
    ) async throws -> HealthRawDayMetrics {
        fetchCallCount += 1
        lastStartDate = startDate
        lastEndDateExclusive = endDateExclusive
        return rawMetrics
    }
}

@MainActor
final class HealthKitServiceTests: XCTestCase {
    func testSavingTestWorkoutsNeverCreatesExternalHealthRecords() async throws {
        let modes: [(arguments: [String], environment: [String: String])] = [
            (["FitnessApp", "--ui-testing"], [:]),
            (["FitnessApp", "--ui-testing", "--ui-testing-persistent"], [:]),
            (["FitnessApp", "--ui-testing-persistent"], [:]),
            (["FitnessApp"], ["XCTestConfigurationFilePath": "/test-only/configuration"]),
            (["FitnessApp", "--ui-testing-persistent"], ["XCTestConfigurationFilePath": "/test-only/configuration"])
        ]
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var externalRecords: [(Date, Date)] = []
        for mode in modes {
            let service = HealthKitService(
                arguments: mode.arguments,
                environment: mode.environment,
                healthDataAvailable: { true },
                workoutWriter: { externalRecords.append(($0, $1)) }
            )
            try await service.saveWorkout(start: start, end: start.addingTimeInterval(300))
        }
        XCTAssertTrue(externalRecords.isEmpty, "测试训练不得进入真实健康写入边界")
    }

    func testNormalWorkoutPreservesItsOriginalStartAndEndAtHealthBoundary() async throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start.addingTimeInterval(334.28)
        var externalRecords: [(Date, Date)] = []
        let service = HealthKitService(
            arguments: ["FitnessApp"], environment: [:], healthDataAvailable: { true },
            workoutWriter: { externalRecords.append(($0, $1)) }
        )

        try await service.saveWorkout(start: start, end: end)

        XCTAssertEqual(externalRecords.count, 1)
        let record = try XCTUnwrap(externalRecords.first)
        XCTAssertEqual(record.0, start)
        XCTAssertEqual(record.1, end)
    }

    func testUnavailableHealthOrInvalidDurationCreatesNoExternalRecord() async throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let requests: [(available: Bool, end: Date)] = [
            (false, start.addingTimeInterval(300)),
            (true, start),
            (true, start.addingTimeInterval(-1))
        ]
        var externalRecords: [(Date, Date)] = []
        for request in requests {
            let service = HealthKitService(
                arguments: ["FitnessApp"], environment: [:],
                healthDataAvailable: { request.available },
                workoutWriter: { externalRecords.append(($0, $1)) }
            )
            try await service.saveWorkout(start: start, end: request.end)
        }
        XCTAssertTrue(externalRecords.isEmpty)
    }

    func testHealthSnapshotServiceNeverTouchesDataSourceInTestModes() async throws {
        let modes: [(arguments: [String], environment: [String: String])] = [
            (["FitnessApp", "--ui-testing"], [:]),
            (["FitnessApp", "--ui-testing-persistent"], [:]),
            (["FitnessApp"], ["XCTestConfigurationFilePath": "/test-only/configuration"]),
            (["FitnessApp", "--ui-testing"], ["XCTestConfigurationFilePath": "/test-only/configuration"])
        ]
        for mode in modes {
            let spy = SpyHealthSnapshotDataSource()
            let suiteName = "HealthSnapshotIsolation.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
            defer { defaults.removePersistentDomain(forName: suiteName) }
            defaults.set(true, forKey: HealthSnapshotExportService.enabledKey)

            let service = HealthSnapshotExportService(
                dataSource: spy,
                arguments: mode.arguments,
                environment: mode.environment,
                defaults: defaults
            )
            XCTAssertFalse(service.isAvailable)
            do {
                try await service.requestReadOnlyAuthorization()
                XCTFail("测试模式下不应允许请求真实健康读取授权")
            } catch let error as HealthSnapshotError {
                XCTAssertEqual(error, .blockedInTestMode)
            }
            do {
                _ = try await service.exportSnapshot(startLocalDay: "2026-12-04", endLocalDay: "2026-12-06")
                XCTFail("测试模式下不应允许读取真实健康快照")
            } catch let error as HealthSnapshotError {
                XCTAssertEqual(error, .blockedInTestMode)
            }
            let cached = try await service.refreshRollingCache(days: 7, force: true)
            XCTAssertNil(cached)
            XCTAssertEqual(spy.authCallCount, 0)
            XCTAssertEqual(spy.fetchCallCount, 0)
        }
    }

    func testHealthSnapshotAggregatorMergesOverlappingSleepAndExcludesNonAsleepSegments() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        func makeDate(_ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)))
        }

        let segments = [
            // In-bed before sleep -> excluded
            HealthSleepSegment(startDate: try makeDate(3, 22, 30), endDate: try makeDate(3, 23, 0), isAsleep: false),
            // Overnight core sleep crossing midnight: 23:00 -> 03:00 (240 min, wakes 12/04)
            HealthSleepSegment(startDate: try makeDate(3, 23, 0), endDate: try makeDate(4, 3, 0), isAsleep: true),
            // Overlapping unspecified phone segment: 01:00 -> 04:00 -> union 23:00..04:00 (300 min, no double-count!)
            HealthSleepSegment(startDate: try makeDate(4, 1, 0), endDate: try makeDate(4, 4, 0), isAsleep: true),
            // Brief awake gap: 04:00 -> 04:30 -> excluded
            HealthSleepSegment(startDate: try makeDate(4, 4, 0), endDate: try makeDate(4, 4, 30), isAsleep: false),
            // Second sleep block: 04:30 -> 07:00 (150 min) -> total 450 min on 2026-12-04
            HealthSleepSegment(startDate: try makeDate(4, 4, 30), endDate: try makeDate(4, 7, 0), isAsleep: true)
        ]

        let totals = HealthSnapshotAggregator.asleepMinutesByWakeDay(
            segments,
            allowedDays: ["2026-12-03", "2026-12-04"],
            calendar: calendar
        )
        XCTAssertNil(totals["2026-12-03"])
        XCTAssertEqual(totals["2026-12-04"] ?? -1, 450.0, accuracy: 0.01)
    }

    func testHealthSnapshotExportServiceAggregatesDaysFiltersWorkoutsAndValidatesRanges() async throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let spy = SpyHealthSnapshotDataSource()
        let walkID = UUID()
        let earlierCycleID = UUID()
        let outOfRangeID = UUID()
        let t0 = Date(timeIntervalSince1970: 1_796_360_000)

        spy.rawMetrics = HealthRawDayMetrics(
            stepsByDay: ["2026-12-04": 14_823.4],
            distanceMetersByDay: ["2026-12-04": 10_412.66],
            activeEnergyKcalByDay: ["2026-12-04": 542.34],
            exerciseMinutesByDay: ["2026-12-04": 68.25],
            restingHeartRateByDay: ["2026-12-04": 58.14],
            hrvSdnnMsByDay: ["2026-12-04": 46.78],
            bodyMassKgByDay: ["2026-12-04": 74.256],
            bodyFatPercentByDay: ["2026-12-04": 18.444],
            sleepSegments: [],
            workouts: [
                HealthWorkoutSnapshot(
                    id: walkID, localDay: "2026-12-04", activityType: "walking", activityTypeRaw: 52,
                    isIndoor: false, startDate: t0.addingTimeInterval(3600), endDate: t0.addingTimeInterval(7200),
                    durationSeconds: 3600, distanceMeters: 5200.5, activeEnergyKcal: 260.0,
                    averageHeartRateBpm: 108.5, maxHeartRateBpm: 126.0, sourceName: "Apple Watch",
                    sourceProductType: "Watch7,5", wasUserEntered: false
                ),
                HealthWorkoutSnapshot(
                    id: earlierCycleID, localDay: "2026-12-03", activityType: "cycling", activityTypeRaw: 13,
                    isIndoor: true, startDate: t0, endDate: t0.addingTimeInterval(1800),
                    durationSeconds: 1800, distanceMeters: nil, activeEnergyKcal: 210.0,
                    averageHeartRateBpm: 132.0, maxHeartRateBpm: 145.0, sourceName: "Apple Watch",
                    sourceProductType: "Watch7,5", wasUserEntered: false
                ),
                HealthWorkoutSnapshot(
                    id: outOfRangeID, localDay: "2026-12-01", activityType: "walking", activityTypeRaw: 52,
                    isIndoor: false, startDate: t0.addingTimeInterval(-86400), endDate: t0.addingTimeInterval(-84000),
                    durationSeconds: 2400, distanceMeters: 2000, activeEnergyKcal: nil,
                    averageHeartRateBpm: nil, maxHeartRateBpm: nil, sourceName: "iPhone",
                    sourceProductType: "iPhone18,3", wasUserEntered: false
                )
            ],
            notes: []
        )

        let service = HealthSnapshotExportService(
            dataSource: spy,
            arguments: ["FitnessApp"],
            environment: [:],
            nowProvider: { t0 }
        )

        let package = try await service.exportSnapshot(startLocalDay: "2026-12-03", endLocalDay: "2026-12-05", timeZone: zone)
        XCTAssertEqual(package.schemaVersion, 1)
        XCTAssertEqual(package.timeZoneIdentifier, "Asia/Shanghai")
        XCTAssertEqual(package.dailySummaries.map(\.localDay), ["2026-12-03", "2026-12-04", "2026-12-05"])
        let dec4 = package.dailySummaries[1]
        XCTAssertEqual(dec4.steps, 14_823)
        XCTAssertEqual(dec4.walkingRunningDistanceMeters, 10_412.7)
        XCTAssertEqual(dec4.bodyMassKg, 74.26)
        XCTAssertEqual(dec4.bodyFatPercent, 18.44)
        XCTAssertNil(package.dailySummaries[0].steps)
        XCTAssertEqual(package.workouts.map(\.id), [earlierCycleID, walkID])

        for bad in [("2026-12-06", "2026-12-04"), ("2026-02-30", "2026-03-01"), ("2026-01-01", "2026-04-05")] {
            do {
                _ = try await service.exportSnapshot(startLocalDay: bad.0, endLocalDay: bad.1, timeZone: zone)
                XCTFail("应拒绝无效日期范围 \(bad)")
            } catch let error as HealthSnapshotError {
                XCTAssertEqual(error, .invalidDateRange)
            }
        }
    }

    func testHealthSnapshotRollingCacheWritesFileAndRespectsThrottle() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("health-cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let suiteName = "HealthCacheTest.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let spy = SpyHealthSnapshotDataSource()
        var currentNow = Date(timeIntervalSince1970: 1_796_550_000)
        let service = HealthSnapshotExportService(
            dataSource: spy,
            arguments: ["FitnessApp"],
            environment: [:],
            defaults: defaults,
            documentsDirectoryProvider: { tempDir },
            nowProvider: { currentNow }
        )

        // Disabled by default -> skipped
        let disabledResult = try await service.refreshRollingCache(days: 7)
        XCTAssertNil(disabledResult)
        XCTAssertEqual(spy.fetchCallCount, 0)

        try await service.requestReadOnlyAuthorization()
        XCTAssertEqual(spy.authCallCount, 1)

        let first = try await service.refreshRollingCache(days: 7)
        XCTAssertEqual(first?.dailySummaries.count, 7)
        XCTAssertEqual(spy.fetchCallCount, 1)
        let cacheFile = tempDir.appendingPathComponent(HealthSnapshotExportService.cacheRelativePath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: cacheFile.path))

        // Within 10-minute throttle window -> returns nil without refetching
        currentNow = currentNow.addingTimeInterval(120)
        let throttledResult = try await service.refreshRollingCache(days: 7)
        XCTAssertNil(throttledResult)
        XCTAssertEqual(spy.fetchCallCount, 1)

        // Force bypasses throttle
        let forcedResult = try await service.refreshRollingCache(days: 7, force: true)
        XCTAssertNotNil(forcedResult)
        XCTAssertEqual(spy.fetchCallCount, 2)
    }

    func testMealExchangeProcessLaunchRequestAsyncExportsHealthSnapshotAndReceipt() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("meal-health-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let requestID = UUID()
        let requestName = "meal-request-\(requestID.uuidString.lowercased()).json"
        let requestPayload: [String: Any] = [
            "version": 1,
            "id": requestID.uuidString,
            "operation": "exportHealth",
            "startLocalDay": "2026-12-04",
            "endLocalDay": "2026-12-06"
        ]
        let requestData = try JSONSerialization.data(withJSONObject: requestPayload)
        try requestData.write(to: tempDir.appendingPathComponent(requestName))

        let spy = SpyHealthSnapshotDataSource()
        spy.rawMetrics.stepsByDay = ["2026-12-04": 12_500]
        let exporter = HealthSnapshotExportService(
            dataSource: spy,
            arguments: ["FitnessApp"],
            environment: [:]
        )
        let container = try ModelContainer(for: MealEntry.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))

        let message = try await MealExchangeService.processLaunchRequestAsync(
            arguments: ["--meal-exchange-request=" + requestName],
            in: container.mainContext,
            healthExporter: exporter,
            documentsDirectory: tempDir,
            timeZone: zone
        )
        XCTAssertNotNil(message)

        let outDir = tempDir.appendingPathComponent("MealExchange/\(requestID.uuidString.lowercased())")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let receipt = try decoder.decode(MealExchangeReceipt.self, from: Data(contentsOf: outDir.appendingPathComponent("receipt.json")))
        XCTAssertEqual(receipt.requestID, requestID)
        XCTAssertEqual(receipt.status, "completed")
        let snapshot = try decoder.decode(HealthSnapshotPackage.self, from: Data(contentsOf: outDir.appendingPathComponent("health-snapshot.json")))
        XCTAssertEqual(snapshot.dailySummaries.count, 3)
        XCTAssertEqual(snapshot.dailySummaries.first?.steps, 12_500)
    }
}
