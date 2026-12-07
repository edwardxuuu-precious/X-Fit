import SwiftData
import SwiftUI

// MARK: - Pure Presentation Models & Helpers (Unit-Tested)

struct MealWeekMetrics: Equatable {
    let activeDayCount: Int
    let mealCount: Int
    let photoCount: Int
    let assessedCount: Int
    let knownCalorieCount: Int

    func statusLabel(isFutureScope: Bool) -> String {
        if isFutureScope && mealCount == 0 { return "不可录入" }
        if mealCount == 0 { return "尚未记录" }
        if assessedCount == mealCount { return "全部已评估" }
        if assessedCount > 0 { return "\(assessedCount)/\(mealCount) 已评估" }
        if knownCalorieCount > 0 { return "含手动热量" }
        return "热量未估算"
    }
}

struct MealLatestDayHint: Identifiable {
    let dayKey: String
    let shortDateLabel: String
    let mealCount: Int
    let photoCount: Int
    let statusSummary: String
    let previewPhotos: [MealPhotoAttachment]

    var id: String { dayKey }
}

enum MealHomePresentation {
    private static let weekdayLabels = ["一", "二", "三", "四", "五", "六", "日"]

    static func weekdayShort(_ index: Int) -> String {
        guard index >= 0 && index < weekdayLabels.count else { return "" }
        return weekdayLabels[index]
    }

    static func isCurrentWeek(days: [String], todayKey: String) -> Bool {
        days.contains(todayKey)
    }

    static func isEntireWeekFuture(days: [String], todayKey: String) -> Bool {
        guard let first = days.first else { return false }
        return first > todayKey
    }

    static func conciseWeekRange(days: [String]) -> String {
        guard let first = days.first, let last = days.last,
              let (_, fm, fd) = parseDayKey(first),
              let (_, lm, ld) = parseDayKey(last) else {
            return ""
        }
        return fm == lm ? "\(fm)/\(fd)–\(ld)" : "\(fm)/\(fd)–\(lm)/\(ld)"
    }

    static func chineseMonthHeader(days: [String]) -> String {
        guard let first = days.first, let last = days.last,
              let (fy, fm, _) = parseDayKey(first),
              let (ly, lm, _) = parseDayKey(last) else {
            return ""
        }
        if fy == ly {
            return fm == lm ? "\(fy)年\(fm)月" : "\(fy)年\(fm)–\(lm)月"
        }
        return "\(fy)年\(fm)月–\(ly)年\(lm)月"
    }

    static func scopeTitle(scope: MealTimelineScope, days: [String], todayKey: String) -> String {
        switch scope {
        case .day(let key):
            return key == todayKey ? "今天的餐食" : "\(key) 餐食"
        case .week:
            return isCurrentWeek(days: days, todayKey: todayKey) ? "本周餐食" : "当周餐食"
        }
    }

    static func deckEyebrow(days: [String], todayKey: String, isFutureScope: Bool) -> String {
        if isFutureScope { return "未来日期 · 只读" }
        return isCurrentWeek(days: days, todayKey: todayKey) ? "快拍与覆盖" : "当周快拍与覆盖"
    }

    static func reviewSubtitle(metrics: MealWeekMetrics, isCurrentWeek: Bool) -> String {
        let prefix = isCurrentWeek ? "本周" : "当周"
        if metrics.photoCount > 0 {
            return "导出\(prefix) \(metrics.photoCount) 张原图 · 导入 AI 评估"
        }
        if metrics.mealCount > 0 {
            return "查看\(prefix) \(metrics.mealCount) 条记录覆盖与评估"
        }
        return "查看历史覆盖与导入评估"
    }

    static func shiftedAnchor(from anchor: Date, weeks delta: Int, timeZone: TimeZone = .current) -> Date {
        let calendar = TrainingLocalDate.gregorianCalendar(for: timeZone)
        let start = calendar.startOfDay(for: anchor)
        return calendar.date(byAdding: .day, value: delta * 7, to: start) ?? anchor
    }

    static func dayNumberText(_ key: String) -> String {
        guard let (_, _, day) = parseDayKey(key) else { return String(key.suffix(2)) }
        return String(day)
    }

    static func compactDateTitle(_ key: String, todayKey: String, timeZone: TimeZone = .current) -> String {
        guard let date = MealLocalDay.date(key, timeZone: timeZone),
              let (_, month, day) = parseDayKey(key) else {
            return key
        }
        let prefix: String
        if key == todayKey {
            prefix = "今天"
        } else if let todayDate = MealLocalDay.date(todayKey, timeZone: timeZone),
                  let yesterday = TrainingLocalDate.gregorianCalendar(for: timeZone).date(byAdding: .day, value: -1, to: todayDate),
                  MealLocalDay.string(for: yesterday, timeZone: timeZone) == key {
            prefix = "昨天"
        } else {
            let calendar = TrainingLocalDate.gregorianCalendar(for: timeZone)
            let weekdayIndex = (calendar.component(.weekday, from: date) + 5) % 7
            prefix = "周\(weekdayShort(weekdayIndex))"
        }
        return "\(prefix) · \(month)月\(day)日"
    }

    static func weekMetrics(meals: [MealEntry], days: [String]) -> MealWeekMetrics {
        let allowed = Set(days)
        let weekMeals = meals.filter { $0.isActiveMeal && allowed.contains($0.stableLocalDay) }
        let activeDays = Set(weekMeals.map(\.stableLocalDay)).count
        let photoCount = weekMeals.reduce(0) { $0 + $1.mealPhotos.count }
        let assessedCount = weekMeals.filter { $0.photoReviewStatus == "已评估" }.count
        let knownCalorieCount = weekMeals.filter { $0.isCalorieKnown && $0.calories > 0 }.count
        return MealWeekMetrics(
            activeDayCount: activeDays,
            mealCount: weekMeals.count,
            photoCount: photoCount,
            assessedCount: assessedCount,
            knownCalorieCount: knownCalorieCount
        )
    }

    static func latestRecordedDayHint(
        meals: [MealEntry],
        excludingDays: Set<String>,
        todayKey: String
    ) -> MealLatestDayHint? {
        let candidates = meals.filter {
            $0.isActiveMeal && $0.stableLocalDay <= todayKey && !excludingDays.contains($0.stableLocalDay)
        }
        guard let latestDay = candidates.map(\.stableLocalDay).max() else { return nil }
        let dayMeals = MealPhotoPresentation.sections(candidates, days: [latestDay]).first?.meals ?? []
        guard !dayMeals.isEmpty else { return nil }
        let photos = dayMeals.flatMap(\.mealPhotos)
        let shortLabel: String
        if let (y, m, d) = parseDayKey(latestDay), let (ty, _, _) = parseDayKey(todayKey) {
            shortLabel = y == ty ? "\(m)/\(d)" : "\(y)/\(m)/\(d)"
        } else {
            shortLabel = latestDay
        }
        let assessed = dayMeals.filter { $0.photoReviewStatus == "已评估" }.count
        let statusSummary: String
        if photos.isEmpty {
            statusSummary = "\(dayMeals.count) 餐 · 手动记录"
        } else if assessed == dayMeals.count {
            statusSummary = "\(dayMeals.count) 餐 · \(photos.count) 张照片 · 已评估"
        } else if assessed > 0 {
            statusSummary = "\(dayMeals.count) 餐 · \(photos.count) 张照片 · \(assessed) 已评估"
        } else {
            statusSummary = "\(dayMeals.count) 餐 · \(photos.count) 张照片 · 未评估"
        }
        return MealLatestDayHint(
            dayKey: latestDay,
            shortDateLabel: shortLabel,
            mealCount: dayMeals.count,
            photoCount: photos.count,
            statusSummary: statusSummary,
            previewPhotos: Array(photos.prefix(3))
        )
    }

    static func streakRuns(days: [String], mealCountsByDay: [String: Int], todayKey: String) -> [PeakCalendarStreakRun] {
        let items = days.map { key -> PeakCalendarDayItem in
            let count = mealCountsByDay[key, default: 0]
            let dayNum = parseDayKey(key)?.2 ?? 0
            return PeakCalendarDayItem(
                localDay: key,
                dayNumber: dayNum,
                isInDisplayedMonth: true,
                isToday: key == todayKey,
                isSelected: false,
                dots: count > 0 ? [.completed] : []
            )
        }
        return PeakCalendarStreakRun.runs(in: items)
    }

    static func mealTypeDotColor(_ type: MealType) -> Color {
        switch type {
        case .breakfast: return AppTheme.ink
        case .lunch: return Color(red: 0.227, green: 0.259, blue: 0.294)
        case .dinner: return AppTheme.secondaryText
        case .snack: return Color(red: 0.478, green: 0.514, blue: 0.557)
        }
    }

    static func calorieBadgeText(for meal: MealEntry) -> String? {
        guard let range = meal.displayCalorieRange else { return nil }
        return MealAssessmentCard.rangeText(range, unit: "kcal")
    }

    private static func parseDayKey(_ key: String) -> (Int, Int, Int)? {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        return (year, month, day)
    }
}

// MARK: - Root Screen (Flat Named Subviews for Shallow Release Type Tree)

struct MealRecordingHomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \MealEntry.date, order: .reverse) private var meals: [MealEntry]

    @State private var scope = MealTimelineScope.week(anchor: .now)
    @State private var lastKnownToday = MealLocalDay.string(for: .now)
    @State private var expandedDays: Set<String> = [MealLocalDay.string(for: .now)]
    @State private var showCalendar = false
    @State private var calendarDate = Date.now
    @State private var route: RecordingRoute?
    @State private var detail: MealEntry?
    @State private var hapticTick = 0

    private enum RecordingRoute: String, Identifiable {
        case camera, library, manual
        var id: String { rawValue }
    }

    private var todayKey: String { MealLocalDay.string(for: .now) }
    private var currentDays: [String] { MealPhotoPresentation.weekDays(containing: scope.anchorDate) }
    private var isDayScope: Bool {
        if case .day = scope { return true }
        return false
    }
    private var isFuture: Bool {
        MealLocalDay.string(for: scope.recordingDate) > todayKey
    }

    var body: some View {
        let days = currentDays
        let today = todayKey
        let sections = resolvedSections(days: days)
        let activeMealCountsByDay = mealCountsByDay()
        let metrics = MealHomePresentation.weekMetrics(meals: meals, days: days)
        let isCurrent = MealHomePresentation.isCurrentWeek(days: days, todayKey: today)
        let latestHint: MealLatestDayHint? = (!isDayScope && sections.isEmpty && !MealHomePresentation.isEntireWeekFuture(days: days, todayKey: today))
            ? MealHomePresentation.latestRecordedDayHint(meals: meals, excludingDays: Set(days), todayKey: today)
            : nil

        MealHomeScrollBody(
            scope: scope,
            days: days,
            todayKey: today,
            isCurrentWeek: isCurrent,
            isDayScope: isDayScope,
            isFuture: isFuture,
            sections: sections,
            mealCountsByDay: activeMealCountsByDay,
            metrics: metrics,
            expandedDays: expandedDays,
            latestHint: latestHint,
            onOpenCamera: { route = .camera },
            onOpenManual: { route = .manual },
            onOpenLibrary: { route = .library },
            onOpenDatePicker: {
                calendarDate = scope.recordingDate
                showCalendar = true
            },
            onSelectDay: selectDay,
            onShiftWeek: shiftWeek,
            onReturnToCurrentWeek: returnToCurrentWeek,
            onToggleDayExpanded: toggleDayExpanded,
            onJumpToLatestDay: jumpToLatestDay,
            onOpenMeal: { detail = $0 }
        )
        .sprintPage()
        .buttonStyle(.plain)
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: hapticTick)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshForCurrentDayIfNeeded() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshForCurrentDayIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refreshForCurrentDayIfNeeded()
        }
        .sheet(item: $route) { activeRoute in
            recordingSheet(for: activeRoute)
        }
        .sheet(item: $detail) { meal in
            MealPhotoDetailView(meal: meal).legacyTrainingScreen()
        }
        .sheet(isPresented: $showCalendar) {
            MealDatePickerSheet(
                selection: $calendarDate,
                onCancel: { showCalendar = false },
                onConfirm: {
                    let key = MealLocalDay.string(for: calendarDate)
                    expandedDays.insert(key)
                    scope = .day(key)
                    showCalendar = false
                    hapticTick += 1
                }
            )
        }
    }

    @ViewBuilder
    private func recordingSheet(for activeRoute: RecordingRoute) -> some View {
        if activeRoute == .manual {
            MealEditorView(meal: nil, date: scope.recordingDate).legacyTrainingScreen()
        } else {
            MealPhotoComposer(
                mode: .new(date: scope.recordingDate),
                entry: activeRoute == .camera ? .camera : .library
            ) { photos, date, type, note in
                _ = try MealPhotoService().createMeal(
                    photoData: photos,
                    date: date,
                    mealType: type,
                    note: note,
                    context: context
                )
                expandedDays.insert(MealLocalDay.string(for: date))
            }
            .legacyTrainingScreen()
        }
    }

    private func resolvedSections(days: [String]) -> [MealDaySection] {
        switch scope {
        case .week:
            return MealPhotoPresentation.sections(meals, days: days).filter { !$0.meals.isEmpty }
        case .day(let key):
            return MealPhotoPresentation.sections(meals, days: [key])
        }
    }

    private func mealCountsByDay() -> [String: Int] {
        var counts: [String: Int] = [:]
        for meal in meals where meal.isActiveMeal {
            counts[meal.stableLocalDay, default: 0] += 1
        }
        return counts
    }

    private func performAnimated(_ update: () -> Void) {
        if reduceMotion || CloudSyncRuntime.isUITesting {
            update()
        } else {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.86), update)
        }
    }

    private func selectDay(_ key: String) {
        performAnimated {
            scope = .day(key)
            expandedDays.insert(key)
        }
        hapticTick += 1
    }

    private func shiftWeek(_ delta: Int) {
        let nextAnchor = MealHomePresentation.shiftedAnchor(from: scope.anchorDate, weeks: delta)
        let nextDays = MealPhotoPresentation.weekDays(containing: nextAnchor)
        performAnimated {
            scope = .week(anchor: nextAnchor)
            if let latestInNext = meals.first(where: { $0.isActiveMeal && nextDays.contains($0.stableLocalDay) })?.stableLocalDay {
                expandedDays.insert(latestInNext)
            }
        }
        hapticTick += 1
    }

    private func returnToCurrentWeek() {
        performAnimated {
            scope = .week(anchor: .now)
            expandedDays.insert(todayKey)
        }
        hapticTick += 1
    }

    private func toggleDayExpanded(_ key: String) {
        performAnimated {
            if expandedDays.contains(key) {
                expandedDays.remove(key)
            } else {
                expandedDays.insert(key)
            }
        }
        hapticTick += 1
    }

    private func jumpToLatestDay(_ key: String) {
        guard let date = MealLocalDay.date(key) else { return }
        performAnimated {
            scope = .week(anchor: date)
            expandedDays.insert(key)
        }
        hapticTick += 1
    }

    private func refreshForCurrentDayIfNeeded() {
        let today = MealLocalDay.string(for: .now)
        guard today != lastKnownToday else { return }
        lastKnownToday = today
        expandedDays.insert(today)
        if case .week = scope {
            scope = .week(anchor: .now)
        }
    }
}

// MARK: - Main Scroll Container

private struct MealHomeScrollBody: View {
    let scope: MealTimelineScope
    let days: [String]
    let todayKey: String
    let isCurrentWeek: Bool
    let isDayScope: Bool
    let isFuture: Bool
    let sections: [MealDaySection]
    let mealCountsByDay: [String: Int]
    let metrics: MealWeekMetrics
    let expandedDays: Set<String>
    let latestHint: MealLatestDayHint?
    let onOpenCamera: () -> Void
    let onOpenManual: () -> Void
    let onOpenLibrary: () -> Void
    let onOpenDatePicker: () -> Void
    let onSelectDay: (String) -> Void
    let onShiftWeek: (Int) -> Void
    let onReturnToCurrentWeek: () -> Void
    let onToggleDayExpanded: (String) -> Void
    let onJumpToLatestDay: (String) -> Void
    let onOpenMeal: (MealEntry) -> Void

    var body: some View {
        let currentCount = sections.reduce(0) { $0 + $1.meals.count }
        let futureWeek = isFuture || (!isDayScope && MealHomePresentation.isEntireWeekFuture(days: days, todayKey: todayKey))

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                MealHomeHeaderBar(
                    weekRangeText: MealHomePresentation.conciseWeekRange(days: days),
                    isFuture: isFuture,
                    onOpenLibrary: onOpenLibrary,
                    onOpenDatePicker: onOpenDatePicker
                )

                MealCaptureDeck(
                    eyebrow: MealHomePresentation.deckEyebrow(days: days, todayKey: todayKey, isFutureScope: futureWeek),
                    statusLabel: metrics.statusLabel(isFutureScope: futureWeek),
                    metrics: metrics,
                    isRecordingDisabled: isFuture,
                    onOpenCamera: onOpenCamera,
                    onOpenManual: onOpenManual
                )

                MealWeekCalendarCard(
                    scope: scope,
                    days: days,
                    todayKey: todayKey,
                    isCurrentWeek: isCurrentWeek,
                    isDayScope: isDayScope,
                    mealCountsByDay: mealCountsByDay,
                    onSelectDay: onSelectDay,
                    onShiftWeek: onShiftWeek,
                    onReturnToCurrentWeek: onReturnToCurrentWeek
                )

                MealHomeFeedSection(
                    scopeTitle: MealHomePresentation.scopeTitle(scope: scope, days: days, todayKey: todayKey),
                    currentCount: currentCount,
                    isCurrentWeek: isCurrentWeek,
                    isDayScope: isDayScope,
                    todayKey: todayKey,
                    sections: sections,
                    expandedDays: expandedDays,
                    latestHint: latestHint,
                    onToggleDayExpanded: onToggleDayExpanded,
                    onJumpToLatestDay: onJumpToLatestDay,
                    onOpenMeal: onOpenMeal
                )

                MealWeekReviewEntryCard(
                    recordingDate: scope.recordingDate,
                    subtitle: MealHomePresentation.reviewSubtitle(metrics: metrics, isCurrentWeek: isCurrentWeek)
                )
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }
}

// MARK: - Inline Editorial Header + Symmetric Light-Glass Menu

private struct MealHomeHeaderBar: View {
    let weekRangeText: String
    let isFuture: Bool
    let onOpenLibrary: () -> Void
    let onOpenDatePicker: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 30

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    titleText
                    if !weekRangeText.isEmpty {
                        rangeText
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    titleText
                    if !weekRangeText.isEmpty {
                        rangeText
                    }
                }
            }

            Spacer(minLength: 8)

            Menu {
                Button("从相册补录", systemImage: "photo.on.rectangle", action: onOpenLibrary)
                    .disabled(isFuture)
                Button("选择日期", systemImage: "calendar", action: onOpenDatePicker)
                    .accessibilityIdentifier("饮食-选择日期")
                    .accessibilityLabel("选择饮食日期")
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AppTheme.ink)
                    .frame(width: 46, height: 46)
                    .contentShape(Rectangle())
            }
            .floatingGlassSurface(cornerRadius: 23)
            .accessibilityLabel("饮食更多操作")
            .accessibilityIdentifier("饮食-更多")
        }
        .frame(minHeight: AppTheme.minimumTouchTarget)
    }

    private var titleText: some View {
        Text("饮食")
            .font(.system(size: min(titleSize, 42), weight: .heavy))
            .tracking(-0.8)
            .foregroundStyle(AppTheme.ink)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    private var rangeText: some View {
        Text(weekRangeText)
            .font(AppTheme.Typography.body)
            .monospacedDigit()
            .foregroundStyle(AppTheme.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}

// MARK: - Light Capture Deck (Aligned with TR-01 / ME-01 Pure-Light Tokens)

private struct MealCaptureDeck: View {
    let eyebrow: String
    let statusLabel: String
    let metrics: MealWeekMetrics
    let isRecordingDisabled: Bool
    let onOpenCamera: () -> Void
    let onOpenManual: () -> Void

    private var showsAssessedAccent: Bool {
        metrics.assessedCount > 0 && !isRecordingDisabled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 8) {
                Text(eyebrow)
                    .font(AppTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 6)
                MealCaptureStatusPill(label: statusLabel, isAssessed: showsAssessedAccent)
            }

            MealCaptureKPIStrip(metrics: metrics)

            MealCaptureActionButtons(
                isDisabled: isRecordingDisabled,
                onOpenCamera: onOpenCamera,
                onOpenManual: onOpenManual
            )

            if isRecordingDisabled {
                MealFutureReadOnlyNotice()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.heroCardCornerRadius, style: .continuous)
        )
    }
}

private struct MealCaptureStatusPill: View {
    let label: String
    let isAssessed: Bool

    var body: some View {
        HStack(spacing: 5) {
            if isAssessed {
                Circle()
                    .fill(AppTheme.completedGreen)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
            }
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isAssessed ? AppTheme.completedGreen : AppTheme.secondaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(AppTheme.background, in: Capsule())
    }
}

private struct MealFutureReadOnlyNotice: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "clock")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .accessibilityHidden(true)
            Text("所选日期尚未到达，暂不可提前记录")
                .font(AppTheme.Typography.caption)
                .foregroundStyle(AppTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct MealCaptureKPIStrip: View {
    let metrics: MealWeekMetrics

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var kpiSize: CGFloat = 24

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                kpiCell(value: "\(metrics.activeDayCount)", unit: "/7天", label: "已记天数")
                kpiCell(value: "\(metrics.mealCount)", unit: "餐", label: "餐食条数")
                kpiCell(value: "\(metrics.photoCount)", unit: "张", label: "实拍原图")
            }
        } else {
            HStack(spacing: 0) {
                kpiCell(value: "\(metrics.activeDayCount)", unit: "/7天", label: "已记天数")
                    .frame(maxWidth: .infinity, alignment: .leading)
                dividerBar
                kpiCell(value: "\(metrics.mealCount)", unit: "餐", label: "餐食条数")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 12)
                dividerBar
                kpiCell(value: "\(metrics.photoCount)", unit: "张", label: "实拍原图")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 12)
            }
        }
    }

    private var dividerBar: some View {
        Rectangle()
            .fill(AppTheme.line)
            .frame(width: 0.5, height: 32)
            .accessibilityHidden(true)
    }

    private func kpiCell(value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: min(kpiSize, 32), weight: .bold))
                    .monospacedDigit()
                    .tracking(-0.7)
                    .foregroundStyle(AppTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(1)
            }
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppTheme.secondaryText)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MealCaptureActionButtons: View {
    let isDisabled: Bool
    let onOpenCamera: () -> Void
    let onOpenManual: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 9) {
                MealCameraActionButton(isDisabled: isDisabled, action: onOpenCamera)
                MealManualActionButton(isDisabled: isDisabled, action: onOpenManual)
            }
        } else {
            HStack(spacing: 9) {
                MealCameraActionButton(isDisabled: isDisabled, action: onOpenCamera)
                MealManualActionButton(isDisabled: isDisabled, action: onOpenManual)
            }
        }
    }
}

private struct MealCameraActionButton: View {
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AppTheme.ink)
                    .frame(width: 28, height: 28)
                    .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                Text("拍照记录")
                    .font(AppTheme.Typography.body.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(AppTheme.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .disabled(isDisabled)
        .accessibilityIdentifier("饮食-拍照记餐")
    }
}

private struct MealManualActionButton: View {
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 14, weight: .semibold))
                    .accessibilityHidden(true)
                Text("手动记录")
                    .font(AppTheme.Typography.body)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(AppTheme.ink)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(AppTheme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .disabled(isDisabled)
        .accessibilityIdentifier("饮食-手动记录")
    }
}

// MARK: - Compact Week Calendar Card (Streak Ribbon + < / > & Swipe Navigation)

private struct MealWeekCalendarCard: View {
    let scope: MealTimelineScope
    let days: [String]
    let todayKey: String
    let isCurrentWeek: Bool
    let isDayScope: Bool
    let mealCountsByDay: [String: Int]
    let onSelectDay: (String) -> Void
    let onShiftWeek: (Int) -> Void
    let onReturnToCurrentWeek: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MealWeekCalendarHeader(
                monthTitle: MealHomePresentation.chineseMonthHeader(days: days),
                isCurrentWeekOverview: isCurrentWeek && !isDayScope,
                onShiftWeek: onShiftWeek,
                onReturnToCurrentWeek: onReturnToCurrentWeek
            )

            if dynamicTypeSize.isAccessibilitySize {
                ScrollView(.horizontal, showsIndicators: false) {
                    MealWeekDayGrid(
                        scope: scope,
                        days: days,
                        todayKey: todayKey,
                        mealCountsByDay: mealCountsByDay,
                        fixedWidth: 50,
                        onSelectDay: onSelectDay
                    )
                }
            } else {
                MealWeekDayGrid(
                    scope: scope,
                    days: days,
                    todayKey: todayKey,
                    mealCountsByDay: mealCountsByDay,
                    fixedWidth: nil,
                    onSelectDay: onSelectDay
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 28)
                        .onEnded { value in
                            guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                            if value.translation.width < -36 {
                                onShiftWeek(1)
                            } else if value.translation.width > 36 {
                                onShiftWeek(-1)
                            }
                        }
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
        )
    }
}

private struct MealWeekCalendarHeader: View {
    let monthTitle: String
    let isCurrentWeekOverview: Bool
    let onShiftWeek: (Int) -> Void
    let onReturnToCurrentWeek: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                monthStepper
                returnButton
            }
        } else {
            HStack(alignment: .center, spacing: 6) {
                monthStepper
                Spacer(minLength: 6)
                returnButton
            }
        }
    }

    private var monthStepper: some View {
        HStack(spacing: 5) {
            Button { onShiftWeek(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AppTheme.ink)
                    .frame(width: 28, height: 28)
                    .background(AppTheme.background, in: Circle())
                    .frame(minWidth: 36, minHeight: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("上一周")
            .accessibilityIdentifier("饮食-上一周")

            Text(monthTitle)
                .font(AppTheme.Typography.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(AppTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Button { onShiftWeek(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AppTheme.ink)
                    .frame(width: 28, height: 28)
                    .background(AppTheme.background, in: Circle())
                    .frame(minWidth: 36, minHeight: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("下一周")
            .accessibilityIdentifier("饮食-下一周")
        }
    }

    private var returnButton: some View {
        Button(action: onReturnToCurrentWeek) {
            if isCurrentWeekOverview {
                Text("当前周")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 6)
                    .frame(minWidth: AppTheme.minimumTouchTarget, minHeight: 36)
            } else {
                Text("回本周")
                    .font(AppTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .frame(minWidth: AppTheme.minimumTouchTarget, minHeight: 28)
                    .background(AppTheme.background, in: Capsule())
                    .frame(minHeight: 36)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("本周")
        .accessibilityIdentifier("饮食-回本周")
    }
}

private struct MealWeekDayGrid: View {
    let scope: MealTimelineScope
    let days: [String]
    let todayKey: String
    let mealCountsByDay: [String: Int]
    let fixedWidth: CGFloat?
    let onSelectDay: (String) -> Void

    var body: some View {
        let runs = MealHomePresentation.streakRuns(days: days, mealCountsByDay: mealCountsByDay, todayKey: todayKey)
        ZStack(alignment: .topLeading) {
            if fixedWidth == nil && !runs.isEmpty {
                GeometryReader { geo in
                    let colW = geo.size.width / CGFloat(max(days.count, 1))
                    ForEach(Array(runs.enumerated()), id: \.offset) { _, run in
                        let startX = CGFloat(run.startColumn) * colW + (colW - 32) / 2
                        let endX = CGFloat(run.endColumn + 1) * colW - (colW - 32) / 2
                        Capsule()
                            .fill(AppTheme.streakRibbon)
                            .frame(width: max(32, endX - startX), height: 32)
                            .offset(x: startX, y: 17)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }

            HStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.element) { index, key in
                    MealWeekDayCell(
                        weekdayLabel: MealHomePresentation.weekdayShort(index),
                        dayKey: key,
                        count: mealCountsByDay[key, default: 0],
                        isSelected: scope == .day(key),
                        isToday: key == todayKey,
                        isFuture: key > todayKey,
                        fixedWidth: fixedWidth,
                        onTap: { onSelectDay(key) }
                    )
                }
            }
        }
    }
}

private struct MealWeekDayCell: View {
    let weekdayLabel: String
    let dayKey: String
    let count: Int
    let isSelected: Bool
    let isToday: Bool
    let isFuture: Bool
    let fixedWidth: CGFloat?
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 3) {
                Text(weekdayLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(height: 14)

                Text(MealHomePresentation.dayNumberText(dayKey))
                    .font(.system(size: 13.5, weight: (isSelected || isToday) ? .bold : .semibold))
                    .monospacedDigit()
                    .foregroundStyle(textColor)
                    .frame(width: 32, height: 32)
                    .background(circleFill, in: Circle())

                Text(count > 0 ? "\(count)餐" : " ")
                    .font(.system(size: 10, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.ink)
                    .frame(height: 13)
            }
            .frame(width: fixedWidth, alignment: .center)
            .frame(maxWidth: fixedWidth == nil ? .infinity : nil, minHeight: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFuture && count == 0 ? "\(dayKey)，未来日期" : "\(dayKey)，\(count)条餐食")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("饮食-周日期-\(dayKey)")
    }

    private var circleFill: Color {
        if isSelected { return AppTheme.ink }
        if isToday { return AppTheme.accent }
        return .clear
    }

    private var textColor: Color {
        if isSelected { return .white }
        if isToday { return AppTheme.ink }
        if count > 0 { return AppTheme.ink }
        if isFuture { return AppTheme.subtleMark }
        return AppTheme.secondaryText
    }
}

// MARK: - Feed Section (Scope Bar + Empty Jump Card / Day Groups + Honest Disclaimer)

private struct MealHomeFeedSection: View {
    let scopeTitle: String
    let currentCount: Int
    let isCurrentWeek: Bool
    let isDayScope: Bool
    let todayKey: String
    let sections: [MealDaySection]
    let expandedDays: Set<String>
    let latestHint: MealLatestDayHint?
    let onToggleDayExpanded: (String) -> Void
    let onJumpToLatestDay: (String) -> Void
    let onOpenMeal: (MealEntry) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) {
                        scopeHeaderTitle
                        scopeHeaderCount
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        scopeHeaderTitle
                        Spacer(minLength: 6)
                        scopeHeaderCount
                    }
                }
            }
            .padding(.top, 2)
            .padding(.horizontal, 2)

            if sections.isEmpty {
                VStack(alignment: .leading, spacing: 13) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isCurrentWeek ? "本周还没有餐食记录" : "当周还没有餐食记录")
                            .font(AppTheme.Typography.sectionTitle)
                            .foregroundStyle(AppTheme.ink)
                        Text("随手拍下包装或餐盘即可留档，周末统一评估；\n未记录只表示没有餐食记录，不代表没有吃。")
                            .font(AppTheme.Typography.caption)
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let hint = latestHint {
                        MealLatestRecordJumpCard(hint: hint) {
                            onJumpToLatestDay(hint.dayKey)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    AppTheme.surface,
                    in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
                )
            } else {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(sections) { section in
                        MealDaySectionBlock(
                            section: section,
                            todayKey: todayKey,
                            isDayScope: isDayScope,
                            isExpanded: isDayScope || expandedDays.contains(section.id),
                            onToggle: { onToggleDayExpanded(section.id) },
                            onOpenMeal: onOpenMeal
                        )
                    }
                }

                Text("未记录只表示没有餐食记录，不代表没有吃。")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
            }
        }
    }

    private var scopeHeaderTitle: some View {
        Text(scopeTitle)
            .font(AppTheme.Typography.sectionTitle)
            .foregroundStyle(AppTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("饮食-浏览范围")
    }

    private var scopeHeaderCount: some View {
        Text("已记录\(currentCount)条餐食")
            .font(AppTheme.Typography.caption)
            .monospacedDigit()
            .foregroundStyle(AppTheme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("饮食-已记录餐数")
    }
}

private struct MealLatestRecordJumpCard: View {
    let hint: MealLatestDayHint
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                if !hint.previewPhotos.isEmpty {
                    HStack(spacing: -6) {
                        ForEach(hint.previewPhotos) { photo in
                            MealStoredPhoto(photo: photo, maxPixelSize: 120)
                                .frame(width: 28, height: 36)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(AppTheme.background, lineWidth: 1.5)
                                }
                        }
                    }
                    .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("查看最近记录 · \(hint.shortDateLabel)")
                        .font(AppTheme.Typography.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.ink)
                    Text(hint.statusSummary)
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.secondaryText)
                }

                Spacer(minLength: 6)

                Image(systemName: "arrow.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AppTheme.ink)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTouchTarget, alignment: .leading)
            .background(
                AppTheme.background,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityIdentifier("饮食-跳转最近记录")
    }
}

// MARK: - Day Section & Portrait Photo Evidence Card

private struct MealDaySectionBlock: View {
    let section: MealDaySection
    let todayKey: String
    let isDayScope: Bool
    let isExpanded: Bool
    let onToggle: () -> Void
    let onOpenMeal: (MealEntry) -> Void

    private var photoTotal: Int {
        section.meals.reduce(0) { $0 + $1.mealPhotos.count }
    }

    private var metaText: String {
        if photoTotal > 0 {
            return "\(section.meals.count) 餐 · \(photoTotal) 图"
        }
        return "\(section.meals.count) 餐"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if isDayScope {
                headerRow
                    .accessibilityIdentifier("饮食-日期分组-\(section.id)")
            } else {
                Button(action: onToggle) {
                    headerRow
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("饮食-日期分组-\(section.id)")
            }

            if !isExpanded {
                let preview = Array(section.meals.flatMap(\.mealPhotos).prefix(6))
                if !preview.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(preview) { photo in
                            MealStoredPhoto(photo: photo, maxPixelSize: 160)
                                .frame(width: 38, height: 48)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 2)
                    .accessibilityHidden(true)
                }
            } else if section.meals.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(section.id > todayKey ? "未来日期" : "这一天还没有餐食记录")
                        .font(AppTheme.Typography.body)
                        .foregroundStyle(AppTheme.ink)
                    if section.id > todayKey {
                        Text("到达当天后可拍照或手动记录餐食。")
                            .font(AppTheme.Typography.caption)
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    AppTheme.surface,
                    in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
                )
            } else {
                ForEach(section.meals) { meal in
                    MealEvidenceCardRow(meal: meal) {
                        onOpenMeal(meal)
                    }
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(MealHomePresentation.compactDateTitle(section.id, todayKey: todayKey))
                .font(AppTheme.Typography.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.eyebrowText)
            Spacer(minLength: 8)
            if section.id <= todayKey || !section.meals.isEmpty {
                Text(metaText)
                    .font(AppTheme.Typography.caption)
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.secondaryText)
            }
            if !isDayScope {
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
        .padding(.horizontal, 2)
        .frame(minHeight: 34)
        .contentShape(Rectangle())
    }
}

private struct MealEvidenceCardRow: View {
    let meal: MealEntry
    let onTap: () -> Void

    var body: some View {
        let photos = meal.mealPhotos
        let hasPhotos = !photos.isEmpty

        Button(action: onTap) {
            HStack(alignment: hasPhotos ? .center : .top, spacing: 12) {
                MealEvidenceLeadingMedia(photo: photos.first)

                MealEvidenceTextColumn(
                    meal: meal,
                    photoCount: photos.count,
                    calorieBadge: MealHomePresentation.calorieBadgeText(for: meal)
                )

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.subtleMark)
                    .padding(.top, hasPhotos ? 0 : 12)
            }
            .padding(.horizontal, hasPhotos ? 10 : 14)
            .padding(.trailing, hasPhotos ? 4 : 0)
            .padding(.vertical, hasPhotos ? 9 : 12)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityIdentifier("饮食-餐食-\(meal.id.uuidString)")
    }
}

private struct MealEvidenceLeadingMedia: View {
    let photo: MealPhotoAttachment?

    var body: some View {
        if let photo {
            MealStoredPhoto(photo: photo, maxPixelSize: 280)
                .frame(width: 58, height: 74)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            Image(systemName: "text.alignleft")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .frame(width: 40, height: 40)
                .background(AppTheme.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.top, 2)
                .accessibilityHidden(true)
        }
    }
}

private struct MealEvidenceTextColumn: View {
    let meal: MealEntry
    let photoCount: Int
    let calorieBadge: String?

    var body: some View {
        let hasPhotos = photoCount > 0
        let isAssessed = meal.photoReviewStatus == "已评估"

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle()
                    .fill(MealHomePresentation.mealTypeDotColor(meal.mealType))
                    .frame(width: 5, height: 5)
                    .accessibilityHidden(true)
                Text("\(meal.mealType.title) · \(MealPhotoPresentation.time(meal))")
                    .font(AppTheme.Typography.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(1)
            }

            Text(MealPhotoPresentation.title(meal))
                .font(AppTheme.Typography.body.weight(.bold))
                .foregroundStyle(AppTheme.ink)
                .lineLimit(hasPhotos ? 2 : 5)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)

            HStack(spacing: 6) {
                if hasPhotos {
                    MealEvidenceStatusPill(text: meal.photoReviewStatus, isAssessed: isAssessed)
                    Text("\(photoCount) 张照片")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.secondaryText)
                } else {
                    MealEvidenceStatusPill(text: "手动记录", isAssessed: false)
                }
                if let calorieBadge {
                    MealEvidenceStatusPill(text: calorieBadge, isAssessed: isAssessed)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MealEvidenceStatusPill: View {
    let text: String
    let isAssessed: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(isAssessed ? AppTheme.completedGreen : AppTheme.secondaryText)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(AppTheme.background, in: Capsule())
    }
}

// MARK: - Secondary Entry Card (Replaces Legacy EditorialRow)

private struct MealWeekReviewEntryCard: View {
    let recordingDate: Date
    let subtitle: String

    var body: some View {
        NavigationLink {
            MealWeekReviewView(date: recordingDate).legacyTrainingScreen()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar.badge.checkmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AppTheme.ink)
                    .frame(width: 36, height: 36)
                    .background(AppTheme.background, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("餐食周回顾")
                        .font(AppTheme.Typography.body.weight(.bold))
                        .foregroundStyle(AppTheme.ink)
                    Text(subtitle)
                        .font(AppTheme.Typography.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.subtleMark)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityIdentifier("饮食-餐食周回顾")
    }
}

// MARK: - Embedded Date Picker Sheet (NU-02)

private struct MealDatePickerSheet: View {
    @Binding var selection: Date
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    DatePicker("饮食日期", selection: $selection, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(AppTheme.ink)
                        .padding(12)
                        .background(
                            AppTheme.surface,
                            in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous)
                        )
                        .accessibilityIdentifier("饮食-日期选择器")
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .sprintPage()
            .navigationTitle("选择日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", action: onCancel)
                        .font(AppTheme.Typography.body)
                        .foregroundStyle(AppTheme.secondaryText)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", action: onConfirm)
                        .font(AppTheme.Typography.body.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                        .frame(minHeight: AppTheme.minimumTouchTarget)
                }
            }
        }
    }
}
