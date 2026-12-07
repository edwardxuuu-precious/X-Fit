import Foundation

struct ProgressEvidence: Identifiable {
    let id: String
    let title: String
    let detail: String
    var sessionID: UUID? = nil
}

struct ProgressProjection {
    struct Day: Identifiable {
        let date: Date
        let entries: [ProgressEvidence]
        let completed: Int
        let planned: Int
        let inProgress: Int
        var id: Date { date }
    }
    struct WorkSet: Identifiable {
        let id: UUID
        let sessionID: UUID
        let exerciseID: UUID
        let name: String
        let date: Date
        let groups: Set<String>
        let evidence: ProgressEvidence
    }
    struct Duration: Identifiable {
        let id: String
        let rows: [ProgressEvidence]
        let seconds: Double?
        let missing: Int
    }
    struct Point: Identifiable {
        let id: UUID
        let date: Date
        let value: Double
        let evidence: ProgressEvidence
        var observedAt: Date? = nil
    }
    struct SessionSummary: Identifiable {
        let sessionID: UUID
        let date: Date
        let setCount: Int
        let topSetLabel: String
        let compactSetsLine: String
        var id: UUID { sessionID }
    }
    struct Performance: Identifiable {
        let id: UUID
        let name: String
        let basis: String
        let points: [Point]
        let unavailable: String?
        let evidence: [ProgressEvidence]
        var rawName: String = ""
        var artworkExerciseID: UUID? = nil
        var primaryMuscle: String = "其他"
        var muscleGroups: [String] = ["其他"]
        var latestDate: Date? = nil
        var recentSessions: [SessionSummary] = []
        var change: Double? { points.count > 1 ? points.last!.value - points.first!.value : nil }
    }
    struct WeightWindow {
        let start: Date
        let end: Date
        let points: [Point]
        var mean: Double? { points.isEmpty ? nil : points.map(\.value).reduce(0, +) / Double(points.count) }
    }
    let days: [Day]
    let plannedCount: Int
    let completedPlans: Int
    let completedCount: Int
    let unplannedCount: Int
    let workSets: [WorkSet]
    let durations: [Duration]
    let performances: [Performance]
    let weights: [Point]
    let latestWeight: Point?
    let bodyDays: [Date]
    let currentWeight: WeightWindow
    let previousWeight: WeightWindow
    let waist: [Point]
    let bodyFat: Point?
    var meanDifference: Double? {
        guard let current = currentWeight.mean, let previous = previousWeight.mean else { return nil }
        return current - previous
    }
    var muscleGroups: [String] {
        MuscleCoverageService.groups + Set(workSets.flatMap { $0.groups }).subtracting(MuscleCoverageService.groups).sorted()
    }

    @MainActor static func read(sessions: [WorkoutSession], snapshots: [SessionExercise], sets: [SetLog],
                               schedules: [ScheduledWorkout], rope: [JumpRopeEntry], measurements: [BodyMeasurement],
                               exercises: [Exercise] = [],
                               asOf: Date = .now, calendar input: Calendar = .current) -> Self {
        var calendar = input
        calendar.firstWeekday = 2
        let today = calendar.startOfDay(for: asOf)
        func shifted(_ date: Date, _ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: date)! }
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)!.start
        let weekEnd = shifted(weekStart, 7)
        let uniqueSessions = unique(sessions, id: \.id)
        let uniquePlans = unique(schedules, id: \.id)
        let uniqueRope = unique(rope, id: \.id)
        let uniqueSets = unique(sets, id: \.id)
        let resolvedCatalog = ExerciseIdentityIndex.resolvedCatalog(exercises)
        func canonicalExerciseID(_ id: UUID) -> UUID {
            resolvedCatalog[id]?.id ?? id
        }
        let snapshotByID = Dictionary(uniqueKeysWithValues: unique(snapshots, id: \.id).map { ($0.id, $0) })
        let planByID = Dictionary(uniqueKeysWithValues: uniquePlans.map { ($0.id, $0) })
        let supersededScheduleIDs = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: uniquePlans)
        var sessionDayByID: [UUID: Date] = [:]
        sessionDayByID.reserveCapacity(uniqueSessions.count)
        var sessionsByLocalDay: [String: [WorkoutSession]] = [:]
        var sessionLocalDayByID: [UUID: String] = [:]
        for session in uniqueSessions {
            let key = TrainingHistoryDate.localDay(session, schedule: session.scheduledWorkoutID.flatMap { planByID[$0] }, timeZone: calendar.timeZone)
            let resolvedDate = calendar.startOfDay(for: TrainingLocalDate.date(key, timeZone: calendar.timeZone) ?? session.plannedDate)
            sessionDayByID[session.id] = resolvedDate
            sessionLocalDayByID[session.id] = key
            sessionsByLocalDay[key, default: []].append(session)
        }
        func day(_ session: WorkoutSession) -> Date {
            sessionDayByID[session.id] ?? calendar.startOfDay(for: session.plannedDate)
        }
        let completed = uniqueSessions.filter { $0.status == .completed && day($0) <= today }
        let completedByID = Dictionary(uniqueKeysWithValues: completed.map { ($0.id, $0) })
        let cardioSnapshotIDs = Set(snapshotByID.values.filter {
            CardioWorkoutPresentation.symbol(name: $0.exerciseName, muscle: $0.muscleGroup,
                equipment: $0.equipmentSnapshot ?? "", unit: $0.volumeUnit) != nil
        }.map(\.id))
        let actualSets = uniqueSets.filter { log in
            guard log.isCompleted, !log.isWarmup, completedByID[log.sessionID] != nil,
                  let item = snapshotByID[log.sessionExerciseID] else { return false }
            return item.sessionID == log.sessionID && item.exerciseID == log.exerciseID
        }
        let actualSetsBySessionID = Dictionary(grouping: actualSets, by: \.sessionID)
        let snapshotsBySessionID = Dictionary(grouping: Array(snapshotByID.values), by: \.sessionID)
        var cardioSessionIDs = Set<UUID>()
        var strengthSessionIDs = Set<UUID>()
        for session in completed {
            if let sessionActuals = actualSetsBySessionID[session.id], !sessionActuals.isEmpty {
                if sessionActuals.contains(where: { cardioSnapshotIDs.contains($0.sessionExerciseID) }) {
                    cardioSessionIDs.insert(session.id)
                }
                if sessionActuals.contains(where: { !cardioSnapshotIDs.contains($0.sessionExerciseID) }) {
                    strengthSessionIDs.insert(session.id)
                }
            } else if let sessionSnapshots = snapshotsBySessionID[session.id] {
                if sessionSnapshots.contains(where: { cardioSnapshotIDs.contains($0.id) }) {
                    cardioSessionIDs.insert(session.id)
                }
                if sessionSnapshots.contains(where: { !cardioSnapshotIDs.contains($0.id) }) {
                    strengthSessionIDs.insert(session.id)
                }
            }
        }
        let mixedSessionIDs = cardioSessionIDs.intersection(strengthSessionIDs)
        let strengthSets = actualSets.filter { !cardioSnapshotIDs.contains($0.sessionExerciseID) }
        let strengthSetsByExerciseID = Dictionary(grouping: strengthSets) { canonicalExerciseID($0.exerciseID) }
        let actualCardioSetsBySessionID = Dictionary(
            grouping: actualSets.filter { cardioSnapshotIDs.contains($0.sessionExerciseID) },
            by: \.sessionID
        )
        var normalizedEquipmentBySnapshotID: [UUID: String] = [:]
        normalizedEquipmentBySnapshotID.reserveCapacity(snapshotByID.count)
        for (snapshotID, snapshot) in snapshotByID {
            if let stored = normalizedEquipment(snapshot.equipmentSnapshot) {
                normalizedEquipmentBySnapshotID[snapshotID] = stored
                continue
            }
            guard let scheduleID = completedByID[snapshot.sessionID]?.scheduledWorkoutID,
                  let schedule = planByID[scheduleID] else { continue }
            let raw = schedule.planSnapshot
                .first(where: { $0.exerciseID == snapshot.exerciseID && $0.volumeUnit == snapshot.volumeUnit })?
                .equipment
            if let normalized = normalizedEquipment(raw) {
                normalizedEquipmentBySnapshotID[snapshotID] = normalized
            }
        }
        func evidence(_ log: SetLog) -> ProgressEvidence {
            let item = snapshotByID[log.sessionExerciseID]!
            let date = day(completedByID[log.sessionID]!)
            let kind = log.reductionOrder.map { "递减子组 \($0)" } ?? "工作组 \(log.setNumber)"
            let amount: String
            if item.volumeUnit.recordsSingleAmount {
                amount = "\(log.actualReps) \(item.volumeUnit.symbol)"
            } else if item.volumeUnit == .bodyweight {
                amount = log.isActualWeightBlank || log.actualWeight <= 0
                    ? "自重 × \(log.actualReps)"
                    : "自重 \(TrainingFormatters.weight(log.actualWeight)) kg × \(log.actualReps)"
            } else {
                amount = "\(log.isActualWeightBlank ? "负重未知" : TrainingFormatters.weight(log.actualWeight) + " " + item.volumeUnit.symbol) × \(log.actualReps)"
            }
            return ProgressEvidence(id: log.id.uuidString, title: "\(date.formatted(date: .abbreviated, time: .omitted)) · \(item.displayName)",
                detail: "\(kind) · \(amount)\n组 ID \(log.id.uuidString)\n动作 ID \(log.exerciseID.uuidString)", sessionID: log.sessionID)
        }
        let workSets = strengthSets.filter { let date = day(completedByID[$0.sessionID]!); return date >= weekStart && date < weekEnd }.map { log in
            let item = snapshotByID[log.sessionExerciseID]!
            let mapped = MuscleCoverageService.groups(in: item.muscleGroup)
            let original = item.muscleGroup.trimmingCharacters(in: .whitespacesAndNewlines)
            return WorkSet(id: log.id, sessionID: log.sessionID, exerciseID: canonicalExerciseID(log.exerciseID), name: item.displayName,
                date: day(completedByID[log.sessionID]!), groups: mapped.isEmpty ? [original.isEmpty ? "未标注肌群" : original] : mapped, evidence: evidence(log))
        }
        let plansByLocalDay = Dictionary(grouping: uniquePlans) {
            TrainingScheduleDate.localDay($0, timeZone: calendar.timeZone)
        }
        let ropeByLocalDay = Dictionary(grouping: uniqueRope) { entry -> String in
            if let explicit = entry.trainingLocalDay { return explicit }
            if let id = entry.scheduledWorkoutID, let schedule = planByID[id] {
                return TrainingScheduleDate.localDay(schedule, timeZone: calendar.timeZone)
            }
            return TrainingLocalDate.key(entry.date, timeZone: calendar.timeZone)
        }
        var crossDayRepresentedScheduleIDs = Set<UUID>()
        for session in uniqueSessions where session.status != .discarded {
            if let scheduleID = session.scheduledWorkoutID, let schedule = planByID[scheduleID] {
                let scheduleDay = TrainingScheduleDate.localDay(schedule, timeZone: calendar.timeZone)
                if let actualDay = sessionLocalDayByID[session.id], actualDay != scheduleDay {
                    crossDayRepresentedScheduleIDs.insert(scheduleID)
                }
            }
        }
        for entry in uniqueRope {
            if let scheduleID = entry.scheduledWorkoutID, let schedule = planByID[scheduleID] {
                let scheduleDay = TrainingScheduleDate.localDay(schedule, timeZone: calendar.timeZone)
                let entryDay = entry.trainingLocalDay ?? TrainingLocalDate.key(entry.date, timeZone: calendar.timeZone)
                if entryDay != scheduleDay {
                    crossDayRepresentedScheduleIDs.insert(scheduleID)
                }
            }
        }
        let excludedScheduleIDs = supersededScheduleIDs.union(crossDayRepresentedScheduleIDs)
        let days = (0..<7).map { offset -> Day in
            let date = shifted(weekStart, offset)
            let localDay = TrainingLocalDate.key(date, timeZone: calendar.timeZone)
            let entries = TrainingLocalDayEntries(
                localDay: localDay,
                schedules: plansByLocalDay[localDay] ?? [],
                sessions: sessionsByLocalDay[localDay] ?? [],
                jumpRopeEntries: ropeByLocalDay[localDay] ?? [],
                excludedScheduleIDs: excludedScheduleIDs,
                timeZone: calendar.timeZone
            ).entries
            var done = 0, planned = 0, inProgress = 0
            let rows = entries.map { entry -> ProgressEvidence in
                switch entry {
                case let .session(row, _):
                    if row.status == .completed { done += 1 }
                    if row.status == .inProgress { inProgress += 1 }
                    return ProgressEvidence(id: entry.id, title: row.templateName,
                        detail: "\(row.status == .completed ? "已完成" : "进行中") · \(localDay)\n训练 ID \(row.id.uuidString)", sessionID: row.id)
                case let .jumpRope(row, _):
                    done += 1
                    return ProgressEvidence(id: entry.id, title: "跳绳", detail: "\(row.displaySummary)\n\(localDay)\n记录 ID \(row.id.uuidString)")
                case let .arrangement(row):
                    planned += 1
                    let state = row.status == .completed ? "安排标为完成，实际记录缺失" : (date > today ? "未来安排" : "待完成安排")
                    return ProgressEvidence(id: entry.id, title: row.templateName, detail: "\(state) · \(localDay)\n安排 ID \(row.id.uuidString)")
                }
            }
            return Day(date: date, entries: rows, completed: done, planned: planned, inProgress: inProgress)
        }
        let weeklySessions = completed.filter { day($0) >= weekStart && day($0) < weekEnd }
        let weeklyRope = uniqueRope.filter { entry in
            let key: String
            if let explicit = entry.trainingLocalDay { key = explicit }
            else if let id = entry.scheduledWorkoutID, let schedule = planByID[id] {
                key = TrainingScheduleDate.localDay(schedule, timeZone: calendar.timeZone)
            } else {
                key = TrainingLocalDate.key(entry.date, timeZone: calendar.timeZone)
            }
            guard let date = TrainingLocalDate.date(key, timeZone: calendar.timeZone) else { return false }
            return date >= weekStart && date < weekEnd && calendar.startOfDay(for: date) <= today
        }
        let weeklyPlans = uniquePlans.filter {
            let date = TrainingScheduleDate.displayDate($0, timeZone: calendar.timeZone)
            return date >= weekStart && date < weekEnd && $0.status != .skipped && !supersededScheduleIDs.contains($0.id)
        }
        let represented = Set(completed.compactMap(\.scheduledWorkoutID) + uniqueRope.compactMap(\.scheduledWorkoutID))
        let durationKinds = ["力量用时 · 含休息", "有氧实际时长", "跳绳有效时长", "跳绳含休息时长", "跳绳旧口径时长", "混合场次用时 · 含休息"]
        let durations = durationKinds.enumerated().map { index, label -> Duration in
            var values: [Double] = [], rows: [ProgressEvidence] = [], missing = 0
            if index < 2 || index == 5 {
                let eligible = weeklySessions.filter { session in
                    if index == 1 { return cardioSessionIDs.contains(session.id) }
                    if index == 5 { return mixedSessionIDs.contains(session.id) }
                    return strengthSessionIDs.contains(session.id) && !cardioSessionIDs.contains(session.id)
                }
                for session in eligible {
                    let seconds: Double?
                    if index != 1 {
                        let difference = session.completedAt.map { $0.timeIntervalSince(session.startedAt) }
                        seconds = difference.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
                    } else {
                        let total = (actualCardioSetsBySessionID[session.id] ?? [])
                            .reduce(0.0) { $0 + Double(max(0, $1.actualReps)) }
                        seconds = total > 0 ? total : nil
                    }
                    if let seconds { values.append(seconds) } else { missing += 1 }
                    rows.append(ProgressEvidence(id: session.id.uuidString, title: session.templateName,
                        detail: "\(day(session).formatted(date: .abbreviated, time: .omitted)) · \(seconds.map { durationLabel($0) } ?? "时长未记录")\n训练 ID \(session.id.uuidString)", sessionID: session.id))
                }
            } else {
                for entry in weeklyRope {
                    let raw = index == 2 ? entry.activeDurationSeconds : (index == 3 ? entry.elapsedDurationSeconds : entry.durationSeconds)
                    let seconds = raw.flatMap { $0 > 0 ? Double($0) : nil }
                    if let seconds { values.append(seconds) } else { missing += 1 }
                    rows.append(ProgressEvidence(id: entry.id.uuidString, title: "跳绳 · \(entry.date.formatted(date: .abbreviated, time: .omitted))",
                        detail: "\(seconds.map { durationLabel($0) } ?? "此口径未记录")\n记录 ID \(entry.id.uuidString)"))
                }
            }
            return Duration(id: label, rows: rows, seconds: values.isEmpty ? nil : values.reduce(0, +), missing: missing)
        }
        let performanceSnapshots = snapshotByID.values.filter { completedByID[$0.sessionID] != nil && !cardioSnapshotIDs.contains($0.id) }
        let performanceGroups = Dictionary(grouping: performanceSnapshots) { canonicalExerciseID($0.exerciseID) }
        let performances: [Performance] = performanceGroups.map { exerciseID, exerciseSnapshots -> Performance in
            let orderedSnapshots = exerciseSnapshots.sorted {
                let left = completedByID[$0.sessionID]!.startedAt, right = completedByID[$1.sessionID]!.startedAt
                if left != right { return left < right }
                if $0.sessionID != $1.sessionID { return $0.sessionID.uuidString < $1.sessionID.uuidString }
                return $0.order == $1.order ? $0.id.uuidString < $1.id.uuidString : $0.order < $1.order
            }
            let latestSessionID = orderedSnapshots.last!.sessionID
            let latestItem = orderedSnapshots.first { $0.sessionID == latestSessionID }!
            let ordered = (strengthSetsByExerciseID[exerciseID] ?? []).sorted {
                let left = completedByID[$0.sessionID]!.startedAt, right = completedByID[$1.sessionID]!.startedAt
                if left != right { return left < right }
                if $0.sessionID != $1.sessionID { return $0.sessionID.uuidString < $1.sessionID.uuidString }
                return $0.setNumber == $1.setNumber ? $0.id.uuidString < $1.id.uuidString : $0.setNumber < $1.setNumber
            }
            let latestSessionLogs = ordered.filter { $0.sessionID == latestSessionID && $0.reductionOrder == nil }
            let first = latestSessionLogs.first
            let item = first.flatMap { snapshotByID[$0.sessionExerciseID] } ?? latestItem
            let catalogExercise = resolvedCatalog[exerciseID]
            let displayName = catalogExercise?.displayName ?? item.displayName
            let rawName = catalogExercise?.name ?? item.exerciseName
            let artworkID = catalogExercise?.id ?? item.exerciseID
            let muscleSource: String = {
                if let catMuscle = catalogExercise?.muscleGroup.trimmingCharacters(in: .whitespacesAndNewlines),
                   !catMuscle.isEmpty {
                    return catMuscle
                }
                return item.muscleGroup
            }()
            let mappedSet = MuscleCoverageService.groups(in: muscleSource)
            let orderedMuscles = MuscleCoverageService.groups.filter { mappedSet.contains($0) }
            let resolvedMuscles = orderedMuscles.isEmpty ? ["其他"] : orderedMuscles
            let primaryMuscle = resolvedMuscles[0]
            let recentSessions = Self.buildSessionSummaries(
                orderedLogs: ordered,
                completedByID: completedByID,
                snapshotByID: snapshotByID,
                dayOf: day
            )
            let latestDate = recentSessions.last?.date ?? day(completedByID[latestSessionID]!)
            let reason = first.map { comparisonReason($0, snapshot: item, normalizedEquipment: normalizedEquipmentBySnapshotID[item.id]) } ?? "最新训练没有常规工作组"
            guard let first, reason == nil, let equipment = normalizedEquipmentBySnapshotID[item.id] else {
                var sources = first.map { [evidence($0)] } ?? ordered.filter { $0.sessionID == latestSessionID }.map { evidence($0) }
                if sources.isEmpty {
                    sources = [ProgressEvidence(id: latestItem.id.uuidString, title: displayName,
                        detail: "最新已完成场次没有实际常规工作组。\n动作快照 ID \(latestItem.id.uuidString)", sessionID: latestSessionID)]
                }
                return Performance(
                    id: exerciseID,
                    name: displayName,
                    basis: "第 1 常规工作组",
                    points: [],
                    unavailable: reason,
                    evidence: sources,
                    rawName: rawName,
                    artworkExerciseID: artworkID,
                    primaryMuscle: primaryMuscle,
                    muscleGroups: resolvedMuscles,
                    latestDate: latestDate,
                    recentSessions: recentSessions
                )
            }
            let points: [Point] = Dictionary(grouping: ordered.filter { $0.reductionOrder == nil }, by: \.sessionID).values.compactMap { rows -> Point? in
                guard let log = rows.first, let snapshot = snapshotByID[log.sessionExerciseID],
                      let snapshotEquipment = normalizedEquipmentBySnapshotID[snapshot.id],
                      comparisonReason(log, snapshot: snapshot, normalizedEquipment: snapshotEquipment) == nil,
                      snapshotEquipment == equipment,
                      snapshot.volumeUnit == item.volumeUnit, log.actualWeight == first.actualWeight,
                      log.actualWeightSideRaw == first.actualWeightSideRaw, log.actualRepsSideRaw == first.actualRepsSideRaw else { return nil }
                return Point(id: log.id, date: day(completedByID[log.sessionID]!), value: Double(log.actualReps), evidence: evidence(log), observedAt: completedByID[log.sessionID]!.startedAt)
            }.sorted {
                let left = $0.observedAt ?? $0.date, right = $1.observedAt ?? $1.date
                return left == right ? $0.id.uuidString < $1.id.uuidString : left < right
            }
            let weightSide = MeasurementSide(rawValue: first.actualWeightSideRaw!)!.title
            let repsSide = MeasurementSide(rawValue: first.actualRepsSideRaw!)!.title
            let loadLabel = item.volumeUnit == .bodyweight
                ? "自重 \(TrainingFormatters.weight(first.actualWeight)) kg"
                : "\(TrainingFormatters.weight(first.actualWeight)) \(item.volumeUnit.symbol)"
            let basis = loadLabel + " · " + equipment + " · 第 1 常规组\n重量" + weightSide + "／次数" + repsSide
            let sources: [ProgressEvidence] = points.map { $0.evidence }
            return Performance(
                id: exerciseID,
                name: displayName,
                basis: basis,
                points: points,
                unavailable: nil,
                evidence: sources,
                rawName: rawName,
                artworkExerciseID: artworkID,
                primaryMuscle: primaryMuscle,
                muscleGroups: resolvedMuscles,
                latestDate: latestDate,
                recentSessions: recentSessions
            )
        }.sorted { $0.name == $1.name ? $0.id.uuidString < $1.id.uuidString : $0.name < $1.name }
        let representatives = BodyMeasurementService.dailyRepresentativeWeights(from: measurements.filter { $0.date <= asOf }, calendar: calendar)
        let measurementByID = Dictionary(uniqueKeysWithValues: unique(measurements, id: \.id).map { ($0.id, $0) })
        let allWeights = representatives.map { value -> Point in
            let source = measurementByID[value.measurementID]!
            return Point(id: value.measurementID, date: value.date, value: value.weightKg,
                evidence: ProgressEvidence(id: value.measurementID.uuidString, title: "\(value.date.formatted(date: .abbreviated, time: .omitted)) · \(TrainingFormatters.weight(value.weightKg)) kg",
                    detail: "\(source.source == .manual ? "手工记录" : "健康数据") · \(source.date.formatted())\n记录 ID \(source.id.uuidString)"))
        }
        func window(_ start: Date) -> WeightWindow {
            let end = shifted(start, 7)
            return WeightWindow(start: start, end: end, points: allWeights.filter { $0.date >= start && $0.date < end })
        }
        func scalar(_ key: KeyPath<BodyMeasurement, Double?>, unit: String) -> [Point] {
            unique(measurements, id: \.id).filter { $0.date <= asOf }.compactMap { row in
                guard let value = row[keyPath: key], value.isFinite, value > 0 else { return nil }
                return Point(id: row.id, date: row.date, value: value,
                    evidence: ProgressEvidence(id: row.id.uuidString, title: "\(row.date.formatted(date: .abbreviated, time: .omitted)) · \(TrainingFormatters.weight(value)) \(unit)", detail: "实测记录 ID \(row.id.uuidString)"))
            }.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date }
        }
        return Self(days: days, plannedCount: weeklyPlans.count, completedPlans: weeklyPlans.filter { represented.contains($0.id) }.count,
            completedCount: weeklySessions.count + weeklyRope.count,
            unplannedCount: weeklySessions.filter { $0.scheduledWorkoutID == nil }.count + weeklyRope.filter { $0.scheduledWorkoutID == nil }.count,
            workSets: workSets, durations: durations, performances: performances,
            weights: allWeights.filter { $0.date >= shifted(today, -27) && $0.date <= today }, latestWeight: allWeights.last,
            bodyDays: (0..<28).map { shifted(today, $0 - 27) }, currentWeight: window(shifted(today, -6)),
            previousWeight: window(shifted(today, -13)), waist: Array(scalar(\.waistCm, unit: "cm").suffix(2)),
            bodyFat: scalar(\.bodyFatPercent, unit: "%").last)
    }

    private static func unique<T>(_ rows: [T], id: KeyPath<T, UUID>) -> [T] {
        var seen = Set<UUID>()
        return rows.filter { seen.insert($0[keyPath: id]).inserted }
    }
    private static func normalizedEquipment(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !["", "器械", "机器", "其他", "未知", "未记录", "unknown", "not recorded", "n/a"].contains(value) else { return nil }
        return value
    }
    private static func comparisonReason(_ log: SetLog, snapshot: SessionExercise, normalizedEquipment: String?) -> String? {
        guard normalizedEquipment != nil else { return "最新记录的器械未知" }
        guard let weight = log.actualWeightSideRaw.flatMap(MeasurementSide.init(rawValue:)), weight != .unknown,
              let reps = log.actualRepsSideRaw.flatMap(MeasurementSide.init(rawValue:)), reps != .unknown else { return "最新记录的实际侧别未知" }
        guard snapshot.volumeUnit == .kilogram || snapshot.volumeUnit == .bodyweight else { return "此计量单位暂不提供同负重次数曲线" }
        guard snapshot.volumeUnit != .bodyweight || log.actualWeight > 0 else { return "最新自重记录缺少明确实际体重" }
        guard !log.isActualWeightBlank, log.actualWeight.isFinite, log.actualWeight >= 0, log.actualReps > 0 else { return "最新记录缺少有效实际负重或次数" }
        return nil
    }
    private static func buildSessionSummaries(
        orderedLogs: [SetLog],
        completedByID: [UUID: WorkoutSession],
        snapshotByID: [UUID: SessionExercise],
        dayOf: (WorkoutSession) -> Date
    ) -> [SessionSummary] {
        let grouped = Dictionary(grouping: orderedLogs, by: \.sessionID)
        let sortedSessionIDs = grouped.keys.sorted { lhs, rhs in
            let lDate = completedByID[lhs]?.startedAt ?? .distantPast
            let rDate = completedByID[rhs]?.startedAt ?? .distantPast
            return lDate == rDate ? lhs.uuidString < rhs.uuidString : lDate < rDate
        }
        return sortedSessionIDs.compactMap { sessionID -> SessionSummary? in
            guard let session = completedByID[sessionID],
                  let logs = grouped[sessionID], !logs.isEmpty else { return nil }
            let sortedLogs = logs.sorted { lhs, rhs in
                if lhs.setNumber != rhs.setNumber { return lhs.setNumber < rhs.setNumber }
                let lr = lhs.reductionOrder ?? 0
                let rr = rhs.reductionOrder ?? 0
                return lr == rr ? lhs.id.uuidString < rhs.id.uuidString : lr < rr
            }
            let unit = sortedLogs.first.flatMap { snapshotByID[$0.sessionExerciseID]?.volumeUnit } ?? .kilogram
            let topLabel: String
            let tokens: [String]
            if unit.recordsSingleAmount {
                let top = sortedLogs.max { $0.actualReps < $1.actualReps } ?? sortedLogs[0]
                topLabel = "\(top.actualReps) \(unit.symbol)"
                tokens = sortedLogs.prefix(6).map { "\($0.actualReps)\(unit.symbol)" }
            } else if unit == .bodyweight {
                let top = sortedLogs.max {
                    let lw = $0.isActualWeightBlank ? 0 : $0.actualWeight
                    let rw = $1.isActualWeightBlank ? 0 : $1.actualWeight
                    return lw == rw ? $0.actualReps < $1.actualReps : lw < rw
                } ?? sortedLogs[0]
                if top.isActualWeightBlank || top.actualWeight <= 0 {
                    topLabel = "自重 × \(top.actualReps)"
                } else {
                    topLabel = "自重 \(TrainingFormatters.weight(top.actualWeight)) kg × \(top.actualReps)"
                }
                tokens = sortedLogs.prefix(6).map { log in
                    if log.isActualWeightBlank || log.actualWeight <= 0 {
                        return "自重×\(log.actualReps)"
                    }
                    return "\(TrainingFormatters.weight(log.actualWeight))×\(log.actualReps)"
                }
            } else {
                let weighted = sortedLogs.filter { !$0.isActualWeightBlank && $0.actualWeight.isFinite }
                let top = weighted.max {
                    $0.actualWeight == $1.actualWeight ? $0.actualReps < $1.actualReps : $0.actualWeight < $1.actualWeight
                } ?? sortedLogs[0]
                if top.isActualWeightBlank || !top.actualWeight.isFinite {
                    topLabel = "负重未知 × \(top.actualReps)"
                } else {
                    topLabel = "\(TrainingFormatters.weight(top.actualWeight)) \(unit.symbol) × \(top.actualReps)"
                }
                tokens = sortedLogs.prefix(6).map { log in
                    if log.isActualWeightBlank || !log.actualWeight.isFinite {
                        return "未知×\(log.actualReps)"
                    }
                    return "\(TrainingFormatters.weight(log.actualWeight))×\(log.actualReps)"
                }
            }
            let suffix = sortedLogs.count > 6 ? " …" : ""
            return SessionSummary(
                sessionID: sessionID,
                date: dayOf(session),
                setCount: sortedLogs.count,
                topSetLabel: topLabel,
                compactSetsLine: tokens.joined(separator: " · ") + suffix
            )
        }
    }

    static func durationLabel(_ seconds: Double) -> String {
        let value = Int(seconds)
        return value % 60 == 0 ? "\(value / 60) 分钟" : "\(value / 60) 分 \(value % 60) 秒"
    }
}
