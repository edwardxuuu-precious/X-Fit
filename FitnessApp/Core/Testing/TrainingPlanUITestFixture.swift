#if DEBUG
import Foundation
import SwiftData

@MainActor
enum TrainingPlanUITestFixture {
    static func prepare(in context: ModelContext) throws {
        if CloudSyncRuntime.isUITesting, !CloudSyncRuntime.usesPersistentUITestStore,
           CommandLine.arguments.contains("--ui-testing-early-shift") {
            try prepareEarlyShift(in: context)
            return
        }
        if CloudSyncRuntime.isUITesting, !CloudSyncRuntime.usesPersistentUITestStore,
           CommandLine.arguments.contains("--ui-testing-editable-plan") {
            try prepareEditablePlan(in: context)
            return
        }
        if CloudSyncRuntime.isTesting, CloudSyncRuntime.isUITesting, !CloudSyncRuntime.usesPersistentUITestStore,
           CommandLine.arguments.contains("--ui-testing-same-day-workouts") {
            for row in try context.fetch(FetchDescriptor<ScheduledWorkout>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<WorkoutSession>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<JumpRopeEntry>()) { context.delete(row) }
            let exercise = Exercise(name: "隔离测试深蹲", muscleGroup: "腿部", equipment: "杠铃")
            context.insert(exercise); try context.save()
            let input = DailyPlanExerciseInput(exerciseID: exercise.id, plannedSets: [.init(weight: 20, reps: 8)],
                planPattern: .fixed, patternSource: .exerciseOverride, restSeconds: 90)
            _ = try DailyPlanService.append(on: .now, muscleGroups: ["腿部"], exercises: [input], in: context)
            if CommandLine.arguments.contains("--ui-testing-same-day-two-strength") {
                _ = try DailyPlanService.append(on: .now, muscleGroups: ["腿部"], exercises: [input], in: context)
            }
            _ = try CardioWorkoutService.append(date: .now, exerciseID: CardioWorkoutService.outdoorCyclingID,
                name: nil, targetSeconds: nil, in: context)
            TrainingDateSelection.shared.select(localDay: TrainingLocalDate.key(.now))
            return
        }
        if CommandLine.arguments.contains("--ui-testing-back-core-artwork") {
            guard CloudSyncRuntime.isTesting, CloudSyncRuntime.isUITesting,
                  !CloudSyncRuntime.usesPersistentUITestStore else { return }
            try prepareBackCoreArtwork(in: context)
            return
        }
        if CommandLine.arguments.contains("--ui-testing-rope-ui")
            || CommandLine.arguments.contains("--ui-testing-rope-ui-completed") {
            try prepareRopeUI(in: context)
            return
        }
        if CloudSyncRuntime.isUITesting, !CloudSyncRuntime.usesPersistentUITestStore,
           CommandLine.arguments.contains("--ui-testing-bodyweight-recording") {
            if try context.fetch(FetchDescriptor<Exercise>()).allSatisfy({ $0.name != "举腿" }) {
                context.insert(Exercise(name: "举腿", muscleGroup: "核心", equipment: "自重",
                    isBuiltIn: false, volumeUnit: .bodyweight))
            }
            if CommandLine.arguments.contains("--ui-testing-bodyweight-with-snapshot"),
               try context.fetch(FetchDescriptor<BodyMeasurement>()).isEmpty {
                context.insert(BodyMeasurement(date: Date.now.startOfDay.addingDays(-1), weightKg: 72.5))
            }
            try context.save()
        }
        guard CloudSyncRuntime.isTesting, CommandLine.arguments.contains("--ui-testing-coach-loop") else { return }
        guard try context.fetch(FetchDescriptor<WorkoutSession>()).allSatisfy({ $0.importIdentifier != "coach-ui-fixture" }) else { return }
        if CommandLine.arguments.contains("--ui-testing-home-plan-week"), CloudSyncRuntime.isUITesting,
           !CloudSyncRuntime.usesPersistentUITestStore {
            if CommandLine.arguments.contains("--ui-testing-saved-plan-rows") {
                try prepareSavedPlanRows(in: context)
            } else {
                try prepareHomePlanWeek(in: context)
            }
            return
        }
        let day = Date.now.startOfDay.addingDays(-2)
        var preference = TrainingPreferenceSnapshot.confirmed
        preference.revisionCode = "TP-COACH-UI"
        _ = try TrainingPreferenceService.append(snapshot: preference, effectiveAt: day.addingDays(-1), reason: "隔离UI测试", in: context)
        let session = WorkoutSession(templateName: "下肢综合 · 隔离测试", plannedDate: day,
            startedAt: day.addingTimeInterval(8 * 3600), completedAt: day.addingTimeInterval(9 * 3600),
            status: .completed, importIdentifier: "coach-ui-fixture")
        context.insert(session)
        for (order, values) in [("测试腿举", 4, 60.0), ("测试腿屈伸", 3, 30.0)].enumerated() {
            let exercise = Exercise(name: values.0, muscleGroup: "腿部", equipment: "隔离测试器械")
            context.insert(exercise)
            let plans = (0..<values.1).map { _ in
                WorkoutSetPlan(weight: values.2, reps: 10, weightSide: .single, repsSide: .bilateral,
                    actualDefaultPolicy: .blank, prescription: WorkoutSetPrescription(label: "工作组", repsLower: 10, repsUpper: 12,
                        rirLower: 2, rirUpper: 3, restLowerSeconds: 90, restUpperSeconds: 120))
            }
            let item = SessionExercise(sessionID: session.id, exerciseID: exercise.id, exerciseName: exercise.name,
                order: order, targetSets: plans.count, minReps: 10, maxReps: 12, targetWeight: values.2,
                restSeconds: 120, muscleGroup: exercise.muscleGroup, plannedSets: plans, equipmentSnapshot: exercise.equipment)
            context.insert(item)
            for (index, _) in plans.enumerated() {
                context.insert(SetLog(sessionID: session.id, sessionExerciseID: item.id, exerciseID: exercise.id,
                    setNumber: index + 1, targetWeight: values.2, targetReps: 10, actualWeight: values.2 + 5,
                    actualReps: 10, isCompleted: true, completedAt: day.addingTimeInterval(Double(8 * 3600 + index * 120)),
                    targetWeightSide: .single, targetRepsSide: .bilateral, actualEntrySource: .manual))
            }
        }
        try context.save()
        let meal = MealEntry(mealType: .lunch, name: "隔离示例餐食", calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
        meal.nutritionKnown = false
        context.insert(meal)
        if CommandLine.arguments.contains("--ui-testing-home-timeline") {
            // This fixture runs only in the explicitly gated, isolated UI-test store.
            for schedule in try context.fetch(FetchDescriptor<ScheduledWorkout>())
                where TrainingScheduleDate.localDay(schedule) > TrainingLocalDate.key(.now) {
                context.delete(schedule)
            }
            for (offset, name) in ["固定单车 · 稳定有氧35分钟 · R1", "背部＋二头 · R2建议预填 · 22组", "椭圆机 · 稳定有氧40分钟 · R1"].enumerated() {
                let plannedDate = Date.now.startOfDay.addingDays(offset + 1)
                let schedule = ScheduledWorkout(templateID: UUID(), templateName: name, plannedDate: plannedDate)
                schedule.plannedLocalDay = TrainingLocalDate.key(plannedDate)
                schedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
                context.insert(schedule)
            }
        }
        try context.save()
        if CommandLine.arguments.contains("--ui-testing-cardio-menu") {
            // Keep this case about one chosen cardio plan, rather than the seed's same-day strength plan.
            for existing in try context.fetch(FetchDescriptor<ScheduledWorkout>())
                where TrainingScheduleDate.localDay(existing) == TrainingLocalDate.key(.now) && existing.status == .planned {
                context.delete(existing)
            }
            let exercise = Exercise(name: "固定单车", muscleGroup: "心肺", equipment: "单车", volumeUnit: .second)
            context.insert(exercise)
            let schedule = ScheduledWorkout(templateID: UUID(), templateName: "固定单车 · 稳定有氧35分钟 · R1",
                plannedDate: .now, planSnapshot: [.init(exerciseID: exercise.id, exerciseName: exercise.name,
                    muscleGroup: "心肺", equipment: "单车", exerciseNotes: "", referenceURL: "", volumeUnit: .second,
                    order: 0, targetSets: 1, minReps: 2_100, maxReps: 2_100, targetWeight: 0, restSeconds: 0,
                    plannedSets: [.init(weight: 0, reps: 2_100, actualDefaultPolicy: .blank)],
                    planPattern: .fixed, patternSource: .exerciseOverride)])
            context.insert(schedule); try context.save()
        }
        if CommandLine.arguments.contains("--ui-testing-date-menu") {
            // Legacy unknown ownership is deliberate. Only the isolated test store receives this row.
            context.insert(JumpRopeEntry(count: nil, durationSeconds: 480, date: .now))
            try context.save()
        }
        if CommandLine.arguments.contains("--ui-testing-superseded-menu") {
            try prepareSupersededMenu(in: context)
            return
        }
        if CommandLine.arguments.contains("--ui-testing-past-reschedule") {
            try preparePastReschedule(in: context)
            return
        }
        TrainingDateSelection.shared.select(localDay: TrainingLocalDate.key(
            CommandLine.arguments.contains("--ui-testing-home-timeline") ? .now : day))
    }

    private static func prepareEditablePlan(in context: ModelContext) throws {
        let firstID = UUID(uuidString: "EBAE7A90-2026-4118-8000-000000000001")!
        let catalogID = UUID(uuidString: "EB0E7A90-2026-4118-8000-000000000010")!
        let testsReplacementSets = CommandLine.arguments.contains("--ui-testing-plan-replacement-sets")
        let usesRealArtwork = CommandLine.arguments.contains("--ui-testing-real-artwork-plan")
        if testsReplacementSets {
            guard try context.fetch(FetchDescriptor<WorkoutSession>()).allSatisfy({ $0.templateName != "高翻历史样本" }) else { return }
        } else if usesRealArtwork {
            guard try context.fetch(FetchDescriptor<ScheduledWorkout>()).allSatisfy({ $0.templateName != "胸部" }) else { return }
        } else {
            guard try context.fetch(FetchDescriptor<Exercise>()).allSatisfy({ $0.id != catalogID }) else { return }
        }
        for row in try context.fetch(FetchDescriptor<SetLog>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<SessionExercise>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<WorkoutSession>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<JumpRopeEntry>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<ScheduledWorkout>()) { context.delete(row) }
        let today = Date.now.startOfDay
        let startsStrength = CommandLine.arguments.contains("--ui-testing-editable-plan-active")
        let showsStrengthOrder = CommandLine.arguments.contains("--ui-testing-strength-order")
        if testsReplacementSets {
            try prepareStrengthReplacement(on: today, in: context)
        } else if startsStrength || showsStrengthOrder {
            let exercise: Exercise
            let accessories: [Exercise]
            if usesRealArtwork {
                let existing = try context.fetch(FetchDescriptor<Exercise>())
                func resolve(_ idString: String, name: String, muscle: String, equipment: String) -> Exercise {
                    let id = UUID(uuidString: idString)!
                    if let hit = existing.first(where: { $0.id == id }) { return hit }
                    let created = Exercise(id: id, name: name, muscleGroup: muscle, equipment: equipment)
                    context.insert(created)
                    return created
                }
                exercise = resolve("270D5AE7-50F8-41ED-8A7E-8AE62576A607", name: "杠铃卧推", muscle: "胸部", equipment: "杠铃")
                accessories = showsStrengthOrder ? [
                    resolve("45E9FB98-22C0-42EC-A9F4-FF848B786F2C", name: "坐姿划船", muscle: "背部", equipment: "器械"),
                    resolve("0F843F55-D5D8-417A-B884-13D133D4CD27", name: "哑铃弯举", muscle: "手臂", equipment: "哑铃")
                ] : []
            } else {
                exercise = Exercise(id: catalogID, name: "验证卧推", muscleGroup: "胸部", equipment: "杠铃")
                context.insert(exercise)
                accessories = showsStrengthOrder ? [
                    Exercise(name: "验证划船", muscleGroup: "背部", equipment: "哑铃"),
                    Exercise(name: "验证弯举", muscleGroup: "二头", equipment: "哑铃")
                ] : []
                accessories.forEach { context.insert($0) }
            }
            try context.save()
            let input = DailyPlanExerciseInput(exerciseID: exercise.id, plannedSets: [
                .init(weight: 20, reps: 8, actualDefaultPolicy: .plan),
                .init(weight: 20, reps: 8, actualDefaultPolicy: .plan),
                .init(weight: 20, reps: 8, actualDefaultPolicy: .plan)
            ], planPattern: .fixed, restSeconds: 90)
            let accessoryInputs = zip(accessories, [25.0, 12.0]).map { accessory, weight in
                DailyPlanExerciseInput(exerciseID: accessory.id,
                    plannedSets: [.init(weight: weight, reps: 10, actualDefaultPolicy: .plan)],
                    planPattern: .fixed, restSeconds: 90)
            }
            let plan = try DailyPlanService.append(on: today, muscleGroups: ["胸部"],
                exercises: [input] + accessoryInputs, in: context)
            if startsStrength {
                let sessionID = try WorkoutService.start(schedule: plan, in: context)
                let rows = try context.fetch(FetchDescriptor<SetLog>()).filter {
                    $0.sessionID == sessionID && $0.exerciseID == exercise.id
                }
                if let completed = rows.first(where: { $0.setNumber == 1 }) {
                    completed.isCompleted = true
                    completed.completedAt = .now
                    completed.actualEntrySource = .manual
                }
                if let manual = rows.first(where: { $0.setNumber == 2 }) {
                    manual.actualWeight = 22.5
                    manual.actualEntrySource = .manual
                }
            }
        } else {
            let exercise = Exercise(id: catalogID, name: "轻松单车／椭圆机", muscleGroup: "心肺",
                equipment: "单车或椭圆机", volumeUnit: .second)
            context.insert(exercise)
            let secondID = UUID(uuidString: "EBAE7A90-2026-4118-8000-000000000002")!
            var plans = [(firstID, today, "固定单车连续骑行"),
                         (secondID, today.addingDays(1), "椭圆机连续训练")]
            if CommandLine.arguments.contains("--ui-testing-swap-design") {
                let otherTitles = [
                    "恢复单车 · 25 分钟", "稳态椭圆机 · Zone 2", "轻松骑行 · 30 分钟",
                    "低强度单车 · 20 分钟", "室内单车 · 耐力", "轻松椭圆机 · 30 分钟",
                    "间歇单车 · 40 分钟", "有氧恢复 · 椭圆机", "耐力单车 · 45 分钟", "恢复骑行 · 35 分钟"
                ]
                for (index, title) in otherTitles.enumerated() {
                    let id = UUID(uuidString: String(format: "EBAE7A90-2026-4118-8000-%012d", index + 3))!
                    plans.append((id, today.addingDays(index + 2), title))
                }
            }
            for (id, date, name) in plans {
                let template = WorkoutTemplate(name: name, weekday: date.weekdayNumber,
                    isActive: false, isOneOff: true, plannedForDate: date)
                let set = WorkoutSetPlan(weight: 0, reps: 2_400, actualDefaultPolicy: .blank)
                let item = TemplateExercise(templateID: template.id, exerciseID: exercise.id, order: 0, targetSets: 1,
                    minReps: 2_400, maxReps: 2_400, targetWeight: 0, restSeconds: 0, plannedSets: [set])
                let snapshot = ScheduledWorkoutExerciseSnapshot(id: item.id, exerciseID: exercise.id,
                    exerciseName: name, muscleGroup: "心肺", equipment: exercise.equipment,
                    exerciseNotes: "本次做\(name)。热身5分钟，主段30分钟，缓和5分钟。", referenceURL: "",
                    volumeUnit: .second, order: 0, targetSets: 1, minReps: 2_400, maxReps: 2_400, targetWeight: 0,
                    restSeconds: 0, plannedSets: [set], planPattern: .fixed, patternSource: .exerciseOverride)
                context.insert(template)
                context.insert(item)
                context.insert(ScheduledWorkout(id: id, templateID: template.id, templateName: name,
                    plannedDate: date, planSnapshot: [snapshot]))
            }
            let companion = WorkoutTemplate(name: "跳绳同日计划", weekday: today.weekdayNumber,
                isActive: false, isOneOff: true, plannedForDate: today)
            let rope = ScheduledWorkout(templateID: companion.id, templateName: companion.name, plannedDate: today)
            rope.jumpRopePlan = .init(targetCount: 300, activeSeconds: nil, elapsedSeconds: nil, notes: "间歇练习")
            context.insert(companion)
            context.insert(rope)
        }
        try context.save()
        TrainingDateSelection.shared.select(localDay: TrainingLocalDate.key(today))
    }

    private static func prepareStrengthReplacement(on today: Date, in context: ModelContext) throws {
        let rows: [(String, String, String, String, ExerciseVolumeUnit)] = [
            ("A5C2FC39-AF50-5B53-881D-F57155843020", "侧平板支撑", "核心", "自重", .second),
            ("8F3E774F-DFEB-43CA-8755-E12CBC23BEFA", "哈克深蹲", "腿部", "哈克深蹲机", .kilogram),
            ("78395A64-B293-4E9C-91BA-69A127F9DCAF", "哑铃深蹲硬拉", "腿部", "哑铃", .kilogram),
            ("56A219E5-1719-428A-B4BC-FE565C0A7B52", "悬垂举腿", "核心", "自重", .count),
            ("C1BB8E6C-AF6C-421A-8001-51F2CA873587", "腿弯举", "腿部", "器械", .kilogram),
            ("6286093F-FED4-44C2-974D-F10862BADA3C", "半蹲髋外展", "臀部", "固定器械", .kilogram),
            ("D4E29910-1279-4168-9874-D320084EA21E", "腿屈伸", "腿部", "器械", .kilogram),
            ("149213A9-C5E6-47AD-B567-03A15CFDA802", "杠铃地面提踵（待核对）", "小腿", "杠铃", .kilogram),
            ("5F2651A1-C333-4FC9-997B-22A507733072", "高翻", "腿部", "杠铃", .kilogram)
        ]
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let exercises = rows.map { idText, name, muscle, equipment, unit in
            let id = UUID(uuidString: idText)!
            if let row = catalog.first(where: { $0.id == id }) { return row }
            let row = Exercise(id: id, name: name, muscleGroup: muscle, equipment: equipment,
                defaultRestSeconds: name == "高翻" ? 180 : 90, volumeUnit: unit)
            context.insert(row)
            return row
        }
        try context.save()
        let plans = exercises.dropLast().map { exercise in
            let reps = exercise.volumeUnit == .second ? [20, 20, 20, 20] : [12, 10, 10, 8]
            let sets = reps.map {
                WorkoutSetPlan(weight: exercise.volumeUnit == .kilogram ? 20 : 0, reps: $0,
                    weightSide: .bilateral, repsSide: exercise.volumeUnit == .second ? .single : .bilateral,
                    actualDefaultPolicy: .plan)
            }
            return DailyPlanExerciseInput(exerciseID: exercise.id, plannedSets: sets, planPattern: .fixed,
                restSeconds: exercise.name == "哈克深蹲" ? 180 : 90)
        }
        _ = try DailyPlanService.append(on: today, muscleGroups: ["腿部", "核心"], exercises: plans, in: context)

        let clean = exercises[exercises.count - 1]
        let past = FatLossCalendar.date(2026, 11, 13)
        let session = WorkoutSession(templateName: "高翻历史样本", plannedDate: past,
            startedAt: past, completedAt: past.addingTimeInterval(2400), status: .completed)
        let snapshot = SessionExercise(sessionID: session.id, exerciseID: clean.id, exerciseName: clean.name,
            order: 0, targetSets: 8, minReps: 2, maxReps: 8, targetWeight: 30, restSeconds: 180,
            muscleGroup: clean.muscleGroup, volumeUnit: clean.volumeUnit, equipmentSnapshot: clean.equipment)
        context.insert(session)
        context.insert(snapshot)
        let cleanSets: [(Double, Int)] = [(10, 8), (15, 6), (20, 5), (25, 4), (30, 3), (30, 2), (25, 4), (15, 6)]
        for (index, values) in cleanSets.enumerated() {
            context.insert(SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: clean.id,
                setNumber: index + 1, targetWeight: values.0, targetReps: values.1,
                actualWeight: values.0, actualReps: values.1, isCompleted: true,
                completedAt: session.completedAt, actualWeightSide: .single, actualRepsSide: .bilateral,
                actualEntrySource: .manual))
        }
    }

    private static func prepareRopeUI(in context: ModelContext) throws {
        guard CloudSyncRuntime.isUITesting, !CloudSyncRuntime.usesPersistentUITestStore else { return }
        let scheduleID = UUID(uuidString: "B714AC20-A2D0-4F3F-9179-4F0111030001")!
        guard try context.fetch(FetchDescriptor<ScheduledWorkout>()).allSatisfy({ $0.id != scheduleID }) else { return }
        for row in try context.fetch(FetchDescriptor<SetLog>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<SessionExercise>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<WorkoutSession>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<JumpRopeEntry>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<ScheduledWorkout>()) { context.delete(row) }
        let today = Date.now.startOfDay
        let completed = CommandLine.arguments.contains("--ui-testing-rope-ui-completed")
        let template = WorkoutTemplate(id: UUID(uuidString: "B714AC20-A2D0-4F3F-9179-4F0111030000")!,
            name: "跳绳", weekday: today.weekdayNumber, isActive: false, isOneOff: true, plannedForDate: today)
        let schedule = ScheduledWorkout(id: scheduleID, templateID: template.id, templateName: template.name,
            plannedDate: today, status: completed ? .completed : .planned, isManuallyScheduled: true)
        schedule.plannedLocalDay = TrainingLocalDate.key(today)
        schedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
        schedule.jumpRopePlan = .init(targetCount: nil, activeSeconds: 450, elapsedSeconds: 1_800,
            notes: "Warm up 5 min 10 rounds jump 45 sec walk 45 sec cool down 10 min keep pace so you can speak short sentences stop for any ankle or knee discomfort count unknown do not estimate")
        context.insert(template)
        context.insert(schedule)
        if completed {
            let unknown = CommandLine.arguments.contains("--ui-testing-rope-ui-unknown")
            let entry = JumpRopeEntry(id: UUID(uuidString: "B714AC20-A2D0-4F3F-9179-4F0111030002")!,
                count: unknown ? nil : 1_600, date: today)
            entry.scheduledWorkoutID = schedule.id
            entry.recordedTimeKnown = false
            entry.trainingLocalDay = TrainingLocalDate.key(today)
            entry.trainingTimeZoneIdentifier = TimeZone.current.identifier
            context.insert(entry)
            if CommandLine.arguments.contains("--ui-testing-rope-ui-mixed") {
                let extra = JumpRopeEntry(id: UUID(uuidString: "B714AC20-A2D0-4F3F-9179-4F0111030003")!,
                    count: 1_200, date: today.addingTimeInterval(60))
                extra.trainingLocalDay = TrainingLocalDate.key(today)
                extra.trainingTimeZoneIdentifier = TimeZone.current.identifier
                context.insert(extra)
                context.insert(WorkoutSession(id: UUID(uuidString: "B714AC20-A2D0-4F3F-9179-4F0111030004")!,
                    templateName: "隔离力量记录", plannedDate: today, startedAt: today,
                    completedAt: today.addingTimeInterval(120), status: .completed))
            }
        }
        try context.save()
        TrainingDateSelection.shared.select(localDay: TrainingLocalDate.key(today))
    }

    private static func prepareHomePlanWeek(in context: ModelContext) throws {
        let today = Date.now.startOfDay
        let future = today.addingDays(7)
        for schedule in try context.fetch(FetchDescriptor<ScheduledWorkout>()) {
            context.delete(schedule)
        }
        let exercise = Exercise(name: "模板已修改动作", muscleGroup: "胸部", equipment: "器械")
        context.insert(exercise)
        let template = WorkoutTemplate(name: "后来修改的模板", weekday: 1)
        context.insert(template)
        context.insert(TemplateExercise(templateID: template.id, exerciseID: exercise.id, order: 0,
            targetSets: 1, minReps: 3, maxReps: 3, targetWeight: 99, restSeconds: 30))
        let plan = ScheduledWorkoutExerciseSnapshot(exerciseID: exercise.id, exerciseName: "保存的计划动作",
            muscleGroup: "胸部", equipment: "器械", exerciseNotes: "保存的备注", referenceURL: "", volumeUnit: .kilogram,
            order: 0, targetSets: 2, minReps: 8, maxReps: 10, targetWeight: 25, restSeconds: 90,
            plannedSets: [.init(weight: 25, reps: 8, weightSide: .single, repsSide: .bilateral),
                .init(weight: 20, reps: 10, weightSide: .single, repsSide: .bilateral)],
            planPattern: .fixed, patternSource: .exerciseOverride)
        let uncalibrated = ScheduledWorkoutExerciseSnapshot(exerciseID: exercise.id, exerciseName: "待校准负重动作",
            muscleGroup: "胸部", equipment: "器械", exerciseNotes: "当天热身后校准", referenceURL: "", volumeUnit: .kilogram,
            order: 1, targetSets: 1, minReps: 6, maxReps: 6, targetWeight: 0, restSeconds: 90,
            plannedSets: [.init(weight: 0, reps: 6, weightSide: .unknown, repsSide: .unknown, actualDefaultPolicy: .blank)],
            planPattern: .fixed, patternSource: .exerciseOverride)
        let targetDay = CommandLine.arguments.contains("--ui-testing-home-plan-start-today") ? today : future
        let schedule = ScheduledWorkout(templateID: template.id, templateName: "下周保存计划", plannedDate: targetDay,
            planSnapshot: CommandLine.arguments.contains("--ui-testing-saved-plan-cards") ? illustratedPlan() : [plan, uncalibrated])
        schedule.plannedLocalDay = TrainingLocalDate.key(targetDay)
        schedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
        context.insert(schedule)
        for offset in [-1, 1] {
            let empty = ScheduledWorkout(templateID: UUID(), templateName: "空计划", plannedDate: future.addingDays(offset))
            context.insert(empty)
        }
        if !CommandLine.arguments.contains("--ui-testing-home-plan-no-active") {
            let active = WorkoutSession(templateName: "其他日期活动训练", plannedDate: today.addingDays(-1),
                startedAt: today.addingDays(-1), status: .inProgress)
            context.insert(active)
            let item = SessionExercise(sessionID: active.id, exerciseID: exercise.id, exerciseName: "原会话保留动作",
                order: 0, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 10, restSeconds: 90)
            context.insert(item)
            context.insert(SetLog(sessionID: active.id, sessionExerciseID: item.id, exerciseID: exercise.id,
                setNumber: 1, targetWeight: 10, targetReps: 8, actualWeight: 12, actualReps: 9,
                isCompleted: true, actualEntrySource: .manual))
        }
        try context.save()
        TrainingDateSelection.shared.select(localDay: TrainingLocalDate.key(today))
    }

    private static func prepareSavedPlanRows(in context: ModelContext) throws {
        let today = Date.now.startOfDay
        let identities: [(id: String, name: String, equipment: String, targets: [(String, Int, Int)])] = [
            ("F9C538A3-5740-4740-99EB-87BBB50DDA97", "杠铃深蹲", "杠铃",
             [("每侧加片 35 kg", 12, 12), ("每侧加片 40 kg", 10, 10), ("每侧加片 45 kg", 8, 8), ("每侧加片 50 kg", 6, 6)]),
            ("906A3E8D-E6FF-4AD1-8BFC-E33B4F471675", "45° 腿举", "器械",
             [("每侧加片 80 kg", 14, 15), ("每侧加片 90 kg", 12, 12), ("每侧加片 100 kg", 10, 10), ("每侧加片 110 kg", 8, 8)]),
            ("4F3D5BFA-76EC-45B5-9FF3-F906AD58B945", "保加利亚单腿蹲", "哑铃",
             [("20 kg", 10, 12), ("22.5 kg", 10, 10), ("22.5 kg", 8, 10), ("25 kg", 8, 8)])
        ]
        for schedule in try context.fetch(FetchDescriptor<ScheduledWorkout>()) { context.delete(schedule) }
        let plan = identities.enumerated().map { order, identity in
            let perSide = order == 2
            let sets = identity.targets.enumerated().map { index, target in
                WorkoutSetPlan(weight: 0, reps: target.1, weightSide: .single,
                    repsSide: perSide ? .single : .bilateral, actualDefaultPolicy: .blank,
                    prescription: .init(label: "第 \(index + 1) 组", repsLower: target.1, repsUpper: target.2,
                        rirLower: 1, rirUpper: 2, restLowerSeconds: 90, restUpperSeconds: 105, effortCue: target.0))
            }
            return ScheduledWorkoutExerciseSnapshot(exerciseID: UUID(uuidString: identity.id)!, exerciseName: identity.name,
                muscleGroup: "腿部", equipment: identity.equipment,
                exerciseNotes: perSide ? "单手持一只哑铃，每侧分别完成。" : "", referenceURL: "",
                volumeUnit: .kilogram, order: order, targetSets: sets.count, minReps: sets.last!.reps,
                maxReps: sets.first!.reps, targetWeight: 0, restSeconds: 90,
                plannedSets: sets, planPattern: .fixed, patternSource: .exerciseOverride)
        }
        let schedule = ScheduledWorkout(templateID: UUID(), templateName: "下肢力量 · 隔离测试",
            plannedDate: today, status: .completed, planSnapshot: plan)
        schedule.plannedLocalDay = TrainingLocalDate.key(today)
        schedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
        context.insert(schedule)
        let exercise = plan[2]
        for (offset, weight, reps, scheduleID) in [(1, 24.0, 11, schedule.id as UUID?),
                                                   (24 * 7, 17.5, 9, nil), (0, 99.0, 15, nil)] {
            let start = Date.now.addingTimeInterval(Double(-offset * 3600 - 600))
            let session = WorkoutSession(scheduledWorkoutID: scheduleID, templateName: schedule.templateName,
                plannedDate: start, startedAt: start, completedAt: start.addingTimeInterval(300), status: .completed)
            context.insert(session)
            let snapshot = SessionExercise(sessionID: session.id, exerciseID: exercise.exerciseID,
                exerciseName: exercise.exerciseName, order: 0, targetSets: 4, minReps: 8, maxReps: 12,
                targetWeight: 0, restSeconds: 90, equipmentSnapshot: exercise.equipment)
            context.insert(snapshot)
            context.insert(SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: exercise.exerciseID,
                setNumber: 1, targetWeight: 20, targetReps: 10, actualWeight: weight, actualReps: reps,
                isCompleted: true, actualWeightSide: .single, actualRepsSide: .single, actualEntrySource: .manual))
        }
        try context.save()
        TrainingDateSelection.shared.select(localDay: TrainingLocalDate.key(today))
    }

    private static func prepareBackCoreArtwork(in context: ModelContext) throws {
        let scheduleID = UUID(uuidString: "D95B28AA-9A50-4A81-A866-FA0816180001")!
        guard try context.fetch(FetchDescriptor<ScheduledWorkout>()).allSatisfy({ $0.id != scheduleID }) else { return }
        let today = Date.now.startOfDay
        for schedule in try context.fetch(FetchDescriptor<ScheduledWorkout>()) { context.delete(schedule) }
        let template = WorkoutTemplate(name: "背部＋核心 · 插图隔离计划", weekday: today.weekdayNumber,
            isActive: false, isOneOff: true, plannedForDate: today)
        context.insert(template)
        let identities: [(id: String, name: String, savedName: String, equipment: String)] = [
            ("C79CFAC1-F36F-48B4-9414-CFD5DDBA36F5", "Dual Pulley Low Row", "双滑轮低位划船，背部主项", "未记录"),
            ("D500EAB2-975C-490E-8D9E-748ACC80005A", "Dual Pulley Pulldown", "双滑轮高位下拉，背阔肌", "未记录"),
            ("C49D988B-D665-4CD8-B7A2-7F317577A59C", "Barbell Row", "杠铃划船，背部辅助复合", "杠铃"),
            ("C7A8C101-5D38-4D2D-8BBF-3A7995E37815", "绳索直臂下压", "绳索直臂下压，背部孤立", "未记录"),
            ("1EBEFA22-ED39-450D-9CDE-4BFA81E25165", "负重罗马椅背伸", "负重罗马椅背伸", "罗马椅＋负重片"),
            ("22A76B09-D7F7-59E4-B23A-406B7F0ECC4D", "垫高绳索站姿侧屈", "垫高绳索站姿侧屈，侧腹", "龙门架"),
            ("195BA3AF-2C3E-43B2-84F5-89849FDA1009", "站姿水平伐木", "站姿水平伐木，侧腹与旋转", "龙门架"),
            ("20681EA9-73A6-4EE3-8DC8-4E157ACEB1D7", "举腿", "举腿", "自重")
        ]
        let existing = try context.fetch(FetchDescriptor<Exercise>())
        var snapshots: [ScheduledWorkoutExerciseSnapshot] = []
        for (index, identity) in identities.enumerated() {
            let id = UUID(uuidString: identity.id)!
            let unit: ExerciseVolumeUnit = index == 7 ? .bodyweight : .kilogram
            let muscle = index < 4 ? "背部" : "核心"
            let exercise = existing.first { $0.id == id } ?? Exercise(id: id, name: identity.name,
                muscleGroup: muscle, equipment: identity.equipment, isBuiltIn: false, volumeUnit: unit)
            if exercise.modelContext == nil { context.insert(exercise) }
            exercise.name = identity.name
            exercise.volumeUnit = unit
            exercise.isArchived = false
            let weight = unit == .bodyweight ? 0.0 : 20.0
            let sets = [10, 12].map { reps in
                WorkoutSetPlan(weight: weight, reps: reps, weightSide: .bilateral, repsSide: .bilateral,
                    actualDefaultPolicy: .blank, prescription: .init(label: "保存的插图测试目标",
                        repsLower: reps, repsUpper: reps, rirLower: 2, rirUpper: 3,
                        restLowerSeconds: 90, restUpperSeconds: 90))
            }
            context.insert(TemplateExercise(templateID: template.id, exerciseID: id, order: index,
                targetSets: sets.count, minReps: 10, maxReps: 12, targetWeight: weight,
                restSeconds: 90, plannedSets: sets))
            snapshots.append(ScheduledWorkoutExerciseSnapshot(exerciseID: id, exerciseName: identity.savedName,
                muscleGroup: muscle, equipment: identity.equipment,
                exerciseNotes: "隔离插图测试备注。保存的快照名称与当前动作库名称独立保留。", referenceURL: "",
                volumeUnit: unit, order: index, targetSets: sets.count, minReps: 10, maxReps: 12,
                targetWeight: weight, restSeconds: 90, plannedSets: sets,
                planPattern: .fixed, patternSource: .exerciseOverride))
        }
        let schedule = ScheduledWorkout(id: scheduleID, templateID: template.id, templateName: template.name,
            plannedDate: today, planSnapshot: snapshots)
        schedule.plannedLocalDay = TrainingLocalDate.key(today)
        schedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
        context.insert(schedule)
        try context.save()
        TrainingDateSelection.shared.select(localDay: TrainingLocalDate.key(today))
    }

    private static func illustratedPlan() -> [ScheduledWorkoutExerciseSnapshot] {
        let identities: [(String, String, String)] = [
            ("8C2B39A3-8F47-413E-BC5F-93EC3CB313DA", "史密斯卧推，胸部主项", "史密斯机"),
            ("62B7E172-C76F-4502-8643-87249F7199E3", "器械上斜卧推，上胸推举", "器械"),
            ("2FFA02FD-85F0-4938-A9C9-59A3561C241E", "坐姿飞鸟，胸部夹胸", "器械"),
            ("8DE3EE03-A5A3-4767-954B-333D4BD17332", "站姿绳索夹胸，胸部夹胸", "龙门架"),
            ("57E855E6-E0AB-46FB-AE88-AED4ABF9144B", "史密斯肩推，肩前束", "史密斯机"),
            ("785412EA-AC6A-4910-9942-8C3B2E380CB8", "坐姿哑铃侧平举，肩中束", "哑铃"),
            ("67518BD0-1C2E-464C-8753-EB48E62581DB", "绳索反向飞鸟，肩后束", "龙门架"),
            ("9BB12534-10A3-435D-BE9A-10A70ED0616F", "器械坐姿侧平举，肩中束", "器械")
        ]
        return identities.enumerated().map { index, identity in
            let rest = [0, 1, 4].contains(index) ? 90 : 50
            let sets = [14, 12, 10, 8].enumerated().map { setIndex, reps in
                WorkoutSetPlan(weight: index == 0 ? Double(25 + setIndex * 5) : 0, reps: reps,
                    weightSide: index == 0 ? .single : .unknown, repsSide: .bilateral, actualDefaultPolicy: .blank,
                    prescription: WorkoutSetPrescription(label: setIndex == 3 ? "本组后条件递减，安全换片时执行" : "保存的条件目标",
                        repsLower: reps, repsUpper: reps, rirLower: 1, rirUpper: 2,
                        restLowerSeconds: rest, restUpperSeconds: rest,
                        effortCue: "疼痛、动作不稳或异常疲劳时停止或调整"))
            }
            return ScheduledWorkoutExerciseSnapshot(exerciseID: UUID(uuidString: identity.0)!, exerciseName: identity.1,
                muscleGroup: index < 4 ? "胸部" : "肩部", equipment: identity.2,
                exerciseNotes: "隔离测试保存的完整备注。不能安全快速换片时跳过递减，不同时做两种强化。", referenceURL: "",
                volumeUnit: .kilogram, order: index, targetSets: 4, minReps: 8, maxReps: 14, targetWeight: 0,
                restSeconds: rest, plannedSets: sets, planPattern: .pyramidUp, patternSource: .exerciseOverride)
        }
    }

    private static func prepareSupersededMenu(in context: ModelContext) throws {
        guard CloudSyncRuntime.isTesting, CloudSyncRuntime.isUITesting,
              !CloudSyncRuntime.usesPersistentUITestStore else { return }
        let today = TrainingLocalDate.key(.now)
        let tomorrow = TrainingLocalDate.key(Date.now.addingDays(1))
        for row in try context.fetch(FetchDescriptor<ScheduledWorkout>())
            where [today, tomorrow].contains(TrainingScheduleDate.localDay(row)) {
            context.delete(row)
        }
        let loadHistory = CommandLine.arguments.contains("--ui-testing-superseded-load-history")
        let exercise = Exercise(name: loadHistory ? "隔离原计划推胸" : "隔离菜单跳绳",
            muscleGroup: loadHistory ? "胸部" : "心肺", equipment: loadHistory ? "隔离推胸机" : "跳绳",
            volumeUnit: loadHistory ? .kilogram : .second)
        context.insert(exercise); try context.save()
        guard let preference = try TrainingPreferenceService.current(in: context) else { return }
        let target = WorkoutSetPrescription(label: "计划目标", repsLower: loadHistory ? 8 : 600, repsUpper: loadHistory ? 8 : 600,
            rirLower: nil, rirUpper: nil, restLowerSeconds: 60, restUpperSeconds: 60)
        let draft = ConfirmedDailyPlanExercise(catalogExerciseID: exercise.id, catalogName: exercise.name,
            equipment: exercise.equipment, volumeUnit: exercise.volumeUnit, displayName: exercise.name,
            loadGuidance: loadHistory ? "同机原计划，实际留空" : "按秒数记录", notes: "仅隔离UI测试",
            plannedSets: loadHistory ? [
                .init(weight: 20, reps: 8, weightSide: .single, repsSide: .bilateral, actualDefaultPolicy: .blank, prescription: target),
                .init(weight: 25, reps: 8, weightSide: .bilateral, repsSide: .unknown, actualDefaultPolicy: .blank, prescription: target)
            ] : [.init(weight: 0, reps: 600, actualDefaultPolicy: .blank, prescription: target)])
        let source = "隔离UI测试的确认修订链，不是真实训练数据。"
        for (day, suffix) in [(today, "81"), (tomorrow, "82")] {
            let oldID = UUID(uuidString: "F53446EA-1488-43C4-93BD-C6842CCD" + suffix + "01")!
            let currentID = UUID(uuidString: "F53446EA-1488-43C4-93BD-C6842CCD" + suffix + "02")!
            let original = ConfirmedDailyTrainingPlanPacket(version: 1, id: oldID, localDay: day,
                timeZoneIdentifier: TimeZone.current.identifier, title: "旧菜单跳绳",
                preferenceRevisionCode: preference.revisionCode, confirmedAt: .now.addingTimeInterval(-60),
                confirmationReference: "ISOLATED-UI-SUPERSEDED", sourceMarkdown: source,
                sourceSHA256: ConfirmedTrainingPlanService.digest(Data(source.utf8)),
                guidance: "只用于菜单与来源保留回归", exercises: [draft])
            _ = try ConfirmedDailyTrainingPlanService.apply(expectedPreview:
                ConfirmedDailyTrainingPlanService.preview(original, in: context), in: context)
            var revision = original
            revision.id = currentID; revision.title = "当前菜单跳绳"
            revision.replacement = .init(scheduleID: oldID, packetSHA256: try ConfirmedTrainingPlanService.digest(original))
            _ = try ConfirmedDailyTrainingPlanService.apply(expectedPreview:
                ConfirmedDailyTrainingPlanService.preview(revision, in: context), in: context)
            if day == tomorrow {
                let old = try context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == oldID }!
                old.status = .planned
                try context.save()
            }
        }
        let template = WorkoutTemplate(name: "主动休息跳绳", weekday: Date.now.weekdayNumber, isActive: false, isOneOff: true)
        let voluntary = ScheduledWorkout(id: UUID(uuidString: "F53446EA-1488-43C4-93BD-C6842CCD8103")!,
            templateID: template.id, templateName: template.name, plannedDate: .now, isManuallyScheduled: true)
        voluntary.jumpRopePlan = .init(targetCount: 900, activeSeconds: nil, elapsedSeconds: nil, notes: "本人主动休息")
        context.insert(template); context.insert(voluntary); try context.save()
        _ = try ScheduleService.skipManaged(voluntary, reason: "本人主动休息", in: context)
        if CommandLine.arguments.contains("--ui-testing-superseded-actuals") {
            let oldID = UUID(uuidString: "F53446EA-1488-43C4-93BD-C6842CCD8101")!
            let actual = WorkoutSession(id: UUID(uuidString: "F53446EA-1488-43C4-93BD-C6842CCD8104")!,
                scheduledWorkoutID: oldID, templateName: "保留旧来源实际", plannedDate: .now,
                isStartTimeKnown: false, status: .completed)
            actual.trainingLocalDay = nil; actual.trainingTimeZoneIdentifier = nil
            let rope = JumpRopeEntry(id: UUID(uuidString: "F53446EA-1488-43C4-93BD-C6842CCD8105")!,
                count: 700, activeDurationSeconds: 480, date: .now)
            rope.scheduledWorkoutID = oldID
            context.insert(actual); context.insert(rope); try context.save()
        }
        TrainingDateSelection.shared.select(localDay: today)
    }

    private static func preparePastReschedule(in context: ModelContext) throws {
        guard CloudSyncRuntime.isTesting, CommandLine.arguments.contains("--ui-testing") else { return }
        let arguments = CommandLine.arguments
        let offset = arguments.contains("--ui-testing-past-reschedule-today") ? 0
            : arguments.contains("--ui-testing-past-reschedule-future") ? 1 : -1
        let date = Date.now.startOfDay.addingDays(offset)
        let localDay = TrainingLocalDate.key(date)
        let detail = arguments.contains("--ui-testing-past-reschedule-detail")
        let emptyDestination = TrainingLocalDate.key(Date.now.startOfDay.addingDays(2))
        // Keep today's seed plan for the occupied-day checks.
        for schedule in try context.fetch(FetchDescriptor<ScheduledWorkout>())
            where TrainingScheduleDate.localDay(schedule) == localDay
                || (detail && TrainingScheduleDate.localDay(schedule) == emptyDestination) {
            context.delete(schedule)
        }
        let strength = arguments.contains("--ui-testing-past-reschedule-strength")
        let rope = arguments.contains("--ui-testing-past-reschedule-rope")
        let cardioTitle = detail ? "椭圆机连续训练" : "固定单车 · 稳定有氧40分钟 · R1"
        let cardioSeconds = detail ? 1_200 : 2_400
        let exercise = Exercise(name: strength ? "测试哑铃划船" : (detail ? "椭圆机" : "固定单车"),
            muscleGroup: strength ? "背部" : "心肺", equipment: strength ? "哑铃" : (detail ? "椭圆机" : "单车"),
            volumeUnit: strength ? .kilogram : .second)
        context.insert(exercise)
        let plan = ScheduledWorkout(id: UUID(uuidString: "F53446EA-1488-43C4-93BD-C6842CCD8101")!,
            templateID: UUID(), templateName: rope ? "跳绳" : strength ? "背部 · 隔离改期力量" : cardioTitle,
            plannedDate: date, isManuallyScheduled: true,
            planSnapshot: rope ? [] : [.init(exerciseID: exercise.id, exerciseName: exercise.name,
                muscleGroup: exercise.muscleGroup, equipment: exercise.equipment, exerciseNotes: "保留原训练内容",
                referenceURL: "", volumeUnit: exercise.volumeUnit, order: 0, targetSets: strength ? 3 : 1,
                minReps: strength ? 8 : cardioSeconds, maxReps: strength ? 10 : cardioSeconds,
                targetWeight: strength ? 20 : 0, restSeconds: strength ? 90 : 0,
                plannedSets: (0..<(strength ? 3 : 1)).map { _ in
                    .init(weight: strength ? 20 : 0, reps: strength ? 10 : cardioSeconds, actualDefaultPolicy: .blank)
                }, planPattern: .fixed, patternSource: .exerciseOverride)])
        if rope {
            plan.jumpRopePlan = .init(targetCount: 1_200, activeSeconds: 480, elapsedSeconds: 600, notes: "保留原跳绳目标")
        }
        context.insert(plan)
        if !detail {
            let other = ScheduledWorkout(id: UUID(uuidString: "F53446EA-1488-43C4-93BD-C6842CCD8102")!,
                templateID: UUID(), templateName: "椭圆机 · 稳定有氧20分钟 · 同日另一场",
                plannedDate: date.addingTimeInterval(60), isManuallyScheduled: true)
            context.insert(other)
        }
        if arguments.contains("--ui-testing-past-reschedule-started")
            || arguments.contains("--ui-testing-past-reschedule-actual") {
            let actual = arguments.contains("--ui-testing-past-reschedule-actual")
            let session = WorkoutSession(scheduledWorkoutID: plan.id, templateID: plan.templateID,
                templateName: plan.templateName, plannedDate: date, startedAt: date.addingTimeInterval(8 * 3_600),
                completedAt: actual ? date.addingTimeInterval(9 * 3_600) : nil,
                status: actual ? .completed : .inProgress, importIdentifier: "past-reschedule-ui-fixture")
            session.trainingLocalDay = localDay
            session.trainingTimeZoneIdentifier = TimeZone.current.identifier
            // Deliberately retain planned for the actual case: a linked record alone must protect it.
            if !actual { plan.status = .inProgress }
            context.insert(session)
        }
        try context.save()
        TrainingDateSelection.shared.select(localDay: localDay)
    }

    private static func prepareEarlyShift(in context: ModelContext) throws {
        let strengthID = UUID(uuidString: "E0120100-2026-4121-8000-000000000002")!
        guard try context.fetch(FetchDescriptor<ScheduledWorkout>()).allSatisfy({ $0.id != strengthID }) else { return }
        for row in try context.fetch(FetchDescriptor<SetLog>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<SessionExercise>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<WorkoutSession>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<JumpRopeEntry>()) { context.delete(row) }
        for row in try context.fetch(FetchDescriptor<ScheduledWorkout>()) { context.delete(row) }

        let today = Date.now.startOfDay
        let tomorrow = today.addingDays(1)
        let dayAfter = today.addingDays(2)

        let bike = Exercise(name: "固定单车", muscleGroup: "心肺", equipment: "固定单车", volumeUnit: .second)
        let back = Exercise(name: "高位下拉", muscleGroup: "背部", equipment: "器械", volumeUnit: .kilogram)
        let elliptical = Exercise(name: "椭圆机", muscleGroup: "心肺", equipment: "椭圆机", volumeUnit: .second)
        [bike, back, elliptical].forEach(context.insert)

        let todayCardio = ScheduledWorkout(
            id: UUID(uuidString: "E0120100-2026-4121-8000-000000000001")!,
            templateID: UUID(),
            templateName: "单车有氧 · 30分钟",
            plannedDate: MealLocalDay.date(TrainingLocalDate.key(today)) ?? today,
            isManuallyScheduled: true,
            planSnapshot: [
                ScheduledWorkoutExerciseSnapshot(
                    exerciseID: bike.id, exerciseName: bike.name, muscleGroup: "心肺",
                    equipment: bike.equipment, exerciseNotes: "", referenceURL: "", volumeUnit: .second,
                    order: 0, targetSets: 1, minReps: 1_800, maxReps: 1_800, targetWeight: 0, restSeconds: 0,
                    plannedSets: [WorkoutSetPlan(weight: 0, reps: 1_800, actualDefaultPolicy: .blank)],
                    planPattern: .fixed, patternSource: .exerciseOverride
                )
            ]
        )
        todayCardio.plannedLocalDay = TrainingLocalDate.key(today)
        todayCardio.plannedTimeZoneIdentifier = TimeZone.current.identifier

        let strengthTemplate = WorkoutTemplate(name: "背部专项＋二头", weekday: tomorrow.weekdayNumber, isActive: false, isOneOff: true)
        context.insert(strengthTemplate)
        let setPlan = WorkoutSetPlan(weight: 40, reps: 10)
        let strengthItem = TemplateExercise(
            templateID: strengthTemplate.id, exerciseID: back.id, order: 0,
            targetSets: 1, minReps: 10, maxReps: 10, targetWeight: 40, restSeconds: 90,
            plannedSets: [setPlan], planPattern: .fixed, patternSource: .exerciseOverride
        )
        context.insert(strengthItem)
        let tomorrowStrength = ScheduledWorkout(
            id: strengthID,
            templateID: strengthTemplate.id,
            templateName: strengthTemplate.name,
            plannedDate: MealLocalDay.date(TrainingLocalDate.key(tomorrow)) ?? tomorrow,
            isManuallyScheduled: true,
            planSnapshot: [
                ScheduledWorkoutExerciseSnapshot(
                    id: strengthItem.id, exerciseID: back.id, exerciseName: back.name, muscleGroup: "背部",
                    equipment: back.equipment, exerciseNotes: "", referenceURL: "", volumeUnit: .kilogram,
                    order: 0, targetSets: 1, minReps: 10, maxReps: 10, targetWeight: 40, restSeconds: 90,
                    plannedSets: [setPlan], planPattern: .fixed, patternSource: .exerciseOverride
                )
            ]
        )
        tomorrowStrength.plannedLocalDay = TrainingLocalDate.key(tomorrow)
        tomorrowStrength.plannedTimeZoneIdentifier = TimeZone.current.identifier

        let dayAfterCardio = ScheduledWorkout(
            id: UUID(uuidString: "E0120100-2026-4121-8000-000000000003")!,
            templateID: UUID(),
            templateName: "椭圆机 · 30分钟",
            plannedDate: MealLocalDay.date(TrainingLocalDate.key(dayAfter)) ?? dayAfter,
            isManuallyScheduled: true,
            planSnapshot: [
                ScheduledWorkoutExerciseSnapshot(
                    exerciseID: elliptical.id, exerciseName: elliptical.name, muscleGroup: "心肺",
                    equipment: elliptical.equipment, exerciseNotes: "", referenceURL: "", volumeUnit: .second,
                    order: 0, targetSets: 1, minReps: 1_800, maxReps: 1_800, targetWeight: 0, restSeconds: 0,
                    plannedSets: [WorkoutSetPlan(weight: 0, reps: 1_800, actualDefaultPolicy: .blank)],
                    planPattern: .fixed, patternSource: .exerciseOverride
                )
            ]
        )
        dayAfterCardio.plannedLocalDay = TrainingLocalDate.key(dayAfter)
        dayAfterCardio.plannedTimeZoneIdentifier = TimeZone.current.identifier

        [todayCardio, tomorrowStrength, dayAfterCardio].forEach(context.insert)
        try context.save()
        TrainingDateSelection.shared.select(localDay: TrainingLocalDate.key(today))
    }
}
#endif
