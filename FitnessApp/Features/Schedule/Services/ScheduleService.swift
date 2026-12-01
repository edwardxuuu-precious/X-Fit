import Foundation
import SwiftData

enum ScheduleServiceError: LocalizedError, Equatable {
    case immutableSchedule
    case cannotSkipRecordedWorkout
    case duplicateSchedule
    case occupiedDay
    case unsavedChanges
    case staleUndo
    case invalidSwap
    case staleSwap

    var errorDescription: String? {
        switch self {
        case .immutableSchedule:
            return "已经开始或完成的训练不能再调整日期。"
        case .cannotSkipRecordedWorkout:
            return "进行中、已完成或已有实际记录的训练不能跳过。"
        case .duplicateSchedule:
            return "这一天已经安排了同一个训练计划。"
        case .occupiedDay:
            return "这一天已有另一场力量训练，请选择其他日期。"
        case .unsavedChanges:
            return "还有未保存的修改，请保存后再调整安排。"
        case .staleUndo:
            return "这次安排已经再次修改或开始训练，不能撤销旧操作。"
        case .invalidSwap:
            return "请选择不同日期的两堂待练训练。"
        case .staleSwap:
            return "训练安排已变化，请重新预览互换日期。"
        }
    }
}

struct ScheduleManagementState: Equatable {
    var id: UUID
    var templateID: UUID
    var templateName: String
    var plannedDate: Date
    var plannedLocalDay: String?
    var plannedTimeZoneIdentifier: String?
    var originalPlannedDate: Date?
    var statusRaw: String
    var skipReason: String
    var reminderDate: Date?
    var updatedAt: Date
    var planSnapshotJSON: String?
    var confirmedDailyImportJSON: String?
    var jumpRopePlanJSON: String?
    var ownerPlanReplacementJSON: String?

    init(_ schedule: ScheduledWorkout) {
        id = schedule.id; templateID = schedule.templateID; templateName = schedule.templateName
        plannedDate = schedule.plannedDate; plannedLocalDay = schedule.plannedLocalDay
        plannedTimeZoneIdentifier = schedule.plannedTimeZoneIdentifier; originalPlannedDate = schedule.originalPlannedDate
        statusRaw = schedule.statusRaw; skipReason = schedule.skipReason; reminderDate = schedule.reminderDate
        updatedAt = schedule.updatedAt; planSnapshotJSON = schedule.planSnapshotJSON
        confirmedDailyImportJSON = schedule.confirmedDailyImportJSON; jumpRopePlanJSON = schedule.jumpRopePlanJSON
        ownerPlanReplacementJSON = schedule.ownerPlanReplacementJSON
    }

    func restore(_ schedule: ScheduledWorkout) {
        schedule.templateID = templateID; schedule.templateName = templateName
        schedule.plannedDate = plannedDate; schedule.plannedLocalDay = plannedLocalDay
        schedule.plannedTimeZoneIdentifier = plannedTimeZoneIdentifier; schedule.originalPlannedDate = originalPlannedDate
        schedule.statusRaw = statusRaw; schedule.skipReason = skipReason; schedule.reminderDate = reminderDate
        schedule.updatedAt = updatedAt; schedule.planSnapshotJSON = planSnapshotJSON
        schedule.confirmedDailyImportJSON = confirmedDailyImportJSON; schedule.jumpRopePlanJSON = jumpRopePlanJSON
        schedule.ownerPlanReplacementJSON = ownerPlanReplacementJSON
    }
}

struct ScheduleManagementUndo {
    let scheduleID: UUID
    let originalDate: Date
    let newDate: Date
    fileprivate let before: ScheduleManagementState
    fileprivate let after: ScheduleManagementState
    fileprivate let sourceAfter: [UUID: String]
}

struct ScheduleSwapPreview: Equatable {
    struct Entry: Equatable {
        fileprivate let schedule: ScheduleManagementState
        fileprivate let day: ScheduleSwapDay

        var id: UUID { schedule.id }
        var title: String { schedule.templateName }
        var localDay: String { day.localDay }
    }

    let first: Entry
    let second: Entry
    fileprivate let fallbackTimeZone: TimeZone
    fileprivate let weeklySources: [UUID: String]
}

fileprivate struct ScheduleSwapDay: Equatable {
    let localDay: String
    let date: Date
    let timeZone: TimeZone

    init(schedule: ScheduledWorkout, fallbackTimeZone: TimeZone) throws {
        let zone: TimeZone
        if let identifier = schedule.plannedTimeZoneIdentifier {
            guard let stored = TimeZone(identifier: identifier) else {
                throw ConfirmedTrainingPlanError.conflict("日程时区无效，无法互换")
            }
            zone = stored
        } else {
            zone = fallbackTimeZone
        }
        let day = schedule.plannedLocalDay ?? TrainingLocalDate.key(schedule.plannedDate, timeZone: zone)
        guard let anchor = MealLocalDay.date(day, timeZone: zone) else {
            throw ConfirmedTrainingPlanError.conflict("日程日期与时区不一致")
        }
        localDay = day
        date = anchor
        timeZone = zone
    }
}

@MainActor
enum ScheduleService {
    /// Marks every unfinished schedule as revoked while retaining its row, identifier and links.
    @discardableResult
    static func revokeAllUnfinished(reason: String, in context: ModelContext) throws -> Int {
        let normalizedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedReason.isEmpty else { throw ScheduleServiceError.immutableSchedule }
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let targets = schedules.filter { $0.status == .planned || $0.status == .inProgress }
        for schedule in targets {
            schedule.status = .skipped
            schedule.skipReason = normalizedReason
            schedule.reminderDate = nil
            schedule.updatedAt = .now
        }
        if !targets.isEmpty {
            try context.save()
            syncNotifications(in: context)
        }
        return targets.count
    }

    static func refreshUpcoming(in context: ModelContext, days: Int = 14) throws {
        let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>())
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let today = Date.now.startOfDay
        _ = days

        let templateByID = Dictionary(templates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for template in templates where !template.isOneOff && template.isActive {
            template.isActive = false
        }

        for schedule in schedules where schedule.plannedDate >= today && schedule.status == .planned {
            guard let template = templateByID[schedule.templateID] else {
                let hasSelfContainedPlan = schedule.planSnapshotJSON != nil
                    || schedule.confirmedDailyImportJSON != nil
                    || schedule.jumpRopePlanJSON != nil
                if hasSelfContainedPlan || schedule.isManuallyScheduled || schedule.originalPlannedDate != nil {
                    continue
                }
                context.delete(schedule)
                continue
            }
            if schedule.templateName != template.name {
                schedule.templateName = template.name
            }

            if !schedule.isManuallyScheduled && schedule.originalPlannedDate == nil {
                context.delete(schedule)
            }
        }
    }

    static func addManual(
        template: WorkoutTemplate,
        on date: Date,
        in context: ModelContext
    ) throws -> ScheduledWorkout {
        let targetDate = date.startOfDay
        let targetDay = TrainingLocalDate.key(targetDate)
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let superseded = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        guard !schedules.contains(where: {
            $0.templateID == template.id
                && $0.status != .skipped
                && !superseded.contains($0.id)
                && TrainingScheduleDate.localDay($0) == targetDay
        }) else {
            throw ScheduleServiceError.duplicateSchedule
        }

        let schedule = ScheduledWorkout(
            templateID: template.id,
            templateName: template.name,
            plannedDate: targetDate,
            isManuallyScheduled: true
        )
        schedule.plannedLocalDay = TrainingLocalDate.key(targetDate)
        schedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
        schedule.planSnapshot = try planSnapshot(templateID: template.id, in: context)
        context.insert(schedule)
        try context.save()
        syncNotifications(in: context)
        return schedule
    }

    static func freezePlanSnapshot(
        for schedule: ScheduledWorkout,
        in context: ModelContext
    ) throws {
        guard schedule.planSnapshot.isEmpty else { return }
        schedule.planSnapshot = try planSnapshot(templateID: schedule.templateID, in: context)
    }

    static func planSnapshot(
        templateID: UUID,
        in context: ModelContext
    ) throws -> [ScheduledWorkoutExerciseSnapshot] {
        let items = try context.fetch(FetchDescriptor<TemplateExercise>(
            predicate: #Predicate { $0.templateID == templateID },
            sortBy: [SortDescriptor(\.order)]
        ))
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        let exerciseByID = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return items.compactMap { item in
            guard let exercise = exerciseByID[item.exerciseID] else { return nil }
            return ScheduledWorkoutExerciseSnapshot(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                muscleGroup: exercise.muscleGroup,
                equipment: exercise.equipment,
                exerciseNotes: exercise.notes,
                referenceURL: exercise.referenceURL,
                volumeUnit: exercise.volumeUnit,
                order: item.order,
                targetSets: item.targetSets,
                minReps: item.minReps,
                maxReps: item.maxReps,
                targetWeight: item.targetWeight,
                restSeconds: item.restSeconds,
                plannedSets: item.plannedSets,
                planPattern: item.planPattern,
                patternSource: item.patternSource
            )
        }
    }

    static func reschedule(
        _ schedule: ScheduledWorkout,
        to date: Date,
        timeZone: TimeZone = .current,
        in context: ModelContext
    ) throws {
        _ = try performReschedule(schedule, to: date, timeZone: timeZone, strictConflicts: false, in: context)
    }

    static func skip(
        _ schedule: ScheduledWorkout,
        reason: String,
        in context: ModelContext
    ) throws {
        _ = try performSkip(schedule, reason: reason, requireCleanContext: false, in: context)
    }

    static func restore(
        _ schedule: ScheduledWorkout,
        in context: ModelContext
    ) throws {
        _ = try performRestore(schedule, requireCleanContext: false, in: context)
    }

    static func canManage(_ schedule: ScheduledWorkout, in context: ModelContext) -> Bool {
        (try? validateUnstarted(schedule, in: context)) != nil
    }

    static func validateUnstarted(_ schedule: ScheduledWorkout, in context: ModelContext) throws {
        try validateScheduleEligibility(schedule, forSkipping: false, in: context)
    }

    private static func validateScheduleEligibility(_ schedule: ScheduledWorkout, forSkipping: Bool,
                                                     in context: ModelContext) throws {
        guard schedule.status == .planned || schedule.status == .skipped,
              !schedule.skipReason.hasPrefix("已由确认修订 "),
              try !ConfirmedDailyTrainingPlanService.isSuperseded(schedule.id, in: context) else {
            throw ScheduleServiceError.immutableSchedule
        }
        let scheduleID: UUID? = schedule.id
        if FatLossBackupService.isRegistered(WorkoutSession.self, in: context) {
            let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(
                predicate: #Predicate { $0.scheduledWorkoutID == scheduleID }
            ))
            if !sessions.isEmpty {
                guard forSkipping else { throw ScheduleServiceError.immutableSchedule }
                guard sessions.allSatisfy({ $0.status == .discarded }),
                      FatLossBackupService.isRegistered(SetLog.self, in: context) else {
                    throw ScheduleServiceError.cannotSkipRecordedWorkout
                }
                let sessionIDs = sessions.map(\.id)
                guard try context.fetchCount(FetchDescriptor<SetLog>(predicate: #Predicate {
                    sessionIDs.contains($0.sessionID) && $0.isCompleted
                })) == 0 else { throw ScheduleServiceError.cannotSkipRecordedWorkout }
            }
        }
        if FatLossBackupService.isRegistered(JumpRopeEntry.self, in: context),
           try context.fetchCount(FetchDescriptor<JumpRopeEntry>(predicate: #Predicate {
               $0.scheduledWorkoutID == scheduleID
           })) > 0 {
            throw forSkipping ? ScheduleServiceError.cannotSkipRecordedWorkout : ScheduleServiceError.immutableSchedule
        }
    }

    static func validateManagedReschedule(_ schedule: ScheduledWorkout, to date: Date, timeZone: TimeZone = .current,
                                          in context: ModelContext) throws {
        let target = try rescheduleTarget(date, timeZone: timeZone)
        try validateReschedule(schedule, to: target.date, timeZone: timeZone, strictConflicts: true, localDay: target.localDay, in: context)
        _ = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
    }

    private static func validateReschedule(_ schedule: ScheduledWorkout, to date: Date, timeZone: TimeZone = .current,
                                           strictConflicts: Bool, localDay: String? = nil, in context: ModelContext) throws {
        if strictConflicts && context.hasChanges { throw ScheduleServiceError.unsavedChanges }
        try validateUnstarted(schedule, in: context)
        let day = localDay ?? TrainingLocalDate.key(date, timeZone: timeZone)
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        try validatePlacement(schedule, on: day, schedules: schedules, strictConflicts: strictConflicts, timeZone: timeZone, in: context)
    }

    private static func validatePlacement(_ schedule: ScheduledWorkout, on day: String, schedules: [ScheduledWorkout],
                                          strictConflicts: Bool, excluding: Set<UUID> = [],
                                          timeZone: TimeZone = .current, in context: ModelContext) throws {
        let superseded = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        let peers = schedules.filter {
            $0.id != schedule.id && !excluding.contains($0.id)
                && !superseded.contains($0.id)
                && TrainingScheduleDate.localDay($0, timeZone: timeZone) == day
        }
        guard !peers.contains(where: {
            $0.templateID == schedule.templateID
                && ($0.status == .planned || $0.status == .inProgress)
        }) else {
            throw ScheduleServiceError.duplicateSchedule
        }
        guard strictConflicts else { return }
        let links = FatLossBackupService.isRegistered(ProgramWorkoutLink.self, in: context)
            ? try context.fetch(FetchDescriptor<ProgramWorkoutLink>()) : []
        let revisions = FatLossBackupService.isRegistered(TrainingProgramRevision.self, in: context)
            ? try context.fetch(FetchDescriptor<TrainingProgramRevision>()) : []
        let cardioIDs = TrainingDateMenuService.cardioScheduleIDs(schedules: schedules, links: links, revisions: revisions)
            .union(schedules.filter { CardioWorkoutPresentation.plan($0) != nil }.map(\.id))
        guard !cardioIDs.contains(schedule.id) else { return }
        if peers.contains(where: { !cardioIDs.contains($0.id) && $0.status != .skipped }) {
            throw ScheduleServiceError.occupiedDay
        }
        if FatLossBackupService.isRegistered(WorkoutSession.self, in: context) {
            let actuals = try context.fetch(FetchDescriptor<WorkoutSession>()).filter {
                $0.scheduledWorkoutID != schedule.id && $0.status != .discarded
                    && TrainingHistoryDate.localDay($0, timeZone: timeZone) == day
            }
            let exercises = FatLossBackupService.isRegistered(SessionExercise.self, in: context)
                ? try context.fetch(FetchDescriptor<SessionExercise>()) : []
            let logs = FatLossBackupService.isRegistered(SetLog.self, in: context)
                ? try context.fetch(FetchDescriptor<SetLog>()) : []
            if actuals.contains(where: { session in
                !(session.scheduledWorkoutID.map { cardioIDs.contains($0) } ?? false)
                    && CardioWorkoutPresentation.actual(session, exercises: exercises, logs: logs) == nil
            }) { throw ScheduleServiceError.occupiedDay }
        }
    }

    private struct SwapMove {
        let schedule: ScheduledWorkout
        let destination: ScheduleSwapDay
        let source: ConfirmedScheduleAdjustmentCapture
    }

    static func previewSwap(firstID: UUID, secondID: UUID, timeZone: TimeZone = .current,
                            in context: ModelContext) throws -> ScheduleSwapPreview {
        try prepareSwap(firstID: firstID, secondID: secondID, timeZone: timeZone, in: context).preview
    }

    static func swap(_ expected: ScheduleSwapPreview, in context: ModelContext,
                     commit: (ModelContext) throws -> Void = { try $0.save() }) throws {
        let swap = try prepareSwap(firstID: expected.first.id, secondID: expected.second.id,
            timeZone: expected.fallbackTimeZone, in: context)
        guard swap.preview == expected else { throw ScheduleServiceError.staleSwap }
        let verification = ModelContext(context.container)
        let persisted = try prepareSwap(firstID: expected.first.id, secondID: expected.second.id,
            timeZone: expected.fallbackTimeZone, in: verification)
        guard persisted.preview == expected else { throw ScheduleServiceError.staleSwap }

        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            let timestamp = Date.now
            for move in swap.moves {
                moveSchedule(move.schedule, to: move.destination.date,
                    localDay: move.destination.localDay, timeZone: move.destination.timeZone)
                move.schedule.updatedAt = timestamp
            }
            for move in swap.moves {
                try ConfirmedTrainingPlanService.appendScheduleAdjustment(move.schedule,
                    capture: move.source, kind: "reschedule", in: context)
            }
            for move in swap.moves {
                _ = try ConfirmedTrainingPlanService.captureScheduleAdjustment(move.schedule, in: context)
            }
            try commit(context)
            guard !context.hasChanges else {
                throw ConfirmedTrainingPlanError.conflict("日程提交未完成；互换已回滚")
            }
        } catch {
            context.rollback()
            throw error
        }
        syncNotifications(in: context)
    }

    private static func prepareSwap(firstID: UUID, secondID: UUID, timeZone: TimeZone,
                                    in context: ModelContext) throws -> (preview: ScheduleSwapPreview, moves: [SwapMove]) {
        guard !context.hasChanges else { throw ScheduleServiceError.unsavedChanges }
        guard firstID != secondID else { throw ScheduleServiceError.invalidSwap }
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let selected = Set([firstID, secondID])
        let matches = schedules.filter { selected.contains($0.id) }
        guard matches.count == 2,
              let first = matches.first(where: { $0.id == firstID }),
              let second = matches.first(where: { $0.id == secondID }) else {
            throw ScheduleServiceError.staleSwap
        }
        let firstDay = try ScheduleSwapDay(schedule: first, fallbackTimeZone: timeZone)
        let secondDay = try ScheduleSwapDay(schedule: second, fallbackTimeZone: timeZone)
        guard firstDay.localDay != secondDay.localDay else { throw ScheduleServiceError.invalidSwap }
        let excluded = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules).union(selected)
        let moves = try zip([first, second], [secondDay, firstDay]).map { schedule, destination in
            guard schedule.statusRaw == ScheduleStatus.planned.rawValue else {
                throw ScheduleServiceError.immutableSchedule
            }
            try validateUnstarted(schedule, in: context)
            try validatePlacement(schedule, on: destination.localDay, schedules: schedules,
                strictConflicts: true, excluding: excluded, timeZone: timeZone, in: context)
            let source = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
            return SwapMove(schedule: schedule, destination: destination, source: source)
        }
        var weeklySources: [UUID: String] = [:]
        for move in moves {
            for source in move.source.weekly {
                weeklySources[source.revision.id] = source.revision.snapshotJSON
            }
        }
        let preview = ScheduleSwapPreview(
            first: .init(schedule: ScheduleManagementState(first), day: firstDay),
            second: .init(schedule: ScheduleManagementState(second), day: secondDay),
            fallbackTimeZone: timeZone, weeklySources: weeklySources)
        return (preview, moves)
    }

    static func rescheduleManaged(_ schedule: ScheduledWorkout, to date: Date, timeZone: TimeZone = .current,
                                  in context: ModelContext,
                                  commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> ScheduleManagementUndo {
        try performReschedule(schedule, to: date, timeZone: timeZone, strictConflicts: true, in: context, commit: commit)
    }

    /// The selected civil day and its zone own the date value. Confirmed imports use local
    /// noon as this date-only anchor, so management must use the same exact representation.
    private static func rescheduleTarget(_ date: Date, timeZone: TimeZone) throws -> (date: Date, localDay: String) {
        let day = TrainingLocalDate.key(date, timeZone: timeZone)
        guard let anchor = MealLocalDay.date(day, timeZone: timeZone) else {
            throw ConfirmedTrainingPlanError.conflict("改期日期与时区不一致")
        }
        return (anchor, day)
    }

    private static func performReschedule(_ schedule: ScheduledWorkout, to date: Date, timeZone: TimeZone,
                                          strictConflicts: Bool,
                                          in context: ModelContext,
                                          commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> ScheduleManagementUndo {
        let target = try rescheduleTarget(date, timeZone: timeZone)
        try validateReschedule(schedule, to: target.date, timeZone: timeZone, strictConflicts: strictConflicts, localDay: target.localDay, in: context)
        return try mutate(schedule, kind: "reschedule", requireCleanContext: strictConflicts, in: context, commit: commit) {
            moveSchedule(schedule, to: target.date, localDay: target.localDay, timeZone: timeZone)
            schedule.status = .planned
            schedule.skipReason = ""
        }
    }

    private static func moveSchedule(_ schedule: ScheduledWorkout, to date: Date, localDay: String, timeZone: TimeZone) {
        if schedule.originalPlannedDate == nil { schedule.originalPlannedDate = schedule.plannedDate }
        schedule.plannedDate = date
        schedule.plannedLocalDay = localDay
        schedule.plannedTimeZoneIdentifier = timeZone.identifier
    }

    static func skipManaged(_ schedule: ScheduledWorkout, reason: String, in context: ModelContext,
                            commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> ScheduleManagementUndo {
        try performSkip(schedule, reason: reason, requireCleanContext: true, in: context, commit: commit)
    }

    private static func performSkip(_ schedule: ScheduledWorkout, reason: String, requireCleanContext: Bool,
                                     in context: ModelContext,
                                     commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> ScheduleManagementUndo {
        guard schedule.status == .planned else { throw ScheduleServiceError.immutableSchedule }
        return try mutate(schedule, kind: nil, requireCleanContext: requireCleanContext, forSkipping: true, in: context, commit: commit) {
            schedule.status = .skipped
            schedule.skipReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
            schedule.reminderDate = nil
        }
    }

    static func restoreManaged(_ schedule: ScheduledWorkout, in context: ModelContext,
                               commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> ScheduleManagementUndo {
        try performRestore(schedule, requireCleanContext: true, in: context, commit: commit)
    }

    private static func performRestore(_ schedule: ScheduledWorkout, requireCleanContext: Bool, in context: ModelContext,
                                       commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> ScheduleManagementUndo {
        guard schedule.status == .skipped else { throw ScheduleServiceError.immutableSchedule }
        try validateReschedule(schedule, to: schedule.plannedDate, strictConflicts: requireCleanContext,
            localDay: TrainingScheduleDate.localDay(schedule), in: context)
        return try mutate(schedule, kind: nil, requireCleanContext: requireCleanContext, in: context, commit: commit) {
            schedule.status = .planned
            schedule.skipReason = ""
        }
    }

    static func undoManaged(_ undo: ScheduleManagementUndo, in context: ModelContext,
                            commit: (ModelContext) throws -> Void = { try $0.save() }) throws {
        guard !context.hasChanges,
              let schedule = try context.fetch(FetchDescriptor<ScheduledWorkout>()).first(where: { $0.id == undo.scheduleID }),
              ScheduleManagementState(schedule) == undo.after,
              try sourceSnapshots(for: schedule, in: context) == undo.sourceAfter else {
            throw ScheduleServiceError.staleUndo
        }
        do { try validateUnstarted(schedule, in: context) }
        catch { throw ScheduleServiceError.staleUndo }
        if undo.before.statusRaw == ScheduleStatus.planned.rawValue {
            let undoTimeZone = undo.before.plannedTimeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? .current
            try validateReschedule(schedule, to: undo.before.plannedDate, timeZone: undoTimeZone, strictConflicts: true,
                localDay: undo.before.plannedLocalDay, in: context)
        }
        _ = try mutate(schedule, kind: "reschedule", in: context, commit: commit) {
            // Preserve the append-only provenance; append the inverse date action below.
            let provenance = schedule.confirmedDailyImportJSON
            undo.before.restore(schedule)
            schedule.confirmedDailyImportJSON = provenance
        }
    }

    private static func mutate(_ schedule: ScheduledWorkout, kind: String?, requireCleanContext: Bool = true,
                                forSkipping: Bool = false, in context: ModelContext,
                                commit: (ModelContext) throws -> Void,
                                change: () throws -> Void) throws -> ScheduleManagementUndo {
        let hadChanges = context.hasChanges
        if requireCleanContext && hadChanges { throw ScheduleServiceError.unsavedChanges }
        try validateScheduleEligibility(schedule, forSkipping: forSkipping, in: context)
        let capture = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
        let before = ScheduleManagementState(schedule)
        let previousSources = capture.weekly.map { ($0.revision, $0.revision.snapshotJSON) }
        let autosave = context.autosaveEnabled; context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            try change()
            schedule.updatedAt = .now
            if let kind { try ConfirmedTrainingPlanService.appendScheduleAdjustment(schedule, capture: capture, kind: kind, in: context) }
            _ = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
            let after = ScheduleManagementState(schedule)
            let sourceAfter = try sourceSnapshots(for: schedule, in: context)
            try commit(context)
            guard !context.hasChanges else {
                throw ConfirmedTrainingPlanError.conflict("日程提交未完成；暂存调整已回滚")
            }
            syncNotifications(in: context)
            return ScheduleManagementUndo(scheduleID: schedule.id, originalDate: before.plannedDate, newDate: after.plannedDate,
                before: before, after: after, sourceAfter: sourceAfter)
        } catch {
            before.restore(schedule)
            for (revision, json) in previousSources { revision.snapshotJSON = json }
            if !hadChanges { context.rollback() }
            throw error
        }
    }

    private static func sourceSnapshots(for schedule: ScheduledWorkout, in context: ModelContext) throws -> [UUID: String] {
        let capture = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
        return Dictionary(capture.weekly.map { ($0.revision.id, $0.revision.snapshotJSON) }, uniquingKeysWith: { first, _ in first })
    }

    static func canDeleteManual(
        _ schedule: ScheduledWorkout,
        schedules: [ScheduledWorkout],
        links: [ProgramWorkoutLink],
        revisions: [TrainingProgramRevision],
        sessions: [WorkoutSession],
        jumpRopeEntries: [JumpRopeEntry]
    ) -> Bool {
        guard schedule.isManuallyScheduled, schedule.status == .planned || schedule.status == .skipped else {
            return false
        }
        guard !ConfirmedDailyTrainingPlanService.protectedReplacementScheduleIDs(in: schedules).contains(schedule.id),
              !schedule.skipReason.hasPrefix("已由确认修订 "),
              schedule.confirmedDailyImportJSON == nil else {
            return false
        }
        guard !sessions.contains(where: { $0.scheduledWorkoutID == schedule.id }),
              !jumpRopeEntries.contains(where: { $0.scheduledWorkoutID == schedule.id }) else {
            return false
        }
        let sealedRevisionIDs = Set(revisions.filter { $0.snapshot?.confirmedImport != nil }.map(\.id))
        if links.contains(where: { link in
            link.scheduledWorkoutID == schedule.id
                && link.trainingProgramRevisionID.map(sealedRevisionIDs.contains) == true
        }) {
            return false
        }
        return true
    }

    static func deleteManual(
        _ schedule: ScheduledWorkout,
        in context: ModelContext
    ) throws {
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let jumpRopeEntries = FatLossBackupService.isRegistered(JumpRopeEntry.self, in: context)
            ? try context.fetch(FetchDescriptor<JumpRopeEntry>())
            : []
        let links = FatLossBackupService.isRegistered(ProgramWorkoutLink.self, in: context)
            ? try context.fetch(FetchDescriptor<ProgramWorkoutLink>())
            : []
        let revisions = FatLossBackupService.isRegistered(TrainingProgramRevision.self, in: context)
            ? try context.fetch(FetchDescriptor<TrainingProgramRevision>())
            : []
        guard canDeleteManual(
            schedule,
            schedules: schedules,
            links: links,
            revisions: revisions,
            sessions: sessions,
            jumpRopeEntries: jumpRopeEntries
        ) else {
            throw ScheduleServiceError.immutableSchedule
        }
        let templateID = schedule.templateID
        let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>())
        let templateItems = try context.fetch(FetchDescriptor<TemplateExercise>())

        let previousAutosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = previousAutosave }
        do {
            links.filter { $0.scheduledWorkoutID == schedule.id }.forEach(context.delete)
            context.delete(schedule)
            if let template = templates.first(where: { $0.id == templateID && $0.isOneOff }),
               !schedules.contains(where: { $0.id != schedule.id && $0.templateID == templateID }) {
                templateItems
                    .filter { $0.templateID == templateID }
                    .forEach(context.delete)
                context.delete(template)
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        syncNotifications(in: context)
    }

    static func canDeleteTemplate(
        _ template: WorkoutTemplate,
        schedules: [ScheduledWorkout],
        links: [ProgramWorkoutLink],
        revisions: [TrainingProgramRevision],
        sessions: [WorkoutSession]
    ) -> Bool {
        let protected = ConfirmedDailyTrainingPlanService.protectedReplacementScheduleIDs(in: schedules)
        let sealedRevisionIDs = Set(revisions.filter { $0.snapshot?.confirmedImport != nil }.map(\.id))
        let linkedScheduleIDs = Set(links.filter { link in
            link.trainingProgramRevisionID.map(sealedRevisionIDs.contains) == true
        }.map(\.scheduledWorkoutID))
        let allLinkedScheduleIDs = Set(links.map(\.scheduledWorkoutID))
        if sessions.contains(where: { $0.templateID == template.id && $0.status == .inProgress }) {
            return false
        }
        return !schedules.contains { schedule in
            guard schedule.templateID == template.id else { return false }
            return schedule.status == .inProgress
                || protected.contains(schedule.id)
                || schedule.confirmedDailyImportJSON != nil
                || linkedScheduleIDs.contains(schedule.id)
                || (allLinkedScheduleIDs.contains(schedule.id) && schedule.status == .planned)
        }
    }

    static func deleteTemplate(
        _ template: WorkoutTemplate,
        in context: ModelContext
    ) throws {
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let templateItems = try context.fetch(FetchDescriptor<TemplateExercise>())
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let jumpRopeEntries = FatLossBackupService.isRegistered(JumpRopeEntry.self, in: context)
            ? try context.fetch(FetchDescriptor<JumpRopeEntry>())
            : []
        let links = FatLossBackupService.isRegistered(ProgramWorkoutLink.self, in: context)
            ? try context.fetch(FetchDescriptor<ProgramWorkoutLink>())
            : []
        let revisions = FatLossBackupService.isRegistered(TrainingProgramRevision.self, in: context)
            ? try context.fetch(FetchDescriptor<TrainingProgramRevision>())
            : []

        guard canDeleteTemplate(
            template,
            schedules: schedules,
            links: links,
            revisions: revisions,
            sessions: sessions
        ) else {
            throw ScheduleServiceError.immutableSchedule
        }

        let linkedIDs = Set(links.map(\.scheduledWorkoutID))
        let sessionScheduleIDs = Set(sessions.compactMap(\.scheduledWorkoutID))
        let ropeScheduleIDs = Set(jumpRopeEntries.compactMap(\.scheduledWorkoutID))

        let previousAutosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = previousAutosave }
        do {
            templateItems
                .filter { $0.templateID == template.id }
                .forEach(context.delete)
            for schedule in schedules where schedule.templateID == template.id {
                if schedule.status == .planned,
                   !sessionScheduleIDs.contains(schedule.id),
                   !ropeScheduleIDs.contains(schedule.id) {
                    context.delete(schedule)
                } else if schedule.status == .skipped,
                          !linkedIDs.contains(schedule.id),
                          !sessionScheduleIDs.contains(schedule.id),
                          !ropeScheduleIDs.contains(schedule.id),
                          !schedule.skipReason.hasPrefix("已由确认修订 ") {
                    context.delete(schedule)
                }
            }
            context.delete(template)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        syncNotifications(in: context)
    }

    private static func syncNotifications(in context: ModelContext) {
        guard let allSchedules = try? context.fetch(FetchDescriptor<ScheduledWorkout>()) else { return }
        Task {
            await NotificationService.syncWorkoutReminders(allSchedules)
        }
    }
}
