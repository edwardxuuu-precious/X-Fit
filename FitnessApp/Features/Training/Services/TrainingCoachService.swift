import Foundation
import SwiftData

@MainActor
enum TrainingCoachService {
    static let kinds: Set<String> = ["after", "morning", "draft", "confirmation", "receipt", "cancelled", "week_draft", "week_confirmation", "week_rope_adjustment", "week_rope_origin", "week_rope_schedule_adjustment", "week_rule_activation", "active_plan_remaining_edit"]

    static func encode<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ row: TrainingCoachRecord) throws -> T {
        try JSONDecoder().decode(type, from: Data(row.payloadJSON.utf8))
    }

    static func ordered(_ rows: [TrainingCoachRecord]) -> [TrainingCoachRecord] {
        rows.sorted {
            if $0.sequence != $1.sequence { return $0.sequence < $1.sequence }
            return $0.createdAt == $1.createdAt ? $0.id.uuidString < $1.id.uuidString : $0.createdAt < $1.createdAt
        }
    }

    static func records(sessionID: UUID, in context: ModelContext) throws -> [TrainingCoachRecord] {
        ordered(try context.fetch(FetchDescriptor<TrainingCoachRecord>()).filter { $0.sessionID == sessionID })
    }

    static func latestFeedback(_ stage: String, rows: [TrainingCoachRecord]) throws -> CoachFeedback {
        guard let row = rows.last(where: { $0.kind == stage }) else { return CoachFeedback(stage: stage) }
        return try decode(CoachFeedback.self, row)
    }

    static func latestDraft(rows: [TrainingCoachRecord]) throws -> CoachDraft? {
        try rows.last(where: { $0.kind == "draft" }).map { try decode(CoachDraft.self, $0) }
    }

    static func confirmations(rows: [TrainingCoachRecord]) throws -> [CoachConfirmation] {
        try rows.filter { $0.kind == "confirmation" }.map { try decode(CoachConfirmation.self, $0) }
    }

    static func isCancelled(_ confirmation: CoachConfirmation, rows: [TrainingCoachRecord]) -> Bool {
        rows.contains { $0.kind == "cancelled" && (try? decode(UUID.self, $0)) == confirmation.id }
    }

    static func cancelUnwritten(_ confirmation: CoachConfirmation, in context: ModelContext) throws {
        let verification = ModelContext(context.container)
        guard try ConfirmedDailyTrainingPlanService.readback(id: confirmation.preview.packet.id, in: verification) == nil else {
            throw TrainingCoachError.invalid("已经找到原安排，请核对保存结果，不能取消为未保存。")
        }
        let rows = try records(sessionID: confirmation.draft.sessionID, in: context)
        if !isCancelled(confirmation, rows: rows) {
            try append(confirmation.id, kind: "cancelled", sessionID: confirmation.draft.sessionID, in: context)
        }
    }

    static func hasReceipt(_ confirmation: CoachConfirmation, rows: [TrainingCoachRecord]) throws -> Bool {
        try rows.filter { $0.kind == "receipt" }.contains {
            let receipt = try decode(CoachSavedReceipt.self, $0)
            return receipt.confirmationID == confirmation.id && receipt.scheduleID == confirmation.preview.packet.id
                && receipt.packetSHA256 == confirmation.preview.packetSHA256
        }
    }

    static func append<T: Encodable>(_ value: T, kind: String, sessionID: UUID,
                                    id: UUID = UUID(), in context: ModelContext) throws {
        guard !context.hasChanges else { throw TrainingCoachError.invalid("请先保存当前编辑，再记录反馈或计划。") }
        let sequence = (try records(sessionID: sessionID, in: context).map(\.sequence).max() ?? 0) + 1
        let row = TrainingCoachRecord(id: id, sessionID: sessionID, kind: kind, payloadJSON: try encode(value), sequence: sequence)
        context.insert(row)
        do { try context.save() }
        catch { context.rollback(); throw error }
    }

    static func saveFeedback(_ feedback: CoachFeedback, sessionID: UUID, now: Date = .now,
                             in context: ModelContext) throws {
        guard ["after", "morning"].contains(feedback.stage),
              ["none", "yes", "unknown"].contains(feedback.pain),
              ["normal", "limited", "unknown"].contains(feedback.function),
              ["good", "ordinary", "poor", "unknown"].contains(feedback.recovery),
              feedback.lastRIR.values.allSatisfy({ (0...10).contains($0) }), feedback.note.count <= 4000 else {
            throw TrainingCoachError.invalid("反馈字段无效，请检查后保存。")
        }
        let source = try review(sessionID: sessionID, now: now, in: context)
        guard feedback.stage != "morning" || TrainingLocalDate.key(now) > source.localDay else {
            throw TrainingCoachError.invalid("次晨尚未到，先保留未知，明早再补恢复。")
        }
        let ids = Set(source.observations.map { $0.id.uuidString })
        guard Set(feedback.lastRIR.keys).isSubset(of: ids), Set(feedback.quality.keys).isSubset(of: ids),
              Set(feedback.loadConventions.keys).isSubset(of: ids), Set(feedback.repsSides.keys).isSubset(of: ids) else {
            throw TrainingCoachError.invalid("反馈对应的动作已变化，请重新打开复盘。")
        }
        if try latestFeedback(feedback.stage, rows: source.records) == feedback { return }
        try append(feedback, kind: feedback.stage, sessionID: sessionID, in: context)
    }

    static func isTechnical(_ item: SessionExercise) -> Bool {
        let text = item.exerciseName.lowercased()
        return text.contains("高翻") || text.contains("power clean") || text.contains("抓举")
            || item.plannedSets.contains { $0.prescription?.label.contains("技术") == true }
    }

    static func review(sessionID: UUID, preferenceDate: Date = .now, now: Date = .now,
                       in context: ModelContext) throws -> CoachReview {
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        guard let session = sessions.first(where: { $0.id == sessionID && $0.status == .completed }) else {
            throw TrainingCoachError.invalid("请先结束并保存这次训练，再查看复盘。")
        }
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>())
        let sets = try context.fetch(FetchDescriptor<SetLog>()).filter { $0.reductionOrder == nil }
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let identities = try ExerciseIdentityIndex(catalog)
        let schedule = schedules.first { $0.id == session.scheduledWorkoutID }
        let packet = schedule.flatMap { try? ConfirmedDailyTrainingPlanService.readback(id: $0.id, in: context)?.packet }
        let sourceDay = TrainingHistoryDate.localDay(session)
        let rows = try records(sessionID: sessionID, in: context)
        let after = try latestFeedback("after", rows: rows)
        let morning = try latestFeedback("morning", rows: rows)
        let preference = try TrainingPreferenceService.current(in: context, on: preferenceDate)
        var observations = snapshots.filter { $0.sessionID == sessionID }.sorted { $0.order < $1.order }.map { item in
            let frozen = schedule?.planSnapshot.first { $0.exerciseID == item.exerciseID }
            return CoachObservation(id: item.id, exerciseID: item.exerciseID, name: item.exerciseName,
                muscleGroup: item.muscleGroup, equipment: item.equipmentSnapshot ?? frozen?.equipment ?? "",
                unit: item.volumeUnit, notes: item.exerciseNotes, plannedSets: item.plannedSets,
                actual: sets.filter { $0.sessionExerciseID == item.id && $0.sessionID == sessionID && $0.exerciseID == item.exerciseID }
                    .sorted { $0.setNumber < $1.setNumber }.map {
                        CoachActualSet(id: $0.id, weight: $0.isActualWeightBlank ? nil : $0.actualWeight,
                            reps: $0.actualReps, rir: $0.rir, weightSide: $0.actualWeightSide,
                            repsSide: $0.actualRepsSide, completed: $0.isCompleted, warmup: $0.isWarmup,
                            isPRTest: $0.isPRTest)
                    }, loadGuidance: packet?.exercises.first { $0.catalogExerciseID == item.exerciseID }?.loadGuidance ?? "",
                isTechnical: isTechnical(item), performanceNotes: item.performanceNotes, feelingRaw: item.feelingRaw,
                historicalClassificationUnknown: session.importIdentifier.lowercased().contains("notes") || item.exerciseNotes.contains("Notes"))
        }
        let anchor = TrainingLocalDate.date(sourceDay, timeZone: .current) ?? session.plannedDate
        var existingRecovery: [String] = []
        let checkIns = try context.fetch(FetchDescriptor<DailyBodyCheckIn>()).filter { $0.date >= anchor && $0.date <= now }.sorted { $0.date < $1.date }
        for entry in checkIns.suffix(2) {
            existingRecovery.append("App体感 \(TrainingLocalDate.key(entry.date))：\(entry.discomfortNotes.isEmpty ? "已有体感与身体标记记录，不能直接换算为恢复正常" : entry.discomfortNotes)")
        }
        let sleepLogs = try context.fetch(FetchDescriptor<ProgramDailyLog>()).filter { $0.date >= anchor && $0.date <= now }.sorted { $0.date < $1.date }
        for entry in sleepLogs.suffix(2) {
            if let hours = entry.sleepHours { existingRecovery.append("App睡眠 \(TrainingLocalDate.key(entry.date))：\(hours.formatted())小时；时长不代替睡眠质量或功能反馈。") }
        }
        let allCoachRows = ordered(try context.fetch(FetchDescriptor<TrainingCoachRecord>()))
        let sessionByID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        let genericEquipment: Set<String> = ["器械", "机器", "其他", "未知", ""]
        for index in observations.indices {
            let current = observations[index]
            guard !genericEquipment.contains(current.equipment), let side = current.working.last,
                  side.weightSide != .unknown, side.repsSide != .unknown else { continue }
            let previous = snapshots.filter { item in
                guard identities.family(for: current.exerciseID).contains(item.exerciseID), item.sessionID != sessionID,
                      item.volumeUnit == current.unit, let prior = sessionByID[item.sessionID], prior.status == .completed,
                      TrainingHistoryDate.localDay(prior) < sourceDay, prior.plannedDate >= anchor.addingDays(-42) else { return false }
                let equipment = item.equipmentSnapshot ?? schedules.first(where: { $0.id == prior.scheduledWorkoutID })?.planSnapshot.first(where: { $0.exerciseID == item.exerciseID })?.equipment ?? ""
                return equipment == current.equipment
            }.sorted { (sessionByID[$0.sessionID]?.plannedDate ?? .distantPast) > (sessionByID[$1.sessionID]?.plannedDate ?? .distantPast) }
            observations[index].previous = try previous.prefix(3).compactMap { item in
                let priorSets = sets.filter { $0.sessionExerciseID == item.id && $0.sessionID == item.sessionID && $0.exerciseID == item.exerciseID && $0.isCompleted && !$0.isWarmup }.sorted { $0.setNumber < $1.setNumber }
                guard !priorSets.isEmpty, priorSets.allSatisfy({ !$0.isActualWeightBlank && $0.actualWeightSide == side.weightSide && $0.actualRepsSide == side.repsSide }) else { return nil }
                let feedback = try latestFeedback("after", rows: allCoachRows.filter { $0.sessionID == item.sessionID })
                return CoachHistoricalPerformance(id: item.sessionID, localDay: TrainingHistoryDate.localDay(sessionByID[item.sessionID]!),
                    plannedSets: item.plannedSets, actual: priorSets.map {
                        CoachActualSet(id: $0.id, weight: $0.actualWeight, reps: $0.actualReps, rir: $0.rir,
                            weightSide: $0.actualWeightSide, repsSide: $0.actualRepsSide, completed: true, warmup: false)
                    }, supplementaryLastRIR: feedback.lastRIR[item.id.uuidString])
            }
        }
        let recentSessions = sessions.filter {
            $0.status == .completed && TrainingHistoryDate.localDay($0) <= sourceDay
                && TrainingHistoryDate.localDay($0) >= TrainingLocalDate.key(anchor.addingDays(-6))
        }
        let recentIDs = Set(recentSessions.map(\.id))
        let recentSets = sets.filter { recentIDs.contains($0.sessionID) && $0.isCompleted && !$0.isWarmup }
        let rawCount = recentSets.count
        let ropes = try context.fetch(FetchDescriptor<JumpRopeEntry>()).filter {
            let day = $0.trainingLocalDay ?? TrainingLocalDate.key($0.date)
            return day >= TrainingLocalDate.key(anchor.addingDays(-6)) && day <= sourceDay
        }
        var coverage = ["训练日前7天：\(recentSessions.count)次力量记录，\(rawCount)条非热身完成记录；性质分别判断，不等同有效组。",
                        "同期跳绳：\(ropes.compactMap(\.count).reduce(0, +))次（仅合计有次数的记录；未记录项未知）。"]
        let groups = Dictionary(grouping: recentSets, by: { set in snapshots.first(where: { $0.id == set.sessionExerciseID })?.muscleGroup ?? "未注明肌群" })
        for group in groups.keys.sorted() { coverage.append("\(group.isEmpty ? "未注明肌群" : group)：\(groups[group]!.count)条非热身完成记录；不重复折算重叠肌群。") }
        let upcoming = schedules.filter {
            $0.status == .planned && $0.plannedDate >= now.startOfDay && $0.plannedDate < now.addingDays(2).startOfDay
        }.sorted { $0.plannedDate < $1.plannedDate }
        if !upcoming.isEmpty { coverage.append("未来约48小时已安排：" + upcoming.map { "\(TrainingScheduleDate.localDay($0)) \($0.templateName)" }.joined(separator: "；")) }
        // Include actual comparable history, current catalog and preference in the source guard.
        let relevantIDs = Set(observations.flatMap { identities.family(for: $0.exerciseID) })
        let historySessionIDs = Set(sessions.filter {
            $0.status == .completed && $0.plannedDate <= session.plannedDate && $0.plannedDate >= anchor.addingDays(-42)
        }.map(\.id))
        let historySnapshots = snapshots.filter { historySessionIDs.contains($0.sessionID) && relevantIDs.contains($0.exerciseID) }
        let historySnapshotIDs = Set(historySnapshots.map(\.id))
        var signature = [session.id.uuidString, session.statusRaw, session.notes, sourceDay,
                         try encode(observations), try encode(after), try encode(morning), preference?.snapshotJSON ?? "",
                         try encode(coverage), try encode(existingRecovery)]
        signature += historySnapshots.sorted { $0.id.uuidString < $1.id.uuidString }.map {
            "\($0.id)|\($0.equipmentSnapshot ?? "")|\($0.volumeUnitRaw ?? "")|\($0.plannedSetsJSON ?? "")|\($0.performanceNotes)"
        }
        signature += sets.filter { historySnapshotIDs.contains($0.sessionExerciseID) }.sorted { $0.id.uuidString < $1.id.uuidString }.map {
            "\($0.id)|\($0.isCompleted)|\($0.isWarmup)|\($0.actualWeight)|\($0.actualReps)|\($0.rir.map(String.init) ?? "?")|\($0.actualWeightSideRaw ?? "?")|\($0.actualRepsSideRaw ?? "?")|\($0.isActualWeightBlank)"
        }
        signature += catalog.filter { relevantIDs.contains($0.id) }.sorted { $0.id.uuidString < $1.id.uuidString }.map {
            "\($0.id)|\($0.name)|\($0.equipment)|\($0.volumeUnitRaw ?? "")|\($0.isArchived)"
                + ($0.retiredExerciseIDsJSON.map { "|" + $0 } ?? "")
        }
        return CoachReview(sessionID: sessionID, name: session.templateName, localDay: sourceDay,
            observations: observations, records: rows, after: after, morning: morning,
            preferenceCode: preference?.revisionCode ?? "", sourceFingerprint: try ConfirmedTrainingPlanService.digest(signature), coverage: coverage, existingRecovery: existingRecovery)
    }

    static func insight(for item: CoachObservation, after: CoachFeedback) -> String {
        if item.feelingRaw == WorkoutFeeling.painful.rawValue { return "已有不适反馈，先核实恢复与动作" }
        guard let last = item.working.last else { return "缺完成记录，先核漏记或省去原因" }
        if item.isTechnical {
            return after.quality[item.id.uuidString] == "stable" ? "维持低次技术组，快拉稳接" : "技术质量待补，暂不加重"
        }
        if item.feelingRaw == WorkoutFeeling.exhausted.rawValue || last.prTestRIR.map({ $0 < 2 }) == true {
            return "已有高疲劳记录，下次先校准负重和恢复"
        }
        guard let target = item.plannedSets.last else { return "以本次完成记录建立起点" }
        if item.working.count < item.plannedSets.count { return "部分组未记录完成，先核对删减原因" }
        if item.working.count == item.plannedSets.count && last.reps < (target.prescription?.repsLower ?? target.reps) {
            return "末组未达计划次数，先核动作质量和休息"
        }
        return "维持起点，验证全部工作组达标"
    }

    static func makeDraft(sessionID: UUID, date: Date? = nil, now: Date = .now,
                          in context: ModelContext) throws -> CoachDraft {
        let source = try review(sessionID: sessionID, preferenceDate: date ?? now, now: now, in: context)
        guard !source.preferenceCode.isEmpty else { throw TrainingCoachError.invalid("生效训练偏好缺失，先核对偏好，不能用旧版本猜补。") }
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let preference = try TrainingPreferenceService.current(in: context, on: date ?? now)?.snapshot
        if preference?.strengthSessionPolicy == .normalEightWithTargetCompound {
            return try makeCoach32Draft(source: source, date: date, now: now, in: context)
        }
        if preference?.strengthSessionPolicy == .normalSevenWithTargetCompound {
            return try makeTargetDraft(source: source, date: date, now: now, in: context)
        }
        let items = try planItems(source: source, catalog: catalog, preference: preference, date: date, now: now)
        guard !items.isEmpty else { throw TrainingCoachError.invalid("没有可编排动作；请使用当天菜单手动安排。") }
        let previous = try latestDraft(rows: source.records)
        var draft = CoachDraft(id: UUID(), sessionID: sessionID, revision: (previous?.revision ?? 0) + 1,
            sourceFingerprint: source.sourceFingerprint, preferenceCode: source.preferenceCode,
            localDay: date.map { TrainingLocalDate.key($0) }, title: source.name, items: items, coverage: source.coverage,
            method: "APP-COACH-2")
        let cancelledDrafts = Set(try confirmations(rows: source.records).filter { isCancelled($0, rows: source.records) }.map { $0.draft.id })
        if let previous, previous.sourceFingerprint == draft.sourceFingerprint, previous.localDay == draft.localDay, !cancelledDrafts.contains(previous.id) {
            return previous
        }
        draft.changeReason = "依据本次实际、已保存反馈与生效偏好形成；草案需完整确认。"
        try append(draft, kind: "draft", sessionID: sessionID, id: draft.id, in: context)
        return draft
    }

    private static func planItems(source: CoachReview, catalog: [Exercise], preference: TrainingPreferenceSnapshot?,
                                  date: Date?, now: Date, preserveGroupIdentity: Bool = false) throws -> [CoachPlanItem] {
        return try source.observations.map { observed in
            guard let exercise = ExerciseIdentityIndex.resolvedCatalog(catalog)[observed.exerciseID], !exercise.isArchived,
                  exercise.volumeUnit == observed.unit else { throw TrainingCoachError.invalid("动作已归档、缺失或单位变化：\(observed.name)") }
            let fullBody = preference?.strengthSessionPolicy == .normalSevenWithFullBody
                ? CoachWeekService.fullBodyPrescription(id: exercise.id, name: exercise.name,
                    equipment: exercise.equipment, unit: exercise.volumeUnit,
                    canonicalID: exercise.approvedCanonicalID) : nil
            let isTechnical = observed.isTechnical || fullBody != nil
            var plans = observed.plannedSets
            guard !plans.isEmpty else { throw TrainingCoachError.invalid("\(observed.name)缺少原始处方，请先手动安排并核对。") }
            let minimum = isTechnical ? plans.count : (plans.count >= 4 ? 4 : 3)
            while plans.count < minimum { var added = plans.last!; added.id = UUID(); plans.append(added) }
            let supplement = source.after.lastRIR[observed.id.uuidString]
            let last = observed.working.last
            let sameEquipment = !observed.equipment.isEmpty && observed.equipment == exercise.equipment
            let sourceDate = TrainingLocalDate.date(source.localDay, timeZone: .current) ?? .distantPast
            let recentSource = (date ?? now).timeIntervalSince(sourceDate) <= 42 * 86_400
            let convention = source.after.loadConventions[observed.id.uuidString] ?? observed.loadGuidance
            let unitVerified = observed.unit == .bodyweight || (!convention.isEmpty && convention != "unknown")
            var reason = "沿用原处方；\(observed.working.count)条完成记录。余力或可比性不足时不自动加重。"
            if isTechnical {
                reason = "技术动作单独计量，按速度和动作稳定性结束；保持原处方起点，不由高次数或其他动作推算重量。"
            }
            let machineDisplay = convention.contains("同机显示") || convention.contains("机器显示")
            let sourceCanCalibrate = observed.feelingRaw != WorkoutFeeling.painful.rawValue && !isTechnical
                && observed.unit == .kilogram && recentSource && sameEquipment && unitVerified
            let patternKeys = Set(plans.map { plan in
                "\(plan.weight)|\(plan.reps)|\(plan.prescription?.repsUpper ?? plan.reps)|\(plan.prescription?.rirLower ?? -1)|\(plan.prescription?.rirUpper ?? -1)|\(plan.weightSide.rawValue)|\(plan.repsSide.rawValue)"
            })
            let pattern = isTechnical ? SetPlanPattern.fixed : (preference?.defaultPattern(for: exercise) ?? .fixed)
            let uniform = !preserveGroupIdentity && pattern != .pyramidUp && patternKeys.count == 1 && !observed.working.dropLast().contains { ($0.rir ?? 10) <= 1 }
            var roleEvidence: [String] = []
            for index in plans.indices {
                plans[index].id = UUID()
                plans[index].actualDefaultPolicyRaw = WorkoutActualDefaultPolicy.blank.rawValue
                var target = plans[index].prescription ?? WorkoutSetPrescription(label: isTechnical ? "技术组" : "工作组",
                    repsLower: plans[index].reps, repsUpper: max(plans[index].reps, plans[index].reps + 2),
                    rirLower: isTechnical ? nil : 2, rirUpper: isTechnical ? nil : 3,
                    restLowerSeconds: isTechnical ? 120 : 90, restUpperSeconds: isTechnical ? 180 : 120,
                    effortCue: isTechnical ? "动作稳定、速度可控" : nil)
                if isTechnical {
                    if let fullBody {
                        target.label = "技术/速度"
                        target.repsLower = fullBody.reps; target.repsUpper = fullBody.reps
                        target.effortCue = fullBody.cue
                    } else if target.repsUpper > 5 {
                        target.repsLower = 3; target.repsUpper = 3
                    }
                    target.rirLower = nil; target.rirUpper = nil
                    if target.effortCue?.isEmpty != false { target.effortCue = "快拉稳接，降速或不稳即结束" }
                    target.restLowerSeconds = max(120, target.restLowerSeconds)
                    target.restUpperSeconds = max(180, target.restUpperSeconds)
                }
                // A later estimate describes only the last set. Distinct top/back-off roles keep their own evidence.
                let candidate = uniform ? last : (observed.working.count == observed.plannedSets.count && index < observed.working.count ? observed.working[index] : nil)
                let effort = candidate?.rir ?? (candidate?.id == last?.id ? supplement : nil)
                let reportedReps = source.after.repsSides[observed.id.uuidString] ?? .unknown
                let side = candidate?.repsSide == .unknown ? reportedReps : candidate?.repsSide ?? .unknown
                let eligible = sourceCanCalibrate && candidate?.weight != nil && side != .unknown
                    && (candidate?.weightSide != .unknown || machineDisplay)
                    && candidate?.weightSide == plans[index].weightSide && side == plans[index].repsSide
                if eligible, let weight = candidate?.weight, let reps = candidate?.reps, reps > 0, let effort {
                    if effort >= 2 {
                        plans[index].weight = weight
                        if reps < target.repsLower { target.repsLower = reps; target.repsUpper = max(reps, min(target.repsUpper, reps + 2)) }
                        let evidence = "\(uniform ? "末组" : "第\(index + 1)组")\(weight.formatted())×\(reps)，\(candidate?.rir != nil ? "App记录" : "本人随后估计")RIR约\(effort)"
                        roleEvidence.append(evidence)
                        reason = "同动作、同器械及记重口径；\(evidence)。作为下一次起点校准，不据此自动加重或判定全部组达标。"
                    } else if let lower = observed.working.compactMap(\.weight).filter({ $0 < weight }).max() {
                        plans[index].weight = min(plans[index].weight, lower)
                        roleEvidence.append("第\(index + 1)组接近力竭，参考已知较低档\(lower.formatted())校准")
                        reason = "已有组接近力竭；优先参考较低已记录档位并按目标余力校准，不追加容量。"
                    } else { reason = "已有组接近力竭但无已知邻近低档。原处方仅作参考，须在热身后选择实际可用较低档，不自动套百分比。" }
                }
                if (!recentSource && observed.unit == .kilogram) || !observed.unit.recordsNumericLoad { plans[index].weight = 0 }
                plans[index].prescription = target
                plans[index].reps = target.repsLower
            }
            if !uniform && !isTechnical {
                reason = "保留顶组、回退或递增的各自目标；缺余力的组保留原处方供校准，不用末组负重覆盖全部组。" + roleEvidence.joined(separator: "；")
            }
            if observed.feelingRaw == WorkoutFeeling.painful.rawValue {
                reason += " 上次动作已标记不适，负重仅作参考；先核实动作与热身反应，出现不适即省去受影响动作，不补课。"
            }
            if !recentSource { reason = "本次记录超出42天自动负荷窗口，组次仅作参考；工作重量留待热身及实机档位校准，不套用旧公斤数。" }
            if let previous = observed.previous.first, let peak = previous.actual.last {
                reason += " 可比历史\(previous.localDay)：末组\(peak.weight?.formatted() ?? "未知")×\(peak.reps)，\((peak.rir ?? previous.supplementaryLastRIR).map { "余力约\($0)" } ?? "余力未知")。"
            } else { reason += " 近42天未取得可直接比较的同器械、单位及侧别场次。" }
            if source.morning.sleep == "poor" { reason += " 训练后当晚睡眠较差，下次以热身状态和目标余力校准，不追加容量。" }
            if pattern == .pyramidUp {
                reason += " 新建默认递增金字塔；每组分别核对可比实际与余力，缺项保留原候选待校准，不按固定步长生成器械重量。"
            }
            let guidance = observed.unit == .bodyweight ? "自重" : (convention.isEmpty ? "待核对记重口径；不换算总重" : convention)
            let warmup = "先用空杆、自重或器械最低可用档试3–5次，再按实际档位递增至工作起点；热身另计，不为估余力做力竭测试。"
            let adjustment = isTechnical ? "降速、接杠失稳或不适时降低可用档位；仍不稳即停止。" : "首组达到目标余力即结束；不足次数下限或过早接近力竭时降低邻近档。明显不适、代偿或异常疲劳时停止受影响动作；本次不补组。"
            return CoachPlanItem(exercise: ConfirmedDailyPlanExercise(catalogExerciseID: exercise.id, catalogName: exercise.name,
                equipment: exercise.equipment, volumeUnit: observed.unit, displayName: observed.name,
                loadGuidance: guidance, notes: [reason, warmup, adjustment, observed.notes].joined(separator: "\n"), plannedSets: plans, planPattern: pattern),
                reason: reason, warmup: warmup, adjustment: adjustment, unitVerified: observed.unit == .bodyweight || (unitVerified && sameEquipment),
                technical: isTechnical, minimumSets: isTechnical ? 0 : minimum)
        }
    }

    private static func targetInput(date: Date, now: Date, ruleMethod: String = CoachWeekService.targetCompoundMethodVersion, usesPROnlyRIR: Bool = true, in context: ModelContext) throws -> CoachWeekInput {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current; calendar.firstWeekday = 2
        guard let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else {
            throw TrainingCoachError.invalid("无法确定目标自然周。")
        }
        let key = TrainingLocalDate.key(start)
        let rows = ordered(try context.fetch(FetchDescriptor<TrainingCoachRecord>())).filter { $0.kind == "week_confirmation" }
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        var verified: CoachWeekConfirmation?
        for row in rows {
            let confirmation = try decode(CoachWeekConfirmation.self, row)
            guard confirmation.draft.input.startDay == key else { continue }
            try CoachWeekService.validateConfirmation(confirmation, rowID: row.id, rootID: row.sessionID)
            let saved = try confirmation.members.allSatisfy { member in
                if let saved = try ConfirmedDailyTrainingPlanService.readback(id: member.packet.id, in: context) {
                    return saved.packetSHA256 == member.packetSHA256 && schedules.contains { $0.id == member.packet.id && $0.status != .skipped }
                }
                return false
            }
            if saved && !confirmation.members.isEmpty { verified = confirmation }
        }
        return try CoachWeekService.capture(start: start, exception: verified?.draft.input.exception,
            coreException: verified?.draft.input.coreException, now: now,
            retainedReviews: verified?.draft.input.retainedReviews,
            ruleMethod: ruleMethod, usesPROnlyRIR: usesPROnlyRIR, in: context)
    }

    private static func targetSource(sessionID: UUID, ruleMethod: String = CoachWeekService.targetCompoundMethodVersion, in context: ModelContext) throws -> CoachTargetSource? {
        guard let session = try context.fetch(FetchDescriptor<WorkoutSession>()).first(where: { $0.id == sessionID }),
              let scheduleID = session.scheduledWorkoutID,
              let schedule = try context.fetch(FetchDescriptor<ScheduledWorkout>()).first(where: { $0.id == scheduleID }),
              TrainingHistoryDate.localDay(session) == TrainingScheduleDate.localDay(schedule) else { return nil }
        return try CoachWeekService.confirmedTarget(scheduleID: scheduleID, ruleMethod: ruleMethod, in: context)
    }

    private static func makeCoach32Draft(source: CoachReview, date: Date?, now: Date, in context: ModelContext) throws -> CoachDraft {
        let targetDate = date ?? now
        let key = TrainingLocalDate.key(targetDate)
        let input = try targetInput(date: targetDate, now: now, ruleMethod: Coach32Planner.methodVersion, in: context)
        guard let provenance = try targetSource(sessionID: source.sessionID, ruleMethod: Coach32Planner.methodVersion, in: context) else {
            throw TrainingCoachError.invalid("目标来源待核：缺少准确关联且封印通过的确认课型；不能由可修改标题或动作数猜测。")
        }
        let proof = try ConfirmedDailyTrainingPlanService.sourceProof(id: provenance.scheduleID,in: context)
        let evidence = Coach32ReviewEvidence(source)
        let goal = CoachWeekGoal(localDay: key, kind: .strength, focus: provenance.focus, reason: "来自准确关联且摘要通过的原确认课型；实际剂量只作观察。")
        let surrounding = CoachWeekService.singleWeekDays(target: CoachWeekDay(localDay: key, kind: .missing, title: "目标日", focus: provenance.focus,
            movements: [], cardio: nil, estimatedSeconds: nil, rationale: [], blockers: [], existing: []), input: input)
        let generated = Coach32Planner.generate(Coach32Request(input: input, goal: goal, surroundingDays: surrounding, observation: evidence)).day
        let signature = try frozenTargetFingerprint(review: evidence, source: provenance, input: input, proof: proof)
        let previous = try latestDraft(rows: source.records)
        let cancelled = Set(try confirmations(rows: source.records).filter { isCancelled($0, rows: source.records) }.map { $0.draft.id })
        if let previous, previous.method == Coach32Planner.methodVersion, previous.sourceFingerprint == signature,
           previous.localDay == date.map({ TrainingLocalDate.key($0) }), !cancelled.contains(previous.id) { return previous }
        let draft = CoachDraft(id: UUID(), sessionID: source.sessionID, revision: (previous?.revision ?? 0) + 1,
            sourceFingerprint: signature, preferenceCode: source.preferenceCode, localDay: date.map { TrainingLocalDate.key($0) },
            title: generated.title, items: generated.movements.map { movement in
                CoachPlanItem(exercise: movement.exercise, reason: movement.reason,
                    warmup: "一般与专项热身另计；逐组校准，不为补量缩短休息。",
                    adjustment: "疼痛、功能受限或动作失稳时停止；单日减量须明确原因、日期和完整新版本。",
                    unitVerified: movement.exercise.volumeUnit == .bodyweight || !movement.evidence.isEmpty,
                    technical: movement.roles.contains("技术"), minimumSets: 4)
            }, coverage: source.coverage, method: Coach32Planner.methodVersion,
            changeReason: "按目标日TP10生成新的8动作32组；既有计划与实际保持。",
            targetContext: CoachTargetPlanContext(source: provenance, input: input, day: generated, coach32Source: proof), coach32Review: evidence)
        try append(draft, kind: "draft", sessionID: source.sessionID, id: draft.id, in: context)
        return draft
    }

    private static func frozenTargetFingerprint(review: Coach32ReviewEvidence, source: CoachTargetSource, input: CoachWeekInput, proof: Coach32SourceProof) throws -> String {
        try ConfirmedTrainingPlanService.digest([review.sourceFingerprint, Coach32Planner.methodVersion,
            try encode(Optional(source)), try CoachWeekService.fingerprint(input), try ConfirmedTrainingPlanService.digest(review), try ConfirmedTrainingPlanService.digest(proof)])
    }

    static func coach32Day(_ draft: CoachDraft) throws -> CoachWeekDay {
        guard let target = draft.targetContext else { throw TrainingCoachError.invalid("缺少方法16冻结目标。") }
        var day = target.day
        day.movements = draft.items.map { item in
            if var movement = target.day.movements.first(where: { $0.id == item.id }) {
                movement.exercise = item.exercise
                return movement
            }
            let catalog = target.input.catalog.first { $0.id == item.id }
            return CoachWeekMovement(exercise: item.exercise, roles: catalog?.roles ?? [], roleSource: catalog?.roleSource ?? "未知",
                reason: item.reason, evidence: [], unknowns: [],
                unilateral: catalog?.roles.contains { ["单侧", "单腿", "侧向单腿"].contains($0) } == true)
        }
        return day
    }

    static func validateStoredDraft(_ draft: CoachDraft, rowID: UUID, sessionID: UUID, confirmable: Bool = false) throws {
        guard draft.method == Coach32Planner.methodVersion else {
            guard draft.coach32Review == nil, draft.targetContext?.day.coach32 == nil, draft.targetContext?.coach32Source == nil,
                  draft.targetContext?.input.methodVersion != Coach32Planner.methodVersion else {
                throw TrainingCoachError.invalid("新单课合同不能伪装成旧方法恢复。")
            }
            return
        }
        guard draft.id == rowID, draft.sessionID == sessionID, draft.revision > 0,
              let target = draft.targetContext, let review = draft.coach32Review, let proof = target.coach32Source,
              review.sessionID == sessionID, target.input.methodVersion == Coach32Planner.methodVersion,
              target.input.preferences.allSatisfy({ $0.snapshot?.isValid != false }),
              target.source.packetSHA256.count == 64, target.source.packetSHA256.allSatisfy(\.isHexDigit),
              target.day.focus == target.source.focus,
              draft.preferenceCode == target.input.preferences.first(where: { $0.localDay == target.day.localDay })?.code,
              draft.localDay == nil || draft.localDay == target.day.localDay,
              draft.items.map(\.exercise) == target.day.movements.map(\.exercise),
              draft.sourceFingerprint == (try frozenTargetFingerprint(review: review, source: target.source, input: target.input, proof: proof)) else {
            throw TrainingCoachError.invalid("方法16草案的冻结来源、观察证据、日期或实际内容不一致。")
        }
        let original = try ConfirmedDailyTrainingPlanService.validateFrozenSource(proof)
        guard original.packet.id == target.source.scheduleID, original.packetSHA256 == target.source.packetSHA256,
              proof.schedule.localDay == review.localDay,
              try CoachWeekService.frozenTargetFocus(original.packet,ruleMethod: Coach32Planner.methodVersion) == target.source.focus else {
            throw TrainingCoachError.invalid("方法16原确认课型、封印或训练日期关联不一致。")
        }
        let assessed = Coach32Planner.assess(Coach32Request(input: target.input,
            goal: CoachWeekGoal(localDay: target.day.localDay, kind: .strength, focus: target.source.focus, reason: "冻结恢复核验"),
            observation: review), proposal: target.day)
        guard assessed.day == target.day else { throw TrainingCoachError.invalid("方法16草案的角色、时间或派生阻断已被修改。") }
        if confirmable {
            let days = CoachWeekService.revalidateWeek(CoachWeekService.singleWeekDays(target: target.day, input: target.input), input: target.input)
            guard draft.localDay != nil, assessed.issues.isEmpty, days.allSatisfy({ $0.blockers.isEmpty }),
                  CoachWeekService.weeklyShortfalls(days, input: target.input).isEmpty,
                  draft.items.allSatisfy(\.unitVerified) else { throw TrainingCoachError.invalid("方法16确认内容仍有处方、恢复、口径或周覆盖缺口。") }
        }
    }

    static func validateStoredConfirmation(_ confirmation: CoachConfirmation, rowID: UUID, sessionID: UUID) throws {
        guard confirmation.draft.method == Coach32Planner.methodVersion else {
            try validateStoredDraft(confirmation.draft,rowID: confirmation.draft.id,sessionID: sessionID)
            return
        }
        try validateStoredDraft(confirmation.draft, rowID: confirmation.draft.id, sessionID: sessionID, confirmable: true)
        let packet = confirmation.preview.packet
        guard confirmation.id == rowID, packet.id == confirmation.draft.id, packet.localDay == confirmation.draft.localDay,
              packet.title == confirmation.draft.title, packet.preferenceRevisionCode == confirmation.draft.preferenceCode,
              packet.timeZoneIdentifier == confirmation.draft.targetContext?.input.timeZone,
              packet.exercises == confirmation.draft.items.map(\.exercise),
              packet.sourceMarkdown == (try encode(confirmation.draft)),
              packet.sourceSHA256 == ConfirmedTrainingPlanService.digest(Data(packet.sourceMarkdown.utf8)),
              confirmation.preview.packetSHA256 == (try ConfirmedTrainingPlanService.digest(packet)),
              confirmation.preview.conflicts.isEmpty, confirmation.preview.newScheduleCount == 1 else {
            throw TrainingCoachError.invalid("方法16完整确认与来源或请求封印不一致。")
        }
    }

    private static func makeTargetDraft(source: CoachReview, date: Date?, now: Date, in context: ModelContext) throws -> CoachDraft {
        let targetDate = date ?? now
        let day = TrainingLocalDate.key(targetDate)
        let input = try targetInput(date: targetDate, now: now, in: context)
        let provenance = try targetSource(sessionID: source.sessionID, in: context)
        var items: [CoachPlanItem] = []
        var targetContext: CoachTargetPlanContext?
        if let provenance {
            let goal = CoachWeekGoal(localDay: day, kind: .strength, focus: provenance.focus, reason: "来自准确关联且摘要通过的原确认课型。")
            var generated = CoachWeekService.makeAlternatingStrength(day: day, goal: goal, input: input, priorDays: [])
            let catalog = try context.fetch(FetchDescriptor<Exercise>())
            let preference = try TrainingPreferenceService.current(in: context, on: targetDate)?.snapshot
            for index in generated.movements.indices {
                let movement = generated.movements[index]
                let observed = source.observations.first {
                    $0.exerciseID == movement.id && $0.name == movement.exercise.catalogName
                        && $0.equipment == movement.exercise.equipment && $0.unit == movement.exercise.volumeUnit
                }
                if var observed {
                    let original = observed.plannedSets
                    observed.plannedSets = movement.exercise.plannedSets
                    for setIndex in observed.plannedSets.indices where original.count == 4 {
                        observed.plannedSets[setIndex].weightSide = original[setIndex].weightSide
                        observed.plannedSets[setIndex].repsSide = original[setIndex].repsSide
                    }
                    let convention = source.after.loadConventions[observed.id.uuidString] ?? observed.loadGuidance
                    let unknownConvention = convention.isEmpty || ["unknown", "未知", "待核", "现场核对"].contains(where: convention.contains)
                    var calibrationSource = source
                    if unknownConvention { calibrationSource.after.loadConventions[observed.id.uuidString] = "unknown" }
                    calibrationSource.observations = [observed]
                    var calibrated = try planItems(source: calibrationSource, catalog: catalog, preference: preference, date: date, now: now, preserveGroupIdentity: true)[0]
                    for setIndex in calibrated.exercise.plannedSets.indices {
                        let calibratedSet = calibrated.exercise.plannedSets[setIndex]
                        calibrated.exercise.plannedSets[setIndex] = movement.exercise.plannedSets[setIndex]
                        let actual = observed.working.count == 4 ? observed.working[setIndex] : nil
                        let comparable = !unknownConvention && actual?.weightSide != .unknown
                            && actual?.repsSide != .unknown && actual?.weightSide == calibratedSet.weightSide
                            && actual?.repsSide == calibratedSet.repsSide
                            && (actual?.reps ?? 0) >= movement.exercise.plannedSets[setIndex].reps
                        calibrated.exercise.plannedSets[setIndex].weight = comparable ? calibratedSet.weight : 0
                        calibrated.exercise.plannedSets[setIndex].weightSide = calibratedSet.weightSide
                        calibrated.exercise.plannedSets[setIndex].repsSide = calibratedSet.repsSide
                    }
                    calibrated.exercise.notes = movement.exercise.notes + "\n" + calibrated.exercise.notes
                    calibrated.exercise.planPattern = movement.exercise.planPattern
                    calibrated.minimumSets = 4
                    calibrated.unitVerified = movement.exercise.volumeUnit == .bodyweight
                        || (!unknownConvention && observed.working.allSatisfy { $0.weightSide != .unknown && $0.repsSide != .unknown })
                    calibrated.reason += " 新课只使用同身份、器械、单位及独立侧别可比的逐组负荷；缺项保留待校准，不把实际加组写成新配额。"
                    generated.movements[index].exercise = calibrated.exercise
                    items.append(calibrated)
                } else {
                    items.append(CoachPlanItem(exercise: movement.exercise, reason: movement.reason,
                        warmup: "热身后逐组校准；不借用其他动作公斤数。", adjustment: "恢复或动作质量不满足时停止受影响动作。",
                        unitVerified: movement.exercise.volumeUnit == .bodyweight, technical: movement.roles.contains("技术"), minimumSets: 4))
                }
            }
            targetContext = CoachTargetPlanContext(source: provenance, input: input, day: generated)
        }
        let previous = try latestDraft(rows: source.records)
        let signature = try ConfirmedTrainingPlanService.digest([source.sourceFingerprint,
            CoachWeekService.targetCompoundMethodVersion, try encode(provenance), try CoachWeekService.fingerprint(input)])
        var draft = CoachDraft(id: UUID(), sessionID: source.sessionID, revision: (previous?.revision ?? 0) + 1,
            sourceFingerprint: signature, preferenceCode: source.preferenceCode,
            localDay: date.map { TrainingLocalDate.key($0) }, title: provenance.map { $0.focus + "力量" } ?? source.name,
            items: items, coverage: source.coverage, method: CoachWeekService.targetCompoundMethodVersion,
            changeReason: "按目标日偏好与原确认目标生成新四组处方，真实完成记录保持原样。", targetContext: targetContext)
        if provenance == nil { draft.coverage.append("目标来源待核：缺少准确关联且摘要通过的确认课型；复盘仍保留全部实际。") }
        let cancelled = Set(try confirmations(rows: source.records).filter { isCancelled($0, rows: source.records) }.map { $0.draft.id })
        if let previous, previous.method == draft.method, previous.sourceFingerprint == signature,
           previous.localDay == draft.localDay, !cancelled.contains(previous.id) { return previous }
        try append(draft, kind: "draft", sessionID: source.sessionID, id: draft.id, in: context)
        return draft
    }

    private static func targetFingerprint(source: CoachReview, date: Date, now: Date,
                                          ruleMethod: String = CoachWeekService.targetCompoundMethodVersion, usesPROnlyRIR: Bool = true, in context: ModelContext) throws -> String {
        if ruleMethod == Coach32Planner.methodVersion,
           let provenance = try targetSource(sessionID: source.sessionID, ruleMethod: ruleMethod, in: context) {
            return try frozenTargetFingerprint(review: Coach32ReviewEvidence(source), source: provenance,
                input: targetInput(date: date, now: now, ruleMethod: ruleMethod, usesPROnlyRIR: usesPROnlyRIR, in: context),
                proof: ConfirmedDailyTrainingPlanService.sourceProof(id: provenance.scheduleID,in: context))
        }
        return try ConfirmedTrainingPlanService.digest([source.sourceFingerprint, ruleMethod,
            try encode(targetSource(sessionID: source.sessionID, ruleMethod: ruleMethod, in: context)),
            try CoachWeekService.fingerprint(targetInput(date: date, now: now, ruleMethod: ruleMethod, usesPROnlyRIR: usesPROnlyRIR, in: context))])
    }

    private static func targetBlockingReasons(_ draft: CoachDraft, date: Date, now: Date,
                                              in context: ModelContext) throws -> [String] {
        guard let target = draft.targetContext,
              let source = try targetSource(sessionID: draft.sessionID, ruleMethod: draft.method, in: context), source == target.source else {
            return ["目标来源待核：缺少准确关联且摘要通过的原确认课型；不能按草案标题或动作数量猜测。"]
        }
        let input = try targetInput(date: date, now: now, ruleMethod: draft.method, usesPROnlyRIR: target.input.usesPROnlyRIR, in: context)
        var day = target.day
        day.localDay = TrainingLocalDate.key(date); day.focus = source.focus; day.kind = .strength
        day.blockers = []
        day.movements = draft.items.map { item in
            if var movement = target.day.movements.first(where: { $0.id == item.id }) {
                movement.exercise = item.exercise
                return movement
            }
            return CoachWeekMovement(exercise: item.exercise, roles: [], roleSource: "未核对", reason: "", evidence: [], unknowns: [], unilateral: false)
        }
        var issues = draft.method == Coach32Planner.methodVersion
            ? Coach32Planner.assess(Coach32Request(input: input, goal: CoachWeekGoal(localDay: day.localDay, kind: .strength, focus: source.focus, reason: "实时确认核验"), observation: draft.coach32Review), proposal: day).issues
            : CoachWeekService.revalidateStrength(day, input: input).blockers
        let days = CoachWeekService.revalidateWeek(CoachWeekService.singleWeekDays(target: day, input: input), input: input)
        issues += days.flatMap(\.blockers)
        issues += CoachWeekService.weeklyShortfalls(days, input: input)
        if input.existing.contains(where: { $0.localDay == day.localDay && ["planned", "inProgress", "completed"].contains($0.status) }) {
            issues.append("目标日已有安排或实际，先明确处理原安排；本次不自动替换。")
        }
        return Array(Set(issues)).sorted()
    }

    static func revise(_ proposed: CoachDraft, now: Date = .now, in context: ModelContext) throws -> CoachDraft {
        let source = try review(sessionID: proposed.sessionID,
            preferenceDate: proposed.localDay.flatMap { TrainingLocalDate.date($0, timeZone: .current) } ?? now, now: now, in: context)
        let proposedDate = proposed.localDay.flatMap { TrainingLocalDate.date($0, timeZone: .current) } ?? now
        let fingerprint = [CoachWeekService.targetCompoundMethodVersion, Coach32Planner.methodVersion].contains(proposed.method)
            ? try targetFingerprint(source: source, date: proposedDate, now: now, ruleMethod: proposed.method, usesPROnlyRIR: proposed.targetContext?.input.usesPROnlyRIR == true, in: context) : source.sourceFingerprint
        guard fingerprint == proposed.sourceFingerprint else { throw TrainingCoachError.invalid("实际、反馈、偏好或周上下文已变化，请根据新来源重新生成草案。") }
        let previous = try latestDraft(rows: source.records)
        var draft = proposed
        draft.id = UUID(); draft.revision = (previous?.revision ?? 0) + 1
        draft.changeReason = "本人在App修订完整草案；本次变化只属于新版本。"
        for index in draft.items.indices where draft.method != Coach32Planner.methodVersion && !draft.items[index].exceptionReason.isEmpty {
            let note = "本次减量说明：" + draft.items[index].exceptionReason
            if !draft.items[index].exercise.notes.contains(note) { draft.items[index].exercise.notes += "\n" + note }
        }
        if draft.method == Coach32Planner.methodVersion, let target = draft.targetContext {
            var day = try coach32Day(draft)
            let execution = Coach32Planner.recommendedExecution(day, input: target.input)
            day.coach32?.execution = execution
            day = Coach32Planner.assess(Coach32Request(input: target.input,
                goal: CoachWeekGoal(localDay: day.localDay, kind: .strength, focus: target.source.focus, reason: "本人编辑"), observation: draft.coach32Review), proposal: day).day
            draft.targetContext?.day = day
            try validateStoredDraft(draft, rowID: draft.id, sessionID: draft.sessionID)
        }
        try append(draft, kind: "draft", sessionID: draft.sessionID, id: draft.id, in: context)
        return draft
    }

    static func blockingReasons(_ draft: CoachDraft, now: Date = .now, in context: ModelContext) throws -> [String] {
        let date = draft.localDay.flatMap { TrainingLocalDate.date($0, timeZone: .current) }
        let fresh = try review(sessionID: draft.sessionID, preferenceDate: date ?? now, now: now, in: context)
        var issues: [String] = []
        if try latestDraft(rows: fresh.records) != draft { issues.append("草案已有新的版本，请审阅最新完整计划") }
        let policy = try TrainingPreferenceService.current(in: context, on: date ?? now)?.snapshot?.strengthSessionPolicy
        let targetPolicy = policy == .normalSevenWithTargetCompound || policy == .normalEightWithTargetCompound
        let selectedMethod = policy == .normalEightWithTargetCompound ? Coach32Planner.methodVersion : CoachWeekService.targetCompoundMethodVersion
        let fingerprint = [CoachWeekService.targetCompoundMethodVersion, Coach32Planner.methodVersion].contains(draft.method)
            ? try targetFingerprint(source: fresh, date: date ?? now, now: now, ruleMethod: draft.method, usesPROnlyRIR: draft.targetContext?.input.usesPROnlyRIR == true, in: context) : fresh.sourceFingerprint
        if fingerprint != draft.sourceFingerprint { issues.append("实际、反馈、动作、偏好或周上下文已变化，请生成并审阅新版本") }
        if targetPolicy {
            if draft.method != selectedMethod {
                issues.append("目标日已生效新复合规则，请按新方法重新编排。")
            } else {
                issues += try targetBlockingReasons(draft, date: date ?? now, now: now, in: context)
            }
        } else if [CoachWeekService.targetCompoundMethodVersion, Coach32Planner.methodVersion].contains(draft.method) {
            issues.append("新方法与目标日生效偏好不一致，请重新编排。")
        }
        if draft.method == Coach32Planner.methodVersion {
            do { try validateStoredDraft(draft, rowID: draft.id, sessionID: draft.sessionID) }
            catch { issues.append(error.localizedDescription) }
        }
        if !fresh.morning.supportsNormalDose { issues.append("次晨恢复未补足或需要核实，正常剂量暂缓确认") }
        if draft.method != Coach32Planner.methodVersion && draft.items.contains(where: { !$0.technical && $0.exercise.plannedSets.count < $0.minimumSets && $0.exceptionReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            issues.append("低于正常组数的动作需要明确减量原因")
        }
        if draft.items.contains(where: { !$0.unitVerified }) { issues.append("有动作的器械或记重口径待核对") }
        let currentIdentity = try ExerciseIdentityIndex(context.fetch(FetchDescriptor<Exercise>()))
        for item in draft.items where item.technical {
            if let observed = fresh.observations.first(where: { currentIdentity.byID[$0.exerciseID]?.id == item.id }),
               fresh.after.quality[observed.id.uuidString] != "stable" {
                issues.append("技术动作质量尚未确认稳定：\(item.exercise.displayName)")
            }
        }
        if let day = draft.localDay {
            if day <= fresh.localDay || day < TrainingLocalDate.key(now) { issues.append("请选择本次训练之后且未过去的日期") }
        } else { issues.append("请明确选择训练日期") }
        if draft.items.contains(where: { $0.exercise.plannedSets.isEmpty || $0.exercise.plannedSets.contains { $0.prescription?.isValid != true } }) {
            issues.append("组次、余力或休息范围不完整")
        }
        if let date,
           try TrainingPreferenceService.current(in: context, on: date)?.snapshot?.strengthSessionPolicy == .normalSevenWithFullBody {
            let catalog = try context.fetch(FetchDescriptor<Exercise>())
            let sourceIDs = Set(fresh.observations.map(\.exerciseID))
            let sourceHasCompound = fresh.observations.contains { observation in
                guard let exercise = ExerciseIdentityIndex.resolvedCatalog(catalog)[observation.exerciseID],
                      !exercise.isArchived, exercise.name == observation.name,
                      exercise.equipment == observation.equipment, exercise.volumeUnit == observation.unit else { return false }
                return CoachWeekService.isConfirmedFullBodyCompound(id: exercise.id, name: exercise.name,
                    equipment: exercise.equipment, unit: exercise.volumeUnit, canonicalID: exercise.approvedCanonicalID)
            }
            let ids = Set(draft.items.map(\.id))
            let hasCompound = draft.items.contains { item in
                guard let exercise = catalog.first(where: { $0.id == item.id }), !exercise.isArchived,
                      exercise.name == item.exercise.catalogName, exercise.equipment == item.exercise.equipment,
                      exercise.volumeUnit == item.exercise.volumeUnit else { return false }
                return CoachWeekService.isConfirmedFullBodyCompound(id: exercise.id, name: exercise.name,
                    equipment: exercise.equipment, unit: exercise.volumeUnit, canonicalID: exercise.approvedCanonicalID)
            }
            if fresh.observations.count != 7 || sourceIDs.count != 7
                || fresh.observations.contains(where: { $0.plannedSets.count != 4 }) || !sourceHasCompound
                || draft.items.count != 7 || ids.count != 7
                || draft.items.contains(where: { $0.exercise.plannedSets.count != 4 }) || !hasCompound {
                issues.append("当前生效偏好要求七个不同动作、每项四计划组且含经身份核对的全身复合动作；请到周教练按新偏好重编")
            }
            for item in draft.items {
                guard let exercise = catalog.first(where: { $0.id == item.id }), !exercise.isArchived,
                      exercise.name == item.exercise.catalogName,
                      exercise.equipment == item.exercise.equipment,
                      exercise.volumeUnit == item.exercise.volumeUnit else { continue }
                if let issue = CoachWeekService.fullBodyPrescriptionIssue(item.exercise,
                    canonicalID: exercise.approvedCanonicalID) {
                    issues.append(issue)
                }
            }
        }
        return issues
    }

    static func prepareConfirmation(_ draft: CoachDraft, now: Date = .now,
                                    in context: ModelContext) throws -> CoachConfirmation {
        let issues = try blockingReasons(draft, now: now, in: context)
        guard issues.isEmpty, let day = draft.localDay else { throw TrainingCoachError.invalid(issues.joined(separator: "；")) }
        let rows = try records(sessionID: draft.sessionID, in: context)
        // A draft has one stable request identity. Unknown saves must be reconciled first.
        if let existing = try confirmations(rows: rows).last(where: { $0.draft.id == draft.id }) { return existing }
        let pending = try confirmations(rows: rows).filter { try !hasReceipt($0, rows: rows) && !isCancelled($0, rows: rows) }
        guard pending.isEmpty else { throw TrainingCoachError.invalid("已有确认版本等待核对，先检查原请求的保存结果。") }
        let source = try encode(draft)
        let packet = ConfirmedDailyTrainingPlanPacket(version: 1, id: draft.id, localDay: day,
            timeZoneIdentifier: TimeZone.current.identifier, title: draft.title,
            preferenceRevisionCode: draft.preferenceCode, confirmedAt: Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down)),
            confirmationReference: "App完整计划确认 · \(draft.id) · V\(draft.revision)", sourceMarkdown: source,
            sourceSHA256: ConfirmedTrainingPlanService.digest(Data(source.utf8)),
            guidance: "热身另计；实际留空；按本版目标校准，不为补量缩短休息；疼痛或技术失稳时停止受影响动作。",
            exercises: draft.items.map(\.exercise))
        let preview = try ConfirmedDailyTrainingPlanService.preview(packet, in: context)
        guard preview.conflicts.isEmpty else { throw TrainingCoachError.invalid(preview.conflicts.joined(separator: "；")) }
        return CoachConfirmation(id: UUID(), draft: draft, preview: preview)
    }

    static func confirm(_ confirmation: CoachConfirmation, now: Date = .now, in context: ModelContext) throws -> CoachSavedReceipt {
        let rows = try records(sessionID: confirmation.draft.sessionID, in: context)
        if let receipt = try reconcile(confirmation, in: context) { return receipt }
        guard !isCancelled(confirmation, rows: rows) else { throw TrainingCoachError.invalid("该未保存请求已取消，请审阅新版本后重新确认。") }
        let issues = try blockingReasons(confirmation.draft, now: now, in: context)
        guard issues.isEmpty else { throw TrainingCoachError.invalid(issues.joined(separator: "；")) }
        if [CoachWeekService.targetCompoundMethodVersion, Coach32Planner.methodVersion].contains(confirmation.draft.method) {
            let packet = confirmation.preview.packet
            guard packet.id == confirmation.draft.id, packet.localDay == confirmation.draft.localDay,
                  packet.preferenceRevisionCode == confirmation.draft.preferenceCode,
                  packet.exercises == confirmation.draft.items.map(\.exercise),
                  packet.sourceMarkdown == (try encode(confirmation.draft)) else {
                throw TrainingCoachError.invalid("确认请求与已审阅目标处方不一致，请检查原请求。")
            }
        }
        try validateStoredConfirmation(confirmation, rowID: confirmation.id, sessionID: confirmation.draft.sessionID)
        if !rows.contains(where: { $0.id == confirmation.id && $0.kind == "confirmation" }) {
            try append(confirmation, kind: "confirmation", sessionID: confirmation.draft.sessionID, id: confirmation.id, in: context)
        }
        _ = try ConfirmedDailyTrainingPlanService.apply(expectedPreview: confirmation.preview, in: context)
        guard let receipt = try reconcile(confirmation, in: context) else {
            throw TrainingCoachError.invalid("已提交确认，但保存结果待核对；请检查同一请求，不重复创建。")
        }
        return receipt
    }

    static func reconcile(_ confirmation: CoachConfirmation, in context: ModelContext) throws -> CoachSavedReceipt? {
        // A fresh context must independently observe the committed schedule.
        let verification = ModelContext(context.container)
        guard let readback = try ConfirmedDailyTrainingPlanService.readback(id: confirmation.preview.packet.id, in: verification) else { return nil }
        guard readback.packetSHA256 == confirmation.preview.packetSHA256 else { throw TrainingCoachError.invalid("原请求内容不一致，停止重复保存。") }
        let receipt = CoachSavedReceipt(confirmationID: confirmation.id, scheduleID: readback.schedule.id, packetSHA256: readback.packetSHA256)
        let rows = try records(sessionID: confirmation.draft.sessionID, in: context)
        if try !hasReceipt(confirmation, rows: rows) {
            try append(receipt, kind: "receipt", sessionID: confirmation.draft.sessionID, in: context)
        }
        return receipt
    }
}
