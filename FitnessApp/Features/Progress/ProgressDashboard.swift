import Charts
import SwiftUI

// MARK: - Pure Presentation Helpers (Unit-Tested)

enum ProgressTimeWindow: String, CaseIterable, Identifiable {
    case fourWeeks = "近 4 周"
    case threeMonths = "近 3 月"
    case all = "全部"

    var id: String { rawValue }

    func cutoffDate(reference: Date, calendar: Calendar = .current) -> Date? {
        let day = calendar.startOfDay(for: reference)
        switch self {
        case .fourWeeks:
            return calendar.date(byAdding: .day, value: -27, to: day)
        case .threeMonths:
            return calendar.date(byAdding: .day, value: -89, to: day)
        case .all:
            return nil
        }
    }
}

struct ProgressMusclePickerSection: Identifiable {
    let muscle: String
    let items: [ProgressProjection.Performance]
    let comparableCount: Int
    let latestExerciseName: String?
    let latestDate: Date?

    var id: String { muscle }
    var totalCount: Int { items.count }
}

enum ProgressDashboardPresentation {
    /// Converts the 7 weekly projection days into `PeakCalendarDayItem`s so `PeakCalendarStreakRun`
    /// renders unbroken streak ribbons across month boundaries (e.g. Nov 30 -> Dec 3).
    static func weekRibbonItems(
        days: [ProgressProjection.Day],
        asOf: Date = .now,
        calendar: Calendar = .current
    ) -> [PeakCalendarDayItem] {
        days.map { day in
            var dots: [PeakCalendarDot] = []
            let completedDots = min(2, max(0, day.completed))
            dots.append(contentsOf: repeatElement(.completed, count: completedDots))
            if dots.count < 2 && (day.planned > 0 || day.inProgress > 0) {
                dots.append(.planned)
            }
            return PeakCalendarDayItem(
                localDay: TrainingLocalDate.key(day.date, timeZone: calendar.timeZone),
                dayNumber: calendar.component(.day, from: day.date),
                isInDisplayedMonth: true,
                isToday: calendar.isDate(day.date, inSameDayAs: asOf),
                isSelected: false,
                dots: dots
            )
        }
    }

    static func weekStatusText(
        days: [ProgressProjection.Day],
        completedCount: Int,
        plannedCount: Int,
        completedPlans: Int
    ) -> String {
        if plannedCount > 0 && completedPlans >= plannedCount {
            return completedCount > completedPlans
                ? "计划全达成 · 共 \(completedCount) 场"
                : "本周计划全部达成"
        }
        let activeDays = days.filter { $0.completed > 0 }.count
        if activeDays == 0 {
            return completedCount == 0 ? "本周暂无完成记录" : "共 \(completedCount) 场"
        }
        return "已练 \(activeDays) 天 · 共 \(completedCount) 场"
    }

    static func isWeekPlanCompleted(plannedCount: Int, completedPlans: Int) -> Bool {
        plannedCount > 0 && completedPlans >= plannedCount
    }

    static func isBreakthrough(points: [ProgressProjection.Point]) -> Bool {
        guard points.count > 1, let first = points.first, let last = points.last else { return false }
        return last.value - first.value > 0
    }

    static func deltaValue(points: [ProgressProjection.Point]) -> Double? {
        guard points.count > 1, let first = points.first, let last = points.last else { return nil }
        return last.value - first.value
    }

    static func nearestPoint(
        to targetDate: Date,
        in points: [ProgressProjection.Point]
    ) -> ProgressProjection.Point? {
        points.min { lhs, rhs in
            abs(lhs.date.timeIntervalSince(targetDate)) < abs(rhs.date.timeIntervalSince(targetDate))
        }
    }

    static func paddedDomain(values: [Double], minimumPadding: Double) -> ClosedRange<Double> {
        guard let minVal = values.min(), let maxVal = values.max() else {
            return 0...(minimumPadding * 2)
        }
        let span = maxVal - minVal
        let pad = max(minimumPadding, span * 0.22)
        return (minVal - pad)...(maxVal + pad)
    }

    static func bodySourceLabel(for point: ProgressProjection.Point) -> String? {
        if point.evidence.detail.hasPrefix("手工记录") { return "手工记录" }
        if point.evidence.detail.hasPrefix("健康数据") { return "健康数据" }
        return nil
    }

    static func conciseWeekRange(days: [ProgressProjection.Day], calendar: Calendar = .current) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        let fm = calendar.component(.month, from: first.date)
        let fd = calendar.component(.day, from: first.date)
        let lm = calendar.component(.month, from: last.date)
        let ld = calendar.component(.day, from: last.date)
        return fm == lm ? "\(fm)/\(fd)–\(ld)" : "\(fm)/\(fd)–\(lm)/\(ld)"
    }

    static func shortMonthDay(_ date: Date, calendar: Calendar = .current) -> String {
        "\(calendar.component(.month, from: date))/\(calendar.component(.day, from: date))"
    }

    static func shortDateWithYearIfNeeded(
        _ date: Date,
        reference: Date = .now,
        calendar: Calendar = .current
    ) -> String {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let refYear = calendar.component(.year, from: reference)
        let diff = abs(calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: reference)
        ).day ?? 0)
        if year != refYear || diff > 60 {
            return "\(year)/\(month)/\(day)"
        }
        return "\(month)/\(day)"
    }

    static func compactDuration(_ seconds: Double?) -> (value: String, unit: String) {
        guard let seconds else { return ("—", "分") }
        let value = Int(seconds)
        if value < 60 { return (String(value), "秒") }
        if seconds >= 600 { return (String(Int((seconds / 60.0).rounded())), "分") }
        if value % 60 == 0 { return (String(value / 60), "分") }
        return ("\(value / 60):\(String(format: "%02d", value % 60))", "分:秒")
    }

    static func durationCategoryTitle(_ id: String) -> String {
        if id.hasPrefix("混合") { return "混合用时" }
        if id.hasPrefix("力量") { return "力量用时" }
        if id.hasPrefix("有氧") { return "有氧用时" }
        if id.hasPrefix("跳绳") { return "跳绳用时" }
        return id.replacingOccurrences(of: "时长", with: "用时")
    }

    static func oneDecimal(_ value: Double) -> String {
        String(format: "%.1f", value)
    }

    static func muscleCounts(from workSets: [ProgressProjection.WorkSet]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for set in workSets {
            for group in set.groups {
                counts[group, default: 0] += 1
            }
        }
        return counts
    }

    static func sortedRecordedMuscles(
        groups: [String],
        counts: [String: Int]
    ) -> [String] {
        groups
            .filter { counts[$0, default: 0] > 0 }
            .sorted { left, right in
                let a = counts[left, default: 0]
                let b = counts[right, default: 0]
                return a == b ? left < right : a > b
            }
    }

    static func conciseBasisLine(for exercise: ProgressProjection.Performance) -> String {
        let firstLine = exercise.basis.components(separatedBy: "\n").first ?? exercise.basis
        return firstLine.replacingOccurrences(of: "第 1 常规组", with: "第 1 组")
    }

    static func filterPoints(
        _ points: [ProgressProjection.Point],
        window: ProgressTimeWindow,
        reference: Date,
        bodyDays: [Date] = [],
        calendar: Calendar = .current
    ) -> [ProgressProjection.Point] {
        switch window {
        case .all:
            return points
        case .fourWeeks:
            if let first = bodyDays.first, let last = bodyDays.last {
                return points.filter { $0.date >= first && $0.date <= last }
            }
            guard let cutoff = window.cutoffDate(reference: reference, calendar: calendar) else { return points }
            let upper = calendar.startOfDay(for: reference)
            return points.filter { $0.date >= cutoff && $0.date <= upper }
        case .threeMonths:
            guard let cutoff = window.cutoffDate(reference: reference, calendar: calendar) else { return points }
            let upper = bodyDays.last ?? calendar.startOfDay(for: reference)
            return points.filter { $0.date >= cutoff && $0.date <= upper }
        }
    }

    static func filterSessions(
        _ sessions: [ProgressProjection.SessionSummary],
        window: ProgressTimeWindow,
        reference: Date,
        bodyDays: [Date] = [],
        calendar: Calendar = .current
    ) -> [ProgressProjection.SessionSummary] {
        switch window {
        case .all:
            return sessions
        case .fourWeeks:
            if let first = bodyDays.first, let last = bodyDays.last {
                return sessions.filter { $0.date >= first && $0.date <= last }
            }
            guard let cutoff = window.cutoffDate(reference: reference, calendar: calendar) else { return sessions }
            let upper = calendar.startOfDay(for: reference)
            return sessions.filter { $0.date >= cutoff && $0.date <= upper }
        case .threeMonths:
            guard let cutoff = window.cutoffDate(reference: reference, calendar: calendar) else { return sessions }
            let upper = bodyDays.last ?? calendar.startOfDay(for: reference)
            return sessions.filter { $0.date >= cutoff && $0.date <= upper }
        }
    }

    static func sortedPerformances(
        _ items: [ProgressProjection.Performance],
        recentCutoff: Date?
    ) -> [ProgressProjection.Performance] {
        func priorityRank(_ item: ProgressProjection.Performance) -> Int {
            guard item.unavailable == nil else { return 0 }
            let recentCount: Int = if let cutoff = recentCutoff {
                item.points.filter { $0.date >= cutoff }.count
            } else {
                item.points.count
            }
            if recentCount >= 2 { return 3 }
            if recentCount == 1 { return 2 }
            return 1
        }
        return items.sorted { lhs, rhs in
            let lr = priorityRank(lhs)
            let rr = priorityRank(rhs)
            if lr != rr { return lr > rr }
            switch (lhs.latestDate, rhs.latestDate) {
            case let (ld?, rd?) where ld != rd:
                return ld > rd
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                break
            }
            if lhs.recentSessions.count != rhs.recentSessions.count {
                return lhs.recentSessions.count > rhs.recentSessions.count
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    static func muscleCategorySections(
        _ items: [ProgressProjection.Performance],
        recentCutoff: Date?
    ) -> [ProgressMusclePickerSection] {
        let grouped = Dictionary(grouping: items) { item -> String in
            let muscle = item.primaryMuscle.trimmingCharacters(in: .whitespacesAndNewlines)
            return muscle.isEmpty ? "其他" : muscle
        }
        let canonical = MuscleCoverageService.groups
        let extras = grouped.keys
            .filter { !canonical.contains($0) && $0 != "其他" }
            .sorted()
        let orderedKeys = canonical + extras + ["其他"]
        return orderedKeys.compactMap { muscle -> ProgressMusclePickerSection? in
            guard let bucket = grouped[muscle], !bucket.isEmpty else { return nil }
            let sorted = sortedPerformances(bucket, recentCutoff: recentCutoff)
            let comparableCount = sorted.filter { $0.unavailable == nil }.count
            let latest = bucket.max { lhs, rhs in
                switch (lhs.latestDate, rhs.latestDate) {
                case let (ld?, rd?):
                    if ld != rd { return ld < rd }
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedDescending
                case (nil, _?):
                    return true
                default:
                    return false
                }
            }
            return ProgressMusclePickerSection(
                muscle: muscle,
                items: sorted,
                comparableCount: comparableCount,
                latestExerciseName: latest?.name,
                latestDate: latest?.latestDate
            )
        }
    }
}

// MARK: - Root Dashboard View (Flat Named Subviews for Shallow Release Type Tree)

struct ProgressDashboard: View {
    let progress: ProgressProjection

    @State private var bodyMode = false
    @State private var selectedExerciseID: UUID?
    @State private var performanceWindow: ProgressTimeWindow = .fourWeeks
    @State private var showExercisePicker = false
    @State private var detail: ProgressEvidenceDetail?
    @State private var barsRevealed = CloudSyncRuntime.isUITesting

    @Namespace private var modeSegmentNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var referenceDate: Date {
        progress.bodyDays.last ?? .now
    }

    private var recentCutoff: Date? {
        progress.bodyDays.first ?? ProgressTimeWindow.fourWeeks.cutoffDate(reference: referenceDate)
    }

    private var selectedExercise: ProgressProjection.Performance? {
        if let selectedExerciseID,
           let match = progress.performances.first(where: { $0.id == selectedExerciseID }) {
            return match
        }
        let fourWeekCount: (ProgressProjection.Performance) -> Int = { item in
            ProgressDashboardPresentation.filterPoints(
                item.points,
                window: .fourWeeks,
                reference: referenceDate,
                bodyDays: progress.bodyDays
            ).count
        }
        return progress.performances.first(where: { $0.unavailable == nil && fourWeekCount($0) >= 2 })
            ?? progress.performances.first(where: { $0.unavailable == nil && fourWeekCount($0) >= 1 })
            ?? progress.performances.first(where: { $0.unavailable == nil })
            ?? progress.performances.first
    }

    private func performancePoints(_ exercise: ProgressProjection.Performance) -> [ProgressProjection.Point] {
        ProgressDashboardPresentation.filterPoints(
            exercise.points,
            window: performanceWindow,
            reference: referenceDate,
            bodyDays: progress.bodyDays
        )
    }

    private func performanceSessions(_ exercise: ProgressProjection.Performance) -> [ProgressProjection.SessionSummary] {
        ProgressDashboardPresentation.filterSessions(
            exercise.recentSessions,
            window: performanceWindow,
            reference: referenceDate,
            bodyDays: progress.bodyDays
        )
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                ProgressHeaderBlock(
                    bodyMode: $bodyMode,
                    progress: progress,
                    namespace: modeSegmentNamespace
                )

                if bodyMode {
                    ProgressBodyModeStack(
                        progress: progress,
                        onOpenWeightSource: openWeightSource,
                        onOpenMeanWeight: openWeightMeanDetails,
                        onOpenCoverage: openCoverageDetails,
                        onOpenWaist: openWaistDetails,
                        onOpenBodyFat: openBodyFatDetails
                    )
                    .transition(.opacity)
                } else {
                    ProgressTrainingModeStack(
                        progress: progress,
                        selectedExercise: selectedExercise,
                        selectedPoints: selectedExercise.map(performancePoints) ?? [],
                        selectedWindowSessions: selectedExercise.map(performanceSessions) ?? [],
                        performanceWindow: performanceWindow,
                        referenceDate: referenceDate,
                        barsRevealed: barsRevealed || reduceMotion,
                        onOpenPicker: { showExercisePicker = true },
                        onChangeWindow: { performanceWindow = $0 },
                        onOpenDay: openDayDetails,
                        onOpenExecution: openExecutionDetails,
                        onOpenWorkSets: openWorkSetDetails,
                        onOpenDuration: openDurationDetails,
                        onOpenMuscle: openMuscleDetails,
                        onOpenAllMuscles: openAllMuscleDetails,
                        onOpenPerformance: openPerformanceDetails
                    )
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.top, 6)
            .padding(.bottom, 24)
        }
        .sprintPage()
        .buttonStyle(.plain)
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: bodyMode)
        .onAppear {
            guard !barsRevealed else { return }
            if reduceMotion || CloudSyncRuntime.isUITesting {
                barsRevealed = true
            } else {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.84)) {
                    barsRevealed = true
                }
            }
        }
        .sheet(item: $detail) { value in
            ProgressEvidenceSheet(detail: value) { detail = nil }
        }
        .sheet(isPresented: $showExercisePicker) {
            ProgressExercisePickerSheet(
                performances: progress.performances,
                selectedID: selectedExercise?.id,
                recentCutoff: recentCutoff,
                referenceDate: referenceDate,
                onSelect: { id in
                    selectedExerciseID = id
                    showExercisePicker = false
                },
                onClose: { showExercisePicker = false }
            )
        }
    }

    // MARK: - Evidence Routing

    private func show(_ title: String, _ explanation: String, _ rows: [ProgressEvidence]) {
        detail = ProgressEvidenceDetail(title: title, explanation: explanation, rows: rows)
    }

    private func openDayDetails(_ day: ProgressProjection.Day) {
        show("当天记录", "当天实际训练与待练安排。", day.entries)
    }

    private func openExecutionDetails() {
        show(
            "本周执行来源",
            "共 \(progress.completedCount) 场实际记录（其中 \(progress.unplannedCount) 场为临时加练）。",
            progress.days.flatMap(\.entries)
        )
    }

    private func openWorkSetDetails() {
        show("实际工作组", "本周已完成场次的非热身力量组统计。", progress.workSets.map(\.evidence))
    }

    private func openDurationDetails() {
        let rows = progress.durations.flatMap { duration in
            [ProgressEvidence(
                id: duration.id,
                title: duration.id,
                detail: "\(duration.seconds.map { ProgressProjection.durationLabel($0) } ?? "未记录") · \(duration.missing) 场此口径缺失"
            )] + duration.rows.map {
                ProgressEvidence(id: duration.id + $0.id, title: $0.title, detail: $0.detail, sessionID: $0.sessionID)
            }
        }
        show("训练时长来源", "按力量、混合、有氧与跳绳分类统计已完成场次时长。", rows)
    }

    private func openMuscleDetails(_ group: String) {
        let matching = progress.workSets.filter { $0.groups.contains(group) }.map(\.evidence)
        show("\(group) · 工作组来源", "本周归属\(group)的已完成工作组明细。", matching)
    }

    private func openAllMuscleDetails() {
        let counts = ProgressDashboardPresentation.muscleCounts(from: progress.workSets)
        let recorded = ProgressDashboardPresentation.sortedRecordedMuscles(groups: progress.muscleGroups, counts: counts)
        let rows = recorded.flatMap { group in
            let matching = progress.workSets.filter { $0.groups.contains(group) }
            return [ProgressEvidence(id: group, title: "\(group) · \(matching.count) 组", detail: "同组可对应多个肌群")]
                + matching.map {
                    ProgressEvidence(
                        id: group + $0.id.uuidString,
                        title: $0.evidence.title,
                        detail: $0.evidence.detail,
                        sessionID: $0.sessionID
                    )
                }
        }
        show("全部肌群与来源", "本周已记录肌群与工作组明细。", rows)
    }

    private func openPerformanceDetails(_ exercise: ProgressProjection.Performance) {
        let points = performancePoints(exercise)
        let baseSources: [ProgressEvidence] = if exercise.unavailable != nil {
            exercise.evidence
        } else if points.isEmpty {
            Array(exercise.points.suffix(1)).map(\.evidence)
        } else {
            points.map(\.evidence)
        }
        let sessionRows: [ProgressEvidence] = {
            guard !exercise.recentSessions.isEmpty else { return [] }
            if exercise.unavailable != nil {
                return exercise.recentSessions.reversed().map { session in
                    let dateText = session.date.formatted(date: .abbreviated, time: .omitted)
                    return ProgressEvidence(
                        id: "raw-session-\(session.sessionID.uuidString)",
                        title: "\(dateText) · 顶组 \(session.topSetLabel)",
                        detail: "\(session.setCount) 组 · \(session.compactSetsLine)\n原始实测参考（未参与跨口径比较）",
                        sessionID: session.sessionID
                    )
                }
            }
            guard exercise.recentSessions.count > 1 else { return [] }
            let includedSessionIDs = Set(baseSources.compactMap(\.sessionID))
            let extras = exercise.recentSessions.reversed().filter { !includedSessionIDs.contains($0.sessionID) }
            guard !extras.isEmpty else { return [] }
            return [ProgressEvidence(
                id: "other-sessions-header",
                title: "其他历史实测场次（\(extras.count) 场）",
                detail: "与当前可比口径不同或超出所选时间窗，仅供查看原训练记录。"
            )] + extras.map { session in
                let dateText = session.date.formatted(date: .abbreviated, time: .omitted)
                return ProgressEvidence(
                    id: "raw-session-\(session.sessionID.uuidString)",
                    title: "\(dateText) · 顶组 \(session.topSetLabel)",
                    detail: "\(session.setCount) 组 · \(session.compactSetsLine)",
                    sessionID: session.sessionID
                )
            }
        }()
        let windowNote = points.isEmpty && exercise.unavailable == nil
            ? "\(performanceWindow.rawValue)暂无可比记录。"
            : "\(performanceWindow.rawValue)同器械、同负重的第 1 组次数变化。"
        show("动作表现来源", "\(exercise.basis)\n\(exercise.unavailable ?? windowNote)", baseSources + sessionRows)
    }

    private func openWeightSource() {
        let rows = progress.weights.isEmpty
            ? progress.latestWeight.map { [$0.evidence] } ?? []
            : progress.weights.map(\.evidence)
        show("体重实测来源", "按每日实测代表值绘制，手工记录优先。", rows)
    }

    private func openWeightMeanDetails() {
        let current = progress.currentWeight
        let previous = progress.previousWeight
        let rows = [ProgressEvidence(
            id: "current",
            title: "本期 7 自然日 · \(current.points.count)/7 天",
            detail: "\(current.start.formatted(date: .abbreviated, time: .omitted)) 起，均值 \(current.mean.map { ProgressDashboardPresentation.oneDecimal($0) + " kg" } ?? "未知")"
        )]
            + current.points.map(\.evidence)
            + [ProgressEvidence(
                id: "previous",
                title: "前期 7 自然日 · \(previous.points.count)/7 天",
                detail: "\(previous.start.formatted(date: .abbreviated, time: .omitted)) 起，均值 \(previous.mean.map { ProgressDashboardPresentation.oneDecimal($0) + " kg" } ?? "未知")"
            )]
            + previous.points.map(\.evidence)
        show("自然日均重与记录日期", "本期与前期各 7 个自然日的实测体重均值对比。", rows)
    }

    private func openCoverageDetails() {
        let rows = progress.bodyDays.suffix(7).map { date -> ProgressEvidence in
            progress.weights.first { $0.date == date }?.evidence
                ?? ProgressEvidence(
                    id: date.description,
                    title: date.formatted(date: .abbreviated, time: .omitted),
                    detail: "当天暂无有效体重记录。"
                )
        }
        show("近 7 日记录", "近 7 个自然日的每日体重记录状态。", rows)
    }

    private func openWaistDetails() {
        show("腰围实测", "最近两次有效腰围记录。", progress.waist.map(\.evidence))
    }

    private func openBodyFatDetails() {
        show("体脂记录", "最近一次有效体脂实测记录。", progress.bodyFat.map { [$0.evidence] } ?? [])
    }
}

// MARK: - Top Glass Action Bar, Editorial Header & Spring Segmented Switcher

private struct ProgressHeaderBlock: View {
    @Binding var bodyMode: Bool
    let progress: ProgressProjection
    let namespace: Namespace.ID

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var subtitleText: String {
        bodyMode ? "近 4 周 · 实测" : ProgressDashboardPresentation.conciseWeekRange(days: progress.days)
    }

    private var trailingHighlight: String? {
        if bodyMode {
            return progress.weights.isEmpty ? nil : "\(progress.weights.count)"
        }
        return progress.plannedCount > 0 ? "\(progress.completedPlans)" : "\(progress.completedCount)"
    }

    private var trailingSuffix: String? {
        if bodyMode {
            return progress.weights.isEmpty ? nil : "条实测"
        }
        return progress.plannedCount > 0 ? "/ \(progress.plannedCount) 练" : "次完成"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                topGlassControls
            }
            .padding(.bottom, 2)

            PeakEditorialHeader(
                title: "进展",
                subtitle: subtitleText,
                trailingHighlight: trailingHighlight,
                trailingSuffix: trailingSuffix
            )

            segmentedControl
                .padding(.top, 14)
        }
    }

    @ViewBuilder
    private var topGlassControls: some View {
        if bodyMode {
            HStack(spacing: 0) {
                NavigationLink {
                    BodyMeasurementsView().legacyTrainingScreen()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.ink)
                        .frame(width: AppTheme.minimumTouchTarget, height: AppTheme.minimumTouchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("记录与查看身体数据")
                .accessibilityIdentifier("进展-身体录入")

                Rectangle()
                    .fill(AppTheme.line)
                    .frame(width: 0.5, height: 18)
                    .accessibilityHidden(true)

                moreMenuButton
            }
            .floatingGlassSurface(cornerRadius: 22)
        } else {
            moreMenuButton
                .floatingGlassSurface(cornerRadius: 22)
        }
    }

    private var moreMenuButton: some View {
        Menu {
            NavigationLink("训练历史") { HistoryView().legacyTrainingScreen() }
            NavigationLink("身体记录与录入") { BodyMeasurementsView().legacyTrainingScreen() }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(AppTheme.ink)
                .frame(width: AppTheme.minimumTouchTarget, height: AppTheme.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("进展更多入口")
        .accessibilityIdentifier("进展-更多")
    }

    private var segmentedControl: some View {
        HStack(spacing: 0) {
            segmentButton(title: "训练", isBody: false, identifier: "进展-训练")
            segmentButton(title: "身体", isBody: true, identifier: "进展-身体")
        }
        .padding(3)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func segmentButton(title: String, isBody: Bool, identifier: String) -> some View {
        let selected = bodyMode == isBody
        return Button {
            guard bodyMode != isBody else { return }
            if reduceMotion || CloudSyncRuntime.isUITesting {
                bodyMode = isBody
            } else {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                    bodyMode = isBody
                }
            }
        } label: {
            Text(title)
                .font(AppTheme.Typography.body)
                .foregroundStyle(selected ? .white : AppTheme.secondaryText)
                .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTouchTarget)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(AppTheme.ink)
                            .matchedGeometryEffect(id: "progressModeIndicator", in: namespace)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Training Mode Stack (P1-B: Light Execution -> Carbon Muscle Studio -> Light Curve)

private struct ProgressTrainingModeStack: View {
    let progress: ProgressProjection
    let selectedExercise: ProgressProjection.Performance?
    let selectedPoints: [ProgressProjection.Point]
    let selectedWindowSessions: [ProgressProjection.SessionSummary]
    let performanceWindow: ProgressTimeWindow
    let referenceDate: Date
    let barsRevealed: Bool
    let onOpenPicker: () -> Void
    let onChangeWindow: (ProgressTimeWindow) -> Void
    let onOpenDay: (ProgressProjection.Day) -> Void
    let onOpenExecution: () -> Void
    let onOpenWorkSets: () -> Void
    let onOpenDuration: () -> Void
    let onOpenMuscle: (String) -> Void
    let onOpenAllMuscles: () -> Void
    let onOpenPerformance: (ProgressProjection.Performance) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ProgressWeeklyExecutionCard(
                progress: progress,
                barsRevealed: barsRevealed,
                onOpenDay: onOpenDay,
                onOpenExecution: onOpenExecution,
                onOpenWorkSets: onOpenWorkSets,
                onOpenDuration: onOpenDuration
            )

            ProgressMuscleStudioCard(
                progress: progress,
                barsRevealed: barsRevealed,
                onSelectMuscle: onOpenMuscle,
                onOpenAllMuscles: onOpenAllMuscles
            )

            ProgressPerformanceCard(
                selectedExercise: selectedExercise,
                points: selectedPoints,
                windowSessions: selectedWindowSessions,
                window: performanceWindow,
                referenceDate: referenceDate,
                onOpenPicker: onOpenPicker,
                onChangeWindow: onChangeWindow,
                onOpenDetails: onOpenPerformance
            )
        }
    }
}

private struct ProgressWeeklyExecutionCard: View {
    let progress: ProgressProjection
    let barsRevealed: Bool
    let onOpenDay: (ProgressProjection.Day) -> Void
    let onOpenExecution: () -> Void
    let onOpenWorkSets: () -> Void
    let onOpenDuration: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var kpiFontSize: CGFloat = 24

    private var ribbonItems: [PeakCalendarDayItem] {
        ProgressDashboardPresentation.weekRibbonItems(days: progress.days)
    }

    private var isAllDone: Bool {
        ProgressDashboardPresentation.isWeekPlanCompleted(
            plannedCount: progress.plannedCount,
            completedPlans: progress.completedPlans
        )
    }

    private var primaryDuration: ProgressProjection.Duration? {
        progress.durations.first { $0.id.hasPrefix("混合") && $0.seconds != nil }
            ?? progress.durations.first { $0.seconds != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    Text("本周执行")
                        .font(AppTheme.Typography.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.eyebrowText)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    statusTrailing
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("本周执行")
                        .font(AppTheme.Typography.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.eyebrowText)
                        .accessibilityAddTraits(.isHeader)
                    statusTrailing
                }
            }

            if progress.plannedCount > 0 {
                segmentedProgressTrack
                    .padding(.top, 11)
            }

            weekRibbon
                .padding(.top, 14)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("进展-周历")

            Rectangle()
                .fill(AppTheme.line)
                .frame(height: 0.5)
                .padding(.vertical, 13)
                .accessibilityHidden(true)

            kpiRow
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 17)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
        )
    }

    @ViewBuilder
    private var statusTrailing: some View {
        if isAllDone {
            Text("100% 达成")
                .font(AppTheme.Typography.caption.weight(.bold))
                .foregroundStyle(AppTheme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(AppTheme.ink, in: Capsule())
        } else {
            Text(ProgressDashboardPresentation.weekStatusText(
                days: progress.days,
                completedCount: progress.completedCount,
                plannedCount: progress.plannedCount,
                completedPlans: progress.completedPlans
            ))
            .font(AppTheme.Typography.caption)
            .foregroundStyle(AppTheme.secondaryText)
        }
    }

    private var segmentedProgressTrack: some View {
        let total = max(1, min(progress.plannedCount, 10))
        let ratio = progress.plannedCount > 10
            ? Int((Double(progress.completedPlans) / Double(progress.plannedCount) * Double(total)).rounded())
            : progress.completedPlans
        let filled = barsRevealed ? min(total, max(0, ratio)) : 0
        return HStack(spacing: 5) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index < filled ? AppTheme.ink : AppTheme.line)
                    .frame(height: 4.5)
                    .animation(
                        .spring(response: 0.42, dampingFraction: 0.82).delay(Double(index) * 0.045),
                        value: barsRevealed
                    )
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var weekRibbon: some View {
        let items = ribbonItems
        let runs = PeakCalendarStreakRun.runs(in: items)
        let labels = ["一", "二", "三", "四", "五", "六", "日"]

        if typeSize.isAccessibilitySize {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(progress.days.enumerated()), id: \.element.id) { index, day in
                        dayCell(day: day, item: items[index], weekday: labels[index % 7])
                            .frame(width: 58)
                    }
                }
            }
        } else {
            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(labels, id: \.self) { label in
                        Text(label)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(AppTheme.secondaryText)
                            .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)

                HStack(spacing: 0) {
                    ForEach(Array(progress.days.enumerated()), id: \.element.id) { index, day in
                        dayButton(day: day, item: items[index])
                    }
                }
                .background(alignment: .topLeading) {
                    GeometryReader { geo in
                        let colWidth = geo.size.width / 7.0
                        ForEach(Array(runs.enumerated()), id: \.offset) { _, run in
                            let inset: CGFloat = 5
                            Capsule()
                                .fill(AppTheme.elevatedSurface)
                                .frame(
                                    width: max(0, CGFloat(run.length) * colWidth - inset * 2),
                                    height: 28
                                )
                                .offset(x: CGFloat(run.startColumn) * colWidth + inset, y: 2)
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
        }
    }

    private func dayCell(day: ProgressProjection.Day, item: PeakCalendarDayItem, weekday: String) -> some View {
        VStack(spacing: 4) {
            Text(weekday)
                .font(AppTheme.Typography.caption)
                .foregroundStyle(AppTheme.secondaryText)
                .accessibilityHidden(true)
            dayButton(day: day, item: item)
        }
    }

    private func dayButton(day: ProgressProjection.Day, item: PeakCalendarDayItem) -> some View {
        Button { onOpenDay(day) } label: {
            VStack(spacing: 5) {
                Text("\(item.dayNumber)")
                    .font(.system(size: 14, weight: item.isToday ? .bold : (item.hasActivity ? .semibold : .regular)))
                    .monospacedDigit()
                    .foregroundStyle(item.isToday || item.hasActivity ? AppTheme.ink : AppTheme.subtleMark)
                    .frame(width: 30, height: 30)
                    .background(item.isToday ? AppTheme.accent : .clear, in: Circle())

                HStack(spacing: 3) {
                    ForEach(Array(item.dots.enumerated()), id: \.offset) { _, dot in
                        Circle()
                            .fill(dot == .completed ? AppTheme.ink : AppTheme.plannedDot)
                            .frame(
                                width: item.dots.count > 1 ? 3.5 : 4,
                                height: item.dots.count > 1 ? 3.5 : 4
                            )
                    }
                }
                .frame(height: 5)
            }
            .padding(.top, 1)
            .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "\(day.date.formatted(date: .abbreviated, time: .omitted))，\(day.completed) 场已完成，\(day.inProgress) 场进行中，\(day.planned) 项安排"
        )
    }

    @ViewBuilder
    private var kpiRow: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                executionKPI
                workSetsKPI
                durationKPI
            }
        } else {
            HStack(alignment: .center, spacing: 0) {
                executionKPI
                    .frame(maxWidth: .infinity, alignment: .leading)
                verticalDivider
                workSetsKPI
                    .padding(.leading, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                verticalDivider
                durationKPI
                    .padding(.leading, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var verticalDivider: some View {
        Rectangle()
            .fill(AppTheme.line)
            .frame(width: 0.5, height: 28)
            .accessibilityHidden(true)
    }

    private var executionKPI: some View {
        Button(action: onOpenExecution) {
            VStack(alignment: .leading, spacing: 3) {
                Text(progress.plannedCount > 0 ? "完成计划" : "实际完成")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(progress.plannedCount > 0 ? progress.completedPlans : progress.completedCount)")
                        .font(.system(size: kpiFontSize, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.ink)
                        .contentTransition(.numericText())
                    Text(progress.plannedCount > 0 ? "/ \(progress.plannedCount)" : "次")
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }
            .frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("进展-本周执行")
        .accessibilityLabel(
            progress.plannedCount > 0
                ? "本周实际 \(progress.completedCount) 次，安排 \(progress.completedPlans) / \(progress.plannedCount) 项完成"
                : "本周实际 \(progress.completedCount) 次，当前没有安排"
        )
    }

    private var workSetsKPI: some View {
        Button(action: onOpenWorkSets) {
            VStack(alignment: .leading, spacing: 3) {
                Text("工作组")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(progress.workSets.count)")
                        .font(.system(size: kpiFontSize, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.ink)
                        .contentTransition(.numericText())
                    Text("组")
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }
            .frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("进展-工作组")
        .accessibilityLabel("\(progress.workSets.count) 个实际工作组，查看来源")
    }

    private var durationKPI: some View {
        let display = ProgressDashboardPresentation.compactDuration(primaryDuration?.seconds)
        let title = primaryDuration.map { ProgressDashboardPresentation.durationCategoryTitle($0.id) } ?? "训练用时"
        return Button(action: onOpenDuration) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(display.value)
                        .font(.system(size: kpiFontSize, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .contentTransition(.numericText())
                    Text(display.unit)
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }
            .frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("进展-时长")
        .accessibilityLabel("分口径训练时长，查看来源")
    }
}

// MARK: - Signature P1-B Matte Carbon Darkroom Muscle Stage (Registered PR-01 Specialized Module)

private struct ProgressMuscleStudioCard: View {
    let progress: ProgressProjection
    let barsRevealed: Bool
    let onSelectMuscle: (String) -> Void
    let onOpenAllMuscles: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let counts = ProgressDashboardPresentation.muscleCounts(from: progress.workSets)
        let recorded = ProgressDashboardPresentation.sortedRecordedMuscles(groups: progress.muscleGroups, counts: counts)
        let maxCount = recorded.first.flatMap { counts[$0] } ?? 0

        VStack(alignment: .leading, spacing: 14) {
            headerRow(topGroup: recorded.first, totalGroups: recorded.count)

            if typeSize.isAccessibilitySize {
                VStack(spacing: 16) {
                    muscleFigure(counts: counts, height: 164)
                    muscleList(recorded: recorded, counts: counts, maxCount: maxCount)
                }
            } else {
                HStack(alignment: .center, spacing: 18) {
                    muscleFigure(counts: counts, height: 158)
                        .frame(width: 164)
                    muscleList(recorded: recorded, counts: counts, maxCount: maxCount)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .background(
            AppTheme.carbonStageGradient,
            in: RoundedRectangle(cornerRadius: AppTheme.heroCardCornerRadius, style: .continuous)
        )
    }

    @ViewBuilder
    private func headerRow(topGroup: String?, totalGroups: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 8) {
                titleCluster(topGroup: topGroup)
                Spacer(minLength: 6)
                allMusclesButton(totalGroups: totalGroups)
            }
            VStack(alignment: .leading, spacing: 6) {
                titleCluster(topGroup: topGroup)
                allMusclesButton(totalGroups: totalGroups)
            }
        }
    }

    private func titleCluster(topGroup: String?) -> some View {
        HStack(spacing: 8) {
            Text("肌群热力分布")
                .font(AppTheme.Typography.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            if let topGroup {
                Text("主攻 · \(topGroup)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AppTheme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppTheme.accent, in: Capsule())
            }
        }
    }

    private func allMusclesButton(totalGroups: Int) -> some View {
        Button(action: onOpenAllMuscles) {
            HStack(spacing: 4) {
                Text(totalGroups > 4 ? "全部 \(totalGroups) 类" : "组数来源")
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
            }
            .font(AppTheme.Typography.caption)
            .foregroundStyle(Color.white.opacity(0.74))
            .frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("进展-全部肌群")
    }

    private func muscleFigure(counts: [String: Int], height: CGFloat) -> some View {
        ProgressMuscleFigure(countsByGroup: counts, select: onSelectMuscle, figureHeight: height)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("前后人体肌群分布")
            .accessibilityIdentifier("进展-人体肌群图")
    }

    private func muscleList(recorded: [String], counts: [String: Int], maxCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if recorded.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("暂无工作组")
                        .font(AppTheme.Typography.body)
                        .foregroundStyle(Color.white.opacity(0.86))
                    Text("完成力量训练后自动点亮本周肌群")
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(Color.white.opacity(0.56))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 16)
            } else {
                ForEach(Array(recorded.prefix(4).enumerated()), id: \.element) { index, group in
                    let count = counts[group, default: 0]
                    let tier = ProgressMuscleHeatTier.tier(for: count, maxCount: maxCount)
                    let fraction = maxCount > 0 ? min(1, max(0.08, Double(count) / Double(maxCount))) : 0
                    Button { onSelectMuscle(group) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text(group)
                                    .font(AppTheme.Typography.subheadline.weight(tier == .peak ? .bold : .medium))
                                    .foregroundStyle(tier == .peak ? AppTheme.accent : .white)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(count)")
                                    .font(.system(size: 16, weight: .heavy))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .contentTransition(.numericText())
                                Text("组")
                                    .font(AppTheme.Typography.caption)
                                    .foregroundStyle(Color.white.opacity(0.62))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.45))
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.11))
                                    Capsule()
                                        .fill(tier.darkroomBarFill)
                                        .frame(width: barsRevealed ? geo.size.width * fraction : 0)
                                        .animation(
                                            .spring(response: 0.48, dampingFraction: 0.84).delay(Double(index) * 0.05),
                                            value: barsRevealed
                                        )
                                }
                            }
                            .frame(height: 4.5)
                        }
                        .frame(minHeight: AppTheme.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(group)，\(count) 组，查看来源")
                    .accessibilityIdentifier("进展-肌群-" + group)
                }

                heatLegend
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heatLegend: some View {
        HStack(spacing: 5) {
            Text("0")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.58))
            ForEach(ProgressMuscleHeatTier.allCases, id: \.self) { tier in
                Capsule()
                    .fill(tier.darkroomFill)
                    .frame(width: 12, height: 4)
            }
            Text("高")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.58))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Comparable Exercise Performance Card (Honest Linear Segments + I-01 Scrubbing)

private struct ProgressPerformanceCard: View {
    let selectedExercise: ProgressProjection.Performance?
    let points: [ProgressProjection.Point]
    let windowSessions: [ProgressProjection.SessionSummary]
    let window: ProgressTimeWindow
    let referenceDate: Date
    let onOpenPicker: () -> Void
    let onChangeWindow: (ProgressTimeWindow) -> Void
    let onOpenDetails: (ProgressProjection.Performance) -> Void

    @State private var scrubbedPoint: ProgressProjection.Point?
    @State private var suppressNextTap = false
    @ScaledMetric(relativeTo: .largeTitle) private var metricSize: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let exercise = selectedExercise {
                headerRow(exercise: exercise)

                ProgressTimeWindowBar(
                    selected: window,
                    onSelect: onChangeWindow
                )

                if let reason = exercise.unavailable {
                    Button { onOpenDetails(exercise) } label: {
                        ProgressRawPerformanceFallbackView(
                            reason: reason,
                            allSessions: exercise.recentSessions,
                            windowSessions: windowSessions,
                            window: window,
                            referenceDate: referenceDate
                        )
                    }
                    .buttonStyle(PeakTactileCardButtonStyle())
                    .accessibilityIdentifier("进展-动作曲线")

                    if windowSessions.isEmpty && window != .all && !exercise.recentSessions.isEmpty {
                        switchToAllButton(label: "切到全部时间窗（共 \(exercise.recentSessions.count) 场）")
                    }
                } else {
                    performanceBody(exercise: exercise)

                    if points.isEmpty && window != .all && !exercise.points.isEmpty {
                        switchToAllButton(label: "切到全部查看（\(exercise.points.count) 次可比）")
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("动作表现")
                        .font(AppTheme.Typography.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.eyebrowText)
                        .accessibilityAddTraits(.isHeader)
                    Text("完成力量训练后查看动作表现")
                        .font(AppTheme.Typography.bodyRegular)
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("进展-动作表现")
        .onChange(of: selectedExercise?.id) { _, _ in
            scrubbedPoint = nil
        }
        .onChange(of: window) { _, _ in
            scrubbedPoint = nil
        }
        .sensoryFeedback(.selection, trigger: scrubbedPoint?.id)
    }

    private func headerRow(exercise: ProgressProjection.Performance) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: onOpenPicker) {
                HStack(spacing: 6) {
                    Text(exercise.name)
                        .font(AppTheme.Typography.body)
                        .foregroundStyle(AppTheme.ink)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                }
                .padding(.horizontal, 12)
                .frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget)
                .background(AppTheme.background, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("进展-切换动作")

            Spacer(minLength: 6)
            deltaBadge(for: exercise)
        }
    }

    private func switchToAllButton(label: String) -> some View {
        Button {
            onChangeWindow(.all)
        } label: {
            HStack(spacing: 5) {
                Text(label)
                    .font(AppTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(AppTheme.background, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("进展-切到全部时间窗")
    }

    @ViewBuilder
    private func deltaBadge(for exercise: ProgressProjection.Performance) -> some View {
        if exercise.unavailable != nil {
            Text(exercise.recentSessions.isEmpty ? window.rawValue : "原始实测")
                .font(AppTheme.Typography.caption.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(AppTheme.background, in: Capsule())
        } else if let delta = ProgressDashboardPresentation.deltaValue(points: points) {
            let formatted = String(format: "%+.0f 次", delta)
            if delta > 0 {
                Text("\(formatted) ↗")
                    .font(AppTheme.Typography.caption.weight(.bold))
                    .foregroundStyle(AppTheme.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(AppTheme.ink, in: Capsule())
            } else {
                Text(formatted)
                    .font(AppTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(AppTheme.background, in: Capsule())
            }
        } else {
            Text(points.isEmpty ? window.rawValue : "单次观测")
                .font(AppTheme.Typography.caption)
                .foregroundStyle(AppTheme.secondaryText)
        }
    }

    private func performanceBody(exercise: ProgressProjection.Performance) -> some View {
        let active = scrubbedPoint ?? points.last
        let valueText = active.map { String(Int($0.value)) } ?? "—"
        let subtitle: String = if let scrubbed = scrubbedPoint {
            "\(ProgressDashboardPresentation.shortDateWithYearIfNeeded(scrubbed.date, reference: referenceDate)) 实测 · \(ProgressDashboardPresentation.conciseBasisLine(for: exercise))"
        } else {
            ProgressDashboardPresentation.conciseBasisLine(for: exercise) + " · \(window.rawValue)"
        }

        return Button {
            if suppressNextTap {
                suppressNextTap = false
                return
            }
            onOpenDetails(exercise)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(valueText)
                        .font(.system(size: metricSize, weight: .heavy))
                        .monospacedDigit()
                        .tracking(-1.0)
                        .foregroundStyle(AppTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .contentTransition(.numericText())
                    Text("次")
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                    Spacer(minLength: 4)
                    if let scrubbed = scrubbedPoint {
                        Text("\(ProgressDashboardPresentation.shortDateWithYearIfNeeded(scrubbed.date, reference: referenceDate)) · \(Int(scrubbed.value))次")
                            .font(.system(size: 12, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.accent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(AppTheme.ink, in: Capsule())
                    }
                }

                Text(subtitle)
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                if points.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(window.rawValue)无可比记录")
                            .font(AppTheme.Typography.caption)
                            .foregroundStyle(AppTheme.secondaryText)
                        if let latest = exercise.recentSessions.last {
                            ProgressRawSessionRow(session: latest, referenceDate: referenceDate)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                    .padding(.top, 2)
                } else {
                    ProgressExerciseChartView(
                        points: points,
                        scrubbedPoint: $scrubbedPoint,
                        suppressNextTap: $suppressNextTap
                    )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityIdentifier("进展-动作曲线")
    }
}

private struct ProgressTimeWindowBar: View {
    let selected: ProgressTimeWindow
    let onSelect: (ProgressTimeWindow) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ProgressTimeWindow.allCases) { item in
                let isSelected = item == selected
                Button {
                    onSelect(item)
                } label: {
                    Text(item.rawValue)
                        .font(AppTheme.Typography.caption.weight(isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? .white : AppTheme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background {
                            if isSelected {
                                Capsule().fill(AppTheme.ink)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("进展-时间窗-\(item.rawValue)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(AppTheme.background, in: Capsule())
        .sensoryFeedback(.selection, trigger: selected)
    }
}

private struct ProgressExerciseChartView: View {
    let points: [ProgressProjection.Point]
    @Binding var scrubbedPoint: ProgressProjection.Point?
    @Binding var suppressNextTap: Bool

    var body: some View {
        let domain = ProgressDashboardPresentation.paddedDomain(values: points.map(\.value), minimumPadding: 1.0)
        Chart(points) { point in
            AreaMark(
                x: .value("日期", point.date),
                yStart: .value("底", domain.lowerBound),
                yEnd: .value("次数", point.value)
            )
            .interpolationMethod(.linear)
            .foregroundStyle(
                LinearGradient(
                    colors: [AppTheme.ink.opacity(0.11), AppTheme.ink.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            LineMark(x: .value("日期", point.date), y: .value("次数", point.value))
                .interpolationMethod(.linear)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .foregroundStyle(AppTheme.ink)

            if let scrubbed = scrubbedPoint, scrubbed.id == point.id {
                RuleMark(x: .value("选中日期", scrubbed.date))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    .foregroundStyle(AppTheme.ink.opacity(0.45))
                PointMark(x: .value("日期", point.date), y: .value("次数", point.value))
                    .foregroundStyle(AppTheme.accent)
                    .symbolSize(85)
                PointMark(x: .value("日期", point.date), y: .value("次数", point.value))
                    .foregroundStyle(AppTheme.ink)
                    .symbolSize(28)
            } else if point.id == points.last?.id {
                PointMark(x: .value("日期", point.date), y: .value("次数", point.value))
                    .foregroundStyle(AppTheme.accent.opacity(0.55))
                    .symbolSize(160)
                PointMark(x: .value("日期", point.date), y: .value("次数", point.value))
                    .foregroundStyle(AppTheme.ink)
                    .symbolSize(46)
            } else {
                PointMark(x: .value("日期", point.date), y: .value("次数", point.value))
                    .foregroundStyle(AppTheme.ink)
                    .symbolSize(26)
            }
        }
        .chartYScale(domain: domain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) {
                AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [2, 3]))
                    .foregroundStyle(AppTheme.line)
                AxisValueLabel(horizontalSpacing: 10)
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Color.clear
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { value in
                                guard abs(value.translation.width) >= abs(value.translation.height),
                                      let plotAnchor = proxy.plotFrame else { return }
                                let frame = geo[plotAnchor]
                                let relX = min(max(0, value.location.x - frame.origin.x), frame.width)
                                if let date: Date = proxy.value(atX: relX) {
                                    suppressNextTap = true
                                    scrubbedPoint = ProgressDashboardPresentation.nearestPoint(to: date, in: points)
                                }
                            }
                            .onEnded { _ in
                                scrubbedPoint = nil
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    suppressNextTap = false
                                }
                            }
                    )
            }
        }
        .frame(height: 108)
        .padding(.top, 4)
        .dynamicTypeSize(.large)
    }
}

private struct ProgressRawPerformanceFallbackView: View {
    let reason: String
    let allSessions: [ProgressProjection.SessionSummary]
    let windowSessions: [ProgressProjection.SessionSummary]
    let window: ProgressTimeWindow
    let referenceDate: Date

    @ScaledMetric(relativeTo: .title2) private var topSetSize: CGFloat = 26

    private var shownSessions: [ProgressProjection.SessionSummary] {
        let source = windowSessions.isEmpty ? allSessions : windowSessions
        return Array(source.suffix(4).reversed())
    }

    private var captionNote: String {
        if windowSessions.isEmpty {
            return "\(window.rawValue)无记录 · 最近 \(shownSessions.count) 场原始实测（未跨口径比较）"
        }
        return "原始实测参考 · \(window.rawValue)共 \(windowSessions.count) 场（未跨口径比较）"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityHidden(true)
                Text("暂无可比曲线 · \(reason)")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let latest = shownSessions.first {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(latest.topSetLabel)
                            .font(.system(size: topSetSize, weight: .heavy))
                            .monospacedDigit()
                            .tracking(-0.6)
                            .foregroundStyle(AppTheme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text("最近顶组")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AppTheme.secondaryText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(AppTheme.background, in: Capsule())
                    }

                    Text("\(ProgressDashboardPresentation.shortDateWithYearIfNeeded(latest.date, reference: referenceDate)) · 共 \(latest.setCount) 组")
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }

                VStack(spacing: 6) {
                    ForEach(shownSessions) { session in
                        ProgressRawSessionRow(session: session, referenceDate: referenceDate)
                    }
                }

                HStack(spacing: 4) {
                    Text(captionNote)
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    Text("明细")
                        .font(AppTheme.Typography.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(AppTheme.subtleMark)
                }
            } else {
                Text("暂无已完成的工作组记录")
                    .font(AppTheme.Typography.bodyRegular)
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct ProgressRawSessionRow: View {
    let session: ProgressProjection.SessionSummary
    let referenceDate: Date

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(ProgressDashboardPresentation.shortDateWithYearIfNeeded(session.date, reference: referenceDate))
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(AppTheme.secondaryText)
                .frame(minWidth: 44, alignment: .leading)

            Text(session.compactSetsLine)
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(AppTheme.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 6)

            Text("\(session.setCount) 组")
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(AppTheme.secondaryText)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            AppTheme.background,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }
}

// MARK: - Body Mode Stack (Carbon Weight Studio -> 2-Up Bento -> Combined Measurements)

private struct ProgressBodyModeStack: View {
    let progress: ProgressProjection
    let onOpenWeightSource: () -> Void
    let onOpenMeanWeight: () -> Void
    let onOpenCoverage: () -> Void
    let onOpenWaist: () -> Void
    let onOpenBodyFat: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ProgressWeightStudioCard(progress: progress, onOpenSource: onOpenWeightSource)

            ProgressBodySummaryGrid(
                progress: progress,
                onOpenMeanWeight: onOpenMeanWeight,
                onOpenCoverage: onOpenCoverage
            )

            ProgressBodyMeasurementsCard(
                waist: progress.waist,
                bodyFat: progress.bodyFat,
                onOpenWaist: onOpenWaist,
                onOpenBodyFat: onOpenBodyFat
            )
        }
    }
}

private struct ProgressWeightStudioCard: View {
    let progress: ProgressProjection
    let onOpenSource: () -> Void

    @State private var scrubbedPoint: ProgressProjection.Point?
    @State private var suppressNextTap = false
    @ScaledMetric(relativeTo: .largeTitle) private var metricSize: CGFloat = 50

    var body: some View {
        let active = scrubbedPoint ?? progress.latestWeight
        let dateText = progress.latestWeight.map {
            "最新记录 · " + $0.date.formatted(date: .abbreviated, time: .omitted)
        } ?? "尚无实测记录"
        let sourceTag = active.flatMap(ProgressDashboardPresentation.bodySourceLabel(for:))

        VStack(alignment: .leading, spacing: 12) {
            Button {
                if suppressNextTap {
                    suppressNextTap = false
                    return
                }
                onOpenSource()
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text("体重趋势")
                                .font(AppTheme.Typography.subheadline.weight(.bold))
                                .foregroundStyle(Color.white.opacity(0.88))
                                .accessibilityAddTraits(.isHeader)
                            Spacer(minLength: 8)
                            Text(dateText)
                                .font(AppTheme.Typography.caption)
                                .foregroundStyle(Color.white.opacity(0.66))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("体重趋势")
                                .font(AppTheme.Typography.subheadline.weight(.bold))
                                .foregroundStyle(Color.white.opacity(0.88))
                                .accessibilityAddTraits(.isHeader)
                            Text(dateText)
                                .font(AppTheme.Typography.caption)
                                .foregroundStyle(Color.white.opacity(0.66))
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(active.map { ProgressDashboardPresentation.oneDecimal($0.value) } ?? "—")
                            .font(.system(size: metricSize, weight: .heavy))
                            .monospacedDigit()
                            .tracking(-1.6)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                            .contentTransition(.numericText())
                        Text("kg")
                            .font(AppTheme.Typography.bodyRegular)
                            .foregroundStyle(Color.white.opacity(0.66))
                        Spacer(minLength: 6)
                        if let scrubbed = scrubbedPoint {
                            Text("\(ProgressDashboardPresentation.shortMonthDay(scrubbed.date)) · \(ProgressDashboardPresentation.oneDecimal(scrubbed.value)) kg")
                                .font(.system(size: 12, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.ink)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(.white, in: Capsule())
                        } else if let sourceTag {
                            Text(sourceTag)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppTheme.accent)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(AppTheme.accent.opacity(0.14), in: Capsule())
                        }
                    }

                    if !progress.weights.isEmpty {
                        if let mean = progress.currentWeight.mean {
                            HStack(spacing: 6) {
                                HStack(spacing: 2.5) {
                                    ForEach(0..<3, id: \.self) { _ in
                                        Capsule()
                                            .fill(Color.white.opacity(0.55))
                                            .frame(width: 4, height: 1.5)
                                    }
                                }
                                Text("7日均重 \(ProgressDashboardPresentation.oneDecimal(mean)) kg")
                                    .font(.system(size: 12, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.white.opacity(0.76))
                            }
                            .accessibilityHidden(true)
                        }
                        ProgressWeightChartView(
                            weights: progress.weights,
                            bodyDays: progress.bodyDays,
                            currentMean: progress.currentWeight.mean,
                            scrubbedPoint: $scrubbedPoint,
                            suppressNextTap: $suppressNextTap
                        )
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PeakTactileCardButtonStyle())
            .accessibilityIdentifier("进展-身体趋势图")

            if progress.weights.isEmpty {
                ProgressWeightEmptyBanner()
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 19)
        .background(
            AppTheme.carbonStageGradient,
            in: RoundedRectangle(cornerRadius: AppTheme.heroCardCornerRadius, style: .continuous)
        )
        .sensoryFeedback(.selection, trigger: scrubbedPoint?.id)
    }
}

private struct ProgressWeightEmptyBanner: View {
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("近 4 周暂无体重记录")
                .font(AppTheme.Typography.caption)
                .foregroundStyle(Color.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            NavigationLink {
                BodyMeasurementsView().legacyTrainingScreen()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                    Text("记一次")
                }
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(AppTheme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(AppTheme.accent, in: Capsule())
            }
            .frame(minHeight: AppTheme.minimumTouchTarget)
            .contentShape(Rectangle())
            .accessibilityLabel("去记录体重")
        }
        .padding(.top, 2)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct ProgressWeightChartView: View {
    let weights: [ProgressProjection.Point]
    let bodyDays: [Date]
    let currentMean: Double?
    @Binding var scrubbedPoint: ProgressProjection.Point?
    @Binding var suppressNextTap: Bool

    var body: some View {
        let domain = ProgressDashboardPresentation.paddedDomain(
            values: weights.map(\.value) + (currentMean.map { [$0] } ?? []),
            minimumPadding: 0.4
        )
        let xStart = bodyDays.first ?? weights.first?.date ?? .now
        let xEndRaw = bodyDays.last ?? weights.last?.date ?? .now
        let xEnd = xEndRaw.addingTimeInterval(18 * 3600)

        Chart {
            if let mean = currentMean {
                RuleMark(y: .value("均重", mean))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Color.white.opacity(0.38))
            }

            ForEach(weights) { point in
                AreaMark(
                    x: .value("日期", point.date),
                    yStart: .value("底", domain.lowerBound),
                    yEnd: .value("kg", point.value)
                )
                .interpolationMethod(.linear)
                .foregroundStyle(
                    LinearGradient(
                        colors: [AppTheme.accent.opacity(0.24), AppTheme.accent.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(x: .value("日期", point.date), y: .value("kg", point.value))
                    .interpolationMethod(.linear)
                    .lineStyle(StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(AppTheme.accent)

                if let scrubbed = scrubbedPoint, scrubbed.id == point.id {
                    RuleMark(x: .value("选中日期", scrubbed.date))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 2]))
                        .foregroundStyle(AppTheme.accent.opacity(0.62))
                    PointMark(x: .value("日期", point.date), y: .value("kg", point.value))
                        .foregroundStyle(.white)
                        .symbolSize(80)
                    PointMark(x: .value("日期", point.date), y: .value("kg", point.value))
                        .foregroundStyle(AppTheme.accent)
                        .symbolSize(26)
                } else if point.id == weights.last?.id {
                    PointMark(x: .value("日期", point.date), y: .value("kg", point.value))
                        .foregroundStyle(AppTheme.accent.opacity(0.28))
                        .symbolSize(170)
                    PointMark(x: .value("日期", point.date), y: .value("kg", point.value))
                        .foregroundStyle(AppTheme.accent)
                        .symbolSize(48)
                } else {
                    PointMark(x: .value("日期", point.date), y: .value("kg", point.value))
                        .foregroundStyle(AppTheme.accent)
                        .symbolSize(20)
                }
            }
        }
        .chartYScale(domain: domain)
        .chartXScale(domain: xStart...xEnd)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                    .foregroundStyle(Color.white.opacity(0.68))
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [2, 3]))
                    .foregroundStyle(Color.white.opacity(0.11))
                AxisValueLabel(horizontalSpacing: 12)
                    .foregroundStyle(Color.white.opacity(0.68))
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Color.clear
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { value in
                                guard abs(value.translation.width) >= abs(value.translation.height),
                                      let plotAnchor = proxy.plotFrame else { return }
                                let frame = geo[plotAnchor]
                                let relX = min(max(0, value.location.x - frame.origin.x), frame.width)
                                if let date: Date = proxy.value(atX: relX) {
                                    suppressNextTap = true
                                    scrubbedPoint = ProgressDashboardPresentation.nearestPoint(to: date, in: weights)
                                }
                            }
                            .onEnded { _ in
                                scrubbedPoint = nil
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    suppressNextTap = false
                                }
                            }
                    )
            }
        }
        .frame(height: 150)
        .dynamicTypeSize(.large)
    }
}

private struct ProgressBodySummaryGrid: View {
    let progress: ProgressProjection
    let onOpenMeanWeight: () -> Void
    let onOpenCoverage: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title) private var summaryMetricSize: CGFloat = 28

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                meanCard
                coverageCard
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                meanCard
                coverageCard
            }
        }
    }

    private var meanCard: some View {
        Button(action: onOpenMeanWeight) {
            VStack(alignment: .leading, spacing: 8) {
                Text("7 日均重")
                    .font(AppTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.eyebrowText)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(progress.currentWeight.mean.map(ProgressDashboardPresentation.oneDecimal) ?? "—")
                        .font(.system(size: summaryMetricSize, weight: .heavy))
                        .monospacedDigit()
                        .tracking(-0.8)
                        .foregroundStyle(AppTheme.ink)
                        .contentTransition(.numericText())
                    Text("kg")
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }
                Text(progress.meanDifference.map { "较前 7 日 " + String(format: "%+.1f kg", $0) } ?? "暂无前期对照")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous))
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityIdentifier("进展-7日均重")
    }

    private var coverageCard: some View {
        let last7 = Array(progress.bodyDays.suffix(7))
        let latestRecordedDate = last7.last { date in
            progress.weights.contains { $0.date == date }
        }
        return Button(action: onOpenCoverage) {
            VStack(alignment: .leading, spacing: 8) {
                Text("近 7 日记录")
                    .font(AppTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.eyebrowText)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(progress.currentWeight.points.count)")
                        .font(.system(size: summaryMetricSize, weight: .heavy))
                        .monospacedDigit()
                        .tracking(-0.8)
                        .foregroundStyle(AppTheme.ink)
                        .contentTransition(.numericText())
                    Text("/ 7 天")
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }
                HStack(spacing: 2) {
                    ForEach(last7, id: \.self) { date in
                        let recorded = progress.weights.contains { $0.date == date }
                        let isLatest = latestRecordedDate == date
                        VStack(spacing: 4) {
                            ZStack {
                                if isLatest {
                                    Circle()
                                        .stroke(AppTheme.ink, lineWidth: 1.5)
                                        .frame(width: 11.5, height: 11.5)
                                }
                                Circle()
                                    .fill(recorded ? AppTheme.ink : AppTheme.skippedAccent)
                                    .frame(width: 6.5, height: 6.5)
                            }
                            .frame(height: 12)
                            Text("\(Calendar.current.component(.day, from: date))")
                                .font(.system(size: 11, weight: isLatest ? .bold : (recorded ? .semibold : .regular)))
                                .monospacedDigit()
                                .foregroundStyle(recorded ? AppTheme.ink : AppTheme.secondaryText)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous))
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityIdentifier("进展-身体点阵")
        .accessibilityLabel("近7自然日，\(progress.currentWeight.points.count)/7天有记录，查看每日来源")
    }
}

private struct ProgressBodyMeasurementsCard: View {
    let waist: [ProgressProjection.Point]
    let bodyFat: ProgressProjection.Point?
    let onOpenWaist: () -> Void
    let onOpenBodyFat: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onOpenWaist) {
                waistContent
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("进展-腰围")

            Rectangle()
                .fill(AppTheme.line)
                .frame(height: 0.5)
                .padding(.horizontal, 18)
                .accessibilityHidden(true)

            Button(action: onOpenBodyFat) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("体脂")
                            .font(AppTheme.Typography.body)
                            .foregroundStyle(AppTheme.ink)
                        Text("最近一次实测")
                            .font(AppTheme.Typography.caption)
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    Spacer(minLength: 8)
                    Text(bodyFat.map { ProgressDashboardPresentation.oneDecimal($0.value) + "%" } ?? "未记录")
                        .font(bodyFat != nil ? AppTheme.Typography.metric(.headline, weight: .bold) : AppTheme.Typography.bodyRegular)
                        .foregroundStyle(bodyFat != nil ? AppTheme.ink : AppTheme.secondaryText)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppTheme.subtleMark)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("进展-体脂")
        }
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
        )
    }

    @ViewBuilder
    private var waistContent: some View {
        let titleBlock = VStack(alignment: .leading, spacing: 2) {
            Text("腰围")
                .font(AppTheme.Typography.body)
                .foregroundStyle(AppTheme.ink)
            Text("最近两次实测对照")
                .font(AppTheme.Typography.caption)
                .foregroundStyle(AppTheme.secondaryText)
        }

        if let latest = waist.last {
            let valueBlock = HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(ProgressDashboardPresentation.oneDecimal(latest.value))
                    .font(AppTheme.Typography.metric(.headline, weight: .bold))
                    .foregroundStyle(AppTheme.ink)
                Text("cm")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.subtleMark)
                    .padding(.leading, 4)
            }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    titleBlock
                    valueBlock
                    if waist.count == 2 { waistSparkline }
                }
            } else {
                HStack(spacing: 12) {
                    titleBlock
                    Spacer(minLength: 6)
                    if waist.count == 2 {
                        waistSparkline
                            .frame(width: 72)
                    }
                    valueBlock
                }
            }
        } else {
            HStack(spacing: 12) {
                titleBlock
                Spacer(minLength: 8)
                Text("未记录")
                    .font(AppTheme.Typography.bodyRegular)
                    .foregroundStyle(AppTheme.secondaryText)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.subtleMark)
            }
        }
    }

    private var waistSparkline: some View {
        let domain = ProgressDashboardPresentation.paddedDomain(values: waist.map(\.value), minimumPadding: 0.5)
        return Chart(waist) { point in
            LineMark(x: .value("日期", point.date), y: .value("cm", point.value))
                .interpolationMethod(.linear)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .foregroundStyle(AppTheme.ink)
            PointMark(x: .value("日期", point.date), y: .value("cm", point.value))
                .foregroundStyle(point.id == waist.last?.id ? AppTheme.completedGreen : AppTheme.ink)
                .symbolSize(26)
        }
        .chartYScale(domain: domain)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 26)
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }
}

// MARK: - PR-02 Evidence Sheet (Upgraded to PeakEra Global 2.0 Light Cards, C-03 = A)

private struct ProgressEvidenceDetail: Identifiable {
    let title: String
    let explanation: String
    let rows: [ProgressEvidence]
    var id: String { title }
}

private struct ProgressEvidenceSheet: View {
    let detail: ProgressEvidenceDetail
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 12) {
                    Text(detail.explanation)
                        .font(AppTheme.Typography.bodyRegular)
                        .foregroundStyle(AppTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 4)

                    if detail.rows.isEmpty {
                        Text("暂无来源记录")
                            .font(AppTheme.Typography.bodyRegular)
                            .foregroundStyle(AppTheme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(18)
                            .background(
                                AppTheme.surface,
                                in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
                            )
                    } else {
                        ForEach(detail.rows) { row in
                            ProgressEvidenceRowCard(row: row)
                        }
                    }
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .sprintPage()
            .navigationTitle(detail.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成", action: onClose)
                        .font(AppTheme.Typography.body)
                        .foregroundStyle(AppTheme.ink)
                        .accessibilityIdentifier("进展-来源关闭")
                }
            }
        }
    }
}

private struct ProgressEvidenceRowCard: View {
    let row: ProgressEvidence

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(row.title)
                .font(AppTheme.Typography.sectionTitle)
                .foregroundStyle(AppTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text(row.detail)
                .font(AppTheme.Typography.caption)
                .foregroundStyle(AppTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            if let sessionID = row.sessionID {
                Rectangle()
                    .fill(AppTheme.line)
                    .frame(height: 0.5)
                    .padding(.top, 2)
                    .accessibilityHidden(true)

                NavigationLink {
                    WorkoutDetailView(sessionID: sessionID).legacyTrainingScreen()
                } label: {
                    HStack {
                        Text("查看原训练记录")
                            .font(AppTheme.Typography.subheadline.weight(.semibold))
                            .foregroundStyle(AppTheme.ink)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AppTheme.subtleMark)
                    }
                    .frame(minHeight: AppTheme.minimumTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
        )
    }
}

// MARK: - Two-Tier Exercise Picker Sheet (Muscle Category -> Ranked Exercise List)

private struct ProgressExercisePickerSheet: View {
    let performances: [ProgressProjection.Performance]
    let selectedID: UUID?
    let recentCutoff: Date?
    let referenceDate: Date
    let onSelect: (UUID) -> Void
    let onClose: () -> Void

    @State private var query = ""
    @State private var selectedMuscle: String?
    @State private var onlyComparable = false

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var sections: [ProgressMusclePickerSection] {
        ProgressDashboardPresentation.muscleCategorySections(performances, recentCutoff: recentCutoff)
    }

    private var isShowingCategoryTier: Bool {
        selectedMuscle == nil && trimmedQuery.isEmpty && !onlyComparable
    }

    private var activeMuscleOfSelected: String? {
        guard let selectedID else { return nil }
        return performances.first(where: { $0.id == selectedID })?.primaryMuscle
    }

    private var filteredItems: [ProgressProjection.Performance] {
        let base: [ProgressProjection.Performance] = if let muscle = selectedMuscle {
            sections.first(where: { $0.muscle == muscle })?.items ?? []
        } else {
            ProgressDashboardPresentation.sortedPerformances(performances, recentCutoff: recentCutoff)
        }
        return base.filter { item in
            if onlyComparable && item.unavailable != nil { return false }
            guard !trimmedQuery.isEmpty else { return true }
            if item.name.localizedCaseInsensitiveContains(trimmedQuery) { return true }
            if !item.rawName.isEmpty && item.rawName.localizedCaseInsensitiveContains(trimmedQuery) { return true }
            return item.muscleGroups.contains { $0.localizedCaseInsensitiveContains(trimmedQuery) }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressExercisePickerControls(
                    query: $query,
                    selectedMuscle: $selectedMuscle,
                    onlyComparable: $onlyComparable,
                    muscles: sections.map(\.muscle),
                    summaryText: summaryText
                )
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.top, 8)
                .padding(.bottom, 12)

                Rectangle()
                    .fill(AppTheme.line)
                    .frame(height: 0.5)
                    .accessibilityHidden(true)

                ProgressExercisePickerListContent(
                    isShowingCategoryTier: isShowingCategoryTier,
                    sections: sections,
                    filteredItems: filteredItems,
                    selectedID: selectedID,
                    activeMuscleOfSelected: activeMuscleOfSelected,
                    showMusclePrefix: selectedMuscle == nil,
                    referenceDate: referenceDate,
                    onSelectMuscle: { muscle in
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                            selectedMuscle = muscle
                        }
                    },
                    onSelectExercise: onSelect,
                    onResetFilters: {
                        query = ""
                        selectedMuscle = nil
                        onlyComparable = false
                    }
                )
            }
            .sprintPage()
            .navigationTitle(selectedMuscle ?? "选择动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if selectedMuscle != nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                                selectedMuscle = nil
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("分类")
                                    .font(AppTheme.Typography.body)
                            }
                            .foregroundStyle(AppTheme.ink)
                        }
                        .accessibilityIdentifier("进展-动作返回分类")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成", action: onClose)
                        .font(AppTheme.Typography.body)
                        .foregroundStyle(AppTheme.ink)
                        .accessibilityIdentifier("进展-动作选择关闭")
                }
            }
            .sensoryFeedback(.selection, trigger: selectedMuscle)
            .sensoryFeedback(.selection, trigger: onlyComparable)
        }
    }

    private var summaryText: String {
        if isShowingCategoryTier {
            let comparableTotal = performances.filter { $0.unavailable == nil }.count
            return "\(sections.count) 个肌群 · \(performances.count) 个动作（\(comparableTotal) 个可比）"
        }
        return "共 \(filteredItems.count) 个动作"
    }
}

private struct ProgressExercisePickerControls: View {
    @Binding var query: String
    @Binding var selectedMuscle: String?
    @Binding var onlyComparable: Bool
    let muscles: [String]
    let summaryText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SprintSearchBar(
                placeholder: "搜索动作或肌群",
                text: $query,
                accessibilityIdentifier: "进展-搜索动作"
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    SprintFilterChip(
                        title: "全部",
                        isSelected: selectedMuscle == nil,
                        minHeight: 34
                    ) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            selectedMuscle = nil
                        }
                    }
                    .accessibilityIdentifier("进展-肌群筛选-全部")

                    ForEach(muscles, id: \.self) { muscle in
                        SprintFilterChip(
                            title: muscle,
                            isSelected: selectedMuscle == muscle,
                            minHeight: 34
                        ) {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                                selectedMuscle = muscle
                            }
                        }
                        .accessibilityIdentifier("进展-肌群筛选-\(muscle)")
                    }
                }
                .padding(.vertical, 1)
            }

            HStack(spacing: 8) {
                Text(summaryText)
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                Spacer(minLength: 6)
                SprintFilterChip(
                    title: "仅看有曲线",
                    isSelected: onlyComparable,
                    minHeight: 30
                ) {
                    onlyComparable.toggle()
                }
                .accessibilityIdentifier("进展-仅看有曲线")
            }
        }
    }
}

private struct ProgressExercisePickerListContent: View {
    let isShowingCategoryTier: Bool
    let sections: [ProgressMusclePickerSection]
    let filteredItems: [ProgressProjection.Performance]
    let selectedID: UUID?
    let activeMuscleOfSelected: String?
    let showMusclePrefix: Bool
    let referenceDate: Date
    let onSelectMuscle: (String) -> Void
    let onSelectExercise: (UUID) -> Void
    let onResetFilters: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 10) {
                if isShowingCategoryTier {
                    ForEach(sections) { section in
                        ProgressMuscleCategoryCard(
                            section: section,
                            containsSelected: section.muscle == activeMuscleOfSelected,
                            referenceDate: referenceDate
                        ) {
                            onSelectMuscle(section.muscle)
                        }
                    }
                } else if filteredItems.isEmpty {
                    VStack(spacing: 12) {
                        Text("没有匹配的动作")
                            .font(AppTheme.Typography.sectionTitle)
                            .foregroundStyle(AppTheme.ink)
                        Text("试试调整关键词、切换肌群，或关闭“仅看有曲线”。")
                            .font(AppTheme.Typography.caption)
                            .foregroundStyle(AppTheme.secondaryText)
                            .multilineTextAlignment(.center)
                        Button(action: onResetFilters) {
                            Text("清空筛选")
                                .font(AppTheme.Typography.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 36)
                                .background(AppTheme.ink, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("进展-清空动作筛选")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .padding(.horizontal, 20)
                    .background(
                        AppTheme.surface,
                        in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
                    )
                } else {
                    ForEach(filteredItems) { item in
                        ProgressExercisePickerRow(
                            item: item,
                            isSelected: item.id == selectedID,
                            showMusclePrefix: showMusclePrefix,
                            referenceDate: referenceDate
                        ) {
                            onSelectExercise(item.id)
                        }
                    }
                }
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
    }
}

private struct ProgressMuscleCategoryCard: View {
    let section: ProgressMusclePickerSection
    let containsSelected: Bool
    let referenceDate: Date
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .center, spacing: 8) {
                        Text(section.muscle)
                            .font(AppTheme.Typography.sectionTitle)
                            .foregroundStyle(AppTheme.ink)
                        Text("\(section.totalCount) 个动作")
                            .font(AppTheme.Typography.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.secondaryText)
                        if containsSelected {
                            Text("当前")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AppTheme.ink)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(AppTheme.accent, in: Capsule())
                        }
                    }

                    if let latestName = section.latestExerciseName {
                        let datePart = section.latestDate.map {
                            " · " + ProgressDashboardPresentation.shortDateWithYearIfNeeded($0, reference: referenceDate)
                        } ?? ""
                        Text("最近：\(latestName)\(datePart)")
                            .font(AppTheme.Typography.caption)
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                if section.comparableCount > 0 {
                    Text("\(section.comparableCount) 可比")
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppTheme.ink, in: Capsule())
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.subtleMark)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityIdentifier("进展-动作分类-\(section.muscle)")
    }
}

private struct ProgressExercisePickerRow: View {
    let item: ProgressProjection.Performance
    let isSelected: Bool
    let showMusclePrefix: Bool
    let referenceDate: Date
    let onTap: () -> Void

    private var subtitle: String {
        let prefix = showMusclePrefix ? "\(item.primaryMuscle) · " : ""
        if let latest = item.recentSessions.last {
            let dateText = ProgressDashboardPresentation.shortDateWithYearIfNeeded(latest.date, reference: referenceDate)
            return "\(prefix)\(dateText) · \(latest.topSetLabel)（\(latest.setCount) 组）"
        }
        if let latestDate = item.latestDate {
            let dateText = ProgressDashboardPresentation.shortDateWithYearIfNeeded(latestDate, reference: referenceDate)
            return "\(prefix)\(dateText) · 无工作组"
        }
        return "\(prefix)暂无工作组"
    }

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 12) {
                ExerciseArtworkView(
                    exerciseID: item.artworkExerciseID ?? item.id,
                    name: item.rawName.isEmpty ? item.name : item.rawName,
                    size: 42
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name)
                        .font(AppTheme.Typography.body)
                        .foregroundStyle(AppTheme.ink)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(AppTheme.Typography.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                statusBadge

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AppTheme.ink)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(AppTheme.ink, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityIdentifier("进展-动作项-\(item.id.uuidString)")
    }

    @ViewBuilder
    private var statusBadge: some View {
        if item.unavailable == nil && item.points.count >= 2 {
            Text("可比曲线")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AppTheme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(AppTheme.ink, in: Capsule())
        } else if item.unavailable == nil {
            Text("单次可比")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AppTheme.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(AppTheme.background, in: Capsule())
        } else {
            Text("实测记录")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(AppTheme.background, in: Capsule())
        }
    }
}
