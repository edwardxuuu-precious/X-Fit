import CryptoKit
import Foundation
import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class RemoteScheduleAdjustmentTests: XCTestCase {
    private let zoneID = "Asia/Shanghai"

    func testThreeScheduleRealWorldSequenceThroughMealExchangeAndIdempotentReplays() throws {
        let store = try makeStore()
        let context = store.mainContext
        let shanghai = try XCTUnwrap(TimeZone(identifier: zoneID))
        let (_, _, cardio, strength) = try setupConfirmedContext(in: context)

        let cardio1202Packet = try dailyCardioPacket(
            day: "2026-12-02",
            title: "轻松单车 12/02",
            exercise: cardio,
            in: context
        )
        let cardio1203Packet = try dailyCardioPacket(
            day: "2026-12-03",
            title: "椭圆机 12/03",
            exercise: cardio,
            in: context
        )
        let strength1204Packet = try dailyStrengthPacket(
            day: "2026-12-04",
            title: "上肢推力量 12/04",
            exercise: strength,
            in: context
        )

        _ = try ConfirmedDailyTrainingPlanService.apply(
            expectedPreview: ConfirmedDailyTrainingPlanService.preview(cardio1202Packet, in: context),
            in: context
        )
        _ = try ConfirmedDailyTrainingPlanService.apply(
            expectedPreview: ConfirmedDailyTrainingPlanService.preview(cardio1203Packet, in: context),
            in: context
        )
        _ = try ConfirmedDailyTrainingPlanService.apply(
            expectedPreview: ConfirmedDailyTrainingPlanService.preview(strength1204Packet, in: context),
            in: context
        )

        var ownedFiles: [URL] = []
        defer {
            for url in ownedFiles { try? FileManager.default.removeItem(at: url) }
        }

        let swapPacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "OWNER-CONFIRMED-SWAP-1203-1204",
            reason: "将 12/04 力量与 12/03 有氧互换",
            action: .swap(
                firstScheduleID: cardio1203Packet.id,
                expectedFirstLocalDay: "2026-12-03",
                secondScheduleID: strength1204Packet.id,
                expectedSecondLocalDay: "2026-12-04",
                timeZoneIdentifier: zoneID
            )
        )
        let swapExchange1 = try runAdjustExchange(swapPacket, in: context, cleanup: &ownedFiles)
        XCTAssertEqual(swapExchange1.receipt.status, "completed")
        XCTAssertTrue(swapExchange1.result.applied)
        XCTAssertEqual(swapExchange1.result.kind, .swap)
        XCTAssertEqual(swapExchange1.result.confirmationReference, "OWNER-CONFIRMED-SWAP-1203-1204")
        XCTAssertEqual(swapExchange1.result.schedules.count, 2)
        XCTAssertEqual(swapExchange1.result.schedules[0].previousLocalDay, "2026-12-03")
        XCTAssertEqual(swapExchange1.result.schedules[0].currentLocalDay, "2026-12-04")
        XCTAssertEqual(swapExchange1.result.schedules[0].dailyAdjustmentCount, 1)
        XCTAssertEqual(swapExchange1.result.schedules[1].previousLocalDay, "2026-12-04")
        XCTAssertEqual(swapExchange1.result.schedules[1].currentLocalDay, "2026-12-03")
        XCTAssertEqual(swapExchange1.result.schedules[1].dailyAdjustmentCount, 1)

        let fresh1 = ModelContext(store)
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: cardio1202Packet.id, in: fresh1)?.schedule.localDay, "2026-12-02")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: cardio1203Packet.id, in: fresh1)?.schedule.localDay, "2026-12-04")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: strength1204Packet.id, in: fresh1)?.schedule.localDay, "2026-12-03")

        let reschedulePacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "OWNER-CONFIRMED-MOVE-1202-1203",
            reason: "将 12/02 轻松有氧调整至 12/03 与力量同日",
            action: .reschedule(
                scheduleID: cardio1202Packet.id,
                expectedFromLocalDay: "2026-12-02",
                targetLocalDay: "2026-12-03",
                timeZoneIdentifier: zoneID
            )
        )
        let moveExchange1 = try runAdjustExchange(reschedulePacket, in: context, cleanup: &ownedFiles)
        XCTAssertEqual(moveExchange1.receipt.status, "completed")
        XCTAssertTrue(moveExchange1.result.applied)
        XCTAssertEqual(moveExchange1.result.kind, .reschedule)
        XCTAssertEqual(moveExchange1.result.schedules.count, 1)
        XCTAssertEqual(moveExchange1.result.schedules[0].previousLocalDay, "2026-12-02")
        XCTAssertEqual(moveExchange1.result.schedules[0].currentLocalDay, "2026-12-03")
        XCTAssertEqual(moveExchange1.result.schedules[0].dailyAdjustmentCount, 1)

        let fresh2 = ModelContext(store)
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: cardio1202Packet.id, in: fresh2)?.schedule.localDay, "2026-12-03")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: cardio1203Packet.id, in: fresh2)?.schedule.localDay, "2026-12-04")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: strength1204Packet.id, in: fresh2)?.schedule.localDay, "2026-12-03")

        let swapReplayExchange = try runAdjustExchange(swapPacket, in: context, cleanup: &ownedFiles)
        XCTAssertEqual(swapReplayExchange.receipt.status, "completed")
        XCTAssertFalse(swapReplayExchange.result.applied)
        XCTAssertEqual(swapReplayExchange.result.schedules.map(\.dailyAdjustmentCount), [1, 1])

        let moveReplayExchange = try runAdjustExchange(reschedulePacket, in: context, cleanup: &ownedFiles)
        XCTAssertEqual(moveReplayExchange.receipt.status, "completed")
        XCTAssertFalse(moveReplayExchange.result.applied)
        XCTAssertEqual(moveReplayExchange.result.schedules.map(\.dailyAdjustmentCount), [1])

        let swapDirectReplay = try RemoteScheduleAdjustmentService.apply(swapPacket, in: context) { _ in
            XCTFail("互换重放不应再次提交")
        }
        XCTAssertFalse(swapDirectReplay.applied)
        let moveDirectReplay = try RemoteScheduleAdjustmentService.apply(reschedulePacket, in: context) { _ in
            XCTFail("改期重放不应再次提交")
        }
        XCTAssertFalse(moveDirectReplay.applied)

        let fresh3 = ModelContext(store)
        let read1202 = try XCTUnwrap(ConfirmedDailyTrainingPlanService.readback(id: cardio1202Packet.id, in: fresh3))
        let read1203 = try XCTUnwrap(ConfirmedDailyTrainingPlanService.readback(id: cardio1203Packet.id, in: fresh3))
        let read1204 = try XCTUnwrap(ConfirmedDailyTrainingPlanService.readback(id: strength1204Packet.id, in: fresh3))
        XCTAssertEqual(read1202.schedule.localDay, "2026-12-03")
        XCTAssertEqual(read1203.schedule.localDay, "2026-12-04")
        XCTAssertEqual(read1204.schedule.localDay, "2026-12-03")
        XCTAssertEqual(read1202.schedule.plannedDate, MealLocalDay.date("2026-12-03", timeZone: shanghai))
        XCTAssertEqual(read1203.schedule.plannedDate, MealLocalDay.date("2026-12-04", timeZone: shanghai))
        XCTAssertEqual(read1204.schedule.plannedDate, MealLocalDay.date("2026-12-03", timeZone: shanghai))

        let allSchedules = try fresh3.fetch(FetchDescriptor<ScheduledWorkout>())
        for id in [cardio1202Packet.id, cardio1203Packet.id, strength1204Packet.id] {
            let row = try XCTUnwrap(allSchedules.first { $0.id == id })
            XCTAssertEqual(try ConfirmedDailyTrainingPlanService.recordedScheduleAdjustments(for: row).count, 1)
        }
        XCTAssertFalse(context.hasChanges)
    }

    func testConfirmedWeeklyPlanRescheduleSwapAndIdempotentReplay() throws {
        let store = try makeStore()
        let context = store.mainContext
        let (program, preference, cardio, strength) = try setupConfirmedContext(in: context)

        let setPlan = WorkoutSetPlan(
            weight: 0,
            reps: 8,
            actualDefaultPolicy: .blank,
            prescription: WorkoutSetPrescription(
                label: "工作组",
                repsLower: 8,
                repsUpper: 10,
                restLowerSeconds: 90,
                restUpperSeconds: 120
            )
        )
        let mondayDraft = ProgramWorkoutDraft(
            code: "WK_MON",
            title: "周一力量",
            weekday: 2,
            exercises: [
                ProgramExerciseDraft(
                    name: strength.name,
                    muscleGroup: strength.muscleGroup,
                    equipment: strength.equipment,
                    sets: 1,
                    repsLower: 8,
                    repsUpper: 10,
                    restSeconds: 120,
                    note: "按处方",
                    catalogExerciseID: strength.id,
                    plannedSets: [setPlan]
                )
            ],
            guidance: ""
        )
        let wednesdayDraft = ProgramWorkoutDraft(
            code: "WK_WED",
            title: "周三力量",
            weekday: 4,
            exercises: [
                ProgramExerciseDraft(
                    name: strength.name,
                    muscleGroup: strength.muscleGroup,
                    equipment: strength.equipment,
                    sets: 1,
                    repsLower: 8,
                    repsUpper: 10,
                    restSeconds: 120,
                    note: "按处方",
                    catalogExerciseID: strength.id,
                    plannedSets: [setPlan]
                )
            ],
            guidance: ""
        )
        let fridayCardio = ProgramCardioDraft(
            code: "WK_FRI",
            title: "周五单车",
            weekday: 6,
            timing: "独立恢复",
            activeSeconds: 1_800,
            elapsedSeconds: 1_800,
            intervals: "30分钟",
            guidance: "",
            catalogExerciseID: cardio.id
        )
        let snapshot = TrainingProgramSnapshot(
            code: "WEEKLY-REMOTE-ADJ",
            title: "每周远程调整测试",
            preferenceRevisionCode: preference.revisionCode,
            strengthWorkouts: [mondayDraft, wednesdayDraft],
            cardioWorkouts: [fridayCardio],
            progressionRule: "逐次确认",
            lowEnergyRule: "依实际调整"
        )
        let markdown = "# 确认周\n周一、周三力量，周五单车。"
        let packet = ConfirmedTrainingPlanPacket(
            version: 1,
            programID: program.id,
            startLocalDay: "2026-10-12",
            endLocalDay: "2026-10-18",
            timeZoneIdentifier: zoneID,
            confirmedAt: FatLossCalendar.date(2026, 10, 10),
            confirmationReference: "WEEKLY-CONFIRMED-REF",
            sourceMarkdown: markdown,
            sourceSHA256: ConfirmedTrainingPlanService.digest(Data(markdown.utf8)),
            snapshot: snapshot
        )
        let appliedWeek = try ConfirmedTrainingPlanService.apply(
            expectedPreview: ConfirmedTrainingPlanService.preview(packet, in: context),
            in: context
        )
        let monID = try XCTUnwrap(appliedWeek.readback.schedules.first { $0.code == "WK_MON" }?.id)
        let wedID = try XCTUnwrap(appliedWeek.readback.schedules.first { $0.code == "WK_WED" }?.id)
        let friID = try XCTUnwrap(appliedWeek.readback.schedules.first { $0.code == "WK_FRI" }?.id)

        let moveMon = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "WEEKLY-MOVE-MON-TUE",
            reason: "周一力量改至周二",
            action: .reschedule(
                scheduleID: monID,
                expectedFromLocalDay: "2026-10-12",
                targetLocalDay: "2026-10-13",
                timeZoneIdentifier: zoneID
            )
        )
        let moveResult = try RemoteScheduleAdjustmentService.apply(moveMon, in: context)
        XCTAssertTrue(moveResult.applied)
        XCTAssertEqual(moveResult.schedules[0].dailyAdjustmentCount, 0)
        XCTAssertEqual(moveResult.schedules[0].weeklyAdjustmentCounts, [1])

        let readbackAfterMove = try XCTUnwrap(ConfirmedTrainingPlanService.readback(code: snapshot.code, in: ModelContext(store)))
        XCTAssertEqual(readbackAfterMove.schedules.first { $0.id == monID }?.localDay, "2026-10-13")

        let moveReplay = try RemoteScheduleAdjustmentService.apply(moveMon, in: context) { _ in
            XCTFail("周计划改期重放不应写入")
        }
        XCTAssertFalse(moveReplay.applied)
        XCTAssertEqual(moveReplay.schedules[0].weeklyAdjustmentCounts, [1])

        let swapWedFri = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "WEEKLY-SWAP-WED-FRI",
            reason: "周三力量与周五单车互换",
            action: .swap(
                firstScheduleID: wedID,
                expectedFirstLocalDay: "2026-10-14",
                secondScheduleID: friID,
                expectedSecondLocalDay: "2026-10-16",
                timeZoneIdentifier: zoneID
            )
        )
        let swapResult = try RemoteScheduleAdjustmentService.apply(swapWedFri, in: context)
        XCTAssertTrue(swapResult.applied)
        XCTAssertEqual(swapResult.schedules.map(\.weeklyAdjustmentCounts), [[1], [1]])

        let readbackAfterSwap = try XCTUnwrap(ConfirmedTrainingPlanService.readback(code: snapshot.code, in: ModelContext(store)))
        XCTAssertEqual(readbackAfterSwap.schedules.first { $0.id == wedID }?.localDay, "2026-10-16")
        XCTAssertEqual(readbackAfterSwap.schedules.first { $0.id == friID }?.localDay, "2026-10-14")

        let swapReplay = try RemoteScheduleAdjustmentService.apply(swapWedFri, in: context) { _ in
            XCTFail("周计划互换重放不应写入")
        }
        XCTAssertFalse(swapReplay.applied)
        XCTAssertEqual(swapReplay.schedules.map(\.weeklyAdjustmentCounts), [[1], [1]])

        let moveReplayAfterSwap = try RemoteScheduleAdjustmentService.apply(moveMon, in: context) { _ in
            XCTFail("同周其他日程互换后，周一改期重放仍不应写入")
        }
        XCTAssertFalse(moveReplayAfterSwap.applied)
        XCTAssertEqual(moveReplayAfterSwap.schedules[0].weeklyAdjustmentCounts, [1])
    }

    func testManualSchedulesSupportAdjustmentAndRejectFalsePositiveReplayWithoutOriginalAnchor() throws {
        let store = try makeStore()
        let context = store.mainContext
        let first = try manualSchedule("手动上肢", day: "2026-12-10", in: context)
        let second = try manualSchedule("手动下肢", day: "2026-12-12", in: context)
        let unmovedOnTarget = try manualSchedule("已在目标日", day: "2026-12-11", in: context)
        try context.save()

        let falsePositiveMove = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "MANUAL-FALSE-POS",
            reason: "测试未发生改期的误重放保护",
            action: .reschedule(
                scheduleID: unmovedOnTarget.id,
                expectedFromLocalDay: "2026-12-09",
                targetLocalDay: "2026-12-11",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(falsePositiveMove, in: context) { _ in
            XCTFail("不应写入")
        }) {
            XCTAssertTrue($0 is RemoteScheduleAdjustmentError)
            guard case .staleScheduleState = $0 as? RemoteScheduleAdjustmentError else {
                return XCTFail("Expected staleScheduleState, got \($0)")
            }
        }

        let falsePositiveSwap = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "MANUAL-FALSE-SWAP",
            reason: "测试未发生互换的误重放保护",
            action: .swap(
                firstScheduleID: first.id,
                expectedFirstLocalDay: "2026-12-12",
                secondScheduleID: second.id,
                expectedSecondLocalDay: "2026-12-10",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(falsePositiveSwap, in: context)) {
            guard case .staleScheduleState = $0 as? RemoteScheduleAdjustmentError else {
                return XCTFail("Expected staleScheduleState, got \($0)")
            }
        }

        let movePacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "MANUAL-MOVE-1",
            reason: "手动训练改期至空档日",
            action: .reschedule(
                scheduleID: first.id,
                expectedFromLocalDay: "2026-12-10",
                targetLocalDay: "2026-12-14",
                timeZoneIdentifier: zoneID
            )
        )
        let moveApplied = try RemoteScheduleAdjustmentService.apply(movePacket, in: context)
        XCTAssertTrue(moveApplied.applied)
        XCTAssertEqual(moveApplied.schedules[0].dailyAdjustmentCount, 0)
        XCTAssertEqual(moveApplied.schedules[0].weeklyAdjustmentCounts, [])
        XCTAssertNotNil(first.originalPlannedDate)
        XCTAssertEqual(first.plannedLocalDay, "2026-12-14")

        let moveReplayed = try RemoteScheduleAdjustmentService.apply(movePacket, in: context) { _ in
            XCTFail("手动改期重放不应写入")
        }
        XCTAssertFalse(moveReplayed.applied)

        let swapPacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "MANUAL-SWAP-1",
            reason: "手动日程互换",
            action: .swap(
                firstScheduleID: first.id,
                expectedFirstLocalDay: "2026-12-14",
                secondScheduleID: second.id,
                expectedSecondLocalDay: "2026-12-12",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertTrue(try RemoteScheduleAdjustmentService.apply(swapPacket, in: context).applied)
        XCTAssertEqual(first.plannedLocalDay, "2026-12-12")
        XCTAssertEqual(second.plannedLocalDay, "2026-12-14")

        let swapReplayed = try RemoteScheduleAdjustmentService.apply(swapPacket, in: context) { _ in
            XCTFail("手动互换重放不应写入")
        }
        XCTAssertFalse(swapReplayed.applied)
        XCTAssertEqual(first.plannedLocalDay, "2026-12-12")
        XCTAssertEqual(second.plannedLocalDay, "2026-12-14")
    }

    func testRejectsOccupiedDayCompletedActualAndDuplicateTemplateConflicts() throws {
        do {
            let store = try makeStore()
            let context = store.mainContext
            let moving = try manualSchedule("力量甲", day: "2026-12-10", in: context)
            _ = try manualSchedule("力量乙", day: "2026-12-11", in: context)
            try context.save()

            let packet = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "CONFLICT-PLANNED",
                reason: "撞上另一场力量日程",
                action: .reschedule(
                    scheduleID: moving.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-11",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(packet, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .occupiedDay)
            }
            XCTAssertEqual(moving.plannedLocalDay, "2026-12-10")
            XCTAssertFalse(context.hasChanges)
        }

        do {
            let store = try makeStore()
            let context = store.mainContext
            let shanghai = try XCTUnwrap(TimeZone(identifier: zoneID))
            let first = try manualSchedule("力量甲", day: "2026-12-10", in: context)
            let second = try manualSchedule("力量乙", day: "2026-12-11", in: context)
            let completed = WorkoutSession(
                templateName: "实际力量",
                plannedDate: try XCTUnwrap(MealLocalDay.date("2026-12-11", timeZone: shanghai)),
                status: .completed
            )
            completed.trainingLocalDay = "2026-12-11"
            completed.trainingTimeZoneIdentifier = zoneID
            context.insert(completed)
            try context.save()

            let movePacket = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "CONFLICT-ACTUAL-MOVE",
                reason: "撞上已完成实际力量",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-12",
                    timeZoneIdentifier: zoneID
                )
            )
            let completedDay12 = WorkoutSession(
                templateName: "实际力量12",
                plannedDate: try XCTUnwrap(MealLocalDay.date("2026-12-12", timeZone: shanghai)),
                status: .completed
            )
            completedDay12.trainingLocalDay = "2026-12-12"
            completedDay12.trainingTimeZoneIdentifier = zoneID
            context.insert(completedDay12)
            try context.save()

            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(movePacket, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .occupiedDay)
            }

            let swapPacket = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "CONFLICT-ACTUAL-SWAP",
                reason: "互换目标日已有已完成力量",
                action: .swap(
                    firstScheduleID: first.id,
                    expectedFirstLocalDay: "2026-12-10",
                    secondScheduleID: second.id,
                    expectedSecondLocalDay: "2026-12-11",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(swapPacket, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .occupiedDay)
            }
            XCTAssertEqual(first.plannedLocalDay, "2026-12-10")
            XCTAssertEqual(second.plannedLocalDay, "2026-12-11")
        }

        do {
            let store = try makeStore()
            let context = store.mainContext
            let sharedTemplateID = UUID()
            let first = try manualSchedule("重复甲", day: "2026-12-10", templateID: sharedTemplateID, in: context)
            let other = try manualSchedule("其他乙", day: "2026-12-11", in: context)
            let duplicateOnTarget = try manualSchedule("同模板", day: "2026-12-11", templateID: sharedTemplateID, in: context)
            _ = duplicateOnTarget
            try context.save()

            let moveDup = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "CONFLICT-DUP-MOVE",
                reason: "同模板重复",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-11",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(moveDup, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .duplicateSchedule)
            }

            let swapDup = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "CONFLICT-DUP-SWAP",
                reason: "互换导致同模板重复",
                action: .swap(
                    firstScheduleID: first.id,
                    expectedFirstLocalDay: "2026-12-10",
                    secondScheduleID: other.id,
                    expectedSecondLocalDay: "2026-12-11",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(swapDup, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .duplicateSchedule)
            }
        }
    }

    func testRejectsImmutableSchedulesAndReplayAfterStartingOrCompleting() throws {
        for status in [ScheduleStatus.completed, .inProgress, .skipped] {
            let store = try makeStore()
            let context = store.mainContext
            let target = try manualSchedule("状态不可变", day: "2026-12-10", in: context)
            target.status = status
            let peer = try manualSchedule("对端", day: "2026-12-11", in: context)
            try context.save()

            let movePacket = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "IMMUTABLE-STATUS",
                reason: "不可变状态",
                action: .reschedule(
                    scheduleID: target.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-12",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(movePacket, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .immutableSchedule)
            }
            let swapPacket = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "IMMUTABLE-SWAP",
                reason: "不可变状态互换",
                action: .swap(
                    firstScheduleID: target.id,
                    expectedFirstLocalDay: "2026-12-10",
                    secondScheduleID: peer.id,
                    expectedSecondLocalDay: "2026-12-11",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(swapPacket, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .immutableSchedule)
            }
        }

        do {
            let store = try makeStore()
            let context = store.mainContext
            let (_, _, _, strength) = try setupConfirmedContext(in: context)
            let original = try dailyStrengthPacket(day: "2026-12-05", title: "旧版", exercise: strength, in: context)
            _ = try ConfirmedDailyTrainingPlanService.apply(
                expectedPreview: ConfirmedDailyTrainingPlanService.preview(original, in: context),
                in: context
            )
            var replacement = try dailyStrengthPacket(day: "2026-12-05", title: "新版", exercise: strength, in: context)
            replacement.replacement = ConfirmedDailyTrainingPlanReplacement(
                scheduleID: original.id,
                packetSHA256: try ConfirmedTrainingPlanService.digest(original)
            )
            _ = try ConfirmedDailyTrainingPlanService.apply(
                expectedPreview: ConfirmedDailyTrainingPlanService.preview(replacement, in: context),
                in: context
            )

            let moveSuperseded = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "IMMUTABLE-SUPERSEDED",
                reason: "已被替代的旧日程",
                action: .reschedule(
                    scheduleID: original.id,
                    expectedFromLocalDay: "2026-12-05",
                    targetLocalDay: "2026-12-06",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(moveSuperseded, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .immutableSchedule)
            }
        }

        do {
            let store = try makeStore()
            let context = store.mainContext
            let withSession = try manualSchedule("有会话", day: "2026-12-10", in: context)
            context.insert(WorkoutSession(
                scheduledWorkoutID: withSession.id,
                templateID: withSession.templateID,
                templateName: withSession.templateName,
                plannedDate: withSession.plannedDate,
                status: .discarded
            ))
            let withRope = try manualSchedule("有跳绳", day: "2026-12-11", in: context)
            let rope = JumpRopeEntry(count: 100, durationSeconds: 60, date: withRope.plannedDate)
            rope.scheduledWorkoutID = withRope.id
            context.insert(rope)
            try context.save()

            let moveSession = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "IMMUTABLE-SESSION",
                reason: "有关联会话",
                action: .reschedule(
                    scheduleID: withSession.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-12",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(moveSession, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .immutableSchedule)
            }

            let moveRope = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "IMMUTABLE-ROPE",
                reason: "有关联跳绳",
                action: .reschedule(
                    scheduleID: withRope.id,
                    expectedFromLocalDay: "2026-12-11",
                    targetLocalDay: "2026-12-13",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(moveRope, in: context)) {
                XCTAssertEqual($0 as? ScheduleServiceError, .immutableSchedule)
            }
        }

        do {
            let store = try makeStore()
            let context = store.mainContext
            let (_, _, cardio, strength) = try setupConfirmedContext(in: context)
            let daily = try dailyStrengthPacket(day: "2026-12-05", title: "力量", exercise: strength, in: context)
            let buddy = try dailyCardioPacket(day: "2026-12-07", title: "有氧", exercise: cardio, in: context)
            _ = try ConfirmedDailyTrainingPlanService.apply(
                expectedPreview: ConfirmedDailyTrainingPlanService.preview(daily, in: context),
                in: context
            )
            _ = try ConfirmedDailyTrainingPlanService.apply(
                expectedPreview: ConfirmedDailyTrainingPlanService.preview(buddy, in: context),
                in: context
            )

            let swapPacket = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REPLAY-AFTER-START",
                reason: "互换后开始训练再重放",
                action: .swap(
                    firstScheduleID: daily.id,
                    expectedFirstLocalDay: "2026-12-05",
                    secondScheduleID: buddy.id,
                    expectedSecondLocalDay: "2026-12-07",
                    timeZoneIdentifier: zoneID
                )
            )
            XCTAssertTrue(try RemoteScheduleAdjustmentService.apply(swapPacket, in: context).applied)

            let movedSchedule = try XCTUnwrap(
                context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == daily.id }
            )
            let sessionID = try WorkoutService.start(schedule: movedSchedule, in: context)
            let session = try XCTUnwrap(
                context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == sessionID }
            )

            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(swapPacket, in: context) { _ in
                XCTFail("开始训练后重放不应写入")
            }) {
                XCTAssertEqual($0 as? ScheduleServiceError, .immutableSchedule)
            }

            session.status = .completed
            session.completedAt = .now
            movedSchedule.status = .completed
            try context.save()

            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(swapPacket, in: context) { _ in
                XCTFail("完成训练后重放不应写入")
            }) {
                XCTAssertEqual($0 as? ScheduleServiceError, .immutableSchedule)
            }
        }
    }

    func testRejectsDriftStaleStatesMissingIDsAndThirdDayDetourReplay() throws {
        let store = try makeStore()
        let context = store.mainContext
        let shanghai = try XCTUnwrap(TimeZone(identifier: zoneID))
        let (_, _, _, strength) = try setupConfirmedContext(in: context)
        let daily = try dailyStrengthPacket(day: "2026-12-02", title: "力量改期链路", exercise: strength, in: context)
        _ = try ConfirmedDailyTrainingPlanService.apply(
            expectedPreview: ConfirmedDailyTrainingPlanService.preview(daily, in: context),
            in: context
        )
        let second = try manualSchedule("另一日", day: "2026-12-08", in: context)
        let tokyo = try manualSchedule("东京时区", day: "2026-12-09", zone: "Asia/Tokyo", in: context)
        try context.save()

        let missingID = UUID()
        let missingPacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "MISSING-1",
            reason: "不存在的日程",
            action: .reschedule(
                scheduleID: missingID,
                expectedFromLocalDay: "2026-12-02",
                targetLocalDay: "2026-12-03",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(missingPacket, in: context)) {
            XCTAssertEqual($0 as? RemoteScheduleAdjustmentError, .scheduleNotFound(missingID))
        }

        let wrongExpectedDay = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "WRONG-DAY",
            reason: "预期原日不匹配",
            action: .reschedule(
                scheduleID: daily.id,
                expectedFromLocalDay: "2026-12-01",
                targetLocalDay: "2026-12-03",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(wrongExpectedDay, in: context)) {
            guard case .staleScheduleState = $0 as? RemoteScheduleAdjustmentError else {
                return XCTFail("Expected staleScheduleState, got \($0)")
            }
        }

        let partialSwap = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "PARTIAL-SWAP",
            reason: "只有一边在预期日",
            action: .swap(
                firstScheduleID: daily.id,
                expectedFirstLocalDay: "2026-12-02",
                secondScheduleID: second.id,
                expectedSecondLocalDay: "2026-12-10",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(partialSwap, in: context)) {
            guard case .staleScheduleState = $0 as? RemoteScheduleAdjustmentError else {
                return XCTFail("Expected staleScheduleState, got \($0)")
            }
        }

        let zoneMismatch = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "ZONE-MISMATCH",
            reason: "时区不一致",
            action: .reschedule(
                scheduleID: tokyo.id,
                expectedFromLocalDay: "2026-12-09",
                targetLocalDay: "2026-12-10",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(zoneMismatch, in: context)) {
            guard case .staleScheduleState = $0 as? RemoteScheduleAdjustmentError else {
                return XCTFail("Expected staleScheduleState, got \($0)")
            }
        }

        let originalMove = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "DETOUR-1",
            reason: "初次改期 12/02 -> 12/03",
            action: .reschedule(
                scheduleID: daily.id,
                expectedFromLocalDay: "2026-12-02",
                targetLocalDay: "2026-12-03",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertTrue(try RemoteScheduleAdjustmentService.apply(originalMove, in: context).applied)

        let row = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == daily.id })
        _ = try ScheduleService.rescheduleManaged(
            row,
            to: try XCTUnwrap(MealLocalDay.date("2026-12-05", timeZone: shanghai)),
            timeZone: shanghai,
            in: context
        )
        _ = try ScheduleService.rescheduleManaged(
            row,
            to: try XCTUnwrap(MealLocalDay.date("2026-12-03", timeZone: shanghai)),
            timeZone: shanghai,
            in: context
        )

        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(originalMove, in: context) { _ in
            XCTFail("绕第三天回到原目标日后，旧数据包重放必须识别最新审计不匹配")
        }) {
            guard case .staleScheduleState = $0 as? RemoteScheduleAdjustmentError else {
                return XCTFail("Expected staleScheduleState, got \($0)")
            }
        }
    }

    func testRejectsBoundaryErrorsDirtyContextTamperedDigestAndRollsBackCommitFailure() throws {
        let store = try makeStore()
        let context = store.mainContext
        let first = try manualSchedule("边界甲", day: "2026-12-10", in: context)
        let second = try manualSchedule("边界乙", day: "2026-12-11", in: context)
        try context.save()

        let invalidPackets: [RemoteScheduleAdjustmentPacket] = [
            RemoteScheduleAdjustmentPacket(
                version: 2,
                confirmationReference: "REF",
                reason: "原因",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-12",
                    timeZoneIdentifier: zoneID
                )
            ),
            RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "   \n ",
                reason: "原因",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-12",
                    timeZoneIdentifier: zoneID
                )
            ),
            RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: String(repeating: "a", count: 4097),
                reason: "原因",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-12",
                    timeZoneIdentifier: zoneID
                )
            ),
            RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REF",
                reason: " ",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-12",
                    timeZoneIdentifier: zoneID
                )
            ),
            RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REF",
                reason: "原因",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-12",
                    timeZoneIdentifier: "Invalid/Zone"
                )
            ),
            RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REF",
                reason: "原因",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-02-30",
                    targetLocalDay: "2026-12-12",
                    timeZoneIdentifier: zoneID
                )
            ),
            RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REF",
                reason: "原因",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-3",
                    timeZoneIdentifier: zoneID
                )
            ),
            RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REF",
                reason: "原因",
                action: .reschedule(
                    scheduleID: first.id,
                    expectedFromLocalDay: "2026-12-10",
                    targetLocalDay: "2026-12-10",
                    timeZoneIdentifier: zoneID
                )
            ),
            RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REF",
                reason: "原因",
                action: .swap(
                    firstScheduleID: first.id,
                    expectedFirstLocalDay: "2026-12-10",
                    secondScheduleID: first.id,
                    expectedSecondLocalDay: "2026-12-11",
                    timeZoneIdentifier: zoneID
                )
            ),
            RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REF",
                reason: "原因",
                action: .swap(
                    firstScheduleID: first.id,
                    expectedFirstLocalDay: "2026-12-10",
                    secondScheduleID: second.id,
                    expectedSecondLocalDay: "2026-12-10",
                    timeZoneIdentifier: zoneID
                )
            ),
        ]
        for packet in invalidPackets {
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(packet, in: context)) {
                guard case .invalidPacket = $0 as? RemoteScheduleAdjustmentError else {
                    return XCTFail("Expected invalidPacket, got \($0)")
                }
            }
        }

        let unknownKindJSON = """
        {"version":1,"confirmationReference":"REF","reason":"R","action":{"kind":"delete","scheduleID":"\(first.id.uuidString)","timeZoneIdentifier":"Asia/Shanghai"}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(RemoteScheduleAdjustmentPacket.self, from: Data(unknownKindJSON.utf8)))

        let missingFieldJSON = """
        {"version":1,"confirmationReference":"REF","reason":"R","action":{"kind":"reschedule","scheduleID":"\(first.id.uuidString)","expectedFromLocalDay":"2026-12-10","timeZoneIdentifier":"Asia/Shanghai"}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(RemoteScheduleAdjustmentPacket.self, from: Data(missingFieldJSON.utf8)))

        let missingSwapFieldJSON = """
        {"version":1,"confirmationReference":"REF","reason":"R","action":{"kind":"swap","firstScheduleID":"\(first.id.uuidString)","expectedFirstLocalDay":"2026-12-10","secondScheduleID":"\(second.id.uuidString)","timeZoneIdentifier":"Asia/Shanghai"}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(RemoteScheduleAdjustmentPacket.self, from: Data(missingSwapFieldJSON.utf8)))

        first.templateName = "未保存的用户修改"
        XCTAssertTrue(context.hasChanges)
        let validPacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "DIRTY-CHECK",
            reason: "未保存修改阻断",
            action: .reschedule(
                scheduleID: first.id,
                expectedFromLocalDay: "2026-12-10",
                targetLocalDay: "2026-12-13",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(validPacket, in: context)) {
            XCTAssertEqual($0 as? ScheduleServiceError, .unsavedChanges)
        }
        XCTAssertEqual(first.templateName, "未保存的用户修改")
        XCTAssertTrue(context.hasChanges)
        context.rollback()
        XCTAssertFalse(context.hasChanges)

        var ownedFiles: [URL] = []
        defer {
            for url in ownedFiles { try? FileManager.default.removeItem(at: url) }
        }
        let documents = URL.documentsDirectory
        let exchangeID = UUID()
        let payloadName = "tamper-payload-\(exchangeID.uuidString).json"
        let requestName = "tamper-request-\(exchangeID.uuidString).json"
        let payloadURL = documents.appendingPathComponent(payloadName)
        let requestURL = documents.appendingPathComponent(requestName)
        let outputURL = documents.appendingPathComponent("MealExchange/\(exchangeID.uuidString.lowercased())")
        ownedFiles += [payloadURL, requestURL, outputURL]
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(validPacket).write(to: payloadURL, options: .atomic)
        let wrongRequest = MealExchangeRequest(
            version: 1,
            id: exchangeID,
            operation: .adjustSchedule,
            startLocalDay: nil,
            endLocalDay: nil,
            payloadFileName: payloadName,
            approvedSHA256: String(repeating: "0", count: 64)
        )
        try encoder.encode(wrongRequest).write(to: requestURL, options: .atomic)
        XCTAssertThrowsError(try MealExchangeService.processLaunchRequest(
            arguments: ["--meal-exchange-request=" + requestName],
            in: context
        )) {
            XCTAssertEqual($0 as? MealExchangeError, .changedPayload)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let failedReceipt = try decoder.decode(
            MealExchangeReceipt.self,
            from: Data(contentsOf: outputURL.appendingPathComponent("receipt.json"))
        )
        XCTAssertEqual(failedReceipt.status, "failed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputURL.appendingPathComponent("schedule-adjustment-result.json").path))
        XCTAssertEqual(first.plannedLocalDay, "2026-12-10")

        enum CommitFailure: Error { case injected }
        let (_, _, _, strength) = try setupConfirmedContext(in: context)
        let confirmedDaily = try dailyStrengthPacket(day: "2026-12-15", title: "确认回滚测试", exercise: strength, in: context)
        let appliedDaily = try ConfirmedDailyTrainingPlanService.apply(
            expectedPreview: ConfirmedDailyTrainingPlanService.preview(confirmedDaily, in: context),
            in: context
        )
        let confirmedMove = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "ROLLBACK-MOVE",
            reason: "提交失败回滚",
            action: .reschedule(
                scheduleID: confirmedDaily.id,
                expectedFromLocalDay: "2026-12-15",
                targetLocalDay: "2026-12-16",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(confirmedMove, in: context) { _ in
            throw CommitFailure.injected
        }) {
            XCTAssertTrue($0 is CommitFailure)
        }
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: confirmedDaily.id, in: ModelContext(store)), appliedDaily.readback)

        let confirmedSwap = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "ROLLBACK-SWAP",
            reason: "互换提交失败回滚",
            action: .swap(
                firstScheduleID: confirmedDaily.id,
                expectedFirstLocalDay: "2026-12-15",
                secondScheduleID: second.id,
                expectedSecondLocalDay: "2026-12-11",
                timeZoneIdentifier: zoneID
            )
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(confirmedSwap, in: context) { _ in
            throw CommitFailure.injected
        }) {
            XCTAssertTrue($0 is CommitFailure)
        }
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: confirmedDaily.id, in: ModelContext(store)), appliedDaily.readback)
        XCTAssertEqual(second.plannedLocalDay, "2026-12-11")
    }

    func testRemoteSkipThroughMealExchangePreservesSealedPrescriptionIsIdempotentAndRecoverable() throws {
        let store = try makeStore()
        let context = ModelContext(store)
        let (_, _, cardio, _) = try setupConfirmedContext(in: context)
        let shanghai = try XCTUnwrap(TimeZone(identifier: zoneID))
        var ownedFiles: [URL] = []
        defer { ownedFiles.forEach { try? FileManager.default.removeItem(at: $0) } }

        let ellipticalPacket = try dailyCardioPacket(day: "2026-12-04", title: "椭圆机 · 30分钟", exercise: cardio, in: context)
        let appliedElliptical = try ConfirmedDailyTrainingPlanService.apply(
            expectedPreview: ConfirmedDailyTrainingPlanService.preview(ellipticalPacket, in: context),
            in: context
        )
        let schedule = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == ellipticalPacket.id })
        schedule.reminderDate = FatLossCalendar.date(2026, 12, 4).addingTimeInterval(18 * 3600)

        let walkSession = WorkoutSession(
            templateName: "公园步行（替代椭圆机）",
            plannedDate: try XCTUnwrap(MealLocalDay.date("2026-12-04", timeZone: shanghai)),
            status: .completed
        )
        walkSession.trainingLocalDay = "2026-12-04"
        walkSession.trainingTimeZoneIdentifier = zoneID
        context.insert(walkSession)
        try context.save()

        let beforeProgress = HomeWeeklyTrainingProgress(
            selectedLocalDay: "2026-12-06",
            todayLocalDay: "2026-12-06",
            schedules: [schedule],
            sessions: [walkSession],
            timeZone: shanghai
        )
        XCTAssertEqual(beforeProgress.completedCount, 1)
        XCTAssertEqual(beforeProgress.totalCount, 2)
        XCTAssertEqual(beforeProgress.remainingCount, 1)

        let skipPacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "REQ-20261206-SKIP-1",
            reason: "周五户外公园步行替代椭圆机",
            action: .skip(
                scheduleID: schedule.id,
                expectedLocalDay: "2026-12-04",
                skipReason: "周五公园步行替代",
                timeZoneIdentifier: zoneID
            )
        )
        let firstRun = try runAdjustExchange(skipPacket, in: context, cleanup: &ownedFiles)
        XCTAssertEqual(firstRun.receipt.status, "completed")
        XCTAssertEqual(firstRun.receipt.message, "已跳过 1 项日程，原处方与确认记录保持不变，可随时恢复。")
        XCTAssertTrue(firstRun.result.applied)
        XCTAssertEqual(firstRun.result.kind, .skip)
        XCTAssertEqual(firstRun.result.schedules.count, 1)
        XCTAssertEqual(firstRun.result.schedules.first?.statusRaw, ScheduleStatus.skipped.rawValue)
        XCTAssertEqual(firstRun.result.schedules.first?.skipReason, "周五公园步行替代")
        XCTAssertEqual(firstRun.result.schedules.first?.previousLocalDay, "2026-12-04")
        XCTAssertEqual(firstRun.result.schedules.first?.currentLocalDay, "2026-12-04")
        XCTAssertEqual(schedule.status, .skipped)
        XCTAssertEqual(schedule.skipReason, "周五公园步行替代")
        XCTAssertNil(schedule.reminderDate)
        XCTAssertEqual(
            try ConfirmedDailyTrainingPlanService.readback(id: schedule.id, in: ModelContext(store)),
            appliedElliptical.readback
        )

        let afterProgress = HomeWeeklyTrainingProgress(
            selectedLocalDay: "2026-12-06",
            todayLocalDay: "2026-12-06",
            schedules: [schedule],
            sessions: [walkSession],
            timeZone: shanghai
        )
        XCTAssertEqual(afterProgress.completedCount, 1)
        XCTAssertEqual(afterProgress.totalCount, 1)
        XCTAssertEqual(afterProgress.remainingCount, 0)

        let replayPacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "REQ-20261206-SKIP-1",
            reason: "周五户外公园步行替代椭圆机",
            action: .skip(
                scheduleID: schedule.id,
                expectedLocalDay: "2026-12-04",
                skipReason: "  周五公园步行替代  ",
                timeZoneIdentifier: zoneID
            )
        )
        let replayRun = try runAdjustExchange(replayPacket, in: context, cleanup: &ownedFiles)
        XCTAssertEqual(replayRun.receipt.status, "completed")
        XCTAssertEqual(replayRun.receipt.message, "该日程已按同一原因跳过，无新增修改。")
        XCTAssertFalse(replayRun.result.applied)
        XCTAssertEqual(replayRun.result.kind, .skip)
        XCTAssertEqual(replayRun.result.schedules.first?.skipReason, "周五公园步行替代")

        _ = try ScheduleService.restoreManaged(schedule, in: context)
        XCTAssertEqual(schedule.status, .planned)
        XCTAssertEqual(schedule.skipReason, "")
    }

    func testRemoteSkipRejectsBoundaryDriftImmutableSupersededRecordedAndRollsBack() throws {
        let store = try makeStore()
        let context = ModelContext(store)
        let (_, _, cardio, strength) = try setupConfirmedContext(in: context)

        let manual = try manualSchedule("手动有氧", day: "2026-12-10", in: context)
        let reminder = FatLossCalendar.date(2026, 12, 10).addingTimeInterval(9 * 3600)
        manual.reminderDate = reminder
        try context.save()

        let invalidActions: [RemoteScheduleAdjustmentAction] = [
            .skip(scheduleID: manual.id, expectedLocalDay: "2026-12-10", skipReason: "   ", timeZoneIdentifier: zoneID),
            .skip(scheduleID: manual.id, expectedLocalDay: "2026-12-10", skipReason: String(repeating: "a", count: 4097), timeZoneIdentifier: zoneID),
            .skip(scheduleID: manual.id, expectedLocalDay: "2026-12-10", skipReason: "已由确认修订 ABC 替代", timeZoneIdentifier: zoneID),
            .skip(scheduleID: manual.id, expectedLocalDay: "2026-12-10", skipReason: "已由确认修订", timeZoneIdentifier: zoneID),
            .skip(scheduleID: manual.id, expectedLocalDay: "2026-02-30", skipReason: "步行替代", timeZoneIdentifier: zoneID),
        ]
        for action in invalidActions {
            let packet = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REF-INVALID",
                reason: "边界测试",
                action: action
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(packet, in: context)) { error in
                guard case RemoteScheduleAdjustmentError.invalidPacket = error else {
                    return XCTFail("Expected invalidPacket, got \(error)")
                }
            }
        }

        let wrongDay = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "REF-DRIFT",
            reason: "日期漂移",
            action: .skip(scheduleID: manual.id, expectedLocalDay: "2026-12-11", skipReason: "步行替代", timeZoneIdentifier: zoneID)
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(wrongDay, in: context)) { error in
            guard case RemoteScheduleAdjustmentError.staleScheduleState = error else {
                return XCTFail("Expected staleScheduleState, got \(error)")
            }
        }

        manual.skipReason = "dirty"
        let validManual = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "REF-MANUAL",
            reason: "手动跳过",
            action: .skip(scheduleID: manual.id, expectedLocalDay: "2026-12-10", skipReason: "步行替代", timeZoneIdentifier: zoneID)
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(validManual, in: context)) { error in
            XCTAssertEqual(error as? ScheduleServiceError, .unsavedChanges)
        }
        context.rollback()

        enum CommitFailure: Error { case injected }
        let confirmedDaily = try dailyStrengthPacket(day: "2026-12-12", title: "确认跳过回滚", exercise: strength, in: context)
        let appliedDaily = try ConfirmedDailyTrainingPlanService.apply(
            expectedPreview: ConfirmedDailyTrainingPlanService.preview(confirmedDaily, in: context),
            in: context
        )
        let confirmedSchedule = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == confirmedDaily.id })
        confirmedSchedule.reminderDate = reminder
        try context.save()

        let rollbackPacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "REF-ROLLBACK",
            reason: "提交失败回滚",
            action: .skip(scheduleID: confirmedSchedule.id, expectedLocalDay: "2026-12-12", skipReason: "临时出差", timeZoneIdentifier: zoneID)
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(rollbackPacket, in: context) { _ in
            throw CommitFailure.injected
        }) { error in
            XCTAssertTrue(error is CommitFailure)
        }
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(confirmedSchedule.status, .planned)
        XCTAssertEqual(confirmedSchedule.skipReason, "")
        XCTAssertEqual(confirmedSchedule.reminderDate, reminder)
        XCTAssertEqual(
            try ConfirmedDailyTrainingPlanService.readback(id: confirmedSchedule.id, in: ModelContext(store)),
            appliedDaily.readback
        )

        let discarded = WorkoutSession(
            scheduledWorkoutID: manual.id,
            templateID: manual.templateID,
            templateName: manual.templateName,
            plannedDate: manual.plannedDate,
            status: .discarded
        )
        discarded.trainingLocalDay = "2026-12-10"
        context.insert(discarded)
        try context.save()
        let skippedWithDiscarded = try RemoteScheduleAdjustmentService.apply(validManual, in: context)
        XCTAssertTrue(skippedWithDiscarded.applied)
        let replayWithDiscarded = try RemoteScheduleAdjustmentService.apply(validManual, in: context)
        XCTAssertFalse(replayWithDiscarded.applied)

        let differentReason = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "REF-DIFF",
            reason: "原因漂移",
            action: .skip(scheduleID: manual.id, expectedLocalDay: "2026-12-10", skipReason: "改成休息", timeZoneIdentifier: zoneID)
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(differentReason, in: context)) { error in
            guard case RemoteScheduleAdjustmentError.staleScheduleState = error else {
                return XCTFail("Expected staleScheduleState, got \(error)")
            }
        }

        manual.reminderDate = reminder
        try context.save()
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(validManual, in: context)) { error in
            guard case RemoteScheduleAdjustmentError.staleScheduleState = error else {
                return XCTFail("Expected staleScheduleState, got \(error)")
            }
        }
        manual.reminderDate = nil
        let lateRope = JumpRopeEntry(count: 500, durationSeconds: 240, date: manual.plannedDate)
        lateRope.scheduledWorkoutID = manual.id
        lateRope.trainingLocalDay = "2026-12-10"
        context.insert(lateRope)
        try context.save()
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(validManual, in: context)) { error in
            XCTAssertEqual(error as? ScheduleServiceError, .cannotSkipRecordedWorkout)
        }

        let completed = try manualSchedule("已完成", day: "2026-12-13", in: context)
        completed.status = .completed
        let inProgress = try manualSchedule("进行中", day: "2026-12-14", in: context)
        inProgress.status = .inProgress
        let superseded = try manualSchedule("已替代", day: "2026-12-15", in: context)
        superseded.status = .skipped
        superseded.skipReason = "已由确认修订 \(UUID().uuidString) 替代；原处方保留"
        let recorded = try manualSchedule("已有实录", day: "2026-12-16", in: context)
        let activeSession = WorkoutSession(
            scheduledWorkoutID: recorded.id,
            templateID: recorded.templateID,
            templateName: recorded.templateName,
            plannedDate: recorded.plannedDate,
            status: .completed
        )
        activeSession.trainingLocalDay = "2026-12-16"
        context.insert(activeSession)
        _ = cardio
        try context.save()

        for (target, dayKey) in [(completed, "2026-12-13"), (inProgress, "2026-12-14"), (superseded, "2026-12-15")] {
            let packet = RemoteScheduleAdjustmentPacket(
                version: 1,
                confirmationReference: "REF-IMMUTABLE",
                reason: "不可变校验",
                action: .skip(scheduleID: target.id, expectedLocalDay: dayKey, skipReason: "不应跳过", timeZoneIdentifier: zoneID)
            )
            XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(packet, in: context)) { error in
                XCTAssertEqual(error as? ScheduleServiceError, .immutableSchedule)
            }
        }

        let recordedPacket = RemoteScheduleAdjustmentPacket(
            version: 1,
            confirmationReference: "REF-RECORDED",
            reason: "已记录校验",
            action: .skip(scheduleID: recorded.id, expectedLocalDay: "2026-12-16", skipReason: "不应跳过", timeZoneIdentifier: zoneID)
        )
        XCTAssertThrowsError(try RemoteScheduleAdjustmentService.apply(recordedPacket, in: context)) { error in
            XCTAssertEqual(error as? ScheduleServiceError, .cannotSkipRecordedWorkout)
        }
    }

    func testRemoteScheduleAdjustmentRecordDecodesLegacyJSONWithoutSkipReason() throws {
        let id = UUID()
        let json = """
        {
          "scheduleID": "\(id.uuidString)",
          "templateName": "上肢综合",
          "previousLocalDay": "2026-12-03",
          "currentLocalDay": "2026-12-04",
          "timeZoneIdentifier": "Asia/Shanghai",
          "statusRaw": "planned",
          "dailyAdjustmentCount": 1,
          "weeklyAdjustmentCounts": []
        }
        """
        let decoded = try JSONDecoder().decode(RemoteScheduleAdjustmentRecord.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.scheduleID, id)
        XCTAssertNil(decoded.skipReason)
    }

    private func makeStore() throws -> ModelContainer {
        let schema = Schema([
            Exercise.self, WorkoutTemplate.self, TemplateExercise.self, ScheduledWorkout.self,
            WorkoutSession.self, SessionExercise.self, SetLog.self, NutritionTarget.self, MealEntry.self,
            BodyMeasurement.self, DailyBodyCheckIn.self, HydrationEntry.self, JumpRopeEntry.self, SedentarySession.self,
            FatLossProgram.self, ProgramTargetRevision.self, RecipeVersion.self, PlannedMeal.self,
            ProgramDailyLog.self, ProgramHealthRecord.self, ProgramWeeklyReview.self, ProgramWorkoutLink.self,
            TrainingPreferenceRevision.self, TrainingProgramRevision.self, TrainingCoachRecord.self,
        ])
        return try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
    }

    private func setupConfirmedContext(
        in context: ModelContext
    ) throws -> (program: FatLossProgram, preference: TrainingPreferenceRevision, cardio: Exercise, strength: Exercise) {
        let program = FatLossProgram(
            startDate: FatLossCalendar.date(2026, 9, 15),
            endDate: FatLossCalendar.date(2026, 12, 31)
        )
        context.insert(program)
        _ = try TrainingPreferenceService.ensureConfirmedProfile(in: context)
        var snapshot = try XCTUnwrap(TrainingPreferenceService.current(in: context)?.snapshot)
        snapshot.revisionCode = "REMOTE-ADJ-PREF-\(UUID().uuidString.prefix(6))"
        snapshot.strengthDaysPerWeek = 2
        let preference = try TrainingPreferenceService.append(
            snapshot: snapshot,
            effectiveAt: FatLossCalendar.date(2026, 9, 15),
            reason: "远程调整测试偏好",
            in: context
        )
        let cardio = Exercise(name: "固定单车", muscleGroup: "心肺", equipment: "单车", volumeUnit: .second)
        let strength = Exercise(name: "坐姿推胸", muscleGroup: "胸部", equipment: "隔离器械", volumeUnit: .kilogram)
        context.insert(cardio)
        context.insert(strength)
        try context.save()
        return (program, preference, cardio, strength)
    }

    private func dailyCardioPacket(
        day: String,
        title: String,
        exercise: Exercise,
        in context: ModelContext
    ) throws -> ConfirmedDailyTrainingPlanPacket {
        let shanghai = try XCTUnwrap(TimeZone(identifier: zoneID))
        let date = try XCTUnwrap(MealLocalDay.date(day, timeZone: shanghai))
        let preference = try XCTUnwrap(TrainingPreferenceService.current(in: context, on: date))
        let source = "# \(title)\n30分钟轻松有氧。"
        let setPlan = WorkoutSetPlan(
            weight: 0,
            reps: 1_800,
            actualDefaultPolicy: .blank,
            prescription: WorkoutSetPrescription(
                label: "30分钟",
                repsLower: 1_800,
                repsUpper: 1_800,
                restLowerSeconds: 0,
                restUpperSeconds: 0
            )
        )
        let draft = ConfirmedDailyPlanExercise(
            catalogExerciseID: exercise.id,
            catalogName: exercise.name,
            equipment: exercise.equipment,
            volumeUnit: .second,
            displayName: exercise.name,
            loadGuidance: "轻松有氧，能说完整句子",
            notes: "疲劳则减停",
            plannedSets: [setPlan]
        )
        return ConfirmedDailyTrainingPlanPacket(
            version: 1,
            id: UUID(),
            localDay: day,
            timeZoneIdentifier: zoneID,
            title: title,
            preferenceRevisionCode: preference.revisionCode,
            confirmedAt: FatLossCalendar.date(2026, 12, 1),
            confirmationReference: "DAILY-CARDIO-\(day)",
            sourceMarkdown: source,
            sourceSHA256: ConfirmedTrainingPlanService.digest(Data(source.utf8)),
            guidance: "轻松恢复；不适就停",
            exercises: [draft]
        )
    }

    private func dailyStrengthPacket(
        day: String,
        title: String,
        exercise: Exercise,
        in context: ModelContext
    ) throws -> ConfirmedDailyTrainingPlanPacket {
        let shanghai = try XCTUnwrap(TimeZone(identifier: zoneID))
        let date = try XCTUnwrap(MealLocalDay.date(day, timeZone: shanghai))
        let preference = try XCTUnwrap(TrainingPreferenceService.current(in: context, on: date))
        let source = "# \(title)\n2组8–10次，重量留空。"
        let sets = (0..<2).map { _ in
            WorkoutSetPlan(
                weight: 0,
                reps: 8,
                actualDefaultPolicy: .blank,
                prescription: WorkoutSetPrescription(
                    label: "工作组",
                    repsLower: 8,
                    repsUpper: 10,
                    restLowerSeconds: 90,
                    restUpperSeconds: 120
                )
            )
        }
        let draft = ConfirmedDailyPlanExercise(
            catalogExerciseID: exercise.id,
            catalogName: exercise.name,
            equipment: exercise.equipment,
            volumeUnit: .kilogram,
            displayName: exercise.name,
            loadGuidance: "按现场校准重量，留空待填",
            notes: "不力竭",
            plannedSets: sets
        )
        return ConfirmedDailyTrainingPlanPacket(
            version: 1,
            id: UUID(),
            localDay: day,
            timeZoneIdentifier: zoneID,
            title: title,
            preferenceRevisionCode: preference.revisionCode,
            confirmedAt: FatLossCalendar.date(2026, 12, 1),
            confirmationReference: "DAILY-STRENGTH-\(day)",
            sourceMarkdown: source,
            sourceSHA256: ConfirmedTrainingPlanService.digest(Data(source.utf8)),
            guidance: "质量下降就停；不自动续排",
            exercises: [draft]
        )
    }

    private func manualSchedule(
        _ title: String,
        day: String,
        zone: String = "Asia/Shanghai",
        templateID: UUID = UUID(),
        in context: ModelContext
    ) throws -> ScheduledWorkout {
        let timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        let date = try XCTUnwrap(MealLocalDay.date(day, timeZone: timeZone))
        let schedule = ScheduledWorkout(
            templateID: templateID,
            templateName: title,
            plannedDate: date,
            isManuallyScheduled: true
        )
        schedule.plannedDate = date
        schedule.plannedLocalDay = day
        schedule.plannedTimeZoneIdentifier = timeZone.identifier
        context.insert(schedule)
        return schedule
    }

    private func runAdjustExchange(
        _ packet: RemoteScheduleAdjustmentPacket,
        in context: ModelContext,
        cleanup: inout [URL]
    ) throws -> (receipt: MealExchangeReceipt, result: RemoteScheduleAdjustmentResult) {
        let documents = URL.documentsDirectory
        let id = UUID()
        let payloadName = "remote-adj-payload-\(id.uuidString).json"
        let requestName = "remote-adj-request-\(id.uuidString).json"
        let payloadURL = documents.appendingPathComponent(payloadName)
        let requestURL = documents.appendingPathComponent(requestName)
        let outputURL = documents.appendingPathComponent("MealExchange/\(id.uuidString.lowercased())")
        cleanup += [payloadURL, requestURL, outputURL]

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let payloadData = try encoder.encode(packet)
        try payloadData.write(to: payloadURL, options: .atomic)
        let request = MealExchangeRequest(
            version: 1,
            id: id,
            operation: .adjustSchedule,
            startLocalDay: nil,
            endLocalDay: nil,
            payloadFileName: payloadName,
            approvedSHA256: SHA256.hash(data: payloadData).map { String(format: "%02x", $0) }.joined()
        )
        try encoder.encode(request).write(to: requestURL, options: .atomic)

        XCTAssertNotNil(try MealExchangeService.processLaunchRequest(
            arguments: ["--meal-exchange-request=" + requestName],
            in: context
        ))
        let receipt = try decoder.decode(
            MealExchangeReceipt.self,
            from: Data(contentsOf: outputURL.appendingPathComponent("receipt.json"))
        )
        let result = try decoder.decode(
            RemoteScheduleAdjustmentResult.self,
            from: Data(contentsOf: outputURL.appendingPathComponent("schedule-adjustment-result.json"))
        )
        return (receipt, result)
    }
}
