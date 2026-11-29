import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class MachineAssistanceTests: XCTestCase {
    func testReadingAssistanceRequiresExactIdentityAndPreservesCountVolume() {
        XCTAssertTrue(MachineAssistance.applies(
            exerciseID: MachineAssistance.exerciseID, rawName: "Assisted Pull-up", unit: .count))
        XCTAssertFalse(MachineAssistance.applies(exerciseID: UUID(), rawName: "Assisted Pull-up", unit: .count))
        XCTAssertFalse(MachineAssistance.applies(
            exerciseID: MachineAssistance.exerciseID, rawName: "Pull-up", unit: .count))
        XCTAssertFalse(MachineAssistance.applies(
            exerciseID: MachineAssistance.exerciseID, rawName: "Assisted Pull-up", unit: .kilogram))

        XCTAssertNil(MachineAssistance.recordedWeight(0))
        XCTAssertEqual(MachineAssistance.recordedWeight(40.63), 40.63)
        XCTAssertEqual(ExerciseVolumeUnit.count.volume(weight: 40.63, reps: 15), 15)
        let fields = ExerciseDetailValue.fields(unit: .count, weight: 40.63, reps: 15,
            weightIsBlank: true, recordsMachineAssistance: true)
        XCTAssertEqual(fields, [
            ExerciseDetailValue(title: "辅助重量", value: TrainingFormatters.weight(40.63), unit: "kg"),
            ExerciseDetailValue(title: "次数", value: "15")
        ])
    }

    func testCorrectingFourSetsPersistsOnlyTheirActualWeights() throws {
        let fixture = try makeFixture()
        let originalPlan = fixture.snapshot.plannedSetsJSON
        let originalSessionEnd = fixture.session.completedAt
        let ids = fixture.logs.map(\.id)
        let completionTimes = fixture.logs.map(\.completedAt)
        let restTimes = fixture.logs.map(\.restDurationSeconds)
        let reps = fixture.logs.map(\.actualReps)
        let rir = fixture.logs.map(\.rir)
        let completion = fixture.logs.map(\.isCompleted)

        try HistoricalWorkoutService.saveMachineAssistance(sessionID: fixture.session.id, snapshotID: fixture.snapshot.id,
            edits: fixture.logs.prefix(4).map { .init(setID: $0.id, originalWeight: $0.actualWeight, weight: 40.63) },
            in: fixture.container.mainContext)

        let readback = ModelContext(fixture.container)
        let saved = try readback.fetch(FetchDescriptor<SetLog>(sortBy: [SortDescriptor(\.setNumber)]))
        let snapshot = try XCTUnwrap(readback.fetch(FetchDescriptor<SessionExercise>()).first)
        let session = try XCTUnwrap(readback.fetch(FetchDescriptor<WorkoutSession>()).first)
        XCTAssertEqual(saved.map(\.id), ids)
        XCTAssertEqual(saved.map(\.actualWeight), [40.63, 40.63, 40.63, 40.63, 0])
        XCTAssertEqual(saved.map(\.actualReps), reps)
        XCTAssertEqual(saved.map(\.rir), rir)
        XCTAssertEqual(saved.map(\.isCompleted), completion)
        XCTAssertEqual(saved.map(\.completedAt), completionTimes)
        XCTAssertEqual(saved.map(\.restDurationSeconds), restTimes)
        XCTAssertEqual(saved.map(\.targetWeight), [50, 50, 50, 50, 50])
        XCTAssertEqual(saved.map(\.targetReps), [12, 12, 12, 12, 12])
        XCTAssertEqual(snapshot.plannedSetsJSON, originalPlan)
        XCTAssertEqual(session.completedAt, originalSessionEnd)
        let volumes = TrainingMetrics.volumeTotals(for: saved, sessionExercises: [snapshot])
        XCTAssertEqual(volumes[.count], 60)
        XCTAssertEqual(volumes[.kilogram], 0)
    }

    func testStaleAndIncompleteRowsRejectTheWholeEdit() throws {
        let fixture = try makeFixture()
        let first = fixture.logs[0]
        let legacy = fixture.logs[1]
        let incomplete = fixture.logs[4]
        let writeFirst = HistoricalWorkoutService.AssistanceEdit(setID: first.id, originalWeight: 0, weight: 40.63)
        for invalidEdit in [
            HistoricalWorkoutService.AssistanceEdit(setID: legacy.id, originalWeight: 0, weight: 40.63),
            HistoricalWorkoutService.AssistanceEdit(setID: incomplete.id, originalWeight: 0, weight: 40.63),
            HistoricalWorkoutService.AssistanceEdit(setID: legacy.id, originalWeight: 34.38, weight: .infinity)
        ] {
            XCTAssertThrowsError(try HistoricalWorkoutService.saveMachineAssistance(
                sessionID: fixture.session.id, snapshotID: fixture.snapshot.id,
                edits: [writeFirst, invalidEdit], in: fixture.container.mainContext))
            XCTAssertEqual(first.actualWeight, 0)
            XCTAssertEqual(legacy.actualWeight, 34.38)
        }

        try HistoricalWorkoutService.saveMachineAssistance(
            sessionID: fixture.session.id, snapshotID: fixture.snapshot.id,
            edits: [.init(setID: legacy.id, originalWeight: 34.38, weight: nil)], in: fixture.container.mainContext)
        XCTAssertNil(MachineAssistance.recordedWeight(legacy.actualWeight))
    }

    func testRecommendationUsesRepetitionsAndDoesNotPrescribeAssistanceAsLoad() throws {
        let fixture = try makeFixture()
        fixture.logs.prefix(4).forEach { $0.actualWeight = 40.63 }
        let exercise = Exercise(id: MachineAssistance.exerciseID, name: MachineAssistance.rawName,
            muscleGroup: "背部", equipment: "辅助引体机", volumeUnit: .count)
        let recommendation = try XCTUnwrap(WorkoutRecommendationService.recommendations(
            selectedMuscleGroups: ["背部"], exercises: [exercise], sessions: [fixture.session],
            sessionExercises: [fixture.snapshot], setLogs: fixture.logs, templateExercises: [],
            preference: .confirmed, goalMode: .balancedProgression,
            now: fixture.session.startedAt.addingTimeInterval(7 * 86_400)).first)

        XCTAssertEqual(recommendation.suggestedWeight, 0)
        XCTAssertEqual(recommendation.suggestedSets, 4)
        XCTAssertEqual(recommendation.minReps, 12)
        XCTAssertEqual(recommendation.maxReps, 16)
        XCTAssertEqual(recommendation.suggestedVolume, 56)
        XCTAssertEqual(recommendation.lastPerformance?.volume, 60)
        XCTAssertEqual(recommendation.progressionTitle, "按实际完成次数安排")
    }

    private func makeFixture() throws -> (container: ModelContainer, session: WorkoutSession, snapshot: SessionExercise, logs: [SetLog]) {
        let schema = Schema([WorkoutSession.self, SessionExercise.self, SetLog.self])
        let container = try ModelContainer(for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let session = WorkoutSession(templateName: "上肢训练", plannedDate: start, startedAt: start,
            completedAt: start.addingTimeInterval(3574), status: .completed)
        let snapshot = SessionExercise(
            sessionID: session.id, exerciseID: MachineAssistance.exerciseID, exerciseName: MachineAssistance.rawName,
            order: 0, targetSets: 5, minReps: 12, maxReps: 16, targetWeight: 50,
            restSeconds: 90, muscleGroup: "背部", volumeUnit: .count, equipmentSnapshot: "辅助引体机")
        let logs = (1...5).map { number in
            SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID,
                setNumber: number, targetWeight: 50, targetReps: 12, actualWeight: number == 2 ? 34.38 : 0,
                actualReps: 15, rir: 2, isCompleted: number <= 4,
                completedAt: number <= 4 ? start.addingTimeInterval(Double(number * 127)) : nil,
                restDurationSeconds: number <= 4 ? number * 31 : nil)
        }
        let context = container.mainContext
        context.insert(session)
        context.insert(snapshot)
        for log in logs { context.insert(log) }
        try context.save()
        return (container, session, snapshot, logs)
    }
}
