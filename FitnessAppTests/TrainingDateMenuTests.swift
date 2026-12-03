import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class TrainingDateMenuTests: XCTestCase {
    private func container() throws -> ModelContainer {
        let schema = Schema([Exercise.self, WorkoutTemplate.self, TemplateExercise.self,
            ScheduledWorkout.self, WorkoutSession.self, SessionExercise.self, SetLog.self,
            TrainingPreferenceRevision.self, TrainingProgramRevision.self, ProgramWorkoutLink.self,
            JumpRopeEntry.self, BodyMeasurement.self])
        return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
    }
    private var day: String { TrainingLocalDate.key(Date.now.startOfDay.addingDays(-1)) }
    private var plan: JumpRopeMenuPlan { .init(targetCount: nil, activeSeconds: 600, elapsedSeconds: 900, notes: "本人填写的间歇") }

    private func cardioSchedule(in context: ModelContext, on localDay: String? = nil) throws -> ScheduledWorkout {
        let exercise = Exercise(name: "固定单车", muscleGroup: "心肺", equipment: "单车", volumeUnit: .second)
        context.insert(exercise)
        let schedule = ScheduledWorkout(templateID: UUID(), templateName: "固定单车 · 稳定有氧35分钟 · R1",
            plannedDate: TrainingLocalDate.date(localDay ?? day)!, planSnapshot: [
                .init(exerciseID: exercise.id, exerciseName: exercise.name, muscleGroup: "心肺", equipment: "单车",
                    exerciseNotes: "原处方保留", referenceURL: "", volumeUnit: .second, order: 0,
                    targetSets: 1, minReps: 2_400, maxReps: 2_400, targetWeight: 0, restSeconds: 0,
                    plannedSets: [.init(weight: 0, reps: 2_400, actualDefaultPolicy: .blank)],
                    planPattern: .fixed, patternSource: .exerciseOverride)])
        context.insert(schedule); try context.save()
        return schedule
    }

    func testAppendingStrengthPreservesExistingAndCreatesIndependentSchedules() throws {
        let store = try container(), context = store.mainContext
        let exercise = Exercise(name: "测试深蹲", muscleGroup: "腿部", equipment: "杠铃")
        context.insert(exercise)
        let date = TrainingLocalDate.date(day)!
        let active = ScheduledWorkout(templateID: UUID(), templateName: "进行中", plannedDate: date, status: .inProgress)
        let completed = ScheduledWorkout(templateID: UUID(), templateName: "已完成", plannedDate: date, status: .completed)
        context.insert(active); context.insert(completed); try context.save()
        let input = DailyPlanExerciseInput(exerciseID: exercise.id, plannedSets: [.init(weight: 20, reps: 8)],
            planPattern: .fixed, patternSource: .exerciseOverride, restSeconds: 90)
        let one = try DailyPlanService.append(on: date, muscleGroups: ["腿部"], exercises: [input], in: context)
        let two = try DailyPlanService.append(on: date, muscleGroups: ["腿部"], exercises: [input], in: context)
        XCTAssertNotEqual(one.id, two.id); XCTAssertNotEqual(one.templateID, two.templateID)
        XCTAssertEqual(active.status, .inProgress); XCTAssertEqual(completed.status, .completed)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), 4)
        XCTAssertEqual(one.planSnapshot.first?.exerciseID, exercise.id)
        XCTAssertEqual(two.planSnapshot.first?.exerciseID, exercise.id)
        let siblingSnapshot = two.planSnapshotJSON
        let revised = DailyPlanExerciseInput(exerciseID: exercise.id, plannedSets: [.init(weight: 25, reps: 6)],
            planPattern: .fixed, patternSource: .exerciseOverride, restSeconds: 90)
        let updated = try DailyPlanService.update(scheduleID: one.id, muscleGroups: ["腿部"], exercises: [revised], in: context)
        XCTAssertEqual(updated.id, one.id)
        XCTAssertEqual(two.planSnapshotJSON, siblingSnapshot)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), 4)
        let sessionID = try WorkoutService.start(schedule: one, in: context)
        XCTAssertEqual(try WorkoutService.start(schedule: one, in: context), sessionID)
        XCTAssertThrowsError(try WorkoutService.start(schedule: two, in: context))
        XCTAssertEqual(two.status, .planned)
    }

    func testOutdoorAppendAndIdempotentRecordKeepUnknownTargetAndRejectLevel() throws {
        let store = try container(), context = store.mainContext
        let date = TrainingLocalDate.date(day)!
        let one = try CardioWorkoutService.append(date: date, exerciseID: CardioWorkoutService.outdoorCyclingID, name: nil, targetSeconds: nil, in: context)
        let two = try CardioWorkoutService.append(date: date, exerciseID: CardioWorkoutService.outdoorCyclingID, name: "亲子骑行", targetSeconds: 1800, in: context)
        XCTAssertNotEqual(one.id, two.id)
        XCTAssertTrue(TrainingDateMenuService.cardioScheduleIDs(schedules: [one, two], links: [], revisions: []).isSuperset(of: [one.id, two.id]))
        XCTAssertNil(CardioWorkoutPresentation.plan(one)?.durationSeconds)
        XCTAssertEqual(CardioWorkoutPresentation.plan(one)?.symbolName, "figure.outdoor.cycle")
        XCTAssertEqual(CardioWorkoutPresentation.plan(two)?.durationSeconds, 1800)
        XCTAssertThrowsError(try CardioWorkoutService.record(schedule: one, seconds: 900, level: 1, in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 0)
        let id = try CardioWorkoutService.record(schedule: one, seconds: 900, level: nil, in: context)
        XCTAssertEqual(try CardioWorkoutService.record(schedule: one, seconds: 900, level: nil, in: context), id)
        XCTAssertEqual(two.status, .planned)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 1)
    }

    func testLegacyStrengthReplacementPreservesAppendedCardio() throws {
        let store = try container(), context = store.mainContext
        let date = TrainingLocalDate.date(day)!
        let cardio = try CardioWorkoutService.append(date: date, exerciseID: CardioWorkoutService.outdoorCyclingID,
            name: nil, targetSeconds: nil, in: context)
        let snapshot = cardio.planSnapshotJSON
        let strength = Exercise(name: "测试深蹲", muscleGroup: "腿部", equipment: "杠铃")
        context.insert(strength); try context.save()
        let input = DailyPlanExerciseInput(exerciseID: strength.id, plannedSets: [.init(weight: 20, reps: 8)],
            planPattern: .fixed, patternSource: .exerciseOverride, restSeconds: 90)
        _ = try DailyPlanService.create(on: date, muscleGroups: ["腿部"], exercises: [input], replaceExistingPlans: true, in: context)
        XCTAssertEqual(cardio.status, .planned)
        XCTAssertEqual(cardio.planSnapshotJSON, snapshot)
        XCTAssertTrue(try context.fetch(FetchDescriptor<ScheduledWorkout>()).contains { $0.id == cardio.id })
    }

    func testOutdoorIdentityConflictDoesNotOverwriteCatalog() throws {
        let store = try container(), context = store.mainContext
        let conflict = Exercise(name: "户外骑行", muscleGroup: "心肺", equipment: "单车", volumeUnit: .second)
        context.insert(conflict); try context.save()
        XCTAssertThrowsError(try CardioWorkoutService.append(date: .now, exerciseID: CardioWorkoutService.outdoorCyclingID, name: nil, targetSeconds: nil, in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 1)
        XCTAssertEqual(conflict.equipment, "单车")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), 0)
    }

    func testCardioRecordsReportedDurationAndLevelOnceWithoutInventingClockOrLoad() throws {
        let store = try container(), context = store.mainContext
        let schedule = try cardioSchedule(in: context)
        let planBefore = schedule.planSnapshotJSON
        let id = try CardioWorkoutService.record(schedule: schedule, seconds: 2_100, level: 10, in: context)
        XCTAssertEqual(try CardioWorkoutService.record(schedule: schedule, seconds: 2_100, level: 10, in: context), id)
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first)
        let log = try XCTUnwrap(context.fetch(FetchDescriptor<SetLog>()).first)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SessionExercise>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SetLog>()), 1)
        XCTAssertFalse(session.isStartTimeKnown); XCTAssertNil(session.completedAt)
        XCTAssertNil(log.startedAt); XCTAssertNil(log.completedAt); XCTAssertNil(log.rir)
        XCTAssertEqual(session.cardioResistanceLevel, 10)
        XCTAssertEqual(log.actualReps, 2_100); XCTAssertEqual(log.targetReps, 2_400)
        XCTAssertEqual(log.actualWeight, 0); XCTAssertTrue(log.isActualWeightBlank)
        XCTAssertEqual(schedule.planSnapshotJSON, planBefore)
        XCTAssertEqual(schedule.status, .completed)
        let summary = try XCTUnwrap(CardioWorkoutPresentation.actual(session,
            exercises: context.fetch(FetchDescriptor<SessionExercise>()), logs: context.fetch(FetchDescriptor<SetLog>())))
        XCTAssertEqual(summary.title, "固定单车")
        XCTAssertEqual(summary.label, "35 分钟 · Level 10")
        XCTAssertEqual(summary.symbolName, "figure.indoor.cycle")
    }

    func testCardioEditChangesSameActualAndKeepsSiblingAndTargets() throws {
        let store = try container(), context = store.mainContext
        let schedule = try cardioSchedule(in: context)
        let sibling = ScheduledWorkout(templateID: UUID(), templateName: "保留力量", plannedDate: TrainingLocalDate.date(day)!)
        context.insert(sibling); try context.save()
        let originalPlan = schedule.planSnapshotJSON
        let id = try CardioWorkoutService.record(schedule: schedule, seconds: 2_100, level: 10, in: context)
        XCTAssertThrowsError(try CardioWorkoutService.record(schedule: schedule, seconds: 1_800, level: 8, in: context))
        XCTAssertEqual(try CardioWorkoutService.record(schedule: schedule, seconds: 1_800, level: nil, editingSessionID: id, in: context), id)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).first?.actualReps, 1_800)
        XCTAssertNil(try context.fetch(FetchDescriptor<WorkoutSession>()).first?.cardioResistanceLevel)
        XCTAssertEqual(sibling.status, .planned); XCTAssertEqual(schedule.planSnapshotJSON, originalPlan)
    }

    func testScheduleArtworkRecognizesEllipticalWithoutChangingRecordEligibilityOrSnapshot() {
        let schedule = ScheduledWorkout(templateID: UUID(), templateName: "椭圆机间歇 · R1 · 30分钟",
            plannedDate: TrainingLocalDate.date(day)!, planSnapshot: [
                .init(exerciseID: UUID(), exerciseName: "椭圆机间歇", muscleGroup: "全身", equipment: "椭圆机",
                    exerciseNotes: "完整原处方", referenceURL: "", volumeUnit: .second, order: 0,
                    targetSets: 1, minReps: 1_800, maxReps: 1_800, targetWeight: 0, restSeconds: 0,
                    plannedSets: [.init(weight: 0, reps: 1_800, actualDefaultPolicy: .blank)],
                    planPattern: .fixed, patternSource: .exerciseOverride)])
        let original = schedule.planSnapshotJSON
        XCTAssertEqual(TrainingWorkoutPresentation.upcoming(schedule).symbolName, "figure.elliptical")
        XCTAssertNil(CardioWorkoutPresentation.plan(schedule), "图标不应改变原计时服务资格")
        XCTAssertEqual(schedule.planSnapshotJSON, original)
        schedule.templateName = "有氧安排"
        XCTAssertEqual(TrainingWorkoutPresentation.upcoming(schedule).symbolName, "figure.elliptical")
        XCTAssertEqual(schedule.planSnapshotJSON, original)
    }

    func testArtworkUsesPrimaryStrengthTitleBeforeIncidentalCardio() {
        for name in ["下肢综合＋腹 · 椭圆机热身", "下肢后链＋核心 · R2", "深蹲与硬拉"] {
            XCTAssertEqual(TrainingWorkoutPresentation.upcoming(name).symbolName, "figure.strengthtraining.functional")
        }
        XCTAssertEqual(TrainingWorkoutPresentation.upcoming("背部＋二头 · 单车缓和").symbolName, "dumbbell")
        XCTAssertEqual(TrainingWorkoutPresentation.upcoming("跳绳间歇").symbolName, "figure.jumprope")
        XCTAssertEqual(TrainingWorkoutPresentation.upcoming("固定单车 · 稳定有氧").symbolName, "figure.indoor.cycle")
        XCTAssertEqual(TrainingWorkoutPresentation.upcoming("靠背单车").symbolName, "figure.indoor.cycle")
        XCTAssertEqual(TrainingWorkoutPresentation.upcoming("快走").symbolName, "figure.walk")
        XCTAssertEqual(TrainingWorkoutPresentation.upcoming("跑步").symbolName, "figure.run")
    }

    func testCardioRejectsFutureInvalidAndStrengthInputsBeforeWriting() throws {
        let store = try container(), context = store.mainContext
        let schedule = try cardioSchedule(in: context)
        let future = try cardioSchedule(in: context, on: TrainingLocalDate.key(.now.addingDays(1)))
        for (item, seconds, level) in [(schedule, 0, 10.0), (schedule, 2_100, Double.nan), (schedule, 2_100, -1.0), (future, 2_100, 10.0)] {
            XCTAssertThrowsError(try CardioWorkoutService.record(schedule: item, seconds: seconds, level: level, in: context))
        }
        XCTAssertNil(CardioWorkoutPresentation.symbol(name: "平板支撑", muscle: "核心", equipment: "垫子", unit: .second))
        XCTAssertNil(CardioWorkoutPresentation.symbol(name: "跳绳", muscle: "心肺", equipment: "跳绳", unit: .second))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 0)
        XCTAssertEqual(schedule.status, .planned); XCTAssertEqual(future.status, .planned)
    }

    func testLegacyCombinedCardioSnapshotDisambiguatesSymbolFromTitleWithoutMutatingSnapshot() throws {
        let plannedDate = try XCTUnwrap(TrainingLocalDate.date(day))
        func makeSchedule(templateName: String, exerciseName: String = "轻松单车／椭圆机",
                          equipment: String = "单车或椭圆机") -> ScheduledWorkout {
            ScheduledWorkout(templateID: UUID(), templateName: templateName, plannedDate: plannedDate, planSnapshot: [
                .init(exerciseID: ExerciseCatalogService.legacyCombinedCardioID, exerciseName: exerciseName,
                      muscleGroup: "心肺", equipment: equipment, exerciseNotes: "稳定有氧", referenceURL: "",
                      volumeUnit: .second, order: 0, targetSets: 1, minReps: 1_800, maxReps: 1_800,
                      targetWeight: 0, restSeconds: 0,
                      plannedSets: [.init(weight: 0, reps: 1_800, actualDefaultPolicy: .blank)],
                      planPattern: .fixed, patternSource: .exerciseOverride)
            ])
        }
        func makeActual(templateName: String, exerciseName: String = "轻松单车／椭圆机",
                        equipment: String = "单车或椭圆机", seconds: Int = 2_100, level: Double? = 12)
        -> (WorkoutSession, SessionExercise, SetLog) {
            let session = WorkoutSession(templateName: templateName, plannedDate: plannedDate,
                startedAt: plannedDate, isStartTimeKnown: false, status: .completed)
            session.cardioResistanceLevel = level
            let snapshot = SessionExercise(sessionID: session.id, exerciseID: ExerciseCatalogService.legacyCombinedCardioID,
                exerciseName: exerciseName, order: 0, targetSets: 1, minReps: 1_800, maxReps: 1_800,
                targetWeight: 0, restSeconds: 0, muscleGroup: "心肺", volumeUnit: .second,
                equipmentSnapshot: equipment)
            let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID,
                setNumber: 1, targetWeight: 0, targetReps: 1_800, actualWeight: 0, actualReps: seconds,
                isCompleted: true, actualEntrySource: .manual, actualWeightIsBlank: true)
            return (session, snapshot, log)
        }

        // AC-01: Legacy combined snapshot + explicit cycling title -> indoor cycle without mutating snapshot.
        let bikeSchedule = makeSchedule(templateName: "固定单车连续骑行 · 30分钟")
        let snapshotJSONBefore = bikeSchedule.planSnapshotJSON
        let bikePlan = try XCTUnwrap(CardioWorkoutPresentation.plan(bikeSchedule))
        XCTAssertEqual(bikePlan.title, "固定单车连续骑行")
        XCTAssertEqual(bikePlan.symbolName, "figure.indoor.cycle")
        XCTAssertEqual(bikeSchedule.planSnapshotJSON, snapshotJSONBefore)

        let (bikeSession, bikeSnapshot, bikeLog) = makeActual(templateName: "固定单车连续骑行 · 30分钟")
        let bikeActual = try XCTUnwrap(CardioWorkoutPresentation.actual(bikeSession, exercises: [bikeSnapshot], logs: [bikeLog]))
        XCTAssertEqual(bikeActual.title, "固定单车连续骑行")
        XCTAssertEqual(bikeActual.symbolName, "figure.indoor.cycle")
        XCTAssertEqual(bikeActual.label, "35 分钟 · Level 12")
        XCTAssertEqual(bikeSnapshot.exerciseName, "轻松单车／椭圆机")
        XCTAssertEqual(bikeSnapshot.equipmentSnapshot, "单车或椭圆机")

        // AC-02: Explicit elliptical title stays elliptical; ambiguous/generic titles keep fallback & eligibility.
        let ellipticalSchedule = makeSchedule(templateName: "椭圆机连续训练 · 30分钟")
        XCTAssertEqual(CardioWorkoutPresentation.plan(ellipticalSchedule)?.symbolName, "figure.elliptical")
        let (ellipticalSession, ellipticalSnapshot, ellipticalLog) = makeActual(templateName: "椭圆机连续训练 · 30分钟", level: nil)
        XCTAssertEqual(CardioWorkoutPresentation.actual(ellipticalSession, exercises: [ellipticalSnapshot], logs: [ellipticalLog])?.symbolName, "figure.elliptical")

        for ambiguousTitle in ["单车／椭圆机 · Zone 2", "稳定有氧 · 40分钟"] {
            let schedule = makeSchedule(templateName: ambiguousTitle)
            XCTAssertEqual(CardioWorkoutPresentation.plan(schedule)?.symbolName, "figure.elliptical")
            let (session, snapshot, log) = makeActual(templateName: ambiguousTitle, level: nil)
            XCTAssertEqual(CardioWorkoutPresentation.actual(session, exercises: [snapshot], logs: [log])?.symbolName, "figure.elliptical")
        }

        // Combined equipment with generic exercise name & cycling keyword in secondary title segment.
        let secondarySegmentBike = makeSchedule(templateName: "稳定有氧 · 固定单车30分钟", exerciseName: "稳定有氧")
        XCTAssertEqual(CardioWorkoutPresentation.plan(secondarySegmentBike)?.symbolName, "figure.indoor.cycle")

        // Standalone exercises keep their own symbol even when templateName is generic.
        for (exerciseName, equipment, expected) in [
            ("室内单车骑行", "固定单车", "figure.indoor.cycle"),
            ("单车有氧", "固定单车", "figure.indoor.cycle"),
            ("椭圆机", "椭圆机", "figure.elliptical"),
            ("户外骑行", "自行车", "figure.outdoor.cycle")
        ] {
            let schedule = makeSchedule(templateName: "周五有氧", exerciseName: exerciseName, equipment: equipment)
            XCTAssertEqual(CardioWorkoutPresentation.plan(schedule)?.symbolName, expected)
            let (session, snapshot, log) = makeActual(templateName: "周五有氧", exerciseName: exerciseName, equipment: equipment, level: nil)
            XCTAssertEqual(CardioWorkoutPresentation.actual(session, exercises: [snapshot], logs: [log])?.symbolName, expected)
        }
    }

    func testPlanningRopePreservesStrengthAndLegacyActualWithoutInventingCompletion() throws {
        let store = try container(), context = store.mainContext
        let strength = ScheduledWorkout(templateID: UUID(), templateName: "力量原计划", plannedDate: TrainingLocalDate.date(day)!)
        let legacy = JumpRopeEntry(count: nil, durationSeconds: 480, date: TrainingLocalDate.date(day)!)
        context.insert(strength); context.insert(legacy); try context.save()
        let rope = try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: day, in: context)
        XCTAssertEqual(TrainingScheduleDate.localDay(rope), day)
        XCTAssertEqual(rope.status, .planned)
        XCTAssertEqual(rope.jumpRopePlan, plan)
        XCTAssertEqual(strength.status, .planned)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<JumpRopeEntry>()), 1)
        XCTAssertNil(legacy.scheduledWorkoutID)
        XCTAssertNil(legacy.count)
        XCTAssertNil(legacy.activeDurationSeconds)
        XCTAssertEqual(legacy.durationSeconds, 480)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 0)
    }

    func testInvalidPlanLeavesStoreUntouched() throws {
        let store = try container(), context = store.mainContext
        XCTAssertThrowsError(try TrainingDateMenuService.saveJumpRopePlan(
            .init(targetCount: nil, activeSeconds: 900, elapsedSeconds: 600, notes: ""), localDay: day, in: context))
        XCTAssertThrowsError(try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: "invalid", in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutTemplate>()), 0)
    }

    func testNewRopeKeepsScheduledCivilDayAcrossZonesWhileLegacyOwnershipStaysUnknown() throws {
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-15T15:30:00Z"))
        let schedule = ScheduledWorkout(templateID: UUID(), templateName: "跳绳", plannedDate: instant)
        schedule.plannedLocalDay = "2026-10-15"
        let linked = JumpRopeEntry(count: nil, activeDurationSeconds: 600, date: instant)
        linked.scheduledWorkoutID = schedule.id
        let legacy = JumpRopeEntry(count: nil, durationSeconds: 600, date: instant)
        let zone = try XCTUnwrap(TimeZone(identifier: "Australia/Sydney"))
        XCTAssertEqual(TrainingJumpRopeDate.localDay(linked, schedules: [schedule], timeZone: zone), "2026-10-15")
        XCTAssertEqual(TrainingJumpRopeDate.localDay(legacy, schedules: [schedule], timeZone: zone), "2026-10-16")
        XCTAssertNil(legacy.scheduledWorkoutID)
        XCTAssertEqual(TrainingDaySummary(localDay: "2026-10-15", schedules: [schedule], sessions: [],
            jumpRopeEntries: [linked, legacy], timeZone: zone).jumpRopeEntries.map(\.id), [linked.id])
    }

    func testExcludedScheduleStillOwnsLegacyActualDatesAcrossViewerTimezones() throws {
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-15T15:30:00Z"))
        let zone = try XCTUnwrap(TimeZone(identifier: "Australia/Sydney"))
        let schedule = ScheduledWorkout(templateID: UUID(), templateName: "保留旧来源", plannedDate: instant)
        schedule.plannedLocalDay = "2026-10-15"
        schedule.plannedTimeZoneIdentifier = "Asia/Shanghai"
        let actual = WorkoutSession(scheduledWorkoutID: schedule.id, templateName: "历史实际",
            plannedDate: instant, startedAt: instant, isStartTimeKnown: false, status: .completed)
        actual.trainingLocalDay = nil
        actual.trainingTimeZoneIdentifier = nil
        let rope = JumpRopeEntry(count: nil, activeDurationSeconds: 600, date: instant)
        rope.scheduledWorkoutID = schedule.id
        let summary = TrainingDaySummary(localDay: "2026-10-15", schedules: [schedule], sessions: [actual],
            jumpRopeEntries: [rope], excludedScheduleIDs: [schedule.id], timeZone: zone)
        XCTAssertEqual(summary.recordedSessions.map(\.id), [actual.id])
        XCTAssertEqual(summary.jumpRopeEntries.map(\.id), [rope.id])
        XCTAssertTrue(summary.hasActualRecords); XCTAssertEqual(summary.pendingScheduleCount, 0)
        let nextDay = TrainingDaySummary(localDay: "2026-10-16", schedules: [schedule], sessions: [actual],
            jumpRopeEntries: [rope], excludedScheduleIDs: [schedule.id], timeZone: zone)
        XCTAssertFalse(nextDay.hasActualRecords)
        actual.status = .inProgress
        let active = TrainingDaySummary(localDay: "2026-10-15", schedules: [schedule], sessions: [actual],
            excludedScheduleIDs: [schedule.id], timeZone: zone)
        XCTAssertEqual(active.activeSessions.map(\.id), [actual.id])
        XCTAssertEqual(active.feedback.tone, .purple)
        XCTAssertNil(actual.trainingLocalDay); XCTAssertNil(actual.trainingTimeZoneIdentifier)
        XCTAssertEqual(actual.startedAt, instant); XCTAssertEqual(rope.date, instant)
        XCTAssertEqual(schedule.plannedLocalDay, "2026-10-15")
        XCTAssertEqual(schedule.status, .planned)
    }

    func testVoluntarySkippedRopeCanRestoreAndBeSupplementedWithoutLosingItsPlan() throws {
        let store = try container(), context = store.mainContext
        let schedule = try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: day, in: context)
        _ = try ScheduleService.skipManaged(schedule, reason: "今天主动休息", in: context)
        XCTAssertEqual(schedule.status, .skipped)
        XCTAssertTrue(ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: [schedule]).isEmpty)
        _ = try ScheduleService.restoreManaged(schedule, in: context)
        XCTAssertEqual(schedule.status, .planned); XCTAssertEqual(schedule.jumpRopePlan, plan)
        _ = try ScheduleService.skipManaged(schedule, reason: "保留补录入口", in: context)
        let result = try WellnessToolService.recordJumpRope(count: 800, activeDurationSeconds: nil,
            elapsedDurationSeconds: nil, at: TrainingScheduleDate.displayDate(schedule),
            scheduledWorkoutID: schedule.id, in: context)
        let entry = try XCTUnwrap(context.fetch(FetchDescriptor<JumpRopeEntry>()).first)
        XCTAssertEqual(entry.id, result.recordID); XCTAssertEqual(entry.scheduledWorkoutID, schedule.id)
        XCTAssertEqual(entry.count, 800); XCTAssertEqual(schedule.status, .completed)
        XCTAssertEqual(schedule.jumpRopePlan, plan)
    }

    func testRecordingCompletesOnlySelectedRopeAndRetainsUnknownCountAndTargets() throws {
        let store = try container(), context = store.mainContext
        let selected = try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: day, in: context)
        let sibling = try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: day, in: context)
        let strength = ScheduledWorkout(templateID: UUID(), templateName: "力量", plannedDate: TrainingLocalDate.date(day)!)
        context.insert(strength); try context.save()
        let id = try TrainingDateMenuService.recordJumpRope(schedule: selected, count: nil, active: 540,
            elapsed: 840, at: TrainingLocalDate.date(day)!, in: context)
        let entry = try XCTUnwrap(context.fetch(FetchDescriptor<JumpRopeEntry>()).first)
        XCTAssertEqual(entry.id, id)
        XCTAssertEqual(entry.scheduledWorkoutID, selected.id)
        XCTAssertNil(entry.count)
        XCTAssertEqual(entry.activeDurationSeconds, 540)
        XCTAssertEqual(entry.elapsedDurationSeconds, 840)
        XCTAssertEqual(selected.jumpRopePlan, plan)
        XCTAssertEqual(selected.status, .completed)
        XCTAssertEqual(sibling.status, .planned)
        XCTAssertEqual(strength.status, .planned)
        XCTAssertThrowsError(try TrainingDateMenuService.recordJumpRope(schedule: selected, count: 123,
            active: nil, elapsed: nil, at: TrainingLocalDate.date(day)!, in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<JumpRopeEntry>()), 1)
    }

    func testWrongDayWrongProjectAndFutureRecordsAreRejectedBeforeWriting() throws {
        let store = try container(), context = store.mainContext
        let rope = try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: day, in: context)
        let future = TrainingLocalDate.key(Date.now.addingDays(2))
        let futureRope = try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: future, in: context)
        let strength = ScheduledWorkout(templateID: UUID(), templateName: "跳绳名称但不是跳绳处方", plannedDate: TrainingLocalDate.date(day)!)
        context.insert(strength); try context.save()
        for (schedule, date) in [(rope, TrainingLocalDate.date(day)!.addingDays(-1)),
                                  (futureRope, TrainingLocalDate.date(future)!), (strength, TrainingLocalDate.date(day)!)] {
            XCTAssertThrowsError(try TrainingDateMenuService.recordJumpRope(schedule: schedule,
                count: nil, active: 600, elapsed: nil, at: date, in: context))
            XCTAssertEqual(schedule.status, .planned)
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<JumpRopeEntry>()), 0)
    }

    func testEditingStrengthPreservesPendingAndCompletedRopeProjects() throws {
        let store = try container(), context = store.mainContext
        let pending = try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: day, in: context)
        let done = try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: day, in: context)
        _ = try TrainingDateMenuService.recordJumpRope(schedule: done, count: 800, active: nil,
            elapsed: nil, at: TrainingLocalDate.date(day)!, in: context)
        let exercise = Exercise(name: "测试卧推", muscleGroup: "胸部", equipment: "测试器械")
        context.insert(exercise); try context.save()
        _ = try DailyPlanService.create(on: TrainingLocalDate.date(day)!, muscleGroups: ["胸部"],
            exercises: [.init(exerciseID: exercise.id, plannedSets: [.init(weight: 40, reps: 10)], planPattern: .fixed, restSeconds: 90)],
            replaceExistingPlans: true, in: context)
        XCTAssertEqual(pending.status, .planned)
        XCTAssertEqual(done.status, .completed)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), 3)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<JumpRopeEntry>()), 1)
    }

    func testRescheduleCalendarShortBadgesAndOccupancyClassification() throws {
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "胸部专项＋三头＋核心 · 32组"), "胸")
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "背部专项＋二头＋核心 · 32组"), "背")
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "肩部专项 · 24组"), "肩")
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "室内单车骑行 · 30分钟"), "单车")
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "椭圆机 · 30分钟"), "椭圆")
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "上肢综合 · 32组"), "综合")
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "下肢前链＋核心"), "前链")
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "下肢后链＋核心"), "后链")
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "下肢综合＋核心"), "腿综")
        XCTAssertEqual(RescheduleDayItem.shortBadge(for: "跳绳 · 30分钟"), "跳绳")

        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        func makeDay(_ key: String) throws -> Date { try XCTUnwrap(TrainingLocalDate.date(key, timeZone: shanghai)) }

        let backSchedule = ScheduledWorkout(templateID: UUID(), templateName: "背部专项＋二头＋核心 · 32组", plannedDate: try makeDay("2026-12-01"))
        backSchedule.plannedLocalDay = "2026-12-01"
        backSchedule.status = .completed
        let backSession = WorkoutSession(scheduledWorkoutID: backSchedule.id, templateName: backSchedule.templateName,
            plannedDate: try makeDay("2026-12-01"), startedAt: try makeDay("2026-12-01"), status: .completed)
        backSession.trainingLocalDay = "2026-12-01"

        let bikeSchedule = ScheduledWorkout(templateID: UUID(), templateName: "室内单车骑行 · 30分钟", plannedDate: try makeDay("2026-12-02"), planSnapshot: [
            .init(exerciseID: UUID(), exerciseName: "室内单车骑行", muscleGroup: "心肺", equipment: "固定单车",
                  exerciseNotes: "稳态骑行", referenceURL: "", volumeUnit: .second, order: 0, targetSets: 1,
                  minReps: 1_800, maxReps: 1_800, targetWeight: 0, restSeconds: 0,
                  plannedSets: [.init(weight: 0, reps: 1_800, actualDefaultPolicy: .blank)],
                  planPattern: .fixed, patternSource: .exerciseOverride)
        ])
        bikeSchedule.plannedLocalDay = "2026-12-02"

        let ellipticalSchedule = ScheduledWorkout(templateID: UUID(), templateName: "椭圆机 · 30分钟", plannedDate: try makeDay("2026-12-03"), planSnapshot: [
            .init(exerciseID: UUID(), exerciseName: "椭圆机", muscleGroup: "心肺", equipment: "椭圆机",
                  exerciseNotes: "稳态椭圆", referenceURL: "", volumeUnit: .second, order: 0, targetSets: 1,
                  minReps: 1_800, maxReps: 1_800, targetWeight: 0, restSeconds: 0,
                  plannedSets: [.init(weight: 0, reps: 1_800, actualDefaultPolicy: .blank)],
                  planPattern: .fixed, patternSource: .exerciseOverride)
        ])
        ellipticalSchedule.plannedLocalDay = "2026-12-03"

        let upperSchedule = ScheduledWorkout(templateID: UUID(), templateName: "上肢综合 · 32组", plannedDate: try makeDay("2026-12-04"))
        upperSchedule.plannedLocalDay = "2026-12-04"

        let skippedSchedule = ScheduledWorkout(templateID: UUID(), templateName: "旧版本已跳过", plannedDate: try makeDay("2026-12-05"))
        skippedSchedule.plannedLocalDay = "2026-12-05"
        skippedSchedule.status = .skipped

        let allSchedules = [backSchedule, bikeSchedule, ellipticalSchedule, upperSchedule, skippedSchedule]

        // Moving cardio (12/02 bike): 12/01 out-of-range keeps completed badge; 12/03 & 12/04 occupiedAllowed; 12/05 available.
        let cardioMonth = RescheduleCalendarMonth.build(
            monthKey: "2026-12",
            sourceSchedule: bikeSchedule,
            selectedLocalDay: "2026-12-05",
            lowerLocalDay: "2026-12-02",
            upperLocalDay: "2027-03-02",
            todayLocalDay: "2026-12-02",
            checksStrictConflicts: true,
            schedules: allSchedules,
            sessions: [backSession],
            jumpRopeEntries: [],
            timeZone: shanghai
        )
        XCTAssertEqual(cardioMonth.leadingEmptySlots, 1) // 2026-12-01 is Tuesday -> 1 empty Monday slot
        XCTAssertFalse(cardioMonth.canGoPreviousMonth)
        XCTAssertTrue(cardioMonth.canGoNextMonth)

        let dec1 = try XCTUnwrap(cardioMonth.cells.first { $0.localDay == "2026-12-01" })
        XCTAssertFalse(dec1.isSelectable)
        XCTAssertEqual(dec1.occupancy, .outOfRange)
        XCTAssertEqual(dec1.cellBadgeText, "背")
        XCTAssertTrue(dec1.showsCompletedCheck)

        let dec2 = try XCTUnwrap(cardioMonth.cells.first { $0.localDay == "2026-12-02" })
        XCTAssertTrue(dec2.isOriginalDay)
        XCTAssertEqual(dec2.occupancy, .original)
        XCTAssertEqual(dec2.cellBadgeText, "当前")

        let dec3 = try XCTUnwrap(cardioMonth.cells.first { $0.localDay == "2026-12-03" })
        XCTAssertEqual(dec3.occupancy, .occupiedAllowed)
        XCTAssertEqual(dec3.cellBadgeText, "椭圆")
        XCTAssertEqual(dec3.otherItems.map(\.symbolName), ["figure.elliptical"])

        let dec4 = try XCTUnwrap(cardioMonth.cells.first { $0.localDay == "2026-12-04" })
        XCTAssertEqual(dec4.occupancy, .occupiedAllowed)
        XCTAssertEqual(dec4.cellBadgeText, "综合")

        let dec5 = try XCTUnwrap(cardioMonth.cells.first { $0.localDay == "2026-12-05" })
        XCTAssertEqual(dec5.occupancy, .available)
        XCTAssertTrue(dec5.isSelected)
        XCTAssertNil(dec5.cellBadgeText)
        XCTAssertTrue(dec5.otherItems.isEmpty, "已跳过旧日程不得把空档标为占用")

        // Moving strength (12/06 shoulder) onto 12/04 (strength) flags conflict; onto 12/03 (cardio) is occupiedAllowed.
        let shoulderSchedule = ScheduledWorkout(templateID: UUID(), templateName: "肩部专项 · 24组", plannedDate: try makeDay("2026-12-06"))
        shoulderSchedule.plannedLocalDay = "2026-12-06"
        let strengthMonth = RescheduleCalendarMonth.build(
            monthKey: "2026-12",
            sourceSchedule: shoulderSchedule,
            selectedLocalDay: "2026-12-04",
            lowerLocalDay: "2026-12-02",
            upperLocalDay: "2027-03-02",
            todayLocalDay: "2026-12-02",
            checksStrictConflicts: true,
            schedules: allSchedules + [shoulderSchedule],
            sessions: [backSession],
            jumpRopeEntries: [],
            timeZone: shanghai
        )
        let strengthDec4 = try XCTUnwrap(strengthMonth.cells.first { $0.localDay == "2026-12-04" })
        XCTAssertEqual(strengthDec4.occupancy, .conflict(ScheduleServiceError.occupiedDay.localizedDescription))
        let strengthDec3 = try XCTUnwrap(strengthMonth.cells.first { $0.localDay == "2026-12-03" })
        XCTAssertEqual(strengthDec3.occupancy, .occupiedAllowed)

        // Two-week focus window preserves cross-month Monday (11/30 chest completed), builds conflict-free quick options, and surfaces swappable peer ID.
        let chestSchedule = ScheduledWorkout(templateID: UUID(), templateName: "胸部专项＋三头＋核心 · 32组", plannedDate: try makeDay("2026-11-30"))
        chestSchedule.plannedLocalDay = "2026-11-30"
        chestSchedule.status = .completed
        let chestSession = WorkoutSession(scheduledWorkoutID: chestSchedule.id, templateName: chestSchedule.templateName,
            plannedDate: try makeDay("2026-11-30"), startedAt: try makeDay("2026-11-30"), status: .completed)
        chestSession.trainingLocalDay = "2026-11-30"

        let twoWeeks = RescheduleCalendarWindow.buildTwoWeeks(
            anchorMondayLocalDay: RescheduleCalendarWindow.mondayOfWeek(containing: "2026-12-02", timeZone: shanghai),
            sourceSchedule: bikeSchedule,
            selectedLocalDay: "2026-12-05",
            lowerLocalDay: "2026-12-02",
            upperLocalDay: "2027-03-02",
            todayLocalDay: "2026-12-02",
            checksStrictConflicts: true,
            schedules: [chestSchedule] + allSchedules,
            sessions: [chestSession, backSession],
            jumpRopeEntries: [],
            timeZone: shanghai
        )
        XCTAssertEqual(twoWeeks.weeks.count, 2)
        XCTAssertEqual(twoWeeks.weeks.map(\.label), ["本周", "下周"])
        XCTAssertEqual(twoWeeks.allCells.count, 14)
        let nov30 = try XCTUnwrap(twoWeeks.allCells.first)
        XCTAssertEqual(nov30.localDay, "2026-11-30", "跨月两周视图必须保留周一 11/30，避免本周截断")
        XCTAssertEqual(nov30.cellBadgeText, "胸")
        XCTAssertTrue(nov30.showsCompletedCheck)
        XCTAssertNil(nov30.singleSwappableScheduleID)

        let windowDec3 = try XCTUnwrap(twoWeeks.allCells.first { $0.localDay == "2026-12-03" })
        XCTAssertEqual(windowDec3.singleSwappableScheduleID, ellipticalSchedule.id)
        XCTAssertEqual(windowDec3.primaryOtherItem?.isCardio, true)

        let windowDec4 = try XCTUnwrap(twoWeeks.allCells.first { $0.localDay == "2026-12-04" })
        XCTAssertEqual(windowDec4.singleSwappableScheduleID, upperSchedule.id)
        XCTAssertEqual(windowDec4.primaryOtherItem?.isCardio, false)

        let windowDec5 = try XCTUnwrap(twoWeeks.allCells.first { $0.localDay == "2026-12-05" })
        XCTAssertNil(windowDec5.singleSwappableScheduleID)

        XCTAssertEqual(twoWeeks.quickOptions.map(\.localDay), ["2026-12-03", "2026-12-05", "2026-12-06"])

        // Strength quick options must automatically exclude conflicting strength day (12/04).
        let strengthWindow = RescheduleCalendarWindow.buildTwoWeeks(
            anchorMondayLocalDay: RescheduleCalendarWindow.mondayOfWeek(containing: "2026-12-03", timeZone: shanghai),
            sourceSchedule: shoulderSchedule,
            selectedLocalDay: "2026-12-05",
            lowerLocalDay: "2026-12-02",
            upperLocalDay: "2027-03-02",
            todayLocalDay: "2026-12-02",
            checksStrictConflicts: true,
            schedules: [chestSchedule] + allSchedules + [shoulderSchedule],
            sessions: [chestSession, backSession],
            jumpRopeEntries: [],
            timeZone: shanghai
        )
        XCTAssertFalse(strengthWindow.quickOptions.map(\.localDay).contains("2026-12-04"))
    }
}
