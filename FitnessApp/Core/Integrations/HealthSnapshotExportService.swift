import Foundation
import HealthKit
import os

struct HealthDailySummary: Codable, Equatable, Sendable {
    let localDay: String
    let steps: Int?
    let walkingRunningDistanceMeters: Double?
    let activeEnergyKcal: Double?
    let exerciseMinutes: Double?
    let restingHeartRateBpm: Double?
    let hrvSdnnMs: Double?
    let bodyMassKg: Double?
    let bodyFatPercent: Double?
    let sleepAsleepMinutes: Double?
}

struct HealthWorkoutSnapshot: Codable, Equatable, Sendable {
    let id: UUID
    let localDay: String
    let activityType: String
    let activityTypeRaw: UInt
    let isIndoor: Bool?
    let startDate: Date
    let endDate: Date
    let durationSeconds: Double
    let distanceMeters: Double?
    let activeEnergyKcal: Double?
    let averageHeartRateBpm: Double?
    let maxHeartRateBpm: Double?
    let sourceName: String
    let sourceProductType: String?
    let wasUserEntered: Bool
}

struct HealthSnapshotPackage: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let generatedAt: Date
    let timeZoneIdentifier: String
    let startLocalDay: String
    let endLocalDay: String
    let dailySummaries: [HealthDailySummary]
    let workouts: [HealthWorkoutSnapshot]
    let notes: [String]
}

struct HealthSleepSegment: Equatable, Sendable {
    let startDate: Date
    let endDate: Date
    let isAsleep: Bool
}

struct HealthRawDayMetrics: Equatable, Sendable {
    var stepsByDay: [String: Double] = [:]
    var distanceMetersByDay: [String: Double] = [:]
    var activeEnergyKcalByDay: [String: Double] = [:]
    var exerciseMinutesByDay: [String: Double] = [:]
    var restingHeartRateByDay: [String: Double] = [:]
    var hrvSdnnMsByDay: [String: Double] = [:]
    var bodyMassKgByDay: [String: Double] = [:]
    var bodyFatPercentByDay: [String: Double] = [:]
    var sleepSegments: [HealthSleepSegment] = []
    var workouts: [HealthWorkoutSnapshot] = []
    var notes: [String] = []
}

protocol HealthSnapshotDataSource: Sendable {
    func isHealthDataAvailable() -> Bool
    func requestReadAuthorization() async throws
    func fetchRawMetrics(
        startDate: Date,
        endDateExclusive: Date,
        timeZone: TimeZone
    ) async throws -> HealthRawDayMetrics
}

enum HealthSnapshotError: LocalizedError, Equatable {
    case healthUnavailable
    case invalidDateRange
    case blockedInTestMode

    var errorDescription: String? {
        switch self {
        case .healthUnavailable:
            return "当前设备不支持 Apple 健康。"
        case .invalidDateRange:
            return "健康导出日期范围无效（最多单次导出 90 天）。"
        case .blockedInTestMode:
            return "测试模式已禁止读取真实 Apple 健康数据。"
        }
    }
}

enum HealthSnapshotAggregator {
    static let maxRangeDays = 90

    static func localDays(from startLocalDay: String, to endLocalDay: String, timeZone: TimeZone) throws -> (days: [String], startDate: Date, endDateExclusive: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let start = parseLocalDay(startLocalDay, calendar: calendar),
              let end = parseLocalDay(endLocalDay, calendar: calendar),
              start <= end else {
            throw HealthSnapshotError.invalidDateRange
        }
        let span = calendar.dateComponents([.day], from: start, to: end).day ?? maxRangeDays
        guard span >= 0, span < maxRangeDays else {
            throw HealthSnapshotError.invalidDateRange
        }
        var days: [String] = []
        days.reserveCapacity(span + 1)
        for offset in 0...span {
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            days.append(formatLocalDay(date, calendar: calendar))
        }
        guard let endDateExclusive = calendar.date(byAdding: .day, value: 1, to: end) else {
            throw HealthSnapshotError.invalidDateRange
        }
        return (days, start, endDateExclusive)
    }

    static func buildPackage(
        startLocalDay: String,
        endLocalDay: String,
        days: [String],
        raw: HealthRawDayMetrics,
        timeZone: TimeZone,
        generatedAt: Date
    ) -> HealthSnapshotPackage {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let sleepMinutesByDay = asleepMinutesByWakeDay(raw.sleepSegments, allowedDays: Set(days), calendar: calendar)

        let summaries = days.map { day in
            HealthDailySummary(
                localDay: day,
                steps: raw.stepsByDay[day].map { Int($0.rounded()) },
                walkingRunningDistanceMeters: raw.distanceMetersByDay[day].map { rounded($0, places: 1) },
                activeEnergyKcal: raw.activeEnergyKcalByDay[day].map { rounded($0, places: 1) },
                exerciseMinutes: raw.exerciseMinutesByDay[day].map { rounded($0, places: 1) },
                restingHeartRateBpm: raw.restingHeartRateByDay[day].map { rounded($0, places: 1) },
                hrvSdnnMs: raw.hrvSdnnMsByDay[day].map { rounded($0, places: 1) },
                bodyMassKg: raw.bodyMassKgByDay[day].map { rounded($0, places: 2) },
                bodyFatPercent: raw.bodyFatPercentByDay[day].map { rounded($0, places: 2) },
                sleepAsleepMinutes: sleepMinutesByDay[day].map { rounded($0, places: 1) }
            )
        }

        let allowedSet = Set(days)
        let sortedWorkouts = raw.workouts
            .filter { allowedSet.contains($0.localDay) }
            .sorted { lhs, rhs in
                if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
                return lhs.id.uuidString < rhs.id.uuidString
            }

        return HealthSnapshotPackage(
            schemaVersion: 1,
            generatedAt: generatedAt,
            timeZoneIdentifier: timeZone.identifier,
            startLocalDay: startLocalDay,
            endLocalDay: endLocalDay,
            dailySummaries: summaries,
            workouts: sortedWorkouts,
            notes: raw.notes
        )
    }

    /// Merges overlapping asleep segments across sources (e.g. Apple Watch stages + phone) and buckets by wake day.
    static func asleepMinutesByWakeDay(
        _ segments: [HealthSleepSegment],
        allowedDays: Set<String>,
        calendar: Calendar
    ) -> [String: Double] {
        let asleep = segments
            .filter { $0.isAsleep && $0.endDate > $0.startDate }
            .sorted { $0.startDate < $1.startDate }
        guard !asleep.isEmpty else { return [:] }

        var merged: [(start: Date, end: Date)] = []
        for segment in asleep {
            if let last = merged.last, segment.startDate <= last.end {
                merged[merged.count - 1].end = max(last.end, segment.endDate)
            } else {
                merged.append((segment.startDate, segment.endDate))
            }
        }

        var totalsByDay: [String: Double] = [:]
        for interval in merged {
            let wakeDay = formatLocalDay(interval.end, calendar: calendar)
            guard allowedDays.contains(wakeDay) else { continue }
            totalsByDay[wakeDay, default: 0] += interval.end.timeIntervalSince(interval.start) / 60.0
        }
        return totalsByDay
    }

    static func activityLabel(for type: HKWorkoutActivityType) -> String {
        switch type {
        case .walking: return "walking"
        case .running: return "running"
        case .cycling: return "cycling"
        case .elliptical: return "elliptical"
        case .traditionalStrengthTraining: return "traditionalStrengthTraining"
        case .functionalStrengthTraining: return "functionalStrengthTraining"
        case .jumpRope: return "jumpRope"
        case .hiking: return "hiking"
        case .swimming: return "swimming"
        case .rowing: return "rowing"
        case .stairClimbing: return "stairClimbing"
        case .highIntensityIntervalTraining: return "hiit"
        case .coreTraining: return "coreTraining"
        case .yoga: return "yoga"
        case .cooldown: return "cooldown"
        case .flexibility: return "flexibility"
        default: return "other_\(type.rawValue)"
        }
    }

    static func parseLocalDay(_ value: String, calendar: Calendar) -> Date? {
        let parts = value.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else { return nil }
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        guard let date = calendar.date(from: components),
              formatLocalDay(date, calendar: calendar) == value else { return nil }
        return date
    }

    static func formatLocalDay(_ date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    private static func rounded(_ value: Double, places: Int) -> Double {
        let factor = pow(10.0, Double(places))
        return (value * factor).rounded() / factor
    }
}

final class LiveHealthSnapshotDataSource: HealthSnapshotDataSource, @unchecked Sendable {
    private let storeLock = OSAllocatedUnfairLock<HKHealthStore?>(initialState: nil)

    private var store: HKHealthStore {
        storeLock.withLock { existing in
            if let existing { return existing }
            let created = HKHealthStore()
            existing = created
            return created
        }
    }

    static var readObjectTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKCategoryType(.sleepAnalysis),
            HKQuantityType(.stepCount),
            HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.distanceCycling),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.appleExerciseTime),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.heartRateVariabilitySDNN),
            HKQuantityType(.heartRate),
            HKQuantityType(.bodyMass),
            HKQuantityType(.bodyFatPercentage)
        ]
        return types
    }

    func isHealthDataAvailable() -> Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    func requestReadAuthorization() async throws {
        guard isHealthDataAvailable() else { throw HealthSnapshotError.healthUnavailable }
        try await store.requestAuthorization(toShare: [], read: Self.readObjectTypes)
    }

    func fetchRawMetrics(
        startDate: Date,
        endDateExclusive: Date,
        timeZone: TimeZone
    ) async throws -> HealthRawDayMetrics {
        guard isHealthDataAvailable() else { throw HealthSnapshotError.healthUnavailable }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var raw = HealthRawDayMetrics()

        raw.stepsByDay = await dailyStatistics(
            identifier: .stepCount,
            unit: .count(),
            options: .cumulativeSum,
            startDate: startDate,
            endDateExclusive: endDateExclusive,
            calendar: calendar,
            notes: &raw.notes
        )
        raw.distanceMetersByDay = await dailyStatistics(
            identifier: .distanceWalkingRunning,
            unit: .meter(),
            options: .cumulativeSum,
            startDate: startDate,
            endDateExclusive: endDateExclusive,
            calendar: calendar,
            notes: &raw.notes
        )
        raw.activeEnergyKcalByDay = await dailyStatistics(
            identifier: .activeEnergyBurned,
            unit: .kilocalorie(),
            options: .cumulativeSum,
            startDate: startDate,
            endDateExclusive: endDateExclusive,
            calendar: calendar,
            notes: &raw.notes
        )
        raw.exerciseMinutesByDay = await dailyStatistics(
            identifier: .appleExerciseTime,
            unit: .minute(),
            options: .cumulativeSum,
            startDate: startDate,
            endDateExclusive: endDateExclusive,
            calendar: calendar,
            notes: &raw.notes
        )
        raw.restingHeartRateByDay = await dailyStatistics(
            identifier: .restingHeartRate,
            unit: HKUnit.count().unitDivided(by: .minute()),
            options: .discreteAverage,
            startDate: startDate,
            endDateExclusive: endDateExclusive,
            calendar: calendar,
            notes: &raw.notes
        )
        raw.hrvSdnnMsByDay = await dailyStatistics(
            identifier: .heartRateVariabilitySDNN,
            unit: .secondUnit(with: .milli),
            options: .discreteAverage,
            startDate: startDate,
            endDateExclusive: endDateExclusive,
            calendar: calendar,
            notes: &raw.notes
        )
        raw.bodyMassKgByDay = await latestDailyQuantity(
            identifier: .bodyMass,
            unit: .gramUnit(with: .kilo),
            startDate: startDate,
            endDateExclusive: endDateExclusive,
            calendar: calendar,
            notes: &raw.notes
        )
        raw.bodyFatPercentByDay = await latestDailyQuantity(
            identifier: .bodyFatPercentage,
            unit: .percent(),
            scale: 100.0,
            startDate: startDate,
            endDateExclusive: endDateExclusive,
            calendar: calendar,
            notes: &raw.notes
        )
        raw.sleepSegments = await fetchSleepSegments(
            startDate: startDate.addingTimeInterval(-12 * 3600),
            endDateExclusive: endDateExclusive,
            notes: &raw.notes
        )
        raw.workouts = await fetchWorkouts(
            startDate: startDate,
            endDateExclusive: endDateExclusive,
            calendar: calendar,
            notes: &raw.notes
        )
        return raw
    }

    private func dailyStatistics(
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        options: HKStatisticsOptions,
        startDate: Date,
        endDateExclusive: Date,
        calendar: Calendar,
        notes: inout [String]
    ) async -> [String: Double] {
        let type = HKQuantityType(identifier)
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDateExclusive, options: .strictStartDate)
        let samplePredicate = HKSamplePredicate.quantitySample(type: type, predicate: predicate)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: samplePredicate,
            options: options,
            anchorDate: startDate,
            intervalComponents: DateComponents(day: 1)
        )
        do {
            let collection = try await descriptor.result(for: store)
            var values: [String: Double] = [:]
            collection.enumerateStatistics(from: startDate, to: endDateExclusive.addingTimeInterval(-1)) { statistics, _ in
                let quantity: HKQuantity? = options.contains(.cumulativeSum)
                    ? statistics.sumQuantity()
                    : statistics.averageQuantity()
                if let quantity {
                    let day = HealthSnapshotAggregator.formatLocalDay(statistics.startDate, calendar: calendar)
                    values[day] = quantity.doubleValue(for: unit)
                }
            }
            return values
        } catch {
            notes.append("\(identifier.rawValue): \(error.localizedDescription)")
            return [:]
        }
    }

    private func latestDailyQuantity(
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        scale: Double = 1.0,
        startDate: Date,
        endDateExclusive: Date,
        calendar: Calendar,
        notes: inout [String]
    ) async -> [String: Double] {
        let type = HKQuantityType(identifier)
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDateExclusive, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .forward)]
        )
        do {
            let samples = try await descriptor.result(for: store)
            var values: [String: Double] = [:]
            for sample in samples {
                let day = HealthSnapshotAggregator.formatLocalDay(sample.endDate, calendar: calendar)
                values[day] = sample.quantity.doubleValue(for: unit) * scale
            }
            return values
        } catch {
            notes.append("\(identifier.rawValue): \(error.localizedDescription)")
            return [:]
        }
    }

    private func fetchSleepSegments(
        startDate: Date,
        endDateExclusive: Date,
        notes: inout [String]
    ) async -> [HealthSleepSegment] {
        let type = HKCategoryType(.sleepAnalysis)
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDateExclusive, options: [])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        do {
            let samples = try await descriptor.result(for: store)
            return samples.map { sample in
                let value = HKCategoryValueSleepAnalysis(rawValue: sample.value)
                let isAsleep: Bool
                switch value {
                case .asleepUnspecified, .asleepCore, .asleepDeep, .asleepREM:
                    isAsleep = true
                default:
                    isAsleep = false
                }
                return HealthSleepSegment(startDate: sample.startDate, endDate: sample.endDate, isAsleep: isAsleep)
            }
        } catch {
            notes.append("sleepAnalysis: \(error.localizedDescription)")
            return []
        }
    }

    private func fetchWorkouts(
        startDate: Date,
        endDateExclusive: Date,
        calendar: Calendar,
        notes: inout [String]
    ) async -> [HealthWorkoutSnapshot] {
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDateExclusive, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let heartRateType = HKQuantityType(.heartRate)
        let energyType = HKQuantityType(.activeEnergyBurned)
        let walkingDistanceType = HKQuantityType(.distanceWalkingRunning)
        let cyclingDistanceType = HKQuantityType(.distanceCycling)
        let bpmUnit = HKUnit.count().unitDivided(by: .minute())

        do {
            let workouts = try await descriptor.result(for: store)
            return workouts.map { workout in
                let workoutCalendar: Calendar = {
                    if let tzID = workout.metadata?[HKMetadataKeyTimeZone] as? String,
                       let tz = TimeZone(identifier: tzID) {
                        var cal = Calendar(identifier: .gregorian)
                        cal.timeZone = tz
                        return cal
                    }
                    return calendar
                }()
                let localDay = HealthSnapshotAggregator.formatLocalDay(workout.startDate, calendar: workoutCalendar)
                let distanceMeters: Double? =
                    workout.totalDistance?.doubleValue(for: .meter())
                    ?? workout.statistics(for: walkingDistanceType)?.sumQuantity()?.doubleValue(for: .meter())
                    ?? workout.statistics(for: cyclingDistanceType)?.sumQuantity()?.doubleValue(for: .meter())
                let energyKcal = workout.statistics(for: energyType)?.sumQuantity()?.doubleValue(for: .kilocalorie())
                let hrStats = workout.statistics(for: heartRateType)
                let avgHR = hrStats?.averageQuantity()?.doubleValue(for: bpmUnit)
                let maxHR = hrStats?.maximumQuantity()?.doubleValue(for: bpmUnit)
                return HealthWorkoutSnapshot(
                    id: workout.uuid,
                    localDay: localDay,
                    activityType: HealthSnapshotAggregator.activityLabel(for: workout.workoutActivityType),
                    activityTypeRaw: workout.workoutActivityType.rawValue,
                    isIndoor: workout.metadata?[HKMetadataKeyIndoorWorkout] as? Bool,
                    startDate: workout.startDate,
                    endDate: workout.endDate,
                    durationSeconds: workout.duration,
                    distanceMeters: distanceMeters.map { ($0 * 10).rounded() / 10 },
                    activeEnergyKcal: energyKcal.map { ($0 * 10).rounded() / 10 },
                    averageHeartRateBpm: avgHR.map { ($0 * 10).rounded() / 10 },
                    maxHeartRateBpm: maxHR.map { ($0 * 10).rounded() / 10 },
                    sourceName: workout.sourceRevision.source.name,
                    sourceProductType: workout.sourceRevision.productType,
                    wasUserEntered: (workout.metadata?[HKMetadataKeyWasUserEntered] as? Bool) == true
                )
            }
        } catch {
            notes.append("workouts: \(error.localizedDescription)")
            return []
        }
    }
}

@MainActor
final class HealthSnapshotExportService {
    static let shared = HealthSnapshotExportService()
    static let enabledKey = "healthSnapshotExportEnabled"
    static let lastRefreshAtKey = "healthSnapshotLastRefreshAt"
    static let cacheRelativePath = "HealthSnapshot/latest.json"
    private static let cacheThrottleSeconds: TimeInterval = 600

    private let dataSource: HealthSnapshotDataSource
    private let arguments: [String]
    private let isXCTestHost: Bool
    private let defaults: UserDefaults
    private let documentsDirectoryProvider: () -> URL
    private let nowProvider: () -> Date

    init(
        dataSource: HealthSnapshotDataSource = LiveHealthSnapshotDataSource(),
        arguments: [String] = CommandLine.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaults: UserDefaults = .standard,
        documentsDirectoryProvider: @escaping () -> URL = { URL.documentsDirectory },
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.dataSource = dataSource
        self.arguments = arguments
        self.isXCTestHost = environment["XCTestConfigurationFilePath"] != nil
        self.defaults = defaults
        self.documentsDirectoryProvider = documentsDirectoryProvider
        self.nowProvider = nowProvider
    }

    var isBlockedByTestMode: Bool {
        arguments.contains("--ui-testing")
            || arguments.contains("--ui-testing-persistent")
            || isXCTestHost
    }

    var isAvailable: Bool {
        guard !isBlockedByTestMode else { return false }
        return dataSource.isHealthDataAvailable()
    }

    func requestReadOnlyAuthorization() async throws {
        guard !isBlockedByTestMode else { throw HealthSnapshotError.blockedInTestMode }
        guard dataSource.isHealthDataAvailable() else { throw HealthSnapshotError.healthUnavailable }
        try await dataSource.requestReadAuthorization()
        defaults.set(true, forKey: Self.enabledKey)
    }

    func exportSnapshot(
        startLocalDay: String,
        endLocalDay: String,
        timeZone: TimeZone = .current
    ) async throws -> HealthSnapshotPackage {
        guard !isBlockedByTestMode else { throw HealthSnapshotError.blockedInTestMode }
        guard dataSource.isHealthDataAvailable() else { throw HealthSnapshotError.healthUnavailable }
        let range = try HealthSnapshotAggregator.localDays(from: startLocalDay, to: endLocalDay, timeZone: timeZone)
        let raw = try await dataSource.fetchRawMetrics(
            startDate: range.startDate,
            endDateExclusive: range.endDateExclusive,
            timeZone: timeZone
        )
        return HealthSnapshotAggregator.buildPackage(
            startLocalDay: startLocalDay,
            endLocalDay: endLocalDay,
            days: range.days,
            raw: raw,
            timeZone: timeZone,
            generatedAt: nowProvider()
        )
    }

    @discardableResult
    func refreshRollingCache(
        days: Int = 14,
        force: Bool = false,
        timeZone: TimeZone = .current
    ) async throws -> HealthSnapshotPackage? {
        guard !isBlockedByTestMode else { return nil }
        guard force || defaults.bool(forKey: Self.enabledKey) else { return nil }
        guard dataSource.isHealthDataAvailable() else { return nil }

        let now = nowProvider()
        if !force {
            let last = defaults.double(forKey: Self.lastRefreshAtKey)
            if last > 0, now.timeIntervalSince1970 - last < Self.cacheThrottleSeconds {
                return nil
            }
        }

        let clampedDays = max(1, min(days, HealthSnapshotAggregator.maxRangeDays))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let endDate = calendar.startOfDay(for: now)
        guard let startDate = calendar.date(byAdding: .day, value: -(clampedDays - 1), to: endDate) else {
            throw HealthSnapshotError.invalidDateRange
        }
        let startDay = HealthSnapshotAggregator.formatLocalDay(startDate, calendar: calendar)
        let endDay = HealthSnapshotAggregator.formatLocalDay(endDate, calendar: calendar)

        let package = try await exportSnapshot(startLocalDay: startDay, endLocalDay: endDay, timeZone: timeZone)
        try persistCache(package)
        defaults.set(now.timeIntervalSince1970, forKey: Self.lastRefreshAtKey)
        return package
    }

    private func persistCache(_ package: HealthSnapshotPackage) throws {
        let documents = documentsDirectoryProvider().standardizedFileURL.resolvingSymlinksInPath()
        let url = documents.appendingPathComponent(Self.cacheRelativePath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(package).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
