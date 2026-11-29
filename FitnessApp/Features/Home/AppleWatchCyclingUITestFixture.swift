#if DEBUG
import Foundation
import SwiftData

@MainActor
final class AppleWatchCyclingUITestFixture: AppleWatchCyclingReading {
    static let rideID = UUID(uuidString: "5757453A-DB25-4F09-A464-AC9CA9323292")!
    static let indoorRideID = UUID(uuidString: "C23F2CEA-C974-4BC9-A6DA-EA048A37EA31")!
    static let manualRideID = UUID(uuidString: "48ED0C82-BAF4-43C4-87B2-A53C1C2CEB08")!
    private static let day = Date.now.startOfDay
    private static let fixtureEnd = day.addingTimeInterval(18 * 3_600)
    private var needsCutoff = true
    private var readCount = 0

    func clock() -> Date {
        defer { needsCutoff = false }
        return needsCutoff ? Self.day : Self.fixtureEnd
    }
    static var isActive: Bool {
        CloudSyncRuntime.isUITesting && !CloudSyncRuntime.usesPersistentUITestStore
            && CommandLine.arguments.contains("--ui-testing-watch-cycling")
    }

    func requestReadAuthorization() async throws {}

    func completedRides(from cutoff: Date, through now: Date) async throws -> [AppleWatchCyclingSample] {
        readCount += 1
        let outdoor = AppleWatchCyclingSample(id: Self.rideID, startDate: Self.fixtureEnd.addingTimeInterval(-3_600),
            endDate: Self.fixtureEnd, duration: 2_700, distanceMeters: 12_500, averageHeartRate: 142,
            timeZoneIdentifier: nil, kind: .outdoor)
        guard readCount > 1 else { return [outdoor] }
        let indoor = AppleWatchCyclingSample(id: Self.indoorRideID, startDate: Self.fixtureEnd.addingTimeInterval(-9_000),
            endDate: Self.fixtureEnd.addingTimeInterval(-7_200), duration: 1_200,
            distanceMeters: nil, averageHeartRate: nil, timeZoneIdentifier: nil, kind: .indoor)
        return [outdoor, indoor]
    }

    static func prepare(in context: ModelContext) throws {
        guard isActive else { return }
        try context.fetch(FetchDescriptor<ScheduledWorkout>()).forEach(context.delete)
        if !CommandLine.arguments.contains("--ui-testing-watch-cycling-alone") {
            let session = WorkoutSession(templateName: "已完成的力量训练", plannedDate: day,
                startedAt: day, completedAt: Self.fixtureEnd, status: .completed)
            let snapshot = SessionExercise(sessionID: session.id, exerciseID: UUID(), exerciseName: "深蹲", order: 0,
                targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 40, restSeconds: 90, muscleGroup: "腿部")
            let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID,
                setNumber: 1, targetWeight: 40, targetReps: 8, actualWeight: 40, actualReps: 8, isCompleted: true)
            context.insert(session)
            context.insert(snapshot)
            context.insert(log)
        }
        if CommandLine.arguments.contains("--ui-testing-watch-cycling-manual") {
            let session = WorkoutSession(id: manualRideID, templateName: "手填户外骑行", plannedDate: day,
                startedAt: day, isStartTimeKnown: false, status: .completed)
            let snapshot = SessionExercise(sessionID: session.id, exerciseID: UUID(), exerciseName: "户外骑行", order: 0,
                targetSets: 1, minReps: 1, maxReps: 1, targetWeight: 0, restSeconds: 0, muscleGroup: "心肺",
                volumeUnit: .second)
            let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID,
                setNumber: 1, targetWeight: 0, targetReps: 2_640, actualWeight: 0, actualReps: 2_640,
                isCompleted: true, actualEntrySource: .manual)
            context.insert(session)
            context.insert(snapshot)
            context.insert(log)
        }
        try context.save()
    }
}
#endif
