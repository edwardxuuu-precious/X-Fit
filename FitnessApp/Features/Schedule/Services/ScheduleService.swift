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

struct EarlyExecutionShiftItem: Equatable, Identifiable {
    let scheduleID: UUID
    let title: String
    let fromLocalDay: String
    let toLocalDay: String

    var id: UUID { scheduleID }
}

struct EarlyExecutionShiftPlan: Equatable {
    let targetScheduleID: UUID?
    let targetTitle: String
    let originalLocalDay: String
    let targetLocalDay: String
    let shiftedItems: [EarlyExecutionShiftItem]

    var hasChanges: Bool { originalLocalDay > targetLocalDay }
}

struct StagedEarlyExecutionShift {
    let plan: EarlyExecutionShiftPlan
    fileprivate let scheduleSnapshots: [(schedule: ScheduledWorkout, before: ScheduleManagementState)]
    fileprivate let revisionSnapshots: [(revision: TrainingProgramRevision, snapshotJSON: String)]

    @MainActor func restore() {
        for (schedule, before) in scheduleSnapshots {
            before.restore(schedule)
        }
        for (revision, json) in revisionSnapshots {
            revision.snapshotJSON = json
        }
    }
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

    static func validateSkippable(_ schedule: ScheduledWorkout, in context: ModelContext) throws {
        try validateScheduleEligibility(schedule, forSkipping: true, in: context)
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

        let beforeSchedules = swap.moves.map { ($0.schedule, ScheduleManagementState($0.schedule)) }
        var seenRevisions = Set<UUID>()
        var previousWeeklySources: [(TrainingProgramRevision, String)] = []
        for move in swap.moves {
            for entry in move.source.weekly where seenRevisions.insert(entry.revision.id).inserted {
                previousWeeklySources.append((entry.revision, entry.revision.snapshotJSON))
            }
        }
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
            for (schedule, state) in beforeSchedules {
                state.restore(schedule)
            }
            for (revision, json) in previousWeeklySources {
                revision.snapshotJSON = json
            }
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

    static func refreshReminders(in context: ModelContext) {
        syncNotifications(in: context)
    }

    private struct EarlyExecutionShiftMove {
        let schedule: ScheduledWorkout
        let fromLocalDay: String
        let toDate: Date
        let toLocalDay: String
        let timeZone: TimeZone
    }

    private static func shiftedLocalDay(_ day: String, byDays offset: Int,
                                        timeZone: TimeZone) -> (date: Date, localDay: String)? {
        guard let anchor = MealLocalDay.date(day, timeZone: timeZone) else { return nil }
        let calendar = TrainingLocalDate.gregorianCalendar(for: timeZone)
        guard let shiftedDate = calendar.date(byAdding: .day, value: offset, to: anchor) else { return nil }
        let key = TrainingLocalDate.key(shiftedDate, timeZone: timeZone)
        guard let targetAnchor = MealLocalDay.date(key, timeZone: timeZone) else { return nil }
        return (targetAnchor, key)
    }

    private static func eligibleEarlyShiftMoves(
        excluding targetScheduleID: UUID?,
        from startDay: String,
        before endDay: String,
        restrictTo allowedIDs: Set<UUID>?,
        timeZone: TimeZone,
        schedules: [ScheduledWorkout],
        in context: ModelContext
    ) throws -> [EarlyExecutionShiftMove] {
        let superseded = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        let recordedSessionScheduleIDs: Set<UUID>
        if FatLossBackupService.isRegistered(WorkoutSession.self, in: context) {
            let discardedRaw = WorkoutSessionStatus.discarded.rawValue
            let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate {
                $0.statusRaw != discardedRaw
            }))
            recordedSessionScheduleIDs = Set(sessions.compactMap(\.scheduledWorkoutID))
        } else {
            recordedSessionScheduleIDs = []
        }
        let recordedRopeScheduleIDs: Set<UUID>
        if FatLossBackupService.isRegistered(JumpRopeEntry.self, in: context) {
            let entries = try context.fetch(FetchDescriptor<JumpRopeEntry>())
            recordedRopeScheduleIDs = Set(entries.compactMap(\.scheduledWorkoutID))
        } else {
            recordedRopeScheduleIDs = []
        }

        let candidates = schedules.compactMap { row -> (schedule: ScheduledWorkout, fromDay: String)? in
            guard row.id != targetScheduleID,
                  allowedIDs.map({ $0.contains(row.id) }) ?? true,
                  !superseded.contains(row.id),
                  row.status == .planned,
                  !row.skipReason.hasPrefix("已由确认修订 "),
                  !recordedSessionScheduleIDs.contains(row.id),
                  !recordedRopeScheduleIDs.contains(row.id) else {
                return nil
            }
            let day = TrainingScheduleDate.localDay(row, timeZone: timeZone)
            guard day >= startDay && day < endDay else { return nil }
            return (row, day)
        }.sorted { lhs, rhs in
            if lhs.fromDay != rhs.fromDay { return lhs.fromDay < rhs.fromDay }
            if lhs.schedule.plannedDate != rhs.schedule.plannedDate {
                return lhs.schedule.plannedDate < rhs.schedule.plannedDate
            }
            return lhs.schedule.id.uuidString < rhs.schedule.id.uuidString
        }

        return try candidates.map { candidate in
            let rowZone = candidate.schedule.plannedTimeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? timeZone
            guard let shifted = shiftedLocalDay(candidate.fromDay, byDays: 1, timeZone: rowZone) else {
                throw ConfirmedTrainingPlanError.conflict("顺延日期与时区不一致")
            }
            return EarlyExecutionShiftMove(
                schedule: candidate.schedule,
                fromLocalDay: candidate.fromDay,
                toDate: shifted.date,
                toLocalDay: shifted.localDay,
                timeZone: rowZone
            )
        }
    }

    static func previewEarlyExecutionShift(
        for schedule: ScheduledWorkout,
        toToday now: Date = .now,
        timeZone: TimeZone = .current,
        in context: ModelContext
    ) throws -> EarlyExecutionShiftPlan? {
        let todayDay = TrainingLocalDate.key(now, timeZone: timeZone)
        let originalDay = TrainingScheduleDate.localDay(schedule, timeZone: timeZone)
        guard originalDay > todayDay else { return nil }
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let moves = try eligibleEarlyShiftMoves(
            excluding: schedule.id,
            from: todayDay,
            before: originalDay,
            restrictTo: nil,
            timeZone: timeZone,
            schedules: schedules,
            in: context
        )
        return EarlyExecutionShiftPlan(
            targetScheduleID: schedule.id,
            targetTitle: TrainingWorkoutPresentation.upcoming(schedule).title,
            originalLocalDay: originalDay,
            targetLocalDay: todayDay,
            shiftedItems: moves.map {
                EarlyExecutionShiftItem(
                    scheduleID: $0.schedule.id,
                    title: TrainingWorkoutPresentation.upcoming($0.schedule).title,
                    fromLocalDay: $0.fromLocalDay,
                    toLocalDay: $0.toLocalDay
                )
            }
        )
    }

    static func previewEarlyExecutionShift(
        fromFutureLocalDay originalDay: String,
        title: String,
        toToday now: Date = .now,
        timeZone: TimeZone = .current,
        in context: ModelContext
    ) throws -> EarlyExecutionShiftPlan? {
        let todayDay = TrainingLocalDate.key(now, timeZone: timeZone)
        guard originalDay > todayDay else { return nil }
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let moves = try eligibleEarlyShiftMoves(
            excluding: nil,
            from: todayDay,
            before: originalDay,
            restrictTo: nil,
            timeZone: timeZone,
            schedules: schedules,
            in: context
        )
        return EarlyExecutionShiftPlan(
            targetScheduleID: nil,
            targetTitle: TrainingWorkoutPresentation.upcoming(title).title,
            originalLocalDay: originalDay,
            targetLocalDay: todayDay,
            shiftedItems: moves.map {
                EarlyExecutionShiftItem(
                    scheduleID: $0.schedule.id,
                    title: TrainingWorkoutPresentation.upcoming($0.schedule).title,
                    fromLocalDay: $0.fromLocalDay,
                    toLocalDay: $0.toLocalDay
                )
            }
        )
    }

    static func stageEarlyExecutionShift(
        for schedule: ScheduledWorkout,
        toToday now: Date = .now,
        timeZone: TimeZone = .current,
        allowCompletedTarget: Bool = false,
        restrictShiftedIDsTo allowedIDs: Set<UUID>? = nil,
        in context: ModelContext
    ) throws -> StagedEarlyExecutionShift? {
        let todayTarget = try rescheduleTarget(now, timeZone: timeZone)
        let originalDay = TrainingScheduleDate.localDay(schedule, timeZone: timeZone)
        guard originalDay > todayTarget.localDay else { return nil }

        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let superseded = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        let validStatus = schedule.status == .planned
            || schedule.status == .inProgress
            || (allowCompletedTarget && schedule.status == .completed)
        guard validStatus,
              !superseded.contains(schedule.id),
              !schedule.skipReason.hasPrefix("已由确认修订 ") else {
            throw ScheduleServiceError.immutableSchedule
        }

        let shiftedMoves = try eligibleEarlyShiftMoves(
            excluding: schedule.id,
            from: todayTarget.localDay,
            before: originalDay,
            restrictTo: allowedIDs,
            timeZone: timeZone,
            schedules: schedules,
            in: context
        )

        let targetMove = EarlyExecutionShiftMove(
            schedule: schedule,
            fromLocalDay: originalDay,
            toDate: todayTarget.date,
            toLocalDay: todayTarget.localDay,
            timeZone: timeZone
        )
        let allMoves = [targetMove] + shiftedMoves

        let scheduleSnapshots = allMoves.map { ($0.schedule, ScheduleManagementState($0.schedule)) }
        var captures: [ConfirmedScheduleAdjustmentCapture] = []
        captures.reserveCapacity(allMoves.count)
        var revisionSnapshots: [(revision: TrainingProgramRevision, snapshotJSON: String)] = []
        var seenRevisions = Set<UUID>()
        for move in allMoves {
            let capture = try ConfirmedTrainingPlanService.captureScheduleAdjustment(move.schedule, in: context)
            captures.append(capture)
            for entry in capture.weekly where seenRevisions.insert(entry.revision.id).inserted {
                revisionSnapshots.append((entry.revision, entry.revision.snapshotJSON))
            }
        }

        let plan = EarlyExecutionShiftPlan(
            targetScheduleID: schedule.id,
            targetTitle: TrainingWorkoutPresentation.upcoming(schedule).title,
            originalLocalDay: originalDay,
            targetLocalDay: todayTarget.localDay,
            shiftedItems: shiftedMoves.map {
                EarlyExecutionShiftItem(
                    scheduleID: $0.schedule.id,
                    title: TrainingWorkoutPresentation.upcoming($0.schedule).title,
                    fromLocalDay: $0.fromLocalDay,
                    toLocalDay: $0.toLocalDay
                )
            }
        )
        let staged = StagedEarlyExecutionShift(
            plan: plan,
            scheduleSnapshots: scheduleSnapshots,
            revisionSnapshots: revisionSnapshots
        )

        do {
            let timestamp = Date.now
            for move in allMoves {
                moveSchedule(move.schedule, to: move.toDate, localDay: move.toLocalDay, timeZone: move.timeZone)
                move.schedule.updatedAt = timestamp
            }
            for (move, capture) in zip(allMoves, captures) {
                try ConfirmedTrainingPlanService.appendScheduleAdjustment(
                    move.schedule,
                    capture: capture,
                    kind: "reschedule",
                    in: context
                )
            }
            for move in allMoves {
                _ = try ConfirmedTrainingPlanService.captureScheduleAdjustment(move.schedule, in: context)
            }
            return staged
        } catch {
            staged.restore()
            throw error
        }
    }

    private static let confirmedEarlyBackSessionID20261201 = UUID(uuidString: "521ADDE4-A333-4582-9600-F07F90D065D0")!
    private static let confirmedEarlyBackScheduleID20261201 = UUID(uuidString: "6ACCA7D9-6D3A-52B8-A2F5-E098750269CA")!
    private static let confirmedShiftedCyclingScheduleID20261201 = UUID(uuidString: "AE8A04C4-7897-5F86-B8DE-C33F27AA0B53")!

    /// One-time idempotent correction for the owner's 2026-12-01 early back workout
    /// recorded on Build 100 under 2026-12-02, shifting unstarted 2026-12-01 cycling to 2026-12-02.
    static func reconcileConfirmedEarlyBackSession20261201(in context: ModelContext) throws {
        guard FatLossBackupService.isRegistered(ScheduledWorkout.self, in: context),
              FatLossBackupService.isRegistered(WorkoutSession.self, in: context) else {
            return
        }
        if try WorkoutService.activeSession(in: context) != nil {
            return
        }
        let sessionID = confirmedEarlyBackSessionID20261201
        let scheduleID = confirmedEarlyBackScheduleID20261201
        var sessionRequest = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.id == sessionID })
        sessionRequest.fetchLimit = 1
        var scheduleRequest = FetchDescriptor<ScheduledWorkout>(predicate: #Predicate { $0.id == scheduleID })
        scheduleRequest.fetchLimit = 1
        guard let backSession = try context.fetch(sessionRequest).first,
              let backSchedule = try context.fetch(scheduleRequest).first,
              backSession.scheduledWorkoutID == scheduleID,
              backSession.status == .completed,
              backSchedule.status == .completed,
              let shanghai = TimeZone(identifier: "Asia/Shanghai"),
              TrainingLocalDate.key(backSession.startedAt, timeZone: shanghai) == "2026-12-01",
              let dec1Noon = MealLocalDay.date("2026-12-01", timeZone: shanghai) else {
            return
        }
        let scheduleOnDec2 = TrainingScheduleDate.localDay(backSchedule, timeZone: shanghai) == "2026-12-02"
        let sessionOnDec2 = TrainingHistoryDate.localDay(backSession, schedule: backSchedule, timeZone: shanghai) == "2026-12-02"
        guard scheduleOnDec2 || sessionOnDec2 else { return }

        if scheduleOnDec2 {
            _ = try stageEarlyExecutionShift(
                for: backSchedule,
                toToday: dec1Noon,
                timeZone: shanghai,
                allowCompletedTarget: true,
                restrictShiftedIDsTo: [confirmedShiftedCyclingScheduleID20261201],
                in: context
            )
        }
        backSession.plannedDate = dec1Noon
        backSession.trainingLocalDay = "2026-12-01"
        backSession.trainingTimeZoneIdentifier = shanghai.identifier
    }

    private static func syncNotifications(in context: ModelContext) {
        guard let allSchedules = try? context.fetch(FetchDescriptor<ScheduledWorkout>()) else { return }
        Task {
            await NotificationService.syncWorkoutReminders(allSchedules)
        }
    }
}
