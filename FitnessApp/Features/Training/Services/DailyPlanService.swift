import Foundation
import SwiftData

struct DailyPlanPatternTarget: Equatable {
    var pattern: SetPlanPattern
    var patternSource: PlanPatternSource
    var plannedSets: [WorkoutSetPlan]
    var restSeconds: Int
}

struct DailyPlanPatternChange: Equatable {
    let targets: [UUID: DailyPlanPatternTarget]
    let updatedCount: Int
    let overrideCount: Int
}

enum DailyPlanPatternPolicy {
    static func applying(
        _ pattern: SetPlanPattern,
        to targets: [UUID: DailyPlanPatternTarget],
        orderedIDs: [UUID],
        includeLegacyValues: Bool = false
    ) -> DailyPlanPatternChange {
        var updatedTargets = targets
        let inheritedIDs = orderedIDs.filter {
            includeLegacyValues || targets[$0]?.patternSource == .dayDefault
        }

        for id in inheritedIDs {
            guard var target = updatedTargets[id] else { continue }
            target.pattern = pattern
            target.patternSource = .dayDefault
            target.plannedSets = presetPlans(for: target, pattern: pattern)
            updatedTargets[id] = target
        }

        return DailyPlanPatternChange(
            targets: updatedTargets,
            updatedCount: inheritedIDs.count,
            overrideCount: max(0, orderedIDs.count - inheritedIDs.count)
        )
    }

    static func restoring(
        _ target: DailyPlanPatternTarget,
        to pattern: SetPlanPattern
    ) -> DailyPlanPatternTarget {
        var restored = target
        restored.pattern = pattern
        restored.patternSource = .dayDefault
        restored.plannedSets = presetPlans(for: restored, pattern: pattern)
        return restored
    }

    private static func presetPlans(
        for target: DailyPlanPatternTarget,
        pattern: SetPlanPattern
    ) -> [WorkoutSetPlan] {
        guard let first = target.plannedSets.first else {
            return WorkoutSetPlan.preset(pattern, count: 3, baseWeight: 0, baseReps: 8)
        }
        return WorkoutSetPlan.preset(
            pattern,
            count: target.plannedSets.count,
            baseWeight: target.plannedSets.map(\.weight).min() ?? first.weight,
            baseReps: target.plannedSets.map(\.reps).max() ?? first.reps
        )
    }
}

struct DailyPlanPatternLoadResolution: Equatable {
    let dayPattern: SetPlanPattern
    let isLegacyMixed: Bool
    let sources: [UUID: PlanPatternSource]
}

enum DailyPlanPatternMetadataPolicy {
    static func resolve(
        explicitPatternRaw: String?,
        itemPatterns: [(UUID, SetPlanPattern, String?)]
    ) -> DailyPlanPatternLoadResolution {
        if let explicitPattern = explicitPatternRaw.flatMap(SetPlanPattern.init(rawValue:)) {
            let sources = Dictionary(
                itemPatterns.map { item in
                    (item.0, item.2.flatMap(PlanPatternSource.init(rawValue:)) ?? .exerciseOverride)
                },
                uniquingKeysWith: { first, _ in first }
            )
            return DailyPlanPatternLoadResolution(
                dayPattern: explicitPattern,
                isLegacyMixed: false,
                sources: sources
            )
        }

        let uniquePatterns = Set(itemPatterns.map { $0.1 })
        if uniquePatterns.count == 1, let inferred = uniquePatterns.first {
            return DailyPlanPatternLoadResolution(
                dayPattern: inferred,
                isLegacyMixed: false,
                sources: Dictionary(itemPatterns.map { ($0.0, .dayDefault) }, uniquingKeysWith: { first, _ in first })
            )
        }

        return DailyPlanPatternLoadResolution(
            dayPattern: itemPatterns.first?.1 ?? .fixed,
            isLegacyMixed: !itemPatterns.isEmpty,
            sources: Dictionary(itemPatterns.map { ($0.0, .exerciseOverride) }, uniquingKeysWith: { first, _ in first })
        )
    }
}

struct DailyPlanExerciseInput: Equatable {
    let exerciseID: UUID
    let plannedSets: [WorkoutSetPlan]
    let planPattern: SetPlanPattern
    let patternSource: PlanPatternSource
    let restSeconds: Int
    var exerciseNotes: String?

    init(
        exerciseID: UUID,
        plannedSets: [WorkoutSetPlan],
        planPattern: SetPlanPattern,
        patternSource: PlanPatternSource = .exerciseOverride,
        restSeconds: Int,
        exerciseNotes: String? = nil
    ) {
        self.exerciseID = exerciseID
        self.plannedSets = plannedSets
        self.planPattern = planPattern
        self.patternSource = patternSource
        self.restSeconds = restSeconds
        self.exerciseNotes = exerciseNotes
    }

    /// Compatibility for existing callers and legacy weekly targets.
    init(
        exerciseID: UUID,
        targetSets: Int,
        minReps: Int,
        maxReps _: Int,
        targetWeight: Double,
        restSeconds: Int
    ) {
        self.init(
            exerciseID: exerciseID,
            plannedSets: WorkoutSetPlan.preset(
                .fixed,
                count: targetSets,
                baseWeight: targetWeight,
                baseReps: minReps
            ),
            planPattern: .fixed,
            patternSource: .exerciseOverride,
            restSeconds: restSeconds
        )
    }
}

enum DailyPlanServiceError: LocalizedError {
    case emptyMuscleGroups
    case emptyExercises
    case duplicateExercise
    case missingExercise
    case archivedExercise
    case immutableExistingPlan

    var errorDescription: String? {
        switch self {
        case .emptyMuscleGroups:
            return "请至少选择一个今天想训练的肌群。"
        case .emptyExercises:
            return "请至少选择一个动作。"
        case .duplicateExercise:
            return "当天菜单里有重复动作，请先移除重复项。"
        case .missingExercise:
            return "有动作已不在动作库中，请重新选择后再保存。"
        case .archivedExercise:
            return "有动作已归档，请恢复或替换后再保存。"
        case .immutableExistingPlan:
            return "今天的自选菜单已经开始或完成，不能直接覆盖。"
        }
    }
}

@MainActor
enum DailyPlanService {
    /// An explicit UUID edits one occurrence. Templates are copied so shared and
    /// historical assets, other same-day projects and imported source packets survive.
    static func update(scheduleID: UUID, muscleGroups: [String], defaultPlanPattern: SetPlanPattern = .fixed,
                       exercises inputs: [DailyPlanExerciseInput], in context: ModelContext,
                       commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> ScheduledWorkout {
        guard !context.hasChanges else { throw ScheduleServiceError.unsavedChanges }
        let groups = muscleGroups.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !groups.isEmpty else { throw DailyPlanServiceError.emptyMuscleGroups }
        guard !inputs.isEmpty else { throw DailyPlanServiceError.emptyExercises }
        guard Set(inputs.map(\.exerciseID)).count == inputs.count else { throw DailyPlanServiceError.duplicateExercise }
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        guard let schedule = schedules.first(where: { $0.id == scheduleID }) else { throw DailyPlanServiceError.immutableExistingPlan }
        try ScheduleService.validateUnstarted(schedule, in: context)
        let links = try context.fetch(FetchDescriptor<ProgramWorkoutLink>())
        let revisions = try context.fetch(FetchDescriptor<TrainingProgramRevision>())
        guard CardioWorkoutPresentation.plan(schedule) == nil,
              !TrainingDateMenuService.cardioScheduleIDs(schedules: schedules, links: links, revisions: revisions).contains(schedule.id) else {
            throw DailyPlanServiceError.immutableExistingPlan
        }
        let capture = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
        let before = ScheduleManagementState(schedule)
        let previousSources = capture.weekly.map { ($0.revision, $0.revision.snapshotJSON) }
        let oldTemplate = try context.fetch(FetchDescriptor<WorkoutTemplate>()).first { $0.id == schedule.templateID }
        let autosave = context.autosaveEnabled; context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            let template = WorkoutTemplate(name: schedule.templateName, weekday: schedule.plannedDate.weekdayNumber,
                isActive: false, isOneOff: true, plannedForDate: schedule.plannedDate,
                focusMuscleGroups: groups, defaultPlanPattern: defaultPlanPattern)
            if let originalDate = oldTemplate?.plannedForDate { template.plannedForDate = originalDate }
            template.trainingPreferenceSnapshotJSON = oldTemplate?.trainingPreferenceSnapshotJSON
            let rows = try strengthPlanRows(templateID: template.id, inputs: inputs,
                preserving: schedule.planSnapshot, in: context)
            context.insert(template)
            rows.forEach { context.insert($0.item) }
            schedule.templateID = template.id
            schedule.planSnapshot = rows.map(\.snapshot)
            schedule.updatedAt = .now
            try ConfirmedTrainingPlanService.appendScheduleAdjustment(schedule, capture: capture, kind: "edit", in: context)
            _ = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
            try commit(context)
            guard !context.hasChanges else { throw ScheduleServiceError.unsavedChanges }
            return schedule
        } catch {
            before.restore(schedule)
            for (revision, json) in previousSources { revision.snapshotJSON = json }
            context.rollback()
            throw error
        }
    }

    static func strengthPlanRows(templateID: UUID, inputs: [DailyPlanExerciseInput],
                                 preserving snapshots: [ScheduledWorkoutExerciseSnapshot] = [],
                                 in context: ModelContext) throws -> [(item: TemplateExercise, snapshot: ScheduledWorkoutExerciseSnapshot)] {
        guard !inputs.isEmpty else { throw DailyPlanServiceError.emptyExercises }
        guard Set(inputs.map(\.exerciseID)).count == inputs.count else { throw DailyPlanServiceError.duplicateExercise }
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let byID = Dictionary(grouping: catalog, by: \.id)
        let previousByID = Dictionary(grouping: snapshots, by: \.exerciseID)
        return try inputs.enumerated().map { order, input in
            guard let matches = byID[input.exerciseID], matches.count == 1, let exercise = matches.first else {
                throw DailyPlanServiceError.missingExercise
            }
            guard !exercise.isArchived else { throw DailyPlanServiceError.archivedExercise }
            guard let first = input.plannedSets.first else { throw DailyPlanServiceError.emptyExercises }
            let previous = previousByID[exercise.id]?.first
            let retained = previous.flatMap { $0.plannedSets == input.plannedSets ? $0 : nil }
            let lower = retained?.minReps ?? input.plannedSets.map { $0.prescription?.repsLower ?? $0.reps }.min() ?? first.reps
            let upper = retained?.maxReps ?? input.plannedSets.map { $0.prescription?.repsUpper ?? $0.reps }.max() ?? first.reps
            let weight = retained?.targetWeight ?? first.weight
            let item = TemplateExercise(templateID: templateID, exerciseID: exercise.id, order: order,
                targetSets: input.plannedSets.count, minReps: lower, maxReps: upper,
                targetWeight: weight, restSeconds: input.restSeconds, plannedSets: input.plannedSets,
                planPattern: input.planPattern, patternSource: input.patternSource)
            let snapshot = ScheduledWorkoutExerciseSnapshot(id: item.id, exerciseID: exercise.id,
                exerciseName: previous?.exerciseName ?? exercise.name, muscleGroup: previous?.muscleGroup ?? exercise.muscleGroup,
                equipment: previous?.equipment ?? exercise.equipment,
                exerciseNotes: input.exerciseNotes ?? previous?.exerciseNotes ?? exercise.notes,
                referenceURL: previous?.referenceURL ?? exercise.referenceURL, volumeUnit: previous?.volumeUnit ?? exercise.volumeUnit,
                order: order, targetSets: input.plannedSets.count, minReps: lower, maxReps: upper, targetWeight: weight,
                restSeconds: input.restSeconds, plannedSets: input.plannedSets,
                planPattern: input.planPattern, patternSource: input.patternSource)
            return (item, snapshot)
        }
    }

    static func create(
        on date: Date,
        muscleGroups: [String],
        defaultPlanPattern: SetPlanPattern = .fixed,
        exercises: [DailyPlanExerciseInput],
        replaceExistingPlans: Bool,
        in context: ModelContext
    ) throws -> ScheduledWorkout {
        let normalizedGroups = muscleGroups
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !normalizedGroups.isEmpty else {
            throw DailyPlanServiceError.emptyMuscleGroups
        }
        guard !exercises.isEmpty else {
            throw DailyPlanServiceError.emptyExercises
        }
        guard Set(exercises.map(\.exerciseID)).count == exercises.count else {
            throw DailyPlanServiceError.duplicateExercise
        }

        // Read the effective preference before any schedule mutation; historical plans keep their snapshot.
        let preferenceDay = TrainingLocalDate.date(
            TrainingLocalDate.key(date),
            timeZone: FatLossCalendar.calendar.timeZone
        ) ?? FatLossCalendar.day(date)
        let preferenceJSON = try TrainingPreferenceService.current(in: context, on: preferenceDay)?.snapshotJSON
        // Validate the entire draft before deleting or skipping any existing plan.
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let exerciseByID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for item in exercises {
            guard let exercise = exerciseByID[item.exerciseID] else {
                throw DailyPlanServiceError.missingExercise
            }
            guard !exercise.isArchived else {
                throw DailyPlanServiceError.archivedExercise
            }
        }

        let targetDate = date.startOfDay
        let targetDay = TrainingLocalDate.key(targetDate)
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>())
        let templateItems = try context.fetch(FetchDescriptor<TemplateExercise>())
        let templateByID = Dictionary(templates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        // Editing a strength menu must preserve the other training projects of this day.
        let programLinks = try context.fetch(FetchDescriptor<ProgramWorkoutLink>())
        let confirmedDailyIDs = Set(schedules.filter { $0.confirmedDailyImportJSON != nil }.map(\.id))
        let linkedScheduleIDs = Set(programLinks.map(\.scheduledWorkoutID))
            .union(ConfirmedDailyTrainingPlanService.protectedReplacementScheduleIDs(in: schedules))
            .union(confirmedDailyIDs)
        let cardioIDs = TrainingDateMenuService.cardioScheduleIDs(schedules: schedules,
            links: programLinks,
            revisions: try context.fetch(FetchDescriptor<TrainingProgramRevision>()))

        let existingOneOffs = schedules.filter {
            TrainingScheduleDate.localDay($0) == targetDay
                && !cardioIDs.contains($0.id)
                && templateByID[$0.templateID]?.isOneOff == true
        }
        if replaceExistingPlans {
            guard existingOneOffs.allSatisfy({ $0.status == .planned || $0.status == .skipped }) else {
                throw DailyPlanServiceError.immutableExistingPlan
            }
        }

        let previousAutosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = previousAutosave }

        do {
            if replaceExistingPlans {
                let removedIDs = Set(existingOneOffs.filter { !linkedScheduleIDs.contains($0.id) }.map(\.id))
                for schedule in existingOneOffs {
                    if linkedScheduleIDs.contains(schedule.id) {
                        if schedule.status == .planned {
                            schedule.status = .skipped
                            schedule.skipReason = "已用当天自选菜单替代"
                            schedule.updatedAt = .now
                        }
                        continue
                    }
                    context.delete(schedule)
                }
                let removedTemplateIDs = Set(existingOneOffs.filter { removedIDs.contains($0.id) }.map(\.templateID))
                for templateID in removedTemplateIDs where !schedules.contains(where: {
                    $0.templateID == templateID && !removedIDs.contains($0.id)
                }) {
                    templateItems.filter { $0.templateID == templateID }.forEach(context.delete)
                    if let template = templateByID[templateID] { context.delete(template) }
                }

                for schedule in schedules where TrainingScheduleDate.localDay(schedule) == targetDay
                        && !cardioIDs.contains(schedule.id)
                        && schedule.status == .planned
                        && !existingOneOffs.contains(where: { $0.id == schedule.id }) {
                    schedule.status = .skipped
                    schedule.skipReason = "已用当天自选菜单替代"
                    schedule.updatedAt = .now
                }
            }

            let titleGroups = normalizedGroups.prefix(3).joined(separator: " + ")
            let template = WorkoutTemplate(
                name: "\(titleGroups) · 当天菜单",
                weekday: targetDate.weekdayNumber,
                isActive: false,
                isOneOff: true,
                plannedForDate: targetDate,
                focusMuscleGroups: normalizedGroups,
                defaultPlanPattern: defaultPlanPattern
            )
            template.trainingPreferenceSnapshotJSON = preferenceJSON
            context.insert(template)

            for (index, item) in exercises.enumerated() {
                let plans = item.plannedSets.isEmpty
                    ? [WorkoutSetPlan(weight: 0, reps: 1)]
                    : item.plannedSets
                context.insert(
                    TemplateExercise(
                        templateID: template.id,
                        exerciseID: item.exerciseID,
                        order: index,
                        targetSets: plans.count,
                        minReps: plans.map(\.reps).min() ?? 1,
                        maxReps: plans.map(\.reps).max() ?? 1,
                        targetWeight: plans.first?.weight ?? 0,
                        restSeconds: max(30, item.restSeconds),
                        plannedSets: plans,
                        planPattern: item.planPattern,
                        patternSource: item.patternSource
                    )
                )
            }

            let schedule = ScheduledWorkout(
                templateID: template.id,
                templateName: template.name,
                plannedDate: targetDate,
                isManuallyScheduled: true
            )
            schedule.plannedLocalDay = targetDay
            schedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
            context.insert(schedule)
            try ScheduleService.freezePlanSnapshot(for: schedule, in: context)
            try context.save()

            let refreshedSchedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
            Task {
                await NotificationService.syncWorkoutReminders(refreshedSchedules)
            }
            return schedule
        } catch {
            context.rollback()
            throw error
        }
    }
    static func append(on date: Date, muscleGroups: [String], defaultPlanPattern: SetPlanPattern = .fixed,
                       exercises: [DailyPlanExerciseInput], in context: ModelContext) throws -> ScheduledWorkout {
        let groups = muscleGroups.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !groups.isEmpty else { throw DailyPlanServiceError.emptyMuscleGroups }
        guard !exercises.isEmpty else { throw DailyPlanServiceError.emptyExercises }
        guard Set(exercises.map(\.exerciseID)).count == exercises.count else { throw DailyPlanServiceError.duplicateExercise }
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for item in exercises {
            guard let exercise = byID[item.exerciseID] else { throw DailyPlanServiceError.missingExercise }
            guard !exercise.isArchived else { throw DailyPlanServiceError.archivedExercise }
        }
        let targetDate = date.startOfDay
        let preferenceDay = TrainingLocalDate.date(
            TrainingLocalDate.key(date),
            timeZone: FatLossCalendar.calendar.timeZone
        ) ?? FatLossCalendar.day(date)
        let preference = try TrainingPreferenceService.current(in: context, on: preferenceDay)?.snapshotJSON
        let previousAutosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = previousAutosave }
        let template = WorkoutTemplate(name: "\(groups.prefix(3).joined(separator: " + ")) · 当天菜单",
            weekday: targetDate.weekdayNumber, isActive: false, isOneOff: true, plannedForDate: targetDate,
            focusMuscleGroups: groups, defaultPlanPattern: defaultPlanPattern)
        template.trainingPreferenceSnapshotJSON = preference
        context.insert(template)
        for (index, item) in exercises.enumerated() {
            let plans = item.plannedSets.isEmpty ? [WorkoutSetPlan(weight: 0, reps: 1)] : item.plannedSets
            let row = TemplateExercise(templateID: template.id, exerciseID: item.exerciseID, order: index,
                targetSets: plans.count, minReps: plans.map(\.reps).min() ?? 1, maxReps: plans.map(\.reps).max() ?? 1,
                targetWeight: plans.first?.weight ?? 0, restSeconds: max(30, item.restSeconds),
                plannedSets: plans, planPattern: item.planPattern, patternSource: item.patternSource)
            context.insert(row)
        }
        let schedule = ScheduledWorkout(templateID: template.id, templateName: template.name,
            plannedDate: targetDate, isManuallyScheduled: true)
        schedule.plannedLocalDay = TrainingLocalDate.key(targetDate)
        schedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
        context.insert(schedule)
        do {
            try ScheduleService.freezePlanSnapshot(for: schedule, in: context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        if let refreshed = try? context.fetch(FetchDescriptor<ScheduledWorkout>()) {
            Task { await NotificationService.syncWorkoutReminders(refreshed) }
        }
        return schedule
    }

}
