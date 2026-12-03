#if DEBUG
import SwiftData
import SwiftUI
import UIKit

extension RootView {
    @MainActor
    func prepareRetainedUITestFixturesIfRequested() throws {
        prepareUITestPasteboardFixtureIfRequested()
        try prepareUITestManualScheduleIfNeeded()
        try prepareUITestHistoricalBackfillScheduleIfRequested()
        try prepareUITestDisplayNamesFixtureIfRequested()
        try prepareUITestSeatedDipFixtureIfRequested()
        try prepareUITestShortRestFixtureIfRequested()
        try prepareUITestLongExerciseNotesFixtureIfRequested()
        try prepareUITestHistoryFixtureIfRequested()
        try prepareUITestHistoryPrefillFixtureIfRequested()
        try prepareUITestIsometricSecondsFixtureIfRequested()
        try prepareUITestProgressFixtureIfRequested()
        try ProgressUITestFixture.prepare(in: modelContext)
        try prepareUITestHomeFixtureIfRequested()
        try AppleWatchCyclingUITestFixture.prepare(in: modelContext)
        try prepareRedesignPreviewIfRequested()
        try prepareUITestRecordedDayIfRequested()
        try ConfirmedTrainingPlanUITestFixture.prepare(in: modelContext)
        try TrainingPlanUITestFixture.prepare(in: modelContext)
        if CloudSyncRuntime.isTesting && CommandLine.arguments.contains("--ui-testing"),
           CommandLine.arguments.contains("--ui-testing-meal-week-fixture") {
            try MealRecordingUITestFixture.prepare(in: modelContext)
        }
    }

    func prepareUITestPasteboardFixtureIfRequested() {
        guard CommandLine.arguments.contains("--ui-testing"),
              let value = ProcessInfo.processInfo.environment["XFIT_UI_TEST_PASTEBOARD"]
        else { return }
        UIPasteboard.general.string = value
    }

    @MainActor
    func prepareUITestManualScheduleIfNeeded() throws {
        guard CommandLine.arguments.contains("--ui-testing"),
              !CommandLine.arguments.contains("--ui-testing-confirmed-plan-import"),
              !CommandLine.arguments.contains("--ui-testing-daily-prefill"),
              !CommandLine.arguments.contains("--ui-testing-band-resistance"),
              !CommandLine.arguments.contains("--ui-testing-lower-body-week") else { return }
        let today = Date.now.startOfDay
        let sessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>())
        guard !sessions.contains(where: { $0.status == .inProgress }) else { return }
        let schedules = try modelContext.fetch(FetchDescriptor<ScheduledWorkout>())
        guard !schedules.contains(where: { $0.plannedDate.isSameDay(as: today) }) else { return }
        let templates = try modelContext.fetch(FetchDescriptor<WorkoutTemplate>())
        guard let template = templates.first(where: { $0.name == "推 · 胸肩三头" })
            ?? templates.first(where: { !$0.isOneOff }) else { return }
        _ = try ScheduleService.addManual(template: template, on: today, in: modelContext)
    }

    @MainActor
    func prepareUITestHistoricalBackfillScheduleIfRequested() throws {
        guard CommandLine.arguments.contains("--ui-testing-historical-backfill") else { return }
        let targetDate = Date.now.addingDays(-2).startOfDay
        let schedules = try modelContext.fetch(FetchDescriptor<ScheduledWorkout>())
        guard !schedules.contains(where: { $0.plannedDate.isSameDay(as: targetDate) }) else { return }
        let templates = try modelContext.fetch(FetchDescriptor<WorkoutTemplate>())
        guard let template = templates.first(where: { !$0.isOneOff }) else { return }
        _ = try ScheduleService.addManual(template: template, on: targetDate, in: modelContext)
    }

    @MainActor
    func prepareRedesignPreviewIfRequested() throws {
        guard CloudSyncRuntime.isTesting,
              !CloudSyncRuntime.usesPersistentUITestStore,
              CommandLine.arguments.contains("--ui-redesign-preview") else { return }
        for offset in 0..<7 {
            modelContext.insert(BodyMeasurement(date: Date.now.startOfDay.addingDays(-offset),
                weightKg: 85 + Double(offset) * 0.1, waistCm: offset == 0 ? 96 : nil,
                notes: "仅交互原型演示，不是真实测量"))
        }
        if CommandLine.arguments.contains("--ui-testing-daily-recording") {
            modelContext.insert(BodyMeasurement(id: UUID(uuidString: "D9110900-0000-4000-8000-000000000001")!,
                date: Date.now.startOfDay.addingDays(-8), weightKg: 86.2,
                notes: "UI健康来源原文，完整尾部证据", source: .healthKit))
            let rows = try modelContext.fetch(FetchDescriptor<BodyMeasurement>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
            rows.first?.notes = "UI身体来源完整备注：" + String(repeating: "保留原始测量说明。", count: 20) + "完整尾部证据"
            var preference = TrainingPreferenceSnapshot.weekdayFocused
            preference.revisionCode = "TP-DAILY-RECORDING-UI"
            preference.constraints += ["UI重复约束原文", "UI重复约束原文", "UI新增未知约束，必须保留原文"]
            _ = try TrainingPreferenceService.append(snapshot: preference, effectiveAt: .now,
                reason: "隔离界面验证", in: modelContext)
        }
        try modelContext.save()
    }

    func prepareUITestRecordedDayIfRequested() throws {
        #if DEBUG && targetEnvironment(simulator)
        guard CloudSyncRuntime.isTesting, !CloudSyncRuntime.usesPersistentUITestStore,
              CommandLine.arguments.contains("--ui-testing-recorded-day") else { return }
        let today = Date.now.startOfDay
        let partial = CommandLine.arguments.contains("--ui-testing-recorded-day-partial")
        let template = WorkoutTemplate(name: "UI状态测试模板", weekday: today.weekdayNumber)
        let oldPlan = ScheduledWorkout(templateID: template.id, templateName: "UI旧安排·胸肩", plannedDate: today)
        oldPlan.plannedLocalDay = TrainingLocalDate.key(today)
        oldPlan.plannedTimeZoneIdentifier = TimeZone.current.identifier
        modelContext.insert(template); modelContext.insert(oldPlan)
        let linked = partial ? ScheduledWorkout(templateID: template.id, templateName: "UI已结束安排", plannedDate: today, status: .completed) : nil
        if let linked {
            linked.plannedLocalDay = TrainingLocalDate.key(today)
            modelContext.insert(linked)
        }
        let exercise = Exercise(name: "UI状态测试动作", muscleGroup: "腿部", equipment: "哑铃")
        modelContext.insert(exercise)
        for (index, date) in [today, today.addingDays(-60)].enumerated() {
            let session = WorkoutSession(id: UUID(uuidString: index == 0
                ? "DAD00000-0000-4000-8000-000000000001" : "DAD00000-0000-4000-8000-000000000002")!,
                scheduledWorkoutID: index == 0 ? linked?.id : nil,
                templateName: index == 0 ? "UI实际下肢" : "UI无安排实际", plannedDate: date,
                startedAt: date.addingTimeInterval(3_600), completedAt: date.addingTimeInterval(5_400), status: .completed)
            session.trainingLocalDay = TrainingLocalDate.key(date)
            session.trainingTimeZoneIdentifier = TimeZone.current.identifier
            let count = index == 0 && partial ? 20 : 3
            let snapshot = SessionExercise(sessionID: session.id, exerciseID: exercise.id,
                exerciseName: exercise.name, order: 0, targetSets: count, minReps: 8, maxReps: 12,
                targetWeight: 20, restSeconds: 90, muscleGroup: "腿部")
            modelContext.insert(session); modelContext.insert(snapshot)
            for number in 1...count {
                let completed = count != 20 || number <= 17
                modelContext.insert(SetLog(sessionID: session.id, sessionExerciseID: snapshot.id,
                    exerciseID: exercise.id, setNumber: number, targetWeight: 20, targetReps: 10,
                    actualWeight: completed ? 20 : 0, actualReps: completed ? 10 : 0, isCompleted: completed))
            }
        }
        try modelContext.save()
        #endif
    }

    @MainActor
    func prepareUITestDisplayNamesFixtureIfRequested() throws {
        let artwork = CommandLine.arguments.contains("--ui-testing-exercise-artwork")
        guard CloudSyncRuntime.isUITesting, CloudSyncRuntime.isTesting,
              (CommandLine.arguments.contains("--ui-testing-personal-display-names")
               || CommandLine.arguments.contains("--ui-testing-exercise-detail-cards")
               || CommandLine.arguments.contains("--ui-testing-exercise-selection")
               || artwork) else { return }
        let detailed = CommandLine.arguments.contains("--ui-testing-exercise-detail-cards")
        let catalog = try modelContext.fetch(FetchDescriptor<Exercise>())
        let abductor = ("03BA7E43-5637-4598-967C-BA680EECF1B5", "Abductor", "挂片器械")
        let pairs = artwork ? [
            ("C1BB8E6C-AF6C-421A-8001-51F2CA873587", "腿弯举", "器械"),
            abductor
        ] : [
            ("62B46047-BCE1-45F0-B53E-73A58771C9F9", "Leg Curl", "站姿腿弯举器械"),
            ("F4BEA1AD-7CE9-490F-B333-6928F25C417D", "Leg Curl（本次变式待确认）", "站姿腿弯举器械"),
            abductor,
            ("FC230B90-0405-492D-BF30-4C391C803578", "Abductor machine", "器械")
        ]
        var items: [Exercise] = []
        for (idText, rawName, equipment) in pairs {
            let id = UUID(uuidString: idText)!
            let exercise = catalog.first(where: { $0.id == id })
                ?? Exercise(id: id, name: rawName, muscleGroup: "腿部", equipment: equipment, isBuiltIn: false,
                    terminologyStandardNameZH: artwork ? "" : "旧坐姿候选待核对", terminologyDecision: .pending)
            if !catalog.contains(where: { $0.id == id }) { modelContext.insert(exercise) }
            items.append(exercise)
        }
        if artwork || CommandLine.arguments.contains("--ui-testing-exercise-selection") {
            let selectionItems: [(String, String, String, String, ExerciseVolumeUnit)] = artwork ? [
                ("BED023F2-C4D6-4B0B-82D8-6A163644AB4E", "坐姿腿弯举", "器械", "腿部", .kilogram),
                ("67518BD0-1C2E-464C-8753-EB48E62581DB", "绳索反向飞鸟", "龙门架", "肩部", .kilogram),
                ("98AD681B-65D1-4C08-A11F-F4461FF70134", "图示验证缺图动作", "器械", "腿部", .kilogram)
            ] : [
                ("96CEEEA6-01FF-49CF-8B5C-4DB411207B19", "哑铃侧平举", "哑铃", "肩部", .kilogram),
                ("F4EDE59A-9061-48B9-97E1-C7F3677615F5", "Dumbbell Side Pull", "哑铃", "肩部", .kilogram),
                ("5D749DD6-3353-4E6A-BCD8-2D071DC3BB23", "哑铃站姿侧平举", "哑铃", "肩部", .kilogram),
                ("6E5744EC-D08F-4316-B3B9-DC4B36E179C9", "哑铃反向飞鸟", "哑铃", "肩部", .kilogram),
                ("68C24268-080D-47D4-9AE6-6516400EC387", "Dumbbell Reverse Fly", "哑铃", "肩部", .kilogram),
                ("4FD39257-55EB-4EB4-BA00-0A1244776784", "引体向上", "自重", "背部", .bodyweight),
                ("C633E59A-ACD5-457E-A043-F04D44B3589F", "引体向上", "自重", "背部", .bodyweight),
                ("7833AE55-45B9-445C-8234-F780E5C82D3C", "跳绳", "跳绳", "其他", .count),
                ("0CF14BFA-29C7-4154-9BC4-74FB4AD3F1EB", "跳绳", "跳绳", "心肺", .second)
            ]
            for (idText, name, equipment, group, unit) in selectionItems {
                let id = UUID(uuidString: idText)!
                if !catalog.contains(where: { $0.id == id }) {
                    modelContext.insert(Exercise(id: id, name: name, muscleGroup: group,
                        equipment: equipment, isBuiltIn: false, volumeUnit: unit))
                }
            }
        }
        let today = Date.now.startOfDay
        for schedule in try modelContext.fetch(FetchDescriptor<ScheduledWorkout>()) where schedule.plannedDate.startOfDay == today {
            modelContext.delete(schedule)
        }
        let template = WorkoutTemplate(name: "个人名称验证", weekday: today.weekdayNumber,
            isActive: false, isOneOff: true, plannedForDate: today)
        modelContext.insert(template)
        var scheduledItems = artwork ? Array(items.suffix(1)) : Array(items.prefix(2))
        if detailed && CommandLine.arguments.contains("--ui-testing-exercise-technique") {
            let rearFlyID = UUID(uuidString: "67518BD0-1C2E-464C-8753-EB48E62581DB")!
            let exercise = catalog.first(where: { $0.id == rearFlyID })
                ?? Exercise(id: rearFlyID, name: "绳索反向飞鸟", muscleGroup: "肩部", equipment: "龙门架", isBuiltIn: false)
            if !catalog.contains(where: { $0.id == rearFlyID }) { modelContext.insert(exercise) }
            scheduledItems.append(exercise)
        }
        let planned = scheduledItems.enumerated().map { order, exercise in
            let count = detailed && order == 0 ? 4 : 1
            let weight = detailed && order == 0 ? 20.0 : (order == 0 ? 12.5 : 20)
            let row = TemplateExercise(templateID: template.id, exerciseID: exercise.id, order: order,
                targetSets: count, minReps: 8, maxReps: detailed ? 14 : 8, targetWeight: weight, restSeconds: 90)
            let plans = detailed && order == 0 ? [(20.0, 14), (25.0, 12), (30.0, 10), (30.0, 8)].enumerated().map { index, pair in
                WorkoutSetPlan(weight: pair.0, reps: pair.1, weightSide: .unknown, repsSide: .single,
                    prescription: WorkoutSetPrescription(label: "工作组\(index + 1)", repsLower: pair.1,
                        repsUpper: pair.1, rirLower: index == 0 ? 2 : 1, rirUpper: 2,
                        restLowerSeconds: 60, restUpperSeconds: 90))
            } : row.plannedSets
            row.plannedSets = plans
            modelContext.insert(row)
            let notes = detailed && order == 0
                ? "站姿原机原kg数值，不迁移坐姿机重量；旧两种侧别仍unknown。本周前瞻性定义每侧次数，左右完成算1组，不将原机数字换算为左右总和。\n专项准备：站姿原机轻一档每侧5–6次，含换边。\n最后一条：真实余力不从目标复制。"
                : "原始动作备注"
            return ScheduledWorkoutExerciseSnapshot(exerciseID: exercise.id, exerciseName: exercise.name,
                muscleGroup: exercise.muscleGroup, equipment: exercise.equipment, exerciseNotes: notes,
                referenceURL: "", volumeUnit: .kilogram, order: order, targetSets: count, minReps: 8, maxReps: detailed ? 14 : 8,
                targetWeight: weight, restSeconds: 90, plannedSets: plans,
                planPattern: .fixed, patternSource: .exerciseOverride)
        }
        modelContext.insert(ScheduledWorkout(templateID: template.id, templateName: template.name,
            plannedDate: today, isManuallyScheduled: true, planSnapshot: planned))
        let past = Calendar.current.date(byAdding: .day, value: -1, to: today)!
        let history = WorkoutSession(templateName: "个人名称历史", plannedDate: past, startedAt: past,
            completedAt: past.addingTimeInterval(600), status: .completed)
        modelContext.insert(history)
        let original = items[0]
        let snapshot = SessionExercise(sessionID: history.id, exerciseID: original.id, exerciseName: original.name,
            order: 0, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 12.5, restSeconds: 90,
            muscleGroup: original.muscleGroup, exerciseNotes: "原始历史备注", volumeUnit: .kilogram,
            equipmentSnapshot: original.equipment)
        modelContext.insert(snapshot)
        let actuals = detailed ? [(20.0, 14), (25.0, 12), (30.0, 10), (35.0, 6)] : [(12.5, 8)]
        for (index, actual) in actuals.enumerated() {
            let log = SetLog(sessionID: history.id, sessionExerciseID: snapshot.id, exerciseID: original.id,
                setNumber: index + 1, targetWeight: actual.0, targetReps: actual.1,
                actualWeight: actual.0, actualReps: actual.1, rir: nil, isCompleted: true,
                completedAt: past.addingTimeInterval(600))
            if detailed { log.actualWeightSide = .unknown; log.actualRepsSide = .unknown }
            modelContext.insert(log)
        }
        try modelContext.save()
    }

    @MainActor
    func prepareUITestShortRestFixtureIfRequested() throws {
        guard CommandLine.arguments.contains("--ui-testing-short-rest") else { return }
        let items = try modelContext.fetch(FetchDescriptor<TemplateExercise>())
        items.forEach { $0.restSeconds = 5 }
        try modelContext.save()
    }

    @MainActor
    func prepareUITestLongExerciseNotesFixtureIfRequested() throws {
        guard CloudSyncRuntime.isUITesting,
              !CloudSyncRuntime.usesPersistentUITestStore,
              CommandLine.arguments.contains("--ui-testing-long-exercise-notes") else { return }
        guard let exercise = try modelContext.fetch(FetchDescriptor<Exercise>())
            .first(where: { $0.name == "杠铃卧推" }) else { return }
        exercise.notes = """
        训练说明测试夹具，仅用于验证完整说明可读。
        第一组保留约三次规范动作余力，先确认当天舒适度。
        本周不做力竭、递减组或额外重握力收尾。
        复合动作充分休息，不用极短休息牺牲动作质量。
        酒店器械不足时可以省去动作，不为凑组数重复堆量。
        跳绳只能替代有氧，不能算完成背部力量训练。
        最后一条：左肘疼痛逐组增加时停止该动作，手臂训练可以省去，不补组。
        """
        // This explicit, in-memory UI fixture must match the already frozen day plan.
        let schedules = try modelContext.fetch(FetchDescriptor<ScheduledWorkout>())
        for schedule in schedules where schedule.status == .planned && schedule.plannedDate.isSameDay(as: .now) {
            var snapshot = schedule.planSnapshot
            for index in snapshot.indices where snapshot[index].exerciseID == exercise.id {
                snapshot[index].exerciseNotes = exercise.notes
            }
            schedule.planSnapshot = snapshot
        }
        try modelContext.save()
    }

    @MainActor
    func prepareUITestHistoryFixtureIfRequested() throws {
        guard CommandLine.arguments.contains("--ui-testing-history") else { return }
        let sessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>())
        guard !sessions.contains(where: { $0.importIdentifier == "ui-test-history-detail" }) else {
            return
        }
        guard let exercise = try modelContext.fetch(FetchDescriptor<Exercise>())
            .first(where: { $0.name == "杠铃卧推" }) else {
            return
        }

        let completedAt = Date.now
        let startedAt = completedAt.addingTimeInterval(-3_600)
        let session = WorkoutSession(
            templateName: "历史详情验证",
            plannedDate: startedAt,
            startedAt: startedAt,
            completedAt: completedAt,
            status: .completed,
            notes: "用于验证历史详情导航和逐组内容",
            importIdentifier: "ui-test-history-detail"
        )
        let snapshot = SessionExercise(
            sessionID: session.id,
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            order: 0,
            targetSets: 2,
            minReps: 8,
            maxReps: 12,
            targetWeight: 40,
            restSeconds: 90,
            muscleGroup: exercise.muscleGroup,
            exerciseNotes: exercise.notes,
            volumeUnit: exercise.volumeUnit,
            performanceNotes: "肩胛稳定",
            feeling: .hard
        )
        modelContext.insert(session)
        modelContext.insert(snapshot)
        for setNumber in 1...2 {
            modelContext.insert(
                SetLog(
                    sessionID: session.id,
                    sessionExerciseID: snapshot.id,
                    exerciseID: exercise.id,
                    setNumber: setNumber,
                    targetWeight: 40,
                    targetReps: 10,
                    actualWeight: 40,
                    actualReps: 10,
                    rir: 2,
                    isCompleted: true,
                    completedAt: completedAt
                )
            )
        }
        try modelContext.save()
    }

    @MainActor
    func prepareUITestSeatedDipFixtureIfRequested() throws {
        guard CloudSyncRuntime.isUITesting, CloudSyncRuntime.isTesting,
              CommandLine.arguments.contains("--ui-testing-seated-dip") else { return }
        let exercises = try modelContext.fetch(FetchDescriptor<Exercise>())
        guard !exercises.contains(where: { $0.approvedCanonicalID == "machine_triceps_press" }) else {
            return
        }
        // Exercise the real confirmed merge, not a hand-crafted archived row.
        modelContext.insert(Exercise(name: "三头下压机", muscleGroup: "手臂", equipment: "器械", isBuiltIn: false))
        modelContext.insert(Exercise(name: "seated dip", muscleGroup: "手臂", equipment: "器械", isBuiltIn: false))
        try ExerciseCatalogService.consolidateConfirmedAliases(in: modelContext)
        try modelContext.save()
    }

    @MainActor
    func prepareUITestHistoryPrefillFixtureIfRequested() throws {
        guard CloudSyncRuntime.isUITesting, CloudSyncRuntime.isTesting,
              !CloudSyncRuntime.usesPersistentUITestStore,
              CommandLine.arguments.contains("--ui-testing-history-prefill") else { return }
        let sessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>())
        guard !sessions.contains(where: { $0.importIdentifier == "ui-test-history-prefill" }),
              let exercise = try modelContext.fetch(FetchDescriptor<Exercise>())
                .first(where: { $0.name == "杠铃卧推" }) else { return }

        // Only an explicitly requested, isolated in-memory UI test gets this
        // compatible completed history. Production and persistent stores never do.
        let unknownBasis = CommandLine.arguments.contains("--ui-testing-history-unknown-basis")
        let completedAt = Date.now.addingDays(-60)
        let startedAt = completedAt.addingTimeInterval(-3_600)
        let session = WorkoutSession(
            templateName: "历史预填验证",
            plannedDate: startedAt,
            startedAt: startedAt,
            completedAt: completedAt,
            status: .completed,
            importIdentifier: "ui-test-history-prefill"
        )
        let snapshot = SessionExercise(
            sessionID: session.id,
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            order: 0,
            targetSets: 4,
            minReps: 12,
            maxReps: 12,
            targetWeight: 25,
            restSeconds: 90,
            muscleGroup: exercise.muscleGroup,
            volumeUnit: exercise.volumeUnit,
            equipmentSnapshot: unknownBasis ? "未记录" : exercise.equipment
        )
        modelContext.insert(session)
        modelContext.insert(snapshot)
        for setNumber in 1...4 {
            modelContext.insert(SetLog(
                sessionID: session.id,
                sessionExerciseID: snapshot.id,
                exerciseID: exercise.id,
                setNumber: setNumber,
                targetWeight: 25,
                targetReps: 12,
                actualWeight: 25,
                actualReps: 12,
                rir: 2,
                isCompleted: true,
                completedAt: completedAt,
                targetWeightSide: .bilateral,
                targetRepsSide: .bilateral,
                actualWeightSide: unknownBasis ? .unknown : .bilateral,
                actualRepsSide: unknownBasis ? .unknown : .bilateral
            ))
        }
        if CommandLine.arguments.contains("--ui-testing-history-newer-unknown") {
            let date = Date.now.addingDays(-1)
            let recent = WorkoutSession(templateName: "较新原始记录", plannedDate: date,
                startedAt: date, completedAt: date.addingTimeInterval(600), status: .completed)
            let recentExercise = SessionExercise(sessionID: recent.id, exerciseID: exercise.id,
                exerciseName: exercise.name, order: 0, targetSets: 1, minReps: 6, maxReps: 6,
                targetWeight: 31.25, restSeconds: 90, volumeUnit: exercise.volumeUnit,
                equipmentSnapshot: "未记录")
            modelContext.insert(recent); modelContext.insert(recentExercise)
            modelContext.insert(SetLog(sessionID: recent.id, sessionExerciseID: recentExercise.id,
                exerciseID: exercise.id, setNumber: 1, targetWeight: 31.25, targetReps: 6,
                actualWeight: 31.25, actualReps: 6, isCompleted: true, completedAt: recent.completedAt,
                actualWeightSide: .unknown, actualRepsSide: .unknown))
        }

        let isPlanFirst = CommandLine.arguments.contains("--ui-testing-plan-first")
        let today = Date.now.startOfDay
        let schedules = try modelContext.fetch(FetchDescriptor<ScheduledWorkout>())
        if let todaySchedule = schedules.first(where: { $0.plannedDate.isSameDay(as: today) }) {
            let templateID = todaySchedule.templateID
            let templateItems = try modelContext.fetch(FetchDescriptor<TemplateExercise>(
                predicate: #Predicate { $0.templateID == templateID },
                sortBy: [SortDescriptor(\.order)]
            ))
            if !isPlanFirst, let benchItem = templateItems.first(where: { $0.exerciseID == exercise.id }) {
                let newerUnknown = CommandLine.arguments.contains("--ui-testing-history-newer-unknown")
                let fallbackPlans: [WorkoutSetPlan] = newerUnknown
                    ? [
                        WorkoutSetPlan(weight: 0, reps: 8, actualDefaultPolicy: .blank),
                        WorkoutSetPlan(weight: 40, reps: 8, actualDefaultPolicy: .plan),
                        WorkoutSetPlan(weight: 40, reps: 8, actualDefaultPolicy: .plan)
                    ]
                    : (0..<3).map { _ in WorkoutSetPlan(weight: 0, reps: 8, actualDefaultPolicy: .blank) }
                benchItem.targetWeight = newerUnknown ? 40 : 0
                benchItem.plannedSets = fallbackPlans
                var snap = todaySchedule.planSnapshot
                for idx in snap.indices where snap[idx].exerciseID == exercise.id {
                    snap[idx].targetWeight = benchItem.targetWeight
                    snap[idx].plannedSets = fallbackPlans
                }
                todaySchedule.planSnapshot = snap
            }
            if isPlanFirst {
                let allExercises = try modelContext.fetch(FetchDescriptor<Exercise>())
                let deadBug: Exercise
                if let existing = allExercises.first(where: { $0.name == "死虫式" }) {
                    existing.volumeUnit = .count
                    deadBug = existing
                } else {
                    deadBug = Exercise(name: "死虫式", muscleGroup: "核心", equipment: "自重",
                        isBuiltIn: false, notes: "每侧分别完成", volumeUnit: .count)
                    modelContext.insert(deadBug)
                }
                let deadBugPlans = (0..<4).map { _ in
                    WorkoutSetPlan(weight: 0, reps: 10, weightSide: .unknown, repsSide: .single, actualDefaultPolicy: .blank)
                }
                if !templateItems.contains(where: { $0.exerciseID == deadBug.id }) {
                    let nextOrder = (templateItems.map(\.order).max() ?? -1) + 1
                    modelContext.insert(TemplateExercise(templateID: templateID, exerciseID: deadBug.id,
                        order: nextOrder, targetSets: 4, minReps: 10, maxReps: 10, targetWeight: 0,
                        restSeconds: 60, plannedSets: deadBugPlans))
                    var snap = todaySchedule.planSnapshot
                    snap.append(ScheduledWorkoutExerciseSnapshot(exerciseID: deadBug.id, exerciseName: deadBug.name,
                        muscleGroup: deadBug.muscleGroup, equipment: deadBug.equipment, exerciseNotes: deadBug.notes,
                        referenceURL: deadBug.referenceURL, volumeUnit: .count, order: nextOrder,
                        targetSets: 4, minReps: 10, maxReps: 10, targetWeight: 0, restSeconds: 60,
                        plannedSets: deadBugPlans, planPattern: .fixed, patternSource: .dayDefault))
                    todaySchedule.planSnapshot = snap
                }
                let deadBugSnapshot = SessionExercise(sessionID: session.id, exerciseID: deadBug.id,
                    exerciseName: deadBug.name, order: 1, targetSets: 4, minReps: 16, maxReps: 16,
                    targetWeight: 0, restSeconds: 60, muscleGroup: deadBug.muscleGroup,
                    volumeUnit: .count, equipmentSnapshot: deadBug.equipment)
                modelContext.insert(deadBugSnapshot)
                for setNumber in 1...4 {
                    modelContext.insert(SetLog(sessionID: session.id, sessionExerciseID: deadBugSnapshot.id,
                        exerciseID: deadBug.id, setNumber: setNumber, targetWeight: 0, targetReps: 16,
                        actualWeight: 0, actualReps: 16, isCompleted: true, completedAt: completedAt,
                        targetWeightSide: .unknown, targetRepsSide: .bilateral,
                        actualWeightSide: .unknown, actualRepsSide: .bilateral))
                }
            }
        }
        try modelContext.save()
    }

    @MainActor
    func prepareUITestIsometricSecondsFixtureIfRequested() throws {
        guard CommandLine.arguments.contains("--ui-testing-isometric-seconds") else { return }

        let exercises = try modelContext.fetch(FetchDescriptor<Exercise>())
        let exercise: Exercise
        if let existing = exercises.first(where: { $0.name == "UI 等长平板支撑" }) {
            existing.volumeUnit = .second
            exercise = existing
        } else {
            exercise = Exercise(
                name: "UI 等长平板支撑",
                muscleGroup: "核心",
                equipment: "自重",
                isBuiltIn: false,
                notes: "按组记录保持秒数",
                volumeUnit: .second
            )
            modelContext.insert(exercise)
        }

        let sessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>())
        if !sessions.contains(where: { $0.importIdentifier == "ui-test-isometric-active" }) {
            let activeSession = WorkoutSession(
                templateName: "等长训练进行中",
                plannedDate: .now,
                startedAt: .now,
                status: .inProgress,
                importIdentifier: "ui-test-isometric-active"
            )
            let activeSnapshot = SessionExercise(
                sessionID: activeSession.id,
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                order: 0,
                targetSets: 2,
                minReps: 30,
                maxReps: 45,
                targetWeight: 0,
                restSeconds: 60,
                muscleGroup: exercise.muscleGroup,
                exerciseNotes: exercise.notes,
                volumeUnit: .second
            )
            modelContext.insert(activeSession)
            modelContext.insert(activeSnapshot)
            for (index, seconds) in [45, 30].enumerated() {
                modelContext.insert(SetLog(
                    sessionID: activeSession.id,
                    sessionExerciseID: activeSnapshot.id,
                    exerciseID: exercise.id,
                    setNumber: index + 1,
                    targetWeight: 0,
                    targetReps: seconds,
                    actualWeight: 0,
                    actualReps: seconds
                ))
            }
        }

        if !sessions.contains(where: { $0.importIdentifier == "ui-test-isometric-history" }) {
            let completedAt = Date.now.addingTimeInterval(-3_600)
            let startedAt = completedAt.addingTimeInterval(-600)
            let historySession = WorkoutSession(
                templateName: "等长训练历史验证",
                plannedDate: startedAt,
                startedAt: startedAt,
                completedAt: completedAt,
                status: .completed,
                notes: "秒数历史应与 kg 分开",
                importIdentifier: "ui-test-isometric-history"
            )
            let historySnapshot = SessionExercise(
                sessionID: historySession.id,
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                order: 0,
                targetSets: 2,
                minReps: 30,
                maxReps: 45,
                targetWeight: 0,
                restSeconds: 60,
                muscleGroup: exercise.muscleGroup,
                exerciseNotes: exercise.notes,
                volumeUnit: .second
            )
            modelContext.insert(historySession)
            modelContext.insert(historySnapshot)
            for (index, seconds) in [45, 30].enumerated() {
                modelContext.insert(SetLog(
                    sessionID: historySession.id,
                    sessionExerciseID: historySnapshot.id,
                    exerciseID: exercise.id,
                    setNumber: index + 1,
                    targetWeight: 0,
                    targetReps: seconds,
                    actualWeight: 0,
                    actualReps: seconds,
                    rir: 2,
                    isCompleted: true,
                    completedAt: completedAt
                ))
            }
        }

        try modelContext.save()
    }

    @MainActor
    func prepareUITestProgressFixtureIfRequested() throws {
        guard CommandLine.arguments.contains("--ui-testing-progress") else { return }

        let availableExercises = try modelContext.fetch(FetchDescriptor<Exercise>())
        guard let fixtureExercise = availableExercises.first(where: { $0.name == "杠铃卧推" })
                ?? availableExercises.first else {
            return
        }

        var calendar = Calendar.current
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        guard let currentWeek = calendar.dateInterval(of: .weekOfYear, for: .now),
              let currentMonth = calendar.dateInterval(of: .month, for: .now),
              let previousMonthDate = calendar.date(byAdding: .month, value: -1, to: currentMonth.start),
              let previousMonth = calendar.dateInterval(of: .month, for: previousMonthDate) else {
            return
        }
        let today = calendar.startOfDay(for: .now)
        let dayOfMonth = calendar.component(.day, from: today)
        let earlierMonthDay = currentMonth.start.addingDays(min(9, max(0, dayOfMonth - 1)))

        let fixtures: [(String, Date, Int, Double)] = [
            ("本周推训练", currentWeek.start, 46, 50),
            ("本周拉训练", today, 52, 65),
            ("本月腿训练", earlierMonthDay, 58, 80),
            ("上周同期训练", currentWeek.start.addingDays(-7), 50, 70),
            ("上月同期训练", previousMonth.start.addingDays(8), 55, 75)
        ]

        for (index, fixture) in fixtures.enumerated() {
            let baseStartedAt = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: fixture.1)
                ?? fixture.1
            let startedAt = fixture.0 == "本周拉训练"
                ? baseStartedAt.addingTimeInterval(2 * 3_600)
                : baseStartedAt
            let completedAt = startedAt.addingTimeInterval(Double(fixture.2 * 60))
            let session = WorkoutSession(
                templateName: fixture.0,
                plannedDate: startedAt,
                startedAt: startedAt,
                completedAt: completedAt,
                status: .completed,
                importIdentifier: "ui-test-progress-\(index)"
            )
            modelContext.insert(session)

            let snapshot = SessionExercise(
                sessionID: session.id,
                exerciseID: fixtureExercise.id,
                exerciseName: fixtureExercise.name,
                order: 0,
                targetSets: 4,
                minReps: 8,
                maxReps: 12,
                targetWeight: fixture.3,
                restSeconds: fixtureExercise.defaultRestSeconds,
                muscleGroup: fixtureExercise.muscleGroup,
                exerciseNotes: fixtureExercise.notes,
                volumeUnit: fixtureExercise.volumeUnit
            )
            modelContext.insert(snapshot)

            for setNumber in 1...4 {
                modelContext.insert(SetLog(
                    sessionID: session.id,
                    sessionExerciseID: snapshot.id,
                    exerciseID: fixtureExercise.id,
                    setNumber: setNumber,
                    targetWeight: fixture.3,
                    targetReps: 10,
                    actualWeight: fixture.3,
                    actualReps: 10,
                    rir: 2,
                    isCompleted: true,
                    completedAt: completedAt
                ))
            }
        }

        for offset in 0..<8 {
            guard let date = calendar.date(byAdding: .day, value: offset - 7, to: today) else { continue }
            modelContext.insert(
                BodyMeasurement(
                    date: calendar.date(bySettingHour: 7, minute: 30, second: 0, of: date) ?? date,
                    weightKg: 83.4 + Double(offset) * 0.1,
                    source: offset == 2 ? .healthKit : .manual,
                    createdAt: date
                )
            )
        }

        try modelContext.save()
    }

    @MainActor
    func prepareUITestHomeFixtureIfRequested() throws {
        let arguments = CommandLine.arguments
        let wantsEmpty = arguments.contains("--ui-testing-home-empty")
        let wantsSingle = arguments.contains("--ui-testing-home-single-volume")
        let wantsSeven = arguments.contains("--ui-testing-home-seven-volumes")
        let wantsCompleted = arguments.contains("--ui-testing-home-completed")
        let wantsMenuStatus = arguments.contains("--ui-testing-home-menu-status")
        guard wantsEmpty || wantsSingle || wantsSeven || wantsCompleted || wantsMenuStatus else { return }

        try modelContext.fetch(FetchDescriptor<SetLog>()).forEach(modelContext.delete)
        try modelContext.fetch(FetchDescriptor<SessionExercise>()).forEach(modelContext.delete)
        try modelContext.fetch(FetchDescriptor<WorkoutSession>()).forEach(modelContext.delete)
        try modelContext.save()

        if wantsEmpty {
            try modelContext.fetch(FetchDescriptor<ScheduledWorkout>()).forEach(modelContext.delete)
            try modelContext.save()
            return
        }

        if wantsMenuStatus {
            let schedules = try modelContext.fetch(FetchDescriptor<ScheduledWorkout>())
            schedules.first(where: {
                $0.plannedDate.isSameDay(as: .now) && $0.status == .planned
            })?.templateName = "核心 + 腿部 · 当天菜单"
            try modelContext.save()
            // A named plan alone is unstarted; completed/volume combinations
            // deliberately continue into their explicit fixture below.
            if !wantsCompleted && !wantsSingle && !wantsSeven { return }
        }

        if wantsCompleted {
            let schedules = try modelContext.fetch(FetchDescriptor<ScheduledWorkout>())
            guard let schedule = schedules.first(where: {
                $0.plannedDate.isSameDay(as: .now) && $0.status == .planned
            }) else {
                return
            }
            let sessionID = try WorkoutService.start(schedule: schedule, in: modelContext)
            let session = try modelContext.fetch(FetchDescriptor<WorkoutSession>())
                .first { $0.id == sessionID }
            let logs = try modelContext.fetch(FetchDescriptor<SetLog>())
                .filter { $0.sessionID == sessionID }
            for log in logs {
                log.actualWeight = max(1, log.targetWeight)
                log.actualReps = max(1, log.targetReps)
                log.isCompleted = true
                log.completedAt = .now
            }
            session?.status = .completed
            session?.completedAt = .now
            schedule.status = .completed
            try modelContext.save()
            return
        }

        guard let exercise = try modelContext.fetch(FetchDescriptor<Exercise>())
            .first(where: { $0.volumeUnit == .kilogram }) else {
            return
        }
        let count = wantsSeven ? 7 : 1
        for offset in (0..<count).reversed() {
            let day = Date.now.startOfDay.addingDays(-offset)
            let startedAt = day.addingTimeInterval(10 * 60 * 60)
            let session = WorkoutSession(
                templateName: "首页容量夹具 \(offset)",
                plannedDate: day,
                startedAt: startedAt,
                completedAt: startedAt.addingTimeInterval(45 * 60),
                status: .completed,
                importIdentifier: "ui-test-home-volume-\(offset)"
            )
            let snapshot = SessionExercise(
                sessionID: session.id,
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                order: 0,
                targetSets: 1,
                minReps: 10,
                maxReps: 10,
                targetWeight: Double((count - offset) * 10),
                restSeconds: 90,
                muscleGroup: exercise.muscleGroup,
                volumeUnit: .kilogram
            )
            let log = SetLog(
                sessionID: session.id,
                sessionExerciseID: snapshot.id,
                exerciseID: exercise.id,
                setNumber: 1,
                targetWeight: snapshot.targetWeight,
                targetReps: 10,
                actualWeight: snapshot.targetWeight,
                actualReps: 10,
                isCompleted: true,
                completedAt: startedAt.addingTimeInterval(60)
            )
            modelContext.insert(session)
            modelContext.insert(snapshot)
            modelContext.insert(log)
        }
        try modelContext.save()
    }
}
#endif
