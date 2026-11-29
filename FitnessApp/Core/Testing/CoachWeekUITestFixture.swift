#if DEBUG
import Foundation
import SwiftData

/// Synthetic, in-memory UI data. Never enabled by a normal launch or a persistent test store.
@MainActor
enum CoachWeekUITestFixture {
    static let argument = "--ui-testing-coach-week"
    static let scheduledOverviewArgument = "--ui-testing-coach-week-scheduled-overview"
    static let completedScheduleID = UUID(uuidString: "E055C760-7770-429B-98BC-93A8F2774E23")!
    static let completedSessionID = UUID(uuidString: "E055C760-7770-429B-98BC-93A8F2774E24")!
    static let startDay = "2026-11-16"
    static var selectedStartDay: String {
        guard CommandLine.arguments.contains("--ui-testing-coach-week-flow-future"),
              CloudSyncRuntime.isUITesting, !CloudSyncRuntime.usesPersistentUITestStore else { return startDay }
        var calendar = Calendar(identifier: .iso8601); calendar.timeZone = .current
        let monday = calendar.dateInterval(of: .weekOfYear, for: .now)!.start
        var next = calendar.date(byAdding: .day, value: 7, to: monday)!
        if CommandLine.arguments.contains(scheduledOverviewArgument) {
            while calendar.isDate(next, equalTo: calendar.date(byAdding: .day, value: 6, to: next)!, toGranularity: .month) {
                next = calendar.date(byAdding: .day, value: 7, to: next)!
            }
            return TrainingLocalDate.key(next, timeZone: .current)
        }
        let anchor = calendar.startOfDay(for: TrainingLocalDate.date("2026-11-16", timeZone: .current)!)
        if !(calendar.dateComponents([.day], from: anchor, to: next).day! / 7).isMultiple(of: 2) {
            next = calendar.date(byAdding: .day, value: 7, to: next)!
        }
        return TrainingLocalDate.key(next, timeZone: .current)
    }

    static let retainedScheduleID = UUID(uuidString: "7F942CE4-1372-445E-AC38-87EBE06D8604")!

    static func prepare(in context: ModelContext) throws {
        guard CommandLine.arguments.contains(argument), CloudSyncRuntime.isUITesting,
              !CloudSyncRuntime.usesPersistentUITestStore else { return }
        let startDay = selectedStartDay
        let existing = try context.fetch(FetchDescriptor<Exercise>())
        if try TrainingPreferenceService.current(in: context,
                on: TrainingLocalDate.date(startDay, timeZone: .current) ?? .now) == nil {
            var preference = TrainingPreferenceSnapshot.weekdayFocused
            preference.revisionCode = "UI-COACH-WEEK-PREFERENCE"
            preference.preferredSetPlanPattern = .pyramidUp
            context.insert(try TrainingPreferenceRevision(snapshot: preference, revision: 1,
                effectiveAt: TrainingLocalDate.date("2026-10-01", timeZone: .current) ?? .now,
                reason: "独立 UI 测试合成偏好"))
        }
        let additions: [(String, String, String, ExerciseVolumeUnit)] = [
            ("器械坐姿推胸", "胸部", "器械", .kilogram),
            ("蝴蝶机夹胸", "胸部", "器械", .kilogram),
            ("站姿绳索夹胸", "胸部", "龙门架", .kilogram),
            ("杠铃划船", "背部", "杠铃", .kilogram),
            ("引体向上", "背部", "自重", .bodyweight),
            ("胸托划船", "背部", "器械", .kilogram),
            ("坐姿腿弯举", "腿部", "器械", .kilogram),
            ("腿屈伸", "腿部", "器械", .kilogram),
            ("臀推", "臀部", "杠铃", .kilogram),
            ("哑铃侧平举", "肩部", "哑铃", .kilogram),
            ("坐姿哑铃侧平举", "肩部", "哑铃", .kilogram),
            ("器械反向飞鸟", "肩部", "器械", .kilogram),
            ("垫高绳索站姿侧屈", "核心", "龙门架", .kilogram),
            ("站姿水平伐木", "核心", "龙门架", .kilogram),
            ("绳索跪姿卷腹", "核心", "龙门架", .kilogram),
            ("负重仰卧起坐", "核心", "负重片", .kilogram),
            ("固定单车", "心肺", "单车", .second)
        ]
        for (name, muscle, equipment, unit) in additions where
            !(CommandLine.arguments.contains("--ui-testing-coach-week-missing-cardio") && name == "固定单车") &&
            !(CommandLine.arguments.contains("--ui-testing-coach-week-no-core") && muscle == "核心") &&
            !existing.contains(where: {
            $0.name == name && $0.equipment == equipment && $0.volumeUnit == unit
        }) {
            context.insert(Exercise(name: name, muscleGroup: muscle, equipment: equipment,
                                    isBuiltIn: false, notes: "独立 UI 测试合成动作", volumeUnit: unit))
        }
        let shoulder: [(String, String)] = [
            ("UI器械肩推A", "machine_shoulder_press"),
            ("UI器械肩推B", "machine_shoulder_press"),
            ("UI哑铃肩推A", "seated_dumbbell_shoulder_press"),
            ("UI哑铃肩推B", "seated_dumbbell_shoulder_press"),
            ("UI反向飞鸟A", "machine_reverse_fly"),
            ("UI反向飞鸟B", "machine_reverse_fly")
        ]
        for (name, role) in shoulder where !existing.contains(where: { $0.name == name }) {
            context.insert(Exercise(name: name, muscleGroup: "肩部", equipment: "器械",
                                    isBuiltIn: false, notes: "独立 UI 测试合成动作", volumeUnit: .kilogram,
                                    terminologyCanonicalID: role, terminologyDecision: .accepted))
        }
        let legs: [(String, String)] = [
            ("UI腿部复合A", "landmine_zercher_squat"),
            ("UI腿部复合B", "dumbbell_side_lunge"),
            ("UI腿部髋铰链", "barbell_conventional_deadlift")
        ]
        for (name, role) in legs where !existing.contains(where: { $0.name == name }) {
            context.insert(Exercise(name: name, muscleGroup: "腿部", equipment: "器械",
                                    isBuiltIn: false, notes: "独立 UI 测试合成动作", volumeUnit: .kilogram,
                                    terminologyCanonicalID: role, terminologyDecision: .accepted))
        }
        if CommandLine.arguments.contains("--ui-testing-coach-week-preserved-unknown"),
           try !context.fetch(FetchDescriptor<ScheduledWorkout>()).contains(where: { $0.id == retainedScheduleID }),
           let monday = TrainingLocalDate.date(startDay, timeZone: .current) {
            let schedule = ScheduledWorkout(templateID: UUID(), templateName: "本人既有安排 · 任务待核",
                                            plannedDate: monday, isManuallyScheduled: true)
            schedule.id = retainedScheduleID
            schedule.plannedLocalDay = startDay
            schedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
            // Intentionally no planSnapshot or completed sets: the review must not invent history.
            context.insert(schedule)
        }
        if CommandLine.arguments.contains(scheduledOverviewArgument),
           let monday = TrainingLocalDate.date(startDay),
           try !context.fetch(FetchDescriptor<ScheduledWorkout>()).contains(where: { $0.id == completedScheduleID }) {
            try seedScheduledWeek(start: monday, in: context)
        }
        try context.save()
    }

    private static func seedScheduledWeek(start: Date, in context: ModelContext) throws {
        var preference = TrainingPreferenceSnapshot.weekdayFocused
        preference.revisionCode = "UI-COACH-WEEK-SCHEDULED"
        preference.splitStyle = .upperLowerAlternating
        preference.strengthDaysPerWeek = 3
        preference.totalCardioSessionsPerWeek = 2
        context.insert(try TrainingPreferenceRevision(snapshot: preference, revision: 999, effectiveAt: start,
            reason: "独立 UI 测试的已排好周"))

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        func date(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: start)! }
        let lift = [
            makeSnapshot(name: "器械坐姿推胸", muscle: "胸部", equipment: "器械", order: 0),
            makeSnapshot(name: "杠铃划船", muscle: "背部", equipment: "杠铃", order: 1)
        ]
        let first = ScheduledWorkout(id: completedScheduleID, templateID: UUID(), templateName: "已完成力量 A",
            plannedDate: date(0), status: .completed, planSnapshot: lift)
        context.insert(first)
        let actual = WorkoutSession(id: completedSessionID, scheduledWorkoutID: first.id, templateID: first.templateID,
            templateName: first.templateName, plannedDate: first.plannedDate, completedAt: .now,
            status: .completed, notes: "已完成力量 A 的原始记录")
        TrainingHistoryDate.capture(actual, date: .now, schedule: first)
        context.insert(actual)
        for item in lift {
            let exercise = SessionExercise(sessionID: actual.id, exerciseID: item.exerciseID, exerciseName: item.exerciseName,
                order: item.order, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 20, restSeconds: 90,
                muscleGroup: item.muscleGroup, plannedSets: item.plannedSets, equipmentSnapshot: item.equipment)
            context.insert(exercise)
            context.insert(SetLog(sessionID: actual.id, sessionExerciseID: exercise.id, exerciseID: exercise.exerciseID,
                setNumber: 1, targetWeight: 20, targetReps: 8, actualWeight: 20, actualReps: 8, isCompleted: true))
        }
        let rope = ScheduledWorkout(templateID: UUID(), templateName: "跳绳", plannedDate: date(1))
        rope.jumpRopePlan = JumpRopeMenuPlan(targetCount: nil, activeSeconds: 450, elapsedSeconds: 900, notes: "原跳绳安排")
        context.insert(rope)
        context.insert(ScheduledWorkout(templateID: UUID(), templateName: "已安排力量 B",
            plannedDate: date(2), planSnapshot: lift))
        let cycle = makeSnapshot(name: "固定单车", muscle: "心肺", equipment: "单车", order: 0, unit: .second, reps: 1800)
        context.insert(ScheduledWorkout(templateID: UUID(), templateName: "固定单车",
            plannedDate: date(3), planSnapshot: [cycle]))
        context.insert(ScheduledWorkout(templateID: UUID(), templateName: "已安排力量 C",
            plannedDate: date(4), planSnapshot: lift))
        context.insert(ScheduledWorkout(templateID: UUID(), templateName: "下周力量安排",
            plannedDate: date(7), planSnapshot: lift))
    }

    private static func makeSnapshot(name: String, muscle: String, equipment: String, order: Int,
                                     unit: ExerciseVolumeUnit = .kilogram, reps: Int = 8) -> ScheduledWorkoutExerciseSnapshot {
        let weight = unit == .kilogram ? 20.0 : 0
        return ScheduledWorkoutExerciseSnapshot(exerciseID: UUID(), exerciseName: name, muscleGroup: muscle,
            equipment: equipment, exerciseNotes: "", referenceURL: "", volumeUnit: unit, order: order,
            targetSets: 1, minReps: reps, maxReps: reps, targetWeight: weight, restSeconds: 90,
            plannedSets: [WorkoutSetPlan(weight: weight, reps: reps)], planPattern: .fixed, patternSource: .exerciseOverride)
    }
}
#endif
