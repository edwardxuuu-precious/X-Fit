import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class ScheduledPlanEditTests: XCTestCase {
    private struct Fixture {
        let container: ModelContainer
        let strength: Exercise
        let cardio: Exercise
        let date: Date

        @MainActor var context: ModelContext { container.mainContext }
        var localDay: String { TrainingLocalDate.key(date) }
    }

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            Exercise.self, WorkoutTemplate.self, TemplateExercise.self, ScheduledWorkout.self,
            WorkoutSession.self, SessionExercise.self, SetLog.self, TrainingCoachRecord.self,
            NutritionTarget.self, MealEntry.self, DailyBodyCheckIn.self, BodyMeasurement.self,
            HydrationEntry.self, JumpRopeEntry.self, SedentarySession.self,
            TrainingPreferenceRevision.self, TrainingProgramRevision.self, FatLossProgram.self,
            ProgramTargetRevision.self, RecipeVersion.self, PlannedMeal.self, ProgramDailyLog.self,
            ProgramHealthRecord.self, ProgramWeeklyReview.self, ProgramWorkoutLink.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func fixture() throws -> Fixture {
        let store = try makeContainer()
        let strength = Exercise(name: "测试腿举", muscleGroup: "腿部", equipment: "腿举机")
        let cardio = Exercise(name: "轻松单车／椭圆机", muscleGroup: "心肺", equipment: "单车或椭圆机", volumeUnit: .second)
        store.mainContext.insert(strength)
        store.mainContext.insert(cardio)
        let date = Date.now.addingDays(-1)
        _ = try TrainingPreferenceService.append(snapshot: .confirmed, effectiveAt: date.addingDays(-10),
            reason: "计划编辑测试", in: store.mainContext)
        return Fixture(container: store, strength: strength, cardio: cardio, date: date)
    }

    private func draft(_ kind: ScheduledPlanKind, fixture: Fixture) -> ScheduledPlanDraft {
        switch kind {
        case .strength:
            return .strength(.init(muscleGroups: ["腿部"], defaultPlanPattern: .fixed,
                exercises: [.init(exerciseID: fixture.strength.id, plannedSets: [.init(weight: 20, reps: 12)],
                    planPattern: .fixed, restSeconds: 90)]))
        case .cardio:
            return .cardio(.init(exerciseID: fixture.cardio.id, exerciseName: "椭圆机",
                targetSeconds: 2400, notes: "热身 300 秒；主段 1800 秒；缓和 300 秒"))
        case .jumpRope:
            return .jumpRope(.init(targetCount: 120, activeSeconds: 60, elapsedSeconds: 100, notes: "分三组"))
        }
    }

    private func create(_ kind: ScheduledPlanKind, fixture: Fixture) throws -> ScheduledWorkout {
        switch draft(kind, fixture: fixture) {
        case .strength(let plan):
            return try DailyPlanService.append(on: fixture.date, muscleGroups: plan.muscleGroups,
                exercises: plan.exercises, in: fixture.context)
        case .cardio:
            return try CardioWorkoutService.append(date: fixture.date, exerciseID: fixture.cardio.id,
                name: "轻松单车", targetSeconds: 2400, in: fixture.context)
        case .jumpRope(let plan):
            return try TrainingDateMenuService.saveJumpRopePlan(plan, localDay: fixture.localDay, in: fixture.context)
        }
    }

    private func packet(_ exercise: Exercise, fixture: Fixture, name: String, amount: Int) -> ConfirmedDailyTrainingPlanPacket {
        let markdown = "# 已确认的隔离计划"
        let plan = WorkoutSetPlan(weight: exercise.volumeUnit == .kilogram ? 20 : 0, reps: amount,
            actualDefaultPolicy: .blank, prescription: .init(label: "确认目标", repsLower: amount, repsUpper: amount,
                rirLower: nil, rirUpper: nil, restLowerSeconds: 0, restUpperSeconds: 0))
        return ConfirmedDailyTrainingPlanPacket(version: 1, id: UUID(), localDay: fixture.localDay,
            timeZoneIdentifier: TimeZone.current.identifier, title: name,
            preferenceRevisionCode: TrainingPreferenceSnapshot.confirmed.revisionCode,
            confirmedAt: .now, confirmationReference: "TEST", sourceMarkdown: markdown,
            sourceSHA256: ConfirmedTrainingPlanService.digest(Data(markdown.utf8)),
            guidance: "对照实际器材", exercises: [.init(catalogExerciseID: exercise.id, catalogName: exercise.name,
                equipment: exercise.equipment, volumeUnit: exercise.volumeUnit, displayName: name,
                loadGuidance: "保留分段", notes: "热身、主段、缓和", plannedSets: [plan])])
    }

    func testAllSixTypeConversionsCreateOneCurrentScheduleAndRecordAgainstIt() throws {
        for sourceKind in ScheduledPlanKind.allCases {
            for targetKind in ScheduledPlanKind.allCases where targetKind != sourceKind {
                let fixture = try fixture(), context = fixture.context
                let original = try create(sourceKind, fixture: fixture)
                let sibling = try create(.strength, fixture: fixture)
                let siblingBefore = ScheduleManagementState(sibling)
                let baseline = try ScheduledPlanEditService.begin(scheduleID: original.id, in: context)
                XCTAssertEqual(baseline.kind, sourceKind)
                let digest = try OwnerScheduleReplacement.digest(original)
                let replacement = try ScheduledPlanEditService.save(draft(targetKind, fixture: fixture),
                    expected: baseline, in: context)
                XCTAssertNotEqual(replacement.id, original.id)
                XCTAssertEqual(TrainingScheduleDate.localDay(replacement), fixture.localDay)
                XCTAssertEqual(try OwnerScheduleReplacement.digest(original), digest)
                XCTAssertEqual(original.status, .skipped)
                XCTAssertEqual(ScheduleManagementState(sibling), siblingBefore)
                let all = try context.fetch(FetchDescriptor<ScheduledWorkout>())
                XCTAssertEqual(all.count, 3)
                XCTAssertEqual(try ConfirmedDailyTrainingPlanService.validatedOwnerReplacements(in: all), [replacement.id: original.id])
                XCTAssertThrowsError(try ScheduledPlanEditService.save(draft(targetKind, fixture: fixture),
                    expected: baseline, in: context))
                XCTAssertThrowsError(try ScheduleService.restoreManaged(original, in: context))
                let current = try ScheduledPlanEditService.begin(scheduleID: replacement.id, in: context)
                XCTAssertEqual(current.kind, targetKind)

                if targetKind == .jumpRope {
                    let actual = try TrainingDateMenuService.recordJumpRope(schedule: replacement, count: 120,
                        active: 60, elapsed: 100, at: fixture.date, in: context)
                    XCTAssertEqual(try context.fetch(FetchDescriptor<JumpRopeEntry>()).first(where: { $0.id == actual })?.scheduledWorkoutID,
                        replacement.id)
                } else {
                    let actual = targetKind == .cardio
                        ? try CardioWorkoutService.record(schedule: replacement, seconds: 2400, level: 3, in: context)
                        : try WorkoutService.start(schedule: replacement, in: context)
                    XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).first(where: { $0.id == actual })?.scheduledWorkoutID,
                        replacement.id)
                }
            }
        }
    }

    func testConcreteCardioSwapKeepsTheOriginalImportAndSurvivesBackupRestore() throws {
        let fixture = try fixture(), context = fixture.context
        let packet = packet(fixture.cardio, fixture: fixture, name: "固定单车连续骑行", amount: 2400)
        let preview = try ConfirmedDailyTrainingPlanService.preview(packet, in: context)
        let originalReadback = try XCTUnwrap(ConfirmedDailyTrainingPlanService.applyWeek(expectedPreviews: [preview], in: context).first)
        let baseline = try ScheduledPlanEditService.begin(scheduleID: packet.id, in: context)
        guard case .cardio(var cardio)? = baseline.draft else { return XCTFail("原有氧计划无法编辑") }
        let choices = ScheduledPlanEditService.cardioChoices(from: [fixture.cardio])
        XCTAssertEqual(Set(choices.map(\.exerciseName)), ["室内单车骑行", "椭圆机"])
        XCTAssertEqual(Set(choices.map(\.exerciseID)), [fixture.cardio.id])
        cardio.exerciseName = "椭圆机"
        let current = try ScheduledPlanEditService.save(.cardio(cardio), expected: baseline, in: context)
        XCTAssertEqual(current.templateName, "椭圆机")
        XCTAssertEqual(current.planSnapshot.first?.exerciseName, "椭圆机")
        XCTAssertEqual(current.planSnapshot.first?.exerciseNotes, cardio.notes)
        XCTAssertEqual(CardioWorkoutPresentation.plan(current)?.durationSeconds, 2400)
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.applyWeek(expectedPreviews: [preview], in: context).first, originalReadback)
        let actual = try CardioWorkoutService.record(schedule: current, seconds: 2400, level: 2, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SessionExercise>()).first(where: { $0.sessionID == actual })?.exerciseName,
            "椭圆机")

        let backup = try DataExportService.createBackup(in: context)
        defer { try? FileManager.default.removeItem(at: backup) }
        let data = try Data(contentsOf: backup)
        let wire = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(wire["schemaVersion"] as? Int, 22)
        let restored = try makeContainer()
        _ = try DataExportService.importBackup(data, into: restored.mainContext)
        let schedules = try restored.mainContext.fetch(FetchDescriptor<ScheduledWorkout>())
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.validatedOwnerReplacements(in: schedules), [current.id: packet.id])
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: packet.id, in: restored.mainContext), originalReadback)
        XCTAssertEqual(schedules.first(where: { $0.id == current.id })?.planSnapshot, current.planSnapshot)
        XCTAssertEqual(try restored.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first(where: { $0.id == actual })?.scheduledWorkoutID,
            current.id)
    }

    func testImportedStrengthEditAfterRescheduleReplaysAndRejectsUnsanctionedTemplateChanges() throws {
        let fixture = try fixture(), context = fixture.context
        let packet = packet(fixture.strength, fixture: fixture, name: "确认力量处方", amount: 12)
        let preview = try ConfirmedDailyTrainingPlanService.preview(packet, in: context)
        let originalReadback = try XCTUnwrap(ConfirmedDailyTrainingPlanService.applyWeek(expectedPreviews: [preview], in: context).first)
        let schedule = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == packet.id })
        _ = try ScheduleService.rescheduleManaged(schedule, to: fixture.date.addingDays(1), in: context)
        let baseline = try ScheduledPlanEditService.begin(scheduleID: packet.id, in: context)
        guard case .strength(var strength)? = baseline.draft, let first = strength.exercises.first else {
            return XCTFail("原力量处方无法编辑")
        }
        var plans = first.plannedSets
        plans[0].weight = 25
        let revisedNotes = "热身后先做核心稳定练习，再与开场准备组穿插。"
        strength.exercises[0] = DailyPlanExerciseInput(exerciseID: first.exerciseID, plannedSets: plans,
            planPattern: first.planPattern, patternSource: first.patternSource, restSeconds: first.restSeconds,
            exerciseNotes: revisedNotes)
        let edited = try ScheduledPlanEditService.save(.strength(strength), expected: baseline, in: context)
        XCTAssertEqual(edited.id, packet.id)
        XCTAssertNotEqual(edited.templateID, originalReadback.schedule.templateID)
        let replayed = try XCTUnwrap(ConfirmedDailyTrainingPlanService.applyWeek(expectedPreviews: [preview], in: context).first)
        XCTAssertEqual(replayed.schedule.exercises.first?.plannedSets.first?.weight, 25)
        XCTAssertEqual(replayed.schedule.exercises.first?.exerciseNotes, revisedNotes)
        XCTAssertEqual(fixture.strength.notes, "")
        XCTAssertEqual(replayed.packet, originalReadback.packet)
        let editedTemplate = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutTemplate>()).first { $0.id == edited.templateID })
        XCTAssertEqual(editedTemplate.plannedForDate, originalReadback.schedule.plannedDate)
        let editedItem = try XCTUnwrap(context.fetch(FetchDescriptor<TemplateExercise>()).first { $0.templateID == edited.templateID })
        editedItem.restSeconds += 1
        try context.save()
        XCTAssertThrowsError(try ConfirmedDailyTrainingPlanService.applyWeek(expectedPreviews: [preview], in: context))
    }

    func testFailedReplacementRestoresAllRowsAndRejectsOutOfDateBaseline() throws {
        let fixture = try fixture(), context = fixture.context
        let original = try create(.strength, fixture: fixture)
        let baseline = try ScheduledPlanEditService.begin(scheduleID: original.id, in: context)
        let before = ScheduleManagementState(original)
        enum Failure: Error { case save }
        XCTAssertThrowsError(try ScheduledPlanEditService.save(draft(.jumpRope, fixture: fixture),
            expected: baseline, in: context, commit: { _ in throw Failure.save }))
        XCTAssertEqual(ScheduleManagementState(original), before)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutTemplate>()), 1)
        XCTAssertFalse(context.hasChanges)
        _ = try ScheduleService.rescheduleManaged(original, to: fixture.date.addingDays(2), in: context)
        XCTAssertThrowsError(try ScheduledPlanEditService.save(draft(.cardio, fixture: fixture), expected: baseline, in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), 1)
    }

    func testTypedRopeEditIsInPlaceAndUnchangedSaveDoesNotRunTheCommit() throws {
        let fixture = try fixture(), context = fixture.context
        let schedule = try create(.jumpRope, fixture: fixture)
        let baseline = try ScheduledPlanEditService.begin(scheduleID: schedule.id, in: context)
        guard case .jumpRope(var rope)? = baseline.draft else { return XCTFail("原跳绳目标无法编辑") }
        _ = try ScheduledPlanEditService.save(.jumpRope(rope), expected: baseline, in: context, commit: { _ in
            XCTFail("无修改的保存不应提交")
        })
        rope.targetCount = 160
        let edited = try ScheduledPlanEditService.save(.jumpRope(rope), expected: baseline, in: context)
        XCTAssertEqual(edited.id, schedule.id)
        XCTAssertEqual(edited.jumpRopePlan, rope)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), 1)
    }

    func testNaturalCardioNamesResolveChoicesArtworkAndTechniqueGuides() throws {
        let bikeEllipticalID = try XCTUnwrap(UUID(uuidString: "B14AEC6E-5425-444A-A00E-82DFE44C54EA"))
        let treadmillID = try XCTUnwrap(UUID(uuidString: "F16408B6-8C53-581D-AA5E-D461E5381A42"))
        let bikeElliptical = Exercise(id: bikeEllipticalID, name: "轻松单车／椭圆机", muscleGroup: "心肺",
            equipment: "单车或椭圆机", volumeUnit: .second)
        let treadmill = Exercise(id: treadmillID, name: "跑步机坡度走", muscleGroup: "心肺",
            equipment: "跑步机", volumeUnit: .second)
        let choices = ScheduledPlanEditService.cardioChoices(from: [bikeElliptical, treadmill])
        XCTAssertEqual(Set(choices.map(\.exerciseName)), ["室内单车骑行", "椭圆机", "跑步机爬坡"])
        XCTAssertEqual(choices.first(where: { $0.exerciseName == "跑步机爬坡" })?.exerciseID, treadmillID)

        for (id, name, equipment) in [
            (ExerciseCatalogService.indoorBikeExerciseID, "室内单车骑行", "固定单车"),
            (ExerciseCatalogService.indoorBikeExerciseID, "单车有氧", "固定单车"),
            (ExerciseCatalogService.indoorBikeExerciseID, "固定单车连续骑行", "固定单车"),
            (bikeEllipticalID, "室内单车骑行", "单车或椭圆机"),
            (bikeEllipticalID, "室内单车骑行 · 稳定有氧35分钟", "单车或椭圆机"),
            (bikeEllipticalID, "单车有氧", "单车或椭圆机"),
            (bikeEllipticalID, "椭圆机", "单车或椭圆机"),
            (bikeEllipticalID, "固定单车连续骑行", "单车或椭圆机"),
            (bikeEllipticalID, "椭圆机连续训练", "单车或椭圆机"),
            (treadmillID, "跑步机爬坡", "跑步机"),
            (treadmillID, "跑步机坡度走", "跑步机"),
        ] {
            XCTAssertNotNil(ExerciseArtwork.image(exerciseID: id, name: name), "Missing artwork for \(name)")
            XCTAssertNotNil(ExerciseTechniqueCatalog.bundled.personalEntry(id: id, rawName: name, equipment: equipment),
                "Missing technique guide for \(name)")
        }

        XCTAssertEqual(ScheduledPlanEditor.cardioSymbol(for: "室内单车骑行"), "figure.indoor.cycle")
        XCTAssertEqual(ScheduledPlanEditor.cardioSubtitle(for: "室内单车骑行"), "室内固定单车 · 稳定心率与阻力控制")
        XCTAssertEqual(ScheduledPlanEditor.cardioSymbol(for: "户外骑行"), "figure.outdoor.cycle")
        XCTAssertEqual(ScheduledPlanEditor.cardioSubtitle(for: "户外骑行"), "户外耐力骑行 · 同步心率与距离")
    }
}
