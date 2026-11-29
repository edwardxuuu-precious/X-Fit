import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class TrainingPlanDateSwapTests: XCTestCase {
    func testSwapsOnlySelectedOccurrencesByCivilDayAndPreservesFirstOriginalAnchor() throws {
        let store = try makeStore()
        let context = store.mainContext
        let first = try schedule("力量甲", day: "2026-11-01", zone: "America/Los_Angeles", in: context)
        let second = try schedule("力量乙", day: "2026-12-01", zone: "Pacific/Kiritimati", in: context)
        first.originalPlannedDate = first.plannedDate.addingTimeInterval(-129_600)
        let firstCompanion = try schedule("跳绳甲", day: "2026-11-01", zone: "America/Los_Angeles", in: context)
        firstCompanion.jumpRopePlan = ropePlan
        let secondCompanion = try schedule("跳绳乙", day: "2026-12-01", zone: "Pacific/Kiritimati", in: context)
        secondCompanion.jumpRopePlan = ropePlan
        try context.save()
        let firstBefore = ScheduleManagementState(first)
        let secondBefore = ScheduleManagementState(second)
        let companionStates = [firstCompanion, secondCompanion].map(ScheduleManagementState.init)

        let preview = try ScheduleService.previewSwap(firstID: first.id, secondID: second.id,
            timeZone: .gmt, in: context)
        XCTAssertEqual(preview.first.id, first.id)
        XCTAssertEqual(preview.first.title, first.templateName)
        XCTAssertEqual(preview.first.localDay, "2026-11-01")
        XCTAssertEqual(preview.second.localDay, "2026-12-01")
        XCTAssertFalse(context.hasChanges)

        try ScheduleService.swap(preview, in: context)
        let stored = try ModelContext(store).fetch(FetchDescriptor<ScheduledWorkout>())
        let firstAfter = try XCTUnwrap(stored.first { $0.id == first.id })
        let secondAfter = try XCTUnwrap(stored.first { $0.id == second.id })
        XCTAssertEqual(stored.count, 4)
        assertMoved(firstAfter, from: firstBefore, to: secondBefore)
        assertMoved(secondAfter, from: secondBefore, to: firstBefore)
        for before in companionStates {
            let companion = try XCTUnwrap(stored.first { $0.id == before.id })
            XCTAssertEqual(ScheduleManagementState(companion), before)
        }
    }

    func testLegacyDayFollowsPreviewTimeZoneAndSameDaySelectionIsRejected() throws {
        let store = try makeStore()
        let context = store.mainContext
        let legacy = try schedule("旧安排", day: "2026-10-31", zone: "GMT", in: context)
        legacy.plannedLocalDay = nil
        legacy.plannedTimeZoneIdentifier = nil
        let second = try schedule("同日安排", day: "2026-11-01", zone: "Asia/Shanghai", in: context)
        try context.save()
        let zone = try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))

        XCTAssertThrowsError(try ScheduleService.previewSwap(firstID: legacy.id, secondID: second.id,
            timeZone: zone, in: context)) {
            XCTAssertEqual($0 as? ScheduleServiceError, .invalidSwap)
        }
        second.plannedLocalDay = "2026-11-02"
        second.plannedDate = try XCTUnwrap(MealLocalDay.date("2026-11-02", timeZone: .gmt))
        second.plannedTimeZoneIdentifier = TimeZone.gmt.identifier
        try context.save()
        let preview = try ScheduleService.previewSwap(firstID: legacy.id, secondID: second.id, timeZone: zone, in: context)
        XCTAssertEqual(preview.first.localDay, "2026-11-01")
        try ScheduleService.swap(preview, in: context)
        XCTAssertEqual(second.plannedLocalDay, "2026-11-01")
        XCTAssertEqual(second.plannedTimeZoneIdentifier, zone.identifier)
        XCTAssertEqual(second.plannedDate, MealLocalDay.date("2026-11-01", timeZone: zone))
    }

    func testRejectsDuplicateTemplateAndStrengthActualFromEitherDestination() throws {
        let store = try makeStore()
        let context = store.mainContext
        let first = try schedule("力量甲", day: "2026-11-20", in: context)
        let second = try schedule("力量乙", day: "2026-11-21", in: context)
        let duplicate = try schedule("重复安排", day: "2026-11-21", in: context)
        duplicate.templateID = first.templateID
        try context.save()
        let before = [first, second].map(ScheduleManagementState.init)

        XCTAssertThrowsError(try ScheduleService.previewSwap(firstID: first.id, secondID: second.id, in: context)) {
            XCTAssertEqual($0 as? ScheduleServiceError, .duplicateSchedule)
        }
        context.delete(duplicate)
        let actual = WorkoutSession(templateName: "原实际", plannedDate: first.plannedDate, status: .completed)
        actual.trainingLocalDay = first.plannedLocalDay
        context.insert(actual)
        try context.save()
        XCTAssertThrowsError(try ScheduleService.previewSwap(firstID: first.id, secondID: second.id, in: context)) {
            XCTAssertEqual($0 as? ScheduleServiceError, .occupiedDay)
        }
        XCTAssertEqual([first, second].map(ScheduleManagementState.init), before)
        XCTAssertFalse(context.hasChanges)
    }

    func testStalePreviewCannotWriteAfterAnEditOrReverseACompletedSwap() throws {
        let store = try makeStore()
        let context = store.mainContext
        let first = try schedule("力量甲", day: "2026-11-20", in: context)
        let second = try schedule("力量乙", day: "2026-11-21", in: context)
        try context.save()
        let preview = try ScheduleService.previewSwap(firstID: first.id, secondID: second.id, in: context)
        second.templateName = "力量乙新内容"
        try context.save()
        XCTAssertThrowsError(try ScheduleService.swap(preview, in: context)) {
            XCTAssertEqual($0 as? ScheduleServiceError, .staleSwap)
        }
        let updated = try ScheduleService.previewSwap(firstID: first.id, secondID: second.id, in: context)
        try ScheduleService.swap(updated, in: context)
        XCTAssertThrowsError(try ScheduleService.swap(updated, in: context)) {
            XCTAssertEqual($0 as? ScheduleServiceError, .staleSwap)
        }
        XCTAssertEqual(first.plannedLocalDay, "2026-11-21")
        XCTAssertEqual(second.plannedLocalDay, "2026-11-20")
        second.status = .skipped
        try context.save()
        XCTAssertThrowsError(try ScheduleService.previewSwap(firstID: first.id, secondID: second.id, in: context)) {
            XCTAssertEqual($0 as? ScheduleServiceError, .immutableSchedule)
        }
    }

    func testPreviewCannotOverwriteChangeCommittedFromAnotherContext() throws {
        let store = try makeStore()
        let context = store.mainContext
        let first = try schedule("力量甲", day: "2026-11-20", in: context)
        let second = try schedule("力量乙", day: "2026-11-21", in: context)
        try context.save()
        let preview = try ScheduleService.previewSwap(firstID: first.id, secondID: second.id, in: context)
        let background = ModelContext(store)
        let updated = try XCTUnwrap(background.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == second.id })
        updated.templateName = "力量乙已修改"
        try background.save()

        XCTAssertThrowsError(try ScheduleService.swap(preview, in: context)) {
            XCTAssertEqual($0 as? ScheduleServiceError, .staleSwap)
        }
        let stored = try ModelContext(store).fetch(FetchDescriptor<ScheduledWorkout>())
        XCTAssertEqual(stored.first { $0.id == first.id }?.plannedLocalDay, "2026-11-20")
        XCTAssertEqual(stored.first { $0.id == second.id }?.plannedLocalDay, "2026-11-21")
        XCTAssertEqual(stored.first { $0.id == second.id }?.templateName, "力量乙已修改")
    }

    func testBothReceiptsInOneConfirmedWeekAndInjectedSaveFailure() throws {
        let store = try makeStore()
        let context = store.mainContext
        let packet = try confirmedWeek(in: context)
        let importPreview = try ConfirmedTrainingPlanService.preview(packet, in: context)
        let original = try ConfirmedTrainingPlanService.apply(expectedPreview: importPreview, in: context).readback
        let first = try XCTUnwrap(original.schedules.first { $0.localDay == "2026-10-12" })
        let second = try XCTUnwrap(original.schedules.first { $0.localDay == "2026-10-16" })
        let preview = try ScheduleService.previewSwap(firstID: first.id, secondID: second.id, in: context)

        XCTAssertThrowsError(try ScheduleService.swap(preview, in: context, commit: { staged in
            let stagedWeek = try XCTUnwrap(ConfirmedTrainingPlanService.readback(code: packet.snapshot.code, in: staged))
            XCTAssertEqual(stagedWeek.schedules.first { $0.id == first.id }?.localDay, second.localDay)
            XCTAssertEqual(stagedWeek.schedules.first { $0.id == second.id }?.localDay, first.localDay)
            throw CocoaError(.fileWriteNoPermission)
        })) {
            XCTAssertEqual(($0 as NSError).code, CocoaError.fileWriteNoPermission.rawValue)
        }
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try ConfirmedTrainingPlanService.readback(code: packet.snapshot.code, in: ModelContext(store)), original)

        var saves = 0
        try ScheduleService.swap(preview, in: context, commit: { staged in
            saves += 1
            try staged.save()
        })
        XCTAssertEqual(saves, 1)
        let stored = try XCTUnwrap(ConfirmedTrainingPlanService.readback(code: packet.snapshot.code, in: ModelContext(store)))
        XCTAssertEqual(stored.scheduleIDs, original.scheduleIDs)
        XCTAssertEqual(stored.schedules.first { $0.id == first.id }?.localDay, second.localDay)
        XCTAssertEqual(stored.schedules.first { $0.id == second.id }?.localDay, first.localDay)
        XCTAssertEqual(stored.schedules.first { $0.id == first.id }?.exercises, first.exercises)
        XCTAssertEqual(stored.schedules.first { $0.id == second.id }?.exercises, second.exercises)
        XCTAssertEqual(stored.snapshot.confirmedImport?.scheduleIntegritySHA256, original.snapshot.confirmedImport?.scheduleIntegritySHA256)
        XCTAssertEqual(try ConfirmedTrainingPlanService.apply(expectedPreview: importPreview, in: context).newScheduleCount, 0)
    }

    func testSwapsConfirmedDailySuccessorAndCoachRopeWithBothSourcesVerifiable() throws {
        let store = try makeStore()
        let context = store.mainContext
        let week = try confirmedWeek(in: context)
        let cardioID = try XCTUnwrap(week.snapshot.cardioWorkouts.first?.catalogExerciseID)
        let cardio = try XCTUnwrap(context.fetch(FetchDescriptor<Exercise>()).first { $0.id == cardioID })
        let set = WorkoutSetPlan(weight: 0, reps: 2_400, actualDefaultPolicy: .blank,
            prescription: WorkoutSetPrescription(label: "有效活动秒数", repsLower: 2_400, repsUpper: 2_400,
                restLowerSeconds: 0, restUpperSeconds: 0))
        let exercise = ConfirmedDailyPlanExercise(catalogExerciseID: cardio.id, catalogName: cardio.name,
            equipment: cardio.equipment, volumeUnit: .second, displayName: "固定单车", loadGuidance: "40分钟",
            notes: "按具体项目记录", plannedSets: [set])
        let originalPacket = ConfirmedDailyTrainingPlanPacket(version: 1, id: UUID(), localDay: "2026-10-16",
            timeZoneIdentifier: "Asia/Shanghai", title: "原有氧", preferenceRevisionCode: week.snapshot.preferenceRevisionCode,
            confirmedAt: week.confirmedAt, confirmationReference: "TEST-SWAP-DAY", sourceMarkdown: week.sourceMarkdown,
            sourceSHA256: week.sourceSHA256, guidance: "只替换本次计划", exercises: [exercise])
        let originalPreview = try ConfirmedDailyTrainingPlanService.preview(originalPacket, in: context)
        let original = try ConfirmedDailyTrainingPlanService.apply(expectedPreview: originalPreview, in: context).readback
        var revisedPacket = originalPacket
        revisedPacket.id = UUID()
        revisedPacket.title = "周五固定单车"
        revisedPacket.replacement = ConfirmedDailyTrainingPlanReplacement(scheduleID: originalPacket.id,
            packetSHA256: original.packetSHA256)
        let revisedPreview = try ConfirmedDailyTrainingPlanService.preview(revisedPacket, in: context)
        let revised = try ConfirmedDailyTrainingPlanService.apply(expectedPreview: revisedPreview, in: context).readback

        let ropeRequest = try confirmRopeWeek(in: context)
        let rope = try XCTUnwrap(ropeRequest.ropes.first)
        let preview = try ScheduleService.previewSwap(firstID: revisedPacket.id, secondID: rope.id, in: context)
        try ScheduleService.swap(preview, in: context)

        let readbackContext = ModelContext(store)
        let rows = try readbackContext.fetch(FetchDescriptor<ScheduledWorkout>())
        let savedRope = try XCTUnwrap(rows.first { $0.id == rope.id })
        let retired = try XCTUnwrap(rows.first { $0.id == originalPacket.id })
        let savedRevision = try XCTUnwrap(ConfirmedDailyTrainingPlanService.readback(id: revisedPacket.id, in: readbackContext))
        XCTAssertEqual(savedRevision.schedule.localDay, rope.localDay)
        XCTAssertEqual(savedRevision.schedule.exercises, revised.schedule.exercises)
        XCTAssertEqual(savedRevision.packetSHA256, revised.packetSHA256)
        XCTAssertEqual(retired.status, .skipped)
        XCTAssertEqual(retired.plannedLocalDay, originalPacket.localDay)
        XCTAssertEqual(savedRope.jumpRopePlan, rope.plan)
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.verifiedRopeSchedule(savedRope, in: readbackContext)?.localDay,
            revisedPacket.localDay)
        try ConfirmedDailyTrainingPlanService.verifyStoredRopeSchedules(in: readbackContext)
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.apply(expectedPreview: revisedPreview, in: context).newScheduleCount, 0)
    }

    private var ropePlan: JumpRopeMenuPlan {
        JumpRopeMenuPlan(targetCount: 300, activeSeconds: 180, elapsedSeconds: 360, notes: "4轮")
    }

    private func makeStore() throws -> ModelContainer {
        let schema = Schema([Exercise.self, WorkoutTemplate.self, TemplateExercise.self, ScheduledWorkout.self,
            WorkoutSession.self, SessionExercise.self, SetLog.self, JumpRopeEntry.self, FatLossProgram.self,
            TrainingPreferenceRevision.self, TrainingProgramRevision.self, ProgramWorkoutLink.self,
            DailyBodyCheckIn.self, TrainingCoachRecord.self])
        return try ModelContainer(for: schema, configurations: [
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        ])
    }

    private func schedule(_ title: String, day: String, zone: String = "Asia/Shanghai",
                          in context: ModelContext) throws -> ScheduledWorkout {
        let timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        let date = try XCTUnwrap(MealLocalDay.date(day, timeZone: timeZone))
        let row = ScheduledWorkout(templateID: UUID(), templateName: title, plannedDate: date, isManuallyScheduled: true)
        row.plannedDate = date
        row.plannedLocalDay = day
        row.plannedTimeZoneIdentifier = timeZone.identifier
        context.insert(row)
        return row
    }

    private func assertMoved(_ schedule: ScheduledWorkout, from original: ScheduleManagementState,
                             to counterpart: ScheduleManagementState, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(schedule.id, original.id, file: file, line: line)
        XCTAssertEqual(schedule.templateID, original.templateID, file: file, line: line)
        XCTAssertEqual(schedule.templateName, original.templateName, file: file, line: line)
        XCTAssertEqual(schedule.plannedDate, counterpart.plannedDate, file: file, line: line)
        XCTAssertEqual(schedule.plannedLocalDay, counterpart.plannedLocalDay, file: file, line: line)
        XCTAssertEqual(schedule.plannedTimeZoneIdentifier, counterpart.plannedTimeZoneIdentifier, file: file, line: line)
        XCTAssertEqual(schedule.originalPlannedDate, original.originalPlannedDate ?? original.plannedDate, file: file, line: line)
        XCTAssertEqual(schedule.planSnapshotJSON, original.planSnapshotJSON, file: file, line: line)
    }

    private func confirmedWeek(in context: ModelContext) throws -> ConfirmedTrainingPlanPacket {
        let program = FatLossProgram(startDate: FatLossCalendar.date(2026, 10, 1), endDate: FatLossCalendar.date(2026, 12, 1))
        let strength = Exercise(name: "测试推胸", muscleGroup: "胸部", equipment: "隔离器械")
        let cardio = Exercise(name: "固定单车", muscleGroup: "心肺", equipment: "单车", volumeUnit: .second)
        context.insert(program)
        context.insert(strength)
        context.insert(cardio)
        try context.save()
        var preference = TrainingPreferenceSnapshot.confirmed
        preference.revisionCode = "TEST-SWAP"
        preference.strengthDaysPerWeek = 1
        _ = try TrainingPreferenceService.append(snapshot: preference, effectiveAt: FatLossCalendar.date(2026, 10, 1),
            reason: "独立互换测试", in: context)
        let set = WorkoutSetPlan(weight: 0, reps: 8, actualDefaultPolicy: .blank,
            prescription: WorkoutSetPrescription(label: "工作组", repsLower: 8, repsUpper: 10,
                restLowerSeconds: 90, restUpperSeconds: 120))
        let exercise = ProgramExerciseDraft(name: strength.name, muscleGroup: strength.muscleGroup,
            equipment: strength.equipment, sets: 1, repsLower: 8, repsUpper: 10, restSeconds: 120,
            note: "按处方", catalogExerciseID: strength.id, plannedSets: [set])
        let snapshot = TrainingProgramSnapshot(code: "SWAP-TEST-W1", title: "互换确认周", preferenceRevisionCode: preference.revisionCode,
            strengthWorkouts: [ProgramWorkoutDraft(code: "SWAP_STRENGTH", title: "力量", weekday: 2, exercises: [exercise], guidance: "")],
            cardioWorkouts: [ProgramCardioDraft(code: "SWAP_CARDIO", title: "固定单车", weekday: 6, timing: "",
                activeSeconds: 2_400, elapsedSeconds: 2_400, intervals: "", guidance: "", catalogExerciseID: cardio.id)],
            progressionRule: "逐次确认", lowEnergyRule: "依实际调整")
        let source = "# 互换确认测试\n周一力量，周五固定单车 40 分钟。"
        return ConfirmedTrainingPlanPacket(version: 1, programID: program.id, startLocalDay: "2026-10-12",
            endLocalDay: "2026-10-18", timeZoneIdentifier: "Asia/Shanghai", confirmedAt: FatLossCalendar.date(2026, 10, 10),
            confirmationReference: "TEST-SWAP-W1", sourceMarkdown: source,
            sourceSHA256: ConfirmedTrainingPlanService.digest(Data(source.utf8)), snapshot: snapshot)
    }

    private func confirmRopeWeek(in context: ModelContext) throws -> CoachWeekConfirmation {
        let start = try XCTUnwrap(TrainingLocalDate.date("2026-11-02"))
        let days = CoachWeekService.dateKeys(start: start, zone: .current)
        let goals = days.enumerated().map { index, day in
            CoachWeekGoal(localDay: day, kind: index == 0 ? .cardio : .rest,
                focus: index == 0 ? "跳绳" : "", reason: "本人已确认恢复周")
        }
        let exception = CoachWeekException(id: UUID(), startDay: days[0], endDay: days[6], reason: "恢复周",
            goals: goals, confirmation: "本人已确认恢复周")
        let coreException = CoachWeekCoreException(startDay: days[0], endDay: days[6],
            reason: "本人已确认腹部例外", confirmation: CoachWeekService.coreExceptionConsent, goals: goals)
        let input = try CoachWeekService.capture(start: start, exception: exception,
            coreException: coreException, now: start, in: context)
        let proposed = goals.enumerated().map { index, goal in
            CoachWeekDay(localDay: goal.localDay, kind: goal.kind, title: index == 0 ? "跳绳" : "休息",
                focus: goal.focus, movements: [], cardio: index == 0 ? ropePlan : nil,
                estimatedSeconds: index == 0 ? 360 : 0, rationale: [goal.reason], blockers: [], existing: [])
        }
        let checked = CoachWeekService.revalidateWeek(proposed, input: input)
        let draft = CoachWeekDraft(id: UUID(), rootID: UUID(), revision: 1, createdAt: start,
            sourceFingerprint: try CoachWeekService.fingerprint(input), input: input, days: checked,
            edits: [], ruleCandidates: [], weeklyShortfall: CoachWeekService.weeklyShortfalls(checked, input: input))
        try CoachWeekService.save(draft, in: context)
        let request = try CoachWeekService.prepareConfirmation(draft, now: start, in: context)
        try ConfirmedDailyTrainingPlanService.applyCoachWeek(request, in: context, now: start)
        return request
    }
}
