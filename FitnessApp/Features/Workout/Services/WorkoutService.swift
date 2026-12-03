import Foundation
import SwiftData

enum WorkoutServiceError: LocalizedError {
    case emptyTemplate
    case scheduleNotReady
    case activeSessionExists
    case missingExerciseReference
    case archivedExercise
    case sessionNotInProgress
    case exerciseAlreadyAdded
    case noIncompleteSet
    case reductionNeedsConfirmation
    case reducedExercisePlanLocked
    case cannotRemoveStartedExercise
    case cannotRemoveLastExercise
    case removalNeedsConfirmation
    case invalidExerciseRemoval
    case pendingChangesBeforeRemoval
    case invalidExerciseOrder
    case replacementNeedsConfirmation
    case replacementSourceChanged
    case pendingChangesBeforeReplacement
    case invalidReplacementPlan
    case staleRemainingPlan
    case invalidRemainingTargets

    var errorDescription: String? {
        switch self {
        case .emptyTemplate:
            return "这个训练计划还没有动作，请先在计划页添加动作。"
        case .scheduleNotReady:
            return "这项日程当前不能开始训练，请先调整日程状态。"
        case .activeSessionExists:
            return "已有一场训练正在进行，请先完成或放弃后再开始新的训练。"
        case .missingExerciseReference:
            return "训练菜单中的动作已不在动作库中，请先调整菜单。"
        case .archivedExercise:
            return "训练菜单中包含已归档动作，请先恢复或替换。"
        case .sessionNotInProgress:
            return "这场训练已经结束，不能再修改训练菜单。"
        case .exerciseAlreadyAdded:
            return "这个动作已经在本次训练菜单里。"
        case .noIncompleteSet:
            return "没有可以移除的未完成组。"
        case .reductionNeedsConfirmation:
            return "这组已有输入，请确认后再减组。"
        case .reducedExercisePlanLocked:
            return "该动作有已减组记录，请先撤销减组，再修改该动作的计划。"
        case .cannotRemoveStartedExercise:
            return "这个动作已有填写、开始或完成的记录，不能从本次记录中移除。"
        case .cannotRemoveLastExercise:
            return "本次训练至少需要保留一个动作。"
        case .removalNeedsConfirmation:
            return "此动作有未完成的输入，请确认移除。"
        case .invalidExerciseRemoval:
            return "本次动作或组的归属已变化，请重开调整动作。"
        case .pendingChangesBeforeRemoval:
            return "训练输入尚未保存，请先保存后再移除动作。"
        case .invalidExerciseOrder:
            return "动作列表已变化，请重新打开列表后调整顺序。"
        case .replacementNeedsConfirmation:
            return "剩余组已有输入，请确认归档这些输入后再替换。"
        case .replacementSourceChanged:
            return "原动作或剩余组已变化，请重新打开替换动作。"
        case .pendingChangesBeforeReplacement:
            return "训练输入尚未保存，请先保存后再替换动作。"
        case .invalidReplacementPlan:
            return "替换动作至少需要设置一组。"
        case .staleRemainingPlan:
            return "本次训练已经变化，请重新载入剩余内容。"
        case .invalidRemainingTargets:
            return "请为可编辑的组填写有效的训练目标。"
        }
    }
}

struct WorkoutExerciseReplacementReview: Equatable {
    struct SetState: Equatable {
        let id: UUID
        let sessionID: UUID
        let exerciseID: UUID
        let setNumber: Int
        let reductionOrder: Int?
        let targetWeight: Double
        let targetReps: Int
        let actualWeight: Double
        let actualReps: Int
        let actualBandResistance: String?
        let rir: Int?
        let isPRTest: Bool?
        let isWarmup: Bool
        let isCompleted: Bool
        let startedAt: Date?
        let completedAt: Date?
        let restStartedAt: Date?
        let restEndedAt: Date?
        let restDurationSeconds: Int?
        let targetWeightSideRaw: String?
        let targetRepsSideRaw: String?
        let actualWeightSideRaw: String?
        let actualRepsSideRaw: String?
        let actualEntrySourceRaw: String?
        let sourceHistorySetID: UUID?
        let actualWeightIsBlank: Bool?
        let needsConfirmation: Bool

        @MainActor init(_ log: SetLog) {
            id = log.id
            sessionID = log.sessionID
            exerciseID = log.exerciseID
            setNumber = log.setNumber
            reductionOrder = log.reductionOrder
            targetWeight = log.targetWeight
            targetReps = log.targetReps
            actualWeight = log.actualWeight
            actualReps = log.actualReps
            actualBandResistance = log.actualBandResistance
            rir = log.rir
            isPRTest = log.isPRTest
            isWarmup = log.isWarmup
            isCompleted = log.isCompleted
            startedAt = log.startedAt
            completedAt = log.completedAt
            restStartedAt = log.restStartedAt
            restEndedAt = log.restEndedAt
            restDurationSeconds = log.restDurationSeconds
            targetWeightSideRaw = log.targetWeightSideRaw
            targetRepsSideRaw = log.targetRepsSideRaw
            actualWeightSideRaw = log.actualWeightSideRaw
            actualRepsSideRaw = log.actualRepsSideRaw
            actualEntrySourceRaw = log.actualEntrySourceRaw
            sourceHistorySetID = log.sourceHistorySetID
            actualWeightIsBlank = log.actualWeightIsBlank
            needsConfirmation = WorkoutService.reductionNeedsConfirmation(log)
        }

        var canEditRemainingTarget: Bool {
            reductionOrder == nil && !isCompleted && !isWarmup && !needsConfirmation
                && completedAt == nil && restStartedAt == nil && restEndedAt == nil && restDurationSeconds == nil
        }
    }

    let sessionID: UUID
    let sourceSessionExerciseID: UUID
    let sourceExerciseID: UUID
    let sourceOrder: Int
    let sourceTargetSets: Int
    let sourcePlannedSetsJSON: String?
    let sourceHasManuallyReducedSets: Bool?
    let sourceStartedAt: Date?
    let sourceCompletedAt: Date?
    let sets: [SetState]

    var remainingSets: [SetState] { sets.filter { $0.reductionOrder == nil && !$0.isCompleted } }
    var defaultSetCount: Int { remainingSets.count }
    var requiresEnteredDataConfirmation: Bool {
        let affectedSets = sets.contains(where: \.isCompleted) ? remainingSets : sets
        return affectedSets.contains(where: \.needsConfirmation)
    }
}

struct ActiveRemainingPlan: Equatable {
    struct Movement: Equatable, Identifiable {
        let id: UUID
        let exerciseID: UUID
        let exerciseName: String
        let unit: ExerciseVolumeUnit
        let order: Int
        let plannedSetsJSON: String?
        let targetSetCount: Int
        let exerciseStartedAt: Date?
        let exerciseCompletedAt: Date?
        let performanceNotes: String
        let feelingRaw: String?
        let manuallyReduced: Bool?
        let sets: [WorkoutExerciseReplacementReview.SetState]

        @MainActor init(_ exercise: SessionExercise, logs: [SetLog]) {
            id = exercise.id
            exerciseID = exercise.exerciseID
            exerciseName = exercise.exerciseName
            unit = exercise.volumeUnit
            order = exercise.order
            plannedSetsJSON = exercise.plannedSetsJSON
            targetSetCount = exercise.targetSets
            exerciseStartedAt = exercise.exerciseStartedAt
            exerciseCompletedAt = exercise.exerciseCompletedAt
            performanceNotes = exercise.performanceNotes
            feelingRaw = exercise.feelingRaw
            manuallyReduced = exercise.hasManuallyReducedSets
            sets = logs.map(WorkoutExerciseReplacementReview.SetState.init)
        }

        var editableSets: [WorkoutExerciseReplacementReview.SetState] {
            let byNumber = Dictionary(grouping: sets, by: \.setNumber)
            return sets.filter { row in
                guard row.canEditRemainingTarget, row.setNumber > 0,
                      byNumber[row.setNumber]?.count == 1 else { return false }
                guard row.actualEntrySourceRaw == WorkoutActualEntrySource.plan.rawValue else { return true }
                return row.actualReps == row.targetReps
                    && (!unit.recordsNumericLoad || row.actualWeight == row.targetWeight)
                    && (row.actualWeightSideRaw == nil || row.actualWeightSideRaw == row.targetWeightSideRaw)
                    && (row.actualRepsSideRaw == nil || row.actualRepsSideRaw == row.targetRepsSideRaw)
            }
        }

        var canReorder: Bool {
            exerciseStartedAt == nil && exerciseCompletedAt == nil && performanceNotes.isEmpty
                && feelingRaw == nil && sets.allSatisfy { $0.reductionOrder == nil }
                && !sets.isEmpty && editableSets.count == sets.count
        }
    }

    let sessionID: UUID
    let scheduleID: UUID?
    let templateID: UUID?
    let title: String
    let movements: [Movement]
}

struct ActiveRemainingPlanChanges {
    struct Target: Equatable {
        let weight: Double
        let reps: Int
    }

    struct Replacement {
        let movementID: UUID
        let exerciseID: UUID
        let configuration: ExerciseSetupDraft
    }

    let order: [UUID]
    let targets: [UUID: Target]
    let replacement: Replacement?
}

enum BodyWeightSnapshotResolver {
    struct Snapshot: Equatable {
        let weightKg: Double
        let sourceDate: Date?
    }

    static func resolveSnapshot(
        for workoutDate: Date,
        measurements: [BodyMeasurement],
        currentHealthWeightKg: Double?
    ) -> Snapshot? {
        let historical = measurements
            .filter { $0.date <= workoutDate && ($0.weightKg ?? 0) > 0 }
            .max(by: { $0.date < $1.date })
        if let historical, let weightKg = historical.weightKg {
            return Snapshot(weightKg: weightKg, sourceDate: historical.date)
        }
        if let currentHealthWeightKg, currentHealthWeightKg > 0 {
            return Snapshot(weightKg: currentHealthWeightKg, sourceDate: nil)
        }
        return nil
    }

    static func resolve(
        for workoutDate: Date,
        measurements: [BodyMeasurement],
        currentHealthWeightKg: Double?
    ) -> Double? {
        resolveSnapshot(
            for: workoutDate,
            measurements: measurements,
            currentHealthWeightKg: currentHealthWeightKg
        )?.weightKg
    }
}

enum WorkoutExerciseTracking {
    static func startFirstExercise(in exercises: [SessionExercise], at date: Date = .now) {
        guard let first = exercises.min(by: { $0.order < $1.order }) else { return }
        recordInteraction(with: first, at: date)
    }

    static func recordInteraction(with exercise: SessionExercise, at date: Date = .now) {
        if exercise.exerciseStartedAt == nil {
            exercise.exerciseStartedAt = date
        }
    }

    static func updateAfterSetChange(
        exercise: SessionExercise,
        logs: [SetLog],
        followingExercise: SessionExercise?,
        at date: Date = .now
    ) {
        recordInteraction(with: exercise, at: date)
        let isComplete = !logs.isEmpty && logs.allSatisfy(\.isCompleted)
        if isComplete {
            exercise.exerciseCompletedAt = max(date, exercise.exerciseStartedAt ?? date)
            if let followingExercise {
                recordInteraction(with: followingExercise, at: date)
            }
        } else {
            exercise.exerciseCompletedAt = nil
        }
    }
}

@MainActor
enum WeightedExerciseIdentityMigration {
    private struct Correction {
        let muscleGroup: String
        let equipment: String
    }

    /// Correct only catalog identities that were explicitly verified against the
    /// user's existing data. Historical SessionExercise snapshots remain unchanged.
    private static let confirmedCorrections: [String: Correction] = [
        "传统硬拉": Correction(muscleGroup: "腿部", equipment: "杠铃"),
        "哑铃侧边蹲": Correction(muscleGroup: "腿部", equipment: "哑铃"),
        "地雷杆转体": Correction(muscleGroup: "核心", equipment: "地雷杆"),
        "地雷杆泽奇蹲": Correction(muscleGroup: "腿部", equipment: "地雷杆")
    ]

    static func applyConfirmedCorrections(in context: ModelContext) throws {
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        for exercise in exercises {
            guard let correction = confirmedCorrections[exercise.name] else { continue }
            let needsUpdate = exercise.muscleGroup != correction.muscleGroup
                || exercise.equipment != correction.equipment
                || exercise.volumeUnit != .kilogram
            guard needsUpdate else { continue }
            exercise.muscleGroup = correction.muscleGroup
            exercise.equipment = correction.equipment
            exercise.volumeUnit = .kilogram
            exercise.updatedAt = .now
        }
    }
}

@MainActor
enum BodyweightVolumeMigration {
    private static let canonicalIDs: Set<String> = [
        "bodyweight_leg_raise",
        "bodyweight_pull_up"
    ]
    private static let confirmedNames: Set<String> = [
        "举腿", "引体向上", "仰卧起坐", "蜘蛛跳", "跳箱", "侧边提髋", "保加利亚横向踮脚跳"
    ]

    static func applyConfirmedAllowlist(in context: ModelContext) throws {
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        let confirmedIDs = Set(exercises.compactMap { exercise -> UUID? in
            guard canonicalIDs.contains(exercise.terminologyCanonicalID ?? "")
                    || confirmedNames.contains(exercise.name) else { return nil }
            if exercise.volumeUnit == .kilogram {
                exercise.volumeUnit = .bodyweight
            }
            return exercise.volumeUnit == .bodyweight ? exercise.id : nil
        })
        guard !confirmedIDs.isEmpty else { return }

        let allSnapshots = try context.fetch(FetchDescriptor<SessionExercise>())
        let matchingSnapshots = allSnapshots.filter { confirmedIDs.contains($0.exerciseID) }
        guard !matchingSnapshots.isEmpty else { return }

        let matchingSnapshotIDs = Set(matchingSnapshots.map(\.id))
        let logsBySnapshotID = Dictionary(
            grouping: try context.fetch(FetchDescriptor<SetLog>()).filter { matchingSnapshotIDs.contains($0.sessionExerciseID) },
            by: \.sessionExerciseID
        )
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let sessionByID = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let needsMeasurement = matchingSnapshots.contains { snapshot in
            snapshot.bodyWeightKgSnapshot == nil || snapshot.bodyWeightSnapshotSourceDate == nil
        }
        let measurements: [BodyMeasurement] = needsMeasurement
            ? try context.fetch(FetchDescriptor<BodyMeasurement>())
            : []

        for snapshot in matchingSnapshots {
            let isInProgress = sessionByID[snapshot.sessionID]?.status == .inProgress
            if snapshot.volumeUnit == .kilogram {
                snapshot.volumeUnit = .bodyweight
            }
            guard snapshot.volumeUnit == .bodyweight else { continue }
            if snapshot.bodyWeightSnapshotSourceDate == nil,
               let session = sessionByID[snapshot.sessionID],
               let weight = snapshot.bodyWeightKgSnapshot,
               let matchingMeasurement = measurements
                .filter({ $0.date <= session.startedAt && $0.weightKg == weight })
                .max(by: { $0.date < $1.date }) {
                snapshot.bodyWeightSnapshotSourceDate = matchingMeasurement.date
            }
            if snapshot.bodyWeightKgSnapshot == nil,
               let session = sessionByID[snapshot.sessionID] {
                let bodyWeight = BodyWeightSnapshotResolver.resolveSnapshot(
                    for: session.startedAt,
                    measurements: measurements,
                    currentHealthWeightKg: nil
                )
                snapshot.bodyWeightKgSnapshot = bodyWeight?.weightKg
                snapshot.bodyWeightSnapshotSourceDate = bodyWeight?.sourceDate
            }
            guard let bodyWeight = snapshot.bodyWeightKgSnapshot else { continue }
            for log in logsBySnapshotID[snapshot.id] ?? [] {
                if !log.hasManualActualInput, log.actualWeight != bodyWeight {
                    log.actualWeight = bodyWeight
                }
                if !log.isCompleted, log.targetWeight <= 0, log.targetWeight != bodyWeight,
                   !(isInProgress && log.hasManualActualInput) {
                    log.targetWeight = bodyWeight
                }
            }
        }
    }

    static func applyHealthWeightFallbacks(
        in context: ModelContext,
        historicalWeightKg: (Date) -> Double?,
        currentWeightKg: Double?
    ) throws {
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let sessionByID = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>())
        let logs = try context.fetch(FetchDescriptor<SetLog>())
        let measurements = try context.fetch(FetchDescriptor<BodyMeasurement>())
        let latestLocalMeasurement = measurements
            .filter { ($0.weightKg ?? 0) > 0 }
            .max(by: { $0.date < $1.date })?
            .weightKg
        let latestStoredSnapshotWeight = snapshots.compactMap { snapshot -> (Date, Double)? in
            guard let weight = snapshot.bodyWeightKgSnapshot,
                  weight.isFinite,
                  weight > 0,
                  let session = sessionByID[snapshot.sessionID] else { return nil }
            return (session.startedAt, weight)
        }
        .max(by: { $0.0 < $1.0 })?
        .1
        let validatedCurrentHealthWeight = currentWeightKg.flatMap { weight in
            weight.isFinite && weight > 0 ? weight : nil
        }
        let currentFallbackWeight = validatedCurrentHealthWeight
            ?? latestLocalMeasurement
            ?? latestStoredSnapshotWeight

        for snapshot in snapshots where snapshot.volumeUnit == .bodyweight
            && snapshot.bodyWeightKgSnapshot == nil {
            guard let session = sessionByID[snapshot.sessionID] else { continue }
            let weight = BodyWeightSnapshotResolver.resolve(
                for: session.startedAt,
                measurements: measurements,
                currentHealthWeightKg: historicalWeightKg(session.startedAt)
            ) ?? currentFallbackWeight
            guard let weight, weight.isFinite, weight > 0 else { continue }
            snapshot.bodyWeightKgSnapshot = weight
            if let localMeasurement = measurements
                .filter({ $0.date <= session.startedAt && $0.weightKg == weight })
                .max(by: { $0.date < $1.date }) {
                snapshot.bodyWeightSnapshotSourceDate = localMeasurement.date
            }
            for log in logs where log.sessionExerciseID == snapshot.id {
                if !log.hasManualActualInput, log.actualWeight != weight {
                    log.actualWeight = weight
                }
                if !log.isCompleted, log.targetWeight <= 0, session.status != .inProgress {
                    log.targetWeight = weight
                }
            }
        }
    }

    static func backfillMissingSnapshotsFromHealth(in context: ModelContext) async throws {
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let sessionByID = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>())
        let dates = Set(snapshots.compactMap { snapshot -> Date? in
            guard snapshot.volumeUnit == .bodyweight,
                  snapshot.bodyWeightKgSnapshot == nil else { return nil }
            return sessionByID[snapshot.sessionID]?.startedAt
        })
        guard !dates.isEmpty else { return }

        let healthEnabled = UserDefaults.standard.bool(forKey: HealthKitService.enabledKey)
        var historicalWeights: [Date: Double] = [:]
        var currentWeight: Double?
        if healthEnabled {
            for date in dates {
                if let weight = try? await HealthKitService.shared.weightKg(onOrBefore: date),
                   weight.isFinite, weight > 0 {
                    historicalWeights[date] = weight
                }
            }
            currentWeight = try? await HealthKitService.shared.latestBodySnapshot()?.weightKg
        }
        try applyHealthWeightFallbacks(
            in: context,
            historicalWeightKg: { historicalWeights[$0] },
            currentWeightKg: currentWeight
        )
        try context.save()
    }
}

enum WorkoutRestTracking {
    static func shouldBeginRest(after completedLog: SetLog, logs: [SetLog]) -> Bool {
        completedLog.isCompleted
            && logs.contains { $0.id != completedLog.id && !$0.isCompleted }
    }

    static func clearRest(on log: SetLog) {
        log.restStartedAt = nil
        log.restEndedAt = nil
        log.restDurationSeconds = nil
    }

    static func activeLogs(in logs: [SetLog]) -> [SetLog] {
        logs
            .filter { $0.restStartedAt != nil && $0.restEndedAt == nil }
            .sorted {
                let left = $0.restStartedAt ?? .distantPast
                let right = $1.restStartedAt ?? .distantPast
                if left == right { return $0.id.uuidString < $1.id.uuidString }
                return left < right
            }
    }

    static func activeLog(in logs: [SetLog]) -> SetLog? {
        activeLogs(in: logs).last
    }

    /// Keeps the newest active interval and clears every stale provisional interval.
    /// Returns `true` when corrupted state was repaired.
    @discardableResult
    static func reconcile(session: WorkoutSession, logs: [SetLog]) -> Bool {
        let active = activeLogs(in: logs)
        var changed = false
        if active.count > 1 {
            for stale in active.dropLast() {
                clearRest(on: stale)
            }
            changed = true
        }
        if session.restMode == .freestyle, session.restEndDate != nil {
            session.restEndDate = nil
            changed = true
        }
        return changed
    }

    static func begin(
        after log: SetLog,
        session: WorkoutSession,
        logs: [SetLog],
        plannedRestSeconds: Int,
        at date: Date = .now
    ) {
        abandon(session: session, logs: logs)
        log.restStartedAt = date
        log.restEndedAt = nil
        log.restDurationSeconds = nil
        session.restEndDate = session.restMode == .countdown
            ? date.addingTimeInterval(TimeInterval(max(0, plannedRestSeconds)))
            : nil
    }

    @discardableResult
    static func startSet(
        _ log: SetLog,
        session: WorkoutSession,
        logs: [SetLog],
        at date: Date = .now
    ) -> Int? {
        let recordedRest = finish(session: session, logs: logs, at: date)
        for other in logs where other.id != log.id && !other.isCompleted && other.startedAt != nil {
            other.startedAt = nil
        }
        log.startedAt = date
        return recordedRest
    }

    @discardableResult
    static func finish(
        session: WorkoutSession,
        logs: [SetLog],
        at date: Date = .now
    ) -> Int? {
        reconcile(session: session, logs: logs)
        guard let log = activeLog(in: logs), let startedAt = log.restStartedAt else {
            session.restEndDate = nil
            return nil
        }
        let normalizedEnd = max(date, startedAt)
        let duration = Int(normalizedEnd.timeIntervalSince(startedAt).rounded())
        log.restEndedAt = normalizedEnd
        log.restDurationSeconds = duration
        session.restEndDate = nil
        return duration
    }

    static func abandon(session: WorkoutSession, logs: [SetLog]) {
        for log in activeLogs(in: logs) {
            clearRest(on: log)
        }
        session.restEndDate = nil
    }
}

@MainActor
enum WorkoutService {
    static func bodyWeightLookupDate(
        for schedule: ScheduledWorkout,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Date {
        let displayDate = TrainingScheduleDate.displayDate(schedule)
        let todayKey = TrainingLocalDate.key(now, timeZone: calendar.timeZone)
        let scheduleDay = TrainingScheduleDate.localDay(schedule, timeZone: calendar.timeZone)
        if scheduleDay == todayKey {
            return max(displayDate, now)
        }
        let startOfScheduleDay = calendar.startOfDay(for: displayDate)
        if let nextDay = calendar.date(byAdding: .day, value: 1, to: startOfScheduleDay) {
            return max(displayDate, nextDay.addingTimeInterval(-1))
        }
        return displayDate
    }

    static func startUsingAvailableBodyWeight(
        schedule: ScheduledWorkout,
        in context: ModelContext
    ) async throws -> UUID {
        let lookupDate = bodyWeightLookupDate(for: schedule)
        let healthWeight: Double?
        if UserDefaults.standard.bool(forKey: HealthKitService.enabledKey) {
            let historicalWeight = try? await HealthKitService.shared.weightKg(onOrBefore: lookupDate)
            let currentWeight = try? await HealthKitService.shared.latestBodySnapshot()?.weightKg
            healthWeight = historicalWeight ?? currentWeight
        } else {
            healthWeight = nil
        }
        return try start(
            schedule: schedule,
            currentHealthWeightKg: healthWeight,
            in: context
        )
    }

    static func start(
        schedule: ScheduledWorkout,
        currentHealthWeightKg: Double? = nil,
        in context: ModelContext
    ) throws -> UUID {
        if let active = try activeSession(in: context) {
            guard active.scheduledWorkoutID == schedule.id else {
                throw WorkoutServiceError.activeSessionExists
            }
            return active.id
        }
        guard schedule.status == .planned,
              try !ConfirmedDailyTrainingPlanService.isSuperseded(schedule.id, in: context) else {
            throw WorkoutServiceError.scheduleNotReady
        }

        let templateID = schedule.templateID
        let descriptor = FetchDescriptor<TemplateExercise>(
            predicate: #Predicate { $0.templateID == templateID },
            sortBy: [SortDescriptor(\.order)]
        )
        let plannedExercises = try context.fetch(descriptor)
        guard !plannedExercises.isEmpty else { throw WorkoutServiceError.emptyTemplate }
        let frozenPlan = schedule.planSnapshot
        var templateRequest = FetchDescriptor<WorkoutTemplate>(predicate: #Predicate { $0.id == templateID })
        templateRequest.fetchLimit = 1
        let sourceTemplate = try context.fetch(templateRequest).first

        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        let exerciseByID = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for planned in plannedExercises {
            guard let exercise = exerciseByID[planned.exerciseID] else {
                throw WorkoutServiceError.missingExerciseReference
            }
            guard !exercise.isArchived else {
                throw WorkoutServiceError.archivedExercise
            }
        }
        let sessionStart = Date.now
        let historySessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let historySnapshots = try context.fetch(FetchDescriptor<SessionExercise>())
        let historyLogs = try context.fetch(FetchDescriptor<SetLog>())
        let historySchedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let measurements = try context.fetch(FetchDescriptor<BodyMeasurement>())
        let bodyWeight = BodyWeightSnapshotResolver.resolveSnapshot(
            for: bodyWeightLookupDate(for: schedule, now: sessionStart),
            measurements: measurements,
            currentHealthWeightKg: currentHealthWeightKg
        )
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            let session = WorkoutSession(
                scheduledWorkoutID: schedule.id,
                templateID: templateID,
                templateName: schedule.templateName,
                plannedDate: TrainingScheduleDate.displayDate(schedule),
                startedAt: sessionStart,
                defaultPlanPattern: sourceTemplate?.defaultPlanPatternRaw.flatMap(SetPlanPattern.init(rawValue:))
            )
            TrainingHistoryDate.capture(session, date: TrainingScheduleDate.displayDate(schedule), schedule: schedule)
            context.insert(session)

            let firstOrder = plannedExercises.map(\.order).min()
            for planned in plannedExercises {
                guard let exercise = exerciseByID[planned.exerciseID] else {
                    throw WorkoutServiceError.missingExerciseReference
                }

                let plannedSets = planned.plannedSets

                let snapshot = SessionExercise(
                    sessionID: session.id,
                    exerciseID: exercise.id,
                    exerciseName: exercise.name,
                    order: planned.order,
                    targetSets: planned.targetSets,
                    minReps: planned.minReps,
                    maxReps: planned.maxReps,
                    targetWeight: planned.targetWeight,
                    restSeconds: planned.restSeconds,
                    muscleGroup: exercise.muscleGroup,
                    exerciseNotes: frozenPlan.first(where: { $0.exerciseID == exercise.id })?.exerciseNotes ?? exercise.notes,
                    referenceURL: exercise.referenceURL,
                    volumeUnit: exercise.volumeUnit,
                    plannedSets: plannedSets,
                    planPattern: planned.planPattern,
                    patternSource: planned.patternSource,
                    exerciseStartedAt: planned.order == firstOrder ? sessionStart : nil,
                    bodyWeightKgSnapshot: exercise.volumeUnit == .bodyweight ? bodyWeight?.weightKg : nil,
                    bodyWeightSnapshotSourceDate: exercise.volumeUnit == .bodyweight ? bodyWeight?.sourceDate : nil,
                    equipmentSnapshot: frozenPlan.first(where: { $0.exerciseID == exercise.id })?.equipment ?? exercise.equipment
                )
                context.insert(snapshot)

                let reference = WorkoutHistoryResolver.latest(exerciseID: exercise.id, unit: exercise.volumeUnit,
                    equipment: snapshot.equipmentSnapshot, before: sessionStart, sessions: historySessions,
                    snapshots: historySnapshots, logs: historyLogs, schedules: historySchedules, identityIDs: exercise.historyIdentityIDs)
                let keepsBlank = snapshot.exerciseNotes.contains("重量待当天热身确定")
                    || snapshot.exerciseNotes.contains("重量留空")

                for (index, setPlan) in plannedSets.enumerated() {
                    let initial = WorkoutInitialActual.resolve(fallback: .planFallback(setPlan, unit: exercise.volumeUnit,
                        forceWeightBlank: keepsBlank,
                        bodyWeightKg: bodyWeight?.weightKg), unit: exercise.volumeUnit,
                        selection: .planFirst(reference: reference, setIndex: index,
                            allowsHistoryFallback: WorkoutInitialActual.allowsHistoryFallback(
                                for: setPlan, unit: exercise.volumeUnit, forceWeightBlank: keepsBlank)))
                    context.insert(
                        SetLog(
                            sessionID: session.id,
                            sessionExerciseID: snapshot.id,
                            exerciseID: exercise.id,
                            setNumber: index + 1,
                            targetWeight: setPlan.weight,
                            targetReps: setPlan.reps,
                            actualWeight: initial.weight,
                            actualReps: initial.reps,
                            targetWeightSide: setPlan.weightSide,
                            targetRepsSide: setPlan.repsSide,
                            actualWeightSide: initial.weightSide,
                            actualRepsSide: initial.repsSide,
                            actualEntrySource: initial.source,
                            sourceHistorySetID: initial.sourceHistorySetID,
                            actualWeightIsBlank: initial.weightIsBlank
                        )
                    )
                }
            }

            schedule.status = .inProgress
            try context.save()
            return session.id
        } catch {
            context.rollback()
            throw error
        }
    }

    @MainActor
    private struct InitialActualPatch {
        let log: SetLog
        let value: WorkoutInitialActual
        let previousWeight: Double
        let previousReps: Int
        let previousWeightSideRaw: String?
        let previousRepsSideRaw: String?
        let previousSourceRaw: String?
        let previousHistorySetID: UUID?
        let previousWeightIsBlank: Bool?

        init(log: SetLog, value: WorkoutInitialActual) {
            self.log = log
            self.value = value
            previousWeight = log.actualWeight
            previousReps = log.actualReps
            previousWeightSideRaw = log.actualWeightSideRaw
            previousRepsSideRaw = log.actualRepsSideRaw
            previousSourceRaw = log.actualEntrySourceRaw
            previousHistorySetID = log.sourceHistorySetID
            previousWeightIsBlank = log.actualWeightIsBlank
        }

        func apply() {
            log.actualWeight = value.weight
            log.actualReps = value.reps
            log.actualWeightSide = value.weightSide
            log.actualRepsSide = value.repsSide
            log.actualEntrySource = value.source
            log.sourceHistorySetID = value.sourceHistorySetID
            log.actualWeightIsBlank = value.weightIsBlank
        }

        func restore() {
            log.actualWeight = previousWeight
            log.actualReps = previousReps
            log.actualWeightSideRaw = previousWeightSideRaw
            log.actualRepsSideRaw = previousRepsSideRaw
            log.actualEntrySourceRaw = previousSourceRaw
            log.sourceHistorySetID = previousHistorySetID
            log.actualWeightIsBlank = previousWeightIsBlank
        }
    }

    @discardableResult
    static func backfillInitialBlankActuals(sessionID: UUID, in context: ModelContext) throws -> Int {
        let blankSource = WorkoutActualEntrySource.blank.rawValue
        let blankCount = try context.fetchCount(FetchDescriptor<SetLog>(predicate: #Predicate {
            $0.sessionID == sessionID && $0.actualEntrySourceRaw == blankSource && !$0.isCompleted && !$0.isWarmup
        }))
        guard blankCount > 0 else { return 0 }
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        guard let session = sessions.first(where: { $0.id == sessionID }),
              session.statusRaw == WorkoutSessionStatus.inProgress.rawValue else { return 0 }
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>())
        let logs = try context.fetch(FetchDescriptor<SetLog>())
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let identityIndex = try ExerciseIdentityIndex(context.fetch(FetchDescriptor<Exercise>()))
        var patches: [InitialActualPatch] = []

        for exercise in snapshots where exercise.sessionID == sessionID && exercise.hasManuallyReducedSets != true {
            guard let rawPlans = exercise.plannedSetsJSON, let data = rawPlans.data(using: .utf8),
                  let plans = try? JSONDecoder().decode([WorkoutSetPlan].self, from: data),
                  !plans.isEmpty, plans.count == exercise.targetSets,
                  plans.allSatisfy({ $0.weight.isFinite && $0.weight >= 0 && $0.reps > 0 }) else { continue }
            let exerciseLogs = logs.filter { $0.sessionExerciseID == exercise.id }
            let rowsByNumber = Dictionary(grouping: exerciseLogs.filter { !$0.isWarmup && $0.reductionOrder == nil }, by: \.setNumber)
            let reference = WorkoutHistoryResolver.latest(exerciseID: exercise.exerciseID, unit: exercise.volumeUnit,
                equipment: WorkoutHistoryResolver.equipment(for: exercise, sessions: sessions, schedules: schedules),
                before: session.startedAt, excludingSessionID: sessionID, sessions: sessions,
                snapshots: snapshots, logs: logs, schedules: schedules,
                identityIDs: identityIndex.family(for: exercise.exerciseID))
            let keepsBlank = exercise.exerciseNotes.contains("重量待当天热身确定") || exercise.exerciseNotes.contains("重量留空")

            for log in exerciseLogs {
                guard log.sessionID == sessionID, log.exerciseID == exercise.exerciseID,
                      log.actualEntrySourceRaw == WorkoutActualEntrySource.blank.rawValue,
                      log.isActualWeightBlank, log.actualWeight == 0, log.actualReps == 0,
                      log.sourceHistorySetID == nil, log.rir == nil,
                      !log.isWarmup, !log.isCompleted, log.reductionOrder == nil,
                      log.startedAt == nil, log.completedAt == nil, log.restStartedAt == nil,
                      log.restEndedAt == nil, log.restDurationSeconds == nil,
                      log.setNumber > 0, log.setNumber <= plans.count,
                      rowsByNumber[log.setNumber]?.count == 1 else { continue }
                let index = log.setNumber - 1
                let plan = plans[index]
                guard log.targetWeight == plan.weight, log.targetReps == plan.reps,
                      log.targetWeightSideRaw == plan.weightSide.rawValue,
                      log.targetRepsSideRaw == plan.repsSide.rawValue else { continue }
                let initial = WorkoutInitialActual.resolve(fallback: .planFallback(plan, unit: exercise.volumeUnit,
                    forceWeightBlank: keepsBlank,
                    bodyWeightKg: exercise.bodyWeightKgSnapshot), unit: exercise.volumeUnit,
                    selection: .planFirst(reference: reference, setIndex: index,
                        allowsHistoryFallback: WorkoutInitialActual.allowsHistoryFallback(
                            for: plan, unit: exercise.volumeUnit, forceWeightBlank: keepsBlank)))
                patches.append(InitialActualPatch(log: log, value: initial))
            }
        }
        guard !patches.isEmpty else { return 0 }
        for patch in patches { patch.apply() }
        do {
            try context.save()
        } catch {
            for patch in patches { patch.restore() }
            throw error
        }
        return patches.count
    }

    @discardableResult
    static func alignUntouchedHistoryActualsToPlan(sessionID: UUID, in context: ModelContext) throws -> Int {
        let historySource = WorkoutActualEntrySource.history.rawValue
        let historyCount = try context.fetchCount(FetchDescriptor<SetLog>(predicate: #Predicate {
            $0.sessionID == sessionID && $0.actualEntrySourceRaw == historySource && !$0.isCompleted && !$0.isWarmup
        }))
        guard historyCount > 0 else { return 0 }
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.id == sessionID }))
        guard let session = sessions.first,
              session.statusRaw == WorkoutSessionStatus.inProgress.rawValue else { return 0 }
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.sessionID == sessionID }))
        let logs = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.sessionID == sessionID }))
        var patches: [InitialActualPatch] = []

        for exercise in snapshots where exercise.sessionID == sessionID && exercise.hasManuallyReducedSets != true {
            guard let rawPlans = exercise.plannedSetsJSON, let data = rawPlans.data(using: .utf8),
                  let plans = try? JSONDecoder().decode([WorkoutSetPlan].self, from: data),
                  !plans.isEmpty, plans.count == exercise.targetSets,
                  plans.allSatisfy({ $0.weight.isFinite && $0.weight >= 0 && $0.reps > 0 }) else { continue }
            let exerciseLogs = logs.filter { $0.sessionExerciseID == exercise.id }
            let rowsByNumber = Dictionary(grouping: exerciseLogs.filter { !$0.isWarmup && $0.reductionOrder == nil }, by: \.setNumber)
            let keepsBlank = exercise.exerciseNotes.contains("重量待当天热身确定") || exercise.exerciseNotes.contains("重量留空")

            for log in exerciseLogs {
                guard log.sessionID == sessionID, log.exerciseID == exercise.exerciseID,
                      log.actualEntrySourceRaw == WorkoutActualEntrySource.history.rawValue,
                      log.sourceHistorySetID != nil,
                      !log.hasManualActualInput, log.actualBandResistance == nil,
                      !log.isWarmup, !log.isCompleted, log.reductionOrder == nil,
                      log.startedAt == nil, log.completedAt == nil, log.restStartedAt == nil,
                      log.restEndedAt == nil, log.restDurationSeconds == nil,
                      log.rir == nil, log.isPRTest != true,
                      log.setNumber > 0, log.setNumber <= plans.count,
                      rowsByNumber[log.setNumber]?.count == 1 else { continue }
                let plan = plans[log.setNumber - 1]
                guard log.targetWeight == plan.weight, log.targetReps == plan.reps,
                      log.targetWeightSideRaw == plan.weightSide.rawValue,
                      log.targetRepsSideRaw == plan.repsSide.rawValue,
                      !WorkoutInitialActual.allowsHistoryFallback(for: plan, unit: exercise.volumeUnit, forceWeightBlank: keepsBlank)
                else { continue }
                let initial = WorkoutInitialActual.planFallback(plan, unit: exercise.volumeUnit,
                    forceWeightBlank: keepsBlank, bodyWeightKg: exercise.bodyWeightKgSnapshot)
                patches.append(InitialActualPatch(log: log, value: initial))
            }
        }
        guard !patches.isEmpty else { return 0 }
        for patch in patches { patch.apply() }
        do {
            try context.save()
        } catch {
            for patch in patches { patch.restore() }
            throw error
        }
        return patches.count
    }

    @discardableResult
    static func addExercise(
        _ exercise: Exercise,
        to session: WorkoutSession,
        configuration: ExerciseSetupDraft? = nil,
        in context: ModelContext,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> SessionExercise {
        guard session.status == .inProgress else {
            throw WorkoutServiceError.sessionNotInProgress
        }
        guard !exercise.isArchived else {
            throw WorkoutServiceError.archivedExercise
        }
        let sessionID = session.id
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.sessionID == sessionID }))
        guard !snapshots.contains(where: { $0.exerciseID == exercise.id }) else {
            throw WorkoutServiceError.exerciseAlreadyAdded
        }

        let snapshot = try insertExercise(exercise, to: session, configuration: configuration,
            order: (snapshots.map(\.order).max() ?? -1) + 1, snapshots: snapshots, in: context)
        do {
            try save(context)
            return snapshot
        } catch {
            for case let row as SetLog in context.insertedModelsArray where row.sessionExerciseID == snapshot.id {
                context.delete(row)
            }
            context.delete(snapshot)
            throw error
        }
    }

    private static func insertExercise(
        _ exercise: Exercise,
        to session: WorkoutSession,
        configuration: ExerciseSetupDraft?,
        order: Int,
        snapshots: [SessionExercise],
        in context: ModelContext,
        asRemainingPlan: Bool = false
    ) throws -> SessionExercise {

        let draft: ExerciseSetupDraft
        if let configuration {
            draft = configuration
        } else {
            draft = ExerciseSetupDraft.suggested(
                for: exercise,
                sessions: try context.fetch(FetchDescriptor<WorkoutSession>()),
                sessionExercises: try context.fetch(FetchDescriptor<SessionExercise>()),
                setLogs: try context.fetch(FetchDescriptor<SetLog>()),
                schedules: try context.fetch(FetchDescriptor<ScheduledWorkout>())
            )
        }
        let plannedSets = draft.plannedSets
        let startingWeight = plannedSets.first?.weight ?? 0
        let startingReps = plannedSets.first?.reps ?? 8
        let existingBodyWeight = snapshots.compactMap(\.bodyWeightKgSnapshot).first
        let localBodyWeight = BodyWeightSnapshotResolver.resolveSnapshot(
            for: session.startedAt,
            measurements: try context.fetch(FetchDescriptor<BodyMeasurement>()),
            currentHealthWeightKg: nil
        )
        let existingSourceDate = snapshots.first(where: { $0.bodyWeightKgSnapshot != nil })?.bodyWeightSnapshotSourceDate
        let bodyWeightKg = existingBodyWeight ?? localBodyWeight?.weightKg
        let bodyWeightSourceDate = existingBodyWeight == nil ? localBodyWeight?.sourceDate : existingSourceDate

        let snapshot = SessionExercise(
            sessionID: session.id,
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            order: order,
            targetSets: plannedSets.count,
            minReps: plannedSets.map(\.reps).min() ?? startingReps,
            maxReps: plannedSets.map(\.reps).max() ?? startingReps,
            targetWeight: plannedSets.first?.weight ?? startingWeight,
            restSeconds: draft.restSeconds,
            muscleGroup: exercise.muscleGroup,
            exerciseNotes: exercise.notes,
            referenceURL: exercise.referenceURL,
            volumeUnit: exercise.volumeUnit,
            plannedSets: plannedSets,
            planPattern: configuration?.pattern ?? .fixed,
            exerciseStartedAt: nil,
            bodyWeightKgSnapshot: exercise.volumeUnit == .bodyweight ? bodyWeightKg : nil,
            bodyWeightSnapshotSourceDate: exercise.volumeUnit == .bodyweight ? bodyWeightSourceDate : nil,
            equipmentSnapshot: exercise.equipment
        )
        let reference = configuration == nil ? WorkoutHistoryResolver.latest(
            exerciseID: exercise.id, unit: exercise.volumeUnit, equipment: exercise.equipment,
            before: session.startedAt, excludingSessionID: session.id,
            sessions: try context.fetch(FetchDescriptor<WorkoutSession>()),
            snapshots: try context.fetch(FetchDescriptor<SessionExercise>()),
            logs: try context.fetch(FetchDescriptor<SetLog>()),
            schedules: try context.fetch(FetchDescriptor<ScheduledWorkout>()), identityIDs: exercise.historyIdentityIDs) : nil
        context.insert(snapshot)
        for (index, setPlan) in plannedSets.enumerated() {
            let selection: WorkoutInitialActual.Selection
            if configuration == nil {
                selection = .historyFirst(reference: reference, setIndex: index)
            } else if asRemainingPlan {
                selection = .planFirst(reference: nil, setIndex: index, allowsHistoryFallback: false)
            } else {
                selection = .confirmedSetup
            }
            let initial = WorkoutInitialActual.resolve(fallback: .planFallback(setPlan, unit: exercise.volumeUnit,
                forceWeightBlank: false, bodyWeightKg: bodyWeightKg), unit: exercise.volumeUnit,
                selection: selection)
            context.insert(
                SetLog(
                    sessionID: session.id,
                    sessionExerciseID: snapshot.id,
                    exerciseID: exercise.id,
                    setNumber: index + 1,
                    targetWeight: setPlan.weight,
                    targetReps: setPlan.reps,
                    actualWeight: initial.weight,
                    actualReps: initial.reps,
                    targetWeightSide: setPlan.weightSide,
                    targetRepsSide: setPlan.repsSide,
                    actualWeightSide: initial.weightSide,
                    actualRepsSide: initial.repsSide,
                    actualEntrySource: initial.source,
                    sourceHistorySetID: initial.sourceHistorySetID,
                    actualWeightIsBlank: initial.weightIsBlank
                )
            )
        }
        return snapshot
    }

    static func replacementReview(
        sessionID: UUID,
        sourceSessionExerciseID: UUID,
        in context: ModelContext
    ) throws -> WorkoutExerciseReplacementReview {
        guard !context.hasChanges else { throw WorkoutServiceError.pendingChangesBeforeReplacement }
        try requireInProgressSession(sessionID, in: context)
        var sourceRequest = FetchDescriptor<SessionExercise>(predicate: #Predicate {
            $0.id == sourceSessionExerciseID && $0.sessionID == sessionID
        })
        sourceRequest.fetchLimit = 1
        guard let source = try context.fetch(sourceRequest).first else {
            throw WorkoutServiceError.replacementSourceChanged
        }
        let sourceID = source.id
        let rows = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.sessionExerciseID == sourceID }))
            .sorted { ($0.setNumber, $0.id.uuidString) < ($1.setNumber, $1.id.uuidString) }
        guard rows.allSatisfy({ $0.sessionID == sessionID && $0.exerciseID == source.exerciseID }) else {
            throw WorkoutServiceError.replacementSourceChanged
        }
        let review = WorkoutExerciseReplacementReview(
            sessionID: sessionID, sourceSessionExerciseID: source.id, sourceExerciseID: source.exerciseID,
            sourceOrder: source.order, sourceTargetSets: source.targetSets,
            sourcePlannedSetsJSON: source.plannedSetsJSON,
            sourceHasManuallyReducedSets: source.hasManuallyReducedSets,
            sourceStartedAt: source.exerciseStartedAt, sourceCompletedAt: source.exerciseCompletedAt,
            sets: rows.map(WorkoutExerciseReplacementReview.SetState.init)
        )
        guard review.defaultSetCount > 0 else { throw WorkoutServiceError.noIncompleteSet }
        return review
    }

    @discardableResult
    static func replaceRemainingExercise(
        review: WorkoutExerciseReplacementReview,
        with exercise: Exercise,
        configuration: ExerciseSetupDraft,
        confirmingEnteredData: Bool = false,
        in context: ModelContext,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> SessionExercise {
        let current = try replacementReview(sessionID: review.sessionID,
            sourceSessionExerciseID: review.sourceSessionExerciseID, in: context)
        guard current == review else { throw WorkoutServiceError.replacementSourceChanged }
        guard confirmingEnteredData || !review.requiresEnteredDataConfirmation else {
            throw WorkoutServiceError.replacementNeedsConfirmation
        }
        guard !configuration.plannedSets.isEmpty else { throw WorkoutServiceError.invalidReplacementPlan }
        let reviewSessionID = review.sessionID
        let replacementExerciseID = exercise.id
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.sessionID == reviewSessionID }))
        guard !snapshots.contains(where: { $0.exerciseID == replacementExerciseID }) else {
            throw WorkoutServiceError.exerciseAlreadyAdded
        }
        var exerciseRequest = FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == replacementExerciseID })
        exerciseRequest.fetchLimit = 1
        guard let selected = try context.fetch(exerciseRequest).first else {
            throw WorkoutServiceError.missingExerciseReference
        }
        guard !selected.isArchived else { throw WorkoutServiceError.archivedExercise }
        var sessionRequest = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.id == reviewSessionID })
        sessionRequest.fetchLimit = 1
        guard let session = try context.fetch(sessionRequest).first,
              let source = snapshots.first(where: { $0.id == review.sourceSessionExerciseID }) else {
            throw WorkoutServiceError.replacementSourceChanged
        }
        let sourceID = source.id
        let rows = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.sessionExerciseID == sourceID }))
        let preservesSource = rows.contains(where: \.isCompleted)
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            let replacement = try insertExercise(selected, to: session, configuration: configuration,
                order: source.order, snapshots: snapshots, in: context)
            if preservesSource {
                if source.plannedSetsJSON == nil { source.plannedSets = source.plannedSets }
                var reduction = max(0, rows.compactMap(\.reductionOrder).max() ?? 0)
                for row in rows.sorted(by: { ($0.setNumber, $0.id.uuidString) < ($1.setNumber, $1.id.uuidString) })
                    where row.reductionOrder == nil && !row.isCompleted {
                    reduction += 1
                    row.reductionOrder = reduction
                }
                source.targetSets = rows.filter { $0.reductionOrder == nil && $0.isCompleted }.count
                source.hasManuallyReducedSets = true
                let ordered = snapshots.sorted { ($0.order, $0.id.uuidString) < ($1.order, $1.id.uuidString) }
                var nextOrder = source.order + 1
                replacement.order = nextOrder
                for following in ordered.drop(while: { $0.id != source.id }).dropFirst() {
                    nextOrder = max(nextOrder + 1, following.order)
                    if following.order != nextOrder { following.order = nextOrder }
                }
            } else {
                rows.forEach(context.delete)
                context.delete(source)
            }
            try save(context)
            return replacement
        } catch {
            context.rollback()
            throw error
        }
    }

    static func reviewRemainingPlan(sessionID: UUID, in context: ModelContext) throws -> ActiveRemainingPlan {
        try remainingPlanRecords(sessionID: sessionID, in: context).review
    }

    static func canUseInRemainingStrengthPlan(_ exercise: Exercise) -> Bool {
        !exercise.isArchived && exercise.muscleGroup != "心肺"
            && !exercise.name.contains("跳绳") && !exercise.equipment.contains("跳绳")
    }

    static func saveRemainingPlan(
        _ changes: ActiveRemainingPlanChanges,
        expected: ActiveRemainingPlan,
        in context: ModelContext,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        let records = try remainingPlanRecords(sessionID: expected.sessionID, in: context)
        let stored = ModelContext(context.container)
        guard records.review == expected,
              try reviewRemainingPlan(sessionID: expected.sessionID, in: stored) == expected else {
            throw WorkoutServiceError.staleRemainingPlan
        }
        let moves = expected.movements
        let originalOrder = moves.map(\.id)
        guard changes.order.count == originalOrder.count, Set(changes.order) == Set(originalOrder),
              zip(changes.order, moves).allSatisfy({ requestedID, move in
                  move.canReorder || requestedID == move.id
              }) else { throw WorkoutServiceError.invalidExerciseOrder }
        if changes.order != originalOrder, Set(moves.map(\.order)).count != moves.count {
            throw WorkoutServiceError.invalidExerciseOrder
        }

        let editable = moves.filter { $0.id != changes.replacement?.movementID }
            .flatMap { move in move.editableSets.map { (move, $0) } }
        let editableByID = Dictionary(editable.map { ($0.1.id, ($0.0, $0.1)) }, uniquingKeysWith: { first, _ in first })
        for (id, target) in changes.targets {
            guard let (move, group) = editableByID[id],
                  target.weight.isFinite, target.weight >= 0, (1...86_400).contains(target.reps),
                  move.unit.recordsNumericLoad || target.weight == group.targetWeight else {
                throw WorkoutServiceError.invalidRemainingTargets
            }
        }

        var replacementExercise: Exercise?
        if let replacement = changes.replacement {
            guard let source = moves.first(where: { $0.id == replacement.movementID }),
                  !source.editableSets.isEmpty else { throw WorkoutServiceError.noIncompleteSet }
            let configuration = replacement.configuration
            guard (1...12).contains(configuration.plannedSets.count),
                  (0...3_600).contains(configuration.restSeconds),
                  configuration.plannedSets.allSatisfy({ plan in
                      plan.weight.isFinite && plan.weight >= 0 && (1...86_400).contains(plan.reps)
                          && (plan.prescription?.isValid ?? true)
                  }) else { throw WorkoutServiceError.invalidReplacementPlan }
            let catalog = try context.fetch(FetchDescriptor<Exercise>())
            guard let exercise = catalog.first(where: { $0.id == replacement.exerciseID }),
                  canUseInRemainingStrengthPlan(exercise) else {
                throw WorkoutServiceError.missingExerciseReference
            }
            let selected = ExerciseSelectionCatalog.selection(for: exercise, in: catalog,
                excluding: Set(moves.map(\.exerciseID)))
            guard selected?.id == exercise.id else { throw WorkoutServiceError.exerciseAlreadyAdded }
            replacementExercise = exercise
        }

        let snapshotsByID = Dictionary(records.snapshots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let setsByID = Dictionary(records.logs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            for (id, target) in changes.targets {
                guard let (move, _) = editableByID[id], let exercise = snapshotsByID[move.id],
                      let row = setsByID[id] else { throw WorkoutServiceError.staleRemainingPlan }
                applyRemainingTarget(target, to: row, exercise: exercise)
            }

            let arranged = changes.order.compactMap { snapshotsByID[$0] }
            if changes.order != originalOrder {
                for (exercise, slot) in zip(arranged, moves) where exercise.order != slot.order {
                    exercise.order = slot.order
                }
            }
            if let replacement = changes.replacement, let selected = replacementExercise,
               let source = moves.first(where: { $0.id == replacement.movementID }),
               let original = snapshotsByID[source.id] {
                let new = try insertExercise(selected, to: records.session, configuration: replacement.configuration,
                    order: original.order, snapshots: records.snapshots, in: context, asRemainingPlan: true)
                let rows = source.sets.compactMap { setsByID[$0.id] }
                if source.canReorder && rows.allSatisfy({ $0.sourceHistorySetID == nil }) {
                    rows.forEach(context.delete)
                    context.delete(original)
                } else {
                    // Keep original plan indices for groups with a record and for their reduction history.
                    if original.plannedSetsJSON == nil { original.plannedSets = original.plannedSets }
                    var reductionOrder = max(0, rows.compactMap(\.reductionOrder).max() ?? 0)
                    for state in source.editableSets {
                        reductionOrder += 1
                        setsByID[state.id]?.reductionOrder = reductionOrder
                    }
                    original.hasManuallyReducedSets = true
                    original.targetSets = rows.filter { $0.reductionOrder == nil }.count
                    var nextOrder = original.order + 1
                    new.order = nextOrder
                    for following in arranged.drop(while: { $0.id != original.id }).dropFirst() {
                        nextOrder = max(nextOrder + 1, following.order)
                        if following.order != nextOrder { following.order = nextOrder }
                    }
                }
            }
            try save(context)
            guard !context.hasChanges else { throw WorkoutServiceError.staleRemainingPlan }
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func remainingPlanRecords(
        sessionID: UUID, in context: ModelContext
    ) throws -> (review: ActiveRemainingPlan, session: WorkoutSession, snapshots: [SessionExercise], logs: [SetLog]) {
        guard !context.hasChanges else { throw WorkoutServiceError.pendingChangesBeforeReplacement }
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.id == sessionID }))
        guard sessions.count == 1, let session = sessions.first,
              session.statusRaw == WorkoutSessionStatus.inProgress.rawValue else {
            throw WorkoutServiceError.sessionNotInProgress
        }
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.sessionID == sessionID }))
            .sorted { ($0.order, $0.id.uuidString) < ($1.order, $1.id.uuidString) }
        let ids = snapshots.map(\.id)
        let logs = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
            $0.sessionID == sessionID || ids.contains($0.sessionExerciseID)
        }))
        guard Set(ids).count == ids.count, Set(logs.map(\.id)).count == logs.count else {
            throw WorkoutServiceError.staleRemainingPlan
        }
        let snapshotsByID = Dictionary(snapshots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard logs.allSatisfy({ row in
            row.sessionID == sessionID && snapshotsByID[row.sessionExerciseID]?.exerciseID == row.exerciseID
        }) else { throw WorkoutServiceError.staleRemainingPlan }
        let grouped = Dictionary(grouping: logs, by: \.sessionExerciseID)
        let moves = snapshots.map { snapshot in
            let rows = (grouped[snapshot.id] ?? []).sorted { ($0.setNumber, $0.id.uuidString) < ($1.setNumber, $1.id.uuidString) }
            return ActiveRemainingPlan.Movement(snapshot, logs: rows)
        }
        let review = ActiveRemainingPlan(sessionID: session.id, scheduleID: session.scheduledWorkoutID,
            templateID: session.templateID, title: session.templateName, movements: moves)
        return (review, session, snapshots, logs)
    }

    private static func applyRemainingTarget(
        _ target: ActiveRemainingPlanChanges.Target, to row: SetLog, exercise: SessionExercise
    ) {
        let usesPlanDefaults = row.actualEntrySource == .plan || row.actualEntrySource == .blank
        if usesPlanDefaults {
            if exercise.volumeUnit.recordsNumericLoad, !row.isActualWeightBlank,
               row.actualWeight == row.targetWeight {
                row.actualWeight = target.weight
            }
            if row.actualReps == row.targetReps { row.actualReps = target.reps }
        }
        row.targetWeight = target.weight
        row.targetReps = target.reps

        guard let data = exercise.plannedSetsJSON?.data(using: .utf8),
              var plans = try? JSONDecoder().decode([WorkoutSetPlan].self, from: data),
              plans.indices.contains(row.setNumber - 1) else { return }
        let index = row.setNumber - 1
        plans[index].weight = target.weight
        if plans[index].reps != target.reps {
            plans[index].reps = target.reps
            plans[index].prescription?.repsLower = target.reps
            plans[index].prescription?.repsUpper = target.reps
        }
        exercise.plannedSets = plans
    }

    /// Applies the menu shown in the day builder to an already-running workout.
    /// Completed sets remain historical facts; only unfinished rows are reshaped
    /// to the new plan. Pure session reordering uses reorderExercises without
    /// changing any plan or actual rows.
    static func syncMenu(
        _ inputs: [DailyPlanExerciseInput],
        to session: WorkoutSession,
        muscleGroups: [String]? = nil,
        defaultPlanPattern: SetPlanPattern? = nil,
        in context: ModelContext
    ) throws {
        guard session.status == .inProgress else {
            throw WorkoutServiceError.sessionNotInProgress
        }
        guard !inputs.isEmpty else {
            throw WorkoutServiceError.emptyTemplate
        }
        guard Set(inputs.map(\.exerciseID)).count == inputs.count else {
            throw DailyPlanServiceError.duplicateExercise
        }
        let normalizedMuscleGroups = muscleGroups?.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        if muscleGroups != nil, normalizedMuscleGroups?.isEmpty != false {
            throw DailyPlanServiceError.emptyMuscleGroups
        }
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let exerciseByID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for input in inputs {
            guard let exercise = exerciseByID[input.exerciseID] else {
                throw WorkoutServiceError.missingExerciseReference
            }
            guard !exercise.isArchived else {
                throw WorkoutServiceError.archivedExercise
            }
        }

        let sessionID = session.id
        var snapshots = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.sessionID == sessionID }))
        let bodyMeasurements = try context.fetch(FetchDescriptor<BodyMeasurement>())
        let existingBodyWeightSnapshot = snapshots.first(where: { $0.bodyWeightKgSnapshot != nil })
        let fallbackBodyWeightSnapshot = existingBodyWeightSnapshot == nil
            ? BodyWeightSnapshotResolver.resolveSnapshot(
                for: session.startedAt,
                measurements: bodyMeasurements,
                currentHealthWeightKg: nil
            )
            : nil
        let availableBodyWeight = existingBodyWeightSnapshot?.bodyWeightKgSnapshot
            ?? fallbackBodyWeightSnapshot?.weightKg
        let availableBodyWeightSourceDate = existingBodyWeightSnapshot != nil
            ? existingBodyWeightSnapshot?.bodyWeightSnapshotSourceDate
            : fallbackBodyWeightSnapshot?.sourceDate
        let historyLogs = try context.fetch(FetchDescriptor<SetLog>())
        let historySessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let historySnapshots = try context.fetch(FetchDescriptor<SessionExercise>())
        let historySchedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let allLogs = historyLogs.filter { $0.sessionID == session.id }
        let requestedIDs = Set(inputs.map(\.exerciseID))
        let removedSnapshotIDs = Set(snapshots.filter { !requestedIDs.contains($0.exerciseID) }.map(\.id))
        guard !allLogs.contains(where: {
            removedSnapshotIDs.contains($0.sessionExerciseID)
                && ($0.isCompleted || $0.startedAt != nil || $0.hasManualActualInput || $0.reductionOrder != nil)
        }) else {
            throw WorkoutServiceError.cannotRemoveStartedExercise
        }
        for snapshot in snapshots where allLogs.contains(where: { $0.sessionExerciseID == snapshot.id && $0.reductionOrder != nil }) {
            guard let input = inputs.first(where: { $0.exerciseID == snapshot.exerciseID }) else { continue }
            guard input.plannedSets == snapshot.plannedSets,
                  max(30, input.restSeconds) == snapshot.restSeconds,
                  input.planPattern == snapshot.planPattern,
                  input.patternSource == snapshot.patternSource else {
                throw WorkoutServiceError.reducedExercisePlanLocked
            }
        }
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            // Reject every protected removal before mutating defaults, plans or other rows.
            if let defaultPlanPattern {
                session.defaultPlanPattern = defaultPlanPattern
            }
        let startedExerciseIDs = Set(snapshots.compactMap { snapshot -> UUID? in
            let hasStarted = allLogs.contains {
                $0.sessionExerciseID == snapshot.id && ($0.isCompleted || $0.startedAt != nil)
            }
            return hasStarted ? snapshot.exerciseID : nil
        })
        let lockedOrders = Dictionary(snapshots.compactMap { snapshot in
            startedExerciseIDs.contains(snapshot.exerciseID)
                ? (snapshot.exerciseID, snapshot.order)
                : nil
        }, uniquingKeysWith: { first, _ in first })
        let availableOrders = (0..<inputs.count).filter { !Set(lockedOrders.values).contains($0) }
        let movableIDs = inputs.map(\.exerciseID).filter { !startedExerciseIDs.contains($0) }
        let movableOrders = Dictionary(zip(movableIDs, availableOrders), uniquingKeysWith: { first, _ in first })

        for snapshot in snapshots where !requestedIDs.contains(snapshot.exerciseID) {
            let exerciseLogs = allLogs.filter { $0.sessionExerciseID == snapshot.id }
            exerciseLogs.forEach(context.delete)
            context.delete(snapshot)
        }
        snapshots.removeAll { !requestedIDs.contains($0.exerciseID) }

        for (order, input) in inputs.enumerated() {
            let plans = input.plannedSets.isEmpty
                ? [WorkoutSetPlan(weight: 0, reps: 1)]
                : input.plannedSets
            let catalogExercise = exerciseByID[input.exerciseID]!
            let snapshot: SessionExercise

            if let existing = snapshots.first(where: { $0.exerciseID == input.exerciseID }) {
                snapshot = existing
            } else {
                snapshot = SessionExercise(
                    sessionID: session.id,
                    exerciseID: catalogExercise.id,
                    exerciseName: catalogExercise.name,
                    order: order,
                    targetSets: plans.count,
                    minReps: plans.map(\.reps).min() ?? 1,
                    maxReps: plans.map(\.reps).max() ?? 1,
                    targetWeight: plans.first?.weight ?? 0,
                    restSeconds: input.restSeconds,
                    muscleGroup: catalogExercise.muscleGroup,
                    exerciseNotes: catalogExercise.notes,
                    referenceURL: catalogExercise.referenceURL,
                    volumeUnit: catalogExercise.volumeUnit,
                    plannedSets: plans,
                    planPattern: input.planPattern,
                    patternSource: input.patternSource,
                    bodyWeightKgSnapshot: catalogExercise.volumeUnit == .bodyweight
                        ? availableBodyWeight
                        : nil,
                    bodyWeightSnapshotSourceDate: catalogExercise.volumeUnit == .bodyweight
                        ? availableBodyWeightSourceDate
                        : nil,
                    equipmentSnapshot: catalogExercise.equipment
                )
                context.insert(snapshot)
                snapshots.append(snapshot)
            }

            snapshot.order = lockedOrders[input.exerciseID] ?? movableOrders[input.exerciseID] ?? order

            var exerciseLogs = allLogs
                .filter { $0.sessionExerciseID == snapshot.id }
                .sorted { $0.setNumber < $1.setNumber }
            let exerciseHasStarted = exerciseLogs.contains { $0.isCompleted || $0.startedAt != nil }

            if exerciseLogs.contains(where: { $0.reductionOrder != nil }) { continue }
            let reference = WorkoutHistoryResolver.latest(exerciseID: snapshot.exerciseID,
                unit: snapshot.volumeUnit, equipment: snapshot.equipmentSnapshot, before: session.startedAt,
                excludingSessionID: session.id, sessions: historySessions, snapshots: historySnapshots,
                logs: historyLogs, schedules: historySchedules, identityIDs: catalogExercise.historyIdentityIDs)

            let forceWeightBlank = snapshot.exerciseNotes.contains("重量待当天热身确定")
                || snapshot.exerciseNotes.contains("重量留空")

            snapshot.restSeconds = max(30, input.restSeconds)
            snapshot.planPattern = input.planPattern
            snapshot.patternSource = input.patternSource

            if !exerciseHasStarted {
                snapshot.targetSets = plans.count
                snapshot.minReps = plans.map(\.reps).min() ?? 1
                snapshot.maxReps = plans.map(\.reps).max() ?? 1
                snapshot.targetWeight = plans.first?.weight ?? 0
                snapshot.plannedSets = plans
            }

            for (index, plan) in plans.enumerated() {
                if exerciseLogs.indices.contains(index) {
                    let log = exerciseLogs[index]
                    guard !log.isCompleted, log.startedAt == nil else { continue }
                    let expectedBodyWeight = snapshot.bodyWeightKgSnapshot ?? availableBodyWeight ?? 0
                    let usedPlanDefaults: Bool = {
                        if log.actualEntrySource == .blank || log.isActualWeightBlank {
                            return log.actualReps == log.targetReps
                                && log.actualWeightSide == log.targetWeightSide
                                && log.actualRepsSide == log.targetRepsSide
                        }
                        guard log.actualEntrySource == .plan else { return false }
                        let weightMatches = snapshot.volumeUnit == .bodyweight
                            ? (log.actualWeight == expectedBodyWeight || log.actualWeight == 0)
                            : (log.actualWeight == log.targetWeight)
                        return weightMatches
                            && log.actualReps == log.targetReps
                            && log.actualWeightSide == log.targetWeightSide
                            && log.actualRepsSide == log.targetRepsSide
                    }()
                    log.setNumber = index + 1
                    log.targetWeight = plan.weight
                    log.targetReps = plan.reps
                    log.targetWeightSide = plan.weightSide
                    log.targetRepsSide = plan.repsSide
                    if usedPlanDefaults {
                        let initial = WorkoutInitialActual.planFallback(plan, unit: snapshot.volumeUnit,
                            forceWeightBlank: forceWeightBlank,
                            bodyWeightKg: snapshot.bodyWeightKgSnapshot ?? availableBodyWeight)
                        log.actualWeight = initial.weight
                        log.actualReps = initial.reps
                        log.actualWeightSide = initial.weightSide
                        log.actualRepsSide = initial.repsSide
                        log.actualEntrySource = initial.source
                        log.sourceHistorySetID = initial.sourceHistorySetID
                        log.actualWeightIsBlank = initial.weightIsBlank
                    }
                } else {
                    let initial = WorkoutInitialActual.resolve(fallback: .planFallback(plan, unit: snapshot.volumeUnit,
                        forceWeightBlank: forceWeightBlank,
                        bodyWeightKg: snapshot.bodyWeightKgSnapshot ?? availableBodyWeight), unit: snapshot.volumeUnit,
                        selection: .planFirst(reference: reference, setIndex: index,
                            allowsHistoryFallback: WorkoutInitialActual.allowsHistoryFallback(
                                for: plan, unit: snapshot.volumeUnit, forceWeightBlank: forceWeightBlank)))
                    let log = SetLog(
                        sessionID: session.id,
                        sessionExerciseID: snapshot.id,
                        exerciseID: snapshot.exerciseID,
                        setNumber: index + 1,
                        targetWeight: plan.weight,
                        targetReps: plan.reps,
                        actualWeight: initial.weight,
                        actualReps: initial.reps,
                        targetWeightSide: plan.weightSide,
                        targetRepsSide: plan.repsSide,
                        actualWeightSide: initial.weightSide,
                        actualRepsSide: initial.repsSide,
                        actualEntrySource: initial.source,
                        sourceHistorySetID: initial.sourceHistorySetID,
                        actualWeightIsBlank: initial.weightIsBlank
                    )
                    context.insert(log)
                    exerciseLogs.append(log)
                }
            }

            var deletedLogIDs: Set<UUID> = []
            for log in exerciseLogs.dropFirst(plans.count)
                where !log.isCompleted && log.startedAt == nil && !log.hasManualActualInput {
                deletedLogIDs.insert(log.id)
                context.delete(log)
            }
            let remainingLogs = exerciseLogs.filter { !deletedLogIDs.contains($0.id) }

            if exerciseHasStarted {
                let protectedLogs = remainingLogs.filter { $0.isCompleted || $0.startedAt != nil || $0.hasManualActualInput }
                let protectedUpperBound = protectedLogs.map(\.setNumber).max() ?? 0
                let mergedCount = max(plans.count, protectedUpperBound)
                let originalPlans = snapshot.plannedSets
                let mergedPlans = (0..<mergedCount).map { index -> WorkoutSetPlan in
                    if let log = remainingLogs.first(where: {
                        $0.setNumber == index + 1 && ($0.isCompleted || $0.startedAt != nil || $0.hasManualActualInput)
                    }) {
                        return WorkoutSetPlan(
                            weight: log.targetWeight,
                            reps: log.targetReps,
                            weightSide: log.targetWeightSide,
                            repsSide: log.targetRepsSide,
                            actualDefaultPolicy: originalPlans.indices.contains(index) ? originalPlans[index].actualDefaultPolicy : nil
                        )
                    }
                    if plans.indices.contains(index) { return plans[index] }
                    if originalPlans.indices.contains(index) { return originalPlans[index] }
                    return WorkoutSetPlan(weight: snapshot.targetWeight, reps: snapshot.minReps)
                }
                snapshot.plannedSets = mergedPlans
                snapshot.targetSets = mergedPlans.count
                snapshot.minReps = mergedPlans.map(\.reps).min() ?? 1
                snapshot.maxReps = mergedPlans.map(\.reps).max() ?? 1
                snapshot.targetWeight = mergedPlans.first?.weight ?? snapshot.targetWeight
            }
        }

            if let normalizedMuscleGroups {
                let titleGroups = normalizedMuscleGroups.prefix(3).joined(separator: " + ")
                let updatedTitle = "\(titleGroups) · 当天菜单"
                session.templateName = updatedTitle
                if let scheduledWorkoutID = session.scheduledWorkoutID {
                    var scheduleRequest = FetchDescriptor<ScheduledWorkout>(predicate: #Predicate { $0.id == scheduledWorkoutID })
                    scheduleRequest.fetchLimit = 1
                    if let schedule = try context.fetch(scheduleRequest).first {
                        schedule.templateName = updatedTitle
                        schedule.updatedAt = .now
                    }
                }
            }

            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Changes only this in-progress session's presentation order. Exercise and set
    /// identities, original prescriptions, actuals, and timing never move between rows.
    static func reorderExercises(
        sessionID: UUID,
        orderedSessionExerciseIDs: [UUID],
        in context: ModelContext
    ) throws {
        try requireInProgressSession(sessionID, in: context)
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>(
            predicate: #Predicate { $0.sessionID == sessionID }
        ))
        let existingIDs = Set(snapshots.map(\.id))
        guard !snapshots.isEmpty,
              existingIDs.count == snapshots.count,
              orderedSessionExerciseIDs.count == snapshots.count,
              Set(orderedSessionExerciseIDs) == existingIDs else {
            throw WorkoutServiceError.invalidExerciseOrder
        }
        let snapshotsByID = Dictionary(snapshots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let previousOrders = snapshots.map { ($0, $0.order) }
        for (order, id) in orderedSessionExerciseIDs.enumerated() {
            snapshotsByID[id]?.order = order
        }
        do {
            try context.save()
        } catch {
            // Do not roll back the whole context: pending workout input belongs to
            // its own save flow. Restore only the fields this operation owns.
            for (snapshot, order) in previousOrders { snapshot.order = order }
            throw error
        }
    }

    @discardableResult
    static func addSet(
        to exercise: SessionExercise,
        in context: ModelContext
    ) throws -> SetLog {
        try requireInProgressSession(exercise.sessionID, in: context)
        let exerciseID = exercise.id
        let logs = try context.fetch(FetchDescriptor<SetLog>(
            predicate: #Predicate { $0.sessionExerciseID == exerciseID },
            sortBy: [SortDescriptor(\.setNumber)]
        ))
        let previous = logs.last { $0.reductionOrder == nil }
        let setNumber = (logs.map(\.setNumber).max() ?? 0) + 1
        let defaultActualWeight: Double = {
            if let previous { return previous.actualWeight }
            if exercise.volumeUnit == .bodyweight { return exercise.bodyWeightKgSnapshot ?? 0 }
            return exercise.targetWeight
        }()
        let defaultWeightIsBlank: Bool? = {
            if let previous { return previous.actualWeightIsBlank }
            return exercise.volumeUnit == .bodyweight ? false : nil
        }()
        let log = SetLog(
            sessionID: exercise.sessionID,
            sessionExerciseID: exercise.id,
            exerciseID: exercise.exerciseID,
            setNumber: setNumber,
            targetWeight: previous?.targetWeight ?? exercise.targetWeight,
            targetReps: previous?.targetReps ?? exercise.minReps,
            actualWeight: defaultActualWeight,
            actualReps: previous?.actualReps ?? exercise.minReps,
            targetWeightSide: previous?.targetWeightSide ?? .bilateral,
            targetRepsSide: previous?.targetRepsSide ?? .bilateral,
            actualWeightSide: previous?.actualWeightSide,
            actualRepsSide: previous?.actualRepsSide,
            actualEntrySource: defaultWeightIsBlank == true ? .blank : .plan,
            sourceHistorySetID: nil,
            actualWeightIsBlank: defaultWeightIsBlank
        )
        let oldTarget = exercise.targetSets
        let oldPlan = exercise.plannedSetsJSON
        let oldCompletion = exercise.exerciseCompletedAt
        if oldPlan == nil { exercise.plannedSets = exercise.plannedSets }
        context.insert(log)
        exercise.targetSets = logs.filter { $0.reductionOrder == nil }.count + 1
        exercise.exerciseCompletedAt = nil
        do { try context.save() } catch {
            context.delete(log)
            exercise.targetSets = oldTarget
            exercise.plannedSetsJSON = oldPlan
            exercise.exerciseCompletedAt = oldCompletion
            throw error
        }
        return log
    }

    static func restorePlanDefaults(for exercise: SessionExercise, in context: ModelContext) throws {
        try requireInProgressSession(exercise.sessionID, in: context)
        let id = exercise.id
        let rows = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.sessionExerciseID == id }))
        let plans = exercise.plannedSets
        let legacyBlank = exercise.exerciseNotes.contains("重量待当天热身确定") || exercise.exerciseNotes.contains("重量留空")
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        for row in rows where row.reductionOrder == nil && !row.isCompleted && row.startedAt == nil && !row.isWarmup {
            let index = row.setNumber - 1
            let policy = plans.indices.contains(index) ? plans[index].actualDefaultPolicy : nil
            let plan = WorkoutSetPlan(weight: row.targetWeight, reps: row.targetReps,
                weightSide: row.targetWeightSide, repsSide: row.targetRepsSide, actualDefaultPolicy: policy)
            let initial = WorkoutInitialActual.planFallback(plan, unit: exercise.volumeUnit,
                forceWeightBlank: legacyBlank, bodyWeightKg: exercise.bodyWeightKgSnapshot)
            row.actualWeight = initial.weight
            row.actualReps = initial.reps
            row.actualWeightSide = initial.weightSide
            row.actualRepsSide = initial.repsSide
            row.actualEntrySource = initial.source
            row.actualWeightIsBlank = initial.weightIsBlank
            row.actualBandResistance = nil
            row.rir = nil
            row.sourceHistorySetID = nil
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    static func reductionCandidate(for exercise: SessionExercise, in context: ModelContext) throws -> SetLog? {
        try requireInProgressSession(exercise.sessionID, in: context)
        let exerciseID = exercise.id
        return try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
            $0.sessionExerciseID == exerciseID && !$0.isCompleted
        }))
            .filter { $0.reductionOrder == nil }
            .max { ($0.setNumber, $0.id.uuidString) < ($1.setNumber, $1.id.uuidString) }
    }

    static func reductionNeedsConfirmation(_ log: SetLog) -> Bool {
        log.hasManualActualInput || log.actualEntrySource == .legacy || log.rir != nil
            || log.isPRTest == true || log.startedAt != nil
    }

    static func reduceSet(from exercise: SessionExercise, candidateID: UUID, confirmingEnteredData: Bool = false, in context: ModelContext) throws {
        guard let candidate = try reductionCandidate(for: exercise, in: context), candidate.id == candidateID else {
            throw WorkoutServiceError.noIncompleteSet
        }
        guard confirmingEnteredData || !reductionNeedsConfirmation(candidate) else {
            throw WorkoutServiceError.reductionNeedsConfirmation
        }
        let exerciseID = exercise.id
        let rows = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.sessionExerciseID == exerciseID }))
        let oldTarget = exercise.targetSets
        let oldFlag = exercise.hasManuallyReducedSets
        let oldPlan = exercise.plannedSetsJSON
        let oldCompletion = exercise.exerciseCompletedAt
        if oldPlan == nil { exercise.plannedSets = exercise.plannedSets }
        candidate.reductionOrder = (rows.compactMap(\.reductionOrder).max() ?? 0) + 1
        exercise.hasManuallyReducedSets = true
        let active = rows.filter { $0.reductionOrder == nil }
        exercise.targetSets = active.count
        if !active.isEmpty && active.allSatisfy(\.isCompleted) {
            exercise.exerciseCompletedAt = oldCompletion ?? max(.now, exercise.exerciseStartedAt ?? .now)
        } else {
            exercise.exerciseCompletedAt = nil
        }
        do { try context.save() } catch {
            candidate.reductionOrder = nil
            exercise.targetSets = oldTarget
            exercise.hasManuallyReducedSets = oldFlag
            exercise.plannedSetsJSON = oldPlan
            exercise.exerciseCompletedAt = oldCompletion
            throw error
        }
    }

    static func restoreReducedSet(for exercise: SessionExercise, in context: ModelContext) throws {
        try requireInProgressSession(exercise.sessionID, in: context)
        let exerciseID = exercise.id
        let rows = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.sessionExerciseID == exerciseID }))
        guard let row = rows.filter({ $0.reductionOrder != nil }).max(by: { $0.reductionOrder! < $1.reductionOrder! }) else {
            throw WorkoutServiceError.noIncompleteSet
        }
        let order = row.reductionOrder
        let oldTarget = exercise.targetSets
        let oldCompletion = exercise.exerciseCompletedAt
        row.reductionOrder = nil
        exercise.targetSets = rows.filter { $0.reductionOrder == nil }.count
        exercise.exerciseCompletedAt = nil
        do { try context.save() } catch {
            row.reductionOrder = order
            exercise.targetSets = oldTarget
            exercise.exerciseCompletedAt = oldCompletion
            throw error
        }
    }

    static func removalBlocker(
        for exercise: SessionExercise,
        logs: [SetLog],
        exerciseCount: Int
    ) -> WorkoutServiceError? {
        if exercise.exerciseCompletedAt != nil || logs.contains(where: {
            $0.isCompleted || $0.startedAt != nil || $0.completedAt != nil
                || $0.restStartedAt != nil || $0.restEndedAt != nil || $0.restDurationSeconds != nil
        }) {
            return .cannotRemoveStartedExercise
        }
        if logs.contains(where: { $0.reductionOrder != nil }) {
            return .reducedExercisePlanLocked
        }
        if exerciseCount <= 1 { return .cannotRemoveLastExercise }
        return nil
    }

    static func removeExercise(
        _ exercise: SessionExercise,
        from session: WorkoutSession,
        confirmingDraftRemoval: Bool = false,
        in context: ModelContext,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        guard session.status == .inProgress else { throw WorkoutServiceError.sessionNotInProgress }
        guard !context.hasChanges else { throw WorkoutServiceError.pendingChangesBeforeRemoval }
        let sessionID = session.id
        let exerciseID = exercise.id
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.id == sessionID }))
        guard sessions.count == 1, let currentSession = sessions.first, currentSession.status == .inProgress else {
            throw WorkoutServiceError.sessionNotInProgress
        }
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.sessionID == sessionID }))
        let matching = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.id == exerciseID }))
        guard matching.count == 1, let current = matching.first, current.sessionID == sessionID,
              exercise.sessionID == sessionID, exercise.exerciseID == current.exerciseID else {
            throw WorkoutServiceError.invalidExerciseRemoval
        }
        let rows = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.sessionExerciseID == exerciseID }))
        guard rows.allSatisfy({ $0.sessionID == sessionID && $0.exerciseID == current.exerciseID }) else {
            throw WorkoutServiceError.invalidExerciseRemoval
        }
        if let blocker = removalBlocker(for: current, logs: rows, exerciseCount: snapshots.count) {
            throw blocker
        }
        let hasDraft = !current.performanceNotes.isEmpty || current.feelingRaw != nil || rows.contains(where: reductionNeedsConfirmation)
        guard !hasDraft || confirmingDraftRemoval else { throw WorkoutServiceError.removalNeedsConfirmation }

        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            rows.forEach(context.delete)
            context.delete(current)
            try save(context)
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func requireInProgressSession(
        _ sessionID: UUID,
        in context: ModelContext
    ) throws {
        var request = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.id == sessionID })
        request.fetchLimit = 1
        guard try context.fetch(request).first?.status == .inProgress else {
            throw WorkoutServiceError.sessionNotInProgress
        }
    }

    static func activeSession(in context: ModelContext) throws -> WorkoutSession? {
        let inProgress = WorkoutSessionStatus.inProgress.rawValue
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.statusRaw == inProgress },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    @discardableResult
    static func finish(
        session: WorkoutSession,
        schedules: [ScheduledWorkout],
        at completedAt: Date = .now,
        timeZone: TimeZone = .current,
        in context: ModelContext,
        commit: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> EarlyExecutionShiftPlan? {
        let templatePlanUpdates = try persistentTemplatePlanUpdates(
            for: session,
            in: context
        )
        let hadChanges = context.hasChanges
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }

        let previousStatus = session.status
        let previousCompletedAt = session.completedAt
        let previousRestEndDate = session.restEndDate
        let previousSessionPlannedDate = session.plannedDate
        let previousTrainingLocalDay = session.trainingLocalDay
        let previousTrainingTimeZone = session.trainingTimeZoneIdentifier

        let targetSchedule: ScheduledWorkout?
        if let scheduledID = session.scheduledWorkoutID {
            if let matched = schedules.first(where: { $0.id == scheduledID }) {
                targetSchedule = matched
            } else if FatLossBackupService.isRegistered(ScheduledWorkout.self, in: context) {
                var request = FetchDescriptor<ScheduledWorkout>(predicate: #Predicate { $0.id == scheduledID })
                request.fetchLimit = 1
                targetSchedule = try context.fetch(request).first
            } else {
                targetSchedule = nil
            }
        } else {
            targetSchedule = nil
        }
        let previousScheduleStatus = targetSchedule?.status
        let previousScheduleUpdatedAt = targetSchedule?.updatedAt
        let previousTemplatePlans = templatePlanUpdates.map { ($0.item, $0.item.plannedSetsJSON, $0.item.targetSets, $0.item.minReps, $0.item.maxReps, $0.item.targetWeight) }

        var stagedShift: StagedEarlyExecutionShift?
        let todayDay = TrainingLocalDate.key(completedAt, timeZone: timeZone)

        do {
            if let targetSchedule,
               TrainingScheduleDate.localDay(targetSchedule, timeZone: timeZone) > todayDay {
                stagedShift = try ScheduleService.stageEarlyExecutionShift(
                    for: targetSchedule,
                    toToday: completedAt,
                    timeZone: timeZone,
                    in: context
                )
                session.plannedDate = targetSchedule.plannedDate
                session.trainingLocalDay = todayDay
                session.trainingTimeZoneIdentifier = timeZone.identifier
            } else if targetSchedule == nil,
                      TrainingHistoryDate.localDay(session, schedule: nil, timeZone: timeZone) > todayDay {
                session.plannedDate = MealLocalDay.date(todayDay, timeZone: timeZone) ?? completedAt.startOfDay
                session.trainingLocalDay = todayDay
                session.trainingTimeZoneIdentifier = timeZone.identifier
            }

            session.status = .completed
            session.completedAt = completedAt
            session.restEndDate = nil
            targetSchedule?.status = .completed
            targetSchedule?.updatedAt = completedAt

            templatePlanUpdates.forEach { update in
                update.item.plannedSets = update.plans
            }

            try commit(context)
            if stagedShift != nil {
                ScheduleService.refreshReminders(in: context)
            }
            return stagedShift?.plan
        } catch {
            stagedShift?.restore()
            session.status = previousStatus
            session.completedAt = previousCompletedAt
            session.restEndDate = previousRestEndDate
            session.plannedDate = previousSessionPlannedDate
            session.trainingLocalDay = previousTrainingLocalDay
            session.trainingTimeZoneIdentifier = previousTrainingTimeZone
            if let targetSchedule {
                if let previousScheduleStatus {
                    targetSchedule.status = previousScheduleStatus
                }
                if let previousScheduleUpdatedAt {
                    targetSchedule.updatedAt = previousScheduleUpdatedAt
                }
            }
            for (item, json, targetSets, minReps, maxReps, targetWeight) in previousTemplatePlans {
                item.plannedSetsJSON = json
                item.targetSets = targetSets
                item.minReps = minReps
                item.maxReps = maxReps
                item.targetWeight = targetWeight
            }
            if !hadChanges { context.rollback() }
            throw error
        }
    }

    private static func persistentTemplatePlanUpdates(
        for session: WorkoutSession,
        in context: ModelContext
    ) throws -> [(item: TemplateExercise, plans: [WorkoutSetPlan])] {
        guard let templateID = session.templateID else { return [] }

        var templateRequest = FetchDescriptor<WorkoutTemplate>(predicate: #Predicate { $0.id == templateID })
        templateRequest.fetchLimit = 1
        guard let template = try context.fetch(templateRequest).first,
              !template.isOneOff else {
            return []
        }

        let sessionID = session.id
        let templateItems = try context.fetch(FetchDescriptor<TemplateExercise>(predicate: #Predicate { $0.templateID == templateID }))
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.sessionID == sessionID }))
        let snapshotByExerciseID = Dictionary(
            snapshots.map { ($0.exerciseID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let completedWorkingSets = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
            $0.sessionID == sessionID && $0.isCompleted && !$0.isWarmup && $0.actualReps > 0
        }))

        return templateItems.compactMap { item in
            guard let snapshot = snapshotByExerciseID[item.exerciseID], snapshot.hasManuallyReducedSets != true else { return nil }
            let matchingSets = completedWorkingSets
                .filter { $0.sessionExerciseID == snapshot.id }
                .sorted { lhs, rhs in
                    if lhs.setNumber != rhs.setNumber { return lhs.setNumber < rhs.setNumber }
                    return lhs.id.uuidString < rhs.id.uuidString
                }
            let existingPlans = item.plannedSets
            // Never shrink a reusable template when the workout finishes early with fewer completed working sets.
            guard !matchingSets.isEmpty, matchingSets.count >= existingPlans.count else { return nil }

            let plans = matchingSets.enumerated().map { index, log in
                let prior = existingPlans.indices.contains(index) ? existingPlans[index] : existingPlans.last
                return WorkoutSetPlan(
                    weight: snapshot.volumeUnit.recordsNumericLoad ? log.actualWeight : 0,
                    reps: log.actualReps,
                    weightSide: log.actualWeightSide,
                    repsSide: log.actualRepsSide,
                    actualDefaultPolicy: prior?.actualDefaultPolicy,
                    prescription: prior?.prescription
                )
            }
            return (item, plans)
        }
    }

    static func discard(
        session: WorkoutSession,
        schedules: [ScheduledWorkout],
        in context: ModelContext
    ) throws {
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }

        let previousStatus = session.status
        let previousCompletedAt = session.completedAt
        let previousRestEndDate = session.restEndDate
        let targetSchedule = session.scheduledWorkoutID.flatMap { scheduledID in
            schedules.first(where: { $0.id == scheduledID && $0.status == .inProgress })
        }
        let previousScheduleStatus = targetSchedule?.status
        let previousScheduleUpdatedAt = targetSchedule?.updatedAt

        session.status = .discarded
        session.completedAt = .now
        session.restEndDate = nil

        if let targetSchedule {
            targetSchedule.status = .planned
            targetSchedule.updatedAt = .now
        }
        do {
            try context.save()
        } catch {
            session.status = previousStatus
            session.completedAt = previousCompletedAt
            session.restEndDate = previousRestEndDate
            if let targetSchedule, let previousScheduleStatus, let previousScheduleUpdatedAt {
                targetSchedule.status = previousScheduleStatus
                targetSchedule.updatedAt = previousScheduleUpdatedAt
            }
            context.rollback()
            throw error
        }
    }
}
