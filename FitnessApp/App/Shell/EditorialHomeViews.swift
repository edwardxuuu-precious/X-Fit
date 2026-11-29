import Charts
import SwiftData
import SwiftUI
import UIKit

enum EditorialTheme {
    static let paper = AppTheme.background
    static let ink = AppTheme.ink
    static let muted = AppTheme.secondaryText
    static let line = AppTheme.line
    static let sage = AppTheme.surface
    static let lime = AppTheme.accent
}

extension View {
    func editorialPage() -> some View {
        sprintPage()
    }
    func legacyTrainingScreen() -> some View {
        sprintPage()
    }
}

struct EditorialHeading: View {
    let title: String
    let eyebrow: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title.replacingOccurrences(of: "。", with: ""))
                .font(.title.bold()).tracking(-0.6).accessibilityIdentifier(title)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EditorialRow: View {
    let title: String
    var subtitle: String? = nil
    var icon: String? = nil
    var body: some View {
        HStack(spacing: 12) {
            if let icon { Image(systemName: icon).font(.system(size: 22, weight: .regular)).frame(width: 28).foregroundStyle(EditorialTheme.ink).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.medium))
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(EditorialTheme.muted) }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(EditorialTheme.muted).accessibilityHidden(true)
        }.frame(minHeight: 52).contentShape(Rectangle()).padding(.vertical, 4)
            .overlay(alignment: .bottom) { EditorialTheme.line.frame(height: 0.5) }
    }
}

struct EditorialPrimary: View {
    let title: String
    var icon: String? = nil
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        HStack(spacing: 13) {
            if let icon {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink).frame(width: 36, height: 36)
                    .background(EditorialTheme.lime, in: RoundedRectangle(cornerRadius: 11)).accessibilityHidden(true)
            }
            Text(title); Spacer(minLength: 10); Image(systemName: "arrow.right").accessibilityHidden(true)
        }
        .font(.subheadline.bold()).foregroundStyle(.white)
        .padding(.horizontal, icon == nil ? 17 : 10).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 56)
        .background(EditorialTheme.ink, in: RoundedRectangle(cornerRadius: 16))
        .opacity(isEnabled ? 1 : 0.4).contentShape(RoundedRectangle(cornerRadius: 16))
    }
}


struct EditorialTabBar: View {
    @Binding var selection: Int
    private let tabs = [("训练", "dumbbell"), ("饮食", "fork.knife"), ("进展", "chart.xyaxis.line"), ("工具", "square.grid.2x2"), ("我的", "person")]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { index in
                Button { selection = index } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tabs[index].1).font(.system(size: 21, weight: selection == index ? .semibold : .regular))
                            .frame(height: 24)
                            .accessibilityHidden(true)
                        Text(tabs[index].0)
                            .font(.caption2.weight(selection == index ? .semibold : .regular))
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .lineLimit(1)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 2).padding(.vertical, 5)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(selection == index ? EditorialTheme.lime : .clear, in: Capsule())
                    .foregroundStyle(selection == index ? EditorialTheme.ink : EditorialTheme.muted)
                    .contentShape(Rectangle())
                }.accessibilityLabel(tabs[index].0).accessibilityIdentifier("主导航-" + tabs[index].0)
                    .accessibilityAddTraits(selection == index ? .isSelected : [])
            }
        }.buttonStyle(.plain).padding(6)
            .floatingGlassSurface(cornerRadius: 32)
            .padding(.horizontal, 14).padding(.top, 5).padding(.bottom, 6)
            .accessibilityElement(children: .contain).accessibilityIdentifier("主导航")
            .modifier(EditorialTabAccessibility())
    }
}

private struct SprintTrainingEmblem: View {
    var symbol = "figure.strengthtraining.traditional"
    var body: some View {
        ZStack {
            SprintIcon(systemName: symbol, size: 124, prominent: true).rotationEffect(.degrees(-8))
            VStack(spacing: 6) {
                Capsule().frame(width: 29, height: 5)
                Capsule().frame(width: 21, height: 5)
            }.rotationEffect(.degrees(-32)).offset(x: -64, y: -31)
            Capsule().frame(width: 16, height: 4).rotationEffect(.degrees(-35)).offset(x: 64, y: 46)
        }.foregroundStyle(EditorialTheme.ink).frame(width: 162, height: 148).accessibilityHidden(true)
    }
}

private struct SprintShortcut: View {
    let title: String
    let icon: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 28, weight: .regular)).accessibilityHidden(true)
            Text(title).font(.caption).foregroundStyle(EditorialTheme.muted)
        }.frame(maxWidth: .infinity, minHeight: 76).contentShape(Rectangle())
    }
}

private struct EditorialTabAccessibility: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.accessibilityAddTraits(.isTabBar) }
        else { content }
    }
}

private enum HomeActualRecord: Identifiable {
    case session(WorkoutSession)
    case rope(JumpRopeEntry)

    var id: String {
        switch self {
        case .session(let session): return "session:" + session.id.uuidString
        case .rope(let entry): return "rope:" + entry.id.uuidString
        }
    }

    var scheduledWorkoutID: UUID? {
        switch self {
        case .session(let session): return session.scheduledWorkoutID
        case .rope(let entry): return entry.scheduledWorkoutID
        }
    }

    var detailIdentifier: String {
        switch self {
        case .session(let session): return "训练-查看记录-" + session.id.uuidString
        case .rope(let entry): return "训练-查看跳绳记录-" + entry.id.uuidString
        }
    }

    static func all(in summary: TrainingDaySummary) -> [Self] {
        summary.recordedSessions.map(Self.session) + summary.jumpRopeEntries.map(Self.rope)
    }
}

private enum HomeActualMetric {
    case ropeCount(Int?)
}

private struct TrainingDatePresentation {
    let key: String
    let weekday: String
    let number: String
    let isToday: Bool
    let isSelected: Bool
    let symbolName: String?
    let showsFutureDot: Bool
    let accessibilityLabel: String
    let onSelect: () -> Void
}

extension TrainingDaySummary {
    var homeDateStatus: (symbolName: String?, label: String) {
        if hasActualRecords && feedback.isPartial {
            return ("checkmark.circle.fill", "训练已结束，" + feedback.label)
        }
        return (feedback.tone == .none ? nil : feedback.symbolName, feedback.label)
    }
}

private final class TrainingDateButton: UIView {
    var onSelect: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(selectDate)))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func selectDate() { onSelect?() }

    override func accessibilityActivate() -> Bool {
        guard let onSelect else { return false }
        onSelect()
        return true
    }
}

private final class TrainingDateTile: UIView {
    private let button = TrainingDateButton(frame: .zero)
    private let weekday = UILabel()
    private let number = UILabel()
    private let badge = UIView()
    private let feedback = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)
        let stack = UIStackView(arrangedSubviews: [weekday, badge, feedback])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(stack)
        number.textAlignment = .center
        number.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(number)
        badge.layer.cornerRadius = 18
        feedback.contentMode = .center
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            button.topAnchor.constraint(equalTo: topAnchor),
            button.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            badge.widthAnchor.constraint(equalToConstant: 36),
            badge.heightAnchor.constraint(equalToConstant: 36),
            number.leadingAnchor.constraint(equalTo: badge.leadingAnchor),
            number.trailingAnchor.constraint(equalTo: badge.trailingAnchor),
            number.topAnchor.constraint(equalTo: badge.topAnchor),
            number.bottomAnchor.constraint(equalTo: badge.bottomAnchor),
            feedback.widthAnchor.constraint(equalToConstant: 14),
            feedback.heightAnchor.constraint(equalToConstant: 11)
        ])
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ day: TrainingDatePresentation) {
        let fontTraits = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            ? UITraitCollection(preferredContentSizeCategory: .extraExtraExtraLarge) : traitCollection
        let caption = UIFont.preferredFont(forTextStyle: .caption2, compatibleWith: fontTraits)
        weekday.font = day.isToday ? .systemFont(ofSize: caption.pointSize, weight: .bold) : caption
        weekday.text = day.isToday ? "今" : day.weekday
        weekday.textColor = UIColor(day.isToday ? EditorialTheme.ink : EditorialTheme.muted)
        number.font = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: fontTraits)
        number.text = day.number
        number.textColor = UIColor(EditorialTheme.ink)
        badge.backgroundColor = day.isSelected ? UIColor(EditorialTheme.lime) : .clear
        if day.showsFutureDot {
            feedback.image = UIImage(systemName: "circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 4))
            feedback.tintColor = UIColor(EditorialTheme.muted)
        } else {
            feedback.image = day.symbolName.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 10)) }
            feedback.tintColor = UIColor(EditorialTheme.ink)
        }
        button.accessibilityTraits = day.isSelected ? [.button, .selected] : .button
        button.accessibilityIdentifier = "训练日期-" + day.key
        button.accessibilityLabel = day.accessibilityLabel
        button.accessibilityValue = (day.isToday ? "今天，" : "") + (day.isSelected ? "已选中" : "未选中")
        button.onSelect = day.onSelect
    }
}

private final class TrainingDateScrollView: UIScrollView {
    var didLayout: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        didLayout?()
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGestureRecognizer {
            let velocity = panGestureRecognizer.velocity(in: self)
            if abs(velocity.y) > abs(velocity.x) { return false }
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
}

private struct TrainingDateScroller: UIViewRepresentable {
    let selectedDate: Date
    let today: Date
    let timeZone: TimeZone
    let navigationRevision: Int
    let daySize: CGSize
    let dayContent: (Date, String) -> TrainingDatePresentation
    let onTodayVisibilityChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> TrainingDateScrollView {
        let view = TrainingDateScrollView(frame: .zero)
        view.backgroundColor = .clear
        view.showsHorizontalScrollIndicator = false
        view.alwaysBounceHorizontal = true
        view.alwaysBounceVertical = false
        view.isDirectionalLockEnabled = true
        view.contentInsetAdjustmentBehavior = .never
        view.accessibilityIdentifier = "训练日期滚动"
        view.delegate = context.coordinator
        context.coordinator.scrollView = view
        view.didLayout = { [weak coordinator = context.coordinator] in
            coordinator?.layoutDates()
        }
        return view
    }

    func updateUIView(_ view: TrainingDateScrollView, context: Context) {
        context.coordinator.update(self)
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        private var parent: TrainingDateScroller
        private var timeline: TrainingDateStripTimeline
        private var navigationRevision: Int?
        private var requestedOffset: Int?
        private var isPositioning = false
        private var lastTodayVisibility: Bool?
        private var lastViewportWidth: CGFloat = 0
        private var tiles: [Int: TrainingDateTile] = [:]
        weak var scrollView: TrainingDateScrollView?

        init(_ parent: TrainingDateScroller) {
            self.parent = parent
            timeline = TrainingDateStripTimeline(around: parent.selectedDate, timeZone: parent.timeZone)
        }

        func update(_ parent: TrainingDateScroller) {
            guard let scrollView else { return }
            let oldDayWidth = self.parent.daySize.width
            let centerIndex = (scrollView.contentOffset.x + lastViewportWidth / 2) / oldDayWidth
            let resized = self.parent.daySize != parent.daySize
            self.parent = parent
            let rebased = !timeline.contains(parent.selectedDate)
            if rebased {
                timeline = TrainingDateStripTimeline(around: parent.selectedDate, timeZone: parent.timeZone)
                for tile in tiles.values { tile.removeFromSuperview() }
                tiles.removeAll()
            }
            if navigationRevision != parent.navigationRevision || rebased {
                navigationRevision = parent.navigationRevision
                requestedOffset = timeline.offset(of: parent.selectedDate)
            }
            scrollView.contentSize = CGSize(width: CGFloat(TrainingDateStripTimeline.offsets.count) * parent.daySize.width,
                                            height: parent.daySize.height)
            if resized, requestedOffset == nil, lastViewportWidth > 0 {
                let x = centerIndex * parent.daySize.width - scrollView.bounds.width / 2
                scrollView.setContentOffset(CGPoint(x: clampedPosition(x), y: 0), animated: false)
            }
            updateTiles(refresh: true)
            scrollView.setNeedsLayout()
        }

        func layoutDates() {
            guard let scrollView, scrollView.bounds.width > 0, scrollView.bounds.height > 0 else { return }
            if let offset = requestedOffset, !isPositioning {
                isPositioning = true
                requestedOffset = nil
                let index = offset - TrainingDateStripTimeline.offsets.lowerBound
                let x = (CGFloat(index) + 0.5) * parent.daySize.width - scrollView.bounds.width / 2
                scrollView.setContentOffset(CGPoint(x: clampedPosition(x), y: 0), animated: false)
                isPositioning = false
            }
            lastViewportWidth = scrollView.bounds.width
            updateTiles()
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            updateTiles()
        }

        private func clampedPosition(_ x: CGFloat) -> CGFloat {
            guard let scrollView else { return 0 }
            return min(max(0, x), max(0, scrollView.contentSize.width - scrollView.bounds.width))
        }

        private func frame(at index: Int) -> CGRect {
            CGRect(x: CGFloat(index) * parent.daySize.width, y: 0,
                   width: parent.daySize.width, height: parent.daySize.height)
        }

        private func updateTiles(refresh: Bool = false) {
            guard let scrollView, scrollView.bounds.width > 0, scrollView.bounds.height > 0,
                  requestedOffset == nil else { return }
            let count = TrainingDateStripTimeline.offsets.count
            let first = min(count - 1, max(0, Int(floor(scrollView.bounds.minX / parent.daySize.width)) - 1))
            let end = max(first + 1, min(count, Int(ceil(scrollView.bounds.maxX / parent.daySize.width)) + 1))
            let visibleRange = first..<end
            for index in Array(tiles.keys) where !visibleRange.contains(index) {
                tiles.removeValue(forKey: index)?.removeFromSuperview()
            }
            // Own only the visible dates plus one buffer at each edge; no prepared/hidden cells.
            for index in visibleRange {
                let existing = tiles[index]
                let tile = existing ?? TrainingDateTile(frame: frame(at: index))
                tile.frame = frame(at: index)
                if existing == nil {
                    tiles[index] = tile
                    scrollView.addSubview(tile)
                }
                if existing == nil || refresh {
                    let day = timeline.date(at: TrainingDateStripTimeline.offsets.lowerBound + index)
                    let key = TrainingLocalDate.key(day, timeZone: timeline.timeZone)
                    tile.configure(parent.dayContent(day, key))
                }
            }
            let todayOffset = timeline.offset(of: parent.today)
            let todayIndex = todayOffset - TrainingDateStripTimeline.offsets.lowerBound
            let visible = timeline.contains(parent.today) && scrollView.bounds.contains(frame(at: todayIndex))
            guard visible != lastTodayVisibility else { return }
            lastTodayVisibility = visible
            DispatchQueue.main.async { [weak self] in
                guard let self, self.lastTodayVisibility == visible else { return }
                self.parent.onTodayVisibilityChange(visible)
            }
        }
    }
}

private struct TrainingContinuousDateStrip: View {
    let selectedDate: Date
    let today: Date
    let timeZone: TimeZone
    let navigationRevision: Int
    let dayContent: (Date, String) -> TrainingDatePresentation
    let onTodayVisibilityChange: (Bool) -> Void
    @ScaledMetric(relativeTo: .headline) private var minimumDayWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .caption2) private var stripHeight: CGFloat = 80

    var body: some View {
        GeometryReader { geometry in
            let dayWidth = max(44, max(minimumDayWidth, geometry.size.width / 7))
            TrainingDateScroller(selectedDate: selectedDate, today: today, timeZone: timeZone,
                navigationRevision: navigationRevision,
                daySize: CGSize(width: dayWidth, height: geometry.size.height),
                dayContent: dayContent, onTodayVisibilityChange: onTodayVisibilityChange)
        }
        .frame(height: stripHeight)
    }
}

struct EditorialTrainingHomeView: View {
    private struct WatchRideSelection: Hashable {
        let id: UUID
        let localDay: String
    }

    @Environment(AppleWatchCyclingSync.self) private var cycling
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \ScheduledWorkout.plannedDate) private var schedules: [ScheduledWorkout]
    @Query private var sets: [SetLog]
    @Query private var sessionExercises: [SessionExercise]
    @Query private var rope: [JumpRopeEntry]
    @Query private var programLinks: [ProgramWorkoutLink]
    @Query private var programRevisions: [TrainingProgramRevision]
    @Query private var catalog: [Exercise]
    @State private var selection = TrainingDateSelection.shared
    @State private var activeID: UUID?
    @State private var showActive = false
    @State private var error: String?
    @State private var starting = false
    @State private var isVisible = false
    @State private var recordingCardio: ScheduledWorkout?
    @State private var selectedWatchRide: WatchRideSelection?
    @State private var watchRideError: String?
    @State private var addingCardio = false
    @State private var reschedulingPastPlan: ScheduledWorkout?
    @State private var rescheduleUndo: ScheduleManagementUndo?
    @State private var rescheduleMessage: String?
    @State private var rescheduledID: UUID?
    @State private var viewingRescheduledDay: String?
    @State private var isTodayVisible = true
    @ScaledMetric(relativeTo: .largeTitle) private var ropeCountSize = 48

    private var progress: [UUID: TrainingWorkSetProgress] {
        Dictionary(grouping: sets.filter { !$0.isWarmup }, by: \.sessionID).mapValues { rows in
            let active = rows.filter { $0.reductionOrder == nil }
            return TrainingWorkSetProgress(completed: active.filter(\.isCompleted).count, total: active.count)
        }
    }
    private var supersededScheduleIDs: Set<UUID> {
        ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
    }
    private var effectiveSchedules: [ScheduledWorkout] {
        let retired = supersededScheduleIDs
        return schedules.filter { !retired.contains($0.id) }
    }
    private var summary: TrainingDaySummary {
        TrainingDaySummary(localDay: selection.selectedLocalDay, schedules: schedules, sessions: sessions,
            progress: progress, jumpRopeEntries: rope, excludedScheduleIDs: supersededScheduleIDs, timeZone: selection.timeZone)
    }
    private var dayEntries: [TrainingScheduleMonthContent.Entry] {
        TrainingLocalDayEntries(localDay: selection.selectedLocalDay, schedules: schedules, sessions: sessions,
            jumpRopeEntries: rope, excludedScheduleIDs: supersededScheduleIDs, timeZone: selection.timeZone).entries
    }
    private var active: WorkoutSession? { summary.activeSessions.first }
    private var otherDayActiveSessions: [WorkoutSession] {
        sessions.filter { session in
            guard session.status == .inProgress else { return false }
            let linked = schedules.first { $0.id == session.scheduledWorkoutID }
            return TrainingHistoryDate.localDay(session, schedule: linked, timeZone: selection.timeZone) != selection.selectedLocalDay
        }
    }
    private var planned: ScheduledWorkout? {
        effectiveSchedules.first { TrainingScheduleDate.localDay($0, timeZone: selection.timeZone) == selection.selectedLocalDay && $0.status == .planned }
    }

    var body: some View {
        let localEntries = dayEntries
        let watch = HomeAppleWatchCycling(rides: cycling.rides, choices: cycling.choices,
            localDay: selection.selectedLocalDay, entries: localEntries, localExercises: sessionExercises, logs: sets)
        let linkedSessionIDs = watch.linkedSessionIDs
        let visibleLocalEntries = localEntries.filter { entry in
            if case let .session(session, _) = entry { return !linkedSessionIDs.contains(session.id) }
            return true
        }
        let visibleCount = visibleLocalEntries.count + watch.completed.count
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                weekStrip
                if !watch.completed.isEmpty || visibleCount > 1 {
                    if visibleCount > 1 {
                        HStack(alignment: .firstTextBaseline) {
                            Text(selection.selectedLocalDay == selection.todayLocalDay ? "今天的运动" : "当天的运动")
                                .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                            Spacer()
                            Text("\(visibleCount) 项").font(.caption).foregroundStyle(EditorialTheme.muted)
                        }
                    }
                    ForEach(visibleLocalEntries) { entry in dayEntryCard(entry) }
                    ForEach(watch.completed) { entry in watchRideCard(entry) }
                } else if let active {
                    let cardio = CardioWorkoutPresentation.actual(active, exercises: sessionExercises, logs: sets)
                    hero(title: active.templateName, status: "进行中", value: "", statusIcon: "play.circle",
                         exerciseCount: cardio == nil ? sessionExercises.filter { $0.sessionID == active.id }.count : nil,
                         setCount: cardio == nil ? progress[active.id]?.total : nil, cardio: cardio)
                    if let schedule = effectiveSchedules.first(where: { $0.id == active.scheduledWorkoutID }) {
                        planActions(schedule) {
                            Button { activeID = active.id; showActive = true } label: { actionLabel("继续") }
                                .accessibilityLabel("继续训练").accessibilityIdentifier("继续训练")
                        }
                    } else {
                        Button { activeID = active.id; showActive = true } label: { EditorialPrimary(title: "继续", icon: "play.fill") }
                            .accessibilityLabel("继续训练").accessibilityIdentifier("继续训练")
                    }
                } else if summary.hasActualRecords {
                    actualCard
                } else if let planned {
                    let cardio = CardioWorkoutPresentation.plan(planned)
                    hero(title: planned.templateName, status: "待练", value: "",
                         exerciseCount: cardio == nil && !planned.planSnapshot.isEmpty ? planned.planSnapshot.count : nil,
                         setCount: cardio == nil && !planned.planSnapshot.isEmpty ? planned.planSnapshot.reduce(0) { $0 + $1.targetSets } : nil,
                         cardio: cardio, presentation: TrainingWorkoutPresentation.upcoming(planned))
                    planActions(planned) {
                    if cardio != nil {
                        if selection.selectedLocalDay <= TrainingLocalDate.key(.now) {
                            Button { recordingCardio = planned } label: { actionLabel("记录完成") }
                                .accessibilityIdentifier("训练-记录有氧")
                        } else {
                            NavigationLink { TrainingDateMenuView(localDay: selection.selectedLocalDay) } label: {
                                actionLabel("打开菜单")
                            }
                        }
                    } else if TrainingDateMenuService.isJumpRope(planned, links: programLinks, revisions: programRevisions, exercises: catalog) {
                        NavigationLink { TrainingDateMenuView(localDay: selection.selectedLocalDay) } label: {
                            actionLabel("打开菜单")
                        }.accessibilityIdentifier("训练-打开跳绳菜单")
                    } else {
                        Button { start(planned) } label: { actionLabel(starting ? "准备中…" : "开始") }.disabled(starting).accessibilityLabel("开始训练")
                    }
                    }
                    if selection.selectedLocalDay < TrainingLocalDate.key(.now),
                       ScheduleService.canManage(planned, in: context) {
                        Button { reschedulingPastPlan = planned } label: {
                            Label("调整训练日期", systemImage: "calendar.badge.clock")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(EditorialTheme.muted)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }.accessibilityIdentifier("训练-调整过去计划日期")
                    }
                } else if let entry = dayEntries.first {
                    dayEntryCard(entry)
                } else {
                    hero(title: "准备开练", status: "暂无安排", value: "", statusIcon: "calendar")
                    NavigationLink { TrainingDateMenuView(localDay: selection.selectedLocalDay) } label: {
                        EditorialPrimary(title: "安排训练", icon: "plus")
                    }.accessibilityIdentifier("安排今天训练")
                }
                ForEach(watch.toReview) { entry in watchRideCard(entry) }
                Menu {
                    NavigationLink("添加力量训练") {
                        DailyWorkoutBuilderView(initialDate: selection.selectedDate, intent: .append).legacyTrainingScreen()
                    }
                    Button("添加有氧运动") { addingCardio = true }
                } label: {
                    Label(selection.selectedLocalDay == selection.todayLocalDay ? "添加今天的运动" : "添加当天运动", systemImage: "plus")
                        .font(.caption).foregroundStyle(EditorialTheme.muted).frame(maxWidth: .infinity, minHeight: 44)
                }.accessibilityIdentifier("训练-添加当天运动")
                ForEach(otherDayActiveSessions) { session in
                    Button { activeID = session.id; showActive = true } label: {
                        EditorialRow(title: session.templateName, subtitle: "其他日期 · 继续训练", icon: "play.circle")
                    }.accessibilityIdentifier("训练-其他日期继续-\(session.id.uuidString)")
                }
                if summary.hasActualRecords, let pending = summary.pendingPlansLabel {
                    NavigationLink { ScheduleView().legacyTrainingScreen() } label: {
                        EditorialRow(title: "其他待完成安排", subtitle: pending, icon: "clock")
                    }.accessibilityIdentifier("训练-其他待完成安排")
                }
                let upcoming = effectiveSchedules.filter { $0.status == .planned && TrainingScheduleDate.localDay($0) > selection.selectedLocalDay }
                if !upcoming.isEmpty {
                    upcomingTimeline(Array(upcoming.prefix(2)))
                }
            }.padding(.horizontal, 23).padding(.top, 12).padding(.bottom, 18)
        }

        #if DEBUG
        .overlay(alignment: .topLeading) {
            if CloudSyncRuntime.isUITesting, CommandLine.arguments.contains("--ui-testing-home-plan-week") {
                Text(homePlanTestDigest).font(.system(size: 1)).foregroundStyle(.clear)
                    .frame(width: 1, height: 1).allowsHitTesting(false)
                    .accessibilityLabel("只读浏览校验").accessibilityValue(homePlanTestDigest)
                    .accessibilityIdentifier("训练-只读校验")
            }
        }
        #endif
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 8) {
                NavigationLink {
                    TrainingDateMenuView(localDay: selection.selectedLocalDay)
                } label: {
                    HStack(spacing: 7) {
                        Text(selection.selectedDate, format: .dateTime.month().day())
                            .font(.subheadline.weight(.semibold))
                        Text(selection.selectedDate, format: .dateTime.weekday())
                            .font(.caption).foregroundStyle(EditorialTheme.muted)
                        Image(systemName: "chevron.down").font(.caption2).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("训练-所选日期")
                }.accessibilityIdentifier("训练-日期菜单").accessibilityHint("打开这一天的训练菜单")
                Spacer(minLength: 0)
                if selection.selectedLocalDay != selection.todayLocalDay || !isTodayVisible {
                    Button("今天") { selection.refresh(reason: .explicitToday) }
                        .font(.caption.bold()).frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier("训练-回到今天")
                }
                NavigationLink { ScheduleView().legacyTrainingScreen() } label: {
                    Text("日程").font(.caption.weight(.medium)).frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }.accessibilityLabel("训练日程").accessibilityIdentifier("训练-日程")
            }
            .padding(.horizontal, 23).padding(.vertical, 6)
            .background(EditorialTheme.paper.ignoresSafeArea(edges: .top))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }.editorialPage().buttonStyle(.plain).toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { pastRescheduleResult }
            .navigationDestination(item: $selectedWatchRide) { selection in
                watchRideDestination(selection.id, localDay: selection.localDay)
            }
            .navigationDestination(isPresented: $showActive) { if let activeID { ActiveWorkoutView(sessionID: activeID).legacyTrainingScreen() } }
            .navigationDestination(isPresented: Binding(
                get: { viewingRescheduledDay != nil }, set: { if !$0 { viewingRescheduledDay = nil } }
            )) {
                if let day = viewingRescheduledDay { TrainingDateMenuView(localDay: day) }
            }
            .onAppear { isVisible = true; refreshDate(.returnFromDetail) }
            .onDisappear { isVisible = false }
            .onChange(of: scenePhase) { _, phase in if phase == .active { refreshDate(.foreground) } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refreshDate(.dayOrTimeZoneChanged) }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in refreshDate(.dayOrTimeZoneChanged) }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refreshDate(.dayOrTimeZoneChanged) }
            .alert("操作未完成", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("知道了", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
            .sheet(item: $recordingCardio) { CardioWorkoutRecordSheet(schedule: $0) }
            .sheet(isPresented: $addingCardio) { AddCardioWorkoutSheet(date: selection.selectedDate) }
            .sheet(item: $reschedulingPastPlan) { schedule in
                RescheduleWorkoutView(schedule: schedule, minimumDate: Date.now.startOfDay,
                    resultDestination: "当前首页", validate: { date in
                        try validatePastReschedule(schedule, date: date)
                    }, onSave: { date in
                        try validatePastReschedule(schedule, date: date)
                        rescheduleUndo = try ScheduleService.rescheduleManaged(schedule, to: date, in: context)
                        rescheduledID = schedule.id
                        rescheduleMessage = "已改期至" + date.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN")))
                    }).tint(AppTheme.ink)
            }
    }

    #if DEBUG
    private var homePlanTestDigest: String {
        var hash = Hasher()
        for row in schedules.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            hash.combine(row.id); hash.combine(row.templateID); hash.combine(row.templateName)
            hash.combine(row.plannedDate); hash.combine(row.plannedLocalDay)
            hash.combine(row.statusRaw); hash.combine(row.planSnapshotJSON)
        }
        for row in sessions.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            hash.combine(row.id); hash.combine(row.scheduledWorkoutID); hash.combine(row.statusRaw)
            hash.combine(row.startedAt); hash.combine(row.completedAt); hash.combine(row.notes)
        }
        for row in sessionExercises.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            hash.combine(row.id); hash.combine(row.sessionID); hash.combine(row.exerciseName)
            hash.combine(row.targetWeight); hash.combine(row.targetSets); hash.combine(row.plannedSetsJSON)
        }
        for row in sets.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            hash.combine(row.id); hash.combine(row.sessionID); hash.combine(row.targetWeight); hash.combine(row.targetReps)
            hash.combine(row.actualWeight); hash.combine(row.actualReps); hash.combine(row.isCompleted)
        }
        return "\(schedules.count)/\(sessions.count)/\(sessionExercises.count)/\(sets.count):\(hash.finalize())"
    }
    #endif

    private func entryHeader(category: String, title: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(category).font(.caption).foregroundStyle(EditorialTheme.muted)
                Text(title).font(.title.bold()).tracking(-0.7).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            SprintIcon(systemName: symbol, size: 48, prominent: true)
        }
    }

    @ViewBuilder private func entryStatus(_ text: String, symbol: String, schedule: ScheduledWorkout?) -> some View {
        let status = Label(text, systemImage: symbol).font(.caption).foregroundStyle(EditorialTheme.muted)
            .padding(.horizontal, 9).padding(.vertical, 5).background(EditorialTheme.sage, in: Capsule())
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                status
                if let schedule { entryPlanLink(schedule) }
            }
        } else {
            HStack {
                status
                Spacer(minLength: 0)
                if let schedule { entryPlanLink(schedule) }
            }
        }
    }

    private func entryPlanLink(_ schedule: ScheduledWorkout) -> some View {
        NavigationLink { savedPlan(schedule) } label: {
            Label("查看计划", systemImage: "chevron.right").labelStyle(.titleAndIcon)
                .font(.caption).foregroundStyle(EditorialTheme.muted).frame(minHeight: 44)
        }.accessibilityIdentifier("训练-查看计划-" + schedule.id.uuidString)
    }

    private func entryMetric(_ value: String, label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value).font(.title.bold().italic()).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(EditorialTheme.muted)
        }
    }

    @ViewBuilder private func dayEntryCard(_ entry: TrainingScheduleMonthContent.Entry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            switch entry {
            case .arrangement(let schedule):
                let cardio = CardioWorkoutPresentation.plan(schedule)
                let display = TrainingWorkoutPresentation.upcoming(schedule)
                let isRope = TrainingDateMenuService.isJumpRope(schedule, links: programLinks, revisions: programRevisions, exercises: catalog)
                entryHeader(category: cardio == nil ? (isRope ? "跳绳" : "力量训练") :
                    (cardio?.symbolName == "figure.outdoor.cycle" ? "户外骑行" : "有氧运动"),
                    title: cardio?.title ?? display.title, symbol: cardio?.symbolName ?? display.symbolName)
                entryStatus(schedule.status == .planned ? "待开始" : "安排已完成", symbol: "clock", schedule: schedule)
                if let cardio {
                    Text(cardio.durationSeconds == nil ? "计划时长未定" : "计划 " + cardio.durationLabel)
                        .font(.caption).foregroundStyle(EditorialTheme.muted)
                } else if !isRope && !schedule.planSnapshot.isEmpty {
                    (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 26))) {
                        entryMetric(String(format: "%02d", schedule.planSnapshot.count), label: "计划动作")
                        entryMetric(String(format: "%02d", schedule.planSnapshot.reduce(0) { $0 + $1.targetSets }), label: "计划组数")
                    }
                }
                if cardio != nil && schedule.status != .planned {
                    NavigationLink { savedPlan(schedule) } label: { EditorialPrimary(title: "查看安排", icon: "list.bullet") }
                } else if cardio != nil {
                    if selection.selectedLocalDay <= TrainingLocalDate.key(.now) {
                        Button { recordingCardio = schedule } label: {
                            if cardio?.symbolName == "figure.outdoor.cycle" {
                                HStack { Text("骑完记录"); Spacer(); Image(systemName: "arrow.right").accessibilityHidden(true) }
                                    .font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.ink)
                                    .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 48)
                                    .background(.white, in: RoundedRectangle(cornerRadius: 14))
                            } else {
                                EditorialPrimary(title: "记录有氧", icon: "checkmark")
                            }
                        }.accessibilityIdentifier("训练-记录有氧-" + schedule.id.uuidString)
                    } else {
                        NavigationLink { TrainingDateMenuView(localDay: selection.selectedLocalDay) } label: { EditorialPrimary(title: "打开菜单", icon: "list.bullet") }
                    }
                } else if isRope {
                    NavigationLink { TrainingDateMenuView(localDay: selection.selectedLocalDay) } label: { EditorialPrimary(title: "打开菜单", icon: "list.bullet") }
                        .accessibilityIdentifier("训练-打开跳绳菜单-" + schedule.id.uuidString)
                } else if schedule.status == .planned {
                    Button { start(schedule) } label: { EditorialPrimary(title: "开始力量训练", icon: "play.fill") }.disabled(starting)
                        .accessibilityIdentifier("训练-开始-" + schedule.id.uuidString)
                } else {
                    NavigationLink { savedPlan(schedule) } label: { EditorialPrimary(title: "查看安排", icon: "list.bullet") }
                }
                if schedule.status == .planned, selection.selectedLocalDay < TrainingLocalDate.key(.now),
                   ScheduleService.canManage(schedule, in: context) {
                    Button { reschedulingPastPlan = schedule } label: {
                        Label("调整训练日期", systemImage: "calendar.badge.clock")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(EditorialTheme.muted)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }.accessibilityIdentifier("训练-调整过去计划日期-" + schedule.id.uuidString)
                }
            case .session(let session, let linked):
                let cardio = CardioWorkoutPresentation.actual(session, exercises: sessionExercises, logs: sets)
                let ownExercises = sessionExercises.filter { $0.sessionID == session.id }
                let isActive = session.status == .inProgress
                entryHeader(category: cardio == nil ? "力量训练" : (cardio?.symbolName == "figure.outdoor.cycle" ? "户外骑行" : "有氧运动"),
                    title: cardio?.title ?? TrainingWorkoutPresentation.title(session.templateName), symbol: cardio?.symbolName ?? "dumbbell")
                entryStatus(isActive ? "进行中" : "已记录", symbol: isActive ? "play.circle" : "checkmark.circle", schedule: linked)
                if let cardio {
                    Text(cardio.label).font(.caption).foregroundStyle(EditorialTheme.muted)
                } else if isActive {
                    (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 26))) {
                        entryMetric(String(format: "%02d", ownExercises.count), label: "计划动作")
                        entryMetric(String(format: "%02d", progress[session.id]?.total ?? 0), label: "计划组数")
                    }
                } else if let count = progress[session.id] {
                    entryMetric("\(count.completed) / \(count.total)", label: "组已记录")
                }
                if isActive {
                    Button { activeID = session.id; showActive = true } label: { EditorialPrimary(title: cardio == nil ? "继续力量训练" : "继续训练", icon: "play.fill") }
                        .accessibilityIdentifier("训练-继续-" + session.id.uuidString)
                } else {
                    NavigationLink { actualDestination(.session(session)) } label: { EditorialPrimary(title: "查看记录", icon: "checkmark.circle") }
                        .accessibilityIdentifier("训练-查看记录-" + session.id.uuidString)
                }
            case .jumpRope(let record, let linked):
                entryHeader(category: "跳绳", title: "跳绳", symbol: "figure.jumprope")
                entryStatus("已记录", symbol: "checkmark.circle", schedule: linked)
                Text(record.displaySummary).font(.caption).foregroundStyle(EditorialTheme.muted)
                NavigationLink { actualDestination(.rope(record)) } label: { EditorialPrimary(title: "查看记录", icon: "checkmark.circle") }
                    .accessibilityIdentifier("训练-查看跳绳记录-" + record.id.uuidString)
            }
        }.padding(20).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .contain).accessibilityIdentifier("训练-场次-" + entry.id)
    }

    private func watchRideCard(_ entry: HomeAppleWatchCycling.Entry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            entryHeader(category: "Apple Watch", title: entry.ride.title, symbol: entry.ride.symbolName)
            if entry.candidates.isEmpty {
                entryStatus("已记录", symbol: "checkmark.circle", schedule: entry.linked?.schedule)
            } else {
                Text("待确认是否为同一趟").font(.caption.weight(.medium)).foregroundStyle(EditorialTheme.muted)
            }
            AppleWatchCyclingFields(ride: entry.ride)
            Button {
                selectedWatchRide = WatchRideSelection(id: entry.id, localDay: entry.ride.localDay)
            } label: {
                EditorialPrimary(title: entry.candidates.isEmpty ? "查看骑行记录" : "核对手填记录",
                    icon: entry.candidates.isEmpty ? "bicycle" : "arrow.triangle.merge")
            }.accessibilityIdentifier("训练-查看 Apple Watch 骑行-" + entry.id.uuidString)
        }
        .padding(20).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("训练-Apple Watch 骑行-" + entry.id.uuidString)
    }

    @ViewBuilder private func watchRideDestination(_ rideID: UUID, localDay: String) -> some View {
        let local = TrainingLocalDayEntries(localDay: localDay, schedules: schedules, sessions: sessions,
            jumpRopeEntries: rope, excludedScheduleIDs: supersededScheduleIDs, timeZone: selection.timeZone)
        let watch = HomeAppleWatchCycling(rides: cycling.rides, choices: cycling.choices,
            localDay: localDay, entries: local.entries, localExercises: sessionExercises, logs: sets)
        if let entry = watch.entries.first(where: { $0.id == rideID }) {
            watchRideDetails(entry)
        }
    }

    private func watchRideDetails(_ entry: HomeAppleWatchCycling.Entry) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SprintPageHeader(title: entry.ride.title, icon: entry.ride.symbolName, subtitle: "Apple Watch")
                AppleWatchCyclingFields(ride: entry.ride, detailed: true).cardSurface()
                if let linked = entry.linked {
                    NavigationLink { actualDestination(.session(linked.session)) } label: {
                        EditorialRow(title: "查看原手填记录", subtitle: linked.summary.label, icon: "pencil")
                    }.accessibilityIdentifier("骑行-查看原手填记录")
                    if let schedule = linked.schedule { entryPlanLink(schedule) }
                } else if !entry.candidates.isEmpty {
                    Text("这是已经手填的骑行吗？").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(entry.candidates) { candidate in
                        VStack(alignment: .leading, spacing: 8) {
                            NavigationLink { actualDestination(.session(candidate.session)) } label: {
                                EditorialRow(title: candidate.session.templateName, subtitle: candidate.summary.label, icon: "pencil")
                            }
                            Button("关联这条手填记录") {
                                updateWatchRideChoice(entry.ride, candidate: candidate)
                            }
                                .buttonStyle(SprintSecondaryButtonStyle())
                                .accessibilityIdentifier("骑行-关联手填记录-" + candidate.id.uuidString)
                        }.cardSurface()
                    }
                    Button("作为另一趟") { updateWatchRideChoice(entry.ride, candidate: nil) }
                        .buttonStyle(SprintSecondaryButtonStyle())
                        .accessibilityIdentifier("骑行-作为另一趟")
                }
            }.padding(20)
        }
        .navigationTitle("骑行记录").navigationBarTitleDisplayMode(.inline)
        .editorialPage().toolbar(.visible, for: .navigationBar)
        .alert("操作未完成", isPresented: Binding(get: { watchRideError != nil }, set: { if !$0 { watchRideError = nil } })) {
            Button("知道了", role: .cancel) { watchRideError = nil }
        } message: { Text(watchRideError ?? "") }
    }

    private func updateWatchRideChoice(_ ride: AppleWatchRide, candidate: HomeAppleWatchCycling.ManualRecord?) {
        do {
            if let candidate {
                let local = TrainingLocalDayEntries(localDay: ride.localDay, schedules: schedules, sessions: sessions,
                    jumpRopeEntries: rope, excludedScheduleIDs: supersededScheduleIDs, timeZone: selection.timeZone)
                let latest = HomeAppleWatchCycling(rides: cycling.rides, choices: cycling.choices,
                    localDay: ride.localDay, entries: local.entries, localExercises: sessionExercises, logs: sets)
                guard let validRecord = latest.toReview.first(where: { $0.id == ride.id })?.candidates.first(where: {
                    $0.id == candidate.id
                }) else {
                    watchRideError = "手填记录已更新，请返回当天训练后重新核对。"
                    return
                }
                try cycling.link(ride.id, to: validRecord.ride)
            } else {
                try cycling.keepSeparate(ride.id)
            }
        } catch {
            watchRideError = error.localizedDescription
        }
    }

    private func actionLabel(_ title: String) -> some View {
        HStack(spacing: 7) { Text(title); Image(systemName: "arrow.right").accessibilityHidden(true) }
            .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
            .fixedSize(horizontal: true, vertical: false).padding(.horizontal, 12).padding(.vertical, 10)
            .frame(minWidth: 90, minHeight: 56).contentShape(Rectangle())
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func planActions<Primary: View>(_ schedule: ScheduledWorkout, @ViewBuilder primary: () -> Primary) -> some View {
        HStack(spacing: 0) {
            NavigationLink { savedPlan(schedule) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "list.bullet").font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink).frame(width: 36, height: 36)
                        .background(EditorialTheme.lime, in: RoundedRectangle(cornerRadius: 11))
                        .accessibilityHidden(true)
                    Text("查看计划").foregroundStyle(.white)
                }.font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 10).padding(.trailing, 12).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }.accessibilityIdentifier("训练-查看计划")
            Color.white.opacity(0.3).frame(width: 1, height: 24).accessibilityHidden(true)
            primary()
        }.background(EditorialTheme.ink, in: RoundedRectangle(cornerRadius: 16))
    }

    private func savedPlan(_ schedule: ScheduledWorkout) -> some View {
        SavedSchedulePlanView(schedule: schedule, draft: TrainingPlanPresentation.cardioDraft(
            scheduleID: schedule.id, links: programLinks, revisions: programRevisions))
    }

    private func validatePastReschedule(_ schedule: ScheduledWorkout, date: Date) throws {
        guard TrainingLocalDate.key(date) >= TrainingLocalDate.key(.now) else {
            throw NSError(domain: "PastPlanReschedule", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "请选择今天或之后的日期。"])
        }
        try ScheduleService.validateManagedReschedule(schedule, to: date, in: context)
    }

    @ViewBuilder private var pastRescheduleResult: some View {
        if let rescheduleMessage {
            VStack(alignment: .leading, spacing: 2) {
                Text(rescheduleMessage).font(.caption).accessibilityIdentifier("过去计划改期-结果")
                HStack {
                    if let schedule = schedules.first(where: { $0.id == rescheduledID }),
                       TrainingScheduleDate.localDay(schedule) != selection.selectedLocalDay {
                        Button("查看计划") {
                            let day = TrainingScheduleDate.localDay(schedule)
                            selection.select(localDay: day)
                            viewingRescheduledDay = day
                        }
                            .accessibilityIdentifier("过去计划改期-查看")
                    }
                    if rescheduleUndo != nil {
                        Button("撤销") { undoPastReschedule() }.accessibilityIdentifier("过去计划改期-撤销")
                    }
                    Spacer()
                    Button("关闭") { self.rescheduleMessage = nil; rescheduleUndo = nil }
                        .accessibilityIdentifier("过去计划改期-关闭结果")
                }.font(.caption.weight(.semibold)).frame(minHeight: 44)
            }.padding(.horizontal, 23).padding(.top, 8)
                .background(AppTheme.surface).foregroundStyle(AppTheme.ink)
        }
    }

    private func undoPastReschedule() {
        guard let undo = rescheduleUndo else { return }
        do {
            try ScheduleService.undoManaged(undo, in: context)
            rescheduleUndo = nil
            rescheduleMessage = "已撤销本次调整"
        } catch { self.error = error.localizedDescription }
    }

    private var weekStrip: some View {
        let dayProgress = progress
        let excludedIDs = supersededScheduleIDs
        let rideDays = Set(cycling.rides.map(\.localDay))
        return TrainingContinuousDateStrip(selectedDate: selection.selectedDate, today: selection.today,
            timeZone: selection.timeZone, navigationRevision: selection.scrollRevision, dayContent: { day, key in
                weekDay(day, key: key, progress: dayProgress, excludedScheduleIDs: excludedIDs, hasWatchRide: rideDays.contains(key))
            }, onTodayVisibilityChange: { isTodayVisible = $0 })
            .id(selection.timeZone.identifier)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, -17)
    }

    private func weekDay(_ day: Date, key: String, progress: [UUID: TrainingWorkSetProgress],
                         excludedScheduleIDs: Set<UUID>, hasWatchRide: Bool) -> TrainingDatePresentation {
        let selected = key == selection.selectedLocalDay
        let today = key == selection.todayLocalDay
        let summary = TrainingDaySummary(localDay: key, schedules: schedules, sessions: sessions,
            progress: progress, jumpRopeEntries: rope, excludedScheduleIDs: excludedScheduleIDs, timeZone: selection.timeZone)
        let dateStatus = summary.homeDateStatus
        let feedback = summary.feedback
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = selection.timeZone
        let dateStyle = Date.FormatStyle(calendar: calendar, timeZone: selection.timeZone)
        let usesRideBadge = hasWatchRide && (feedback.tone == .none || feedback.tone == .gray)
        return TrainingDatePresentation(key: key, weekday: day.formatted(dateStyle.weekday(.narrow)),
            number: String(calendar.component(.day, from: day)), isToday: today, isSelected: selected,
            symbolName: usesRideBadge ? "checkmark.circle.fill" : dateStatus.symbolName,
            showsFutureDot: key > selection.todayLocalDay && feedback.symbolName == "clock",
            accessibilityLabel: day.formatted(dateStyle.month().day().weekday()) + "，"
                + (hasWatchRide ? (feedback.tone == .none ? "已记录骑行" : dateStatus.label + "，已记录骑行") : dateStatus.label),
            onSelect: { selection.select(localDay: key) })
    }

    private func upcomingTimeline(_ items: [ScheduledWorkout]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("接下来").font(.headline).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    NavigationLink { ScheduleView(initialScheduleID: item.id).legacyTrainingScreen() } label: {
                        upcomingRow(item)
                    }.accessibilityIdentifier("训练-接下来-\(item.id.uuidString)")
                    if index < items.count - 1 {
                        HStack(spacing: 0) {
                            EditorialTheme.line.frame(width: 1, height: 10).frame(width: 48)
                            Spacer(minLength: 0)
                        }.accessibilityHidden(true)
                    }
                }
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("训练-接下来时间线")
    }

    private func upcomingRow(_ item: ScheduledWorkout) -> some View {
        let display = TrainingWorkoutPresentation.upcoming(item)
        let date = TrainingScheduleDate.displayDate(item)
        let sameMonth = Calendar.current.isDate(date, equalTo: selection.selectedDate, toGranularity: .month)
        let month = Calendar.current.component(.month, from: date)
        let day = Calendar.current.component(.day, from: date)
        let detail = display.detail ?? (item.planSnapshot.isEmpty ? nil
            : ["dumbbell", "figure.strengthtraining.functional"].contains(display.symbolName) ? "力量训练" : "有氧训练")
        return HStack(spacing: 12) {
            VStack(spacing: 3) {
                Text(sameMonth ? String(day) : "\(month)/\(day)")
                    .font(sameMonth ? .title3.weight(.heavy) : .subheadline.bold()).monospacedDigit()
                Text(date, format: .dateTime.weekday(.short)).font(.caption2)
                    .foregroundStyle(EditorialTheme.muted)
            }.frame(width: 48).frame(minHeight: 60)
                .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 13))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
            Image(systemName: display.symbolName).font(.system(size: 24, weight: .regular))
                .frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(display.title).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
                if let detail { Text(detail).font(.caption).foregroundStyle(EditorialTheme.muted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(EditorialTheme.muted).accessibilityHidden(true)
        }.foregroundStyle(EditorialTheme.ink).padding(.vertical, 7).frame(maxWidth: .infinity, minHeight: 74)
            .contentShape(Rectangle()).accessibilityElement(children: .ignore)
            .accessibilityLabel(([date.formatted(.dateTime.year().month().day().weekday()), display.title, detail]
                .compactMap { $0 }).joined(separator: "，"))
            .accessibilityHint("查看这条训练安排")
    }

    private func hero(title: String, status: String, value: String, statusIcon: String = "clock", exerciseCount: Int? = nil, setCount: Int? = nil, cardio: CardioWorkoutSummary? = nil, actualMetric: HomeActualMetric? = nil, presentation display: TrainingWorkoutPresentation.Upcoming? = nil) -> some View {
        let hasCount = value.contains("/")
        let presentation = display ?? TrainingWorkoutPresentation.upcoming(title)
        let displayTitle = cardio?.title ?? presentation.title
        return VStack(spacing: 18) {
            SprintTrainingEmblem(symbol: display?.symbolName ?? cardio?.symbolName ?? presentation.symbolName)
            VStack(spacing: 8) {
                Text(displayTitle.isEmpty ? title : displayTitle).font(.title.bold()).tracking(-0.7).multilineTextAlignment(.center)
                    .accessibilityIdentifier("训练-训练标题")
                if cardio == nil, let detail = presentation.detail {
                    Text(detail).font(.caption).foregroundStyle(EditorialTheme.muted)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("训练-训练副标题")
                }
                HStack(spacing: 5) {
                    Image(systemName: statusIcon).accessibilityHidden(true)
                    Text(status).accessibilityIdentifier("训练-当天状态")
                }.font(.caption).foregroundStyle(EditorialTheme.muted)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(EditorialTheme.sage, in: Capsule())
            }
            if case let .ropeCount(count)? = actualMetric {
                VStack(spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(count.map(String.init) ?? "—")
                            .font(.system(size: ropeCountSize, weight: .heavy, design: .rounded).italic())
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                        if count != nil { Text("次").font(.subheadline).foregroundStyle(EditorialTheme.muted) }
                    }
                    if count == nil { Text("次数未记录").font(.caption).foregroundStyle(EditorialTheme.muted) }
                }.accessibilityElement(children: .ignore)
                    .accessibilityLabel(count.map { "\($0) 次" } ?? "次数未记录")
                    .accessibilityIdentifier("训练-跳绳指标")
            } else if let cardio {
                (dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .center, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 24))) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "timer").font(.subheadline).foregroundStyle(EditorialTheme.muted).accessibilityHidden(true)
                        Text(cardio.durationValue).font(.title.bold().italic()).monospacedDigit()
                        Text(cardio.durationUnit).font(.caption).foregroundStyle(EditorialTheme.muted)
                    }
                    if let level = cardio.level {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("Level").font(.caption).foregroundStyle(EditorialTheme.muted)
                            Text(TrainingFormatters.weight(level)).font(.title.bold().italic()).monospacedDigit()
                        }
                    }
                }.accessibilityElement(children: .ignore).accessibilityLabel(cardio.label)
                    .accessibilityIdentifier("训练-有氧指标")
            } else if hasCount {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "checkmark.circle").font(.title3).accessibilityHidden(true)
                    Text(value).font(.title.bold().italic()).monospacedDigit()
                    Text("组已记录").font(.caption).foregroundStyle(EditorialTheme.muted)
                }
            } else if exerciseCount != nil || setCount != nil {
                HStack(spacing: 24) {
                    if let exerciseCount { heroMetric(exerciseCount, unit: "动作", icon: "dumbbell") }
                    if let setCount { heroMetric(setCount, unit: "组", icon: "square.3.layers.3d") }
                }
            }
        }.frame(maxWidth: .infinity).padding(.bottom, 9)
    }

    private func heroMetric(_ value: Int, unit: String, icon: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: icon).font(.subheadline).foregroundStyle(EditorialTheme.muted).accessibilityHidden(true)
            Text(String(format: "%02d", value)).font(.title.bold().italic()).monospacedDigit()
            Text(unit).font(.caption).foregroundStyle(EditorialTheme.muted)
        }
    }

    private var actualCard: some View {
        let records = HomeActualRecord.all(in: summary)
        return VStack(alignment: .leading, spacing: 10) {
            if let first = records.first { actualLink(first, featured: true) }
            ForEach(records.dropFirst()) { actualLink($0, featured: false) }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("训练-当天实际")
    }

    @ViewBuilder private func actualLink(_ record: HomeActualRecord, featured: Bool) -> some View {
        if featured {
            NavigationLink { actualDestination(record) } label: {
                switch record {
                case .session(let session):
                    let count = progress[session.id]
                    let cardio = CardioWorkoutPresentation.actual(session, exercises: sessionExercises, logs: sets)
                    hero(title: session.templateName, status: cardio == nil ? summary.feedback.label : "已完成",
                        value: cardio == nil ? "\(count?.completed ?? 0) / \(count?.total ?? 0)" : "",
                        statusIcon: summary.feedback.symbolName, cardio: cardio)
                case .rope(let entry):
                    hero(title: "跳绳", status: "已完成", value: "", statusIcon: "checkmark.circle",
                        actualMetric: .ropeCount(entry.count))
                }
            }
            if let schedule = effectiveSchedules.first(where: {
                $0.id == record.scheduledWorkoutID
                    && TrainingScheduleDate.localDay($0, timeZone: selection.timeZone) == selection.selectedLocalDay
            }) {
                planActions(schedule) {
                    NavigationLink { actualDestination(record) } label: { actionLabel("查看记录") }
                        .accessibilityIdentifier(record.detailIdentifier)
                }
            } else {
                NavigationLink { actualDestination(record) } label: {
                    EditorialPrimary(title: "查看记录", icon: "checkmark.circle")
                }.accessibilityIdentifier(record.detailIdentifier)
            }
        } else {
            NavigationLink { actualDestination(record) } label: {
                switch record {
                case .session(let session):
                    EditorialRow(title: session.templateName, subtitle: "实际已记录", icon: "checkmark.circle")
                case .rope(let entry):
                    EditorialRow(title: "跳绳 · \(entry.count.map { "\($0)次" } ?? "次数未记录")", subtitle: "实际已记录", icon: "figure.jumprope")
                }
            }.accessibilityIdentifier(record.detailIdentifier)
        }
    }

    @ViewBuilder private func actualDestination(_ record: HomeActualRecord) -> some View {
        switch record {
        case .session(let session):
            if CardioWorkoutPresentation.actual(session, exercises: sessionExercises, logs: sets) != nil {
                CardioWorkoutSummaryView(sessionID: session.id)
            } else {
                WorkoutDetailView(sessionID: session.id).legacyTrainingScreen()
            }
        case .rope(let entry):
            JumpRopeMenuRecordDetail(entry: entry)
        }
    }

    private func refreshDate(_ reason: TrainingDateSelection.RefreshReason) {
        selection.refresh(reason: reason, hasActiveSession: showActive && active != nil,
            isEditing: reschedulingPastPlan != nil,
            isShowingDetail: !isVisible || showActive)
    }

    private func start(_ schedule: ScheduledWorkout) {
        starting = true
        Task { @MainActor in
            defer { starting = false }
            do { activeID = try await WorkoutService.startUsingAvailableBodyWeight(schedule: schedule, in: context); showActive = true }
            catch { self.error = error.localizedDescription }
        }
    }
}

struct EditorialNutritionHomeView: View {
    var body: some View { MealRecordingHomeView() }
}

struct EditorialProgressHomeView: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var snapshots: [SessionExercise]
    @Query private var sets: [SetLog]
    @Query private var schedules: [ScheduledWorkout]
    @Query private var rope: [JumpRopeEntry]
    @Query(sort: \BodyMeasurement.date) private var measurements: [BodyMeasurement]
    var body: some View {
        ProgressDashboard(progress: ProgressProjection.read(sessions: sessions, snapshots: snapshots, sets: sets,
            schedules: schedules, rope: rope, measurements: measurements))
    }
}

struct EditorialToolsHomeView: View {
    var body: some View {
        ToolsView(isTabRoot: true)
            .editorialPage()
    }
}

struct EditorialProfileHomeView: View {
    @Query(sort: \TrainingPreferenceRevision.effectiveAt, order: .reverse) private var preferences: [TrainingPreferenceRevision]
    private var preference: TrainingPreferenceRevision? { preferences.first { $0.effectiveAt <= .now } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(spacing: 16) {
                    SprintIcon(systemName: "person", size: 84, prominent: true)
                    Text("训练档案").font(.title2.bold()).tracking(-0.4)
                    Text(preference?.snapshot?.splitStyle.title ?? "尚待确认").font(.subheadline.weight(.semibold))
                        .foregroundStyle(EditorialTheme.muted)
                }.frame(maxWidth: .infinity).padding(.top, 20).padding(.bottom, 10)
                HStack(spacing: 8) {
                    NavigationLink { TrainingCoachPreferencesView().editorialPage() } label: { SprintShortcut(title: "偏好", icon: "slider.horizontal.3") }.accessibilityLabel("偏好与编排")
                    NavigationLink { BodyMeasurementsView().legacyTrainingScreen() } label: { SprintShortcut(title: "身体", icon: "ruler") }.accessibilityLabel("身体记录")
                    NavigationLink { HistoryView().legacyTrainingScreen() } label: { SprintShortcut(title: "历史", icon: "clock.arrow.circlepath") }.accessibilityLabel("训练历史")
                    NavigationLink { PlanView().legacyTrainingScreen() } label: { SprintShortcut(title: "动作", icon: "dumbbell") }.accessibilityLabel("模板与动作")
                }
                VStack(spacing: 0) {
                    NavigationLink { CoachWeekView() } label: { EditorialRow(title: "周计划", icon: "calendar.badge.clock") }
                        .accessibilityIdentifier("我的-整周训练教练")
                    NavigationLink { ScheduleView().legacyTrainingScreen() } label: { EditorialRow(title: "训练日程", icon: "calendar") }
                    NavigationLink { AppSettingsView().legacyTrainingScreen() } label: { EditorialRow(title: "设置", icon: "gearshape") }.accessibilityIdentifier("打开设置")
                }
            }.padding(24)
        }
        .editorialPage().buttonStyle(.plain).toolbar(.hidden, for: .navigationBar)
    }
}

struct TrainingCoachPreferencesView: View {
    @Query(sort: \TrainingPreferenceRevision.effectiveAt, order: .reverse) private var preferences: [TrainingPreferenceRevision]
    var body: some View {
        List {
            SprintPageHeader(title: "训练偏好", icon: "slider.horizontal.3").listRowBackground(EditorialTheme.paper).listRowSeparator(.hidden)
            if let current = TrainingPreferenceService.effective(preferences), let snapshot = current.snapshot {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(snapshot.splitStyle.title).font(.title3.bold())
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(snapshot.strengthDaysPerWeek)").font(.title.bold().monospacedDigit())
                            Text("次力量 / 周").font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                        }
                        Label("每次 \(snapshot.sessionMinutesLower)–\(snapshot.sessionMinutesUpper) 分钟", systemImage: "clock")
                        if let cardio = snapshot.totalCardioSessionsPerWeek {
                            Label("每周有氧 \(cardio) 次，模式可调整", systemImage: "heart")
                        } else {
                            Text("每周跳绳 \(snapshot.jumpRopeSessionsPerWeek) 次 · Zone 2 \(snapshot.zone2SessionsPerWeek) 次")
                        }
                        Text("\(snapshot.preferredTrainingTime) · \(snapshot.preferredLocations.joined(separator: "、"))")
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("训练偏好-摘要")
                    LabeledContent("生效版本", value: current.revisionCode)
                    LabeledContent("生效日期", value: current.effectiveAt.formatted(date: .abbreviated, time: .omitted))
                }
                Section("训练规则") {
                    ForEach(TrainingPreferenceTopic.allCases) { topic in
                        let indices = snapshot.constraints.indices.filter { TrainingPreferenceTopic.classify(snapshot.constraints[$0]) == topic }
                        if !indices.isEmpty {
                            DisclosureGroup {
                                ForEach(indices, id: \.self) { index in
                                    Text(snapshot.constraints[index]).fixedSize(horizontal: false, vertical: true)
                                }
                            } label: {
                                Label("\(topic.rawValue) · \(indices.count)", systemImage: topic.symbolName)
                            }
                            .accessibilityIdentifier("训练偏好-主题-\(topic.rawValue)")
                        }
                    }
                }
                Section {
                    DisclosureGroup("完整原文规则") {
                        ForEach(snapshot.constraints.indices, id: \.self) { index in
                            Text(snapshot.constraints[index]).fixedSize(horizontal: false, vertical: true)
                        }
                    }.accessibilityIdentifier("训练偏好-完整规则")
                }
            }
            Section {
                DisclosureGroup("编排方法") {
                    Text("先核对实际重量、次数、余力和动作质量，再看近期暴露与恢复。不同动作、器械和记重口径不混算。")
                    Text("按生效偏好设置工作组；技术、自重、计时及其他特殊动作单独校准。变化需要完整确认，不自动续排。")
                    Text("热身不计工作量；新反馈形成新草案，旧确认计划与原始实际保留。")
                }.font(.subheadline)
            }
        }.navigationTitle("训练偏好").navigationBarTitleDisplayMode(.inline).sprintPage()
    }
}

private enum TrainingPreferenceTopic: String, CaseIterable, Identifiable {
    case schedule = "编排与频率"
    case strength = "容量与负重"
    case cardio = "有氧与体能"
    case recovery = "恢复与健康"
    case other = "其他规则"

    var id: Self { self }
    var symbolName: String {
        switch self {
        case .schedule: return "calendar"
        case .strength: return "dumbbell"
        case .cardio: return "heart"
        case .recovery: return "cross.case"
        case .other: return "text.alignleft"
        }
    }

    static func classify(_ original: String) -> Self {
        if ["疼痛", "不适", "恢复", "医生", "肌酐", "医学", "疲劳", "低能量", "评估"].contains(where: original.contains) { return .recovery }
        if ["重量", "口径", "RIR", "工作组", "有效组", "容量", "负重", "减重", "热身", "组数"].contains(where: original.contains) { return .strength }
        if ["有氧", "跳绳", "跑步", "单车", "椭圆机", "体能"].contains(where: original.contains) { return .cardio }
        if ["每周", "周末", "工作日", "编排", "上肢", "下肢", "肌群", "分钟", "续排"].contains(where: original.contains) { return .schedule }
        return .other
    }
}
