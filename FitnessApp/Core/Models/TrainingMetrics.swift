import Foundation

enum TrainingProgressPeriod: String, CaseIterable, Identifiable {
    case week
    case month

    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: return "本周"
        case .month: return "本月"
        }
    }

    var previousTitle: String {
        switch self {
        case .week: return "上周"
        case .month: return "上月"
        }
    }

    var bucketSubtitle: String {
        switch self {
        case .week: return "每日训练容量 · kg"
        case .month: return "每周训练容量 · kg"
        }
    }
}

struct TrainingProgressBucket: Identifiable, Equatable {
    let startDate: Date
    let label: String
    let completedSessions: Int
    let workingSets: Int
    let volume: Double
    let activeMinutes: Int

    var id: Date { startDate }
}

struct TrainingProgressSummary: Equatable {
    let period: TrainingProgressPeriod
    let interval: DateInterval
    let completedSessions: Int
    let plannedWorkouts: Int
    let targetWorkouts: Int
    let workingSets: Int
    let volume: Double
    let activeMinutes: Int
    let previousVolume: Double
    let volumeChangePercent: Double?
    let buckets: [TrainingProgressBucket]
    var volumeNeedsReview = false

    var completionProgress: Double {
        guard targetWorkouts > 0 else { return 0 }
        return min(Double(completedSessions) / Double(targetWorkouts), 1)
    }
}

enum TrainingGoalMode: String, CaseIterable, Identifiable {
    case cuttingVolume
    case balancedProgression

    static let storageKey = "training.goal.mode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cuttingVolume:
            return "减脂 · 容量优先"
        case .balancedProgression:
            return "均衡 · 渐进超负荷"
        }
    }

    var detail: String {
        switch self {
        case .cuttingVolume:
            return "优先维持有效组数和训练容量，结合完成质量与恢复决定是否调整。"
        case .balancedProgression:
            return "各组稳定达到次数上限后，结合动作质量和恢复评估是否加重。"
        }
    }
}

enum ProgressionRecommendation: Equatable {
    case increase(percent: Double)
    case maintain
    case reduce

    func title(for goalMode: TrainingGoalMode) -> String {
        switch (goalMode, self) {
        case (.cuttingVolume, .increase):
            return "可选微加重 · 组数不减"
        case (.cuttingVolume, .maintain):
            return "维持重量与组数"
        case (.cuttingVolume, .reduce):
            return "减重保组数"
        case (.balancedProgression, .increase):
            return "建议小幅加重"
        case (.balancedProgression, .maintain):
            return "建议保持重量"
        case (.balancedProgression, .reduce):
            return "建议降低重量"
        }
    }
}

struct ProgressionAssessment: Equatable {
    let recommendation: ProgressionRecommendation
    let title: String
    let detail: String
    let currentVolume: Double
    let previousVolume: Double?
    let hasCompleteRIR: Bool
}

struct TrainingVolumeTrendPoint: Identifiable, Equatable {
    let date: Date
    let volume: Double
    let completedSets: Int
    let sessionCount: Int
    var volumeNeedsReview = false

    var id: Date { date }
}

struct ExerciseVolumeTrend: Identifiable, Equatable {
    let key: String
    let name: String
    let unit: ExerciseVolumeUnit
    let points: [TrainingVolumeTrendPoint]
    let totalVolume: Double
    let completedSets: Int
    let sessionCount: Int

    var id: String { key }
}

struct TrainingVolumeTrends: Equatable {
    let overall: [TrainingVolumeTrendPoint]
    let exercises: [ExerciseVolumeTrend]
}

struct TrainingVolumeReading: Equatable {
    private(set) var amount: Double
    private(set) var needsReview: Bool

    init(amount: Double = 0, needsReview: Bool = false) {
        self.amount = amount
        self.needsReview = needsReview
    }

    mutating func add(_ reading: TrainingVolumeReading) {
        let total = amount + reading.amount
        if total.isFinite { amount = total }
        needsReview = needsReview || reading.needsReview
    }
}

private struct TrainingVolumeAccumulator {
    var reading = TrainingVolumeReading()
    var completedSets = 0
    var sessionIDs: Set<UUID> = []

    mutating func add(_ reading: TrainingVolumeReading, sessionID: UUID) {
        self.reading.add(reading)
        completedSets += 1
        sessionIDs.insert(sessionID)
    }
}

enum TrainingMetrics {
    private static let confirmedLandmineExercise = UUID(uuidString: "8D516441-940A-4D6E-B340-13618516DA34")!
    private static let confirmedLandmineSnapshot = UUID(uuidString: "0378A70B-5A05-45C3-9984-20770FABBDAA")!
    private static let confirmedLandmineSets: [UUID: (recorded: Int, total: Int)] = [
        UUID(uuidString: "6920E5E7-3ED0-495F-9A5D-44708981BB0D")!: (8, 16),
        UUID(uuidString: "611A381E-915C-4F82-88A6-C88EBA784CEA")!: (10, 20),
        UUID(uuidString: "EE878DC3-46EE-4DB0-9BFF-2A4ADEB41D90")!: (10, 20),
        UUID(uuidString: "FE56ABBF-4792-495F-8CDE-5A026EBBA5B0")!: (40, 40)
    ]

    private static func reviewedLandmineRepetitions(_ log: SetLog) -> Int? {
        guard log.exerciseID == confirmedLandmineExercise, log.sessionExerciseID == confirmedLandmineSnapshot,
              log.isCompleted, !log.isWarmup, log.actualWeight == 20,
              log.actualWeightSideRaw == MeasurementSide.single.rawValue,
              log.actualRepsSideRaw == MeasurementSide.single.rawValue,
              let values = confirmedLandmineSets[log.id], log.actualReps == values.recorded else { return nil }
        return values.total
    }

    static func confirmedRepetitionSide(for log: SetLog) -> MeasurementSide? {
        guard reviewedLandmineRepetitions(log) == log.actualReps else { return nil }
        return .bilateral
    }

    static func setVolume(
        for log: SetLog,
        unit: ExerciseVolumeUnit,
        exerciseName: String? = nil,
        bodyWeightKg: Double? = nil
    ) -> TrainingVolumeReading {
        if unit == .bodyweight {
            let effectiveWeight = bodyWeightKg ?? (log.actualWeight > 0 ? log.actualWeight : nil)
            let raw = unit.volume(weight: effectiveWeight, reps: log.actualReps) ?? 0
            return TrainingVolumeReading(amount: raw)
        }
        let raw = unit.volume(weight: log.actualWeight, reps: log.actualReps)
        guard unit == .kilogram else { return TrainingVolumeReading(amount: raw) }
        if let reps = reviewedLandmineRepetitions(log) {
            return TrainingVolumeReading(amount: unit.volume(weight: log.actualWeight, reps: reps), needsReview: true)
        }
        let confirmedMachine = exerciseName.flatMap {
            ExerciseSelectionCatalog.historyVolumeGroup(for: log.exerciseID, rawName: $0, unit: unit)
        } != nil
        let knownBilateral = log.actualWeightSideRaw == MeasurementSide.bilateral.rawValue
            && log.actualRepsSideRaw == MeasurementSide.bilateral.rawValue
        return TrainingVolumeReading(amount: raw, needsReview: !confirmedMachine && !knownBilateral)
    }

    static func volumeReading(
        for logs: [SetLog],
        sessionExercises: [SessionExercise]? = nil,
        unit: ExerciseVolumeUnit = .kilogram
    ) -> TrainingVolumeReading {
        let snapshots = sessionExercises.map {
            Dictionary($0.filter { $0.volumeUnit == unit }.map { ($0.id, ($0.exerciseName, $0.bodyWeightKgSnapshot)) },
                       uniquingKeysWith: { first, _ in first })
        }
        return logs.reduce(into: TrainingVolumeReading()) { total, log in
            guard log.isCompleted, !log.isWarmup else { return }
            let info = snapshots?[log.sessionExerciseID]
            guard snapshots == nil || info != nil else { return }
            total.add(setVolume(for: log, unit: unit, exerciseName: info?.0, bodyWeightKg: info?.1))
        }
    }

    static func volumeSummary(
        sessionExercises: [SessionExercise],
        setLogs: [SetLog]
    ) -> [ExerciseVolumeUnit: Double] {
        let snapshotsByID = Dictionary(sessionExercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return setLogs
            .filter { $0.isCompleted && !$0.isWarmup }
            .reduce(into: [:]) { result, log in
                guard let snapshot = snapshotsByID[log.sessionExerciseID] else { return }
                let weight = snapshot.volumeUnit == .bodyweight
                    ? (snapshot.bodyWeightKgSnapshot ?? (log.actualWeight > 0 ? log.actualWeight : nil))
                    : log.actualWeight
                guard let volume = snapshot.volumeUnit.volume(weight: weight, reps: log.actualReps) else { return }
                result[snapshot.volumeUnit, default: 0] += snapshot.volumeUnit == .kilogram
                    ? setVolume(for: log, unit: .kilogram, exerciseName: snapshot.exerciseName).amount
                    : volume
            }
    }

    static func volume(
        for logs: [SetLog],
        unit: ExerciseVolumeUnit = .kilogram
    ) -> Double {
        volumeReading(for: logs, unit: unit).amount
    }

    static func volume(
        for logs: [SetLog],
        sessionExercises: [SessionExercise],
        unit: ExerciseVolumeUnit = .kilogram
    ) -> Double {
        volumeReading(for: logs, sessionExercises: sessionExercises, unit: unit).amount
    }

    static func volumeTotals(
        for logs: [SetLog],
        sessionExercises: [SessionExercise]
    ) -> [ExerciseVolumeUnit: Double] {
        let snapshotsByID = Dictionary(sessionExercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var totals = Dictionary(uniqueKeysWithValues: ExerciseVolumeUnit.allCases.map { ($0, 0.0) })
        for log in logs where log.isCompleted && !log.isWarmup {
            guard let snapshot = snapshotsByID[log.sessionExerciseID] else { continue }
            totals[snapshot.volumeUnit, default: 0] += setVolume(
                for: log,
                unit: snapshot.volumeUnit,
                exerciseName: snapshot.exerciseName,
                bodyWeightKg: snapshot.bodyWeightKgSnapshot
            ).amount
        }
        return totals
    }

    static func estimatedOneRepMax(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps > 0 else { return 0 }
        if reps == 1 { return weight }
        return weight * (1 + Double(reps) / 30)
    }

    static func volumeTrends(
        calendar: Calendar = .current,
        sessions: [WorkoutSession],
        sessionExercises: [SessionExercise],
        exercises: [Exercise],
        setLogs: [SetLog]
    ) -> TrainingVolumeTrends {
        let completedSessions = sessions.filter { $0.status == .completed }
        var sessionByID: [UUID: WorkoutSession] = [:]
        for session in completedSessions where sessionByID[session.id] == nil {
            sessionByID[session.id] = session
        }

        var snapshotNameByID: [UUID: String] = [:]
        var snapshotRawNameByID: [UUID: String] = [:]
        var snapshotUnitByID: [UUID: ExerciseVolumeUnit] = [:]
        var snapshotBodyWeightByID: [UUID: Double] = [:]
        for snapshot in sessionExercises where snapshotNameByID[snapshot.id] == nil {
            let name = snapshot.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
            snapshotRawNameByID[snapshot.id] = snapshot.exerciseName
            if !name.isEmpty {
                snapshotNameByID[snapshot.id] = name
            }
            snapshotUnitByID[snapshot.id] = snapshot.volumeUnit
            if let bodyWeight = snapshot.bodyWeightKgSnapshot {
                snapshotBodyWeightByID[snapshot.id] = bodyWeight
            }
        }

        var exerciseNameByID: [UUID: String] = [:]
        var exerciseRawNameByID: [UUID: String] = [:]
        var exerciseUnitByID: [UUID: ExerciseVolumeUnit] = [:]
        var approvedCanonicalByExerciseID: [UUID: String] = [:]
        var approvedDisplayNameByExerciseID: [UUID: String] = [:]
        for exercise in exercises where exerciseNameByID[exercise.id] == nil {
            let name = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)
            exerciseRawNameByID[exercise.id] = exercise.name
            if !name.isEmpty {
                exerciseNameByID[exercise.id] = name
            }
            exerciseUnitByID[exercise.id] = exercise.volumeUnit
            if let canonicalID = exercise.approvedCanonicalID?.trimmingCharacters(in: .whitespacesAndNewlines),
               !canonicalID.isEmpty {
                approvedCanonicalByExerciseID[exercise.id] = canonicalID
                approvedDisplayNameByExerciseID[exercise.id] = exercise.approvedStandardNameZH
                    ?? exercise.name
            }
        }

        for (id, exercise) in ExerciseIdentityIndex.resolvedCatalog(exercises) where id != exercise.id {
            exerciseNameByID[id] = exerciseNameByID[exercise.id]
            exerciseRawNameByID[id] = exerciseRawNameByID[exercise.id]
            exerciseUnitByID[id] = exerciseUnitByID[exercise.id]
            approvedCanonicalByExerciseID[id] = exercise.approvedCanonicalID ?? "exercise:\(exercise.id.uuidString)"
            approvedDisplayNameByExerciseID[id] = exercise.approvedStandardNameZH ?? exercise.name
            if exercise.approvedCanonicalID == nil {
                approvedCanonicalByExerciseID[exercise.id] = "exercise:\(exercise.id.uuidString)"
                approvedDisplayNameByExerciseID[exercise.id] = exercise.name
            }
        }

        var overallByDay: [Date: TrainingVolumeAccumulator] = [:]
        var exerciseByDay: [String: [Date: TrainingVolumeAccumulator]] = [:]
        var displayNameByKey: [String: String] = [:]
        var reviewedLabelsByKey: [String: Set<String>] = [:]
        var unreviewedLabelKeys = Set<String>()
        var unitByKey: [String: ExerciseVolumeUnit] = [:]

        for log in setLogs where log.isCompleted && !log.isWarmup {
            guard let session = sessionByID[log.sessionID] else { continue }
            let day = calendar.startOfDay(for: session.startedAt)

            let unit = snapshotUnitByID[log.sessionExerciseID]
                ?? exerciseUnitByID[log.exerciseID]
                ?? .kilogram
            let rawName = snapshotRawNameByID[log.sessionExerciseID] ?? exerciseRawNameByID[log.exerciseID]
            let reading = setVolume(
                for: log,
                unit: unit,
                exerciseName: rawName,
                bodyWeightKg: snapshotBodyWeightByID[log.sessionExerciseID]
            )
            if unit == .kilogram {
                var overall = overallByDay[day] ?? TrainingVolumeAccumulator()
                overall.add(reading, sessionID: session.id)
                overallByDay[day] = overall
            }

            guard let exerciseName = snapshotNameByID[log.sessionExerciseID]
                    ?? exerciseNameByID[log.exerciseID] else {
                continue
            }
            let sourceName = rawName ?? exerciseName
            let historyGroup = ExerciseSelectionCatalog.historyVolumeGroup(for: log.exerciseID, rawName: sourceName, unit: unit)
            let approvedCanonical = approvedCanonicalByExerciseID[log.exerciseID]
            let nameKey = historyGroup.map { "confirmed-exercise:\($0.representativeID.uuidString)" }
                ?? approvedCanonical.map { "canonical:\($0)" }
                ?? exerciseHistoryKey(for: exerciseName)
            guard !nameKey.isEmpty else { continue }
            let key = "\(nameKey)|\(unit.rawValue)"
            let displayName = historyGroup?.title ?? approvedDisplayNameByExerciseID[log.exerciseID]
                ?? historicalDisplayName(for: exerciseName)
            displayNameByKey[key] = displayNameByKey[key] ?? displayName
            if historyGroup == nil && approvedCanonical == nil {
                let display = ExerciseDisplayNames.resolve(id: log.exerciseID, rawName: sourceName)
                if display.isReviewed { reviewedLabelsByKey[key, default: []].insert(display.title) }
                else { unreviewedLabelKeys.insert(key) }
            }
            unitByKey[key] = unit

            var dayBuckets = exerciseByDay[key] ?? [:]
            var exerciseAccumulator = dayBuckets[day] ?? TrainingVolumeAccumulator()
            exerciseAccumulator.add(reading, sessionID: session.id)
            dayBuckets[day] = exerciseAccumulator
            exerciseByDay[key] = dayBuckets
        }

        for (key, titles) in reviewedLabelsByKey where titles.count == 1 && !unreviewedLabelKeys.contains(key) {
            displayNameByKey[key] = titles.first
        }

        let exerciseTrends = exerciseByDay.compactMap { key, buckets -> ExerciseVolumeTrend? in
            guard let name = displayNameByKey[key], let unit = unitByKey[key] else { return nil }
            let points = volumeTrendPoints(from: buckets)
            return ExerciseVolumeTrend(
                key: key,
                name: name,
                unit: unit,
                points: points,
                totalVolume: points.reduce(0) { $0 + $1.volume },
                completedSets: points.reduce(0) { $0 + $1.completedSets },
                sessionCount: points.reduce(0) { $0 + $1.sessionCount }
            )
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        return TrainingVolumeTrends(
            overall: volumeTrendPoints(from: overallByDay),
            exercises: exerciseTrends
        )
    }

    static func recentOverallVolumePoints(
        through date: Date = .now,
        limit: Int = 6,
        calendar: Calendar = .current,
        sessions: [WorkoutSession],
        sessionExercises: [SessionExercise],
        exercises: [Exercise],
        setLogs: [SetLog]
    ) -> [TrainingVolumeTrendPoint] {
        guard limit > 0,
              let endOfDay = calendar.date(
                byAdding: .day,
                value: 1,
                to: calendar.startOfDay(for: date)
              ) else {
            return []
        }
        let points = volumeTrends(
            calendar: calendar,
            sessions: sessions,
            sessionExercises: sessionExercises,
            exercises: exercises,
            setLogs: setLogs
        ).overall.filter { $0.date < endOfDay }
        return Array(points.suffix(limit))
    }

    static func exerciseHistoryKey(for name: String) -> String {
        let normalized = name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "zh_Hans_CN")
            )
            .lowercased()
        return normalized == "严格深蹲" ? "深蹲" : normalized
    }

    private static func historicalDisplayName(for name: String) -> String {
        exerciseHistoryKey(for: name) == exerciseHistoryKey(for: "深蹲") ? "深蹲" : name
    }

    static func progression(
        completedReps: [Int],
        minimumReps: Int,
        maximumReps: Int,
        rirValues: [Int]
    ) -> ProgressionRecommendation {
        guard !completedReps.isEmpty else { return .maintain }

        if completedReps.contains(where: { $0 < minimumReps }) || rirValues.contains(0) {
            return .reduce
        }

        let allAtTop = completedReps.allSatisfy { $0 >= maximumReps }
        let effortControlled = rirValues.count == completedReps.count
            && rirValues.allSatisfy { $0 >= 2 }
        return allAtTop && effortControlled ? .increase(percent: 0.025) : .maintain
    }

    static func progressionAssessment(
        weights: [Double],
        completedReps: [Int],
        minimumReps: Int,
        maximumReps: Int,
        rirValues: [Int?],
        previousVolume: Double? = nil,
        goalMode: TrainingGoalMode
    ) -> ProgressionAssessment {
        let pairedCount = min(weights.count, completedReps.count)
        let currentVolume = (0..<pairedCount).reduce(0.0) {
            $0 + max(0, weights[$1]) * Double(max(0, completedReps[$1]))
        }
        let hasCompleteRIR = !completedReps.isEmpty
            && rirValues.count == completedReps.count
            && rirValues.allSatisfy { $0 != nil }
        let knownRIR = rirValues.compactMap { $0 }
        let missedMinimum = completedReps.contains { $0 < minimumReps }
        let reachedFailure = knownRIR.contains(0)

        let recommendation: ProgressionRecommendation
        if missedMinimum || reachedFailure {
            recommendation = .reduce
        } else if goalMode == .cuttingVolume {
            let meaningfulVolumeDrop = previousVolume.map {
                $0 > 0 && currentVolume < $0 * 0.9
            } ?? false
            let allAtTop = !completedReps.isEmpty
                && completedReps.allSatisfy { $0 >= maximumReps }
            let ampleReserve = hasCompleteRIR
                && knownRIR.allSatisfy { $0 >= 3 }
            let volumeMaintained = previousVolume.map {
                $0 <= 0 || currentVolume >= $0 * 0.98
            } ?? false

            if meaningfulVolumeDrop {
                recommendation = .reduce
            } else if allAtTop && ampleReserve && volumeMaintained {
                recommendation = .increase(percent: 0.025)
            } else {
                recommendation = .maintain
            }
        } else {
            recommendation = progression(
                completedReps: completedReps,
                minimumReps: minimumReps,
                maximumReps: maximumReps,
                rirValues: knownRIR
            )
        }

        let title: String
        let detail: String
        if completedReps.isEmpty {
            title = "建立训练量基线"
            detail = goalMode == .cuttingVolume
                ? "从 4 个工作组和适中重量开始，用实际完成的重量、次数和恢复建立基线。"
                : "先记录一次完成训练，用实际重量和次数建立基线。"
        } else if case .reduce = recommendation {
            title = recommendation.title(for: goalMode)
            detail = goalMode == .cuttingVolume
                ? "出现次数掉档、力竭或容量明显下降时，建议减轻约 5–10%，优先完成原定组数。"
                : "有组未达到最低次数或已经力竭，建议降低重量并恢复动作质量。"
        } else if !hasCompleteRIR {
            title = recommendation.title(for: goalMode)
            detail = "先沿用工作重量与组数。用下次的完成次数、动作质量和恢复回看是否适合调整。"
        } else {
            title = recommendation.title(for: goalMode)
            switch (goalMode, recommendation) {
            case (.cuttingVolume, .increase(let percent)):
                detail = "训练容量稳定，完成表现支持小幅调整，可微加重 \(formattedPercent(percent))%，但不要减少组数。"
            case (.cuttingVolume, .maintain):
                if let previousVolume, previousVolume > 0 {
                    let ratio = Int((currentVolume / previousVolume * 100).rounded())
                    detail = "本次容量约为上次的 \(ratio)%；继续保留组数和适中重量，以稳定输出为先。"
                } else {
                    detail = "先以本次组数和容量建立基线；减脂期不因单次完成次数达标就自动加重。"
                }
            case (.cuttingVolume, .reduce):
                detail = "建议减重并保留原定组数。"
            case (.balancedProgression, .increase(let percent)):
                detail = "完成组达到次数上限且负荷可控，可尝试增加约 \(formattedPercent(percent))% 重量。"
            case (.balancedProgression, .maintain):
                detail = "当前表现适合维持重量，先让各组稳定达到次数上限。"
            case (.balancedProgression, .reduce):
                detail = "建议降低重量并恢复动作质量。"
            }
        }

        return ProgressionAssessment(
            recommendation: recommendation,
            title: title,
            detail: detail,
            currentVolume: currentVolume,
            previousVolume: previousVolume,
            hasCompleteRIR: hasCompleteRIR
        )
    }

    private static func formattedPercent(_ ratio: Double) -> String {
        let value = (ratio * 1000).rounded() / 10
        if value.rounded() == value { return String(Int(value)) }
        return String(format: "%.1f", value)
    }

    static func workingWeight(weights: [Double], reps: [Int]) -> Double {
        let pairedCount = min(weights.count, reps.count)
        let totalReps = (0..<pairedCount).reduce(0) { $0 + max(0, reps[$1]) }
        guard totalReps > 0 else { return weights.last ?? 0 }
        let volume = (0..<pairedCount).reduce(0.0) {
            $0 + max(0, weights[$1]) * Double(max(0, reps[$1]))
        }
        return (volume / Double(totalReps) * 2).rounded() / 2
    }

    static func progressSummary(
        period: TrainingProgressPeriod,
        now: Date = .now,
        calendar sourceCalendar: Calendar = .current,
        schedules: [ScheduledWorkout],
        sessions: [WorkoutSession],
        sessionExercises: [SessionExercise] = [],
        setLogs: [SetLog]
    ) -> TrainingProgressSummary {
        var calendar = sourceCalendar
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4

        let interval = progressInterval(for: period, containing: now, calendar: calendar)
        let previousInterval = previousProgressInterval(
            for: period,
            currentInterval: interval,
            calendar: calendar
        )
        let elapsed = max(0, min(now, interval.end).timeIntervalSince(interval.start))
        let previousComparisonInterval = DateInterval(
            start: previousInterval.start,
            end: min(previousInterval.end, previousInterval.start.addingTimeInterval(elapsed))
        )
        func containsHalfOpen(_ date: Date, in range: DateInterval) -> Bool {
            date >= range.start && date < range.end
        }
        let completedSessions = sessions.filter {
            $0.status == .completed && containsHalfOpen($0.startedAt, in: interval)
        }
        let completedSessionIDs = Set(completedSessions.map(\.id))
        let workingLogs = setLogs.filter {
            $0.isCompleted && !$0.isWarmup && completedSessionIDs.contains($0.sessionID)
        }
        let superseded = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        let eligibleSchedules = schedules.filter {
            containsHalfOpen($0.plannedDate, in: interval)
                && $0.status != .skipped
                && !superseded.contains($0.id)
        }
        let targetWorkouts = eligibleSchedules.count

        let previousSessionIDs = Set(sessions.filter {
            $0.status == .completed && containsHalfOpen($0.startedAt, in: previousComparisonInterval)
        }.map(\.id))
        let previousLogs = setLogs.filter {
            $0.isCompleted && !$0.isWarmup && previousSessionIDs.contains($0.sessionID)
        }
        let snapshotNameByID: [UUID: String]? = sessionExercises.isEmpty
            ? nil
            : Dictionary(
                sessionExercises.filter { $0.volumeUnit == .kilogram }.map { ($0.id, $0.exerciseName) },
                uniquingKeysWith: { first, _ in first }
            )
        func kilogramReading(for logs: [SetLog]) -> TrainingVolumeReading {
            logs.reduce(into: TrainingVolumeReading()) { total, log in
                guard log.isCompleted, !log.isWarmup else { return }
                let name = snapshotNameByID?[log.sessionExerciseID]
                guard snapshotNameByID == nil || name != nil else { return }
                total.add(setVolume(for: log, unit: .kilogram, exerciseName: name))
            }
        }
        let previous = kilogramReading(for: previousLogs)
        let current = kilogramReading(for: workingLogs)
        let previousVolume = previous.amount
        let currentVolume = current.amount
        let volumeChangePercent = previousVolume > 0
            ? (currentVolume - previousVolume) / previousVolume * 100
            : nil

        let bucketStarts = progressBucketStarts(
            for: period,
            interval: interval,
            calendar: calendar
        )
        let buckets = bucketStarts.map { bucketStart in
            let bucketInterval = progressBucketInterval(
                startingAt: bucketStart,
                period: period,
                currentInterval: interval,
                calendar: calendar
            )
            let bucketSessions = completedSessions.filter { containsHalfOpen($0.startedAt, in: bucketInterval) }
            let bucketSessionIDs = Set(bucketSessions.map(\.id))
            let bucketLogs = workingLogs.filter { bucketSessionIDs.contains($0.sessionID) }

            return TrainingProgressBucket(
                startDate: bucketStart,
                label: progressBucketLabel(for: bucketStart, period: period, calendar: calendar),
                completedSessions: bucketSessions.count,
                workingSets: bucketLogs.count,
                volume: kilogramReading(for: bucketLogs).amount,
                activeMinutes: activeMinutes(for: bucketSessions)
            )
        }

        return TrainingProgressSummary(
            period: period,
            interval: interval,
            completedSessions: completedSessions.count,
            plannedWorkouts: eligibleSchedules.count,
            targetWorkouts: targetWorkouts,
            workingSets: workingLogs.count,
            volume: currentVolume,
            activeMinutes: activeMinutes(for: completedSessions),
            previousVolume: previousVolume,
            volumeChangePercent: volumeChangePercent,
            buckets: buckets,
            volumeNeedsReview: current.needsReview || previous.needsReview
        )
    }

    private static func progressInterval(
        for period: TrainingProgressPeriod,
        containing date: Date,
        calendar: Calendar
    ) -> DateInterval {
        let component: Calendar.Component = period == .week ? .weekOfYear : .month
        return calendar.dateInterval(of: component, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 86_400)
    }

    private static func previousProgressInterval(
        for period: TrainingProgressPeriod,
        currentInterval: DateInterval,
        calendar: Calendar
    ) -> DateInterval {
        let component: Calendar.Component = period == .week ? .weekOfYear : .month
        let previousDate = calendar.date(byAdding: component, value: -1, to: currentInterval.start)
            ?? currentInterval.start.addingTimeInterval(-currentInterval.duration)
        return progressInterval(for: period, containing: previousDate, calendar: calendar)
    }

    private static func progressBucketStarts(
        for period: TrainingProgressPeriod,
        interval: DateInterval,
        calendar: Calendar
    ) -> [Date] {
        switch period {
        case .week:
            return (0..<7).compactMap {
                calendar.date(byAdding: .day, value: $0, to: interval.start)
            }
        case .month:
            let firstWeekStart = calendar.dateInterval(of: .weekOfYear, for: interval.start)?.start
                ?? interval.start
            var starts: [Date] = []
            var cursor = firstWeekStart
            while cursor < interval.end {
                starts.append(cursor)
                guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: cursor),
                      next > cursor else { break }
                cursor = next
            }
            return starts
        }
    }

    private static func progressBucketInterval(
        startingAt bucketStart: Date,
        period: TrainingProgressPeriod,
        currentInterval: DateInterval,
        calendar: Calendar
    ) -> DateInterval {
        let component: Calendar.Component = period == .week ? .day : .weekOfYear
        let nextStart = calendar.date(byAdding: component, value: 1, to: bucketStart)
            ?? currentInterval.end
        let start = max(bucketStart, currentInterval.start)
        let end = min(nextStart, currentInterval.end)
        return DateInterval(start: start, end: max(start, end))
    }

    private static func progressBucketLabel(
        for date: Date,
        period: TrainingProgressPeriod,
        calendar: Calendar
    ) -> String {
        if period == .month {
            return "\(calendar.component(.month, from: date))/\(calendar.component(.day, from: date))"
        }

        switch calendar.component(.weekday, from: date) {
        case 1: return "日"
        case 2: return "一"
        case 3: return "二"
        case 4: return "三"
        case 5: return "四"
        case 6: return "五"
        default: return "六"
        }
    }

    private static func activeMinutes(for sessions: [WorkoutSession]) -> Int {
        sessions.reduce(0) { total, session in
            guard let completedAt = session.completedAt, completedAt >= session.startedAt else {
                return total
            }
            return total + max(1, Int(completedAt.timeIntervalSince(session.startedAt) / 60))
        }
    }

    private static func volumeTrendPoints(
        from buckets: [Date: TrainingVolumeAccumulator]
    ) -> [TrainingVolumeTrendPoint] {
        buckets.map { date, accumulator in
            TrainingVolumeTrendPoint(
                date: date,
                volume: accumulator.reading.amount,
                completedSets: accumulator.completedSets,
                sessionCount: accumulator.sessionIDs.count,
                volumeNeedsReview: accumulator.reading.needsReview
            )
        }
        .sorted { $0.date < $1.date }
    }
}
