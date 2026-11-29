import Foundation

enum CoachWeekFlow {
    case setup
    case preview(CoachWeekDraft)
    case finalReview(CoachWeekReview)
    case checkingOriginalRequest(CoachWeekOriginalRequest)
    case saved(CoachWeekConfirmation)

    var draft: CoachWeekDraft? {
        switch self {
        case .setup: return nil
        case .preview(let draft): return draft
        case .finalReview(let review): return review.draft
        case .checkingOriginalRequest(.available(let request, _)): return request.draft
        case .checkingOriginalRequest(.unreadable): return nil
        case .saved(let request): return request.draft
        }
    }

    var allowsEditing: Bool {
        switch self {
        case .setup, .preview, .finalReview: return true
        case .checkingOriginalRequest, .saved: return false
        }
    }

    mutating func showRevision(_ draft: CoachWeekDraft) {
        self = .preview(draft)
    }
}

struct CoachWeekScheduledOverview {
    let days: [String]
    let retainedCount: Int

    private enum Course: Hashable {
        case strength, jumpRope, otherCardio, unknown
    }

    private struct Frequency: Hashable {
        enum Cardio: Hashable {
            case total(Int)
            case separate(jumpRope: Int, other: Int)
        }

        let strength: Int
        let cardio: Cardio

        init(_ preference: TrainingPreferenceSnapshot) {
            strength = preference.strengthDaysPerWeek
            cardio = preference.totalCardioSessionsPerWeek.map(Cardio.total)
                ?? .separate(jumpRope: preference.jumpRopeSessionsPerWeek, other: preference.zone2SessionsPerWeek)
        }

        func isMet(strength: Int, jumpRope: Int, otherCardio: Int) -> Bool {
            guard strength >= self.strength else { return false }
            switch cardio {
            case .total(let total): return jumpRope + otherCardio >= total
            case .separate(let rope, let other): return jumpRope >= rope && otherCardio >= other
            }
        }
    }

    @MainActor
    init?(days: [String], preferences: [TrainingPreferenceSnapshot], schedules: [ScheduledWorkout],
          jumpRopeScheduleIDs: Set<UUID> = [], timeZone: TimeZone = .current) {
        let weekDays = Set(days)
        guard days.count == 7, weekDays.count == 7, preferences.count == 7,
              preferences.allSatisfy(\.isValid) else { return nil }
        let frequencies = Set(preferences.map(Frequency.init))
        guard frequencies.count == 1, let frequency = frequencies.first else { return nil }

        let superseded = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        let active = schedules.filter { schedule in
            let status = ScheduleStatus(rawValue: schedule.statusRaw)
            return (status == .planned || status == .inProgress || status == .completed)
                && !superseded.contains(schedule.id)
        }
        var counts: [Course: Int] = [:]
        for matches in Dictionary(grouping: active, by: \.id).values {
            guard let schedule = matches.first else { continue }
            let day = TrainingScheduleDate.localDay(schedule, timeZone: timeZone)
            guard weekDays.contains(day),
                  let course = Self.course(for: schedule, jumpRopeScheduleIDs: jumpRopeScheduleIDs),
                  matches.allSatisfy({
                      TrainingScheduleDate.localDay($0, timeZone: timeZone) == day
                          && Self.course(for: $0, jumpRopeScheduleIDs: jumpRopeScheduleIDs) == course
                  }) else { continue }
            counts[course, default: 0] += 1
        }
        guard frequency.isMet(strength: counts[.strength, default: 0], jumpRope: counts[.jumpRope, default: 0],
                              otherCardio: counts[.otherCardio, default: 0]) else { return nil }
        self.days = days
        self.retainedCount = counts.values.reduce(0, +)
    }

    private static func course(for schedule: ScheduledWorkout, jumpRopeScheduleIDs: Set<UUID>) -> Course? {
        guard !schedule.templateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if schedule.jumpRopePlanJSON != nil { return schedule.jumpRopePlan?.isValid == true ? .jumpRope : nil }
        if jumpRopeScheduleIDs.contains(schedule.id) { return .jumpRope }
        if CardioWorkoutPresentation.plan(schedule) != nil { return .otherCardio }
        let snapshot = schedule.planSnapshot
        guard schedule.planSnapshotJSON == nil || !snapshot.isEmpty else { return nil }
        let hasStrength = snapshot.contains { item in
            (item.volumeUnit == .kilogram || item.volumeUnit == .bodyweight)
                && !item.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && item.targetSets > 0
        }
        return hasStrength ? .strength : .unknown
    }
}

enum CoachWeekIssue: Equatable {
    case week(String)
    case day(localDay: String, title: String, message: String)

    @MainActor
    static func presented(in draft: CoachWeekDraft) -> [Self] {
        var weekly = draft.weeklyShortfall ?? ["整周目标验证信息缺失，请重新生成。"]
        let defaults: [CoachWeekGoal]
        if let zone = TimeZone(identifier: draft.input.timeZone),
           let start = TrainingLocalDate.date(draft.input.startDay, timeZone: zone) {
            defaults = CoachWeekService.defaultGoals(start: start, zone: zone, ruleMethod: draft.input.methodVersion)
        } else {
            defaults = []
        }
        let defaultStrengthByDay = Dictionary(uniqueKeysWithValues: defaults.filter { $0.kind == .strength }.map { ($0.localDay, $0.focus) })
        var dated: [Self] = []
        for day in draft.days {
            var blockers = day.kind == .missing && day.blockers.isEmpty ? ["当天安排待补"] : day.blockers.uniqued()
            guard !blockers.isEmpty else { continue }
            if day.kind == .preserved,
               let blockerIndex = blockers.firstIndex(of: CoachWeekService.unknownPreservedFocusIssue),
               let expected = defaultStrengthByDay[day.localDay],
               hasUniqueSavedStrength(on: day),
               let weeklyIndex = weekly.firstIndex(of: CoachWeekService.defaultFocusShortfall(expected, ruleMethod: draft.input.methodVersion)) {
                weekly.remove(at: weeklyIndex)
                blockers[blockerIndex] = "默认目标为\(expected)。这节课已保留，实际课型和目标覆盖待核对。"
            }
            dated.append(.day(localDay: day.localDay, title: day.title, message: blockers.joined(separator: "；")))
        }
        let issues = weekly.map(Self.week) + dated
        if issues.isEmpty && draft.days.count != 7 { return [.week("整周日期不完整，请重新生成。")] }
        return issues
    }

    @MainActor
    private static func hasUniqueSavedStrength(on day: CoachWeekDay) -> Bool {
        let activeSchedules = day.existing.filter {
            $0.localDay == day.localDay && $0.source == "日程" && $0.knownCardio != true
                && CoachWeekService.isActive($0)
        }
        return activeSchedules.count == 1
            && activeSchedules[0].frozenExercises?.contains { !$0.roles.isEmpty } == true
    }
}

struct CoachWeekReview {
    let draft: CoachWeekDraft
    var reviewedAllDays = false
    var reviewedBodyReports = false

    func permitsSubmission(of draftID: UUID, needsBodyReview: Bool) -> Bool {
        draft.id == draftID && reviewedAllDays && (!needsBodyReview || reviewedBodyReports)
    }
}

enum CoachWeekOriginalRequest {
    case available(CoachWeekConfirmation, safelyAbsent: Bool)
    case unreadable(String)
}

struct CoachWeekDayPresentation {
    let day: CoachWeekDay

    var status: String {
        if day.kind == .preserved {
            return day.existing.map { Self.status($0.status) }.uniqued().joined(separator: "、")
        }
        if !day.blockers.isEmpty || day.kind == .missing { return "待处理" }
        return day.pastRestReview == nil ? "新草案" : "本人核对休息"
    }

    var symbol: String {
        switch day.kind {
        case .strength: return "dumbbell.fill"
        case .cardio: return "heart.fill"
        case .rest: return "leaf.fill"
        case .preserved: return "lock.fill"
        case .missing: return "exclamationmark.triangle.fill"
        }
    }

    var dose: String {
        if day.kind == .preserved {
            guard !day.existing.isEmpty else { return "原安排动作与组数待核" }
            return day.existing.map { existing in
                guard let frozen = existing.frozenExercises, !frozen.isEmpty else {
                    return "\(existing.source)动作与工作组待核"
                }
                return "\(existing.source) \(Self.dose(sets: frozen.map(\.plannedSets), movementCount: frozen.count))"
            }.joined(separator: "；")
        }
        if day.kind == .rest { return "恢复与休息" }
        if day.kind == .cardio {
            return [day.cardio == nil ? nil : "跳绳", day.zone2?.mode].compactMap { $0 }.joined(separator: " · ")
        }
        return Self.dose(sets: day.movements.map { $0.exercise.plannedSets }, movementCount: day.movements.count)
    }

    var time: String {
        guard let seconds = day.estimatedSeconds else { return "完整时间待核" }
        if day.kind == .rest && seconds == 0 { return "不安排训练" }
        return "完整预计 \(Int(ceil(Double(seconds) / 60))) 分钟"
    }

    static func dose(sets: [[WorkoutSetPlan]], movementCount: Int) -> String {
        let all = sets.flatMap { $0 }
        guard !all.isEmpty else { return "\(movementCount) 动作 · 组数待核" }
        let working = all.filter { $0.prescription?.isValid == true && ["重主项", "中等辅助", "轻负荷正式任务", "工作组"].contains($0.prescription?.label ?? "") }.count
        let technical = all.filter { $0.prescription?.isValid == true && $0.prescription?.label == "技术/速度" }.count
        let suffix = technical > 0 ? " · \(technical) 技术组另计" : ""
        let unknownMovements = max(0, movementCount - sets.count) + sets.filter(\.isEmpty).count
        if unknownMovements > 0 {
            return "\(movementCount) 动作 · 已知\(working)工作组 · \(unknownMovements)动作组数待核\(suffix)"
        }
        if working + technical == all.count {
            return "\(movementCount) 动作 · \(working) 工作组\(suffix)"
        }
        return "\(movementCount) 动作 · \(all.count) 计划组 · 工作组性质待核\(suffix)"
    }

    static func status(_ raw: String) -> String {
        switch raw {
        case "planned": return "已安排 · 保留"
        case "inProgress": return "进行中 · 保留"
        case "completed": return "已完成 · 保留"
        case "skipped": return "已跳过 · 保留"
        default: return "\(raw) · 保留"
        }
    }
}

private extension Array where Element == String {
    func uniqued() -> [String] {
        var seen = Set<String>()
        return filter { seen.insert($0).inserted }
    }
}

enum CoachWeekPendingRequestError: LocalizedError {
    case unavailableStorage, corruptEnvelope, differentRequest, unsafeRemoval

    var errorDescription: String? {
        switch self {
        case .unavailableStorage: return "本机请求存储不可用。为保留原确认结果，暂不能提交新请求。"
        case .corruptEnvelope: return "本机原请求文件损坏或版本无法读取。请保留文件并恢复核对，暂不能提交新请求。"
        case .differentRequest: return "本机仍有另一个待核对的原请求。请先核对该请求，不能覆盖或新建。"
        case .unsafeRemoval: return "原请求尚未满足安全取消条件，已保留原请求。"
        }
    }
}

@MainActor
struct CoachWeekPendingRequestStore {
    private struct Envelope: Codable {
        let schemaVersion: Int
        let request: CoachWeekConfirmation
    }

    private let directory: URL?

    init(directory: URL? = nil) {
        self.directory = directory
    }

    var fileURL: URL {
        get throws {
            if let directory { return directory.appendingPathComponent("original-request.json") }
            if CloudSyncRuntime.isUITesting || CloudSyncRuntime.usesPersistentUITestStore {
                guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
                    throw CoachWeekPendingRequestError.unavailableStorage
                }
                let scope = CloudSyncRuntime.usesPersistentUITestStore ? "Persistent" : "InMemory-\(ProcessInfo.processInfo.processIdentifier)"
                return support.appendingPathComponent("UITestCoachWeekRequests/\(scope)/original-request.json")
            }
            if CloudSyncRuntime.isTesting {
                return FileManager.default.temporaryDirectory.appendingPathComponent("XFitUnitTestCoachWeekRequests/\(ProcessInfo.processInfo.processIdentifier)/original-request.json")
            }
            guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ExerciseShareDraftStorage.appGroupIdentifier) else {
                throw CoachWeekPendingRequestError.unavailableStorage
            }
            return group.appendingPathComponent("Library/Application Support/CoachWeekRequests/original-request.json")
        }
    }

    func load() throws -> CoachWeekConfirmation? {
        let url = try fileURL
        let data: Data
        do { data = try Data(contentsOf: url) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
        do {
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            guard envelope.schemaVersion == 1 else { throw CoachWeekPendingRequestError.corruptEnvelope }
            return envelope.request
        } catch { throw CoachWeekPendingRequestError.corruptEnvelope }
    }

    func saveBeforeApplying(_ request: CoachWeekConfirmation) throws {
        if let existing = try load() {
            guard existing == request else { throw CoachWeekPendingRequestError.differentRequest }
            return
        }
        let url = try fileURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(Envelope(schemaVersion: 1, request: request))
        try data.write(to: url, options: .atomic)
        guard try load() == request else { throw CoachWeekPendingRequestError.corruptEnvelope }
    }

    func remove(_ request: CoachWeekConfirmation, after audit: CoachWeekRequestAudit,
                explicitCancellation: Bool = false, cloudDisabled: Bool) throws {
        guard audit == .committed || (audit == .safelyAbsent && explicitCancellation && cloudDisabled) else {
            throw CoachWeekPendingRequestError.unsafeRemoval
        }
        guard let stored = try load() else { return }
        guard stored == request else { throw CoachWeekPendingRequestError.differentRequest }
        try FileManager.default.removeItem(at: fileURL)
    }
}
