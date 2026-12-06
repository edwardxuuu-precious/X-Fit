import SwiftUI
import SwiftData

/// Display-only formatting. Original names and prescription evidence stay untouched.
enum TrainingWorkoutPresentation {
    struct Upcoming: Equatable {
        let title: String
        let detail: String?
        let symbolName: String
    }

    static func upcoming(_ original: String) -> Upcoming {
        let parts = title(original).components(separatedBy: "·")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != "R1" && $0 != "R2" }
        let name = parts.first ?? original
        let details = parts.dropFirst().flatMap { part -> [String] in
            guard let duration = part.range(of: #"\d+\s*分钟$"#, options: .regularExpression) else { return [part] }
            let activity = String(part[..<duration.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let minutes = part[duration].replacingOccurrences(of: "分钟", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return [activity, "\(minutes) 分钟"].filter { !$0.isEmpty }
        }
        return Upcoming(title: name, detail: details.isEmpty ? nil : details.joined(separator: " · "),
            symbolName: symbol(for: name) ?? "dumbbell")
    }

    static func upcoming(_ schedule: ScheduledWorkout) -> Upcoming {
        let display = upcoming(schedule.templateName)
        guard symbol(for: display.title) == nil else { return display }
        let items = schedule.planSnapshot
        guard items.count == 1, let item = items.first,
              let symbol = symbol(for: item.exerciseName) ?? symbol(for: item.equipment) else { return display }
        return Upcoming(title: display.title, detail: display.detail, symbolName: symbol)
    }

    private static func symbol(for name: String) -> String? {
        let lowerBody = ["下肢", "腿", "臀", "深蹲", "硬拉"]
        let strength = ["力量", "上肢", "胸", "背", "肩", "手臂", "卧推", "划船", "下拉"]
        if lowerBody.contains(where: name.hasPrefix) {
            return "figure.strengthtraining.functional"
        }
        if strength.contains(where: name.hasPrefix) {
            return "dumbbell"
        }
        if name.contains("椭圆机") { return "figure.elliptical" }
        if name.contains("单车") || name.contains("骑行") { return "figure.indoor.cycle" }
        if name.contains("跳绳") { return "figure.jumprope" }
        if name.contains("跑步") { return "figure.run" }
        if name.contains("步行") || name.contains("快走") { return "figure.walk" }
        if lowerBody.contains(where: name.contains) { return "figure.strengthtraining.functional" }
        if strength.contains(where: name.contains) { return "dumbbell" }
        return nil
    }

    static func title(_ original: String) -> String {
        let parts = original.components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let result = parts.filter {
            let compact = $0.replacingOccurrences(of: " ", with: "")
            return compact.range(of: #"^(?:R\d+(?:建议预填)?|已确认P\d+|\d+组)$"#,
                                 options: .regularExpression) == nil
        }.joined(separator: " · ")
        return result.isEmpty ? original : result
    }

    /// Only explicit, exercise-local evidence is promoted out of the full notes.
    static func loadGuidance(in notes: String) -> String? {
        guard let first = notes.split(separator: "\n").first.map(String.init) else { return nil }
        guard !["热身", "准备", "依据"].contains(where: first.hasPrefix) else { return nil }
        let markers = ["片重", "杠铃片kg", "不含杆", "不含史密斯杆重", "双侧合计", "两侧合计",
                       "单侧kg", "每只哑铃kg", "每侧配重栈", "单个配重栈", "原机配重区",
                       "记重口径", "重量口径", "kg per side", "kg/side"]
        return markers.contains(where: first.lowercased().contains) ? first : nil
    }

    static func conditionNotice(in notes: String) -> String? {
        let condition = notes.split(separator: "\n").map(String.init).first {
            $0.hasPrefix("条件动作/试重：") || $0.hasPrefix("条件动作：")
        }
        guard let condition, condition.contains("恢复"),
              condition.contains("未知"), condition.contains("不适"),
              condition.contains("省去") || condition.contains("跳过") else { return nil }
        return "条件动作 · 恢复不明或不适时跳过"
    }

    static func compactTarget(_ prescription: WorkoutSetPrescription) -> String {
        prescription.repsLower == prescription.repsUpper
            ? "\(prescription.repsLower)次" : "\(prescription.repsLower)–\(prescription.repsUpper)次"
    }

    static func rest(_ prescription: WorkoutSetPrescription) -> String {
        let lower = prescription.restLowerSeconds, upper = prescription.restUpperSeconds
        return lower == upper ? "休息\(lower)秒" : "休息\(lower)–\(upper)秒"
    }

    static func target(_ prescription: WorkoutSetPrescription) -> String {
        var parts = [prescription.label,
            prescription.repsLower == prescription.repsUpper ? "\(prescription.repsLower)" : "\(prescription.repsLower)–\(prescription.repsUpper)"]
        let lower = prescription.restLowerSeconds, upper = prescription.restUpperSeconds
        parts.append(lower == upper ? "休息 \(lower) 秒" : "休息 \(lower)–\(upper) 秒")
        return parts.joined(separator: " · ")
    }

    static func planValue(_ plan: WorkoutSetPlan, unit: ExerciseVolumeUnit) -> String {
        if unit.recordsNumericLoad && plan.actualDefaultPolicy == .blank && plan.weight == 0 {
            return "待校准 × \(plan.reps)"
        }
        if unit.recordsNumericLoad { return "\(TrainingFormatters.weight(plan.weight)) × \(plan.reps)" }
        if unit == .bodyweight { return "自重 × \(plan.reps)" }
        return "\(plan.reps) \(unit.symbol)"
    }
}

enum TrainingScheduleDate {
    /// New rows carry their original civil day. Legacy rows retain the old display interpretation;
    /// their unknown source timezone is surfaced, never guessed or backfilled.
    static func localDay(_ schedule: ScheduledWorkout, timeZone: TimeZone = .current) -> String {
        if let day = schedule.plannedLocalDay, TrainingLocalDate.date(day, timeZone: timeZone) != nil { return day }
        return TrainingLocalDate.key(schedule.plannedDate, timeZone: timeZone)
    }

    static func displayDate(_ schedule: ScheduledWorkout, timeZone: TimeZone = .current) -> Date {
        TrainingLocalDate.date(localDay(schedule, timeZone: timeZone), timeZone: timeZone) ?? schedule.plannedDate
    }
}

enum TrainingHistoryDate {
    /// Date ownership is separate from the absolute start instant. Unknown old records keep
    /// their existing display fallback, rather than having a source timezone invented.
    static func knownLocalDay(_ session: WorkoutSession, schedule: ScheduledWorkout? = nil) -> String? {
        if let day = session.trainingLocalDay, TrainingLocalDate.date(day) != nil { return day }
        if let schedule, schedule.id == session.scheduledWorkoutID,
           let day = schedule.plannedLocalDay, TrainingLocalDate.date(day) != nil { return day }
        return nil
    }

    static func localDay(_ session: WorkoutSession, schedule: ScheduledWorkout? = nil,
                         timeZone: TimeZone = .current) -> String {
        knownLocalDay(session, schedule: schedule)
            ?? TrainingLocalDate.key(session.isStartTimeKnown ? session.startedAt : session.plannedDate, timeZone: timeZone)
    }

    /// Noon is only a date-label formatting value; never use it as the workout's clock time.
    static func displayDate(_ session: WorkoutSession, schedule: ScheduledWorkout? = nil,
                            timeZone: TimeZone = .current) -> Date {
        TrainingLocalDate.date(localDay(session, schedule: schedule, timeZone: timeZone), timeZone: timeZone)
            ?? session.plannedDate
    }

    static func capture(_ session: WorkoutSession, date: Date, schedule: ScheduledWorkout? = nil,
                        timeZone: TimeZone = .current) {
        if let schedule, schedule.id == session.scheduledWorkoutID,
           let day = schedule.plannedLocalDay, TrainingLocalDate.date(day) != nil {
            session.trainingLocalDay = day
            session.trainingTimeZoneIdentifier = schedule.plannedTimeZoneIdentifier
        } else {
            session.trainingLocalDay = TrainingLocalDate.key(date, timeZone: timeZone)
            session.trainingTimeZoneIdentifier = timeZone.identifier
        }
    }
}

enum TrainingJumpRopeDate {
    static func localDay(_ entry: JumpRopeEntry, schedules: [ScheduledWorkout], timeZone: TimeZone = .current) -> String {
        if let day = entry.trainingLocalDay { return day }
        if let id = entry.scheduledWorkoutID, let schedule = schedules.first(where: { $0.id == id }) {
            return TrainingScheduleDate.localDay(schedule, timeZone: timeZone)
        }
        return TrainingLocalDate.key(entry.date, timeZone: timeZone)
    }
}

extension TrainingDayFeedback {
    init(schedules: [ScheduledWorkout], sessions: [WorkoutSession] = [], progress: [UUID: TrainingWorkSetProgress] = [:]) {
        self.init(events: schedules.map { schedule in
            let session = sessions.filter { $0.scheduledWorkoutID == schedule.id && $0.status == .completed }
                .max { ($0.completedAt ?? $0.startedAt) < ($1.completedAt ?? $1.startedAt) }
            return Event(state: State(rawValue: schedule.status.rawValue) ?? .planned,
                workingSets: session.flatMap { progress[$0.id] })
        })
    }

    var color: Color {
        switch tone {
        case .none: return .clear
        case .amber: return Color(red: 0.60, green: 0.36, blue: 0.04)
        case .purple: return AppTheme.ink
        case .green: return Color(red: 0.14, green: 0.43, blue: 0.28)
        case .gray: return AppTheme.secondaryText
        }
    }
}

/// Read-only day facts. Schedule-row feedback retains its original, separate contract.
struct TrainingDaySummary {
    let recordedSessions: [WorkoutSession]
    let activeSessions: [WorkoutSession]
    let jumpRopeEntries: [JumpRopeEntry]
    let pendingScheduleCount: Int
    let feedback: TrainingDayFeedback

    var hasActualRecords: Bool { !recordedSessions.isEmpty || !jumpRopeEntries.isEmpty }
    var pendingPlansLabel: String? {
        guard pendingScheduleCount > 0, hasActualRecords || !activeSessions.isEmpty else { return nil }
        return "另有 \(pendingScheduleCount) 项安排待完成"
    }
    var accessibilityLabel: String {
        [feedback.label, pendingPlansLabel].compactMap { $0 }.joined(separator: "，")
    }

    init(localDay: String, schedules: [ScheduledWorkout], sessions: [WorkoutSession],
         progress: [UUID: TrainingWorkSetProgress] = [:], jumpRopeEntries: [JumpRopeEntry] = [],
         excludedScheduleIDs: Set<UUID> = [], timeZone: TimeZone = .current) {
        var scheduleIDs = Set<UUID>()
        let uniqueSchedules = schedules.filter { scheduleIDs.insert($0.id).inserted }
        let daySchedules = uniqueSchedules.filter {
            !excludedScheduleIDs.contains($0.id) && TrainingScheduleDate.localDay($0, timeZone: timeZone) == localDay
        }
        var sessionIDs = Set<UUID>()
        let daySessions = sessions.filter { session in
            guard session.status != .discarded, sessionIDs.insert(session.id).inserted else { return false }
            let linked = uniqueSchedules.first { $0.id == session.scheduledWorkoutID }
            return TrainingHistoryDate.localDay(session, schedule: linked, timeZone: timeZone) == localDay
        }.sorted { ($0.completedAt ?? $0.startedAt) > ($1.completedAt ?? $1.startedAt) }
        recordedSessions = daySessions.filter { $0.status == .completed }
        activeSessions = daySessions.filter { $0.status == .inProgress }
        var ropeIDs = Set<UUID>()
        self.jumpRopeEntries = jumpRopeEntries.filter {
            TrainingJumpRopeDate.localDay($0, schedules: uniqueSchedules, timeZone: timeZone) == localDay && ropeIDs.insert($0.id).inserted
        }.sorted { $0.date > $1.date }
        pendingScheduleCount = daySchedules.filter { $0.status == .planned }.count
        let actualEvents = recordedSessions.map {
            TrainingDayFeedback.Event(state: .completed, workingSets: progress[$0.id])
        } + self.jumpRopeEntries.map { _ in TrainingDayFeedback.Event(state: .completed) }
        if !activeSessions.isEmpty {
            feedback = TrainingDayFeedback(states: [.inProgress])
        } else if !actualEvents.isEmpty {
            feedback = TrainingDayFeedback(recordedEvents: actualEvents)
        } else {
            feedback = TrainingDayFeedback(schedules: daySchedules, sessions: sessions, progress: progress)
        }
    }
}

/// Classification only: a completed arrangement is not itself an actual record.
/// Keep legacy completed arrangements visible when their actual entity is unavailable.
struct TrainingScheduleDayContent {
    let arrangements: [ScheduledWorkout]
    let independentActiveSessions: [WorkoutSession]
    let recordedSessions: [WorkoutSession]
    let jumpRopeEntries: [JumpRopeEntry]

    var hasArrangements: Bool { !arrangements.isEmpty || !independentActiveSessions.isEmpty }
    var hasRecords: Bool { !recordedSessions.isEmpty || !jumpRopeEntries.isEmpty }

    init(localDay: String, schedules: [ScheduledWorkout], sessions: [WorkoutSession],
         jumpRopeEntries: [JumpRopeEntry], timeZone: TimeZone = .current) {
        let summary = TrainingDaySummary(localDay: localDay, schedules: schedules,
            sessions: sessions, jumpRopeEntries: jumpRopeEntries, timeZone: timeZone)
        let actualScheduleIDs = Set(sessions.filter { $0.status == .completed }.compactMap(\.scheduledWorkoutID)
            + jumpRopeEntries.compactMap(\.scheduledWorkoutID))
        var seen = Set<UUID>()
        arrangements = schedules.filter {
            seen.insert($0.id).inserted && TrainingScheduleDate.localDay($0, timeZone: timeZone) == localDay
                && ($0.status != .completed || !actualScheduleIDs.contains($0.id))
        }.sorted { $0.plannedDate == $1.plannedDate
            ? $0.id.uuidString < $1.id.uuidString : $0.plannedDate < $1.plannedDate }
        let arrangementIDs = Set(arrangements.map(\.id))
        independentActiveSessions = summary.activeSessions.filter {
            $0.scheduledWorkoutID.map { !arrangementIDs.contains($0) } ?? true
        }
        recordedSessions = summary.recordedSessions
        self.jumpRopeEntries = summary.jumpRopeEntries
    }
}

/// Natural-month navigation is local presentation state, independent of the home selected day.
enum TrainingScheduleMonth {
    static func key(_ date: Date, timeZone: TimeZone = .current) -> String {
        String(TrainingLocalDate.key(date, timeZone: timeZone).prefix(7))
    }

    static func days(_ month: String, timeZone: TimeZone = .current) -> [String] {
        guard month.count == 7, let first = TrainingLocalDate.date(month + "-01", timeZone: timeZone) else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let range = calendar.range(of: .day, in: .month, for: first) else { return [] }
        return range.map { String(format: "%@-%02d", month, $0) }
    }

    static func shifted(_ month: String, by offset: Int, timeZone: TimeZone = .current) -> String? {
        guard !days(month, timeZone: timeZone).isEmpty,
              let first = TrainingLocalDate.date(month + "-01", timeZone: timeZone) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(byAdding: .month, value: offset, to: first).map { key($0, timeZone: timeZone) }
    }
}

struct TrainingLocalDayEntries {
    let entries: [TrainingScheduleMonthContent.Entry]

    init(localDay: String, schedules: [ScheduledWorkout], sessions: [WorkoutSession],
         jumpRopeEntries: [JumpRopeEntry], excludedScheduleIDs: Set<UUID> = [], timeZone: TimeZone = .current) {
        var seenPlans = Set<UUID>(), seenSessions = Set<UUID>(), seenRope = Set<UUID>()
        let plans = schedules.filter { seenPlans.insert($0.id).inserted }
        let byID = Dictionary(uniqueKeysWithValues: plans.map { ($0.id, $0) })
        let actuals = sessions.filter { $0.status != .discarded && seenSessions.insert($0.id).inserted }
            .map { TrainingScheduleMonthContent.Entry.session($0, linkedSchedule: $0.scheduledWorkoutID.flatMap { byID[$0] }) }
            .filter { $0.localDay(timeZone: timeZone) == localDay }
        let rope = jumpRopeEntries.filter { seenRope.insert($0.id).inserted }
            .map { TrainingScheduleMonthContent.Entry.jumpRope($0, linkedSchedule: $0.scheduledWorkoutID.flatMap { byID[$0] }) }
            .filter { $0.localDay(timeZone: timeZone) == localDay }
        let represented = Set(actuals.compactMap { entry -> UUID? in
            if case let .session(row, _) = entry { return row.scheduledWorkoutID }; return nil
        } + rope.compactMap { entry -> UUID? in
            if case let .jumpRope(row, _) = entry { return row.scheduledWorkoutID }; return nil
        })
        let arrangements = plans.filter {
            TrainingScheduleDate.localDay($0, timeZone: timeZone) == localDay && !represented.contains($0.id)
                && !excludedScheduleIDs.contains($0.id) && $0.status != .skipped
        }.map { TrainingScheduleMonthContent.Entry.arrangement($0) }
        entries = (arrangements + actuals + rope).sorted { left, right in
            func isActive(_ entry: TrainingScheduleMonthContent.Entry) -> Bool {
                if case let .session(session, _) = entry { return session.status == .inProgress }
                return false
            }
            if isActive(left) != isActive(right) { return isActive(left) }
            return TrainingScheduleMonthContent.Entry.ordered(left, right)
        }
    }
}

/// Pure O(N) summary of the selected natural week's (Mon–Sun) scheduled/completed sessions
/// and consecutive completed training days anchored at today. Rest days are excluded from segments.
struct HomeWeeklyTrainingProgress: Equatable {
    let completedCount: Int
    let totalCount: Int
    let consecutiveDays: Int

    var remainingCount: Int { max(0, totalCount - completedCount) }
    var isVisible: Bool { totalCount > 0 }

    init(completedCount: Int, totalCount: Int, consecutiveDays: Int) {
        self.completedCount = max(0, completedCount)
        self.totalCount = max(self.completedCount, totalCount)
        self.consecutiveDays = max(0, consecutiveDays)
    }

    init(
        selectedLocalDay: String,
        todayLocalDay: String,
        schedules: [ScheduledWorkout],
        sessions: [WorkoutSession],
        jumpRopeEntries: [JumpRopeEntry] = [],
        watchRideDays: Set<String> = [],
        excludedScheduleIDs: Set<UUID> = [],
        timeZone: TimeZone = .current
    ) {
        let calendar = TrainingLocalDate.gregorianCalendar(for: timeZone)
        let weekDaySet: Set<String>
        if let anchor = TrainingLocalDate.date(selectedLocalDay, timeZone: timeZone) {
            let weekday = calendar.component(.weekday, from: anchor)
            let mondayOffset = -((weekday + 5) % 7)
            weekDaySet = Set((0..<7).compactMap { offset in
                calendar.date(byAdding: .day, value: mondayOffset + offset, to: anchor)
                    .map { TrainingLocalDate.key($0, timeZone: timeZone) }
            })
        } else {
            weekDaySet = []
        }

        var seenSchedules = Set<UUID>()
        var scheduleByID: [UUID: ScheduledWorkout] = [:]
        var uniqueSchedules: [ScheduledWorkout] = []
        uniqueSchedules.reserveCapacity(schedules.count)
        for schedule in schedules where seenSchedules.insert(schedule.id).inserted {
            scheduleByID[schedule.id] = schedule
            uniqueSchedules.append(schedule)
        }

        var completed = 0
        var total = 0
        var weekRepresentedScheduleIDs = Set<UUID>()
        var weekCompletedDays = Set<String>()
        var allCompletedDays = watchRideDays

        var seenSessions = Set<UUID>()
        for session in sessions where session.status != .discarded && seenSessions.insert(session.id).inserted {
            let linked = session.scheduledWorkoutID.flatMap { scheduleByID[$0] }
            let day = TrainingHistoryDate.localDay(session, schedule: linked, timeZone: timeZone)
            let isCompleted = session.status == .completed
            if isCompleted { allCompletedDays.insert(day) }
            if weekDaySet.contains(day) {
                total += 1
                if isCompleted {
                    completed += 1
                    weekCompletedDays.insert(day)
                }
                if let scheduleID = session.scheduledWorkoutID {
                    weekRepresentedScheduleIDs.insert(scheduleID)
                }
            }
        }

        var seenRope = Set<UUID>()
        for entry in jumpRopeEntries where seenRope.insert(entry.id).inserted {
            let day: String
            if let explicit = entry.trainingLocalDay {
                day = explicit
            } else if let id = entry.scheduledWorkoutID, let schedule = scheduleByID[id] {
                day = TrainingScheduleDate.localDay(schedule, timeZone: timeZone)
            } else {
                day = TrainingLocalDate.key(entry.date, timeZone: timeZone)
            }
            allCompletedDays.insert(day)
            if weekDaySet.contains(day) {
                total += 1
                completed += 1
                weekCompletedDays.insert(day)
                if let scheduleID = entry.scheduledWorkoutID {
                    weekRepresentedScheduleIDs.insert(scheduleID)
                }
            }
        }

        for schedule in uniqueSchedules {
            guard !excludedScheduleIDs.contains(schedule.id), schedule.status != .skipped else { continue }
            let day = TrainingScheduleDate.localDay(schedule, timeZone: timeZone)
            if schedule.status == .completed {
                allCompletedDays.insert(day)
            }
            guard weekDaySet.contains(day), !weekRepresentedScheduleIDs.contains(schedule.id) else { continue }
            total += 1
            if schedule.status == .completed {
                completed += 1
                weekCompletedDays.insert(day)
            }
        }

        for rideDay in watchRideDays where weekDaySet.contains(rideDay) && !weekCompletedDays.contains(rideDay) {
            total += 1
            completed += 1
            weekCompletedDays.insert(rideDay)
        }

        var streak = 0
        if let todayDate = TrainingLocalDate.date(todayLocalDay, timeZone: timeZone) {
            let startDate: Date?
            if allCompletedDays.contains(todayLocalDay) {
                startDate = todayDate
            } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: todayDate),
                      allCompletedDays.contains(TrainingLocalDate.key(yesterday, timeZone: timeZone)) {
                startDate = yesterday
            } else {
                startDate = nil
            }
            if var cursor = startDate {
                while streak < 3650, allCompletedDays.contains(TrainingLocalDate.key(cursor, timeZone: timeZone)) {
                    streak += 1
                    guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                    cursor = prev
                }
            }
        }

        self.init(completedCount: completed, totalCount: total, consecutiveDays: streak)
    }
}

/// Join only by explicit identity before filtering the month. A row never rewrites either entity.
struct TrainingScheduleMonthContent {
    struct Day: Identifiable {
        let localDay: String
        let entries: [Entry]
        var id: String { localDay }
    }

    enum Entry: Identifiable {
        case arrangement(ScheduledWorkout)
        case session(WorkoutSession, linkedSchedule: ScheduledWorkout?)
        case jumpRope(JumpRopeEntry, linkedSchedule: ScheduledWorkout?)

        var id: String {
            switch self {
            case .arrangement(let row): return "schedule:" + row.id.uuidString
            case .session(let row, _): return "session:" + row.id.uuidString
            case .jumpRope(let row, _): return "rope:" + row.id.uuidString
            }
        }

        func localDay(timeZone: TimeZone) -> String {
            switch self {
            case .arrangement(let row): return TrainingScheduleDate.localDay(row, timeZone: timeZone)
            case .session(let row, let plan): return TrainingHistoryDate.localDay(row, schedule: plan, timeZone: timeZone)
            case .jumpRope(let row, let plan):
                return TrainingJumpRopeDate.localDay(row, schedules: plan.map { [$0] } ?? [], timeZone: timeZone)
            }
        }

        private var sortDate: Date {
            switch self {
            case .arrangement(let row): return row.plannedDate
            case .session(let row, _): return row.startedAt
            case .jumpRope(let row, _): return row.date
            }
        }

        static func ordered(_ lhs: Self, _ rhs: Self) -> Bool {
            lhs.sortDate == rhs.sortDate ? lhs.id < rhs.id : lhs.sortDate < rhs.sortDate
        }
    }

    let days: [Day]

    init(month: String, schedules: [ScheduledWorkout], sessions: [WorkoutSession],
         jumpRopeEntries: [JumpRopeEntry], timeZone: TimeZone = .current) {
        self.init(includedDays: TrainingScheduleMonth.days(month, timeZone: timeZone), includeEmpty: false,
                  schedules: schedules, sessions: sessions, jumpRopeEntries: jumpRopeEntries, timeZone: timeZone)
    }

    init(days: [String], schedules: [ScheduledWorkout], sessions: [WorkoutSession],
         jumpRopeEntries: [JumpRopeEntry], timeZone: TimeZone = .current) {
        self.init(includedDays: days, includeEmpty: true, schedules: schedules,
                  sessions: sessions, jumpRopeEntries: jumpRopeEntries, timeZone: timeZone)
    }

    private init(includedDays: [String], includeEmpty: Bool, schedules: [ScheduledWorkout], sessions: [WorkoutSession],
                 jumpRopeEntries: [JumpRopeEntry], timeZone: TimeZone) {
        var seenPlans = Set<UUID>(), seenSessions = Set<UUID>(), seenRope = Set<UUID>()
        let plans = schedules.filter { seenPlans.insert($0.id).inserted }
        let actuals = sessions.filter { $0.status != .discarded && seenSessions.insert($0.id).inserted }
        let rope = jumpRopeEntries.filter { seenRope.insert($0.id).inserted }
        let planByID = Dictionary(uniqueKeysWithValues: plans.map { ($0.id, $0) })
        let represented = Set(actuals.compactMap(\.scheduledWorkoutID) + rope.compactMap(\.scheduledWorkoutID))
        let entries: [Entry] = plans.filter { !represented.contains($0.id) }.map { .arrangement($0) }
            + actuals.map { .session($0, linkedSchedule: $0.scheduledWorkoutID.flatMap { planByID[$0] }) }
            + rope.map { .jumpRope($0, linkedSchedule: $0.scheduledWorkoutID.flatMap { planByID[$0] }) }
        let dates = Set(includedDays)
        let grouped = Dictionary(grouping: entries.filter { dates.contains($0.localDay(timeZone: timeZone)) }) {
            $0.localDay(timeZone: timeZone)
        }
        let displayedDays = includeEmpty ? dates.sorted() : grouped.keys.sorted()
        days = displayedDays.map { Day(localDay: $0, entries: grouped[$0, default: []].sorted(by: Entry.ordered)) }
    }
}

struct TrainingActualSessionRow: View {
    let session: WorkoutSession
    let progress: TrainingWorkSetProgress?

    private var feedback: TrainingDayFeedback {
        session.status == .inProgress ? TrainingDayFeedback(states: [.inProgress])
            : TrainingDayFeedback(recordedEvents: [.init(state: .completed, workingSets: progress)])
    }

    var body: some View {
        NavigationLink {
            if session.status == .inProgress { ActiveWorkoutView(sessionID: session.id) }
            else { WorkoutDetailView(sessionID: session.id) }
        } label: {
            HStack(spacing: 12) {
                TrainingStatusMarker(feedback: feedback).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(TrainingWorkoutPresentation.title(session.templateName)).font(.headline).foregroundStyle(AppTheme.posterWarmWhite)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(feedback.label).font(.caption).foregroundStyle(feedback.color)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(AppTheme.secondaryText)
            }.frame(minHeight: 44, alignment: .leading).cardSurface(padding: 14)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityIdentifier("实际训练-\(session.id.uuidString)")
            .accessibilityLabel("\(session.templateName)，\(feedback.label)")
            .accessibilityHint(session.status == .inProgress ? "继续本次训练" : "查看本次实际训练记录")
    }
}

struct TrainingActualJumpRopeRow: View {
    let entry: JumpRopeEntry
    var body: some View {
        NavigationLink { JumpRopeMenuRecordDetail(entry: entry) } label: { HStack(spacing: 12) {
            SprintIcon(systemName: "figure.jumprope", size: 38, prominent: true)
            VStack(alignment: .leading, spacing: 5) {
                Text("已记录跳绳").font(.subheadline.bold())
                Text(entry.displaySummary).font(.caption).foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }.frame(minHeight: 44).cardSurface(padding: 14)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("跳绳实际-\(entry.id.uuidString)")
        }.buttonStyle(.plain)
    }
}

struct TrainingStatusMarker: View {
    let feedback: TrainingDayFeedback
    var body: some View {
        Group {
            if feedback.tone != .none {
                Image(systemName: feedback.symbolName)
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(feedback.color)
                    .accessibilityLabel(feedback.label)
            }
        }.frame(width: 14, height: 14)
    }
}

struct TrainingScheduleSessionStats: Equatable {
    let progress: TrainingWorkSetProgress
    let exerciseCount: Int
}

@MainActor
enum TrainingWorkingSetProgressLoader {
    /// Bounded fetch on page entry/return/date change; no live global SetLog query while typing.
    static func load(schedules: [ScheduledWorkout], sessions: [WorkoutSession],
                     includingLocalDays: Set<String> = [], in context: ModelContext) throws -> [UUID: TrainingWorkSetProgress] {
        try loadDetailed(schedules: schedules, sessions: sessions, includingLocalDays: includingLocalDays, in: context)
            .mapValues(\.progress)
    }

    static func loadDetailed(schedules: [ScheduledWorkout], sessions: [WorkoutSession],
                             includingLocalDays: Set<String> = [], in context: ModelContext) throws -> [UUID: TrainingScheduleSessionStats] {
        let scheduleIDs = Set(schedules.map(\.id))
        let sessionIDs = sessions.filter { session in
            guard session.status == .completed else { return false }
            if session.scheduledWorkoutID.map({ scheduleIDs.contains($0) }) == true { return true }
            let linked = schedules.first { $0.id == session.scheduledWorkoutID }
            return includingLocalDays.contains(TrainingHistoryDate.localDay(session, schedule: linked))
        }.map(\.id)
        guard !sessionIDs.isEmpty else { return [:] }
        let rows = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
            sessionIDs.contains($0.sessionID) && !$0.isWarmup
        }))
        return Dictionary(grouping: rows, by: \.sessionID).mapValues { rows in
            let active = rows.filter { $0.reductionOrder == nil }
            let progress = TrainingWorkSetProgress(completed: active.filter(\.isCompleted).count, total: active.count)
            let completedExercises = Set(active.filter(\.isCompleted).map(\.exerciseID))
            let exerciseCount = completedExercises.isEmpty ? Set(active.map(\.exerciseID)).count : completedExercises.count
            return TrainingScheduleSessionStats(progress: progress, exerciseCount: exerciseCount)
        }
    }
}

struct RescheduleDayItem: Identifiable, Equatable {
    enum Status: Equatable {
        case planned
        case inProgress
        case completed

        var label: String {
            switch self {
            case .planned: return "待练"
            case .inProgress: return "进行中"
            case .completed: return "已完成"
            }
        }
    }

    let id: String
    let scheduleID: UUID?
    let title: String
    let shortBadge: String
    let symbolName: String
    let status: Status
    let isSourceSchedule: Bool
    let isCardio: Bool

    static func shortBadge(for rawTitle: String) -> String {
        let cleaned = TrainingWorkoutPresentation.title(rawTitle)
        if cleaned.contains("椭圆机") { return "椭圆" }
        if cleaned.contains("跳绳") { return "跳绳" }
        if cleaned.contains("单车") || cleaned.contains("骑行") { return "单车" }
        if cleaned.contains("爬坡") || cleaned.contains("跑步") { return "跑步" }
        if cleaned.contains("快走") || cleaned.contains("步行") { return "步行" }
        if cleaned.contains("上肢综合") || cleaned.contains("胸背肩") { return "综合" }
        if cleaned.contains("前链") { return "前链" }
        if cleaned.contains("后链") { return "后链" }
        if cleaned.contains("下肢综合") || cleaned.contains("腿部综合") { return "腿综" }
        if cleaned.contains("胸肩") { return "胸肩" }
        if cleaned.contains("胸背") { return "胸背" }
        if cleaned.contains("综合") { return "综合" }
        if cleaned.hasPrefix("胸") || cleaned.contains("胸部") || cleaned.contains("卧推") { return "胸" }
        if cleaned.hasPrefix("背") || cleaned.contains("背部") || cleaned.contains("下拉") || cleaned.contains("划船") { return "背" }
        if cleaned.hasPrefix("肩") || cleaned.contains("肩部") { return "肩" }
        if cleaned.hasPrefix("腿") || cleaned.hasPrefix("下肢") || cleaned.contains("腿部")
            || cleaned.contains("臀") || cleaned.contains("深蹲") || cleaned.contains("硬拉") { return "腿" }
        if cleaned.hasPrefix("手臂") || cleaned.contains("二头") || cleaned.contains("三头") { return "手臂" }
        if cleaned.hasPrefix("核心") || cleaned.hasPrefix("腹") || cleaned.contains("核心") { return "核心" }
        let fallback = TrainingWorkoutPresentation.upcoming(cleaned).title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fallback.isEmpty else { return "训练" }
        return String(fallback.prefix(2))
    }
}

struct RescheduleDayCell: Identifiable, Equatable {
    enum Occupancy: Equatable {
        case outOfRange
        case original
        case available
        case occupiedAllowed
        case conflict(String)

        var conflictMessage: String? {
            if case let .conflict(message) = self { return message }
            return nil
        }

        var isConflict: Bool {
            if case .conflict = self { return true }
            return false
        }
    }

    let localDay: String
    let date: Date
    let dayNumber: Int
    let isSelectable: Bool
    let isToday: Bool
    let isOriginalDay: Bool
    let isSelected: Bool
    let items: [RescheduleDayItem]
    let occupancy: Occupancy

    var id: String { localDay }
    var otherItems: [RescheduleDayItem] { items.filter { !$0.isSourceSchedule } }

    /// Prefers planned/in-progress strength first, then any planned/in-progress item, then completed.
    var primaryOtherItem: RescheduleDayItem? {
        let active = otherItems.filter { $0.status != .completed }
        if let activeStrength = active.first(where: { !$0.isCardio }) { return activeStrength }
        if let firstActive = active.first { return firstActive }
        return otherItems.first
    }

    var singleSwappableScheduleID: UUID? {
        guard isSelectable, !isOriginalDay, otherItems.count == 1,
              let only = otherItems.first, only.status == .planned else { return nil }
        return only.scheduleID
    }

    var cellBadgeText: String? {
        if isOriginalDay && otherItems.isEmpty { return "当前" }
        guard let primary = primaryOtherItem else { return nil }
        return otherItems.count > 1 ? primary.shortBadge + "+" : primary.shortBadge
    }

    var showsCompletedCheck: Bool {
        !otherItems.isEmpty && otherItems.allSatisfy { $0.status == .completed }
    }

    var accessibilitySummary: String {
        let dayLabel = date.formatted(.dateTime.year().month().day().weekday().locale(Locale(identifier: "zh_CN")))
        var parts = [dayLabel]
        if isOriginalDay { parts.append("当前原日期") }
        if otherItems.isEmpty {
            parts.append("暂无其他安排")
        } else {
            let names = otherItems.map { "\($0.title)（\($0.status.label)）" }.joined(separator: "、")
            parts.append(names)
        }
        switch occupancy {
        case .outOfRange: parts.append("不可选")
        case .original: break
        case .available: parts.append("空档可移入")
        case .occupiedAllowed: parts.append("可移入")
        case .conflict(let reason): parts.append(reason)
        }
        return parts.joined(separator: "，")
    }
}

struct RescheduleQuickOption: Identifiable, Equatable {
    let localDay: String
    let date: Date
    let label: String

    var id: String { localDay }
}

struct RescheduleCalendarWeek: Identifiable, Equatable {
    let mondayLocalDay: String
    let label: String
    let cells: [RescheduleDayCell]

    var id: String { mondayLocalDay }
}

struct RescheduleCalendarWindow: Equatable {
    let anchorMondayLocalDay: String
    let title: String
    let weeks: [RescheduleCalendarWeek]
    let canGoPrevious: Bool
    let canGoNext: Bool
    let previousAnchorMonday: String
    let nextAnchorMonday: String
    let quickOptions: [RescheduleQuickOption]

    var allCells: [RescheduleDayCell] { weeks.flatMap(\.cells) }

    static func mondayOfWeek(containing localDay: String, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let date = TrainingLocalDate.date(localDay, timeZone: timeZone) else { return localDay }
        let offset = (calendar.component(.weekday, from: date) + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -offset, to: date) else { return localDay }
        return TrainingLocalDate.key(monday, timeZone: timeZone)
    }

    static func shiftedDay(_ localDay: String, by days: Int, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let date = TrainingLocalDate.date(localDay, timeZone: timeZone),
              let shifted = calendar.date(byAdding: .day, value: days, to: date) else { return localDay }
        return TrainingLocalDate.key(shifted, timeZone: timeZone)
    }

    @MainActor
    static func buildTwoWeeks(
        anchorMondayLocalDay: String,
        sourceSchedule: ScheduledWorkout,
        selectedLocalDay: String,
        lowerLocalDay: String,
        upperLocalDay: String,
        todayLocalDay: String,
        checksStrictConflicts: Bool,
        schedules: [ScheduledWorkout],
        sessions: [WorkoutSession],
        jumpRopeEntries: [JumpRopeEntry],
        links: [ProgramWorkoutLink] = [],
        revisions: [TrainingProgramRevision] = [],
        timeZone: TimeZone = .current
    ) -> RescheduleCalendarWindow {
        let monday = mondayOfWeek(containing: anchorMondayLocalDay, timeZone: timeZone)
        let fourteenDays = (0..<14).map { shiftedDay(monday, by: $0, timeZone: timeZone) }
        let cells = RescheduleCalendarMonth.buildCells(
            for: fourteenDays,
            sourceSchedule: sourceSchedule,
            selectedLocalDay: selectedLocalDay,
            lowerLocalDay: lowerLocalDay,
            upperLocalDay: upperLocalDay,
            todayLocalDay: todayLocalDay,
            checksStrictConflicts: checksStrictConflicts,
            schedules: schedules,
            sessions: sessions,
            jumpRopeEntries: jumpRopeEntries,
            links: links,
            revisions: revisions,
            timeZone: timeZone
        )

        let thisWeekMonday = mondayOfWeek(containing: todayLocalDay, timeZone: timeZone)
        let nextWeekMonday = shiftedDay(thisWeekMonday, by: 7, timeZone: timeZone)
        let weeks: [RescheduleCalendarWeek] = [0, 7].compactMap { start in
            guard cells.count >= start + 7 else { return nil }
            let slice = Array(cells[start..<(start + 7)])
            let weekMonday = slice[0].localDay
            let label: String
            if weekMonday == thisWeekMonday {
                label = "本周"
            } else if weekMonday == nextWeekMonday {
                label = "下周"
            } else {
                label = "\(shortMonthDay(slice[0].localDay))–\(shortMonthDay(slice[6].localDay))"
            }
            return RescheduleCalendarWeek(mondayLocalDay: weekMonday, label: label, cells: slice)
        }

        let lowerMonday = mondayOfWeek(containing: lowerLocalDay, timeZone: timeZone)
        let upperMonday = mondayOfWeek(containing: upperLocalDay, timeZone: timeZone)
        let prevMonday = max(shiftedDay(monday, by: -14, timeZone: timeZone), lowerMonday)
        let nextMonday = min(shiftedDay(monday, by: 14, timeZone: timeZone), upperMonday)
        let rangeEnd = fourteenDays.last ?? monday
        let title = "\(shortMonthDay(monday)) – \(shortMonthDay(rangeEnd))"

        let originalDay = TrainingScheduleDate.localDay(sourceSchedule, timeZone: timeZone)
        let quickStart = max(lowerLocalDay, todayLocalDay)
        let quickHorizonDays = (0..<21).map { shiftedDay(quickStart, by: $0, timeZone: timeZone) }
            .filter { $0 >= lowerLocalDay && $0 <= upperLocalDay }
        let quickCells = RescheduleCalendarMonth.buildCells(
            for: quickHorizonDays,
            sourceSchedule: sourceSchedule,
            selectedLocalDay: selectedLocalDay,
            lowerLocalDay: lowerLocalDay,
            upperLocalDay: upperLocalDay,
            todayLocalDay: todayLocalDay,
            checksStrictConflicts: checksStrictConflicts,
            schedules: schedules,
            sessions: sessions,
            jumpRopeEntries: jumpRopeEntries,
            links: links,
            revisions: revisions,
            timeZone: timeZone
        )
        let quickOptions = buildQuickOptions(
            from: quickCells,
            originalLocalDay: originalDay,
            todayLocalDay: todayLocalDay,
            timeZone: timeZone
        )

        return RescheduleCalendarWindow(
            anchorMondayLocalDay: monday,
            title: title,
            weeks: weeks,
            canGoPrevious: prevMonday < monday,
            canGoNext: shiftedDay(monday, by: 13, timeZone: timeZone) < upperLocalDay && nextMonday > monday,
            previousAnchorMonday: prevMonday,
            nextAnchorMonday: nextMonday,
            quickOptions: quickOptions
        )
    }

    private static func buildQuickOptions(
        from cells: [RescheduleDayCell],
        originalLocalDay: String,
        todayLocalDay: String,
        timeZone: TimeZone
    ) -> [RescheduleQuickOption] {
        let valid = cells.filter { $0.isSelectable && !$0.isOriginalDay && !$0.occupancy.isConflict }
        var options: [RescheduleQuickOption] = []
        var used = Set<String>()

        func append(_ cell: RescheduleDayCell?, label: String) {
            guard let cell, used.insert(cell.localDay).inserted else { return }
            options.append(RescheduleQuickOption(localDay: cell.localDay, date: cell.date, label: label))
        }

        // 1. If rescheduling a past workout, offer "今天" first if non-conflicting.
        if originalLocalDay < todayLocalDay,
           let todayCell = valid.first(where: { $0.localDay == todayLocalDay }) {
            append(todayCell, label: "移至今天 · \(shortMonthDay(todayCell.localDay))")
        }

        // 2. +1 day from source (if selectable & valid)
        let plusOne = shiftedDay(originalLocalDay, by: 1, timeZone: timeZone)
        if let plusOneCell = valid.first(where: { $0.localDay == plusOne }) {
            append(plusOneCell, label: "后移 1 天 · \(shortMonthDay(plusOneCell.localDay))")
        }

        // 3. Nearest open slot (pure available day)
        let openSlots = valid.filter { $0.occupancy == .available }
        if let firstOpen = openSlots.first {
            append(firstOpen, label: "最近空档 · \(shortWeekday(firstOpen.date, timeZone: timeZone)) \(shortMonthDay(firstOpen.localDay))")
        }

        // 4. Second open slot if room
        if options.count < 3,
           let secondOpen = openSlots.first(where: { !used.contains($0.localDay) }) {
            append(secondOpen, label: "空档 · \(shortWeekday(secondOpen.date, timeZone: timeZone)) \(shortMonthDay(secondOpen.localDay))")
        }

        // 5. Same weekday next week (+7d) if room
        if options.count < 3 {
            let plusSeven = shiftedDay(originalLocalDay, by: 7, timeZone: timeZone)
            if let nextWeekCell = valid.first(where: { $0.localDay == plusSeven }) {
                append(nextWeekCell, label: "下周同天 · \(shortMonthDay(nextWeekCell.localDay))")
            }
        }

        return Array(options.prefix(3))
    }

    private static func shortMonthDay(_ localDay: String) -> String {
        let parts = localDay.split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]) else { return localDay }
        return "\(m)/\(d)"
    }

    private static func shortWeekday(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.timeZone = timeZone
        let idx = max(0, min(6, calendar.component(.weekday, from: date) - 1))
        return calendar.shortWeekdaySymbols[idx]
    }
}

struct RescheduleCalendarMonth: Equatable {
    let monthKey: String
    let leadingEmptySlots: Int
    let cells: [RescheduleDayCell]
    let canGoPreviousMonth: Bool
    let canGoNextMonth: Bool

    var title: String {
        let parts = monthKey.split(separator: "-")
        return "\(parts.first ?? "")年\(Int(parts.last ?? "") ?? 1)月"
    }

    @MainActor
    static func build(
        monthKey: String,
        sourceSchedule: ScheduledWorkout,
        selectedLocalDay: String,
        lowerLocalDay: String,
        upperLocalDay: String,
        todayLocalDay: String,
        checksStrictConflicts: Bool,
        schedules: [ScheduledWorkout],
        sessions: [WorkoutSession],
        jumpRopeEntries: [JumpRopeEntry],
        links: [ProgramWorkoutLink] = [],
        revisions: [TrainingProgramRevision] = [],
        timeZone: TimeZone = .current
    ) -> RescheduleCalendarMonth {
        let days = TrainingScheduleMonth.days(monthKey, timeZone: timeZone)
        let firstDate = TrainingLocalDate.date(days.first ?? "", timeZone: timeZone) ?? Date.now
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let leading = (calendar.component(.weekday, from: firstDate) + 5) % 7

        let cells = buildCells(
            for: days,
            sourceSchedule: sourceSchedule,
            selectedLocalDay: selectedLocalDay,
            lowerLocalDay: lowerLocalDay,
            upperLocalDay: upperLocalDay,
            todayLocalDay: todayLocalDay,
            checksStrictConflicts: checksStrictConflicts,
            schedules: schedules,
            sessions: sessions,
            jumpRopeEntries: jumpRopeEntries,
            links: links,
            revisions: revisions,
            timeZone: timeZone
        )

        let prevMonth = TrainingScheduleMonth.shifted(monthKey, by: -1, timeZone: timeZone)
        let nextMonth = TrainingScheduleMonth.shifted(monthKey, by: 1, timeZone: timeZone)
        let lowerMonth = String(lowerLocalDay.prefix(7))
        let upperMonth = String(upperLocalDay.prefix(7))

        return RescheduleCalendarMonth(
            monthKey: monthKey,
            leadingEmptySlots: leading,
            cells: cells,
            canGoPreviousMonth: prevMonth.map { $0 >= lowerMonth } ?? false,
            canGoNextMonth: nextMonth.map { $0 <= upperMonth } ?? false
        )
    }

    @MainActor
    static func buildCells(
        for days: [String],
        sourceSchedule: ScheduledWorkout,
        selectedLocalDay: String,
        lowerLocalDay: String,
        upperLocalDay: String,
        todayLocalDay: String,
        checksStrictConflicts: Bool,
        schedules: [ScheduledWorkout],
        sessions: [WorkoutSession],
        jumpRopeEntries: [JumpRopeEntry],
        links: [ProgramWorkoutLink] = [],
        revisions: [TrainingProgramRevision] = [],
        timeZone: TimeZone = .current
    ) -> [RescheduleDayCell] {
        let superseded = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        let cardioIDs = TrainingDateMenuService.cardioScheduleIDs(schedules: schedules, links: links, revisions: revisions)
            .union(schedules.filter { CardioWorkoutPresentation.plan($0) != nil || $0.jumpRopePlan != nil }.map(\.id))
        let isSourceCardio = cardioIDs.contains(sourceSchedule.id)
        let originalLocalDay = TrainingScheduleDate.localDay(sourceSchedule, timeZone: timeZone)

        var seenPlans = Set<UUID>()
        let uniquePlans = schedules.filter { seenPlans.insert($0.id).inserted }
        let activePeersByDay = Dictionary(grouping: uniquePlans.filter {
            $0.id != sourceSchedule.id && !superseded.contains($0.id) && $0.status != .skipped
        }) { TrainingScheduleDate.localDay($0, timeZone: timeZone) }

        let nonDiscardedSessionsByDay = Dictionary(grouping: sessions.filter {
            $0.status != .discarded && $0.scheduledWorkoutID != sourceSchedule.id
        }) { session -> String in
            let linked = uniquePlans.first { $0.id == session.scheduledWorkoutID }
            return TrainingHistoryDate.localDay(session, schedule: linked, timeZone: timeZone)
        }

        return days.compactMap { localDay in
            guard let date = TrainingLocalDate.date(localDay, timeZone: timeZone) else { return nil }
            let dayNum = Int(localDay.suffix(2)) ?? 1
            let isSelectable = localDay >= lowerLocalDay && localDay <= upperLocalDay
            let entries = TrainingLocalDayEntries(
                localDay: localDay,
                schedules: schedules,
                sessions: sessions,
                jumpRopeEntries: jumpRopeEntries,
                excludedScheduleIDs: superseded,
                timeZone: timeZone
            ).entries

            let items: [RescheduleDayItem] = entries.map { entry in
                switch entry {
                case .arrangement(let row):
                    let cardioPlan = CardioWorkoutPresentation.plan(row)
                    let isCardio = cardioIDs.contains(row.id) || cardioPlan != nil
                    let symbol = cardioPlan?.symbolName
                        ?? (row.jumpRopePlan != nil ? "figure.jumprope" : TrainingWorkoutPresentation.upcoming(row).symbolName)
                    let status: RescheduleDayItem.Status = row.status == .completed ? .completed
                        : (row.status == .inProgress ? .inProgress : .planned)
                    return RescheduleDayItem(
                        id: entry.id,
                        scheduleID: row.id,
                        title: TrainingWorkoutPresentation.title(row.templateName),
                        shortBadge: RescheduleDayItem.shortBadge(for: row.templateName),
                        symbolName: symbol,
                        status: status,
                        isSourceSchedule: row.id == sourceSchedule.id,
                        isCardio: isCardio
                    )
                case .session(let session, let linked):
                    let linkedCardio = linked.flatMap { CardioWorkoutPresentation.plan($0) }
                    let nameCardioSymbol = CardioWorkoutPresentation.symbol(
                        name: session.templateName, muscle: "", equipment: "", unit: .second
                    )
                    let isCardio = (session.scheduledWorkoutID.map { cardioIDs.contains($0) } ?? false)
                        || linkedCardio != nil || nameCardioSymbol != nil
                    let symbol = linkedCardio?.symbolName
                        ?? nameCardioSymbol
                        ?? TrainingWorkoutPresentation.upcoming(session.templateName).symbolName
                    let status: RescheduleDayItem.Status = session.status == .inProgress ? .inProgress : .completed
                    return RescheduleDayItem(
                        id: entry.id,
                        scheduleID: linked?.id,
                        title: TrainingWorkoutPresentation.title(session.templateName),
                        shortBadge: RescheduleDayItem.shortBadge(for: session.templateName),
                        symbolName: symbol,
                        status: status,
                        isSourceSchedule: session.scheduledWorkoutID == sourceSchedule.id,
                        isCardio: isCardio
                    )
                case .jumpRope(let rope, let linked):
                    return RescheduleDayItem(
                        id: entry.id,
                        scheduleID: linked?.id,
                        title: "跳绳 · \(rope.displaySummary)",
                        shortBadge: "跳绳",
                        symbolName: "figure.jumprope",
                        status: .completed,
                        isSourceSchedule: linked?.id == sourceSchedule.id,
                        isCardio: true
                    )
                }
            }

            let peers = activePeersByDay[localDay] ?? []
            let daySessions = nonDiscardedSessionsByDay[localDay] ?? []
            let hasDuplicateTemplate = peers.contains {
                $0.templateID == sourceSchedule.templateID && ($0.status == .planned || $0.status == .inProgress)
            }
            let hasBlockingStrength: Bool = {
                guard checksStrictConflicts && !isSourceCardio else { return false }
                if peers.contains(where: { !cardioIDs.contains($0.id) }) { return true }
                return daySessions.contains { session in
                    let linkedIsCardio = session.scheduledWorkoutID.map { cardioIDs.contains($0) } ?? false
                    let nameIsCardio = CardioWorkoutPresentation.symbol(
                        name: session.templateName, muscle: "", equipment: "", unit: .second
                    ) != nil
                    return !linkedIsCardio && !nameIsCardio
                }
            }()

            let occupancy: RescheduleDayCell.Occupancy
            if !isSelectable {
                occupancy = .outOfRange
            } else if localDay == originalLocalDay {
                occupancy = .original
            } else if hasDuplicateTemplate {
                occupancy = .conflict(ScheduleServiceError.duplicateSchedule.localizedDescription)
            } else if hasBlockingStrength {
                occupancy = .conflict(ScheduleServiceError.occupiedDay.localizedDescription)
            } else if items.contains(where: { !$0.isSourceSchedule }) {
                occupancy = .occupiedAllowed
            } else {
                occupancy = .available
            }

            return RescheduleDayCell(
                localDay: localDay,
                date: date,
                dayNumber: dayNum,
                isSelectable: isSelectable,
                isToday: localDay == todayLocalDay,
                isOriginalDay: localDay == originalLocalDay,
                isSelected: localDay == selectedLocalDay,
                items: items,
                occupancy: occupancy
            )
        }
    }
}

struct HomePullScheduleCandidate: Identifiable, Equatable, Hashable {
    let scheduleID: UUID
    let localDay: String
    let date: Date
    let title: String
    let subtitle: String?
    let symbolName: String
    let isCardio: Bool
    let conflictReason: String?

    var id: UUID { scheduleID }
    var canPullDirectly: Bool { conflictReason == nil }
}

struct HomeScheduleAdjustmentCandidates: Equatable {
    let targetLocalDay: String
    let canPullIntoTarget: Bool
    let candidates: [HomePullScheduleCandidate]

    @MainActor
    init(
        targetLocalDay: String,
        todayLocalDay: String,
        schedules: [ScheduledWorkout],
        sessions: [WorkoutSession],
        jumpRopeEntries: [JumpRopeEntry],
        links: [ProgramWorkoutLink] = [],
        revisions: [TrainingProgramRevision] = [],
        excludedScheduleIDs: Set<UUID> = [],
        timeZone: TimeZone = .current
    ) {
        self.targetLocalDay = targetLocalDay
        let allowed = targetLocalDay >= todayLocalDay
        self.canPullIntoTarget = allowed
        guard allowed else {
            self.candidates = []
            return
        }

        let superseded = excludedScheduleIDs.union(ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules))
        let scheduleByID = Dictionary(schedules.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let linkedScheduleIDs = Set(sessions.compactMap(\.scheduledWorkoutID))
            .union(jumpRopeEntries.compactMap(\.scheduledWorkoutID))

        let cardioIDs = TrainingDateMenuService.cardioScheduleIDs(
            schedules: schedules,
            links: links,
            revisions: revisions
        ).union(
            schedules.filter { CardioWorkoutPresentation.plan($0) != nil || $0.jumpRopePlan != nil }.map(\.id)
        )

        let targetPeers = schedules.filter {
            !superseded.contains($0.id) && TrainingScheduleDate.localDay($0, timeZone: timeZone) == targetLocalDay
        }
        let targetSessions = sessions.filter { session in
            guard session.status != .discarded else { return false }
            let linked = session.scheduledWorkoutID.flatMap { scheduleByID[$0] }
            return TrainingHistoryDate.localDay(session, schedule: linked, timeZone: timeZone) == targetLocalDay
        }

        let targetHasBlockingStrengthSession = targetSessions.contains { session in
            let linkedIsCardio = session.scheduledWorkoutID.map { cardioIDs.contains($0) } ?? false
            let nameIsCardio = CardioWorkoutPresentation.symbol(
                name: session.templateName,
                muscle: "心肺",
                equipment: "",
                unit: .second
            ) != nil
            return !linkedIsCardio && !nameIsCardio
        }

        let eligible = schedules.compactMap { schedule -> HomePullScheduleCandidate? in
            guard !superseded.contains(schedule.id),
                  schedule.status == .planned,
                  !schedule.skipReason.hasPrefix("已由确认修订 "),
                  !linkedScheduleIDs.contains(schedule.id) else {
                return nil
            }
            let day = TrainingScheduleDate.localDay(schedule, timeZone: timeZone)
            if targetLocalDay == todayLocalDay {
                guard day > todayLocalDay else { return nil }
            } else {
                guard day != targetLocalDay && day >= todayLocalDay else { return nil }
            }

            let cardioPlan = CardioWorkoutPresentation.plan(schedule)
            let isCardio = cardioIDs.contains(schedule.id) || cardioPlan != nil || schedule.jumpRopePlan != nil
            let hasDuplicateTemplate = targetPeers.contains {
                $0.id != schedule.id
                    && $0.templateID == schedule.templateID
                    && ($0.status == .planned || $0.status == .inProgress)
            }
            let hasBlockingStrengthPeer = !isCardio && targetPeers.contains {
                $0.id != schedule.id && !cardioIDs.contains($0.id) && $0.status != .skipped
            }
            let conflictReason: String?
            if hasDuplicateTemplate {
                conflictReason = ScheduleServiceError.duplicateSchedule.localizedDescription
            } else if !isCardio && (hasBlockingStrengthPeer || targetHasBlockingStrengthSession) {
                conflictReason = ScheduleServiceError.occupiedDay.localizedDescription
            } else {
                conflictReason = nil
            }

            let upcoming = TrainingWorkoutPresentation.upcoming(schedule)
            let title = cardioPlan?.title ?? upcoming.title
            let subtitle: String?
            if let cardioPlan {
                subtitle = cardioPlan.durationSeconds == nil ? "有氧运动" : "有氧 · " + cardioPlan.durationLabel
            } else if schedule.jumpRopePlan != nil || schedule.templateName.contains("跳绳") {
                subtitle = "跳绳"
            } else if !schedule.planSnapshot.isEmpty {
                let sets = schedule.planSnapshot.reduce(0) { $0 + $1.targetSets }
                subtitle = "\(schedule.planSnapshot.count) 个动作 · \(sets) 组"
            } else {
                subtitle = upcoming.detail
            }
            let symbolName = cardioPlan?.symbolName
                ?? (schedule.jumpRopePlan != nil ? "figure.jumprope" : upcoming.symbolName)

            return HomePullScheduleCandidate(
                scheduleID: schedule.id,
                localDay: day,
                date: TrainingLocalDate.date(day, timeZone: timeZone) ?? TrainingScheduleDate.displayDate(schedule, timeZone: timeZone),
                title: title.isEmpty ? schedule.templateName : title,
                subtitle: subtitle,
                symbolName: symbolName,
                isCardio: isCardio,
                conflictReason: conflictReason
            )
        }

        self.candidates = eligible.sorted { lhs, rhs in
            if lhs.localDay != rhs.localDay { return lhs.localDay < rhs.localDay }
            if lhs.title != rhs.title { return lhs.title < rhs.title }
            return lhs.scheduleID.uuidString < rhs.scheduleID.uuidString
        }
    }
}

typealias ScheduleCalendarDot = PeakCalendarDot
typealias ScheduleCalendarCell = PeakCalendarDayItem

struct ScheduleMonthSummary: Equatable {
    let completed: Int
    let total: Int
}

struct ScheduleWeekGroup: Identifiable, Equatable {
    let weekStartLocalDay: String
    let title: String
    let days: [String]

    var id: String { weekStartLocalDay }
}

enum ScheduleMonthPresentation {
    static func yearAndMonthLabels(for displayedMonth: String) -> (monthLabel: String, yearLabel: String) {
        let parts = displayedMonth.split(separator: "-")
        let year = parts.first.map(String.init) ?? ""
        let monthNumber = Int(parts.last ?? "") ?? 1
        return ("\(monthNumber)月", year)
    }

    static func isViewingToday(displayedMonth: String, locatedLocalDay: String, todayLocalDay: String) -> Bool {
        let todayMonth = String(todayLocalDay.prefix(7))
        guard displayedMonth == todayMonth else { return false }
        return locatedLocalDay.isEmpty || locatedLocalDay == todayLocalDay
    }

    static func summary(
        content: TrainingScheduleMonthContent,
        supersededIDs: Set<UUID>
    ) -> ScheduleMonthSummary {
        var completed = 0
        var total = 0
        for day in content.days {
            for entry in day.entries {
                switch entry {
                case .session(let session, _):
                    if session.status == .completed {
                        completed += 1
                        total += 1
                    } else if session.status == .inProgress {
                        total += 1
                    }
                case .jumpRope:
                    completed += 1
                    total += 1
                case .arrangement(let schedule):
                    guard !supersededIDs.contains(schedule.id), schedule.status != .skipped else { continue }
                    if schedule.status == .completed {
                        completed += 1
                        total += 1
                    } else {
                        total += 1
                    }
                }
            }
        }
        return ScheduleMonthSummary(completed: completed, total: total)
    }

    static func dotsByDay(
        content: TrainingScheduleMonthContent,
        supersededIDs: Set<UUID>
    ) -> [String: [ScheduleCalendarDot]] {
        var result: [String: [ScheduleCalendarDot]] = [:]
        for day in content.days {
            var completedCount = 0
            var plannedCount = 0
            for entry in day.entries {
                switch entry {
                case .session(let session, _):
                    if session.status == .completed { completedCount += 1 }
                    else if session.status == .inProgress { plannedCount += 1 }
                case .jumpRope:
                    completedCount += 1
                case .arrangement(let schedule):
                    guard !supersededIDs.contains(schedule.id), schedule.status != .skipped else { continue }
                    if schedule.status == .completed { completedCount += 1 }
                    else { plannedCount += 1 }
                }
            }
            var dots: [ScheduleCalendarDot] = Array(repeating: .completed, count: completedCount)
                + Array(repeating: .planned, count: plannedCount)
            if dots.count > 2 {
                dots = Array(dots.prefix(2))
            }
            if !dots.isEmpty {
                result[day.localDay] = dots
            }
        }
        return result
    }

    private static func gregorianCalendar(timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        return calendar
    }

    static func weekMonday(for localDay: String, timeZone: TimeZone = .current) -> String? {
        guard let date = TrainingLocalDate.date(localDay, timeZone: timeZone) else { return nil }
        let calendar = gregorianCalendar(timeZone: timeZone)
        let weekday = calendar.component(.weekday, from: date)
        let offset = (weekday + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -offset, to: date) else { return nil }
        return TrainingLocalDate.key(monday, timeZone: timeZone)
    }

    static func twoWeekCells(
        month: String,
        anchorDay: String,
        todayLocalDay: String,
        selectedLocalDay: String?,
        dotsByDay: [String: [ScheduleCalendarDot]],
        timeZone: TimeZone = .current
    ) -> [ScheduleCalendarCell] {
        let monthDays = TrainingScheduleMonth.days(month, timeZone: timeZone)
        guard let firstMonthDay = monthDays.first,
              let lastMonthDay = monthDays.last else { return [] }

        let resolvedAnchor: String
        if !anchorDay.isEmpty, anchorDay.hasPrefix(month) {
            resolvedAnchor = anchorDay
        } else if todayLocalDay.hasPrefix(month) {
            resolvedAnchor = todayLocalDay
        } else {
            resolvedAnchor = firstMonthDay
        }

        guard let anchorMondayKey = weekMonday(for: resolvedAnchor, timeZone: timeZone),
              let anchorMonday = TrainingLocalDate.date(anchorMondayKey, timeZone: timeZone) else { return [] }

        let calendar = gregorianCalendar(timeZone: timeZone)
        let nextWeekMonday = calendar.date(byAdding: .day, value: 7, to: anchorMonday) ?? anchorMonday
        let nextWeekMondayKey = TrainingLocalDate.key(nextWeekMonday, timeZone: timeZone)

        let startMonday: Date
        if nextWeekMondayKey <= lastMonthDay {
            startMonday = anchorMonday
        } else {
            startMonday = calendar.date(byAdding: .day, value: -7, to: anchorMonday) ?? anchorMonday
        }

        return (0..<14).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: startMonday) else { return nil }
            let dayKey = TrainingLocalDate.key(date, timeZone: timeZone)
            let inMonth = dayKey.hasPrefix(month)
            return ScheduleCalendarCell(
                localDay: dayKey,
                dayNumber: Int(dayKey.suffix(2)) ?? 1,
                isInDisplayedMonth: inMonth,
                isToday: dayKey == todayLocalDay,
                isSelected: inMonth && selectedLocalDay == dayKey && dayKey != todayLocalDay,
                dots: inMonth ? (dotsByDay[dayKey] ?? []) : []
            )
        }
    }

    static func fullMonthCells(
        month: String,
        todayLocalDay: String,
        selectedLocalDay: String?,
        dotsByDay: [String: [ScheduleCalendarDot]],
        timeZone: TimeZone = .current
    ) -> [ScheduleCalendarCell] {
        let monthDays = TrainingScheduleMonth.days(month, timeZone: timeZone)
        guard let firstMonthDay = monthDays.first,
              let firstDate = TrainingLocalDate.date(firstMonthDay, timeZone: timeZone) else { return [] }

        let calendar = gregorianCalendar(timeZone: timeZone)
        let leadingOffset = (calendar.component(.weekday, from: firstDate) + 5) % 7
        var cells: [ScheduleCalendarCell] = []

        if leadingOffset > 0 {
            for offset in stride(from: leadingOffset, through: 1, by: -1) {
                if let prevDate = calendar.date(byAdding: .day, value: -offset, to: firstDate) {
                    let dayKey = TrainingLocalDate.key(prevDate, timeZone: timeZone)
                    cells.append(ScheduleCalendarCell(
                        localDay: dayKey,
                        dayNumber: Int(dayKey.suffix(2)) ?? 1,
                        isInDisplayedMonth: false,
                        isToday: dayKey == todayLocalDay,
                        isSelected: false,
                        dots: []
                    ))
                }
            }
        }

        for dayKey in monthDays {
            cells.append(ScheduleCalendarCell(
                localDay: dayKey,
                dayNumber: Int(dayKey.suffix(2)) ?? 1,
                isInDisplayedMonth: true,
                isToday: dayKey == todayLocalDay,
                isSelected: selectedLocalDay == dayKey && dayKey != todayLocalDay,
                dots: dotsByDay[dayKey] ?? []
            ))
        }
        return cells
    }

    static func weekGroups(
        days: [String],
        entriesByDay: [String: [TrainingScheduleMonthContent.Entry]],
        supersededIDs: Set<UUID>,
        todayLocalDay: String,
        timeZone: TimeZone = .current
    ) -> [ScheduleWeekGroup] {
        var order: [String] = []
        var grouped: [String: [String]] = [:]
        for day in days {
            let monday = weekMonday(for: day, timeZone: timeZone) ?? day
            if grouped[monday] == nil { order.append(monday) }
            grouped[monday, default: []].append(day)
        }

        let calendar = gregorianCalendar(timeZone: timeZone)
        let todayMonday = weekMonday(for: todayLocalDay, timeZone: timeZone)
        let todayMondayDate = todayMonday.flatMap { TrainingLocalDate.date($0, timeZone: timeZone) }
        let nextWeekMonday = todayMondayDate
            .flatMap { calendar.date(byAdding: .day, value: 7, to: $0) }
            .map { TrainingLocalDate.key($0, timeZone: timeZone) }
        let prevWeekMonday = todayMondayDate
            .flatMap { calendar.date(byAdding: .day, value: -7, to: $0) }
            .map { TrainingLocalDate.key($0, timeZone: timeZone) }

        return order.map { monday in
            let weekDays = grouped[monday] ?? []
            let baseTitle: String
            if monday == todayMonday {
                baseTitle = "本周"
            } else if monday == nextWeekMonday {
                baseTitle = "下周"
            } else if monday == prevWeekMonday {
                baseTitle = "上周"
            } else {
                baseTitle = weekDateRangeTitle(monday: monday, timeZone: timeZone)
            }
            let focus = inferredWeekFocus(
                days: weekDays,
                entriesByDay: entriesByDay,
                supersededIDs: supersededIDs
            )
            let fullTitle = focus.map { "\(baseTitle) · \($0)" } ?? baseTitle
            return ScheduleWeekGroup(weekStartLocalDay: monday, title: fullTitle, days: weekDays)
        }
    }

    static func subtitle(for schedule: ScheduledWorkout, isJumpRope: Bool) -> String? {
        if schedule.status == .skipped { return "已跳过" }
        if schedule.status == .inProgress { return "进行中" }
        if let rope = schedule.jumpRopePlan { return rope.summary }
        let upcoming = TrainingWorkoutPresentation.upcoming(schedule)
        if isJumpRope { return upcoming.detail ?? "跳绳" }
        if let cardio = CardioWorkoutPresentation.plan(schedule) {
            if cardio.durationSeconds != nil { return cardio.durationLabel }
            return upcoming.detail ?? "有氧"
        }
        if !schedule.planSnapshot.isEmpty {
            let sets = schedule.planSnapshot.reduce(0) { total, item in
                total + max(item.plannedSets.count, item.targetSets)
            }
            if sets > 0 { return "\(schedule.planSnapshot.count) 动作 · \(sets) 组" }
            return "\(schedule.planSnapshot.count) 动作"
        }
        return upcoming.detail
    }

    static func subtitle(
        for session: WorkoutSession,
        linkedSchedule: ScheduledWorkout?,
        stats: TrainingScheduleSessionStats?
    ) -> String? {
        if session.status == .inProgress { return "进行中" }
        let linkedCardio = linkedSchedule.flatMap { CardioWorkoutPresentation.plan($0) }
        let nameCardioSymbol = CardioWorkoutPresentation.symbol(
            name: session.templateName, muscle: "心肺", equipment: "", unit: .second
        )
        let isCardio = linkedCardio != nil || nameCardioSymbol != nil
        let upcoming = TrainingWorkoutPresentation.upcoming(session.templateName)

        if isCardio {
            if let linkedCardio, linkedCardio.durationSeconds != nil {
                return linkedCardio.durationLabel
            }
            if let detail = upcoming.detail { return detail }
            if let completedAt = session.completedAt {
                let mins = Int(round(completedAt.timeIntervalSince(session.startedAt) / 60))
                if mins > 0 { return "\(mins) 分钟" }
            }
            return nil
        }

        if let stats, stats.progress.total > 0 {
            let setText = stats.progress.completed < stats.progress.total
                ? "\(stats.progress.completed)/\(stats.progress.total) 组"
                : "\(stats.progress.completed) 组"
            if stats.exerciseCount > 0 {
                return "\(stats.exerciseCount) 动作 · \(setText)"
            }
            return setText
        }

        if let completedAt = session.completedAt {
            let mins = Int(round(completedAt.timeIntervalSince(session.startedAt) / 60))
            if mins > 0 { return "\(mins) 分钟" }
        }
        if let linkedSchedule, !linkedSchedule.planSnapshot.isEmpty {
            return "\(linkedSchedule.planSnapshot.count) 动作"
        }
        return upcoming.detail
    }

    private static func weekDateRangeTitle(monday: String, timeZone: TimeZone) -> String {
        guard let start = TrainingLocalDate.date(monday, timeZone: timeZone) else { return monday }
        let calendar = gregorianCalendar(timeZone: timeZone)
        let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        let startMonth = calendar.component(.month, from: start)
        let startDay = calendar.component(.day, from: start)
        let endMonth = calendar.component(.month, from: end)
        let endDay = calendar.component(.day, from: end)
        if startMonth == endMonth {
            return "\(startMonth)月\(startDay)日–\(endDay)日"
        }
        return "\(startMonth)月\(startDay)日–\(endMonth)月\(endDay)日"
    }

    private static func inferredWeekFocus(
        days: [String],
        entriesByDay: [String: [TrainingScheduleMonthContent.Entry]],
        supersededIDs: Set<UUID>
    ) -> String? {
        let upperMarkers = ["上肢", "胸", "背", "肩", "二头", "三头", "手臂", "推", "拉"]
        let lowerMarkers = ["下肢", "腿", "臀", "深蹲", "硬拉", "小腿"]
        var upperCount = 0
        var lowerCount = 0
        var otherStrengthCount = 0

        for day in days {
            for entry in entriesByDay[day] ?? [] {
                let rawTitle: String
                switch entry {
                case .session(let session, let linked):
                    guard session.status != .discarded else { continue }
                    let isCardio = linked.flatMap { CardioWorkoutPresentation.plan($0) } != nil
                        || CardioWorkoutPresentation.symbol(name: session.templateName, muscle: "心肺", equipment: "", unit: .second) != nil
                    if isCardio { continue }
                    rawTitle = session.templateName
                case .jumpRope:
                    continue
                case .arrangement(let schedule):
                    guard !supersededIDs.contains(schedule.id), schedule.status != .skipped else { continue }
                    let isCardio = CardioWorkoutPresentation.plan(schedule) != nil
                        || schedule.jumpRopePlan != nil
                        || schedule.templateName.contains("跳绳")
                        || CardioWorkoutPresentation.symbol(name: schedule.templateName, muscle: "心肺", equipment: "", unit: .second) != nil
                    if isCardio { continue }
                    rawTitle = schedule.templateName
                }
                let isUpper = upperMarkers.contains { rawTitle.contains($0) }
                let isLower = lowerMarkers.contains { rawTitle.contains($0) }
                if isUpper && !isLower { upperCount += 1 }
                else if isLower && !isUpper { lowerCount += 1 }
                else { otherStrengthCount += 1 }
            }
        }

        if upperCount >= 2 && lowerCount == 0 && otherStrengthCount == 0 { return "上肢周" }
        if lowerCount >= 2 && upperCount == 0 && otherStrengthCount == 0 { return "下肢周" }
        return nil
    }

    static func statusMark(
        feedback: TrainingDayFeedback,
        progress: TrainingWorkSetProgress?,
        completionVerified: Bool
    ) -> PeakStatusMark.State {
        if feedback.isPartial, let fraction = progress?.completionFraction {
            return .partial(fraction: fraction)
        }
        if feedback.tone == .green && completionVerified { return .completed }
        if feedback.tone == .green && !completionVerified { return .unverified }
        if feedback.tone == .purple { return .inProgress }
        if feedback.tone == .gray { return .skipped }
        return .planned
    }

    static func accentTone(
        feedback: TrainingDayFeedback,
        isCardio: Bool,
        completionVerified: Bool
    ) -> PeakAccentRowCard.AccentTone {
        if feedback.tone == .gray { return .skipped }
        if feedback.tone == .green && completionVerified && !feedback.isPartial { return .completed }
        if feedback.tone == .purple || feedback.isPartial { return .strength }
        return isCardio ? .cardio : .strength
    }
}
