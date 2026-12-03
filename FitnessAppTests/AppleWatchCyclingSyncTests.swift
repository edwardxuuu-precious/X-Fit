import Foundation
import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class AppleWatchCyclingSyncTests: XCTestCase {
    private let cutoff = Date(timeIntervalSince1970: 1_800_000_000)

    func testReadsFromOptInAndPersistsActualMetricsPerUUID() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = AppleWatchCyclingFile(directory: directory)
        let reader = Reader()
        let id = UUID(), otherID = UUID(), previousID = UUID()
        var now = cutoff
        var zone = TimeZone(identifier: "Pacific/Honolulu")!
        let sync = AppleWatchCyclingSync(reader: reader, file: file, now: { now }, timeZone: { zone })
        reader.samples = [sample(previousID, end: cutoff.addingTimeInterval(-1)),
            sample(id, end: cutoff, meters: -1, bpm: .infinity)]
        await sync.refreshIfEnabled()
        XCTAssertEqual(reader.readCount, 0)

        try await sync.setEnabled(true)
        XCTAssertEqual(reader.requests, 1)
        XCTAssertEqual(reader.requestedCutoff, cutoff)
        let original = try XCTUnwrap(sync.rides.first)
        XCTAssertEqual(Set(sync.rides.map(\.id)), [id])
        XCTAssertEqual(original.startDate, cutoff.addingTimeInterval(-3_600))
        XCTAssertEqual(original.duration, 2_700, "暂停期间不能计入实际运动时长")
        XCTAssertEqual(original.timeZoneIdentifier, zone.identifier)
        XCTAssertNil(original.distanceMeters)
        XCTAssertNil(original.averageHeartRate)

        now += 60
        zone = TimeZone(identifier: "Asia/Shanghai")!
        reader.samples = [sample(id, end: cutoff, meters: 12_500, bpm: 142, zone: zone.identifier),
            sample(otherID, end: now, meters: 0, zone: zone.identifier)]
        await sync.refreshIfEnabled()
        XCTAssertEqual(sync.rides.count, 2)
        XCTAssertEqual(sync.rides.first { $0.id == id }?.distanceMeters, 12_500)
        XCTAssertEqual(sync.rides.first { $0.id == id }?.averageHeartRate, 142)
        XCTAssertEqual(sync.rides.first { $0.id == id }?.localDay, original.localDay)
        XCTAssertEqual(sync.rides.first { $0.id == id }?.timeZoneIdentifier, original.timeZoneIdentifier)
        XCTAssertEqual(sync.rides.first { $0.id == otherID }?.timeZoneIdentifier, zone.identifier)
        XCTAssertEqual(sync.rides.first { $0.id == otherID }?.distanceMeters, 0)

        reader.samples = [sample(id, end: cutoff)]
        await sync.refreshIfEnabled()
        XCTAssertEqual(sync.rides.first { $0.id == id }?.averageHeartRate, 142)
        reader.readError = CocoaError(.fileReadUnknown)
        await sync.refreshIfEnabled()
        XCTAssertEqual(sync.status, .readFailed)
        let reopened = AppleWatchCyclingSync(reader: Reader(), file: file)
        XCTAssertTrue(reopened.isEnabled)
        XCTAssertEqual(reopened.rides, sync.rides)
        XCTAssertEqual(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    func testReenableRejectsLateDataAndDiscardsOlderRefreshCompletion() async throws {
        let reader = Reader()
        var now = cutoff
        let sync = AppleWatchCyclingSync(reader: reader, file: nil, now: { now })
        try await sync.setEnabled(true)
        XCTAssertEqual(sync.status, .noVisibleRides)
        let savedID = UUID(), lateID = UUID(), admittedID = UUID()
        reader.samples = [sample(savedID, end: cutoff)]
        await sync.refreshIfEnabled()

        let suspended = expectation(description: "first refresh reached the reader")
        reader.onRead = { suspended.fulfill() }
        let first = Task { await sync.refreshIfEnabled() }
        await fulfillment(of: [suspended], timeout: 2)
        let finishFirst = try XCTUnwrap(reader.pendingRead)
        reader.onRead = nil

        try await sync.setEnabled(false)
        XCTAssertFalse(sync.isEnabled)
        XCTAssertEqual(sync.rides.map(\.id), [savedID])
        let callCount = reader.readCount
        await sync.refreshIfEnabled()
        XCTAssertEqual(reader.readCount, callCount)

        now += 120
        reader.samples = [sample(lateID, end: now.addingTimeInterval(-1)), sample(admittedID, end: now)]
        try await sync.setEnabled(true)
        finishFirst.resume(returning: [sample(lateID, end: cutoff)])
        await first.value
        XCTAssertEqual(reader.requestedCutoff, now)
        XCTAssertEqual(Set(sync.rides.map(\.id)), [savedID, admittedID])
    }

    func testMatchingChoicesAreOneToOnePersistedAndKeptDuringRead() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = AppleWatchCyclingFile(directory: directory)
        let reader = Reader()
        let firstRide = UUID(), secondRide = UUID()
        reader.samples = [sample(firstRide, end: cutoff), sample(secondRide, end: cutoff)]

        let sync = AppleWatchCyclingSync(reader: reader, file: file, now: { self.cutoff })
        try await sync.setEnabled(true)
        let day = try XCTUnwrap(sync.rides.first).localDay
        let manual = ManualCyclingRide(id: UUID(), localDay: day, kind: .outdoor)
        let wrongDay = ManualCyclingRide(id: UUID(), localDay: "2000-01-01", kind: .outdoor)
        let wrongKind = ManualCyclingRide(id: UUID(), localDay: day, kind: .indoor)
        XCTAssertThrowsError(try sync.link(firstRide, to: wrongDay))
        XCTAssertThrowsError(try sync.link(firstRide, to: wrongKind))
        XCTAssertTrue(sync.choices.isEmpty)

        let suspended = expectation(description: "refresh reached the reader")
        reader.onRead = { suspended.fulfill() }
        let refresh = Task { await sync.refreshIfEnabled() }
        await fulfillment(of: [suspended], timeout: 2)
        let finishRead = try XCTUnwrap(reader.pendingRead)
        try sync.link(firstRide, to: manual)
        XCTAssertThrowsError(try sync.link(secondRide, to: manual))
        try sync.keepSeparate(secondRide)
        finishRead.resume(returning: [sample(firstRide, end: cutoff, meters: 2_000)])
        await refresh.value

        let reopened = AppleWatchCyclingSync(reader: Reader(), file: file)
        XCTAssertEqual(reopened.choices, [firstRide: .linked(manual.id), secondRide: .separate])
        XCTAssertEqual(reopened.rides.first { $0.id == firstRide }?.distanceMeters, 2_000)
    }

    func testFailedSaveDoesNotPublishOptIn() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let reader = Reader()
        let sync = AppleWatchCyclingSync(reader: reader, file: AppleWatchCyclingFile(directory: directory))
        try Data([0]).write(to: directory)
        do {
            try await sync.setEnabled(true)
            XCTFail("An unsuccessful state write must fail the opt-in")
        } catch {
            XCTAssertFalse(sync.isEnabled)
            XCTAssertEqual(reader.readCount, 0)
        }
    }

    func testOnlyWatchHardwareIdentifiersAreEligible() {
        XCTAssertTrue(AppleWatchCyclingHealthKit.isAppleWatch(productType: "watch2,4"))
        XCTAssertTrue(AppleWatchCyclingHealthKit.isAppleWatch(productType: "Watch7,5"))
        for other in [nil, "iPhone16,2", "Apple Watch", "Watch-Simulator"] {
            XCTAssertFalse(AppleWatchCyclingHealthKit.isAppleWatch(productType: other))
        }
    }

    func testHomeMatchingKeepsLocalIdentityAndShowsStaleLinksStandalone() {
        let sample = self.sample(UUID(), end: cutoff)
        let ride = AppleWatchRide(sample: sample, fallbackTimeZone: .gmt)
        let schedule = ScheduledWorkout(templateID: UUID(), templateName: "计划原名", plannedDate: sample.startDate)
        let session = WorkoutSession(scheduledWorkoutID: schedule.id, templateName: "手填骑行",
            plannedDate: sample.startDate, startedAt: sample.startDate, isStartTimeKnown: false, status: .completed)
        let snapshot = SessionExercise(sessionID: session.id, exerciseID: UUID(), exerciseName: "户外骑行", order: 0,
            targetSets: 1, minReps: 1, maxReps: 1, targetWeight: 0, restSeconds: 0, muscleGroup: "心肺", volumeUnit: .second)
        let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID,
            setNumber: 1, targetWeight: 0, targetReps: 1_500, actualWeight: 0, actualReps: 1_600,
            isCompleted: true, actualEntrySource: .manual)
        let entry = TrainingScheduleMonthContent.Entry.session(session, linkedSchedule: schedule)

        func projection(_ choices: [UUID: AppleWatchRideChoice], records: [TrainingScheduleMonthContent.Entry]) -> HomeAppleWatchCycling {
            HomeAppleWatchCycling(rides: [ride], choices: choices, localDay: ride.localDay,
                entries: records, localExercises: [snapshot], logs: [log])
        }
        let pending = projection([:], records: [entry])
        XCTAssertEqual(pending.toReview.first?.candidates.map(\.id), [session.id])
        XCTAssertTrue(pending.completed.isEmpty)

        let linked = projection([ride.id: .linked(session.id)], records: [entry])
        XCTAssertEqual(linked.linkedSessionIDs, [session.id])
        XCTAssertEqual(linked.completed.first?.linked?.schedule?.id, schedule.id)
        XCTAssertEqual(log.actualReps, 1_600, "watch metrics must never modify the original log")

        let stale = projection([ride.id: .linked(session.id)], records: [])
        XCTAssertEqual(stale.completed.first?.id, ride.id)
        XCTAssertNil(stale.completed.first?.linked)
        XCTAssertTrue(stale.toReview.isEmpty)
        let separate = projection([ride.id: .separate], records: [entry])
        XCTAssertEqual(separate.completed.first?.id, ride.id)
        XCTAssertTrue(separate.linkedSessionIDs.isEmpty)
        XCTAssertTrue(separate.toReview.isEmpty)
    }

    func testHomeMatchingRecognizesLegacyCombinedSnapshotTitledIndoorCycling() {
        let indoorSample = AppleWatchCyclingSample(
            id: UUID(),
            startDate: cutoff.addingTimeInterval(-2_100),
            endDate: cutoff,
            duration: 2_100,
            distanceMeters: nil,
            averageHeartRate: 138,
            timeZoneIdentifier: "Asia/Shanghai",
            kind: .indoor
        )
        let ride = AppleWatchRide(sample: indoorSample, fallbackTimeZone: .gmt)

        let bikeSession = WorkoutSession(templateName: "固定单车连续骑行 · 30分钟",
            plannedDate: indoorSample.startDate, startedAt: indoorSample.startDate, isStartTimeKnown: false, status: .completed)
        bikeSession.cardioResistanceLevel = 12
        let bikeSnapshot = SessionExercise(sessionID: bikeSession.id, exerciseID: ExerciseCatalogService.legacyCombinedCardioID,
            exerciseName: "轻松单车／椭圆机", order: 0, targetSets: 1, minReps: 1_800, maxReps: 1_800,
            targetWeight: 0, restSeconds: 0, muscleGroup: "心肺", volumeUnit: .second,
            equipmentSnapshot: "单车或椭圆机")
        let bikeLog = SetLog(sessionID: bikeSession.id, sessionExerciseID: bikeSnapshot.id, exerciseID: bikeSnapshot.exerciseID,
            setNumber: 1, targetWeight: 0, targetReps: 1_800, actualWeight: 0, actualReps: 2_100,
            isCompleted: true, actualEntrySource: .manual, actualWeightIsBlank: true)

        let ellipticalSession = WorkoutSession(templateName: "椭圆机连续训练 · 30分钟",
            plannedDate: indoorSample.startDate, startedAt: indoorSample.startDate, isStartTimeKnown: false, status: .completed)
        let ellipticalSnapshot = SessionExercise(sessionID: ellipticalSession.id, exerciseID: ExerciseCatalogService.legacyCombinedCardioID,
            exerciseName: "轻松单车／椭圆机", order: 0, targetSets: 1, minReps: 1_800, maxReps: 1_800,
            targetWeight: 0, restSeconds: 0, muscleGroup: "心肺", volumeUnit: .second,
            equipmentSnapshot: "单车或椭圆机")
        let ellipticalLog = SetLog(sessionID: ellipticalSession.id, sessionExerciseID: ellipticalSnapshot.id, exerciseID: ellipticalSnapshot.exerciseID,
            setNumber: 1, targetWeight: 0, targetReps: 1_800, actualWeight: 0, actualReps: 1_800,
            isCompleted: true, actualEntrySource: .manual, actualWeightIsBlank: true)

        let projection = HomeAppleWatchCycling(
            rides: [ride],
            choices: [:],
            localDay: ride.localDay,
            entries: [
                .session(bikeSession, linkedSchedule: nil),
                .session(ellipticalSession, linkedSchedule: nil)
            ],
            localExercises: [bikeSnapshot, ellipticalSnapshot],
            logs: [bikeLog, ellipticalLog]
        )

        XCTAssertEqual(projection.toReview.first?.candidates.map(\.id), [bikeSession.id])
    }

    private func sample(_ id: UUID, end: Date, meters: Double? = nil, bpm: Double? = nil,
                        zone: String? = nil) -> AppleWatchCyclingSample {
        AppleWatchCyclingSample(id: id, startDate: end.addingTimeInterval(-3_600), endDate: end,
            duration: 2_700, distanceMeters: meters, averageHeartRate: bpm, timeZoneIdentifier: zone, kind: .outdoor)
    }

    private final class Reader: AppleWatchCyclingReading {
        var samples: [AppleWatchCyclingSample] = []
        var readError: Error?
        var requestedCutoff: Date?
        var readCount = 0
        var requests = 0
        var onRead: (() -> Void)?
        var pendingRead: CheckedContinuation<[AppleWatchCyclingSample], Error>?

        func requestReadAuthorization() async throws { requests += 1 }

        func completedRides(from cutoff: Date, through now: Date) async throws -> [AppleWatchCyclingSample] {
            readCount += 1
            requestedCutoff = cutoff
            if let onRead {
                return try await withCheckedThrowingContinuation { continuation in
                    pendingRead = continuation
                    onRead()
                }
            }
            if let readError { throw readError }
            return samples
        }
    }
}
