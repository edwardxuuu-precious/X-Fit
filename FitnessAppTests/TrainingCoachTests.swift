import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class TrainingCoachTests: XCTestCase {
    private func schema(coach: Bool = true) -> Schema {
        var types: [any PersistentModel.Type] = [Exercise.self, WorkoutTemplate.self, TemplateExercise.self, ScheduledWorkout.self,
            WorkoutSession.self, SessionExercise.self, SetLog.self, NutritionTarget.self, MealEntry.self, BodyMeasurement.self,
            DailyBodyCheckIn.self, HydrationEntry.self, JumpRopeEntry.self, SedentarySession.self, FatLossProgram.self,
            ProgramTargetRevision.self, RecipeVersion.self, PlannedMeal.self, ProgramDailyLog.self, ProgramHealthRecord.self,
            ProgramWeeklyReview.self, ProgramWorkoutLink.self, TrainingPreferenceRevision.self, TrainingProgramRevision.self]
        if coach { types.append(TrainingCoachRecord.self) }
        return Schema(types)
    }
    private func container() throws -> ModelContainer {
        let schema = schema()
        return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
    }
    @discardableResult private func seed(_ context: ModelContext) throws -> UUID {
        let day = Date.now.startOfDay.addingDays(-2)
        var preference = TrainingPreferenceSnapshot.confirmed; preference.revisionCode = "TP-COACH-TEST"
        _ = try TrainingPreferenceService.append(snapshot: preference, effectiveAt: day.addingDays(-30), reason: "隔离测试", in: context)
        let exercise = Exercise(name: "测试腿举", muscleGroup: "腿部", equipment: "同一测试机器")
        context.insert(exercise)
        let old = ScheduledWorkout(templateID: UUID(), templateName: "旧计划仍待完成", plannedDate: day)
        context.insert(old)
        let session = WorkoutSession(templateName: "测试综合", plannedDate: day, startedAt: day.addingTimeInterval(3600),
            completedAt: day.addingTimeInterval(7200), status: .completed, notes: "原始备注保留")
        context.insert(session)
        let plans = (0..<4).map { _ in WorkoutSetPlan(weight: 20, reps: 10, weightSide: .single,
            repsSide: .bilateral, actualDefaultPolicy: .blank, prescription: WorkoutSetPrescription(label: "工作组",
                repsLower: 10, repsUpper: 12, rirLower: 2, rirUpper: 3, restLowerSeconds: 120, restUpperSeconds: 180)) }
        let item = SessionExercise(sessionID: session.id, exerciseID: exercise.id, exerciseName: exercise.name, order: 0,
            targetSets: 4, minReps: 10, maxReps: 12, targetWeight: 20, restSeconds: 180,
            muscleGroup: "腿部", plannedSets: plans, equipmentSnapshot: exercise.equipment)
        context.insert(item)
        for index in 0..<4 {
            context.insert(SetLog(sessionID: session.id, sessionExerciseID: item.id, exerciseID: exercise.id,
                setNumber: index + 1, targetWeight: 20, targetReps: 10, actualWeight: 30, actualReps: 10,
                isCompleted: true, completedAt: day.addingTimeInterval(Double(3600 + index * 120)),
                targetWeightSide: .single, actualEntrySource: .manual))
        }
        try context.save()
        return session.id
    }
    private func ready(_ id: UUID, in context: ModelContext) throws {
        let item = try XCTUnwrap(context.fetch(FetchDescriptor<SessionExercise>()).first { $0.sessionID == id })
        var after = CoachFeedback(stage: "after", pain: "none")
        after.lastRIR[item.id.uuidString] = 5
        after.loadConventions[item.id.uuidString] = "同机每侧加片，不含空载"
        try TrainingCoachService.saveFeedback(after, sessionID: id, in: context)
        try TrainingCoachService.saveFeedback(CoachFeedback(stage: "morning", pain: "none", function: "normal", recovery: "good"), sessionID: id, in: context)
    }
    private func draft(_ id: UUID, in context: ModelContext) throws -> CoachDraft {
        try ready(id, in: context)
        return try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(4), in: context)
    }

    private func fullBodySource(_ technicalName: String, equipment: String, reps: Int,
                                cue: String, in context: ModelContext) throws -> (UUID, UUID) {
        let sessionID = try seed(context)
        var preference = TrainingPreferenceSnapshot.confirmed
        preference.revisionCode = "TP-FULL-BODY-REVIEW-TEST"
        preference.strengthSessionPolicy = .normalSevenWithFullBody
        _ = try TrainingPreferenceService.append(snapshot: preference, effectiveAt: Date.now.startOfDay,
            reason: "隔离复盘处方测试", in: context)
        let day = Date.now.startOfDay.addingDays(-2)
        var snapshots = try context.fetch(FetchDescriptor<SessionExercise>()).filter { $0.sessionID == sessionID }
        for index in 1..<7 {
            let technical = index == 6
            let name = technical ? technicalName : "测试辅助动作\(index)"
            let machine = technical ? equipment : "测试器械\(index)"
            let exercise = Exercise(name: name, muscleGroup: technical ? "全身" : "腿部", equipment: machine)
            context.insert(exercise)
            let plans = (0..<4).map { _ in WorkoutSetPlan(weight: 20, reps: technical ? reps : 10,
                weightSide: .single, repsSide: .bilateral, actualDefaultPolicy: .blank,
                prescription: WorkoutSetPrescription(label: technical ? "技术/速度" : "工作组",
                    repsLower: technical ? reps : 10, repsUpper: technical ? reps : 12,
                    rirLower: technical ? nil : 2, rirUpper: technical ? nil : 3,
                    restLowerSeconds: 120, restUpperSeconds: 180, effortCue: technical ? cue : nil)) }
            let snapshot = SessionExercise(sessionID: sessionID, exerciseID: exercise.id, exerciseName: name,
                order: index, targetSets: 4, minReps: technical ? reps : 10,
                maxReps: technical ? reps : 12, targetWeight: 20, restSeconds: 180,
                muscleGroup: technical ? "全身" : "腿部", plannedSets: plans, equipmentSnapshot: machine)
            context.insert(snapshot)
            snapshots.append(snapshot)
            for set in 0..<4 {
                context.insert(SetLog(sessionID: sessionID, sessionExerciseID: snapshot.id, exerciseID: exercise.id,
                    setNumber: set + 1, targetWeight: 20, targetReps: technical ? reps : 10,
                    actualWeight: 20, actualReps: technical ? reps : 10, isCompleted: true,
                    completedAt: day.addingTimeInterval(Double(3600 + index * 600 + set * 120)),
                    targetWeightSide: .single, actualEntrySource: .manual))
            }
        }
        try context.save()
        var after = CoachFeedback(stage: "after", pain: "none")
        for snapshot in snapshots {
            after.loadConventions[snapshot.id.uuidString] = "同一器械同一口径"
            if snapshot.exerciseName == technicalName { after.quality[snapshot.id.uuidString] = "stable" }
        }
        try TrainingCoachService.saveFeedback(after, sessionID: sessionID, in: context)
        try TrainingCoachService.saveFeedback(CoachFeedback(stage: "morning", pain: "none", function: "normal", recovery: "good"),
            sessionID: sessionID, in: context)
        return (sessionID, try XCTUnwrap(snapshots.last?.exerciseID))
    }

    func testFullBodyReviewKeepsSwingPrescriptionFromConfirmableSevenExerciseSource() throws {
        let store = try container(), context = store.mainContext
        let (sessionID, swingID) = try fullBodySource("双手壶铃摆动", equipment: "壶铃", reps: 10,
            cue: "快髋、脊柱稳定；摆速下降或腰部代偿时结束，不做递减。", in: context)
        let draft = try TrainingCoachService.makeDraft(sessionID: sessionID, date: .now.addingDays(4), in: context)
        let swing = try XCTUnwrap(draft.items.first { $0.id == swingID })
        XCTAssertEqual(draft.items.count, 7)
        XCTAssertEqual(draft.items.flatMap { $0.exercise.plannedSets }.count, 28)
        XCTAssertEqual(try TrainingCoachService.blockingReasons(draft, in: context), [])
        XCTAssertNoThrow(try TrainingCoachService.prepareConfirmation(draft, in: context))
        XCTAssertEqual(swing.exercise.plannedSets.map(\.reps), [10, 10, 10, 10])
    }

    func testFullBodyReviewRejectsEditedTechnicalPrescriptionsAtPrepareAndConfirm() throws {
        for (name, equipment, reps, cue) in [
            ("高翻", "杠铃", 3, "快拉、稳接；速度或接杠失稳时结束，不做递减。"),
            ("双手壶铃摆动", "壶铃", 10, "快髋、脊柱稳定；摆速下降或腰部代偿时结束，不做递减。")
        ] {
            let store = try container(), context = store.mainContext
            let (sessionID, technicalID) = try fullBodySource(name, equipment: equipment, reps: reps, cue: cue, in: context)
            let valid = try TrainingCoachService.makeDraft(sessionID: sessionID, date: .now.addingDays(4), in: context)
            XCTAssertEqual(try TrainingCoachService.blockingReasons(valid, in: context), [], name)
            let prepared = try TrainingCoachService.prepareConfirmation(valid, in: context)
            for mutation in ["reps", "rir", "cue", "rest"] {
                var changed = valid
                let index = try XCTUnwrap(changed.items.firstIndex { $0.id == technicalID })
                switch mutation {
                case "reps":
                    changed.items[index].exercise.plannedSets[0].reps = reps + 1
                    changed.items[index].exercise.plannedSets[0].prescription?.repsLower = reps + 1
                    changed.items[index].exercise.plannedSets[0].prescription?.repsUpper = reps + 1
                case "rir": changed.items[index].exercise.plannedSets[0].prescription?.rirLower = 1
                case "cue": changed.items[index].exercise.plannedSets[0].prescription?.effortCue = ""
                default:
                    changed.items[index].exercise.plannedSets[0].prescription?.restLowerSeconds = 60
                    changed.items[index].exercise.plannedSets[0].prescription?.restUpperSeconds = 60
                }
                let revised = try TrainingCoachService.revise(changed, in: context)
                let issues = try TrainingCoachService.blockingReasons(revised, in: context)
                XCTAssertTrue(issues.contains { $0.contains("专用质量次数") }, "\(name) \(mutation): \(issues)")
                XCTAssertThrowsError(try TrainingCoachService.prepareConfirmation(revised, in: context), "\(name) \(mutation)") { error in
                    XCTAssertTrue(String(describing: error).contains("专用质量次数"), "\(name) \(mutation): \(error)")
                }
                var forged = prepared
                forged.draft = revised
                XCTAssertThrowsError(try TrainingCoachService.confirm(forged, in: context), "\(name) \(mutation)") { error in
                    XCTAssertTrue(String(describing: error).contains("专用质量次数"), "\(name) \(mutation): \(error)")
                }
            }
        }
    }

    func testFullBodyPreferenceAppendIsIdempotentAndPreservesEarlierRevision() throws {
        let store = try container(), context = store.mainContext
        _ = try seed(context)
        let alternating = try XCTUnwrap(TrainingPreferenceService.ensureAlternatingPreference(in: context))
        let first = try XCTUnwrap(TrainingPreferenceService.ensureFullBodyCompoundPreference(in: context))
        let second = try XCTUnwrap(TrainingPreferenceService.ensureFullBodyCompoundPreference(in: context))
        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(first.revisionCode, "TP-20261113-08")
        XCTAssertEqual(first.snapshot?.strengthSessionPolicy, .normalSevenWithFullBody)
        XCTAssertTrue(first.snapshot?.constraints.contains { $0.contains("胸4、肩辅助1、腹1、全身1")
            && $0.contains("综合课与肩专项逐日核对肩三束") } == true)
        XCTAssertNil(alternating.snapshot?.strengthSessionPolicy)
        let rows = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        XCTAssertEqual(rows.filter { $0.revisionCode == "TP-20261113-08" }.count, 1)
        XCTAssertEqual(TrainingPreferenceService.effective(rows, on: FatLossCalendar.date(2026, 11, 12))?.revisionCode,
            alternating.revisionCode)
    }

    func testReviewDraftCannotConfirmOldOneExerciseSourceUnderFullBodyPolicy() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        var preference = TrainingPreferenceSnapshot.confirmed
        preference.revisionCode = "TP-FULL-BODY-GATE-TEST"
        preference.strengthSessionPolicy = .normalSevenWithFullBody
        _ = try TrainingPreferenceService.append(snapshot: preference, effectiveAt: Date.now.startOfDay,
            reason: "隔离测试新规则", in: context)
        let proposed = try draft(id, in: context)
        let issues = try TrainingCoachService.blockingReasons(proposed, in: context)
        XCTAssertTrue(issues.contains { $0.contains("请到周教练按新偏好重编") }, issues.joined(separator: "；"))
    }

    func testFeedbackIsAppendOnlyIdempotentAndDoesNotFillRawRIR() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let initial = try TrainingCoachService.review(sessionID: id, in: context)
        try ready(id, in: context)
        try ready(id, in: context)
        XCTAssertEqual(try TrainingCoachService.records(sessionID: id, in: context).count, 2)
        XCTAssertEqual(try TrainingCoachService.review(sessionID: id, in: context).observations, initial.observations)
        XCTAssertTrue(try context.fetch(FetchDescriptor<SetLog>()).allSatisfy { $0.rir == nil && $0.actualWeight == 30 })
        XCTAssertEqual(try context.fetch(FetchDescriptor<ScheduledWorkout>()).first?.status, .planned)
    }

    func testUnknownRecoveryAndFutureMorningCannotBecomeNormal() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first)
        XCTAssertThrowsError(try TrainingCoachService.saveFeedback(CoachFeedback(stage: "morning", pain: "none", function: "normal", recovery: "good"), sessionID: id, now: session.plannedDate, in: context))
        let draft = try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(4), in: context)
        XCTAssertTrue(try TrainingCoachService.blockingReasons(draft, in: context).contains { $0.contains("恢复") })
        XCTAssertThrowsError(try TrainingCoachService.prepareConfirmation(draft, in: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<ScheduledWorkout>()).count, 1)
    }

    func testActualLoadOnlyCalibratesWithCompatibleIdentityAndExplicitFeedback() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let unknown = try TrainingCoachService.makeDraft(sessionID: id, in: context)
        XCTAssertEqual(unknown.items[0].exercise.plannedSets.map(\.weight), [20, 20, 20, 20])
        let calibrated = try draft(id, in: context)
        XCTAssertEqual(calibrated.items[0].exercise.plannedSets.map(\.weight), [30, 30, 30, 30])
        XCTAssertTrue(calibrated.items[0].reason.contains("起点校准"))
        XCTAssertTrue(calibrated.items[0].exercise.plannedSets.allSatisfy { $0.actualDefaultPolicy == .blank })
        let item = try XCTUnwrap(context.fetch(FetchDescriptor<SessionExercise>()).first)
        item.equipmentSnapshot = "另一台机器"; try context.save()
        let mismatch = try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(4), in: context)
        XCTAssertFalse(mismatch.items[0].unitVerified)
        XCTAssertEqual(mismatch.items[0].exercise.plannedSets.map(\.weight), [20, 20, 20, 20])
    }

    func testTechnicalWorkUsesQualityAndExcludesWarmupsBeforeNormalDoseConfirmation() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let item = try XCTUnwrap(context.fetch(FetchDescriptor<SessionExercise>()).first)
        let exercise = try XCTUnwrap(context.fetch(FetchDescriptor<Exercise>()).first)
        item.exerciseName = "杠铃高翻"; exercise.name = "杠铃高翻"
        context.insert(SetLog(sessionID: id, sessionExerciseID: item.id, exerciseID: exercise.id,
            setNumber: 0, targetWeight: 5, targetReps: 3, actualWeight: 100, actualReps: 3,
            isWarmup: true, isCompleted: true, targetWeightSide: .single, actualEntrySource: .manual))
        try context.save(); try ready(id, in: context)
        let proposed = try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(4), in: context)
        XCTAssertEqual(proposed.items[0].exercise.plannedSets.map(\.reps), [3, 3, 3, 3])
        XCTAssertTrue(proposed.items[0].exercise.plannedSets.allSatisfy { $0.prescription?.rirLower == nil && $0.weight == 20 })
        XCTAssertEqual(try TrainingCoachService.review(sessionID: id, in: context).technicalCount, 4)
        XCTAssertThrowsError(try TrainingCoachService.prepareConfirmation(proposed, in: context))
        var feedback = try TrainingCoachService.latestFeedback("after", rows: TrainingCoachService.records(sessionID: id, in: context))
        feedback.quality[item.id.uuidString] = "stable"
        try TrainingCoachService.saveFeedback(feedback, sessionID: id, in: context)
        let next = try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(4), in: context)
        XCTAssertNoThrow(try TrainingCoachService.prepareConfirmation(next, in: context))
    }

    func testFeedbackRevisionOrderSurvivesSameSecondBackupTimestamps() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let stamp = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down))
        let first = TrainingCoachRecord(id: UUID(uuidString: "FFFFFFFF-FFFF-4FFF-8FFF-FFFFFFFFFFFF")!, sessionID: id, kind: "after",
            payloadJSON: try TrainingCoachService.encode(CoachFeedback(stage: "after", pain: "none")), createdAt: stamp, sequence: 1)
        let latest = TrainingCoachRecord(id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!, sessionID: id, kind: "after",
            payloadJSON: try TrainingCoachService.encode(CoachFeedback(stage: "after", pain: "yes")), createdAt: stamp, sequence: 2)
        context.insert(first); context.insert(latest); try context.save()
        let url = try DataExportService.createBackup(in: context)
        defer { try? FileManager.default.removeItem(at: url) }
        let restored = try container()
        _ = try DataExportService.importBackup(Data(contentsOf: url), into: restored.mainContext)
        let rows = try TrainingCoachService.records(sessionID: id, in: restored.mainContext)
        XCTAssertEqual(rows.last?.id, latest.id)
        XCTAssertEqual(try TrainingCoachService.latestFeedback("after", rows: rows).pain, "yes")
        XCTAssertEqual(try restored.mainContext.fetch(FetchDescriptor<SetLog>()).count, 4)
    }

    func testBodyweightCandidateKeepsSelfLoadAndDoesNotTurnLegacyNumbersIntoExternalWeight() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let item = try XCTUnwrap(context.fetch(FetchDescriptor<SessionExercise>()).first)
        let exercise = try XCTUnwrap(context.fetch(FetchDescriptor<Exercise>()).first)
        item.volumeUnit = .bodyweight; exercise.volumeUnit = .bodyweight
        item.equipmentSnapshot = nil
        try context.save()
        let proposed = try draft(id, in: context)
        XCTAssertTrue(proposed.items[0].unitVerified)
        XCTAssertTrue(proposed.items[0].exercise.plannedSets.allSatisfy { $0.weight == 0 && $0.actualDefaultPolicy == .blank })
        XCTAssertNoThrow(try TrainingCoachService.prepareConfirmation(proposed, in: context))
    }

    func testReviewUsesWorkingSetsWithoutRIRAndRecognizesMarkedPRFatigue() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let review = try TrainingCoachService.review(sessionID: id, in: context)
        var item = try XCTUnwrap(review.observations.first)
        let routine = TrainingCoachService.insight(for: item, after: review.after)
        XCTAssertTrue(routine.contains("起点") || routine.contains("计划次数"))
        var legacyFeedback = review.after
        legacyFeedback.lastRIR[item.id.uuidString] = 0
        XCTAssertEqual(TrainingCoachService.insight(for: item, after: legacyFeedback), routine)
        let last = try XCTUnwrap(item.actual.indices.last)
        item.actual[last].rir = 0
        item.actual[last].isPRTest = true
        XCTAssertTrue(TrainingCoachService.insight(for: item, after: review.after).contains("高疲劳"))
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).filter { $0.rir == nil }.count, 4)
    }

    func testLastSetFeedbackDoesNotFlattenTopAndBackoffPrescriptions() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let item = try XCTUnwrap(context.fetch(FetchDescriptor<SessionExercise>()).first)
        var plans = item.plannedSets
        plans[0].prescription?.label = "顶组"; plans[0].prescription?.repsLower = 8; plans[0].prescription?.repsUpper = 10; plans[0].reps = 8
        for index in 1..<plans.count { plans[index].weight = 10; plans[index].prescription?.label = "回退组" }
        item.plannedSets = plans; try context.save()
        let proposed = try draft(id, in: context)
        XCTAssertEqual(proposed.items[0].exercise.plannedSets.map(\.weight), [20, 10, 10, 30])
        XCTAssertEqual(proposed.items[0].exercise.plannedSets.first?.prescription?.label, "顶组")
        XCTAssertEqual(proposed.items[0].exercise.plannedSets.last?.prescription?.label, "回退组")
        XCTAssertTrue(try context.fetch(FetchDescriptor<SetLog>()).allSatisfy { $0.rir == nil })
    }

    func testOldSourceDoesNotAutomaticallyReuseStaleLoadAndCountSideNeedsClarification() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        try ready(id, in: context)
        let old = try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(60), in: context)
        XCTAssertTrue(old.items[0].exercise.plannedSets.allSatisfy { $0.weight == 0 })
        let last = try XCTUnwrap(context.fetch(FetchDescriptor<SetLog>()).max { $0.setNumber < $1.setNumber })
        last.actualRepsSide = .unknown; try context.save()
        let unresolved = try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(4), in: context)
        XCTAssertTrue(unresolved.items[0].exercise.plannedSets.allSatisfy { $0.weight == 20 })
        var feedback = try TrainingCoachService.latestFeedback("after", rows: TrainingCoachService.records(sessionID: id, in: context))
        feedback.repsSides[last.sessionExerciseID.uuidString] = .bilateral
        try TrainingCoachService.saveFeedback(feedback, sessionID: id, in: context)
        let clarified = try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(4), in: context)
        XCTAssertTrue(clarified.items[0].exercise.plannedSets.allSatisfy { $0.weight == 30 })
        XCTAssertEqual(last.actualRepsSide, .unknown)
    }

    func testComparableHistoryExcludesWarmupsAndUnknownSides() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let current = try XCTUnwrap(context.fetch(FetchDescriptor<SessionExercise>()).first)
        let day = Date.now.startOfDay.addingDays(-8)
        let previous = WorkoutSession(templateName: "上次同机训练", plannedDate: day, startedAt: day.addingTimeInterval(3600), completedAt: day.addingTimeInterval(7200), status: .completed)
        context.insert(previous)
        let snapshot = SessionExercise(sessionID: previous.id, exerciseID: current.exerciseID, exerciseName: current.exerciseName,
            order: 0, targetSets: 4, minReps: 10, maxReps: 12, targetWeight: 20, restSeconds: 180,
            plannedSets: current.plannedSets, equipmentSnapshot: current.equipmentSnapshot)
        context.insert(snapshot)
        for index in 0..<4 {
            context.insert(SetLog(sessionID: previous.id, sessionExerciseID: snapshot.id, exerciseID: current.exerciseID,
                setNumber: index + 1, targetWeight: 20, targetReps: 10, actualWeight: 25, actualReps: 10,
                rir: 3, isCompleted: true, targetWeightSide: .single, actualEntrySource: .manual))
        }
        context.insert(SetLog(sessionID: previous.id, sessionExerciseID: snapshot.id, exerciseID: current.exerciseID,
            setNumber: 0, targetWeight: 5, targetReps: 3, actualWeight: 100, actualReps: 1, isWarmup: true,
            isCompleted: true, targetWeightSide: .single, actualEntrySource: .manual))
        try context.save()
        let review = try TrainingCoachService.review(sessionID: id, in: context)
        XCTAssertEqual(review.observations[0].previous.count, 1)
        let previousEvidence = try XCTUnwrap(review.observations[0].previous.first)
        XCTAssertEqual(previousEvidence.actual.count, 4)
        XCTAssertEqual(previousEvidence.actual.map(\.weight), [25, 25, 25, 25])
        let first = try XCTUnwrap(context.fetch(FetchDescriptor<SetLog>()).first { $0.sessionID == previous.id && !$0.isWarmup })
        first.actualWeightSide = .unknown; try context.save()
        XCTAssertTrue(try TrainingCoachService.review(sessionID: id, in: context).observations[0].previous.isEmpty)
    }

    func testDateConflictStopsAppendAndPreservesAllOriginalRecords() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let proposed = try draft(id, in: context)
        let date = try XCTUnwrap(proposed.localDay.flatMap { TrainingLocalDate.date($0, timeZone: .current) })
        let conflict = ScheduledWorkout(templateID: UUID(), templateName: "本人已确认另一项安排", plannedDate: date)
        context.insert(conflict); try context.save()
        XCTAssertThrowsError(try TrainingCoachService.prepareConfirmation(proposed, in: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<ScheduledWorkout>()).count, 2)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).count, 4)
        XCTAssertEqual(conflict.templateName, "本人已确认另一项安排")
    }

    func testConfirmationReadbackIsIdempotentAndOldSnapshotSurvivesFeedbackChange() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let source = try TrainingCoachService.review(sessionID: id, in: context).observations
        let proposed = try draft(id, in: context)
        let confirmation = try TrainingCoachService.prepareConfirmation(proposed, in: context)
        let first = try TrainingCoachService.confirm(confirmation, in: context)
        XCTAssertEqual(try TrainingCoachService.confirm(confirmation, in: context), first)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ScheduledWorkout>()).count, 2)
        XCTAssertEqual(try TrainingCoachService.review(sessionID: id, in: context).observations, source)
        try TrainingCoachService.saveFeedback(CoachFeedback(stage: "morning", pain: "yes", function: "limited", recovery: "poor"), sessionID: id, in: context)
        XCTAssertThrowsError(try TrainingCoachService.prepareConfirmation(proposed, in: context))
        let updated = try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(5), in: context)
        XCTAssertGreaterThan(updated.revision, proposed.revision)
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: first.scheduleID, in: ModelContext(store))?.packet, confirmation.preview.packet)
        XCTAssertEqual(try TrainingCoachService.confirmations(rows: TrainingCoachService.records(sessionID: id, in: context)).first?.draft, proposed)
    }

    func testSourceAndNewDraftChangesInvalidateAnOpenConfirmation() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let proposed = try draft(id, in: context)
        let confirmation = try TrainingCoachService.prepareConfirmation(proposed, in: context)
        var edited = proposed; edited.items[0].exercise.plannedSets[0].weight = 25
        let newer = try TrainingCoachService.revise(edited, in: context)
        XCTAssertNotEqual(newer.id, proposed.id)
        XCTAssertThrowsError(try TrainingCoachService.confirm(confirmation, in: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<ScheduledWorkout>()).count, 1)
    }

    func testCancelledUnwrittenRequestCanOnlyContinueThroughANewReviewedVersion() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let proposed = try draft(id, in: context)
        let confirmation = try TrainingCoachService.prepareConfirmation(proposed, in: context)
        try TrainingCoachService.append(confirmation, kind: "confirmation", sessionID: id, id: confirmation.id, in: context)
        XCTAssertNil(try TrainingCoachService.reconcile(confirmation, in: context))
        try TrainingCoachService.cancelUnwritten(confirmation, in: context)
        XCTAssertThrowsError(try TrainingCoachService.confirm(confirmation, in: context))
        let revised = try TrainingCoachService.makeDraft(sessionID: id, date: .now.addingDays(4), in: context)
        XCTAssertNotEqual(revised.id, proposed.id)
        XCTAssertGreaterThan(revised.revision, proposed.revision)
        let newConfirmation = try TrainingCoachService.prepareConfirmation(revised, in: context)
        _ = try TrainingCoachService.confirm(newConfirmation, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ScheduledWorkout>()).count, 2)
    }

    func testLostReceiptReconcilesTheSameStableRequestWithoutAnotherSchedule() throws {
        let store = try container(), context = store.mainContext, id = try seed(context)
        let proposed = try draft(id, in: context)
        let confirmation = try TrainingCoachService.prepareConfirmation(proposed, in: context)
        try TrainingCoachService.append(confirmation, kind: "confirmation", sessionID: id, id: confirmation.id, in: context)
        _ = try ConfirmedDailyTrainingPlanService.apply(expectedPreview: confirmation.preview, in: context)
        let receipt = try XCTUnwrap(TrainingCoachService.reconcile(confirmation, in: context))
        XCTAssertEqual(receipt.scheduleID, proposed.id)
        XCTAssertEqual(try TrainingCoachService.reconcile(confirmation, in: context), receipt)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ScheduledWorkout>()).count, 2)
        XCTAssertEqual(try TrainingCoachService.records(sessionID: id, in: context).filter { $0.kind == "receipt" }.count, 1)
    }

    func testDatabaseAddingCoachEntityPreservesExistingHistory() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.store")
        let originalID: UUID = try autoreleasepool {
            let old = schema(coach: false)
            let container = try ModelContainer(for: old, configurations: [ModelConfiguration(schema: old, url: url)])
            return try seed(container.mainContext)
        }
        let current = schema()
        let reopened = try ModelContainer(for: current, configurations: [ModelConfiguration(schema: current, url: url)])
        let context = reopened.mainContext
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).first?.id, originalID)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).map(\.actualWeight), [30, 30, 30, 30])
        XCTAssertEqual(try context.fetch(FetchDescriptor<ScheduledWorkout>()).count, 1)
        try ready(originalID, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<TrainingCoachRecord>()).count, 2)
    }

    func testBackupRestoresCoachRecordsWithoutOverwritingHistoryAndReadsLegacyBackup() throws {
        let source = try container(), context = source.mainContext, id = try seed(context)
        _ = try draft(id, in: context)
        let url = try DataExportService.createBackup(in: context)
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try Data(contentsOf: url)
        XCTAssertEqual(try DataExportService.preview(data).trainingCoachRecords, 3)
        let destination = try container()
        _ = try DataExportService.importBackup(data, into: destination.mainContext)
        XCTAssertEqual(try destination.mainContext.fetch(FetchDescriptor<TrainingCoachRecord>()).count, 3)
        XCTAssertEqual(try destination.mainContext.fetch(FetchDescriptor<SetLog>()).map(\.actualWeight), [30, 30, 30, 30])
        _ = try DataExportService.importBackup(data, into: destination.mainContext)
        XCTAssertEqual(try destination.mainContext.fetch(FetchDescriptor<TrainingCoachRecord>()).count, 3)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "trainingCoachRecords"); object = BackupTestWire.legacy(object, version: 16)
        let legacy = try JSONSerialization.data(withJSONObject: object)
        let empty = try container()
        _ = try DataExportService.importBackup(legacy, into: empty.mainContext)
        XCTAssertEqual(try empty.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first?.id, id)
        XCTAssertEqual(try empty.mainContext.fetch(FetchDescriptor<TrainingCoachRecord>()).count, 0)
    }
    private func targetFixture(in context: ModelContext, withWeek: Bool) throws -> (UUID, Date, Date) {
        let zone = TimeZone.current
        let sourceDate = TrainingLocalDate.date(withWeek ? "2026-11-15" : "2026-11-16", timeZone: zone)!
        let now = withWeek ? TrainingLocalDate.date("2026-11-16", timeZone: zone)!
            : TrainingLocalDate.date("2026-11-17", timeZone: zone)!
        if withWeek { XCTAssertLessThanOrEqual(now, Date.now, "隔离确认时间不得处于未来") }
        let targetDate = TrainingLocalDate.date("2026-11-30", timeZone: zone)!
        var preference = TrainingPreferenceSnapshot.confirmed
        preference.revisionCode = "TP-20261116-09"; preference.splitStyle = .upperLowerAlternating
        preference.strengthDaysPerWeek = 3; preference.maxFocusAreasPerSession = 3
        preference.totalCardioSessionsPerWeek = 2; preference.strengthSessionPolicy = .normalSevenWithTargetCompound
        var oldPreference = preference
        oldPreference.revisionCode = "TP-20261113-08"; oldPreference.strengthSessionPolicy = .normalSevenWithFullBody
        _ = try TrainingPreferenceService.append(snapshot: oldPreference, effectiveAt: FatLossCalendar.date(2026, 11, 13), reason: "隔离原确认合同", in: context)
        let definitions = [("史密斯卧推", "胸部", "史密斯机"), ("上斜哑铃卧推", "胸部", "哑铃"),
            ("MTS器械下斜推胸", "胸部", "MTS下斜推胸机"), ("站姿绳索夹胸", "胸部", "龙门架"),
            ("器械肩推", "肩部", "器械"), ("绳索下压", "手臂", "龙门架"), ("哑铃侧平举", "肩部", "哑铃"),
            ("器械反向飞鸟", "肩部", "器械"), ("双滑轮高位下拉", "背部", "双滑轮器械"),
            ("双滑轮低位划船", "背部", "双滑轮器械"), ("胸托T-Bar划船", "背部", "胸托T-Bar划船机"),
            ("直臂下压", "背部", "龙门架"), ("哑铃弯举", "手臂", "哑铃"),
            ("绳索跪姿卷腹", "核心", "龙门架"), ("垫高绳索站姿侧屈", "核心", "龙门架"),
            ("站姿水平伐木", "核心", "龙门架"), ("负重仰卧起坐", "核心", "负重片")]
        for (name, muscle, equipment) in definitions { context.insert(Exercise(name: name, muscleGroup: muscle, equipment: equipment)) }
        let bike = Exercise(name: "室内单车", muscleGroup: "心肺", equipment: "单车"); bike.volumeUnit = .second
        context.insert(bike); try context.save()
        let method = CoachWeekService.targetCompoundMethodVersion
        let originalInput = try CoachWeekService.capture(start: sourceDate, exception: nil, now: sourceDate, ruleMethod: method, in: context)
        var original = CoachWeekService.makeAlternatingStrength(day: "2026-11-16",
            goal: CoachWeekGoal(localDay: "2026-11-16", kind: .strength, focus: "胸肩", reason: "隔离确认来源"), input: originalInput, priorDays: [])
        original.localDay = TrainingLocalDate.key(sourceDate)
        let sourceSchedule = try saveTargetPacket(day: original, title: "胸肩＋腹 · R2 · 28组", preference: oldPreference.revisionCode,
            now: sourceDate, in: context)
        _ = try TrainingPreferenceService.append(snapshot: preference, effectiveAt: FatLossCalendar.date(2026, 11, 16), reason: "隔离新目标合同", in: context)
        let session = WorkoutSession(scheduledWorkoutID: sourceSchedule, templateName: "可修改标题不授权目标", plannedDate: sourceDate,
            startedAt: sourceDate.addingTimeInterval(3600), completedAt: sourceDate.addingTimeInterval(7200), status: .completed)
        context.insert(session)
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let rear = try XCTUnwrap(catalog.first { $0.name == "器械反向飞鸟" })
        var after = CoachFeedback(stage: "after", pain: "none")
        for (index, movement) in original.movements.enumerated() {
            let replacement = movement.roles.contains("腹部") ? rear : try XCTUnwrap(catalog.first { $0.id == movement.id })
            var plans = movement.exercise.plannedSets
            for p in plans.indices { plans[p].weightSide = .single; plans[p].repsSide = .bilateral }
            let snapshot = SessionExercise(sessionID: session.id, exerciseID: replacement.id, exerciseName: replacement.name, order: index,
                targetSets: 4, minReps: 8, maxReps: 14, targetWeight: 0, restSeconds: 90, muscleGroup: replacement.muscleGroup,
                plannedSets: plans, equipmentSnapshot: replacement.equipment)
            context.insert(snapshot)
            let count = index < 2 ? 5 : 4
            for number in 1...count {
                context.insert(SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: replacement.id,
                    setNumber: number, targetWeight: 0, targetReps: 12, actualWeight: 20 + Double(number), actualReps: 12,
                    rir: index == 0 && number == count ? 2 : nil, isCompleted: true,
                    completedAt: sourceDate.addingTimeInterval(Double(3600 + index * 500 + number * 70)),
                    targetWeightSide: .single, actualWeightSide: .single, actualRepsSide: .bilateral, actualEntrySource: .manual))
            }
            after.loadConventions[snapshot.id.uuidString] = "同机每侧重量"
        }
        try context.save()
        try TrainingCoachService.saveFeedback(after, sessionID: session.id, now: now, in: context)
        try TrainingCoachService.saveFeedback(CoachFeedback(stage: "morning", pain: "none", function: "normal", recovery: "good"), sessionID: session.id, now: now, in: context)
        if withWeek {
            let input = try CoachWeekService.capture(start: targetDate, exception: nil, now: now, ruleMethod: method, in: context)
            let goals = CoachWeekService.defaultGoals(start: targetDate, zone: zone, ruleMethod: method)
            let week = try CoachWeekService.generate(input: input, goals: goals, now: now)
            for day in week.days where day.kind == .strength && day.localDay != "2026-11-30" {
                let title = day.focus == "背腹" ? "背腹＋二头 · R2 · 28组" : "上肢综合＋腹 · R2 · 28组"
                _ = try saveTargetPacket(day: day, title: title, preference: preference.revisionCode, now: now, in: context)
            }
            for key in ["2026-12-01", "2026-12-03"] {
                let scheduled = ScheduledWorkout(templateID: UUID(), templateName: "已确认跳绳", plannedDate: TrainingLocalDate.date(key, timeZone: zone)!)
                scheduled.jumpRopePlan = JumpRopeMenuPlan(targetCount: nil, activeSeconds: 600, elapsedSeconds: 1200, notes: "已确认独立有氧")
                context.insert(scheduled)
            }
            try context.save()
        }
        return (session.id, now, targetDate)
    }

    private func saveTargetPacket(day: CoachWeekDay, title: String, preference: String, now: Date,
                                  in context: ModelContext) throws -> UUID {
        let text = "隔离测试，原始完整确认处方。"
        let packet = ConfirmedDailyTrainingPlanPacket(version: 1, id: UUID(), localDay: day.localDay,
            timeZoneIdentifier: TimeZone.current.identifier, title: title, preferenceRevisionCode: preference,
            confirmedAt: now, confirmationReference: "本人确认完整隔离测试处方", sourceMarkdown: text,
            sourceSHA256: ConfirmedTrainingPlanService.digest(Data(text.utf8)), guidance: "实际留空", exercises: day.movements.map(\.exercise))
        let preview = try ConfirmedDailyTrainingPlanService.preview(packet, in: context)
        XCTAssertEqual(preview.conflicts, [])
        _ = try ConfirmedDailyTrainingPlanService.apply(expectedPreview: preview, in: context)
        return packet.id
    }

    func testTargetSingleReviewKeepsThirtyActualRowsAndGeneratesTwentyEightNewPlans() throws {
        let context = ModelContext(try container())
        let (id, now, date) = try targetFixture(in: context, withWeek: false)
        let before = try context.fetch(FetchDescriptor<SetLog>()).map { ($0.id, $0.actualReps, $0.rir) }
        let review = try TrainingCoachService.review(sessionID: id, now: now, in: context)
        XCTAssertEqual(review.observations.count, 7)
        XCTAssertEqual(review.completed, 30)
        XCTAssertEqual(review.observations.flatMap(\.actual).compactMap(\.rir).count, 1)
        let draft = try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context)
        XCTAssertEqual(draft.method, CoachWeekService.targetCompoundMethodVersion)
        XCTAssertEqual(draft.targetContext?.source.focus, "胸肩")
        let frozen = try XCTUnwrap(ConfirmedDailyTrainingPlanService.readback(id: XCTUnwrap(draft.targetContext?.source.scheduleID), in: context))
        XCTAssertEqual(frozen.packet.preferenceRevisionCode, "TP-20261113-08")
        XCTAssertEqual(frozen.packet.exercises.flatMap(\.plannedSets).count, 28)
        XCTAssertEqual(draft.preferenceCode, "TP-20261116-09")
        XCTAssertEqual(draft.items.count, 7)
        XCTAssertEqual(draft.items.flatMap { $0.exercise.plannedSets }.count, 28)
        let issues = try TrainingCoachService.blockingReasons(draft, now: now, in: context)
        XCTAssertFalse(issues.contains { $0.contains("全身复合") || $0.contains("来源4组") }, issues.joined(separator: "；"))
        XCTAssertTrue(issues.contains { $0.contains("周上下文") || $0.contains("腹部每周") }, issues.joined(separator: "；"))
        XCTAssertThrowsError(try TrainingCoachService.prepareConfirmation(draft, now: now, in: context))
        let after = try context.fetch(FetchDescriptor<SetLog>())
        XCTAssertEqual(after.count, before.count)
        for (id, reps, rir) in before { XCTAssertTrue(after.contains { $0.id == id && $0.actualReps == reps && $0.rir == rir }) }
        XCTAssertEqual(try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context).id, draft.id)
    }

    func testTargetSingleCompleteWeekCanConfirmAndReconcileWithoutChangingActual() throws {
        let store = try container(); let context = ModelContext(store)
        let (id, now, date) = try targetFixture(in: context, withWeek: true)
        var draft = try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context)
        XCTAssertEqual(Set(draft.targetContext?.input.confirmedGoals?.map(\.focus) ?? []), ["背腹", "胸背肩综合"])
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        draft = try TrainingCoachService.revise(draft, now: now, in: context)
        let issues = try TrainingCoachService.blockingReasons(draft, now: now, in: context)
        XCTAssertEqual(issues, [])
        let confirmation = try TrainingCoachService.prepareConfirmation(draft, now: now, in: context)
        let first = try TrainingCoachService.confirm(confirmation, now: now, in: context)
        XCTAssertEqual(try TrainingCoachService.confirm(confirmation, now: now.addingTimeInterval(86400), in: context), first)
        let readback = try XCTUnwrap(ConfirmedDailyTrainingPlanService.readback(id: first.scheduleID, in: ModelContext(store)))
        XCTAssertEqual(readback.packet.exercises.flatMap(\.plannedSets).count, 28)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SetLog>()), 30)
    }

    func testTargetSingleEditedIdentityAndChangedWeekBlockPrepareAndFinalConfirmation() throws {
        let context = ModelContext(try container())
        let (id, now, date) = try targetFixture(in: context, withWeek: true)
        var draft = try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context)
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        draft = try TrainingCoachService.revise(draft, now: now, in: context)
        let confirmation = try TrainingCoachService.prepareConfirmation(draft, now: now, in: context)
        var changed = draft; changed.items[0].exercise.equipment = "不能借用的新器械"
        changed = try TrainingCoachService.revise(changed, now: now, in: context)
        XCTAssertThrowsError(try TrainingCoachService.prepareConfirmation(changed, now: now, in: context))
        XCTAssertThrowsError(try TrainingCoachService.confirm(confirmation, now: now, in: context))
        let revisedWeek = ScheduledWorkout(templateID: UUID(), templateName: "新周占用", plannedDate: date)
        context.insert(revisedWeek); try context.save()
        let issues = try TrainingCoachService.blockingReasons(changed, now: now, in: context)
        XCTAssertTrue(issues.contains { $0.contains("周上下文已变化") })
        XCTAssertThrowsError(try TrainingCoachService.confirm(confirmation, now: now, in: context))
    }

    func testTargetSingleMissingConfirmedSourceCannotUseMutableTitleOrExerciseCounts() throws {
        let context = ModelContext(try container())
        let (id, now, date) = try targetFixture(in: context, withWeek: false)
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == id })
        session.scheduledWorkoutID = nil; session.templateName = "胸肩力量"; try context.save()
        let draft = try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context)
        XCTAssertEqual(try TrainingCoachService.review(sessionID: id, now: now, in: context).completed, 30)
        XCTAssertNil(draft.targetContext)
        XCTAssertTrue(try TrainingCoachService.blockingReasons(draft, now: now, in: context).contains { $0.contains("目标来源待核") })
    }

    func testTargetSingleUnknownSidesNeverBorrowLoadOrInventActualRIR() throws {
        let context = ModelContext(try container())
        let (id, now, date) = try targetFixture(in: context, withWeek: true)
        let logs = try context.fetch(FetchDescriptor<SetLog>()).filter { $0.sessionID == id }
        for log in logs { log.actualWeightSide = .unknown; log.actualRepsSide = .unknown }
        try context.save()
        let draft = try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context)
        XCTAssertTrue(draft.items.flatMap { $0.exercise.plannedSets }.allSatisfy { $0.weight == 0 })
        XCTAssertTrue(draft.items.contains { !$0.unitVerified })
        XCTAssertEqual(logs.compactMap(\.rir).count, 1)
        XCTAssertTrue(logs.allSatisfy { $0.actualWeightSide == .unknown && $0.actualRepsSide == .unknown })
    }

    func testTargetSingleFinalRejectsPacketThatDiffersFromReviewedDraft() throws {
        let context = ModelContext(try container())
        let (id, now, date) = try targetFixture(in: context, withWeek: true)
        var draft = try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context)
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        draft = try TrainingCoachService.revise(draft, now: now, in: context)
        var confirmation = try TrainingCoachService.prepareConfirmation(draft, now: now, in: context)
        confirmation.preview.packet.exercises[0].plannedSets.removeLast()
        confirmation.preview = try ConfirmedDailyTrainingPlanService.preview(confirmation.preview.packet, in: context)
        XCTAssertThrowsError(try TrainingCoachService.confirm(confirmation, now: now, in: context))
        XCTAssertTrue(try TrainingCoachService.confirmations(rows: TrainingCoachService.records(sessionID: id, in: context)).isEmpty)
        XCTAssertNil(try ConfirmedDailyTrainingPlanService.readback(id: draft.id, in: context))
    }

    func testCoach32OldSevenThirtyActualRowsGenerateNew32AndConfirmIdempotently() throws {
        let store = try container(), context = ModelContext(store)
        let (id, now, date) = try targetFixture(in: context, withWeek: true)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        let baseline = try context.fetch(FetchDescriptor<SetLog>()).map { "\($0.id)|\($0.actualWeight)|\($0.actualReps)|\($0.rir.map(String.init) ?? "nil")" }.sorted()
        var draft = try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context)
        XCTAssertEqual(draft.method, Coach32Planner.methodVersion)
        XCTAssertEqual(draft.items.count, 8)
        XCTAssertEqual(draft.items.flatMap { $0.exercise.plannedSets }.count, 32)
        XCTAssertEqual(try TrainingCoachService.review(sessionID: id, now: now, in: context).completed, 30)
        XCTAssertEqual(try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context).id,draft.id)
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        draft = try TrainingCoachService.revise(draft,now: now,in: context)
        XCTAssertEqual(try TrainingCoachService.blockingReasons(draft,now: now,in: context),[])
        let confirmation = try TrainingCoachService.prepareConfirmation(draft,now: now,in: context)
        XCTAssertNoThrow(try TrainingCoachService.validateStoredConfirmation(confirmation,rowID: confirmation.id,sessionID: id))
        let receipt = try TrainingCoachService.confirm(confirmation,now: now,in: context)
        XCTAssertEqual(try TrainingCoachService.confirm(confirmation,now: now.addingTimeInterval(86400),in: context),receipt)
        let readback = try XCTUnwrap(ConfirmedDailyTrainingPlanService.readback(id: receipt.scheduleID,in: ModelContext(store)))
        XCTAssertEqual(readback.packet.exercises.flatMap(\.plannedSets).count,32)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).map { "\($0.id)|\($0.actualWeight)|\($0.actualReps)|\($0.rir.map(String.init) ?? "nil")" }.sorted(),baseline)
        let backup = try DataExportService.createBackup(in: context)
        defer { try? FileManager.default.removeItem(at: backup) }
        let restored = try container()
        _ = try DataExportService.importBackup(Data(contentsOf: backup),into: restored.mainContext)
        XCTAssertEqual(try restored.mainContext.fetchCount(FetchDescriptor<SetLog>()),30)
    }

    func testCoach32DailyAdjustedMainOmissionAndForgedRestoreRejects() throws {
        let context = ModelContext(try container())
        let (id, now, date) = try targetFixture(in: context,withWeek: true)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        var draft = try TrainingCoachService.makeDraft(sessionID: id,date: date,now: now,in: context)
        let target = try XCTUnwrap(draft.targetContext)
        let main = try XCTUnwrap(target.day.movements.first { $0.roles.contains("水平推") && $0.plannedDrop == nil })
        let triceps = try XCTUnwrap(target.day.movements.first { $0.roles.contains("肘伸") })
        let changed = try Coach32Planner.adjusted(target.day,changes: [
            .retainSets(exerciseID: main.id,setIDs: Array(main.exercise.plannedSets.prefix(2)).map(\.id)),
            .omit(exerciseID: triceps.id)],reason: "本日时间安排明确减量",input: target.input)
        draft.targetContext?.day = changed
        draft.items = changed.movements.map { movement in
            var item = draft.items.first { $0.id == movement.id }!
            item.exercise = movement.exercise; item.unitVerified = true; return item
        }
        draft = try TrainingCoachService.revise(draft,now: now,in: context)
        XCTAssertEqual(try TrainingCoachService.blockingReasons(draft,now: now,in: context),[])
        let confirmation = try TrainingCoachService.prepareConfirmation(draft,now: now,in: context)
        _ = try TrainingCoachService.confirm(confirmation,now: now,in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SetLog>()),30)
        XCTAssertEqual(draft.items.count,7)
        XCTAssertEqual(draft.items.flatMap { $0.exercise.plannedSets }.count,26)
        var forged = draft
        forged.targetContext?.day.movements[0].exercise.plannedSets.removeLast()
        forged.items[0].exercise.plannedSets.removeLast()
        forged.targetContext?.day.blockers = []
        XCTAssertThrowsError(try TrainingCoachService.validateStoredDraft(forged,rowID: forged.id,sessionID: id))
        var sealed = confirmation; sealed.preview.packet.exercises.removeLast()
        XCTAssertThrowsError(try TrainingCoachService.validateStoredConfirmation(sealed,rowID: sealed.id,sessionID: id))
    }

    func testCoach32DailySourceChangeAndMutableTitleCannotApprove() throws {
        let context = ModelContext(try container())
        let (id, now, date) = try targetFixture(in: context,withWeek: true)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        var draft = try TrainingCoachService.makeDraft(sessionID: id,date: date,now: now,in: context)
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        draft = try TrainingCoachService.revise(draft,now: now,in: context)
        let confirmation = try TrainingCoachService.prepareConfirmation(draft,now: now,in: context)
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == id })
        session.templateName = "任意可修改标题"
        try context.save()
        XCTAssertEqual(try TrainingCoachService.blockingReasons(draft,now: now,in: context),[])
        var morning = CoachFeedback(stage: "morning",pain: "none",function: "normal",recovery: "poor")
        morning.note = "新反馈"
        try TrainingCoachService.saveFeedback(morning,sessionID: id,now: now,in: context)
        XCTAssertThrowsError(try TrainingCoachService.confirm(confirmation,now: now,in: context))
        session.scheduledWorkoutID = nil; try context.save()
        XCTAssertThrowsError(try TrainingCoachService.makeDraft(sessionID: id,date: date,now: now,in: context))
    }

    func testCoach32FullWeekPrepareFinalRestoreAndClearedBlockers() throws {
        let store = try container(),context = ModelContext(store)
        let (_,fixtureNow,date) = try targetFixture(in: context,withWeek: false)
        let now = min(fixtureNow,Date.now)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        let input = try CoachWeekService.capture(start: date,exception: nil,now: now,ruleMethod: Coach32Planner.methodVersion,in: context)
        let goals = CoachWeekService.defaultGoals(start: date,zone: .current,ruleMethod: Coach32Planner.methodVersion)
        let draft = try CoachWeekService.generate(input: input,goals: goals,now: now)
        XCTAssertEqual(draft.days.filter { $0.kind == .strength }.map { $0.movements.flatMap { $0.exercise.plannedSets }.count },[32,32,32])
        XCTAssertEqual(draft.days.flatMap(\.blockers),[])
        XCTAssertEqual(draft.weeklyShortfall,[])
        try CoachWeekService.save(draft,in: context)
        var forged = draft.days
        let index = try XCTUnwrap(forged.firstIndex { $0.kind == .strength })
        forged[index].movements.removeLast();forged[index].blockers = []
        let changed = try CoachWeekService.revise(draft,days: forged,edits: [CoachWeekEdit(id: UUID(),day: forged[index].localDay,field: "动作",before: "8",after: "7",reason: "非法正常减量验证")],candidates: [],in: context)
        XCTAssertThrowsError(try CoachWeekService.prepareConfirmation(changed,now: now,in: context))
        let repaired = try CoachWeekService.revise(changed,days: draft.days,edits: [CoachWeekEdit(id: UUID(),day: forged[index].localDay,field: "动作",before: "7",after: "8",reason: "恢复完整正常课")],candidates: [],in: context)
        let request = try CoachWeekService.prepareConfirmation(repaired,now: now,in: context)
        var member = try XCTUnwrap(request.members.first { $0.packet.exercises.count == 8 }).packet
        var source = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(member.sourceMarkdown.utf8)) as? [String:Any])
        source.removeValue(forKey: "sourceFingerprint")
        member.sourceMarkdown = String(decoding: try JSONSerialization.data(withJSONObject: source),as: UTF8.self)
        member.sourceSHA256 = ConfirmedTrainingPlanService.digest(Data(member.sourceMarkdown.utf8));member.exercises.removeLast()
        XCTAssertThrowsError(try ConfirmedDailyTrainingPlanService.preview(member,in: context))
        try ConfirmedDailyTrainingPlanService.applyCoachWeek(request,in: context,now: now)
        try ConfirmedDailyTrainingPlanService.applyCoachWeek(request,in: context,now: now)
        XCTAssertEqual(request.members.filter { $0.packet.exercises.count == 8 }.count,3)
        let backup = try DataExportService.createBackup(in: context)
        defer { try? FileManager.default.removeItem(at: backup) }
        let destination = try container()
        _ = try DataExportService.importBackup(Data(contentsOf: backup),into: destination.mainContext)
        XCTAssertEqual(try destination.mainContext.fetchCount(FetchDescriptor<SetLog>()),30)
    }

    func testCoach32ForgedDailyBackupFailsBeforeAnyRowsAreWritten() throws {
        let context = ModelContext(try container())
        let (id,now,date) = try targetFixture(in: context,withWeek: true)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        let draft = try TrainingCoachService.makeDraft(sessionID: id,date: date,now: now,in: context)
        let url = try DataExportService.createBackup(in: context)
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try Data(contentsOf: url)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String:Any])
        var rows = try XCTUnwrap(object["trainingCoachRecords"] as? [[String:Any]])
        let index = try XCTUnwrap(rows.firstIndex { ($0["id"] as? String)?.uppercased() == draft.id.uuidString })
        var forged = draft
        forged.items.removeLast();forged.targetContext?.day.movements.removeLast();forged.targetContext?.day.blockers = []
        rows[index]["payloadJSON"] = try TrainingCoachService.encode(forged)
        object["trainingCoachRecords"] = rows
        let destination = try container()
        XCTAssertThrowsError(try DataExportService.importBackup(JSONSerialization.data(withJSONObject: object),into: destination.mainContext))
        XCTAssertEqual(try destination.mainContext.fetchCount(FetchDescriptor<WorkoutSession>()),0)
        XCTAssertEqual(try destination.mainContext.fetchCount(FetchDescriptor<TrainingCoachRecord>()),0)
        var legacy = draft;legacy.method = CoachWeekService.targetCompoundMethodVersion
        XCTAssertThrowsError(try TrainingCoachService.validateStoredDraft(legacy,rowID: legacy.id,sessionID: id))
    }

    func testCoach32ExactR4FrozenTitlesResolveButLiveTitlesDoNot() throws {
        let context = ModelContext(try container())
        let (_,now,_) = try targetFixture(in: context,withWeek: false)
        let original = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.confirmedDailyImportJSON != nil })
        let old = try XCTUnwrap(ConfirmedDailyTrainingPlanService.readback(id: original.id,in: context))
        for (offset,title,focus) in [(1,"背部＋二头/肘屈＋腹部","背腹"),(2,"肩部综合＋胸三头＋背部维持＋腹部","胸背肩综合")] {
            var packet = old.packet;packet.id = UUID();packet.title = title + " · R4 · 32组"
            packet.localDay = TrainingLocalDate.key(TrainingLocalDate.date(old.packet.localDay,timeZone: .current)!.addingDays(-offset))
            packet.preferenceRevisionCode = try TrainingPreferenceService.current(in: context,on: TrainingLocalDate.date(packet.localDay,timeZone: .current)!)!.revisionCode
            packet.confirmedAt = old.packet.confirmedAt
            XCTAssertLessThanOrEqual(packet.confirmedAt,Date.now)
            _ = try ConfirmedDailyTrainingPlanService.apply(expectedPreview: ConfirmedDailyTrainingPlanService.preview(packet,in: context),in: context)
            let schedule = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == packet.id })
            XCTAssertEqual(try CoachWeekService.confirmedTarget(scheduleID: packet.id,ruleMethod: Coach32Planner.methodVersion,in: context)?.focus,focus)
            XCTAssertNil(try CoachWeekService.confirmedTarget(scheduleID: packet.id,in: context))
            schedule.templateName = "任意活标题";try context.save()
            XCTAssertThrowsError(try CoachWeekService.confirmedTarget(scheduleID: packet.id,ruleMethod: Coach32Planner.methodVersion,in: context))
            schedule.templateName = packet.title;try context.save()
        }
        let fake = ScheduledWorkout(templateID: UUID(),templateName: "背部＋二头/肘屈＋腹部",plannedDate: now.addingDays(10))
        context.insert(fake);try context.save()
        XCTAssertThrowsError(try CoachWeekService.confirmedTarget(scheduleID: fake.id,ruleMethod: Coach32Planner.methodVersion,in: context))
    }

    func testCoach32RecognizableMalformedPacketFailsClosedAndFrozenProofCannotBeRemoved() throws {
        let context = ModelContext(try container())
        let (id,now,date) = try targetFixture(in: context,withWeek: true)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        var draft = try TrainingCoachService.makeDraft(sessionID: id,date: date,now: now,in: context)
        XCTAssertNotNil(draft.targetContext?.coach32Source)
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        draft = try TrainingCoachService.revise(draft,now: now,in: context)
        let confirmation = try TrainingCoachService.prepareConfirmation(draft,now: now,in: context)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(confirmation.preview.packet.sourceMarkdown.utf8)) as? [String:Any])
        object.removeValue(forKey: "sourceFingerprint")
        var packet = confirmation.preview.packet
        packet.sourceMarkdown = String(decoding: try JSONSerialization.data(withJSONObject: object,options: [.sortedKeys]),as: UTF8.self)
        packet.sourceSHA256 = ConfirmedTrainingPlanService.digest(Data(packet.sourceMarkdown.utf8));packet.exercises.removeLast()
        XCTAssertThrowsError(try ConfirmedDailyTrainingPlanService.preview(packet,in: context))
        var legacy = draft;legacy.method = "APP-COACH-2"
        packet.sourceMarkdown = try TrainingCoachService.encode(legacy);packet.sourceSHA256 = ConfirmedTrainingPlanService.digest(Data(packet.sourceMarkdown.utf8))
        XCTAssertThrowsError(try ConfirmedDailyTrainingPlanService.preview(packet,in: context))
        var noProof = draft;noProof.targetContext?.coach32Source = nil
        XCTAssertThrowsError(try TrainingCoachService.validateStoredDraft(noProof,rowID: noProof.id,sessionID: id))
        var wrongProof = draft
        let proof = try XCTUnwrap(draft.targetContext?.coach32Source)
        wrongProof.targetContext?.coach32Source = Coach32SourceProof(sourceJSON: "{}",schedule: proof.schedule)
        XCTAssertThrowsError(try TrainingCoachService.validateStoredDraft(wrongProof,rowID: wrongProof.id,sessionID: id))
        XCTAssertNil(try ConfirmedDailyTrainingPlanService.readback(id: draft.id,in: context))
    }

    func testCoach32RestoreValidatesPresentSourceOutputAndActualMergePrecedence() throws {
        let store = try container(),context = ModelContext(store)
        let (id,now,date) = try targetFixture(in: context,withWeek: true)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        var draft = try TrainingCoachService.makeDraft(sessionID: id,date: date,now: now,in: context)
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        draft = try TrainingCoachService.revise(draft,now: now,in: context)
        let confirmation = try TrainingCoachService.prepareConfirmation(draft,now: now,in: context)
        let receipt = try TrainingCoachService.confirm(confirmation,now: now,in: context)
        let url = try DataExportService.createBackup(in: context)
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try Data(contentsOf: url)
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String:Any])
        let sourceID = try XCTUnwrap(draft.targetContext?.source.scheduleID)
        for damagedID in [sourceID,receipt.scheduleID] {
            var object = original
            var schedules = object["schedules"] as! [[String:Any]]
            let index = try XCTUnwrap(schedules.firstIndex { ($0["id"] as? String)?.uppercased() == damagedID.uuidString })
            let json = schedules[index]["planSnapshotJSON"] as! String
            var movements = try JSONSerialization.jsonObject(with: Data(json.utf8)) as! [[String:Any]]
            movements.removeLast()
            schedules[index]["planSnapshotJSON"] = String(decoding: try JSONSerialization.data(withJSONObject: movements),as: UTF8.self)
            object["schedules"] = schedules
            let empty = try container()
            XCTAssertThrowsError(try DataExportService.importBackup(JSONSerialization.data(withJSONObject: object),into: empty.mainContext))
            XCTAssertEqual(try empty.mainContext.fetchCount(FetchDescriptor<TrainingCoachRecord>()),0)
            let merged = try container()
            _ = try DataExportService.importBackup(data,into: merged.mainContext)
            let current = try XCTUnwrap(merged.mainContext.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == damagedID })
            current.planSnapshotJSON = schedules[index]["planSnapshotJSON"] as? String
            try merged.mainContext.save()
            XCTAssertThrowsError(try DataExportService.importBackup(data,into: merged.mainContext))
        }
        var disconnected = original
        var sessions = disconnected["sessions"] as! [[String:Any]]
        let sourceIndex = try XCTUnwrap(sessions.firstIndex { ($0["id"] as? String)?.uppercased() == id.uuidString })
        sessions[sourceIndex].removeValue(forKey: "scheduledWorkoutID");disconnected["sessions"] = sessions
        let empty = try container()
        XCTAssertThrowsError(try DataExportService.importBackup(JSONSerialization.data(withJSONObject: disconnected),into: empty.mainContext))
        let merged = try container()
        _ = try DataExportService.importBackup(data,into: merged.mainContext)
        let session = try XCTUnwrap(merged.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == id })
        session.scheduledWorkoutID = nil;try merged.mainContext.save()
        XCTAssertThrowsError(try DataExportService.importBackup(data,into: merged.mainContext))
    }

    func testCoach32HistoricalMovedOrDeletedSchedulesRestoreWithReceiptsAndProof() throws {
        let context = ModelContext(try container())
        let (id,now,date) = try targetFixture(in: context,withWeek: true)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        var draft = try TrainingCoachService.makeDraft(sessionID: id,date: date,now: now,in: context)
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        draft = try TrainingCoachService.revise(draft,now: now,in: context)
        let confirmation = try TrainingCoachService.prepareConfirmation(draft,now: now,in: context)
        let receipt = try TrainingCoachService.confirm(confirmation,now: now,in: context)
        let output = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == receipt.scheduleID })
        try ScheduleService.reschedule(output,to: date.addingDays(1),in: context)
        var url = try DataExportService.createBackup(in: context)
        let moved = try container()
        _ = try DataExportService.importBackup(Data(contentsOf: url),into: moved.mainContext)
        try FileManager.default.removeItem(at: url)
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: output.id,in: moved.mainContext)?.packet.localDay,draft.localDay)
        try ScheduleService.deleteManual(output,in: context)
        let sourceID = try XCTUnwrap(draft.targetContext?.source.scheduleID)
        let source = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == sourceID })
        try ScheduleService.deleteManual(source,in: context)
        url = try DataExportService.createBackup(in: context)
        defer { try? FileManager.default.removeItem(at: url) }
        let destination = try container()
        _ = try DataExportService.importBackup(Data(contentsOf: url),into: destination.mainContext)
        XCTAssertNil(try ConfirmedDailyTrainingPlanService.readback(id: receipt.scheduleID,in: destination.mainContext))
        XCTAssertTrue(try TrainingCoachService.hasReceipt(confirmation,rows: TrainingCoachService.records(sessionID: id,in: destination.mainContext)))
        XCTAssertEqual(try destination.mainContext.fetchCount(FetchDescriptor<SetLog>()),30)
    }

    func testNestedSourceProofStoragePreservesEvidenceWithinPacketLimit() throws {
        let store = try container(), context = ModelContext(store)
        let (id, now, date) = try targetFixture(in: context, withWeek: true)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        let draft = try TrainingCoachService.makeDraft(sessionID: id, date: date, now: now, in: context)
        let original = try XCTUnwrap(draft.targetContext?.coach32Source)
        let source = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(original.sourceJSON.utf8)) as? [String: Any])
        let archived = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        let legacyObject: [String: Any] = ["sourceJSON": original.sourceJSON, "schedule": try XCTUnwrap(archived["schedule"])]
        let legacy = try JSONDecoder().decode(Coach32SourceProof.self, from: JSONSerialization.data(withJSONObject: legacyObject))
        XCTAssertEqual(legacy.sourceJSON, original.sourceJSON)
        XCTAssertEqual(legacy.schedule, original.schedule)
        let legacyRoundTrip = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as? [String: Any])
        XCTAssertEqual(Set(legacyRoundTrip.keys), ["sourceJSON", "schedule"])
        var corrupt = archived
        corrupt["compressedSource"] = Data([1, 2, 3]).base64EncodedString()
        XCTAssertThrowsError(try JSONDecoder().decode(Coach32SourceProof.self, from: JSONSerialization.data(withJSONObject: corrupt)))
        var conflicting = archived
        conflicting["sourceJSON"] = original.sourceJSON
        XCTAssertThrowsError(try JSONDecoder().decode(Coach32SourceProof.self, from: JSONSerialization.data(withJSONObject: conflicting)))
        let oversized = Coach32SourceProof(sourceJSON: String(repeating: "x", count: 4_194_305), schedule: original.schedule)
        XCTAssertThrowsError(try JSONEncoder().encode(oversized))
        var proof = original
        for generation in 1...12 {
            let encoded = try JSONEncoder().encode(proof)
            XCTAssertEqual(try JSONDecoder().decode(Coach32SourceProof.self, from: encoded), proof)
            let object = try JSONSerialization.jsonObject(with: encoded)
            let markdown = try JSONSerialization.data(withJSONObject: ["targetContext": ["coach32Source": object]], options: [.sortedKeys])
            guard markdown.count <= 1_048_576 else {
                return XCTFail("Nested proof exceeded the unchanged packet limit at generation \(generation): \(markdown.count) bytes > 1048576")
            }
            var next = source
            var packet = try XCTUnwrap(next["packet"] as? [String: Any])
            packet["sourceMarkdown"] = String(decoding: markdown, as: UTF8.self)
            next["packet"] = packet
            proof = Coach32SourceProof(sourceJSON: String(decoding: try JSONSerialization.data(withJSONObject: next, options: [.sortedKeys]), as: UTF8.self), schedule: original.schedule)
        }
    }

    func testCoach32ProofRoundTripPreservesFractionalSourceMetadataAndFreshPrepare() throws {
        let context = ModelContext(try container())
        let (id,now,date) = try targetFixture(in: context,withWeek: true)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        let sourceSession = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == id })
        let source = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == sourceSession.scheduledWorkoutID })
        let created = Date(timeIntervalSinceReferenceDate: 816000000.1234567)
        let updated = created.addingTimeInterval(0.7654321)
        source.createdAt = created;source.updatedAt = updated;try context.save()
        var draft = try TrainingCoachService.makeDraft(sessionID: id,date: date,now: now,in: context)
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        draft = try TrainingCoachService.revise(draft,now: now,in: context)
        let roundTrip = try JSONDecoder().decode(CoachDraft.self,from: Data(TrainingCoachService.encode(draft).utf8))
        XCTAssertEqual(roundTrip,draft)
        XCTAssertNoThrow(try TrainingCoachService.prepareConfirmation(roundTrip,now: now,in: context))
        let url = try DataExportService.createBackup(in: context)
        defer { try? FileManager.default.removeItem(at: url) }
        let restored = try container()
        _ = try DataExportService.importBackup(Data(contentsOf: url),into: restored.mainContext)
        let restoredSource = try XCTUnwrap(restored.mainContext.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == source.id })
        XCTAssertEqual(restoredSource.createdAt,created);XCTAssertEqual(restoredSource.updatedAt,updated)
        XCTAssertEqual(source.createdAt,created);XCTAssertEqual(source.updatedAt,updated)
    }

}
