import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class MachineAssistanceTests: XCTestCase {
    func testReadingAssistanceRequiresExactIdentityAndPreservesCountVolume() {
        XCTAssertTrue(MachineAssistance.applies(
            exerciseID: MachineAssistance.exerciseID, rawName: "Assisted Pull-up", unit: .count))
        XCTAssertTrue(MachineAssistance.applies(
            exerciseID: MachineAssistance.assistedDipExerciseID, rawName: "辅助下压", unit: .count))
        XCTAssertFalse(MachineAssistance.applies(exerciseID: UUID(), rawName: "Assisted Pull-up", unit: .count))
        XCTAssertFalse(MachineAssistance.applies(exerciseID: UUID(), rawName: "辅助下压", unit: .count))
        XCTAssertFalse(MachineAssistance.applies(
            exerciseID: MachineAssistance.exerciseID, rawName: "Pull-up", unit: .count))
        XCTAssertFalse(MachineAssistance.applies(
            exerciseID: MachineAssistance.assistedDipExerciseID, rawName: "Assisted Pull-up", unit: .count))
        XCTAssertFalse(MachineAssistance.applies(
            exerciseID: MachineAssistance.exerciseID, rawName: "辅助下压", unit: .count))
        XCTAssertFalse(MachineAssistance.applies(
            exerciseID: MachineAssistance.exerciseID, rawName: "Assisted Pull-up", unit: .kilogram))
        XCTAssertFalse(MachineAssistance.applies(
            exerciseID: MachineAssistance.assistedDipExerciseID, rawName: "辅助下压", unit: .kilogram))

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

    func testAssistedDipReconciliationConvergesIdempotentlyAndPreservesSetLogs() throws {
        let schema = Schema([Exercise.self, WorkoutSession.self, SessionExercise.self, SetLog.self])
        let container = try ModelContainer(for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext
        let start = Date(timeIntervalSince1970: 1_800_000_000)

        let exercise = Exercise(
            id: MachineAssistance.assistedDipExerciseID,
            name: MachineAssistance.assistedDipRawName,
            muscleGroup: "其他",
            equipment: "自重",
            isBuiltIn: false,
            volumeUnit: .kilogram
        )
        let session = WorkoutSession(
            id: ExerciseCatalogService.confirmedAssistedDipSessionID20261203,
            templateName: "上肢综合 · 32组",
            plannedDate: start,
            startedAt: start,
            completedAt: start.addingTimeInterval(4648),
            status: .completed
        )
        let snapshot = SessionExercise(
            id: ExerciseCatalogService.confirmedAssistedDipSnapshotID20261203,
            sessionID: session.id,
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            order: 9,
            targetSets: 5,
            minReps: 8,
            maxReps: 8,
            targetWeight: 0,
            restSeconds: 90,
            muscleGroup: "其他",
            volumeUnit: .kilogram,
            equipmentSnapshot: "自重"
        )
        let recordedSets: [(Double, Int)] = [(37.5, 14), (34.38, 12), (31.25, 10), (28.13, 8), (37.5, 12)]
        let logs = recordedSets.enumerated().map { index, pair in
            SetLog(
                sessionID: session.id,
                sessionExerciseID: snapshot.id,
                exerciseID: exercise.id,
                setNumber: index + 1,
                targetWeight: 0,
                targetReps: 8,
                actualWeight: pair.0,
                actualReps: pair.1,
                isCompleted: true,
                completedAt: start.addingTimeInterval(Double((index + 1) * 90))
            )
        }
        let originalLogIDs = logs.map(\.id)
        let originalCompletedAt = logs.map(\.completedAt)
        context.insert(exercise)
        context.insert(session)
        context.insert(snapshot)
        for log in logs { context.insert(log) }
        try context.save()

        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        try context.save()

        XCTAssertEqual(exercise.volumeUnit, .count)
        XCTAssertEqual(exercise.equipment, "辅助引体机")
        XCTAssertEqual(exercise.muscleGroup, "胸部")
        XCTAssertTrue(exercise.recordsMachineAssistance)
        XCTAssertEqual(snapshot.volumeUnit, .count)
        XCTAssertEqual(snapshot.equipmentSnapshot, "辅助引体机")
        XCTAssertEqual(snapshot.muscleGroup, "胸部")
        XCTAssertTrue(snapshot.recordsMachineAssistance)

        let volumes = TrainingMetrics.volumeTotals(for: logs, sessionExercises: [snapshot])
        XCTAssertEqual(volumes[.count], 56)
        XCTAssertEqual(volumes[.kilogram], 0)
        XCTAssertEqual(logs.map(\.id), originalLogIDs)
        XCTAssertEqual(logs.map(\.actualWeight), [37.5, 34.38, 31.25, 28.13, 37.5])
        XCTAssertEqual(logs.map(\.actualReps), [14, 12, 10, 8, 12])
        XCTAssertEqual(logs.map(\.completedAt), originalCompletedAt)

        // Second run must be a strict no-op.
        let updatedAtAfterFirstRun = exercise.updatedAt
        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(exercise.updatedAt, updatedAtAfterFirstRun)

        // Historical assistance editing works on reconciled 辅助下压 snapshot.
        try HistoricalWorkoutService.saveMachineAssistance(
            sessionID: session.id,
            snapshotID: snapshot.id,
            edits: [.init(setID: logs[0].id, originalWeight: 37.5, weight: 34.38)],
            in: context
        )
        XCTAssertEqual(logs[0].actualWeight, 34.38)
    }

    func testAssistedDipReconciliationDefersDuringInProgressWorkout() throws {
        let schema = Schema([Exercise.self, WorkoutSession.self, SessionExercise.self])
        let container = try ModelContainer(for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext
        let exercise = Exercise(
            id: MachineAssistance.assistedDipExerciseID,
            name: MachineAssistance.assistedDipRawName,
            muscleGroup: "其他",
            equipment: "自重",
            isBuiltIn: false,
            volumeUnit: .kilogram
        )
        let activeSession = WorkoutSession(templateName: "进行中", plannedDate: .now, startedAt: .now, status: .inProgress)
        context.insert(exercise)
        context.insert(activeSession)
        try context.save()

        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        XCTAssertEqual(exercise.volumeUnit, .kilogram)
        XCTAssertEqual(exercise.equipment, "自重")
        XCTAssertEqual(exercise.muscleGroup, "其他")
    }

    func testAssistedPullUpAndAssistedDipHaveDistinctExactArtworksAndTechniqueGuides() throws {
        let pullUpArtwork = try XCTUnwrap(
            ExerciseArtworkView.resolvedImage(exerciseID: MachineAssistance.exerciseID, name: "Assisted Pull-up")
        )
        let pullUpDisplayArtwork = try XCTUnwrap(
            ExerciseArtworkView.resolvedImage(exerciseID: MachineAssistance.exerciseID, name: "辅助引体向上")
        )
        let dipArtwork = try XCTUnwrap(
            ExerciseArtworkView.resolvedImage(exerciseID: MachineAssistance.assistedDipExerciseID, name: "辅助下压")
        )

        XCTAssertEqual(pullUpArtwork.pngData(), pullUpDisplayArtwork.pngData())
        XCTAssertNotEqual(pullUpArtwork.pngData(), dipArtwork.pngData())
        XCTAssertNil(ExerciseArtworkView.resolvedImage(exerciseID: UUID(), name: "辅助下压"))
        XCTAssertNil(ExerciseArtworkView.resolvedImage(exerciseID: MachineAssistance.assistedDipExerciseID, name: "辅助下压改名"))
        XCTAssertNil(ExerciseArtworkView.resolvedImage(exerciseID: MachineAssistance.assistedDipExerciseID, name: "辅助引体向上"))

        let dipGuide = try XCTUnwrap(
            ExerciseTechniqueCatalog.bundledPersonalEntry(
                id: MachineAssistance.assistedDipExerciseID,
                rawName: "辅助下压",
                equipment: "辅助引体机"
            )?.guide
        )
        XCTAssertFalse(dipGuide.steps.isEmpty)
        XCTAssertFalse(dipGuide.details.isEmpty)
        XCTAssertFalse(dipGuide.cautions.isEmpty)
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
