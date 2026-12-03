import Foundation
import SwiftData

enum ScheduledPlanKind: String, CaseIterable, Identifiable {
    case strength, cardio, jumpRope

    var id: Self { self }
    var title: String {
        switch self {
        case .strength: "力量训练"
        case .cardio: "有氧运动"
        case .jumpRope: "跳绳"
        }
    }
}

struct StrengthScheduledPlanDraft: Equatable {
    var muscleGroups: [String]
    var defaultPlanPattern: SetPlanPattern
    var exercises: [DailyPlanExerciseInput]
}

struct CardioScheduledPlanDraft: Equatable {
    var exerciseID: UUID
    var exerciseName: String
    var targetSeconds: Int?
    var notes: String
}

struct CardioScheduledPlanChoice: Hashable, Identifiable {
    let exerciseID: UUID
    let exerciseName: String

    var id: String { exerciseID.uuidString + ":" + exerciseName }
}

enum ScheduledPlanDraft: Equatable {
    case strength(StrengthScheduledPlanDraft)
    case cardio(CardioScheduledPlanDraft)
    case jumpRope(JumpRopeMenuPlan)

    var kind: ScheduledPlanKind {
        switch self {
        case .strength: .strength
        case .cardio: .cardio
        case .jumpRope: .jumpRope
        }
    }
}

struct ScheduledPlanEditBaseline: Equatable {
    let scheduleID: UUID
    let kind: ScheduledPlanKind
    let draft: ScheduledPlanDraft?
    fileprivate let state: ScheduleManagementState
    fileprivate let sources: [UUID: String]
    fileprivate let replacementJSON: String?
}

struct OwnerScheduleReplacement: Codable, Equatable {
    let predecessorID: UUID
    let localDay: String
    let predecessorDigest: String

    static func archiveReason(successorID: UUID) -> String {
        "已被训练计划 " + successorID.uuidString + " 替代"
    }

    static func decode(_ json: String) throws -> Self {
        try JSONDecoder().decode(Self.self, from: Data(json.utf8))
    }

    @MainActor
    static func digest(_ schedule: ScheduledWorkout) throws -> String {
        let fields: [String?] = [
            schedule.id.uuidString, schedule.templateID.uuidString, schedule.templateName,
            String(schedule.plannedDate.timeIntervalSinceReferenceDate.bitPattern),
            schedule.originalPlannedDate.map { String($0.timeIntervalSinceReferenceDate.bitPattern) },
            schedule.plannedLocalDay, schedule.plannedTimeZoneIdentifier, schedule.planSnapshotJSON,
            schedule.jumpRopePlanJSON, schedule.confirmedDailyImportJSON, schedule.ownerPlanReplacementJSON
        ]
        return try ConfirmedTrainingPlanService.digest(fields)
    }
}

@MainActor
enum ScheduledPlanEditService {
    static func kind(for schedule: ScheduledWorkout, links: [ProgramWorkoutLink],
                     revisions: [TrainingProgramRevision], catalog: [Exercise]) -> ScheduledPlanKind {
        if TrainingDateMenuService.isJumpRope(schedule, links: links, revisions: revisions, exercises: catalog) {
            return .jumpRope
        }
        if CardioWorkoutPresentation.plan(schedule) != nil ||
            TrainingPlanPresentation.cardioDraft(scheduleID: schedule.id, links: links, revisions: revisions) != nil {
            return .cardio
        }
        return .strength
    }

    static func cardioChoices(from catalog: [Exercise]) -> [CardioScheduledPlanChoice] {
        var chosenByName: [String: (choice: CardioScheduledPlanChoice, isCombined: Bool)] = [:]
        for exercise in catalog where !exercise.isArchived && CardioWorkoutPresentation.symbol(
            name: exercise.name, muscle: exercise.muscleGroup, equipment: exercise.equipment, unit: exercise.volumeUnit
        ) != nil {
            let descriptor = exercise.name + exercise.equipment
            let isCombined = descriptor.contains("单车") && descriptor.contains("椭圆机")
            let names: [String]
            if isCombined {
                names = [ExerciseCatalogService.indoorBikeCanonicalName, "椭圆机"]
            } else if exercise.name == "跑步机坡度走" {
                names = ["跑步机爬坡"]
            } else {
                names = [exercise.name]
            }
            for name in names {
                let candidate = CardioScheduledPlanChoice(exerciseID: exercise.id, exerciseName: name)
                if let existing = chosenByName[name] {
                    if existing.isCombined && !isCombined {
                        chosenByName[name] = (candidate, isCombined)
                    }
                } else {
                    chosenByName[name] = (candidate, isCombined)
                }
            }
        }
        return chosenByName.values.map(\.choice)
            .sorted { $0.exerciseName.localizedStandardCompare($1.exerciseName) == .orderedAscending }
    }

    private static func resolvedCardioChoice(
        exerciseID: UUID,
        exerciseName: String,
        in catalog: [Exercise]
    ) -> (exerciseID: UUID, exerciseName: String) {
        let trimmed = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard exerciseID == ExerciseCatalogService.legacyCombinedCardioID else {
            return (exerciseID, trimmed)
        }
        let combinedActive = catalog.contains { $0.id == exerciseID && !$0.isArchived }
        guard !combinedActive else { return (exerciseID, trimmed) }
        if trimmed.contains("椭圆"),
           let elliptical = catalog.first(where: {
               !$0.isArchived && ($0.id == ExerciseCatalogService.ellipticalExerciseID || $0.name == "椭圆机")
           }) {
            return (elliptical.id, elliptical.name)
        }
        if (trimmed.contains("单车") || trimmed.contains("骑行")),
           let bike = catalog.first(where: {
               !$0.isArchived && (
                   $0.id == ExerciseCatalogService.indoorBikeExerciseID
                       || $0.name == ExerciseCatalogService.indoorBikeCanonicalName
                       || $0.name == "单车有氧"
               )
           }) {
            return (bike.id, bike.name)
        }
        return (exerciseID, trimmed)
    }

    static func isStrengthExercise(_ exercise: Exercise) -> Bool {
        exercise.equipment != "跳绳" && !exercise.name.contains("跳绳") &&
            CardioWorkoutPresentation.symbol(name: exercise.name, muscle: exercise.muscleGroup,
                equipment: exercise.equipment, unit: exercise.volumeUnit) == nil
    }

    static func begin(scheduleID: UUID, in context: ModelContext) throws -> ScheduledPlanEditBaseline {
        let schedule = try editableSchedule(scheduleID, in: context)
        let links = FatLossBackupService.isRegistered(ProgramWorkoutLink.self, in: context)
            ? try context.fetch(FetchDescriptor<ProgramWorkoutLink>()) : []
        let revisions = FatLossBackupService.isRegistered(TrainingProgramRevision.self, in: context)
            ? try context.fetch(FetchDescriptor<TrainingProgramRevision>()) : []
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let kind = kind(for: schedule, links: links, revisions: revisions, catalog: catalog)
        let template = try context.fetch(FetchDescriptor<WorkoutTemplate>()).first { $0.id == schedule.templateID }
        let legacy = TrainingPlanPresentation.cardioDraft(scheduleID: schedule.id, links: links, revisions: revisions)
        let capture = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
        return ScheduledPlanEditBaseline(scheduleID: scheduleID, kind: kind,
            draft: draft(kind, for: schedule, template: template, legacy: legacy, catalog: catalog),
            state: ScheduleManagementState(schedule),
            sources: Dictionary(capture.weekly.map { ($0.revision.id, $0.revision.snapshotJSON) }, uniquingKeysWith: { first, _ in first }),
            replacementJSON: schedule.ownerPlanReplacementJSON)
    }

    @discardableResult
    static func save(_ draft: ScheduledPlanDraft, expected: ScheduledPlanEditBaseline, in context: ModelContext,
                     commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> ScheduledWorkout {
        guard !context.hasChanges else { throw ScheduleServiceError.unsavedChanges }
        let schedule = try editableSchedule(expected.scheduleID, in: context)
        guard try begin(scheduleID: expected.scheduleID, in: context) == expected else {
            throw ConfirmedTrainingPlanError.changedPreview
        }
        let persisted = ModelContext(context.container)
        guard try begin(scheduleID: expected.scheduleID, in: persisted) == expected else {
            throw ConfirmedTrainingPlanError.changedPreview
        }
        guard draft != expected.draft else { return schedule }
        switch draft {
        case .strength(let strength):
            try validateStrength(strength, expected: expected, in: context)
            if expected.kind == .strength {
                return try DailyPlanService.update(scheduleID: schedule.id, muscleGroups: strength.muscleGroups,
                    defaultPlanPattern: strength.defaultPlanPattern, exercises: strength.exercises,
                    in: context, commit: commit)
            }
        case .jumpRope(let rope):
            guard rope.isValid else {
                throw WellnessToolError.invalidValue("请填写次数或时长，有效时长不能超过总时长。")
            }
            if schedule.jumpRopePlan != nil {
                return try TrainingDateMenuService.saveJumpRopePlan(rope,
                    localDay: TrainingScheduleDate.localDay(schedule), editing: schedule, in: context, commit: commit)
            }
        case .cardio:
            break
        }
        return try replace(schedule, with: draft, expected: expected, in: context, commit: commit)
    }

    private static func editableSchedule(_ id: UUID, in context: ModelContext) throws -> ScheduledWorkout {
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let matches = schedules.filter { $0.id == id }
        guard matches.count == 1, let schedule = matches.first, schedule.statusRaw == ScheduleStatus.planned.rawValue,
              !ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules).contains(id) else {
            throw ScheduleServiceError.immutableSchedule
        }
        try ScheduleService.validateUnstarted(schedule, in: context)
        return schedule
    }

    private static func draft(_ kind: ScheduledPlanKind, for schedule: ScheduledWorkout,
                              template: WorkoutTemplate?, legacy: ProgramCardioDraft?,
                              catalog: [Exercise]) -> ScheduledPlanDraft? {
        let items = schedule.planSnapshot
        let legacyNotes = [legacy?.timing, legacy?.intervals, legacy?.guidance].compactMap { $0 }
            .filter { !$0.isEmpty }.joined(separator: "\n")
        switch kind {
        case .strength:
            guard !items.isEmpty, Set(items.map(\.exerciseID)).count == items.count else { return nil }
            let inputs = items.map { item in
                DailyPlanExerciseInput(exerciseID: item.exerciseID, plannedSets: item.plannedSets,
                    planPattern: item.planPattern, patternSource: item.patternSource, restSeconds: item.restSeconds,
                    exerciseNotes: item.exerciseNotes)
            }
            let groups = template?.focusMuscleGroups ?? []
            return .strength(.init(muscleGroups: groups.isEmpty ? Set(items.map(\.muscleGroup)).sorted() : groups,
                defaultPlanPattern: template?.defaultPlanPattern ?? items[0].planPattern, exercises: inputs))
        case .cardio:
            if let plan = CardioWorkoutPresentation.plan(schedule), let item = items.first {
                let notes = [item.exerciseNotes, legacyNotes].filter { !$0.isEmpty }
                let resolved = resolvedCardioChoice(exerciseID: item.exerciseID, exerciseName: item.exerciseName, in: catalog)
                return .cardio(.init(exerciseID: resolved.exerciseID, exerciseName: resolved.exerciseName,
                    targetSeconds: plan.durationSeconds, notes: notes.joined(separator: "\n")))
            }
            guard let legacy, let id = legacy.catalogExerciseID else { return nil }
            let resolved = resolvedCardioChoice(exerciseID: id, exerciseName: legacy.title, in: catalog)
            return .cardio(.init(exerciseID: resolved.exerciseID, exerciseName: resolved.exerciseName,
                targetSeconds: legacy.elapsedSeconds ?? legacy.activeSeconds, notes: legacyNotes))
        case .jumpRope:
            if let rope = schedule.jumpRopePlan { return .jumpRope(rope) }
            let notes = ([legacyNotes] + items.map(\.exerciseNotes)).filter { !$0.isEmpty }.joined(separator: "\n")
            return .jumpRope(.init(targetCount: nil, activeSeconds: legacy?.activeSeconds,
                elapsedSeconds: legacy?.elapsedSeconds, notes: notes))
        }
    }

    private static func validateStrength(_ draft: StrengthScheduledPlanDraft, expected: ScheduledPlanEditBaseline,
                                         in context: ModelContext) throws {
        guard !draft.muscleGroups.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw DailyPlanServiceError.emptyMuscleGroups
        }
        let allowed = Set(try context.fetch(FetchDescriptor<Exercise>()).filter(isStrengthExercise).map(\.id))
        let original: [DailyPlanExerciseInput]
        if case .strength(let old)? = expected.draft { original = old.exercises } else { original = [] }
        for input in draft.exercises where !original.contains(input) {
            guard allowed.contains(input.exerciseID) else {
                throw WellnessToolError.invalidValue("请选择力量训练动作。有氧或跳绳可单独更换训练类型。")
            }
            guard input.restSeconds >= 0, !input.plannedSets.isEmpty, input.plannedSets.allSatisfy({
                $0.weight.isFinite && $0.weight >= 0 && $0.reps > 0 && ($0.prescription?.isValid ?? true)
            }) else { throw WellnessToolError.invalidValue("请检查各组目标和休息时长。") }
        }
    }

    private static func replace(_ schedule: ScheduledWorkout, with draft: ScheduledPlanDraft,
                                expected: ScheduledPlanEditBaseline, in context: ModelContext,
                                commit: (ModelContext) throws -> Void) throws -> ScheduledWorkout {
        let day = TrainingScheduleDate.localDay(schedule)
        let zone = schedule.plannedTimeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? .current
        guard let anchor = MealLocalDay.date(day, timeZone: zone) else {
            throw ConfirmedTrainingPlanError.conflict("原训练日期无法读取")
        }
        let preference = try TrainingPreferenceService.current(in: context, on: anchor)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let template = WorkoutTemplate(name: draft.kind.title, weekday: calendar.component(.weekday, from: anchor),
            isActive: false, isOneOff: true, plannedForDate: anchor, trainingPreferenceSnapshotJSON: preference?.snapshotJSON)
        template.plannedForDate = anchor
        var rows: [(item: TemplateExercise, snapshot: ScheduledWorkoutExerciseSnapshot)] = []
        switch draft {
        case .strength(let strength):
            let groups = strength.muscleGroups.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            template.name = "\(groups.prefix(3).joined(separator: " + ")) · 当天菜单"
            template.focusMuscleGroups = groups
            template.defaultPlanPattern = strength.defaultPlanPattern
            rows = try DailyPlanService.strengthPlanRows(templateID: template.id, inputs: strength.exercises, in: context)
        case .cardio(let cardio):
            let row = try cardioRow(cardio, expected: expected, templateID: template.id, in: context)
            template.name = row.snapshot.exerciseName
            template.focusMuscleGroups = ["心肺"]
            rows = [row]
        case .jumpRope:
            break
        }
        let successor = ScheduledWorkout(templateID: template.id, templateName: template.name,
            plannedDate: anchor, isManuallyScheduled: true, planSnapshot: rows.map(\.snapshot))
        successor.plannedDate = anchor
        successor.plannedLocalDay = day
        successor.plannedTimeZoneIdentifier = zone.identifier
        if case .jumpRope(let rope) = draft { successor.jumpRopePlan = rope }
        let replacement = OwnerScheduleReplacement(predecessorID: schedule.id, localDay: day,
            predecessorDigest: try OwnerScheduleReplacement.digest(schedule))
        successor.ownerPlanReplacementJSON = String(decoding: try JSONEncoder().encode(replacement), as: UTF8.self)
        let before = ScheduleManagementState(schedule)
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            schedule.status = .skipped
            schedule.skipReason = OwnerScheduleReplacement.archiveReason(successorID: successor.id)
            schedule.reminderDate = nil
            schedule.updatedAt = .now
            context.insert(template)
            rows.forEach { context.insert($0.item) }
            context.insert(successor)
            let all = try context.fetch(FetchDescriptor<ScheduledWorkout>())
            _ = try ConfirmedDailyTrainingPlanService.validatedOwnerReplacements(in: all)
            try commit(context)
            guard !context.hasChanges else { throw ScheduleServiceError.unsavedChanges }
            Task { await NotificationService.syncWorkoutReminders(all) }
            return successor
        } catch {
            before.restore(schedule)
            context.rollback()
            throw error
        }
    }

    private static func cardioRow(_ draft: CardioScheduledPlanDraft, expected: ScheduledPlanEditBaseline,
                                  templateID: UUID, in context: ModelContext)
    throws -> (item: TemplateExercise, snapshot: ScheduledWorkoutExerciseSnapshot) {
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let resolved = resolvedCardioChoice(exerciseID: draft.exerciseID, exerciseName: draft.exerciseName, in: catalog)
        let name = resolved.exerciseName
        let matches = catalog.filter { $0.id == resolved.exerciseID && !$0.isArchived && $0.volumeUnit == .second }
        let choice = CardioScheduledPlanChoice(exerciseID: resolved.exerciseID, exerciseName: name)
        let isPreviousChoice: Bool
        if case .cardio(let previous)? = expected.draft {
            let resolvedPrevious = resolvedCardioChoice(exerciseID: previous.exerciseID, exerciseName: previous.exerciseName, in: catalog)
            isPreviousChoice = resolvedPrevious.exerciseID == resolved.exerciseID && resolvedPrevious.exerciseName == name
        } else { isPreviousChoice = false }
        guard matches.count == 1, let exercise = matches.first, !name.isEmpty,
              isPreviousChoice || cardioChoices(from: [exercise]).contains(choice),
              CardioWorkoutPresentation.symbol(name: name, muscle: exercise.muscleGroup,
                  equipment: exercise.equipment, unit: exercise.volumeUnit) != nil,
              draft.targetSeconds.map({ (1...86_400).contains($0) }) ?? true else {
            throw WellnessToolError.invalidValue("请选择有效的有氧项目并检查计划时长。")
        }
        let seconds = draft.targetSeconds ?? 0
        var set = WorkoutSetPlan(weight: 0, reps: seconds, actualDefaultPolicy: .blank)
        set.reps = seconds
        let item = TemplateExercise(templateID: templateID, exerciseID: exercise.id, order: 0, targetSets: 1,
            minReps: seconds, maxReps: seconds, targetWeight: 0, restSeconds: 0, plannedSets: [set],
            planPattern: .fixed, patternSource: .exerciseOverride)
        let snapshot = ScheduledWorkoutExerciseSnapshot(id: item.id, exerciseID: exercise.id,
            exerciseName: name, muscleGroup: exercise.muscleGroup, equipment: exercise.equipment,
            exerciseNotes: draft.notes, referenceURL: exercise.referenceURL, volumeUnit: .second,
            order: 0, targetSets: 1, minReps: seconds, maxReps: seconds, targetWeight: 0, restSeconds: 0,
            plannedSets: [set], planPattern: .fixed, patternSource: .exerciseOverride)
        return (item, snapshot)
    }
}
