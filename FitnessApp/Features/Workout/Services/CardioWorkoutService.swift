import Foundation
import SwiftData

struct CardioWorkoutSummary: Equatable {
    let title: String
    let symbolName: String
    let durationSeconds: Int?
    var level: Double? = nil

    var durationValue: String {
        guard let seconds = durationSeconds else { return "—" }
        return seconds % 60 == 0 ? String(seconds / 60) : "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
    }
    var durationUnit: String { durationSeconds.map { $0 % 60 == 0 ? "分钟" : "分:秒" } ?? "分钟" }
    var durationLabel: String {
        guard let seconds = durationSeconds else { return "时长未记录" }
        return seconds % 60 == 0 ? "\(seconds / 60) 分钟" : "\(seconds / 60) 分 \(seconds % 60) 秒"
    }
    var levelLabel: String? { level.map { "Level " + TrainingFormatters.weight($0) } }
    var label: String { ([durationLabel, levelLabel].compactMap { $0 }).joined(separator: " · ") }
}

/// Uses frozen cardio identity and second-based actuals, never a strength load or a guessed clock interval.
enum CardioWorkoutPresentation {
    static func symbol(name: String, muscle: String, equipment: String, unit: ExerciseVolumeUnit) -> String? {
        guard unit == .second, muscle == "心肺", equipment != "跳绳", !name.contains("跳绳") else { return nil }
        if name == "户外骑行" { return "figure.outdoor.cycle" }
        if name.contains("椭圆机") { return "figure.elliptical" }
        if name.contains("单车") || name.contains("骑行") { return "figure.indoor.cycle" }
        if name.contains("步行") || name.contains("快走") { return "figure.walk" }
        if name.contains("跑步") { return "figure.run" }
        if equipment.contains("椭圆机") { return "figure.elliptical" }
        if equipment.contains("单车") { return "figure.indoor.cycle" }
        return nil
    }

    static func plan(_ schedule: ScheduledWorkout) -> CardioWorkoutSummary? {
        let items = schedule.planSnapshot
        guard items.count == 1, let item = items.first, item.targetSets == 1, item.plannedSets.count == 1,
              let symbol = symbol(name: item.exerciseName, muscle: item.muscleGroup, equipment: item.equipment, unit: item.volumeUnit) else { return nil }
        let seconds = item.plannedSets.reduce(0) { $0 + max(0, $1.reps) }
        return .init(title: TrainingWorkoutPresentation.upcoming(schedule.templateName).title,
            symbolName: symbol, durationSeconds: seconds > 0 ? seconds : nil)
    }

    static func actual(_ session: WorkoutSession, exercises: [SessionExercise], logs: [SetLog]) -> CardioWorkoutSummary? {
        let items = exercises.filter { $0.sessionID == session.id }
        guard items.count == 1, let item = items.first,
              let symbol = symbol(name: item.exerciseName, muscle: item.muscleGroup,
                  equipment: item.equipmentSnapshot ?? "", unit: item.volumeUnit) else { return nil }
        let actuals = logs.filter { $0.sessionID == session.id && $0.sessionExerciseID == item.id && $0.isCompleted && !$0.isWarmup }
        let seconds = actuals.reduce(0) { $0 + max(0, $1.actualReps) }
        return .init(title: TrainingWorkoutPresentation.upcoming(session.templateName).title,
            symbolName: symbol, durationSeconds: seconds > 0 ? seconds : nil, level: session.cardioResistanceLevel)
    }
}

@MainActor
enum CardioWorkoutService {
    static let outdoorCyclingID = UUID(uuidString: "8DE57B18-75AA-44C1-BD14-4E602F6BAA37")!

    static func append(date: Date, exerciseID: UUID, name: String?, targetSeconds: Int?, in context: ModelContext) throws -> ScheduledWorkout {
        guard targetSeconds.map({ (1...86_400).contains($0) }) ?? true else {
            throw WellnessToolError.invalidValue("请填写有效的计划时长。")
        }
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        var insertedExercise: Exercise?
        let exercise: Exercise
        if exerciseID == outdoorCyclingID {
            let matches = catalog.filter { $0.id == outdoorCyclingID || $0.name == "户外骑行" }
            if matches.isEmpty {
                let row = Exercise(id: outdoorCyclingID, name: "户外骑行", muscleGroup: "心肺", equipment: "自行车", volumeUnit: .second)
                context.insert(row); insertedExercise = row; exercise = row
            } else {
                guard matches.count == 1, let row = matches.first, row.id == outdoorCyclingID,
                      row.name == "户外骑行", row.muscleGroup == "心肺", row.equipment == "自行车",
                      row.volumeUnit == .second, !row.isArchived else {
                    throw WellnessToolError.invalidValue("户外骑行动作身份冲突，请先检查动作库。")
                }
                exercise = row
            }
        } else {
            guard let row = catalog.first(where: { $0.id == exerciseID }), !row.isArchived,
                  CardioWorkoutPresentation.symbol(name: row.name, muscle: row.muscleGroup, equipment: row.equipment, unit: row.volumeUnit) != nil else {
                throw WellnessToolError.invalidValue("请选择有效的单段有氧动作。")
            }
            exercise = row
        }
        let title = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let day = date.startOfDay
        let template = WorkoutTemplate(name: title?.isEmpty == false ? title! : exercise.name, weekday: day.weekdayNumber,
            isActive: false, isOneOff: true, plannedForDate: day, focusMuscleGroups: ["心肺"])
        var plan = WorkoutSetPlan(weight: 0, reps: targetSeconds ?? 1)
        if targetSeconds == nil { plan.reps = 0 }
        let item = TemplateExercise(templateID: template.id, exerciseID: exercise.id, order: 0, targetSets: 1,
            minReps: targetSeconds ?? 0, maxReps: targetSeconds ?? 0, targetWeight: 0, restSeconds: 0, plannedSets: [plan])
        let schedule = ScheduledWorkout(templateID: template.id, templateName: template.name, plannedDate: day, isManuallyScheduled: true)
        context.insert(template); context.insert(item); context.insert(schedule)
        do {
            try ScheduleService.freezePlanSnapshot(for: schedule, in: context)
            if targetSeconds == nil {
                var snapshot = schedule.planSnapshot
                if !snapshot.isEmpty { snapshot[0].plannedSets[0].reps = 0; schedule.planSnapshot = snapshot }
            }
            try context.save()
        } catch {
            context.delete(schedule); context.delete(item); context.delete(template)
            if let insertedExercise { context.delete(insertedExercise) }
            throw error
        }
        return schedule
    }

    /// Repeating the same completion returns its record. Changes require an explicit edit of that record.
    @discardableResult
    static func record(schedule: ScheduledWorkout, seconds: Int, level: Double?, editingSessionID: UUID? = nil,
                       in context: ModelContext) throws -> UUID {
        guard (1...86_400).contains(seconds), level.map({ $0.isFinite && $0 >= 0 }) ?? true else {
            throw WellnessToolError.invalidValue("请填写有效的实际时长和 Level。")
        }
        let day = TrainingScheduleDate.localDay(schedule)
        guard TrainingLocalDate.date(day) != nil, day <= TrainingLocalDate.key(.now),
              CardioWorkoutPresentation.plan(schedule) != nil,
              let plan = schedule.planSnapshot.first, plan.targetSets == 1, plan.plannedSets.count == 1 else {
            throw WellnessToolError.invalidValue("只能记录已到日期的单段有氧安排。")
        }
        guard !(plan.exerciseID == outdoorCyclingID && level != nil) else {
            throw WellnessToolError.invalidValue("户外骑行不使用 Level。")
        }
        let scheduleID = schedule.id
        let discardedStatus = WorkoutSessionStatus.discarded.rawValue
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate {
            $0.scheduledWorkoutID == scheduleID && $0.statusRaw != discardedStatus
        }))
        let sessionIDs = sessions.map(\.id)
        let snapshots = sessionIDs.isEmpty ? [] : try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate {
            sessionIDs.contains($0.sessionID)
        }))
        let logs = sessionIDs.isEmpty ? [] : try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
            sessionIDs.contains($0.sessionID)
        }))
        if let existing = sessions.first {
            guard sessions.count == 1, existing.status == .completed,
                  let summary = CardioWorkoutPresentation.actual(existing, exercises: snapshots, logs: logs) else {
                throw WellnessToolError.invalidValue("这项安排已有其他实际记录，请先查看原记录。")
            }
            guard TrainingHistoryDate.localDay(existing, schedule: schedule) == day else {
                throw WellnessToolError.invalidValue("实际记录与所选日期不一致。")
            }
            if editingSessionID == nil {
                guard summary.durationSeconds == seconds, summary.level == level else {
                    throw WellnessToolError.invalidValue("这次训练已记录，请从训练总结修改原记录。")
                }
                return existing.id
            }
            let ownLogs = logs.filter { $0.sessionID == existing.id && !$0.isWarmup }
            guard editingSessionID == existing.id, ownLogs.count == 1, let log = ownLogs.first else {
                throw WellnessToolError.invalidValue("请在原分段记录中修改这次训练。")
            }
            let previous = (log.actualReps, log.actualEntrySourceRaw, existing.cardioResistanceLevel)
            log.actualReps = seconds
            log.actualEntrySource = .manual
            existing.cardioResistanceLevel = level
            do { try context.save() }
            catch {
                log.actualReps = previous.0; log.actualEntrySourceRaw = previous.1
                existing.cardioResistanceLevel = previous.2
                throw error
            }
            return existing.id
        }
        guard editingSessionID == nil, schedule.status == .planned,
              try !ConfirmedDailyTrainingPlanService.isSuperseded(schedule.id, in: context) else {
            throw WellnessToolError.invalidValue("安排状态已改变，请返回训练菜单核对。")
        }
        let date = TrainingScheduleDate.displayDate(schedule)
        let session = WorkoutSession(scheduledWorkoutID: schedule.id, templateID: schedule.templateID,
            templateName: schedule.templateName, plannedDate: date, startedAt: date,
            isStartTimeKnown: false, status: .completed)
        TrainingHistoryDate.capture(session, date: date, schedule: schedule)
        session.cardioResistanceLevel = level
        let snapshot = SessionExercise(sessionID: session.id, exerciseID: plan.exerciseID,
            exerciseName: plan.exerciseName, order: plan.order, targetSets: plan.targetSets,
            minReps: plan.minReps, maxReps: plan.maxReps, targetWeight: plan.targetWeight,
            restSeconds: plan.restSeconds, muscleGroup: plan.muscleGroup, exerciseNotes: plan.exerciseNotes,
            referenceURL: plan.referenceURL, volumeUnit: plan.volumeUnit, plannedSets: plan.plannedSets,
            planPattern: plan.planPattern, patternSource: plan.patternSource, equipmentSnapshot: plan.equipment)
        let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: plan.exerciseID,
            setNumber: 1, targetWeight: plan.targetWeight, targetReps: plan.plannedSets[0].reps,
            actualWeight: 0, actualReps: seconds, isCompleted: true,
            targetWeightSide: .unknown, targetRepsSide: .unknown, actualWeightSide: .unknown,
            actualRepsSide: .unknown, actualEntrySource: .manual, actualWeightIsBlank: true)
        let previousStatus = schedule.statusRaw, previousUpdate = schedule.updatedAt
        context.insert(session); context.insert(snapshot); context.insert(log)
        schedule.status = .completed; schedule.updatedAt = .now
        do { try context.save() }
        catch {
            context.delete(log); context.delete(snapshot); context.delete(session)
            schedule.statusRaw = previousStatus; schedule.updatedAt = previousUpdate
            throw error
        }
        return session.id
    }
}
