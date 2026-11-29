import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class ActivePlanRemainingEditTests: XCTestCase {
    func testTargetEditPreservesRecordedGroupsAndOriginalPlan() throws {
        let fixture = try Fixture()
        let review = try fixture.review()
        let expected = fixture.rows.prefix(4).map(WorkoutExerciseReplacementReview.SetState.init)
        let previousPlans = fixture.move.plannedSets
        let original = fixture.templateItem.plannedSetsJSON
        let scheduleSnapshot = fixture.schedule.planSnapshotJSON

        try WorkoutService.saveRemainingPlan(
            .init(order: review.movements.map(\.id),
                targets: [fixture.rows[4].id: .init(weight: 28, reps: 9),
                          fixture.rows[5].id: .init(weight: 25, reps: 7)], replacement: nil),
            expected: review, in: fixture.context)

        XCTAssertEqual(fixture.rows.prefix(4).map(WorkoutExerciseReplacementReview.SetState.init), expected)
        XCTAssertEqual(Array(fixture.move.plannedSets.prefix(4)), Array(previousPlans.prefix(4)))
        XCTAssertEqual(fixture.rows[4].targetWeight, 28)
        XCTAssertEqual(fixture.rows[4].targetReps, 9)
        XCTAssertEqual(fixture.rows[4].actualWeight, 29)
        XCTAssertEqual(fixture.rows[4].actualReps, 14)
        XCTAssertEqual(fixture.rows[4].actualEntrySource, .history)
        XCTAssertEqual(fixture.move.plannedSets[4].id, previousPlans[4].id)
        XCTAssertEqual(fixture.move.plannedSets[4].prescription?.repsLower, 9)
        XCTAssertEqual(fixture.move.plannedSets[4].prescription?.repsUpper, 9)
        XCTAssertEqual(fixture.move.plannedSets[4].prescription?.label, previousPlans[4].prescription?.label)
        XCTAssertEqual(fixture.rows[5].actualReps, 7)
        XCTAssertEqual(fixture.rows[5].actualWeight, 0)
        XCTAssertTrue(fixture.rows[5].isActualWeightBlank)
        XCTAssertEqual(fixture.schedule.planSnapshotJSON, scheduleSnapshot)
        XCTAssertEqual(fixture.templateItem.plannedSetsJSON, original)
    }

    func testReplacementRetainsRecordedRowsAndStartsNewRowsAsDraftTargets() throws {
        let fixture = try Fixture()
        let review = try fixture.review()
        let originalPlans = fixture.move.plannedSetsJSON
        let protected = fixture.rows.prefix(4).map(WorkoutExerciseReplacementReview.SetState.init)
        let sourceHistoryID = fixture.rows[4].sourceHistorySetID
        let originalSchedule = ScheduleManagementState(fixture.schedule)

        try WorkoutService.saveRemainingPlan(fixture.replacement(review), expected: review, in: fixture.context)

        XCTAssertEqual(fixture.rows.prefix(4).map(WorkoutExerciseReplacementReview.SetState.init), protected)
        XCTAssertEqual(fixture.move.plannedSetsJSON, originalPlans)
        XCTAssertEqual(fixture.rows[4].sourceHistorySetID, sourceHistoryID)
        XCTAssertEqual(fixture.rows[4].actualWeight, 29)
        XCTAssertNotNil(fixture.rows[4].reductionOrder)
        XCTAssertNotNil(fixture.rows[5].reductionOrder)
        XCTAssertEqual(fixture.move.targetSets, 3)
        XCTAssertEqual(ScheduleManagementState(fixture.schedule), originalSchedule)
        let allMoves = try fixture.context.fetch(FetchDescriptor<SessionExercise>())
        let newMove = try XCTUnwrap(allMoves.first(where: { $0.exerciseID == fixture.newExercise.id }))
        XCTAssertNil(newMove.exerciseStartedAt)
        let newGroups = try fixture.context.fetch(FetchDescriptor<SetLog>()).filter { $0.sessionExerciseID == newMove.id }
        XCTAssertEqual(newGroups.count, 2)
        XCTAssertTrue(newGroups.allSatisfy { $0.targetWeight == 10 && $0.targetReps == 12
            && $0.actualEntrySource == .plan && !$0.isCompleted && $0.startedAt == nil && $0.sourceHistorySetID == nil })
    }

    func testStaleReviewAndSaveFailureDoNotChangeSessionOrSchedule() throws {
        struct SaveFailure: Error {}
        let fixture = try Fixture()
        let stale = try fixture.review()
        fixture.rows[4].actualWeight = 31
        fixture.rows[4].actualEntrySource = .manual
        try fixture.context.save()
        let fresh = try fixture.review()
        let beforeSchedule = ScheduleManagementState(fixture.schedule)

        XCTAssertThrowsError(try WorkoutService.saveRemainingPlan(fixture.replacement(stale),
            expected: stale, in: fixture.context))
        XCTAssertEqual(try fixture.review(), fresh)
        XCTAssertThrowsError(try WorkoutService.saveRemainingPlan(fixture.replacement(fresh),
            expected: fresh, in: fixture.context, save: { _ in throw SaveFailure() }))
        XCTAssertEqual(try fixture.review(), fresh)
        XCTAssertEqual(ScheduleManagementState(fixture.schedule), beforeSchedule)
        XCTAssertFalse(fixture.context.hasChanges)
    }

    func testOnlyMovableExercisesChangeOrder() throws {
        let fixture = try Fixture()
        let pendingMoves = (1...2).map { order in
            let item = SessionExercise(sessionID: fixture.session.id, exerciseID: UUID(), exerciseName: "动作 \(order)",
                order: order, targetSets: 1, minReps: 10, maxReps: 10, targetWeight: 10, restSeconds: 90)
            fixture.context.insert(item)
            fixture.context.insert(SetLog(sessionID: fixture.session.id, sessionExerciseID: item.id,
                exerciseID: item.exerciseID, setNumber: 1, targetWeight: 10, targetReps: 10,
                actualWeight: 10, actualReps: 10, actualEntrySource: .plan))
            return item
        }
        try fixture.context.save()
        let review = try fixture.review()
        XCTAssertThrowsError(try WorkoutService.saveRemainingPlan(.init(
            order: [pendingMoves[0].id, fixture.move.id, pendingMoves[1].id], targets: [:], replacement: nil),
            expected: review, in: fixture.context))
        try WorkoutService.saveRemainingPlan(.init(
            order: [fixture.move.id, pendingMoves[1].id, pendingMoves[0].id], targets: [:], replacement: nil),
            expected: review, in: fixture.context)
        XCTAssertEqual(try fixture.review().movements.map(\.id), [fixture.move.id, pendingMoves[1].id, pendingMoves[0].id])
        XCTAssertEqual(fixture.move.order, 0)
    }

    func testStaleInAnotherContextCannotReplaceNewlyEnteredActual() throws {
        let fixture = try Fixture()
        let groupID = fixture.rows[4].id
        let review = try fixture.review()
        let other = ModelContext(fixture.container)
        let entered = try XCTUnwrap(other.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.id == groupID })).first)
        entered.actualWeight = 33
        entered.actualEntrySource = .manual
        try other.save()

        XCTAssertThrowsError(try WorkoutService.saveRemainingPlan(fixture.replacement(review),
            expected: review, in: fixture.context))
        let reopened = ModelContext(fixture.container)
        let stored = try XCTUnwrap(reopened.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.id == groupID })).first)
        XCTAssertEqual(stored.actualWeight, 33)
        XCTAssertEqual(stored.actualEntrySource, .manual)
        XCTAssertNil(stored.reductionOrder)
        XCTAssertEqual(try reopened.fetchCount(FetchDescriptor<SessionExercise>()), 1)
    }

    @MainActor
    private struct Fixture {
        let container: ModelContainer
        var context: ModelContext { container.mainContext }
        let schedule: ScheduledWorkout
        let session: WorkoutSession
        let move: SessionExercise
        let templateItem: TemplateExercise
        let newExercise: Exercise
        let rows: [SetLog]

        init() throws {
            let schema = Schema([Exercise.self, WorkoutTemplate.self, TemplateExercise.self, ScheduledWorkout.self,
                WorkoutSession.self, SessionExercise.self, SetLog.self, BodyMeasurement.self])
            container = try ModelContainer(for: schema,
                configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
            let db = container.mainContext
            let date = Date(timeIntervalSince1970: 1_700_000_000)
            let exercise = Exercise(name: "原动作", muscleGroup: "胸部", equipment: "哑铃")
            newExercise = Exercise(name: "替换动作", muscleGroup: "胸部", equipment: "器械")
            let plans = (1...6).map { index in
                WorkoutSetPlan(weight: 24, reps: 8,
                    prescription: .init(label: "处方 \(index)", repsLower: 8, repsUpper: 10,
                        rirLower: 2, rirUpper: 3, restLowerSeconds: 45, restUpperSeconds: 90))
            }
            let template = WorkoutTemplate(name: "测试课", weekday: 4)
            templateItem = TemplateExercise(templateID: template.id, exerciseID: exercise.id, order: 0,
                targetSets: 6, minReps: 8, maxReps: 10, targetWeight: 24, restSeconds: 90, plannedSets: plans)
            schedule = ScheduledWorkout(templateID: template.id, templateName: template.name, plannedDate: date, status: .inProgress)
            schedule.planSnapshot = [
                .init(id: templateItem.id, exerciseID: exercise.id, exerciseName: exercise.name, muscleGroup: exercise.muscleGroup,
                    equipment: exercise.equipment, exerciseNotes: "", referenceURL: "", volumeUnit: .kilogram,
                    order: 0, targetSets: 6, minReps: 8, maxReps: 10, targetWeight: 24, restSeconds: 90,
                    plannedSets: plans, planPattern: .fixed, patternSource: .exerciseOverride)
            ]
            session = WorkoutSession(scheduledWorkoutID: schedule.id, templateID: template.id,
                templateName: template.name, plannedDate: date, startedAt: date)
            move = SessionExercise(sessionID: session.id, exerciseID: exercise.id, exerciseName: exercise.name, order: 0,
                targetSets: 5, minReps: 8, maxReps: 10, targetWeight: 24, restSeconds: 90, plannedSets: plans,
                exerciseStartedAt: date)
            move.hasManuallyReducedSets = true
            let id = session.id, movementID = move.id
            let sources: [WorkoutActualEntrySource] = [.manual, .manual, .plan, .plan, .history, .blank]
            rows = sources.enumerated().map { index, source in
                SetLog(sessionID: id, sessionExerciseID: movementID, exerciseID: exercise.id,
                    setNumber: index + 1, targetWeight: 24, targetReps: 8,
                    actualWeight: [24, 25, 24, 24, 29, 0][index], actualReps: index == 4 ? 14 : 8,
                    rir: index == 0 ? 2 : nil, isCompleted: index == 0, startedAt: index == 2 ? date : nil,
                    completedAt: index == 0 ? date : nil, restDurationSeconds: index == 0 ? 62 : nil,
                    actualEntrySource: source, sourceHistorySetID: index == 4 ? UUID() : nil)
            }
            rows[3].reductionOrder = 1
            db.insert(exercise)
            db.insert(newExercise)
            db.insert(template)
            db.insert(templateItem)
            db.insert(schedule)
            db.insert(session)
            db.insert(move)
            rows.forEach(db.insert)
            try db.save()
        }

        func review() throws -> ActiveRemainingPlan {
            try WorkoutService.reviewRemainingPlan(sessionID: session.id, in: context)
        }

        func replacement(_ review: ActiveRemainingPlan) -> ActiveRemainingPlanChanges {
            .init(order: review.movements.map(\.id), targets: [:],
                replacement: .init(movementID: move.id, exerciseID: newExercise.id,
                    configuration: .init(pattern: .fixed, plannedSets: [
                        .init(weight: 10, reps: 12), .init(weight: 10, reps: 12)
                    ], restSeconds: 90, previousDate: nil)))
        }
    }
}
