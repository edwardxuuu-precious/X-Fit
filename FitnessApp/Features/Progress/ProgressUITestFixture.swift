#if DEBUG
import Foundation
import SwiftData

@MainActor enum ProgressUITestFixture {
    static func prepare(in context: ModelContext) throws {
        guard CloudSyncRuntime.isUITesting, CloudSyncRuntime.isTesting,
              context.container.configurations.allSatisfy(\.isStoredInMemoryOnly),
              CommandLine.arguments.contains("--ui-testing-progress-native") else { return }
        try context.delete(model: SetLog.self)
        try context.delete(model: SessionExercise.self)
        try context.delete(model: WorkoutSession.self)
        try context.delete(model: ScheduledWorkout.self)
        try context.delete(model: JumpRopeEntry.self)
        try context.delete(model: BodyMeasurement.self)
        guard !CommandLine.arguments.contains("--ui-testing-progress-native-empty") else { try context.save(); return }
        let calendar = Calendar.current
        let exerciseID = UUID()
        for offset in [13, 6, 2, 0] {
            let date = calendar.date(byAdding: .day, value: -offset, to: .now)!
            let session = WorkoutSession(templateName: "推训练", plannedDate: date, startedAt: date,
                completedAt: date.addingTimeInterval(2700), status: .completed)
            let snapshot = SessionExercise(sessionID: session.id, exerciseID: exerciseID, exerciseName: "杠铃卧推", order: 0,
                targetSets: 3, minReps: 8, maxReps: 12, targetWeight: 50, restSeconds: 90, muscleGroup: "胸部 / 三头")
            snapshot.equipmentSnapshot = "固定杠铃"
            context.insert(session); context.insert(snapshot)
            for index in 1...3 {
                context.insert(SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: exerciseID,
                    setNumber: index, targetWeight: 50, targetReps: 10, actualWeight: 50, actualReps: offset > 3 ? 8 : 10,
                    isCompleted: true, completedAt: date))
            }
        }
        for offset in [13, 11, 9, 6, 4, 2, 0] {
            let date = calendar.date(byAdding: .day, value: -offset, to: .now)!
            context.insert(BodyMeasurement(date: date, weightKg: 72 + Double(offset) / 10,
                waistCm: offset == 0 ? 82 : (offset == 13 ? 83 : nil)))
        }
        try context.save()
    }
}
#endif
