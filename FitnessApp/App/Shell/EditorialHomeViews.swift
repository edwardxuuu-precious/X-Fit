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
    var showsDivider: Bool = true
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
            .overlay(alignment: .bottom) { if showsDivider { EditorialTheme.line.frame(height: 0.5) } }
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
    private let tabs = [("训练", "dumbbell"), ("饮食", "fork.knife"), ("进展", "chart.xyaxis.line"), ("我的", "person")]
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

private enum HomeCompletionVisualState {
    case pending
    case active
    case completed
    case partial
    case skipped

    var isFinished: Bool {
        self == .completed || self == .partial
    }

    var accentColor: Color {
        switch self {
        case .completed: AppTheme.completedGreen
        case .partial: AppTheme.orange
        case .pending, .active, .skipped: AppTheme.secondaryText
        }
    }

    var pillBackground: Color {
        switch self {
        case .completed: AppTheme.completedGreen.opacity(0.11)
        case .partial: AppTheme.orange.opacity(0.12)
        case .active: AppTheme.ink.opacity(0.08)
        case .pending, .skipped: AppTheme.background
        }
    }

    var pillForeground: Color {
        switch self {
        case .completed: AppTheme.completedGreen
        case .partial: AppTheme.orange
        case .active: AppTheme.ink
        case .pending, .skipped: AppTheme.secondaryText
        }
    }
}

private struct HomeWorkoutBadge: View {
    let symbol: String
    let state: HomeCompletionVisualState
    var size: CGFloat = 48

    var body: some View {
        let fill: Color = switch state {
        case .pending, .active: AppTheme.accent
        case .completed: AppTheme.completedGreen
        case .partial: AppTheme.orange
        case .skipped: AppTheme.elevatedSurface
        }
        let iconColor: Color = switch state {
        case .pending, .active: AppTheme.ink
        case .completed, .partial: .white
        case .skipped: AppTheme.secondaryText
        }
        Image(systemName: symbol)
            .font(.system(size: size * 0.50, weight: .semibold))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(iconColor)
            .frame(width: size, height: size)
            .background(fill, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if state.isFinished {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(state == .completed ? AppTheme.accent : .white)
                        .frame(width: 20, height: 20)
                        .background(AppTheme.ink, in: Circle())
                        .overlay(Circle().stroke(AppTheme.surface, lineWidth: 2.5))
                        .offset(x: 4, y: 4)
                }
            }
            .accessibilityHidden(true)
    }
}

private struct HomeCompletionProgressBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        let clamped = min(1, max(0, fraction))
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(EditorialTheme.line)
                if clamped > 0 {
                    Capsule()
                        .fill(color)
                        .frame(width: max(6, proxy.size.width * clamped))
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

private struct EditorialCompletedAction: View {
    let title: String
    var state: HomeCompletionVisualState = .completed
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let iconName = state == .partial ? "circle.lefthalf.filled" : "checkmark.circle.fill"
        let iconBg = state == .skipped ? AppTheme.surface : state.pillBackground
        let iconFg = state == .skipped ? AppTheme.secondaryText : state.accentColor
        HStack(spacing: 11) {
            Image(systemName: state == .skipped ? "list.bullet" : iconName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(iconFg)
                .frame(width: 32, height: 32)
                .background(iconBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.ink)
            Spacer(minLength: 10)
            Image(systemName: "arrow.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(AppTheme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: AppTheme.ink.opacity(0.05), radius: 2, y: 1)
        .opacity(isEnabled ? 1 : 0.4)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct SprintTrainingEmblem: View {
    var symbol = "figure.strengthtraining.traditional"
    var state: HomeCompletionVisualState = .pending
    var size: CGFloat = 120
    var elevatedShadow: Bool = false

    var body: some View {
        let scale = size / 120
        let fill: Color = switch state {
        case .completed: AppTheme.completedGreen
        case .partial: AppTheme.orange
        case .pending, .active, .skipped: AppTheme.accent
        }
        let iconColor: Color = state.isFinished ? .white : AppTheme.ink
        let badgeSize = 36 * scale
        ZStack {
            Image(systemName: symbol)
                .font(.system(size: size * 0.50, weight: .semibold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(iconColor)
                .frame(width: size, height: size)
                .background(fill, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
                .shadow(
                    color: elevatedShadow ? AppTheme.ink.opacity(0.10) : .clear,
                    radius: elevatedShadow ? 14 : 0,
                    y: elevatedShadow ? 8 : 0
                )
                .shadow(
                    color: elevatedShadow ? fill.opacity(state.isFinished ? 0.16 : 0.28) : .clear,
                    radius: elevatedShadow ? 6 : 0,
                    y: elevatedShadow ? 3 : 0
                )
                .rotationEffect(.degrees(-8))
                .overlay(alignment: .bottomTrailing) {
                    if state.isFinished {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16 * scale, weight: .bold))
                            .foregroundStyle(state == .completed ? AppTheme.accent : .white)
                            .frame(width: badgeSize, height: badgeSize)
                            .background(AppTheme.ink, in: Circle())
                            .overlay(Circle().stroke(elevatedShadow ? EditorialTheme.sage : AppTheme.background, lineWidth: 3.5 * scale))
                            .offset(x: 6 * scale, y: 4 * scale)
                    }
                }
            VStack(spacing: 5.5 * scale) {
                Capsule().frame(width: 27 * scale, height: 4.5 * scale)
                Capsule().frame(width: 19 * scale, height: 4.5 * scale)
            }.rotationEffect(.degrees(-32)).offset(x: -66 * scale, y: -35 * scale)
            if !state.isFinished {
                Capsule()
                    .frame(width: 16 * scale, height: 4 * scale)
                    .rotationEffect(.degrees(-35))
                    .offset(x: 65 * scale, y: 46 * scale)
            }
        }
        .foregroundStyle(EditorialTheme.ink)
        .frame(width: 158 * scale, height: 150 * scale)
        .accessibilityHidden(true)
    }
}

private struct HomeCarbonActionLabel: View {
    let title: String
    var subtitle: String? = nil
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(title)
                    .font(.body.weight(.bold))
                    .tracking(-0.2)
                    .foregroundStyle(.white)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color(red: 0.722, green: 0.753, blue: 0.784))
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "arrow.right")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(EditorialTheme.lime)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(EditorialTheme.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .opacity(isEnabled ? 1 : 0.4)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct HomeTactileActionCardLabel: View {
    let icon: String
    let title: String
    let subtitle: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(EditorialTheme.ink)
                .frame(width: 34, height: 34)
                .background(EditorialTheme.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EditorialTheme.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1.0 : 0.85)
                Text(subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(EditorialTheme.muted)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1.0 : 0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct HomeWeeklyProgressStrip: View {
    let progress: HomeWeeklyTrainingProgress
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let emptyTrack = Color(red: 0.910, green: 0.929, blue: 0.945)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    leftSummary
                    rightSummary
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    leftSummary
                    Spacer(minLength: 8)
                    rightSummary
                }
            }
            segmentTrack
        }
        .padding(.horizontal, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("训练-本周进度")
    }

    private var leftSummary: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text("本周训练")
                .font(.caption.weight(.semibold))
                .foregroundStyle(EditorialTheme.ink)
            Text("\(progress.completedCount)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(EditorialTheme.ink)
            Text("/ \(progress.totalCount) 练")
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(EditorialTheme.muted)
        }
    }

    private var rightSummary: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            if progress.consecutiveDays > 0 {
                Text("已连续 \(progress.consecutiveDays) 天")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(EditorialTheme.ink)
                Text("·")
                    .font(.caption)
                    .foregroundStyle(EditorialTheme.muted)
                    .accessibilityHidden(true)
            }
            Text(progress.remainingCount > 0 ? "剩 \(progress.remainingCount) 练" : "本周已练满")
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(EditorialTheme.muted)
        }
    }

    @ViewBuilder private var segmentTrack: some View {
        if progress.totalCount <= 10 {
            HStack(spacing: 6) {
                ForEach(0..<progress.totalCount, id: \.self) { index in
                    Capsule()
                        .fill(index < progress.completedCount ? EditorialTheme.ink : Self.emptyTrack)
                        .frame(height: 5)
                }
            }
            .accessibilityHidden(true)
        } else {
            HomeCompletionProgressBar(
                fraction: Double(progress.completedCount) / Double(max(1, progress.totalCount)),
                color: EditorialTheme.ink
            )
        }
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
    let isRestDay: Bool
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
        let restColor = UIColor(red: 0.580, green: 0.616, blue: 0.651, alpha: 1.0)
        weekday.font = day.isToday ? .systemFont(ofSize: caption.pointSize, weight: .bold) : caption
        weekday.text = day.isToday ? "今" : day.weekday
        weekday.textColor = day.isToday
            ? UIColor(EditorialTheme.ink)
            : (day.isRestDay ? restColor : UIColor(EditorialTheme.muted))
        number.font = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: fontTraits)
        number.text = day.number
        number.textColor = (day.isRestDay && !day.isSelected && !day.isToday) ? restColor : UIColor(EditorialTheme.ink)
        badge.layer.borderWidth = 0
        if day.isSelected {
            badge.backgroundColor = UIColor(EditorialTheme.lime)
        } else if day.isToday {
            badge.backgroundColor = UIColor(EditorialTheme.sage)
        } else {
            badge.backgroundColor = .clear
        }
        if day.showsFutureDot {
            feedback.image = UIImage(systemName: "circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 5))
            feedback.tintColor = UIColor(EditorialTheme.ink)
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
        private var reusePool: [TrainingDateTile] = []
        weak var scrollView: TrainingDateScrollView?

        init(_ parent: TrainingDateScroller) {
            self.parent = parent
            timeline = TrainingDateStripTimeline(around: parent.selectedDate, timeZone: parent.timeZone)
        }

        private func recycleTile(_ tile: TrainingDateTile) {
            tile.removeFromSuperview()
            if reusePool.count < 16 {
                reusePool.append(tile)
            }
        }

        private func dequeueTile(frame: CGRect) -> TrainingDateTile {
            if let reused = reusePool.popLast() {
                reused.frame = frame
                return reused
            }
            return TrainingDateTile(frame: frame)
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
                for tile in tiles.values { recycleTile(tile) }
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
            if requestedOffset != nil {
                scrollView.setNeedsLayout()
            } else {
                updateTiles(refresh: true)
            }
        }

        func layoutDates() {
            guard let scrollView, scrollView.bounds.width > 0, scrollView.bounds.height > 0 else { return }
            let needsRefresh = requestedOffset != nil
            if let offset = requestedOffset, !isPositioning {
                isPositioning = true
                requestedOffset = nil
                let index = offset - TrainingDateStripTimeline.offsets.lowerBound
                let x = (CGFloat(index) + 0.5) * parent.daySize.width - scrollView.bounds.width / 2
                scrollView.setContentOffset(CGPoint(x: clampedPosition(x), y: 0), animated: false)
                isPositioning = false
            }
            lastViewportWidth = scrollView.bounds.width
            updateTiles(refresh: needsRefresh)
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
                if let removed = tiles.removeValue(forKey: index) {
                    recycleTile(removed)
                }
            }
            // Own only the visible dates plus one buffer at each edge; pool recycled tiles.
            for index in visibleRange {
                let existing = tiles[index]
                let targetFrame = frame(at: index)
                let tile = existing ?? dequeueTile(frame: targetFrame)
                if tile.frame != targetFrame { tile.frame = targetFrame }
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

private struct HomeWatchRideSelection: Hashable {
    let id: UUID
    let localDay: String
}

private struct HomeIndexedDayStatus {
    let symbolName: String?
    let label: String
    let feedbackTone: TrainingDayFeedback.Tone
    let feedbackSymbolName: String
}

struct EditorialTrainingHomeView: View {
    @Environment(AppleWatchCyclingSync.self) private var cycling
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \ScheduledWorkout.plannedDate) private var schedules: [ScheduledWorkout]
    @Query(sort: \JumpRopeEntry.date, order: .reverse) private var rope: [JumpRopeEntry]
    @Query private var programLinks: [ProgramWorkoutLink]
    @Query private var programRevisions: [TrainingProgramRevision]
    @Query private var catalog: [Exercise]
    @State private var selection = TrainingDateSelection.shared
    @State private var loadedProgress: [UUID: TrainingWorkSetProgress] = [:]
    @State private var loadedDaySessionExercises: [SessionExercise] = []
    @State private var loadedDaySetLogs: [SetLog] = []
    @State private var manageableSelectedPlanIDs: Set<UUID> = []
    @State private var manageablePastPlanIDs: Set<UUID> = []
    @State private var activeID: UUID?
    @State private var showActive = false
    @State private var error: String?
    @State private var starting = false
    @State private var isVisible = false
    @State private var recordingCardio: ScheduledWorkout?
    @State private var recordingCardioEarly = false
    @State private var earlyStartRequest: EarlyExecutionStartRequest?
    @State private var selectedWatchRide: HomeWatchRideSelection?
    @State private var watchRideError: String?
    @State private var addingCardio = false
    @State private var addingRope = false
    @State private var reschedulingPastPlan: ScheduledWorkout?
    @State private var skippingPlan: ScheduledWorkout?
    @State private var skipPlanReason = ""
    @State private var showingPullScheduleSheet = false
    @State private var showingPastScheduleNotice = false
    @State private var rescheduleUndo: ScheduleManagementUndo?
    @State private var rescheduleMessage: String?
    @State private var rescheduledID: UUID?
    @State private var viewingRescheduledDay: String?
    @State private var isTodayVisible = true

    private var dataReloadToken: String {
        let sessionSignature = sessions.prefix(12).map { "\($0.id.uuidString):\($0.statusRaw)" }.joined(separator: ",")
        return "\(selection.selectedLocalDay)|\(selection.timeZone.identifier)|\(sessions.count)|\(schedules.count)|\(sessionSignature)"
    }

    private func reloadHomeWorkoutDetails() {
        guard isVisible else { return }
        let selectedDay = selection.selectedLocalDay
        let zone = selection.timeZone
        let scheduleByID = Dictionary(schedules.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let nonDiscardedSessions = sessions.filter { $0.status != .discarded }
        let relevantDaySessionIDs = nonDiscardedSessions.compactMap { session -> UUID? in
            if session.status == .inProgress { return session.id }
            let linked = session.scheduledWorkoutID.flatMap { scheduleByID[$0] }
            return TrainingHistoryDate.localDay(session, schedule: linked, timeZone: zone) == selectedDay ? session.id : nil
        }
        let allProgressSessionIDs = nonDiscardedSessions.map(\.id)
        do {
            if allProgressSessionIDs.isEmpty {
                loadedProgress = [:]
            } else {
                let workingLogs = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
                    allProgressSessionIDs.contains($0.sessionID) && !$0.isWarmup
                }))
                loadedProgress = Dictionary(grouping: workingLogs, by: \.sessionID).mapValues { rows in
                    let active = rows.filter { $0.reductionOrder == nil }
                    return TrainingWorkSetProgress(completed: active.filter(\.isCompleted).count, total: active.count)
                }
            }
            if relevantDaySessionIDs.isEmpty {
                loadedDaySessionExercises = []
                loadedDaySetLogs = []
            } else {
                loadedDaySessionExercises = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate {
                    relevantDaySessionIDs.contains($0.sessionID)
                }))
                loadedDaySetLogs = try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
                    relevantDaySessionIDs.contains($0.sessionID)
                }))
            }
            let retired = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
            let selectedPlanned = schedules.filter {
                !retired.contains($0.id)
                    && $0.status == .planned
                    && TrainingScheduleDate.localDay($0, timeZone: zone) == selectedDay
            }
            let manageable = Set(selectedPlanned.filter { ScheduleService.canManage($0, in: context) }.map(\.id))
            manageableSelectedPlanIDs = manageable
            manageablePastPlanIDs = selectedDay < selection.todayLocalDay ? manageable : []
        } catch {
            // Preserve previous snapshot on transient read failure.
        }
    }

    private var otherDayActiveSessions: [WorkoutSession] {
        let scheduleByID = Dictionary(schedules.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return sessions.filter { session in
            guard session.status == .inProgress else { return false }
            let linked = session.scheduledWorkoutID.flatMap { scheduleByID[$0] }
            return TrainingHistoryDate.localDay(session, schedule: linked, timeZone: selection.timeZone) != selection.selectedLocalDay
        }
    }

    var body: some View {
        let retired = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        let currentEffectiveSchedules = schedules.filter { !retired.contains($0.id) }
        let currentProgress = loadedProgress
        let currentSummary = TrainingDaySummary(localDay: selection.selectedLocalDay, schedules: schedules, sessions: sessions,
            progress: currentProgress, jumpRopeEntries: rope, excludedScheduleIDs: retired, timeZone: selection.timeZone)
        let localEntries = TrainingLocalDayEntries(localDay: selection.selectedLocalDay, schedules: schedules, sessions: sessions,
            jumpRopeEntries: rope, excludedScheduleIDs: retired, timeZone: selection.timeZone).entries
        let currentActive = currentSummary.activeSessions.first
        let currentPlanned = currentEffectiveSchedules.first {
            TrainingScheduleDate.localDay($0, timeZone: selection.timeZone) == selection.selectedLocalDay && $0.status == .planned
        }
        let watch = HomeAppleWatchCycling(rides: cycling.rides, choices: cycling.choices,
            localDay: selection.selectedLocalDay, entries: localEntries, localExercises: loadedDaySessionExercises, logs: loadedDaySetLogs)
        let linkedSessionIDs = watch.linkedSessionIDs
        let visibleLocalEntries = localEntries.filter { entry in
            if case let .session(session, _) = entry { return !linkedSessionIDs.contains(session.id) }
            return true
        }
        let visibleCount = visibleLocalEntries.count + watch.completed.count
        let isFutureSelectedDay = selection.selectedLocalDay > selection.todayLocalDay
        let weeklyProgress = HomeWeeklyTrainingProgress(
            selectedLocalDay: selection.selectedLocalDay,
            todayLocalDay: selection.todayLocalDay,
            schedules: schedules,
            sessions: sessions,
            jumpRopeEntries: rope,
            watchRideDays: Set(cycling.rides.map(\.localDay)),
            excludedScheduleIDs: retired,
            timeZone: selection.timeZone
        )
        let upcoming = currentEffectiveSchedules.filter {
            $0.status == .planned && TrainingScheduleDate.localDay($0) > selection.selectedLocalDay
        }
        let statusIndex = buildDayStatusIndex(
            effectiveSchedules: currentEffectiveSchedules,
            progress: currentProgress,
            excludedIDs: retired
        )
        let rideDays = Set(cycling.rides.map(\.localDay))
        let selectedManageablePlans = currentEffectiveSchedules.filter {
            TrainingScheduleDate.localDay($0, timeZone: selection.timeZone) == selection.selectedLocalDay
                && $0.status == .planned
                && manageableSelectedPlanIDs.contains($0.id)
        }
        let swappablePlan = selectedManageablePlans.first
        let rescheduledSchedule = schedules.first(where: { $0.id == rescheduledID })
        let canViewRescheduledDay = rescheduledSchedule.map {
            TrainingScheduleDate.localDay($0) != selection.selectedLocalDay
        } ?? false

        return HomeScrollBodyView(
            selection: selection,
            statusIndex: statusIndex,
            rideDays: rideDays,
            weeklyProgress: weeklyProgress,
            currentEffectiveSchedules: currentEffectiveSchedules,
            currentProgress: currentProgress,
            currentSummary: currentSummary,
            localEntries: localEntries,
            visibleLocalEntries: visibleLocalEntries,
            visibleCount: visibleCount,
            currentActive: currentActive,
            currentPlanned: currentPlanned,
            watch: watch,
            isFutureSelectedDay: isFutureSelectedDay,
            selectedManageablePlans: selectedManageablePlans,
            manageablePastPlanIDs: manageablePastPlanIDs,
            otherDayActiveSessions: otherDayActiveSessions,
            upcoming: Array(upcoming.prefix(2)),
            programLinks: programLinks,
            programRevisions: programRevisions,
            catalog: catalog,
            loadedDaySessionExercises: loadedDaySessionExercises,
            loadedDaySetLogs: loadedDaySetLogs,
            starting: starting,
            onTodayVisibilityChange: { isTodayVisible = $0 },
            onSelectDate: { selection.select(localDay: $0) },
            onResumeSession: { id in activeID = id; showActive = true },
            onRecordCardio: { schedule, early in
                recordingCardioEarly = early
                recordingCardio = schedule
            },
            onEarlyStart: { prepareEarlyStart($0) },
            onStart: { start($0) },
            onReschedulePast: { reschedulingPastPlan = $0 },
            onSkipPlan: {
                skipPlanReason = ""
                skippingPlan = $0
            },
            onSelectWatchRide: { selectedWatchRide = HomeWatchRideSelection(id: $0.id, localDay: $0.ride.localDay) },
            onAddCardio: { addingCardio = true },
            onAddRope: { addingRope = true },
            onShowPastScheduleNotice: { showingPastScheduleNotice = true },
            onShowPullScheduleSheet: { showingPullScheduleSheet = true }
        )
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
            HomeTopDateHeaderBar(
                selectedDate: selection.selectedDate,
                selectedLocalDay: selection.selectedLocalDay,
                todayLocalDay: selection.todayLocalDay,
                isTodayVisible: isTodayVisible,
                onSelectToday: { selection.refresh(reason: .explicitToday) }
            )
        }
        .editorialPage()
        .buttonStyle(.plain)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HomePastRescheduleResultBar(
                rescheduleMessage: rescheduleMessage,
                canViewRescheduledDay: canViewRescheduledDay,
                hasUndo: rescheduleUndo != nil,
                onViewRescheduled: {
                    guard let schedule = rescheduledSchedule else { return }
                    let day = TrainingScheduleDate.localDay(schedule)
                    selection.select(localDay: day, scrollToSelection: true)
                    viewingRescheduledDay = day
                },
                onUndo: { undoPastReschedule() },
                onDismiss: {
                    rescheduleMessage = nil
                    rescheduleUndo = nil
                }
            )
        }
        .modifier(HomeReloadTriggersModifier(
            dataReloadToken: dataReloadToken,
            showActive: showActive,
            recordingCardioID: recordingCardio?.id,
            reschedulingPastPlanID: reschedulingPastPlan?.id,
            showingPullScheduleSheet: showingPullScheduleSheet,
            scenePhase: scenePhase,
            onAppearAction: {
                isVisible = true
                refreshDate(.returnFromDetail)
                reloadHomeWorkoutDetails()
            },
            onDisappearAction: { isVisible = false },
            onReload: { reloadHomeWorkoutDetails() },
            onForeground: {
                refreshDate(.foreground)
                reloadHomeWorkoutDetails()
            }
        ))
        .modifier(HomeTimeNotificationsModifier(
            onDayOrTimeZoneChanged: { refreshDate(.dayOrTimeZoneChanged) }
        ))
        .modifier(HomeDestinationsAndAlertsModifier(
            selectedWatchRide: $selectedWatchRide,
            showActive: $showActive,
            activeID: activeID,
            viewingRescheduledDay: $viewingRescheduledDay,
            error: $error,
            showingPastScheduleNotice: $showingPastScheduleNotice,
            skippingPlan: $skippingPlan,
            skipPlanReason: $skipPlanReason,
            watchRideError: $watchRideError,
            schedules: schedules,
            sessions: sessions,
            rope: rope,
            programLinks: programLinks,
            programRevisions: programRevisions,
            selectionTimeZone: selection.timeZone,
            scopedSessionDetails: { localDay, entries in
                scopedSessionDetails(for: localDay, entries: entries)
            },
            onUpdateWatchRideChoice: { ride, candidate in
                updateWatchRideChoice(ride, candidate: candidate)
            },
            onSelectToday: { selection.refresh(reason: .explicitToday) },
            onConfirmSkipPlan: { skipSelectedPlan() }
        ))
        .modifier(HomeSheetsModifier(
            recordingCardio: $recordingCardio,
            recordingCardioEarly: $recordingCardioEarly,
            earlyStartRequest: $earlyStartRequest,
            addingCardio: $addingCardio,
            addingRope: $addingRope,
            reschedulingPastPlan: $reschedulingPastPlan,
            showingPullScheduleSheet: $showingPullScheduleSheet,
            selectedDate: selection.selectedDate,
            selectedLocalDay: selection.selectedLocalDay,
            todayLocalDay: selection.todayLocalDay,
            timeZone: selection.timeZone,
            swappablePlan: swappablePlan,
            onCardioRecorded: {
                selection.refresh(reason: .explicitToday)
                reloadHomeWorkoutDetails()
            },
            onEarlyStartConfirmed: { start($0) },
            onValidateReschedule: { schedule, date in
                try validatePastReschedule(schedule, date: date)
            },
            onRescheduleSaved: { schedule, date in
                try validatePastReschedule(schedule, date: date)
                rescheduleUndo = try ScheduleService.rescheduleManaged(schedule, to: date, in: context)
                rescheduledID = schedule.id
                rescheduleMessage = "已改期至" + date.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN")))
            },
            onSwapSaved: {
                rescheduleUndo = nil
                rescheduledID = nil
                rescheduleMessage = "已互换两天计划"
                reloadHomeWorkoutDetails()
            },
            onRequestSwapFromPull: { plan in
                showingPullScheduleSheet = false
                if let plan {
                    DispatchQueue.main.async { reschedulingPastPlan = plan }
                }
            },
            onPulledSchedule: { schedule, undo in
                rescheduleUndo = undo
                rescheduledID = schedule.id
                let title = TrainingWorkoutPresentation.title(schedule.templateName)
                if selection.selectedLocalDay == selection.todayLocalDay {
                    rescheduleMessage = "已将「\(title)」调到今天"
                } else {
                    rescheduleMessage = "已调至" + selection.selectedDate.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN")))
                }
                reloadHomeWorkoutDetails()
            }
        ))
    }

    #if DEBUG
    private var homePlanTestDigest: String {
        let fetchedExercises = (try? context.fetch(FetchDescriptor<SessionExercise>())) ?? []
        let fetchedSets = (try? context.fetch(FetchDescriptor<SetLog>())) ?? []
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
        for row in fetchedExercises.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            hash.combine(row.id); hash.combine(row.sessionID); hash.combine(row.exerciseName)
            hash.combine(row.targetWeight); hash.combine(row.targetSets); hash.combine(row.plannedSetsJSON)
        }
        for row in fetchedSets.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            hash.combine(row.id); hash.combine(row.sessionID); hash.combine(row.targetWeight); hash.combine(row.targetReps)
            hash.combine(row.actualWeight); hash.combine(row.actualReps); hash.combine(row.isCompleted)
        }
        return "\(schedules.count)/\(sessions.count)/\(fetchedExercises.count)/\(fetchedSets.count):\(hash.finalize())"
    }
    #endif

    private func scopedSessionDetails(for localDay: String, entries: [TrainingScheduleMonthContent.Entry]) -> (exercises: [SessionExercise], logs: [SetLog]) {
        if localDay == selection.selectedLocalDay {
            return (loadedDaySessionExercises, loadedDaySetLogs)
        }
        let sessionIDs = entries.compactMap { entry -> UUID? in
            if case let .session(session, _) = entry { return session.id }
            return nil
        }
        guard !sessionIDs.isEmpty else { return ([], []) }
        let fetchedExercises = (try? context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate {
            sessionIDs.contains($0.sessionID)
        }))) ?? []
        let fetchedLogs = (try? context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
            sessionIDs.contains($0.sessionID)
        }))) ?? []
        return (fetchedExercises, fetchedLogs)
    }

    private func updateWatchRideChoice(_ ride: AppleWatchRide, candidate: HomeAppleWatchCycling.ManualRecord?) {
        do {
            if let candidate {
                let retired = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
                let local = TrainingLocalDayEntries(localDay: ride.localDay, schedules: schedules, sessions: sessions,
                    jumpRopeEntries: rope, excludedScheduleIDs: retired, timeZone: selection.timeZone)
                let details = scopedSessionDetails(for: ride.localDay, entries: local.entries)
                let latest = HomeAppleWatchCycling(rides: cycling.rides, choices: cycling.choices,
                    localDay: ride.localDay, entries: local.entries, localExercises: details.exercises, logs: details.logs)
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

    private func validatePastReschedule(_ schedule: ScheduledWorkout, date: Date) throws {
        guard TrainingLocalDate.key(date) >= TrainingLocalDate.key(.now) else {
            throw NSError(domain: "PastPlanReschedule", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "请选择今天或之后的日期。"])
        }
        try ScheduleService.validateManagedReschedule(schedule, to: date, in: context)
    }

    private func undoPastReschedule() {
        guard let undo = rescheduleUndo else { return }
        do {
            try ScheduleService.undoManaged(undo, in: context)
            rescheduleUndo = nil
            rescheduleMessage = "已撤销本次调整"
            reloadHomeWorkoutDetails()
        } catch { self.error = error.localizedDescription }
    }

    private func skipSelectedPlan() {
        guard let schedule = skippingPlan else { return }
        let reason = skipPlanReason
        skippingPlan = nil
        skipPlanReason = ""
        do {
            rescheduleUndo = try ScheduleService.skipManaged(schedule, reason: reason, in: context)
            rescheduledID = nil
            rescheduleMessage = "已跳过这次训练"
            reloadHomeWorkoutDetails()
        } catch { self.error = error.localizedDescription }
    }

    private func buildDayStatusIndex(
        effectiveSchedules: [ScheduledWorkout],
        progress: [UUID: TrainingWorkSetProgress],
        excludedIDs: Set<UUID>
    ) -> [String: HomeIndexedDayStatus] {
        let zone = selection.timeZone
        var scheduleByID: [UUID: ScheduledWorkout] = [:]
        scheduleByID.reserveCapacity(schedules.count)
        for schedule in schedules where scheduleByID[schedule.id] == nil {
            scheduleByID[schedule.id] = schedule
        }
        var schedulesByDay: [String: [ScheduledWorkout]] = [:]
        for schedule in effectiveSchedules {
            let day = TrainingScheduleDate.localDay(schedule, timeZone: zone)
            schedulesByDay[day, default: []].append(schedule)
        }
        var sessionsByDay: [String: [WorkoutSession]] = [:]
        var seenSessions = Set<UUID>()
        for session in sessions where session.status != .discarded && seenSessions.insert(session.id).inserted {
            let linked = session.scheduledWorkoutID.flatMap { scheduleByID[$0] }
            let day = TrainingHistoryDate.localDay(session, schedule: linked, timeZone: zone)
            sessionsByDay[day, default: []].append(session)
        }
        var ropeByDay: [String: [JumpRopeEntry]] = [:]
        var seenRope = Set<UUID>()
        for entry in rope where seenRope.insert(entry.id).inserted {
            let day: String
            if let explicit = entry.trainingLocalDay {
                day = explicit
            } else if let id = entry.scheduledWorkoutID, let schedule = scheduleByID[id] {
                day = TrainingScheduleDate.localDay(schedule, timeZone: zone)
            } else {
                day = TrainingLocalDate.key(entry.date, timeZone: zone)
            }
            ropeByDay[day, default: []].append(entry)
        }
        let activeDays = Set(schedulesByDay.keys).union(sessionsByDay.keys).union(ropeByDay.keys)
        var index: [String: HomeIndexedDayStatus] = [:]
        index.reserveCapacity(activeDays.count)
        for day in activeDays {
            let daySchedules = schedulesByDay[day] ?? []
            let daySessions = sessionsByDay[day] ?? []
            let dayRope = ropeByDay[day] ?? []
            let daySummary = TrainingDaySummary(
                localDay: day,
                schedules: daySchedules,
                sessions: daySessions,
                progress: progress,
                jumpRopeEntries: dayRope,
                excludedScheduleIDs: excludedIDs,
                timeZone: zone
            )
            let status = daySummary.homeDateStatus
            index[day] = HomeIndexedDayStatus(
                symbolName: status.symbolName,
                label: status.label,
                feedbackTone: daySummary.feedback.tone,
                feedbackSymbolName: daySummary.feedback.symbolName
            )
        }
        return index
    }

    private func refreshDate(_ reason: TrainingDateSelection.RefreshReason) {
        let hasActiveSessionOnScreen = showActive && sessions.contains { $0.status == .inProgress }
        selection.refresh(reason: reason, hasActiveSession: hasActiveSessionOnScreen,
            isEditing: reschedulingPastPlan != nil || skippingPlan != nil || recordingCardio != nil || earlyStartRequest != nil || addingCardio || addingRope,
            isShowingDetail: !isVisible || showActive)
    }

    private func prepareEarlyStart(_ schedule: ScheduledWorkout) {
        do {
            if let plan = try ScheduleService.previewEarlyExecutionShift(for: schedule, in: context) {
                earlyStartRequest = EarlyExecutionStartRequest(schedule: schedule, plan: plan)
            } else {
                start(schedule)
            }
        } catch {
            self.error = error.localizedDescription
        }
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

private struct HomeTopDateHeaderBar: View {
    let selectedDate: Date
    let selectedLocalDay: String
    let todayLocalDay: String
    let isTodayVisible: Bool
    let onSelectToday: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            NavigationLink {
                TrainingDateMenuView(localDay: selectedLocalDay)
            } label: {
                HStack(spacing: 6) {
                    Text(selectedDate, format: .dateTime.month().day())
                        .font(.headline.weight(.bold)).tracking(-0.3)
                    Text(selectedDate, format: .dateTime.weekday())
                        .font(.footnote.weight(.medium)).foregroundStyle(EditorialTheme.muted)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(EditorialTheme.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("训练-所选日期")
            }.accessibilityIdentifier("训练-日期菜单").accessibilityHint("打开这一天的训练菜单")
            Spacer(minLength: 0)
            if selectedLocalDay != todayLocalDay || !isTodayVisible {
                Button(action: onSelectToday) {
                    Text("回今天")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(EditorialTheme.ink)
                        .padding(.horizontal, 13)
                        .frame(minHeight: 32)
                        .background(EditorialTheme.sage, in: Capsule())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("回到今天")
                .accessibilityIdentifier("训练-回到今天")
            }
            NavigationLink { ScheduleView().legacyTrainingScreen() } label: {
                Text("日程")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(EditorialTheme.ink)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }.accessibilityLabel("训练日程").accessibilityIdentifier("训练-日程")
        }
        .padding(.horizontal, AppTheme.pageMargin).padding(.vertical, 6)
        .background(EditorialTheme.paper.ignoresSafeArea(edges: .top))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

private struct HomePastRescheduleResultBar: View {
    let rescheduleMessage: String?
    let canViewRescheduledDay: Bool
    let hasUndo: Bool
    let onViewRescheduled: () -> Void
    let onUndo: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        if let rescheduleMessage {
            VStack(alignment: .leading, spacing: 2) {
                Text(rescheduleMessage).font(.caption).accessibilityIdentifier("过去计划改期-结果")
                HStack(spacing: 14) {
                    if canViewRescheduledDay {
                        Button(action: onViewRescheduled) {
                            Text("查看计划").frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("过去计划改期-查看")
                    }
                    if hasUndo {
                        Button(action: onUndo) {
                            Text("撤销").frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("过去计划改期-撤销")
                    }
                    Spacer()
                    Button(action: onDismiss) {
                        Text("关闭").frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("过去计划改期-关闭结果")
                }.font(.caption.weight(.semibold))
            }.padding(.horizontal, 23).padding(.top, 8)
                .background(AppTheme.surface).foregroundStyle(AppTheme.ink)
        }
    }
}

private struct HomeReloadTriggersModifier: ViewModifier {
    let dataReloadToken: String
    let showActive: Bool
    let recordingCardioID: UUID?
    let reschedulingPastPlanID: UUID?
    let showingPullScheduleSheet: Bool
    let scenePhase: ScenePhase
    let onAppearAction: () -> Void
    let onDisappearAction: () -> Void
    let onReload: () -> Void
    let onForeground: () -> Void

    func body(content: Content) -> some View {
        content
            .onAppear(perform: onAppearAction)
            .onDisappear(perform: onDisappearAction)
            .onChange(of: dataReloadToken) { _, _ in onReload() }
            .onChange(of: showActive) { _, active in if !active { onReload() } }
            .onChange(of: recordingCardioID) { _, id in if id == nil { onReload() } }
            .onChange(of: reschedulingPastPlanID) { _, id in if id == nil { onReload() } }
            .onChange(of: showingPullScheduleSheet) { _, presented in if !presented { onReload() } }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { onForeground() }
            }
    }
}

private struct HomeTimeNotificationsModifier: ViewModifier {
    let onDayOrTimeZoneChanged: () -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in onDayOrTimeZoneChanged() }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in onDayOrTimeZoneChanged() }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in onDayOrTimeZoneChanged() }
    }
}

private struct HomeDestinationsAndAlertsModifier: ViewModifier {
    @Binding var selectedWatchRide: HomeWatchRideSelection?
    @Binding var showActive: Bool
    let activeID: UUID?
    @Binding var viewingRescheduledDay: String?
    @Binding var error: String?
    @Binding var showingPastScheduleNotice: Bool
    @Binding var skippingPlan: ScheduledWorkout?
    @Binding var skipPlanReason: String
    @Binding var watchRideError: String?
    let schedules: [ScheduledWorkout]
    let sessions: [WorkoutSession]
    let rope: [JumpRopeEntry]
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let selectionTimeZone: TimeZone
    let scopedSessionDetails: (String, [TrainingScheduleMonthContent.Entry]) -> (exercises: [SessionExercise], logs: [SetLog])
    let onUpdateWatchRideChoice: (AppleWatchRide, HomeAppleWatchCycling.ManualRecord?) -> Void
    let onSelectToday: () -> Void
    let onConfirmSkipPlan: () -> Void

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $selectedWatchRide) { selection in
                HomeWatchRideDestinationView(
                    rideID: selection.id,
                    localDay: selection.localDay,
                    schedules: schedules,
                    sessions: sessions,
                    rope: rope,
                    programLinks: programLinks,
                    programRevisions: programRevisions,
                    selectionTimeZone: selectionTimeZone,
                    watchRideError: $watchRideError,
                    scopedSessionDetails: scopedSessionDetails,
                    onUpdateWatchRideChoice: onUpdateWatchRideChoice
                )
            }
            .navigationDestination(isPresented: $showActive) {
                if let activeID { ActiveWorkoutView(sessionID: activeID).legacyTrainingScreen() }
            }
            .navigationDestination(isPresented: Binding(
                get: { viewingRescheduledDay != nil }, set: { if !$0 { viewingRescheduledDay = nil } }
            )) {
                if let day = viewingRescheduledDay { TrainingDateMenuView(localDay: day) }
            }
            .alert("操作未完成", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("知道了", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
            .alert("过去日期无法调入", isPresented: $showingPastScheduleNotice) {
                Button("回到今天", action: onSelectToday)
                Button("知道了", role: .cancel) {}
            } message: { Text("这一天没有可调整的待练安排，可切回今天调整后续日程。") }
            .alert("跳过这次训练？", isPresented: Binding(
                get: { skippingPlan != nil },
                set: { if !$0 { skippingPlan = nil; skipPlanReason = "" } }
            )) {
                TextField("原因（可选）", text: $skipPlanReason)
                Button("取消", role: .cancel) { skippingPlan = nil; skipPlanReason = "" }
                Button("确认跳过", role: .destructive, action: onConfirmSkipPlan)
            } message: { Text("跳过后可在日程或日期菜单随时恢复。") }
    }
}

private struct HomeSheetsModifier: ViewModifier {
    @Binding var recordingCardio: ScheduledWorkout?
    @Binding var recordingCardioEarly: Bool
    @Binding var earlyStartRequest: EarlyExecutionStartRequest?
    @Binding var addingCardio: Bool
    @Binding var addingRope: Bool
    @Binding var reschedulingPastPlan: ScheduledWorkout?
    @Binding var showingPullScheduleSheet: Bool
    let selectedDate: Date
    let selectedLocalDay: String
    let todayLocalDay: String
    let timeZone: TimeZone
    let swappablePlan: ScheduledWorkout?
    let onCardioRecorded: () -> Void
    let onEarlyStartConfirmed: (ScheduledWorkout) -> Void
    let onValidateReschedule: (ScheduledWorkout, Date) throws -> Void
    let onRescheduleSaved: (ScheduledWorkout, Date) throws -> Void
    let onSwapSaved: () -> Void
    let onRequestSwapFromPull: (ScheduledWorkout?) -> Void
    let onPulledSchedule: (ScheduledWorkout, ScheduleManagementUndo) -> Void

    func body(content: Content) -> some View {
        content
            .sheet(item: $recordingCardio, onDismiss: { recordingCardioEarly = false }) { schedule in
                CardioWorkoutRecordSheet(schedule: schedule, allowEarlyCompletionToToday: recordingCardioEarly) {
                    onCardioRecorded()
                }
            }
            .sheet(item: $earlyStartRequest) { request in
                EarlyExecutionStartSheet(plan: request.plan) {
                    onEarlyStartConfirmed(request.schedule)
                }
            }
            .sheet(isPresented: $addingCardio) { AddCardioWorkoutSheet(date: selectedDate) }
            .sheet(isPresented: $addingRope) { JumpRopeMenuPlanSheet(localDay: selectedLocalDay) }
            .sheet(item: $reschedulingPastPlan) { schedule in
                RescheduleWorkoutView(
                    schedule: schedule,
                    minimumDate: Date.now.startOfDay,
                    resultDestination: "当前首页",
                    validate: { date in try onValidateReschedule(schedule, date) },
                    onSave: { date in try onRescheduleSaved(schedule, date) },
                    onSwapSaved: onSwapSaved
                )
                .tint(AppTheme.ink)
            }
            .sheet(isPresented: $showingPullScheduleSheet) {
                HomePullScheduleSheet(
                    targetDate: selectedDate,
                    targetLocalDay: selectedLocalDay,
                    todayLocalDay: todayLocalDay,
                    timeZone: timeZone,
                    hasSwappableTargetPlan: swappablePlan != nil,
                    onRequestSwap: { onRequestSwapFromPull(swappablePlan) },
                    onPulled: onPulledSchedule
                )
                .tint(AppTheme.ink)
            }
    }
}

private struct HomeScrollBodyView: View {
    let selection: TrainingDateSelection
    let statusIndex: [String: HomeIndexedDayStatus]
    let rideDays: Set<String>
    let weeklyProgress: HomeWeeklyTrainingProgress
    let currentEffectiveSchedules: [ScheduledWorkout]
    let currentProgress: [UUID: TrainingWorkSetProgress]
    let currentSummary: TrainingDaySummary
    let localEntries: [TrainingScheduleMonthContent.Entry]
    let visibleLocalEntries: [TrainingScheduleMonthContent.Entry]
    let visibleCount: Int
    let currentActive: WorkoutSession?
    let currentPlanned: ScheduledWorkout?
    let watch: HomeAppleWatchCycling
    let isFutureSelectedDay: Bool
    let selectedManageablePlans: [ScheduledWorkout]
    let manageablePastPlanIDs: Set<UUID>
    let otherDayActiveSessions: [WorkoutSession]
    let upcoming: [ScheduledWorkout]
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let catalog: [Exercise]
    let loadedDaySessionExercises: [SessionExercise]
    let loadedDaySetLogs: [SetLog]
    let starting: Bool
    let onTodayVisibilityChange: (Bool) -> Void
    let onSelectDate: (String) -> Void
    let onResumeSession: (UUID) -> Void
    let onRecordCardio: (ScheduledWorkout, Bool) -> Void
    let onEarlyStart: (ScheduledWorkout) -> Void
    let onStart: (ScheduledWorkout) -> Void
    let onReschedulePast: (ScheduledWorkout) -> Void
    let onSkipPlan: (ScheduledWorkout) -> Void
    let onSelectWatchRide: (HomeAppleWatchCycling.Entry) -> Void
    let onAddCardio: () -> Void
    let onAddRope: () -> Void
    let onShowPastScheduleNotice: () -> Void
    let onShowPullScheduleSheet: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HomeWeekHeaderView(
                    selectedDate: selection.selectedDate,
                    today: selection.today,
                    timeZone: selection.timeZone,
                    selectedLocalDay: selection.selectedLocalDay,
                    todayLocalDay: selection.todayLocalDay,
                    scrollRevision: selection.scrollRevision,
                    statusIndex: statusIndex,
                    rideDays: rideDays,
                    weeklyProgress: weeklyProgress,
                    onSelectDate: onSelectDate,
                    onTodayVisibilityChange: onTodayVisibilityChange
                )
                HomePrimarySectionView(
                    selectedLocalDay: selection.selectedLocalDay,
                    todayLocalDay: selection.todayLocalDay,
                    timeZone: selection.timeZone,
                    currentEffectiveSchedules: currentEffectiveSchedules,
                    currentProgress: currentProgress,
                    currentSummary: currentSummary,
                    localEntries: localEntries,
                    visibleLocalEntries: visibleLocalEntries,
                    visibleCount: visibleCount,
                    currentActive: currentActive,
                    currentPlanned: currentPlanned,
                    watchCompleted: watch.completed,
                    isFutureSelectedDay: isFutureSelectedDay,
                    manageablePastPlanIDs: manageablePastPlanIDs,
                    programLinks: programLinks,
                    programRevisions: programRevisions,
                    catalog: catalog,
                    loadedDaySessionExercises: loadedDaySessionExercises,
                    loadedDaySetLogs: loadedDaySetLogs,
                    starting: starting,
                    onResumeSession: onResumeSession,
                    onRecordCardio: onRecordCardio,
                    onEarlyStart: onEarlyStart,
                    onStart: onStart,
                    onReschedulePast: onReschedulePast,
                    onSelectWatchRide: onSelectWatchRide
                )
                ForEach(watch.toReview) { entry in
                    HomeWatchRideCardView(
                        entry: entry,
                        programLinks: programLinks,
                        programRevisions: programRevisions,
                        onSelect: { onSelectWatchRide(entry) }
                    )
                }
                HomeActionCardsRowView(
                    selectedDate: selection.selectedDate,
                    selectedLocalDay: selection.selectedLocalDay,
                    todayLocalDay: selection.todayLocalDay,
                    manageablePlans: selectedManageablePlans,
                    onAddCardio: onAddCardio,
                    onAddRope: onAddRope,
                    onShowPastScheduleNotice: onShowPastScheduleNotice,
                    onShowPullScheduleSheet: onShowPullScheduleSheet,
                    onReschedulePlan: onReschedulePast,
                    onSkipPlan: onSkipPlan
                )
                .padding(.top, 4)
                ForEach(otherDayActiveSessions) { session in
                    Button { onResumeSession(session.id) } label: {
                        EditorialRow(title: session.templateName, subtitle: "其他日期 · 继续训练", icon: "play.circle")
                    }.accessibilityIdentifier("训练-其他日期继续-\(session.id.uuidString)")
                }
                if currentSummary.hasActualRecords, let pending = currentSummary.pendingPlansLabel {
                    NavigationLink { ScheduleView().legacyTrainingScreen() } label: {
                        EditorialRow(title: "其他待完成安排", subtitle: pending, icon: "clock")
                    }.accessibilityIdentifier("训练-其他待完成安排")
                }
                if !upcoming.isEmpty {
                    HomeUpcomingTimelineView(items: upcoming, selectedDate: selection.selectedDate)
                }
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.top, 12)
            .padding(.bottom, 22)
        }
    }
}

private struct HomeWeekHeaderView: View {
    private static let emptyDayFeedback = TrainingDayFeedback(states: [])

    let selectedDate: Date
    let today: Date
    let timeZone: TimeZone
    let selectedLocalDay: String
    let todayLocalDay: String
    let scrollRevision: Int
    let statusIndex: [String: HomeIndexedDayStatus]
    let rideDays: Set<String>
    let weeklyProgress: HomeWeeklyTrainingProgress
    let onSelectDate: (String) -> Void
    let onTodayVisibilityChange: (Bool) -> Void

    var body: some View {
        let calendar = TrainingLocalDate.gregorianCalendar(for: timeZone)
        VStack(alignment: .leading, spacing: 10) {
            TrainingContinuousDateStrip(
                selectedDate: selectedDate,
                today: today,
                timeZone: timeZone,
                navigationRevision: scrollRevision,
                dayContent: { day, key in
                    weekDay(
                        day,
                        key: key,
                        calendar: calendar,
                        status: statusIndex[key],
                        hasWatchRide: rideDays.contains(key)
                    )
                },
                onTodayVisibilityChange: onTodayVisibilityChange
            )
            .id(timeZone.identifier)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, -8)

            if weeklyProgress.isVisible {
                HomeWeeklyProgressStrip(progress: weeklyProgress)
            }
        }
    }

    private func weekDay(
        _ day: Date,
        key: String,
        calendar: Calendar,
        status: HomeIndexedDayStatus?,
        hasWatchRide: Bool
    ) -> TrainingDatePresentation {
        let selected = key == selectedLocalDay
        let isToday = key == todayLocalDay
        let dayNumber = calendar.component(.day, from: day)
        let tone = status?.feedbackTone ?? .none
        let statusLabel = status?.label ?? Self.emptyDayFeedback.label
        let feedbackSymbol = status?.feedbackSymbolName ?? Self.emptyDayFeedback.symbolName
        let usesRideBadge = hasWatchRide && (tone == .none || tone == .gray)
        let resolvedSymbol = usesRideBadge ? "checkmark.circle.fill" : status?.symbolName
        let showsDot = key > todayLocalDay && feedbackSymbol == "clock"
        let isRestDay = resolvedSymbol == nil && !showsDot && !hasWatchRide
        return TrainingDatePresentation(
            key: key,
            weekday: TrainingLocalDate.chineseNarrowWeekday(day, timeZone: calendar.timeZone),
            number: String(dayNumber),
            isToday: isToday,
            isSelected: selected,
            isRestDay: isRestDay,
            symbolName: resolvedSymbol,
            showsFutureDot: showsDot,
            accessibilityLabel: day.formatted(.dateTime.month().day().weekday()) + "，"
                + (hasWatchRide ? (tone == .none ? "已记录骑行" : statusLabel + "，已记录骑行") : statusLabel),
            onSelect: { onSelectDate(key) }
        )
    }
}

private struct HomePrimarySectionView: View {
    let selectedLocalDay: String
    let todayLocalDay: String
    let timeZone: TimeZone
    let currentEffectiveSchedules: [ScheduledWorkout]
    let currentProgress: [UUID: TrainingWorkSetProgress]
    let currentSummary: TrainingDaySummary
    let localEntries: [TrainingScheduleMonthContent.Entry]
    let visibleLocalEntries: [TrainingScheduleMonthContent.Entry]
    let visibleCount: Int
    let currentActive: WorkoutSession?
    let currentPlanned: ScheduledWorkout?
    let watchCompleted: [HomeAppleWatchCycling.Entry]
    let isFutureSelectedDay: Bool
    let manageablePastPlanIDs: Set<UUID>
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let catalog: [Exercise]
    let loadedDaySessionExercises: [SessionExercise]
    let loadedDaySetLogs: [SetLog]
    let starting: Bool
    let onResumeSession: (UUID) -> Void
    let onRecordCardio: (ScheduledWorkout, Bool) -> Void
    let onEarlyStart: (ScheduledWorkout) -> Void
    let onStart: (ScheduledWorkout) -> Void
    let onReschedulePast: (ScheduledWorkout) -> Void
    let onSelectWatchRide: (HomeAppleWatchCycling.Entry) -> Void

    var body: some View {
        if !watchCompleted.isEmpty || visibleCount > 1 {
            VStack(alignment: .leading, spacing: 20) {
                if visibleCount > 1 {
                    HStack(alignment: .firstTextBaseline) {
                        Text(selectedLocalDay == todayLocalDay ? "今天的运动" : "当天的运动")
                            .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("\(visibleCount) 项").font(.caption).foregroundStyle(EditorialTheme.muted)
                    }
                }
                ForEach(visibleLocalEntries) { entry in
                    HomeDayEntryCardView(
                        entry: entry,
                        progress: currentProgress,
                        isFutureDay: isFutureSelectedDay,
                        selectedLocalDay: selectedLocalDay,
                        todayLocalDay: todayLocalDay,
                        starting: starting,
                        manageablePastPlanIDs: manageablePastPlanIDs,
                        programLinks: programLinks,
                        programRevisions: programRevisions,
                        catalog: catalog,
                        loadedDaySessionExercises: loadedDaySessionExercises,
                        loadedDaySetLogs: loadedDaySetLogs,
                        onRecordCardio: onRecordCardio,
                        onEarlyStart: onEarlyStart,
                        onStart: onStart,
                        onReschedulePast: onReschedulePast,
                        onResumeSession: onResumeSession
                    )
                }
                ForEach(watchCompleted) { entry in
                    HomeWatchRideCardView(
                        entry: entry,
                        programLinks: programLinks,
                        programRevisions: programRevisions,
                        onSelect: { onSelectWatchRide(entry) }
                    )
                }
            }
        } else if let active = currentActive {
            HomeActiveSessionHeroView(
                active: active,
                effectiveSchedules: currentEffectiveSchedules,
                progress: currentProgress,
                loadedDaySessionExercises: loadedDaySessionExercises,
                loadedDaySetLogs: loadedDaySetLogs,
                programLinks: programLinks,
                programRevisions: programRevisions,
                onResume: { onResumeSession(active.id) }
            )
        } else if currentSummary.hasActualRecords {
            HomeActualCardView(
                summary: currentSummary,
                effectiveSchedules: currentEffectiveSchedules,
                progress: currentProgress,
                selectedLocalDay: selectedLocalDay,
                timeZone: timeZone,
                loadedDaySessionExercises: loadedDaySessionExercises,
                loadedDaySetLogs: loadedDaySetLogs,
                programLinks: programLinks,
                programRevisions: programRevisions
            )
        } else if let planned = currentPlanned {
            HomePlannedWorkoutHeroView(
                planned: planned,
                selectedLocalDay: selectedLocalDay,
                todayLocalDay: todayLocalDay,
                isFutureSelectedDay: isFutureSelectedDay,
                starting: starting,
                canReschedulePast: selectedLocalDay < todayLocalDay && manageablePastPlanIDs.contains(planned.id),
                programLinks: programLinks,
                programRevisions: programRevisions,
                catalog: catalog,
                onRecordCardio: onRecordCardio,
                onEarlyStart: onEarlyStart,
                onStart: onStart,
                onReschedulePast: onReschedulePast
            )
        } else if let entry = localEntries.first {
            HomeDayEntryCardView(
                entry: entry,
                progress: currentProgress,
                isFutureDay: isFutureSelectedDay,
                selectedLocalDay: selectedLocalDay,
                todayLocalDay: todayLocalDay,
                starting: starting,
                manageablePastPlanIDs: manageablePastPlanIDs,
                programLinks: programLinks,
                programRevisions: programRevisions,
                catalog: catalog,
                loadedDaySessionExercises: loadedDaySessionExercises,
                loadedDaySetLogs: loadedDaySetLogs,
                onRecordCardio: onRecordCardio,
                onEarlyStart: onEarlyStart,
                onStart: onStart,
                onReschedulePast: onReschedulePast,
                onResumeSession: onResumeSession
            )
        } else {
            VStack(spacing: 14) {
                HomeEmptyCardView()
                NavigationLink { TrainingDateMenuView(localDay: selectedLocalDay) } label: {
                    HomeCarbonActionLabel(title: "安排训练")
                }.accessibilityIdentifier("安排今天训练")
            }
        }
    }
}

private struct HomeActiveSessionHeroView: View {
    let active: WorkoutSession
    let effectiveSchedules: [ScheduledWorkout]
    let progress: [UUID: TrainingWorkSetProgress]
    let loadedDaySessionExercises: [SessionExercise]
    let loadedDaySetLogs: [SetLog]
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let onResume: () -> Void

    var body: some View {
        let cardio = CardioWorkoutPresentation.actual(active, exercises: loadedDaySessionExercises, logs: loadedDaySetLogs)
        let linkedSchedule = effectiveSchedules.first(where: { $0.id == active.scheduledWorkoutID })
        let category = cardio == nil ? "力量训练" : (cardio?.symbolName == "figure.outdoor.cycle" ? "户外骑行" : "有氧运动")
        VStack(spacing: 14) {
            HomeBreakoutCardView(
                title: active.templateName,
                category: category,
                status: "进行中",
                statusIcon: "play.circle",
                exerciseCount: cardio == nil ? loadedDaySessionExercises.filter { $0.sessionID == active.id }.count : nil,
                setCount: cardio == nil ? progress[active.id]?.total : nil,
                cardio: cardio,
                completionState: .active,
                planSchedule: linkedSchedule,
                programLinks: programLinks,
                programRevisions: programRevisions
            )
            Button(action: onResume) {
                HomeCarbonActionLabel(title: "继续训练")
            }
            .accessibilityLabel("继续训练").accessibilityIdentifier("继续训练")
        }
    }
}

private struct HomePlannedWorkoutHeroView: View {
    let planned: ScheduledWorkout
    let selectedLocalDay: String
    let todayLocalDay: String
    let isFutureSelectedDay: Bool
    let starting: Bool
    let canReschedulePast: Bool
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let catalog: [Exercise]
    let onRecordCardio: (ScheduledWorkout, Bool) -> Void
    let onEarlyStart: (ScheduledWorkout) -> Void
    let onStart: (ScheduledWorkout) -> Void
    let onReschedulePast: (ScheduledWorkout) -> Void

    var body: some View {
        let cardio = CardioWorkoutPresentation.plan(planned)
        let isRope = TrainingDateMenuService.isJumpRope(planned, links: programLinks, revisions: programRevisions, exercises: catalog)
        let category = cardio == nil
            ? (isRope ? "跳绳" : "力量训练")
            : (cardio?.symbolName == "figure.outdoor.cycle" ? "户外骑行" : "有氧运动")
        VStack(spacing: 14) {
            HomeBreakoutCardView(
                title: planned.templateName,
                category: category,
                status: "待练",
                statusIcon: "clock",
                exerciseCount: cardio == nil && !isRope && !planned.planSnapshot.isEmpty ? planned.planSnapshot.count : nil,
                setCount: cardio == nil && !isRope && !planned.planSnapshot.isEmpty ? planned.planSnapshot.reduce(0) { $0 + $1.targetSets } : nil,
                cardio: cardio,
                presentation: TrainingWorkoutPresentation.upcoming(planned),
                completionState: .pending,
                planSchedule: planned,
                programLinks: programLinks,
                programRevisions: programRevisions
            )
            if cardio != nil {
                if !isFutureSelectedDay {
                    Button { onRecordCardio(planned, false) } label: {
                        HomeCarbonActionLabel(title: "记录完成")
                    }
                    .accessibilityIdentifier("训练-记录有氧")
                } else {
                    Button { onRecordCardio(planned, true) } label: {
                        HomeCarbonActionLabel(title: "提前记录", subtitle: "计入今天")
                    }
                    .accessibilityLabel("提前到今天记录")
                    .accessibilityIdentifier("训练-提前记录有氧")
                }
            } else if isRope {
                NavigationLink { TrainingDateMenuView(localDay: selectedLocalDay) } label: {
                    HomeCarbonActionLabel(title: "打开菜单")
                }.accessibilityIdentifier("训练-打开跳绳菜单")
            } else if isFutureSelectedDay {
                Button { onEarlyStart(planned) } label: {
                    HomeCarbonActionLabel(title: starting ? "准备中…" : "提前开练", subtitle: starting ? nil : "计入今天")
                }
                .disabled(starting)
                .accessibilityLabel("提前到今天开练")
                .accessibilityIdentifier("训练-提前开始")
            } else {
                Button { onStart(planned) } label: {
                    HomeCarbonActionLabel(title: starting ? "准备中…" : "开始训练")
                }
                .disabled(starting)
                .accessibilityLabel("开始训练")
            }
            if canReschedulePast {
                Button { onReschedulePast(planned) } label: {
                    Label("调整训练日期", systemImage: "calendar.badge.clock")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(EditorialTheme.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }.accessibilityIdentifier("训练-调整过去计划日期")
            }
        }
    }
}

private struct HomeActionCardsRowView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let selectedDate: Date
    let selectedLocalDay: String
    let todayLocalDay: String
    let manageablePlans: [ScheduledWorkout]
    let onAddCardio: () -> Void
    let onAddRope: () -> Void
    let onShowPastScheduleNotice: () -> Void
    let onShowPullScheduleSheet: () -> Void
    let onReschedulePlan: (ScheduledWorkout) -> Void
    let onSkipPlan: (ScheduledWorkout) -> Void

    var body: some View {
        let isPastDay = selectedLocalDay < todayLocalDay
        let pullActionTitle = selectedLocalDay == todayLocalDay ? "把后续安排调到今天" : "把其他安排调到这天"
        let actionCardsLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        actionCardsLayout {
            Menu {
                NavigationLink("添加力量训练") {
                    DailyWorkoutBuilderView(initialDate: selectedDate, intent: .append).legacyTrainingScreen()
                }
                Button("添加有氧运动", action: onAddCardio)
                Button("添加跳绳", action: onAddRope)
            } label: {
                HomeTactileActionCardLabel(
                    icon: "plus",
                    title: "添加运动",
                    subtitle: "力量 · 有氧 · 跳绳"
                )
            }
            .accessibilityLabel(selectedLocalDay == todayLocalDay ? "添加今天的运动" : "添加当天运动")
            .accessibilityIdentifier("训练-添加当天运动")

            HomeAdjustScheduleControlView(
                manageablePlans: manageablePlans,
                isPastDay: isPastDay,
                pullActionTitle: pullActionTitle,
                onShowPastScheduleNotice: onShowPastScheduleNotice,
                onShowPullScheduleSheet: onShowPullScheduleSheet,
                onReschedulePlan: onReschedulePlan,
                onSkipPlan: onSkipPlan
            )
        }
    }
}

private struct HomeAdjustScheduleControlView: View {
    let manageablePlans: [ScheduledWorkout]
    let isPastDay: Bool
    let pullActionTitle: String
    let onShowPastScheduleNotice: () -> Void
    let onShowPullScheduleSheet: () -> Void
    let onReschedulePlan: (ScheduledWorkout) -> Void
    let onSkipPlan: (ScheduledWorkout) -> Void

    var body: some View {
        let card = HomeTactileActionCardLabel(
            icon: "arrow.left.arrow.right",
            title: "调整日程",
            subtitle: "改期 · 互换 · 跳过"
        )
        if manageablePlans.isEmpty {
            Button {
                if isPastDay { onShowPastScheduleNotice() }
                else { onShowPullScheduleSheet() }
            } label: { card }
            .accessibilityLabel("调整日程")
            .accessibilityIdentifier("训练-调整日程")
        } else {
            Menu {
                if manageablePlans.count == 1, let single = manageablePlans.first {
                    Button("改期或与其他日期互换", systemImage: "calendar.badge.clock") {
                        onReschedulePlan(single)
                    }
                    if !isPastDay {
                        Button(pullActionTitle, systemImage: "arrow.down.left", action: onShowPullScheduleSheet)
                    }
                    Button("跳过这次训练", systemImage: "forward.end", role: .destructive) {
                        onSkipPlan(single)
                    }
                } else {
                    ForEach(manageablePlans) { plan in
                        Button("调整 / 互换：\(TrainingWorkoutPresentation.title(plan.templateName))", systemImage: "calendar.badge.clock") {
                            onReschedulePlan(plan)
                        }
                    }
                    if !isPastDay {
                        Button(pullActionTitle, systemImage: "arrow.down.left", action: onShowPullScheduleSheet)
                    }
                    ForEach(manageablePlans) { plan in
                        Button("跳过：\(TrainingWorkoutPresentation.title(plan.templateName))", systemImage: "forward.end", role: .destructive) {
                            onSkipPlan(plan)
                        }
                    }
                }
            } label: { card }
            .accessibilityLabel("调整日程")
            .accessibilityIdentifier("训练-调整日程")
        }
    }
}

private struct HomeActualDestinationView: View {
    let record: HomeActualRecord
    let isCardioSession: Bool

    var body: some View {
        switch record {
        case .session(let session):
            if isCardioSession {
                CardioWorkoutSummaryView(sessionID: session.id)
            } else {
                WorkoutDetailView(sessionID: session.id).legacyTrainingScreen()
            }
        case .rope(let entry):
            JumpRopeMenuRecordDetail(entry: entry)
        }
    }
}

private struct HomeEntryHeaderView: View {
    let category: String
    let title: String
    let symbol: String
    var state: HomeCompletionVisualState = .pending

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(category).font(.caption).foregroundStyle(EditorialTheme.muted)
                Text(title).font(.title.bold()).tracking(-0.7).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HomeWorkoutBadge(symbol: symbol, state: state)
        }
    }
}

private struct HomeEntryPlanLinkView: View {
    let schedule: ScheduledWorkout
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]

    var body: some View {
        NavigationLink {
            SavedSchedulePlanView(
                schedule: schedule,
                draft: TrainingPlanPresentation.cardioDraft(
                    scheduleID: schedule.id,
                    links: programLinks,
                    revisions: programRevisions
                )
            )
        } label: {
            HStack(spacing: 3) {
                Text("查看计划")
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
            .font(.caption).foregroundStyle(EditorialTheme.muted).frame(minHeight: 44)
        }.accessibilityIdentifier("训练-查看计划-" + schedule.id.uuidString)
    }
}

private struct HomeEntryStatusView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let text: String
    let symbol: String
    var state: HomeCompletionVisualState = .pending
    let schedule: ScheduledWorkout?
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]

    var body: some View {
        let status = Label(text, systemImage: symbol)
            .font(.caption.weight(state.isFinished ? .semibold : .medium))
            .foregroundStyle(state.pillForeground)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(state.pillBackground, in: Capsule())
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                status
                if let schedule {
                    HomeEntryPlanLinkView(schedule: schedule, programLinks: programLinks, programRevisions: programRevisions)
                }
            }
        } else {
            HStack(alignment: .top) {
                status
                Spacer(minLength: 0)
                if let schedule {
                    HomeEntryPlanLinkView(schedule: schedule, programLinks: programLinks, programRevisions: programRevisions)
                }
            }
        }
    }
}

private struct HomeEntryMetricView: View {
    let value: String
    let label: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value).font(.title.bold().italic()).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(EditorialTheme.muted)
        }
    }
}

private struct HomeEntryCompletionMetricView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let count: TrainingWorkSetProgress
    let state: HomeCompletionVisualState

    var body: some View {
        let fraction = count.completionFraction ?? 1
        let percent = Int((fraction * 100).rounded())
        let unitLabel = state == .partial ? "组已记录" : "组已完成"
        VStack(alignment: .leading, spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(count.completed) / \(count.total)")
                        .font(.title.bold().italic())
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(unitLabel).font(.caption).foregroundStyle(EditorialTheme.muted)
                        if count.total > 0 {
                            Text("\(percent)%")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(state.accentColor)
                        }
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(count.completed) / \(count.total)").font(.title.bold().italic()).monospacedDigit()
                    Text(unitLabel).font(.caption).foregroundStyle(EditorialTheme.muted)
                    Spacer(minLength: 8)
                    if count.total > 0 {
                        Text("\(percent)%")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(state.accentColor)
                    }
                }
            }
            if count.total > 0 {
                HomeCompletionProgressBar(fraction: fraction, color: state.accentColor)
            }
        }
    }
}

private struct HomeDayEntryCardView: View {
    let entry: TrainingScheduleMonthContent.Entry
    let progress: [UUID: TrainingWorkSetProgress]
    let isFutureDay: Bool
    let selectedLocalDay: String
    let todayLocalDay: String
    let starting: Bool
    let manageablePastPlanIDs: Set<UUID>
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let catalog: [Exercise]
    let loadedDaySessionExercises: [SessionExercise]
    let loadedDaySetLogs: [SetLog]
    let onRecordCardio: (ScheduledWorkout, Bool) -> Void
    let onEarlyStart: (ScheduledWorkout) -> Void
    let onStart: (ScheduledWorkout) -> Void
    let onReschedulePast: (ScheduledWorkout) -> Void
    let onResumeSession: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch entry {
            case .arrangement(let schedule):
                HomeArrangementEntryContentView(
                    schedule: schedule,
                    isFutureDay: isFutureDay,
                    selectedLocalDay: selectedLocalDay,
                    todayLocalDay: todayLocalDay,
                    starting: starting,
                    manageablePastPlanIDs: manageablePastPlanIDs,
                    programLinks: programLinks,
                    programRevisions: programRevisions,
                    catalog: catalog,
                    onRecordCardio: onRecordCardio,
                    onEarlyStart: onEarlyStart,
                    onStart: onStart,
                    onReschedulePast: onReschedulePast
                )
            case .session(let session, let linked):
                HomeSessionEntryContentView(
                    session: session,
                    linked: linked,
                    progress: progress,
                    loadedDaySessionExercises: loadedDaySessionExercises,
                    loadedDaySetLogs: loadedDaySetLogs,
                    programLinks: programLinks,
                    programRevisions: programRevisions,
                    onResumeSession: onResumeSession
                )
            case .jumpRope(let record, let linked):
                HomeEntryHeaderView(category: "跳绳", title: "跳绳", symbol: "figure.jumprope", state: .completed)
                HomeEntryStatusView(
                    text: "已完成",
                    symbol: "checkmark.circle.fill",
                    state: .completed,
                    schedule: linked,
                    programLinks: programLinks,
                    programRevisions: programRevisions
                )
                Text(record.displaySummary).font(.caption).foregroundStyle(EditorialTheme.muted)
                NavigationLink { HomeActualDestinationView(record: .rope(record), isCardioSession: false) } label: {
                    EditorialCompletedAction(title: "查看记录", state: .completed)
                }.accessibilityIdentifier("训练-查看跳绳记录-" + record.id.uuidString)
            }
        }
        .padding(20)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("训练-场次-" + entry.id)
    }
}

private struct HomeArrangementEntryContentView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let schedule: ScheduledWorkout
    let isFutureDay: Bool
    let selectedLocalDay: String
    let todayLocalDay: String
    let starting: Bool
    let manageablePastPlanIDs: Set<UUID>
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let catalog: [Exercise]
    let onRecordCardio: (ScheduledWorkout, Bool) -> Void
    let onEarlyStart: (ScheduledWorkout) -> Void
    let onStart: (ScheduledWorkout) -> Void
    let onReschedulePast: (ScheduledWorkout) -> Void

    var body: some View {
        let cardio = CardioWorkoutPresentation.plan(schedule)
        let display = TrainingWorkoutPresentation.upcoming(schedule)
        let isRope = TrainingDateMenuService.isJumpRope(schedule, links: programLinks, revisions: programRevisions, exercises: catalog)
        let symbol = cardio?.symbolName ?? display.symbolName
        let visualState: HomeCompletionVisualState = switch schedule.status {
        case .planned: .pending
        case .inProgress: .active
        case .completed: .completed
        case .skipped: .skipped
        }
        let statusText: String = switch schedule.status {
        case .planned: "待开始"
        case .inProgress: "进行中"
        case .completed: "已完成"
        case .skipped: "已跳过"
        }
        let statusSymbol: String = switch schedule.status {
        case .planned: "clock"
        case .inProgress: "play.circle"
        case .completed: "checkmark.circle.fill"
        case .skipped: "forward.end.circle"
        }
        HomeEntryHeaderView(
            category: cardio == nil ? (isRope ? "跳绳" : "力量训练") :
                (cardio?.symbolName == "figure.outdoor.cycle" ? "户外骑行" : "有氧运动"),
            title: cardio?.title ?? display.title,
            symbol: symbol,
            state: visualState
        )
        HomeEntryStatusView(
            text: statusText,
            symbol: statusSymbol,
            state: visualState,
            schedule: schedule,
            programLinks: programLinks,
            programRevisions: programRevisions
        )
        if let cardio {
            Text(cardio.durationSeconds == nil ? "计划时长未定" : "计划 " + cardio.durationLabel)
                .font(.caption).foregroundStyle(EditorialTheme.muted)
        } else if !isRope && !schedule.planSnapshot.isEmpty {
            (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 26))) {
                HomeEntryMetricView(value: String(format: "%02d", schedule.planSnapshot.count), label: "计划动作")
                HomeEntryMetricView(value: String(format: "%02d", schedule.planSnapshot.reduce(0) { $0 + $1.targetSets }), label: "计划组数")
            }
        }
        HomeArrangementEntryActionView(
            schedule: schedule,
            cardio: cardio,
            isRope: isRope,
            visualState: visualState,
            isFutureDay: isFutureDay,
            selectedLocalDay: selectedLocalDay,
            starting: starting,
            programLinks: programLinks,
            programRevisions: programRevisions,
            onRecordCardio: onRecordCardio,
            onEarlyStart: onEarlyStart,
            onStart: onStart
        )
        if schedule.status == .planned, selectedLocalDay < todayLocalDay,
           manageablePastPlanIDs.contains(schedule.id) {
            Button { onReschedulePast(schedule) } label: {
                Label("调整训练日期", systemImage: "calendar.badge.clock")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(EditorialTheme.muted)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }.accessibilityIdentifier("训练-调整过去计划日期-" + schedule.id.uuidString)
        }
    }
}

private struct HomeArrangementEntryActionView: View {
    let schedule: ScheduledWorkout
    let cardio: CardioWorkoutSummary?
    let isRope: Bool
    let visualState: HomeCompletionVisualState
    let isFutureDay: Bool
    let selectedLocalDay: String
    let starting: Bool
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let onRecordCardio: (ScheduledWorkout, Bool) -> Void
    let onEarlyStart: (ScheduledWorkout) -> Void
    let onStart: (ScheduledWorkout) -> Void

    var body: some View {
        if cardio != nil && schedule.status != .planned {
            NavigationLink { savedPlan } label: {
                EditorialCompletedAction(title: "查看安排", state: visualState)
            }
        } else if cardio != nil {
            if !isFutureDay {
                Button { onRecordCardio(schedule, false) } label: {
                    if cardio?.symbolName == "figure.outdoor.cycle" {
                        HStack { Text("骑完记录"); Spacer(); Image(systemName: "arrow.right").accessibilityHidden(true) }
                            .font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.ink)
                            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 48)
                            .background(.white, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line, lineWidth: 1))
                    } else {
                        EditorialPrimary(title: "记录有氧", icon: cardio?.symbolName ?? "figure.indoor.cycle")
                    }
                }.accessibilityIdentifier("训练-记录有氧-" + schedule.id.uuidString)
            } else {
                Button { onRecordCardio(schedule, true) } label: {
                    EditorialPrimary(title: "提前到今天记录", icon: cardio?.symbolName ?? "figure.indoor.cycle")
                }.accessibilityIdentifier("训练-提前记录有氧-" + schedule.id.uuidString)
            }
        } else if isRope {
            NavigationLink { TrainingDateMenuView(localDay: selectedLocalDay) } label: {
                EditorialPrimary(title: "打开菜单", icon: "list.bullet")
            }
            .accessibilityIdentifier("训练-打开跳绳菜单-" + schedule.id.uuidString)
        } else if schedule.status == .planned && isFutureDay {
            Button { onEarlyStart(schedule) } label: { EditorialPrimary(title: "提前到今天开练", icon: "play.fill") }
                .disabled(starting)
                .accessibilityIdentifier("训练-提前开始-" + schedule.id.uuidString)
        } else if schedule.status == .planned {
            Button { onStart(schedule) } label: { EditorialPrimary(title: "开始力量训练", icon: "play.fill") }
                .disabled(starting)
                .accessibilityIdentifier("训练-开始-" + schedule.id.uuidString)
        } else {
            NavigationLink { savedPlan } label: {
                EditorialCompletedAction(title: "查看安排", state: visualState)
            }
        }
    }

    private var savedPlan: SavedSchedulePlanView {
        SavedSchedulePlanView(
            schedule: schedule,
            draft: TrainingPlanPresentation.cardioDraft(
                scheduleID: schedule.id,
                links: programLinks,
                revisions: programRevisions
            )
        )
    }
}

private struct HomeSessionEntryContentView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let session: WorkoutSession
    let linked: ScheduledWorkout?
    let progress: [UUID: TrainingWorkSetProgress]
    let loadedDaySessionExercises: [SessionExercise]
    let loadedDaySetLogs: [SetLog]
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let onResumeSession: (UUID) -> Void

    var body: some View {
        let cardio = CardioWorkoutPresentation.actual(session, exercises: loadedDaySessionExercises, logs: loadedDaySetLogs)
        let ownExercises = loadedDaySessionExercises.filter { $0.sessionID == session.id }
        let isActive = session.status == .inProgress
        let setCount = progress[session.id]
        let isPartial = !isActive && cardio == nil && (setCount.map { $0.total > 0 && $0.completed < $0.total } ?? false)
        let visualState: HomeCompletionVisualState = isActive ? .active : (isPartial ? .partial : .completed)
        let sportSymbol = cardio?.symbolName
            ?? linked.map { TrainingWorkoutPresentation.upcoming($0).symbolName }
            ?? TrainingWorkoutPresentation.upcoming(session.templateName).symbolName
        HomeEntryHeaderView(
            category: cardio == nil ? "力量训练" : (cardio?.symbolName == "figure.outdoor.cycle" ? "户外骑行" : "有氧运动"),
            title: cardio?.title ?? TrainingWorkoutPresentation.title(session.templateName),
            symbol: sportSymbol,
            state: visualState
        )
        HomeEntryStatusView(
            text: isActive ? "进行中" : (isPartial ? "已记录" : "已完成"),
            symbol: isActive ? "play.circle" : (isPartial ? "circle.lefthalf.filled" : "checkmark.circle.fill"),
            state: visualState,
            schedule: linked,
            programLinks: programLinks,
            programRevisions: programRevisions
        )
        if let cardio {
            Text(cardio.label).font(.caption).foregroundStyle(EditorialTheme.muted)
        } else if isActive {
            (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 26))) {
                HomeEntryMetricView(value: String(format: "%02d", ownExercises.count), label: "计划动作")
                HomeEntryMetricView(value: String(format: "%02d", progress[session.id]?.total ?? 0), label: "计划组数")
            }
        } else if let count = setCount {
            HomeEntryCompletionMetricView(count: count, state: visualState)
        }
        if isActive {
            Button { onResumeSession(session.id) } label: {
                EditorialPrimary(title: cardio == nil ? "继续力量训练" : "继续训练", icon: "play.fill")
            }.accessibilityIdentifier("训练-继续-" + session.id.uuidString)
        } else {
            NavigationLink { HomeActualDestinationView(record: .session(session), isCardioSession: cardio != nil) } label: {
                EditorialCompletedAction(title: "查看记录", state: visualState)
            }.accessibilityIdentifier("训练-查看记录-" + session.id.uuidString)
        }
    }
}

private struct HomeWatchRideCardView: View {
    let entry: HomeAppleWatchCycling.Entry
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let onSelect: () -> Void

    var body: some View {
        let isCompleted = entry.candidates.isEmpty
        let visualState: HomeCompletionVisualState = isCompleted ? .completed : .pending
        VStack(alignment: .leading, spacing: 12) {
            HomeEntryHeaderView(category: "Apple Watch", title: entry.ride.title, symbol: entry.ride.symbolName, state: visualState)
            if isCompleted {
                HomeEntryStatusView(
                    text: "已完成",
                    symbol: "checkmark.circle.fill",
                    state: .completed,
                    schedule: entry.linked?.schedule,
                    programLinks: programLinks,
                    programRevisions: programRevisions
                )
            } else {
                Text("待确认是否为同一趟").font(.caption.weight(.medium)).foregroundStyle(EditorialTheme.muted)
            }
            AppleWatchCyclingFields(ride: entry.ride)
            Button(action: onSelect) {
                if isCompleted {
                    EditorialCompletedAction(title: "查看骑行记录", state: .completed)
                } else {
                    EditorialPrimary(title: "核对手填记录", icon: "arrow.triangle.merge")
                }
            }.accessibilityIdentifier("训练-查看 Apple Watch 骑行-" + entry.id.uuidString)
        }
        .padding(20).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("训练-Apple Watch 骑行-" + entry.id.uuidString)
    }
}

private struct HomeWatchRideDestinationView: View {
    @Environment(AppleWatchCyclingSync.self) private var cycling
    let rideID: UUID
    let localDay: String
    let schedules: [ScheduledWorkout]
    let sessions: [WorkoutSession]
    let rope: [JumpRopeEntry]
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    let selectionTimeZone: TimeZone
    @Binding var watchRideError: String?
    let scopedSessionDetails: (String, [TrainingScheduleMonthContent.Entry]) -> (exercises: [SessionExercise], logs: [SetLog])
    let onUpdateWatchRideChoice: (AppleWatchRide, HomeAppleWatchCycling.ManualRecord?) -> Void

    var body: some View {
        let retired = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        let local = TrainingLocalDayEntries(localDay: localDay, schedules: schedules, sessions: sessions,
            jumpRopeEntries: rope, excludedScheduleIDs: retired, timeZone: selectionTimeZone)
        let details = scopedSessionDetails(localDay, local.entries)
        let watch = HomeAppleWatchCycling(rides: cycling.rides, choices: cycling.choices,
            localDay: localDay, entries: local.entries, localExercises: details.exercises, logs: details.logs)
        if let entry = watch.entries.first(where: { $0.id == rideID }) {
            HomeWatchRideDetailsView(
                entry: entry,
                detailsExercises: details.exercises,
                detailsLogs: details.logs,
                programLinks: programLinks,
                programRevisions: programRevisions,
                watchRideError: $watchRideError,
                onUpdateWatchRideChoice: onUpdateWatchRideChoice
            )
        } else {
            ContentUnavailableView("未找到这条骑行记录", systemImage: "bicycle")
                .navigationTitle("骑行记录").navigationBarTitleDisplayMode(.inline)
                .editorialPage().toolbar(.visible, for: .navigationBar)
        }
    }
}

private struct HomeWatchRideDetailsView: View {
    let entry: HomeAppleWatchCycling.Entry
    let detailsExercises: [SessionExercise]
    let detailsLogs: [SetLog]
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]
    @Binding var watchRideError: String?
    let onUpdateWatchRideChoice: (AppleWatchRide, HomeAppleWatchCycling.ManualRecord?) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SprintContextHeader(
                    eyebrow: "Apple Watch",
                    eyebrowIcon: "applewatch",
                    title: entry.ride.title,
                    trailingSymbol: entry.ride.symbolName
                )
                AppleWatchCyclingFields(ride: entry.ride, detailed: true).softCardSurface()
                if let linked = entry.linked {
                    let isCardio = CardioWorkoutPresentation.actual(linked.session, exercises: detailsExercises, logs: detailsLogs) != nil
                    VStack(spacing: 0) {
                        NavigationLink { HomeActualDestinationView(record: .session(linked.session), isCardioSession: isCardio) } label: {
                            EditorialRow(title: "查看原手填记录", subtitle: linked.summary.label, icon: "pencil")
                        }.accessibilityIdentifier("骑行-查看原手填记录")
                        if let schedule = linked.schedule {
                            HomeEntryPlanLinkView(schedule: schedule, programLinks: programLinks, programRevisions: programRevisions)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .borderedCardSurface(padding: 16)
                } else if !entry.candidates.isEmpty {
                    Text("这是已经手填的骑行吗？")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(entry.candidates) { candidate in
                        let isCardio = CardioWorkoutPresentation.actual(candidate.session, exercises: detailsExercises, logs: detailsLogs) != nil
                        VStack(alignment: .leading, spacing: 10) {
                            NavigationLink { HomeActualDestinationView(record: .session(candidate.session), isCardioSession: isCardio) } label: {
                                EditorialRow(title: candidate.session.templateName, subtitle: candidate.summary.label, icon: "pencil")
                            }
                            Button("关联这条手填记录") {
                                onUpdateWatchRideChoice(entry.ride, candidate)
                            }
                            .buttonStyle(SprintPrimaryButtonStyle())
                            .accessibilityIdentifier("骑行-关联手填记录-" + candidate.id.uuidString)
                        }.borderedCardSurface()
                    }
                    Button("作为另一趟") { onUpdateWatchRideChoice(entry.ride, nil) }
                        .buttonStyle(SprintOutlineButtonStyle())
                        .accessibilityIdentifier("骑行-作为另一趟")
                }
            }.padding(.horizontal, AppTheme.pageMargin).padding(.vertical, 18)
        }
        .navigationTitle("骑行记录").navigationBarTitleDisplayMode(.inline)
        .editorialPage().toolbar(.visible, for: .navigationBar)
        .alert("操作未完成", isPresented: Binding(get: { watchRideError != nil }, set: { if !$0 { watchRideError = nil } })) {
            Button("知道了", role: .cancel) { watchRideError = nil }
        } message: { Text(watchRideError ?? "") }
    }
}

private struct HomeUpcomingTimelineView: View {
    let items: [ScheduledWorkout]
    let selectedDate: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("接下来").font(.headline).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    NavigationLink { ScheduleView(initialScheduleID: item.id).legacyTrainingScreen() } label: {
                        HomeUpcomingRowView(item: item, selectedDate: selectedDate)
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
}

private struct HomeUpcomingRowView: View {
    let item: ScheduledWorkout
    let selectedDate: Date

    var body: some View {
        let display = TrainingWorkoutPresentation.upcoming(item)
        let date = TrainingScheduleDate.displayDate(item)
        let sameMonth = Calendar.current.isDate(date, equalTo: selectedDate, toGranularity: .month)
        let month = Calendar.current.component(.month, from: date)
        let day = Calendar.current.component(.day, from: date)
        let detail = display.detail ?? (item.planSnapshot.isEmpty ? nil
            : ["dumbbell", "figure.strengthtraining.functional"].contains(display.symbolName) ? "力量训练" : "有氧训练")
        HStack(spacing: 12) {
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
}

private struct HomeBreakoutCardView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    let category: String
    let status: String
    var statusIcon: String = "clock"
    var value: String = ""
    var exerciseCount: Int? = nil
    var setCount: Int? = nil
    var cardio: CardioWorkoutSummary? = nil
    var actualMetric: HomeActualMetric? = nil
    var presentation: TrainingWorkoutPresentation.Upcoming? = nil
    var completionState: HomeCompletionVisualState = .pending
    var completionFraction: Double? = nil
    var planSchedule: ScheduledWorkout? = nil
    var actualRecord: HomeActualRecord? = nil
    var actualIsCardio: Bool = false
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]

    var body: some View {
        let resolvedPresentation = presentation ?? TrainingWorkoutPresentation.upcoming(title)
        let displayTitle = cardio?.title ?? resolvedPresentation.title
        let emblemSymbol = cardio?.symbolName ?? presentation?.symbolName ?? resolvedPresentation.symbolName
        let upper = HomeBreakoutUpperContentView(
            title: displayTitle.isEmpty ? title : displayTitle,
            subtitle: cardio == nil ? resolvedPresentation.detail : nil,
            category: category,
            status: status,
            statusIcon: statusIcon,
            value: value,
            exerciseCount: exerciseCount,
            setCount: setCount,
            cardio: cardio,
            actualMetric: actualMetric,
            emblemSymbol: emblemSymbol,
            completionState: completionState,
            completionFraction: completionFraction
        )
        VStack(alignment: .leading, spacing: 0) {
            if let actualRecord {
                NavigationLink { HomeActualDestinationView(record: actualRecord, isCardioSession: actualIsCardio) } label: {
                    upper
                }
            } else {
                upper
            }
            if let planSchedule {
                EditorialTheme.line
                    .frame(height: 0.5)
                    .padding(.horizontal, 20)
                NavigationLink {
                    SavedSchedulePlanView(
                        schedule: planSchedule,
                        draft: TrainingPlanPresentation.cardioDraft(
                            scheduleID: planSchedule.id,
                            links: programLinks,
                            revisions: programRevisions
                        )
                    )
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "list.bullet")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(EditorialTheme.ink)
                            .accessibilityHidden(true)
                        Text("查看计划")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(EditorialTheme.ink)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(EditorialTheme.muted)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("训练-查看计划")
            }
        }
        .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if !dynamicTypeSize.isAccessibilitySize {
                SprintTrainingEmblem(
                    symbol: emblemSymbol,
                    state: completionState,
                    size: 118,
                    elevatedShadow: true
                )
                .offset(x: 4, y: -22)
                .allowsHitTesting(false)
            }
        }
        .padding(.top, dynamicTypeSize.isAccessibilitySize ? 2 : 22)
    }
}

private struct HomeBreakoutUpperContentView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var ropeCountSize = 48
    let title: String
    let subtitle: String?
    let category: String
    let status: String
    let statusIcon: String
    let value: String
    let exerciseCount: Int?
    let setCount: Int?
    let cardio: CardioWorkoutSummary?
    let actualMetric: HomeActualMetric?
    let emblemSymbol: String
    let completionState: HomeCompletionVisualState
    let completionFraction: Double?

    var body: some View {
        let hasCount = value.contains("/")
        VStack(alignment: .leading, spacing: 14) {
            if dynamicTypeSize.isAccessibilitySize {
                HStack {
                    HomeStatusPillView(status: status, category: category, statusIcon: statusIcon, completionState: completionState)
                    Spacer(minLength: 8)
                    HomeWorkoutBadge(symbol: emblemSymbol, state: completionState, size: 52)
                }
            } else {
                HomeStatusPillView(status: status, category: category, statusIcon: statusIcon, completionState: completionState)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 32, weight: .bold))
                    .tracking(-0.8)
                    .foregroundStyle(EditorialTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("训练-训练标题")
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(EditorialTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("训练-训练副标题")
                }
            }

            if case let .ropeCount(count)? = actualMetric {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(count.map(String.init) ?? "—")
                            .font(.system(size: ropeCountSize, weight: .bold))
                            .tracking(-1.6)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .foregroundStyle(EditorialTheme.ink)
                        if count != nil {
                            Text("次").font(.subheadline.weight(.semibold)).foregroundStyle(EditorialTheme.muted)
                        }
                    }
                    if count == nil {
                        Text("次数未记录").font(.caption).foregroundStyle(EditorialTheme.muted)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(count.map { "\($0) 次" } ?? "次数未记录")
                .accessibilityIdentifier("训练-跳绳指标")
            } else if let cardio {
                (dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 18))) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(cardio.durationValue)
                            .font(.system(size: 56, weight: .bold))
                            .tracking(-2.0)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(EditorialTheme.ink)
                        Text(cardio.durationUnit)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(EditorialTheme.muted)
                    }
                    if let level = cardio.level {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("Level").font(.caption.weight(.medium)).foregroundStyle(EditorialTheme.muted)
                            Text(TrainingFormatters.weight(level))
                                .font(.title2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(EditorialTheme.ink)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(cardio.label)
                .accessibilityIdentifier("训练-有氧指标")
            } else if hasCount {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(value)
                            .font(.system(size: 36, weight: .bold))
                            .tracking(-1.0)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(EditorialTheme.ink)
                        Text(completionState == .partial ? "组已记录" : "组已完成")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(EditorialTheme.muted)
                        if let completionFraction, completionState.isFinished {
                            Text("\(Int((min(1, max(0, completionFraction)) * 100).rounded()))%")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(completionState.accentColor)
                        }
                    }
                    if let completionFraction, completionState.isFinished {
                        HomeCompletionProgressBar(fraction: completionFraction, color: completionState.accentColor)
                            .frame(maxWidth: 190)
                    }
                }
            } else if exerciseCount != nil || setCount != nil {
                HStack(alignment: .firstTextBaseline, spacing: 20) {
                    if let exerciseCount { HomeHeroMetricView(value: exerciseCount, unit: "动作") }
                    if let setCount { HomeHeroMetricView(value: setCount, unit: "组") }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: dynamicTypeSize.isAccessibilitySize ? 0 : 178, alignment: .leading)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .padding(.leading, 20)
        .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? 20 : 138)
        .contentShape(Rectangle())
    }
}

private struct HomeStatusPillView: View {
    let status: String
    let category: String
    let statusIcon: String
    let completionState: HomeCompletionVisualState

    var body: some View {
        if completionState.isFinished {
            HStack(spacing: 5) {
                Image(systemName: statusIcon).accessibilityHidden(true)
                Text(status).accessibilityIdentifier("训练-当天状态")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(completionState.pillForeground)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(completionState.pillBackground, in: Capsule())
        } else {
            HStack(spacing: 6) {
                Text(status)
                    .foregroundStyle(EditorialTheme.ink)
                    .accessibilityIdentifier("训练-当天状态")
                Rectangle()
                    .fill(EditorialTheme.line)
                    .frame(width: 0.75, height: 11)
                    .accessibilityHidden(true)
                Text(category)
                    .foregroundStyle(EditorialTheme.muted)
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(EditorialTheme.paper, in: Capsule())
        }
    }
}

private struct HomeHeroMetricView: View {
    let value: Int
    let unit: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(String(format: "%02d", value))
                .font(.system(size: 38, weight: .bold))
                .tracking(-1.2)
                .monospacedDigit()
                .foregroundStyle(EditorialTheme.ink)
            Text(unit)
                .font(.caption.weight(.semibold))
                .foregroundStyle(EditorialTheme.muted)
        }
    }
}

private struct HomeEmptyCardView: View {
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Text("暂无安排")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(EditorialTheme.muted)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(EditorialTheme.paper, in: Capsule())
                    .accessibilityIdentifier("训练-当天状态")
                VStack(alignment: .leading, spacing: 4) {
                    Text("准备开练")
                        .font(.system(size: 30, weight: .bold))
                        .tracking(-0.7)
                        .foregroundStyle(EditorialTheme.ink)
                        .accessibilityIdentifier("训练-训练标题")
                    Text("今天没有已排课次，可随时安排或休息恢复")
                        .font(.footnote)
                        .foregroundStyle(EditorialTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "calendar")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(EditorialTheme.ink)
                .frame(width: 56, height: 56)
                .background(EditorialTheme.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

private struct HomeActualCardView: View {
    let summary: TrainingDaySummary
    let effectiveSchedules: [ScheduledWorkout]
    let progress: [UUID: TrainingWorkSetProgress]
    let selectedLocalDay: String
    let timeZone: TimeZone
    let loadedDaySessionExercises: [SessionExercise]
    let loadedDaySetLogs: [SetLog]
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]

    var body: some View {
        let records = HomeActualRecord.all(in: summary)
        VStack(alignment: .leading, spacing: 14) {
            if let first = records.first {
                HomeActualRecordRowView(
                    record: first,
                    featured: true,
                    summary: summary,
                    effectiveSchedules: effectiveSchedules,
                    progress: progress,
                    selectedLocalDay: selectedLocalDay,
                    timeZone: timeZone,
                    loadedDaySessionExercises: loadedDaySessionExercises,
                    loadedDaySetLogs: loadedDaySetLogs,
                    programLinks: programLinks,
                    programRevisions: programRevisions
                )
            }
            ForEach(records.dropFirst()) { record in
                HomeActualRecordRowView(
                    record: record,
                    featured: false,
                    summary: summary,
                    effectiveSchedules: effectiveSchedules,
                    progress: progress,
                    selectedLocalDay: selectedLocalDay,
                    timeZone: timeZone,
                    loadedDaySessionExercises: loadedDaySessionExercises,
                    loadedDaySetLogs: loadedDaySetLogs,
                    programLinks: programLinks,
                    programRevisions: programRevisions
                )
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("训练-当天实际")
    }
}

private struct HomeActualRecordRowView: View {
    let record: HomeActualRecord
    let featured: Bool
    let summary: TrainingDaySummary
    let effectiveSchedules: [ScheduledWorkout]
    let progress: [UUID: TrainingWorkSetProgress]
    let selectedLocalDay: String
    let timeZone: TimeZone
    let loadedDaySessionExercises: [SessionExercise]
    let loadedDaySetLogs: [SetLog]
    let programLinks: [ProgramWorkoutLink]
    let programRevisions: [TrainingProgramRevision]

    var body: some View {
        if featured {
            let linkedSchedule = effectiveSchedules.first(where: {
                $0.id == record.scheduledWorkoutID
                    && TrainingScheduleDate.localDay($0, timeZone: timeZone) == selectedLocalDay
            })
            switch record {
            case .session(let session):
                let count = progress[session.id]
                let cardio = CardioWorkoutPresentation.actual(session, exercises: loadedDaySessionExercises, logs: loadedDaySetLogs)
                let linked = effectiveSchedules.first(where: { $0.id == session.scheduledWorkoutID })
                let presentation = linked.map { TrainingWorkoutPresentation.upcoming($0) }
                    ?? TrainingWorkoutPresentation.upcoming(session.templateName)
                let isPartial = cardio == nil && summary.feedback.isPartial
                let visualState: HomeCompletionVisualState = isPartial ? .partial : .completed
                let category = cardio == nil ? "力量训练" : (cardio?.symbolName == "figure.outdoor.cycle" ? "户外骑行" : "有氧运动")
                HomeBreakoutCardView(
                    title: session.templateName,
                    category: category,
                    status: isPartial ? summary.feedback.label : "已完成",
                    statusIcon: isPartial ? "circle.lefthalf.filled" : "checkmark.circle.fill",
                    value: cardio == nil ? "\(count?.completed ?? 0) / \(count?.total ?? 0)" : "",
                    cardio: cardio,
                    presentation: presentation,
                    completionState: visualState,
                    completionFraction: cardio == nil ? count?.completionFraction : nil,
                    planSchedule: linkedSchedule,
                    actualRecord: record,
                    actualIsCardio: cardio != nil,
                    programLinks: programLinks,
                    programRevisions: programRevisions
                )
                NavigationLink { HomeActualDestinationView(record: record, isCardioSession: cardio != nil) } label: {
                    EditorialCompletedAction(title: "查看记录", state: visualState)
                }
                .accessibilityIdentifier(record.detailIdentifier)
            case .rope(let entry):
                HomeBreakoutCardView(
                    title: "跳绳",
                    category: "跳绳",
                    status: "已完成",
                    statusIcon: "checkmark.circle.fill",
                    actualMetric: .ropeCount(entry.count),
                    completionState: .completed,
                    planSchedule: linkedSchedule,
                    actualRecord: record,
                    actualIsCardio: false,
                    programLinks: programLinks,
                    programRevisions: programRevisions
                )
                NavigationLink { HomeActualDestinationView(record: record, isCardioSession: false) } label: {
                    EditorialCompletedAction(title: "查看记录", state: .completed)
                }
                .accessibilityIdentifier(record.detailIdentifier)
            }
        } else {
            let isCardio: Bool = {
                if case let .session(session) = record {
                    return CardioWorkoutPresentation.actual(session, exercises: loadedDaySessionExercises, logs: loadedDaySetLogs) != nil
                }
                return false
            }()
            NavigationLink { HomeActualDestinationView(record: record, isCardioSession: isCardio) } label: {
                switch record {
                case .session(let session):
                    EditorialRow(title: session.templateName, subtitle: "已完成", icon: "checkmark.circle.fill")
                case .rope(let entry):
                    EditorialRow(title: "跳绳 · \(entry.count.map { "\($0)次" } ?? "次数未记录")", subtitle: "已完成", icon: "figure.jumprope")
                }
            }.accessibilityIdentifier(record.detailIdentifier)
        }
    }
}

struct EditorialNutritionHomeView: View {
    var body: some View { MealRecordingHomeView() }
}

struct EditorialProgressHomeView: View {
    var isSelected: Bool = true
    @State private var hasActivated = false

    var body: some View {
        Group {
            if hasActivated || isSelected {
                EditorialProgressQueryHost(isActive: isSelected)
            } else {
                Color.clear
                    .editorialPage()
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
        .onChange(of: isSelected, initial: true) { _, selected in
            if selected { hasActivated = true }
        }
    }
}

private struct EditorialProgressQueryHost: View {
    let isActive: Bool
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var snapshots: [SessionExercise]
    @Query private var sets: [SetLog]
    @Query private var schedules: [ScheduledWorkout]
    @Query private var rope: [JumpRopeEntry]
    @Query(sort: \BodyMeasurement.date) private var measurements: [BodyMeasurement]
    @Query private var exercises: [Exercise]
    @State private var cachedProgress: ProgressProjection?

    private var refreshSignature: Int {
        var hasher = Hasher()
        hasher.combine(sessions.count)
        for session in sessions {
            hasher.combine(session.id)
            hasher.combine(session.statusRaw)
            hasher.combine(session.startedAt)
            hasher.combine(session.completedAt)
            hasher.combine(session.trainingLocalDay)
        }
        hasher.combine(snapshots.count)
        for snapshot in snapshots {
            hasher.combine(snapshot.id)
            hasher.combine(snapshot.exerciseID)
            hasher.combine(snapshot.equipmentSnapshot)
        }
        hasher.combine(sets.count)
        for log in sets {
            hasher.combine(log.id)
            hasher.combine(log.isCompleted)
            hasher.combine(log.isWarmup)
            hasher.combine(log.actualWeight)
            hasher.combine(log.actualReps)
            hasher.combine(log.reductionOrder)
            hasher.combine(log.actualWeightSideRaw)
            hasher.combine(log.actualRepsSideRaw)
        }
        hasher.combine(schedules.count)
        for schedule in schedules {
            hasher.combine(schedule.id)
            hasher.combine(schedule.statusRaw)
            hasher.combine(schedule.plannedLocalDay)
        }
        hasher.combine(rope.count)
        for entry in rope {
            hasher.combine(entry.id)
            hasher.combine(entry.count)
            hasher.combine(entry.activeDurationSeconds)
            hasher.combine(entry.elapsedDurationSeconds)
        }
        hasher.combine(measurements.count)
        for measurement in measurements {
            hasher.combine(measurement.id)
            hasher.combine(measurement.date)
            hasher.combine(measurement.weightKg)
            hasher.combine(measurement.waistCm)
            hasher.combine(measurement.bodyFatPercent)
        }
        hasher.combine(exercises.count)
        for exercise in exercises {
            hasher.combine(exercise.id)
            hasher.combine(exercise.name)
            hasher.combine(exercise.retiredExerciseIDsJSON)
        }
        return hasher.finalize()
    }

    var body: some View {
        let snapshot = cachedProgress ?? computeSnapshot()
        ProgressDashboard(progress: snapshot)
            .onAppear {
                if isActive { cachedProgress = computeSnapshot() }
            }
            .onChange(of: isActive) { _, active in
                if active { cachedProgress = computeSnapshot() }
            }
            .onChange(of: refreshSignature) { _, _ in
                if isActive { cachedProgress = computeSnapshot() }
            }
    }

    private func computeSnapshot() -> ProgressProjection {
        ProgressProjection.read(
            sessions: sessions,
            snapshots: snapshots,
            sets: sets,
            schedules: schedules,
            rope: rope,
            measurements: measurements,
            exercises: exercises
        )
    }
}

struct ProfileArchiveMonthTick: Equatable, Identifiable {
    let id: Int
    let column: Int
    let label: String
}

struct ProfileArchivePresentation: Equatable {
    let splitTitle: String
    let frequencyBadge: String?
    let sinceLabel: String
    let completedSessionCount: Int
    let completedWorkingSetCount: Int
    let activeWeekCount: Int
    let heatmapWeeks: [[Int]]
    let heatmapSessionCount: Int
    let heatmapDoubleDayCount: Int
    let heatmapMonthTicks: [ProfileArchiveMonthTick]
    let latestCompletedValue: String
    let latestCompletedUnit: String
    let historySubtitle: String
    let hasCompletedHistory: Bool
    let latestWeightValue: String
    let latestWeightUnit: String
    let bodySubtitle: String
    let nextScheduleSubtitle: String
    let upcomingScheduleTrailing: String
    let catalogSubtitle: String
    let catalogTrailing: String
    let preferenceSubtitle: String
    let preferenceTrailing: String
    let appVersion: String

    @MainActor
    static func make(
        sessions: [WorkoutSession],
        sets: [SetLog],
        schedules: [ScheduledWorkout],
        rope: [JumpRopeEntry],
        measurements: [BodyMeasurement],
        exercises: [Exercise],
        templates: [WorkoutTemplate],
        preference: TrainingPreferenceRevision?,
        appVersion: String,
        asOf: Date = .now,
        calendar inputCalendar: Calendar = .current
    ) -> Self {
        var calendar = inputCalendar
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        let today = calendar.startOfDay(for: asOf)
        let todayKey = TrainingLocalDate.key(today, timeZone: calendar.timeZone)
        let currentYear = calendar.component(.year, from: today)

        let uniqueSessions = deduplicated(sessions, id: \.id)
        let uniquePlans = deduplicated(schedules, id: \.id)
        let uniqueSets = deduplicated(sets, id: \.id)
        let uniqueRope = deduplicated(rope, id: \.id)
        let uniqueMeasurements = deduplicated(measurements, id: \.id)
        let uniqueExercises = deduplicated(exercises, id: \.id)
        let uniqueTemplates = deduplicated(templates, id: \.id)

        let planByID = Dictionary(uniqueKeysWithValues: uniquePlans.map { ($0.id, $0) })

        var completedDayByID: [UUID: Date] = [:]
        var countByDayKey: [String: Int] = [:]
        var activeWeekKeys = Set<String>()
        var earliestDate: Date?
        var latestDate: Date?

        for session in uniqueSessions where session.status == .completed {
            let key = TrainingHistoryDate.localDay(
                session,
                schedule: session.scheduledWorkoutID.flatMap { planByID[$0] },
                timeZone: calendar.timeZone
            )
            let resolvedDate = calendar.startOfDay(
                for: TrainingLocalDate.date(key, timeZone: calendar.timeZone) ?? session.plannedDate
            )
            guard resolvedDate <= today else { continue }
            completedDayByID[session.id] = resolvedDate
            countByDayKey[key, default: 0] += 1
            let isoYear = calendar.component(.yearForWeekOfYear, from: resolvedDate)
            let isoWeek = calendar.component(.weekOfYear, from: resolvedDate)
            activeWeekKeys.insert("\(isoYear)-W\(isoWeek)")
            if earliestDate == nil || resolvedDate < earliestDate! { earliestDate = resolvedDate }
            if latestDate == nil || resolvedDate > latestDate! { latestDate = resolvedDate }
        }

        let workingSetCount = uniqueSets.reduce(into: 0) { total, log in
            if log.isCompleted, !log.isWarmup, completedDayByID[log.sessionID] != nil {
                total += 1
            }
        }

        let weekCount = 16
        let currentWeekMonday = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let startMonday = calendar.date(byAdding: .day, value: -(weekCount - 1) * 7, to: currentWeekMonday) ?? today

        var heatmapWeeks: [[Int]] = []
        heatmapWeeks.reserveCapacity(weekCount)
        var heatmapTotal = 0
        var doubleDays = 0

        for col in 0..<weekCount {
            var weekValues: [Int] = []
            weekValues.reserveCapacity(7)
            for row in 0..<7 {
                let offset = col * 7 + row
                let cellDate = calendar.date(byAdding: .day, value: offset, to: startMonday) ?? startMonday
                if cellDate > today {
                    weekValues.append(0)
                } else {
                    let key = TrainingLocalDate.key(cellDate, timeZone: calendar.timeZone)
                    let value = countByDayKey[key, default: 0]
                    weekValues.append(value)
                    heatmapTotal += value
                    if value >= 2 { doubleDays += 1 }
                }
            }
            heatmapWeeks.append(weekValues)
        }

        let monthTicks = buildMonthTicks(startMonday: startMonday, weekCount: weekCount, calendar: calendar)

        let sinceLabel: String
        if let earliestDate {
            let y = calendar.component(.year, from: earliestDate)
            let m = calendar.component(.month, from: earliestDate)
            sinceLabel = "\(y)年\(m)月至今"
        } else {
            sinceLabel = "尚未开练"
        }

        let latestCompletedValue: String
        let latestCompletedUnit: String
        if let latestDate {
            let y = calendar.component(.year, from: latestDate)
            let m = calendar.component(.month, from: latestDate)
            let d = calendar.component(.day, from: latestDate)
            latestCompletedValue = y == currentYear ? "\(m)/\(d)" : "\(y)/\(m)/\(d)"
            latestCompletedUnit = "最近"
        } else {
            latestCompletedValue = "暂无"
            latestCompletedUnit = ""
        }

        let ropeCount = uniqueRope.count
        let historySubtitle: String
        if ropeCount > 0 {
            historySubtitle = "含 \(ropeCount) 次跳绳记录"
        } else if !completedDayByID.isEmpty {
            historySubtitle = "共 \(completedDayByID.count) 场记录"
        } else {
            historySubtitle = "尚无训练记录"
        }

        let measurementCount = uniqueMeasurements.count
        let latestWeight = uniqueMeasurements
            .filter { $0.weightKg != nil }
            .max { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date < rhs.date }
                return lhs.updatedAt < rhs.updatedAt
            }

        let latestWeightValue: String
        let latestWeightUnit: String
        let bodySubtitle: String
        if let latestWeight, let kg = latestWeight.weightKg {
            let y = calendar.component(.year, from: latestWeight.date)
            let m = calendar.component(.month, from: latestWeight.date)
            let d = calendar.component(.day, from: latestWeight.date)
            latestWeightValue = TrainingFormatters.weight(kg)
            latestWeightUnit = "kg"
            bodySubtitle = "\(y)/\(m)/\(d) · \(measurementCount) 条"
        } else {
            latestWeightValue = "暂无"
            latestWeightUnit = ""
            bodySubtitle = measurementCount > 0 ? "共 \(measurementCount) 条记录" : "尚无测量记录"
        }

        let superseded = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: uniquePlans)
        let upcomingPlans = uniquePlans
            .compactMap { plan -> (dayKey: String, plan: ScheduledWorkout)? in
                guard plan.status == .planned, !superseded.contains(plan.id) else { return nil }
                let dayKey = TrainingScheduleDate.localDay(plan, timeZone: calendar.timeZone)
                guard dayKey >= todayKey else { return nil }
                return (dayKey, plan)
            }
            .sorted { lhs, rhs in
                if lhs.dayKey != rhs.dayKey { return lhs.dayKey < rhs.dayKey }
                if lhs.plan.plannedDate != rhs.plan.plannedDate { return lhs.plan.plannedDate < rhs.plan.plannedDate }
                return lhs.plan.createdAt < rhs.plan.createdAt
            }

        let nextScheduleSubtitle: String
        let upcomingScheduleTrailing: String
        if let first = upcomingPlans.first {
            let title = TrainingWorkoutPresentation.title(first.plan.templateName)
            let dateDate = TrainingLocalDate.date(first.dayKey, timeZone: calendar.timeZone) ?? first.plan.plannedDate
            let m = calendar.component(.month, from: dateDate)
            let d = calendar.component(.day, from: dateDate)
            let prefix = first.dayKey == todayKey ? "今日" : "下次"
            nextScheduleSubtitle = "\(prefix) \(m)/\(d) · \(title)"
            upcomingScheduleTrailing = "\(upcomingPlans.count) 场待练"
        } else {
            nextScheduleSubtitle = "暂无待练安排"
            upcomingScheduleTrailing = "查看"
        }

        let activeExerciseCount = uniqueExercises.filter { !$0.isArchived }.count
        let templateCount = uniqueTemplates.count

        let snapshot = preference?.snapshot
        let splitTitle = snapshot?.splitStyle.title ?? "尚待确认"
        let frequencyBadge: String?
        let preferenceSubtitle: String
        let preferenceTrailing: String
        if let preference, let snapshot {
            let cardioTotal = snapshot.totalCardioSessionsPerWeek
                ?? (snapshot.jumpRopeSessionsPerWeek + snapshot.zone2SessionsPerWeek)
            if cardioTotal > 0 {
                frequencyBadge = "\(snapshot.strengthDaysPerWeek) 力量 · \(cardioTotal) 有氧 / 周"
            } else {
                frequencyBadge = "\(snapshot.strengthDaysPerWeek) 力量 / 周"
            }
            preferenceSubtitle = "\(preference.revisionCode) · \(snapshot.sessionMinutesLower)–\(snapshot.sessionMinutesUpper) 分钟"
            preferenceTrailing = "\(snapshot.constraints.count) 条规则"
        } else {
            frequencyBadge = nil
            preferenceSubtitle = "查看当前编排偏好"
            preferenceTrailing = "查看"
        }

        return Self(
            splitTitle: splitTitle,
            frequencyBadge: frequencyBadge,
            sinceLabel: sinceLabel,
            completedSessionCount: completedDayByID.count,
            completedWorkingSetCount: workingSetCount,
            activeWeekCount: activeWeekKeys.count,
            heatmapWeeks: heatmapWeeks,
            heatmapSessionCount: heatmapTotal,
            heatmapDoubleDayCount: doubleDays,
            heatmapMonthTicks: monthTicks,
            latestCompletedValue: latestCompletedValue,
            latestCompletedUnit: latestCompletedUnit,
            historySubtitle: historySubtitle,
            hasCompletedHistory: !completedDayByID.isEmpty,
            latestWeightValue: latestWeightValue,
            latestWeightUnit: latestWeightUnit,
            bodySubtitle: bodySubtitle,
            nextScheduleSubtitle: nextScheduleSubtitle,
            upcomingScheduleTrailing: upcomingScheduleTrailing,
            catalogSubtitle: "\(templateCount) 个模板 · 个人动作库",
            catalogTrailing: "\(activeExerciseCount) 动作",
            preferenceSubtitle: preferenceSubtitle,
            preferenceTrailing: preferenceTrailing,
            appVersion: appVersion
        )
    }

    private static func deduplicated<T>(_ items: [T], id: (T) -> UUID) -> [T] {
        var seen = Set<UUID>()
        seen.reserveCapacity(items.count)
        return items.filter { seen.insert(id($0)).inserted }
    }

    private static func buildMonthTicks(
        startMonday: Date,
        weekCount: Int,
        calendar: Calendar
    ) -> [ProfileArchiveMonthTick] {
        var ticks: [ProfileArchiveMonthTick] = []
        let firstMonth = calendar.component(.month, from: startMonday)
        ticks.append(ProfileArchiveMonthTick(id: 0, column: 0, label: "\(firstMonth)月"))
        var lastMonth = firstMonth

        for col in 0..<weekCount {
            let weekStart = calendar.date(byAdding: .day, value: col * 7, to: startMonday) ?? startMonday
            for dayOffset in 0..<7 {
                let d = calendar.date(byAdding: .day, value: dayOffset, to: weekStart) ?? weekStart
                let m = calendar.component(.month, from: d)
                if m != lastMonth {
                    if let prev = ticks.last, col - prev.column <= 1 {
                        ticks[ticks.count - 1] = ProfileArchiveMonthTick(id: col, column: col, label: "\(m)月")
                    } else {
                        ticks.append(ProfileArchiveMonthTick(id: col, column: col, label: "\(m)月"))
                    }
                    lastMonth = m
                }
            }
        }
        return ticks
    }
}

struct EditorialProfileHomeView: View {
    @Query(sort: \TrainingPreferenceRevision.effectiveAt, order: .reverse) private var preferences: [TrainingPreferenceRevision]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var sets: [SetLog]
    @Query private var schedules: [ScheduledWorkout]
    @Query private var rope: [JumpRopeEntry]
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]
    @Query private var exercises: [Exercise]
    @Query private var templates: [WorkoutTemplate]

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.5.0"
    }

    var body: some View {
        let model = ProfileArchivePresentation.make(
            sessions: sessions,
            sets: sets,
            schedules: schedules,
            rope: rope,
            measurements: measurements,
            exercises: exercises,
            templates: templates,
            preference: TrainingPreferenceService.effective(preferences),
            appVersion: appVersion
        )
        ProfileArchiveContentView(model: model)
    }
}

private struct ProfileArchiveContentView: View {
    let model: ProfileArchivePresentation

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ProfileArchiveHeader(sinceLabel: model.sinceLabel)
                ProfileArchiveHeroCard(model: model)
                ProfileArchiveFeaturedPair(model: model)
                ProfileArchiveNavCard(model: model)
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.top, 10)
            .padding(.bottom, 20)
        }
        .editorialPage()
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct ProfileArchiveHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let sinceLabel: String

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    titleText
                    sinceText
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    titleText
                    Spacer(minLength: 8)
                    sinceText
                }
            }
        }
        .padding(.bottom, 2)
    }

    private var titleText: some View {
        Text("训练档案")
            .font(AppTheme.Typography.heroMetric)
            .tracking(-0.6)
            .foregroundStyle(AppTheme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private var sinceText: some View {
        Text(sinceLabel)
            .font(AppTheme.Typography.subheadline)
            .foregroundStyle(AppTheme.secondaryText)
            .monospacedDigit()
    }
}

private struct ProfileArchiveHeroCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let model: ProfileArchivePresentation

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            topRow
            ProfileArchiveStatsRail(
                sessions: model.completedSessionCount,
                sets: model.completedWorkingSetCount,
                weeks: model.activeWeekCount
            )
            ProfileArchiveHeatmapCard(
                weeks: model.heatmapWeeks,
                totalSessions: model.heatmapSessionCount,
                doubleDayCount: model.heatmapDoubleDayCount,
                monthTicks: model.heatmapMonthTicks
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.heroCardCornerRadius, style: .continuous))
    }

    @ViewBuilder
    private var topRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                identityRow
                if let badge = model.frequencyBadge {
                    frequencyPill(badge)
                }
            }
        } else {
            HStack(alignment: .center, spacing: 8) {
                identityRow
                Spacer(minLength: 6)
                if let badge = model.frequencyBadge {
                    frequencyPill(badge)
                }
            }
        }
    }

    private var identityRow: some View {
        HStack(spacing: 8) {
            ProfileArchiveKineticGlyph()
            Text(model.splitTitle)
                .font(AppTheme.Typography.sectionTitle.weight(.bold))
                .foregroundStyle(AppTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    private func frequencyPill(_ text: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(AppTheme.completedGreen)
                .frame(width: 6, height: 6)
            Text(text)
                .font(AppTheme.Typography.caption)
                .foregroundStyle(AppTheme.secondaryText)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(AppTheme.background, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

private struct ProfileArchiveKineticGlyph: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            RoundedRectangle(cornerRadius: 1.4, style: .continuous)
                .fill(AppTheme.skippedAccent)
                .frame(width: 4, height: 6)
            RoundedRectangle(cornerRadius: 1.4, style: .continuous)
                .fill(AppTheme.completedGreen.opacity(0.58))
                .frame(width: 4, height: 10)
            RoundedRectangle(cornerRadius: 1.4, style: .continuous)
                .fill(AppTheme.completedGreen)
                .frame(width: 4, height: 14)
        }
        .frame(width: 18, height: 15, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

private struct ProfileArchiveStatsRail: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let sessions: Int
    let sets: Int
    let weeks: Int

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                ProfileArchiveStatCell(value: sessions.formatted(.number), unit: "场", label: "已完成训练")
                Divider().overlay(AppTheme.line)
                ProfileArchiveStatCell(value: sets.formatted(.number), unit: "组", label: "有效工作组")
                Divider().overlay(AppTheme.line)
                ProfileArchiveStatCell(value: weeks.formatted(.number), unit: "周", label: "活跃训练周")
            }
        } else {
            HStack(spacing: 0) {
                ProfileArchiveStatCell(value: sessions.formatted(.number), unit: "场", label: "已完成训练")
                    .frame(maxWidth: .infinity, alignment: .leading)
                railDivider
                ProfileArchiveStatCell(value: sets.formatted(.number), unit: "组", label: "有效工作组")
                    .padding(.leading, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                railDivider
                ProfileArchiveStatCell(value: weeks.formatted(.number), unit: "周", label: "活跃训练周")
                    .padding(.leading, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var railDivider: some View {
        Rectangle()
            .fill(AppTheme.line)
            .frame(width: 0.5, height: 34)
    }
}

private struct ProfileArchiveStatCell: View {
    let value: String
    let unit: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(AppTheme.Typography.metric(.title2, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(AppTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(unit)
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            Text(label)
                .font(AppTheme.Typography.caption)
                .foregroundStyle(AppTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ProfileArchiveHeatmapCard: View {
    let weeks: [[Int]]
    let totalSessions: Int
    let doubleDayCount: Int
    let monthTicks: [ProfileArchiveMonthTick]

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            headerRow
            HStack(alignment: .center, spacing: 6) {
                weekdayAxis
                ProfileArchiveHeatmapGrid(weeks: weeks)
                    .frame(height: 104)
            }
            monthAxis
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(AppTheme.background, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
        .sprintChart()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("近 16 周训练节律热力图，已完成 \(totalSessions) 场，双场 \(doubleDayCount) 天")
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                Text("近 16 周节律 ·")
                    .foregroundStyle(AppTheme.secondaryText)
                Text("\(totalSessions) 场已完成")
                    .foregroundStyle(totalSessions > 0 ? AppTheme.completedGreen : AppTheme.secondaryText)
                    .fontWeight(.semibold)
            }
            .font(AppTheme.Typography.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            Spacer(minLength: 4)
            ProfileArchiveHeatmapLegend()
        }
    }

    private var weekdayAxis: some View {
        VStack {
            Text("一")
            Spacer(minLength: 0)
            Text("四")
            Spacer(minLength: 0)
            Text("日")
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(AppTheme.secondaryText)
        .frame(width: 12, height: 102)
    }

    private var monthAxis: some View {
        HStack {
            ForEach(monthTicks) { tick in
                if tick.id != monthTicks.first?.id {
                    Spacer(minLength: 0)
                }
                Text(tick.label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppTheme.secondaryText)
                    .monospacedDigit()
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 2)
    }
}

private struct ProfileArchiveHeatmapLegend: View {
    var body: some View {
        HStack(spacing: 7) {
            legendItem(color: AppTheme.elevatedSurface, title: "休")
            legendItem(color: AppTheme.completedGreen.opacity(0.78), title: "1 场")
            legendItem(color: AppTheme.accent, title: "双场")
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(AppTheme.secondaryText)
    }

    private func legendItem(color: Color, title: String) -> some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                .fill(color)
                .frame(width: 8, height: 8)
            Text(title)
        }
    }
}

private struct ProfileArchiveHeatmapGrid: View {
    let weeks: [[Int]]

    var body: some View {
        Canvas { context, size in
            let cols = max(weeks.count, 1)
            let rows = 7
            let rowGap: CGFloat = 3.5
            let maxCellFromHeight = (size.height - rowGap * CGFloat(rows - 1)) / CGFloat(rows)
            let minColGap: CGFloat = 3.0
            let maxCellFromWidth = (size.width - minColGap * CGFloat(cols - 1)) / CGFloat(cols)
            let cell = max(4, min(maxCellFromHeight, maxCellFromWidth))
            let colGap = cols > 1 ? (size.width - cell * CGFloat(cols)) / CGFloat(cols - 1) : 0
            let totalHeight = cell * CGFloat(rows) + rowGap * CGFloat(rows - 1)
            let originY = (size.height - totalHeight) * 0.5
            let radius = min(3.4, cell * 0.28)

            let restColor = AppTheme.elevatedSurface
            let singleColor = AppTheme.completedGreen.opacity(0.78)
            let doubleColor = AppTheme.accent

            for col in 0..<weeks.count {
                let week = weeks[col]
                let x = CGFloat(col) * (cell + colGap)
                for row in 0..<min(rows, week.count) {
                    let count = week[row]
                    let y = originY + CGFloat(row) * (cell + rowGap)
                    let rect = CGRect(x: x, y: y, width: cell, height: cell)
                    let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
                    let fill: Color = count >= 2 ? doubleColor : (count == 1 ? singleColor : restColor)
                    context.fill(path, with: .color(fill))
                }
            }
        }
    }
}

private struct ProfileArchiveFeaturedPair: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let model: ProfileArchivePresentation

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                historyLink
                bodyLink
            }
        } else {
            HStack(spacing: 10) {
                historyLink
                bodyLink
            }
        }
    }

    private var historyLink: some View {
        NavigationLink {
            HistoryView().legacyTrainingScreen()
        } label: {
            ProfileArchiveFeaturedTile(
                title: "训练历史",
                value: model.latestCompletedValue,
                unit: model.latestCompletedUnit,
                subtitle: model.historySubtitle,
                showCompletedCheck: model.hasCompletedHistory
            )
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityLabel("训练历史")
        .accessibilityValue("\(model.latestCompletedValue)\(model.latestCompletedUnit)，\(model.historySubtitle)")
    }

    private var bodyLink: some View {
        NavigationLink {
            BodyMeasurementsView().legacyTrainingScreen()
        } label: {
            ProfileArchiveFeaturedTile(
                title: "身体记录",
                value: model.latestWeightValue,
                unit: model.latestWeightUnit,
                subtitle: model.bodySubtitle,
                showCompletedCheck: false
            )
        }
        .buttonStyle(PeakTactileCardButtonStyle())
        .accessibilityLabel("身体记录")
        .accessibilityValue("\(model.latestWeightValue)\(model.latestWeightUnit)，\(model.bodySubtitle)")
    }
}

private struct ProfileArchiveFeaturedTile: View {
    let title: String
    let value: String
    let unit: String
    let subtitle: String
    let showCompletedCheck: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(AppTheme.Typography.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(AppTheme.Typography.metric(.title3, weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(AppTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if !unit.isEmpty {
                    Text(unit)
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }
            HStack(spacing: 4) {
                if showCompletedCheck {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppTheme.completedGreen)
                        .accessibilityHidden(true)
                }
                Text(subtitle)
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous))
    }
}

private struct ProfileArchiveNavCard: View {
    let model: ProfileArchivePresentation

    var body: some View {
        VStack(spacing: 0) {
            NavigationLink {
                ScheduleView().legacyTrainingScreen()
            } label: {
                ProfileArchiveNavRow(
                    icon: "calendar",
                    title: "训练日程",
                    subtitle: model.nextScheduleSubtitle,
                    trailing: model.upcomingScheduleTrailing
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("训练日程")
            .accessibilityValue("\(model.upcomingScheduleTrailing)，\(model.nextScheduleSubtitle)")

            rowDivider

            NavigationLink {
                PlanView().legacyTrainingScreen()
            } label: {
                ProfileArchiveNavRow(
                    icon: "dumbbell",
                    title: "模板与动作",
                    subtitle: model.catalogSubtitle,
                    trailing: model.catalogTrailing
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("模板与动作")
            .accessibilityValue("\(model.catalogTrailing)，\(model.catalogSubtitle)")

            rowDivider

            NavigationLink {
                TrainingCoachPreferencesView().editorialPage()
            } label: {
                ProfileArchiveNavRow(
                    icon: "slider.horizontal.3",
                    title: "偏好与编排",
                    subtitle: model.preferenceSubtitle,
                    trailing: model.preferenceTrailing
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("偏好与编排")
            .accessibilityValue("\(model.preferenceTrailing)，\(model.preferenceSubtitle)")

            rowDivider

            NavigationLink {
                AppSettingsView().legacyTrainingScreen()
            } label: {
                ProfileArchiveNavRow(
                    icon: "gearshape",
                    title: "设置",
                    subtitle: "备份恢复 · Apple 健康 · 导入",
                    trailing: model.appVersion
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("打开设置")
            .accessibilityLabel("设置")
            .accessibilityValue("版本 \(model.appVersion)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous))
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(AppTheme.line)
            .frame(height: 0.5)
    }
}

private struct ProfileArchiveNavRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let icon: String
    let title: String
    let subtitle: String
    let trailing: String

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(AppTheme.secondaryText)
                .frame(width: 22, alignment: .center)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppTheme.Typography.body.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                Text(subtitle)
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                if dynamicTypeSize.isAccessibilitySize {
                    Text(trailing)
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 5) {
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(trailing)
                        .font(AppTheme.Typography.subheadline.weight(.medium))
                        .foregroundStyle(AppTheme.secondaryText)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 12)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

struct TrainingCoachPreferencesView: View {
    @Query(sort: \TrainingPreferenceRevision.effectiveAt, order: .reverse) private var preferences: [TrainingPreferenceRevision]
    @State private var selectedTopic: TrainingPreferenceTopic?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let current = TrainingPreferenceService.effective(preferences), let snapshot = current.snapshot {
                    VStack(alignment: .leading, spacing: 18) {
                        PreferenceEditorialHeader(revision: current, snapshot: snapshot)
                        PreferenceKPIRail(snapshot: snapshot)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("训练偏好-摘要")

                    PreferenceTopicFilterStrip(
                        constraints: snapshot.constraints,
                        selectedTopic: $selectedTopic
                    )

                    PreferenceRulesList(
                        constraints: snapshot.constraints,
                        selectedTopic: selectedTopic
                    )
                } else {
                    Text("暂无生效训练偏好")
                        .font(AppTheme.Typography.bodyRegular)
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardSurface(padding: 18, cornerRadius: AppTheme.standardCardCornerRadius)
                }

                PreferenceMethodologyCard()
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .navigationTitle("训练偏好")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sprintPage()
    }
}

private struct PreferenceEditorialHeader: View {
    let revision: TrainingPreferenceRevision
    let snapshot: TrainingPreferenceSnapshot

    private var dateLabel: String {
        let cal = Calendar.current
        let y = cal.component(.year, from: revision.effectiveAt)
        let m = cal.component(.month, from: revision.effectiveAt)
        let d = cal.component(.day, from: revision.effectiveAt)
        return "\(y)/\(m)/\(d)"
    }

    private var subtitleLine: String {
        var parts: [String] = []
        let timeText = snapshot.preferredTrainingTime.trimmingCharacters(in: .whitespacesAndNewlines)
        if !timeText.isEmpty {
            parts.append(timeText.hasSuffix("训练") ? timeText : "\(timeText)训练")
        }
        let locations = snapshot.preferredLocations.joined(separator: "、")
        if !locations.isEmpty { parts.append(locations) }
        if snapshot.totalCardioSessionsPerWeek != nil {
            parts.append("有氧模式可调整")
        } else {
            parts.append("跳绳 \(snapshot.jumpRopeSessionsPerWeek) 次 · Zone 2 \(snapshot.zone2SessionsPerWeek) 次")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Circle()
                    .fill(AppTheme.completedGreen)
                    .frame(width: 6, height: 6)
                Text("当前生效")
                    .foregroundStyle(AppTheme.completedGreen)
                    .fontWeight(.semibold)
                Text("\(revision.revisionCode) · \(dateLabel)")
                    .foregroundStyle(AppTheme.secondaryText)
                    .monospacedDigit()
            }
            .font(AppTheme.Typography.caption)
            .fixedSize(horizontal: false, vertical: true)

            Text(snapshot.splitStyle.title)
                .font(AppTheme.Typography.heroMetric)
                .tracking(-0.6)
                .foregroundStyle(AppTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text(subtitleLine)
                .font(AppTheme.Typography.subheadline)
                .foregroundStyle(AppTheme.secondaryText)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PreferenceKPIRail: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let snapshot: TrainingPreferenceSnapshot

    private var cardioCount: Int {
        snapshot.totalCardioSessionsPerWeek
            ?? (snapshot.jumpRopeSessionsPerWeek + snapshot.zone2SessionsPerWeek)
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(AppTheme.line).frame(height: 0.5)
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        kpiItem(value: "\(snapshot.strengthDaysPerWeek)", unit: "次", label: "力量 / 周")
                        kpiItem(value: "\(cardioCount)", unit: "次", label: "有氧 / 周")
                        kpiItem(value: "\(snapshot.sessionMinutesLower)–\(snapshot.sessionMinutesUpper)", unit: "", label: "分钟 / 次")
                    }
                } else {
                    HStack(spacing: 0) {
                        kpiItem(value: "\(snapshot.strengthDaysPerWeek)", unit: "次", label: "力量 / 周")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Rectangle().fill(AppTheme.line).frame(width: 0.5, height: 38)
                        kpiItem(value: "\(cardioCount)", unit: "次", label: "有氧 / 周")
                            .padding(.leading, 16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Rectangle().fill(AppTheme.line).frame(width: 0.5, height: 38)
                        kpiItem(value: "\(snapshot.sessionMinutesLower)–\(snapshot.sessionMinutesUpper)", unit: "", label: "分钟 / 次")
                            .padding(.leading, 16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.vertical, 16)
            Rectangle().fill(AppTheme.line).frame(height: 0.5)
        }
    }

    private func kpiItem(value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(AppTheme.Typography.metric(.title2, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(AppTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if !unit.isEmpty {
                    Text(unit)
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }
            Text(label)
                .font(AppTheme.Typography.caption)
                .foregroundStyle(AppTheme.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PreferenceTopicFilterStrip: View {
    let constraints: [String]
    @Binding var selectedTopic: TrainingPreferenceTopic?

    private var topicCounts: [(topic: TrainingPreferenceTopic, count: Int)] {
        TrainingPreferenceTopic.orderedTopicCounts(for: constraints)
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                SprintFilterChip(
                    title: "全部 \(constraints.count)",
                    isSelected: selectedTopic == nil,
                    minHeight: 38
                ) {
                    selectedTopic = nil
                }
                .accessibilityIdentifier("训练偏好-完整规则")

                ForEach(topicCounts, id: \.topic) { item in
                    SprintFilterChip(
                        title: "\(item.topic.shortTitle) \(item.count)",
                        isSelected: selectedTopic == item.topic,
                        minHeight: 38
                    ) {
                        selectedTopic = item.topic
                    }
                    .accessibilityIdentifier("训练偏好-主题-\(item.topic.rawValue)")
                }
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -AppTheme.pageMargin)
    }
}

private struct PreferenceRulesList: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let constraints: [String]
    let selectedTopic: TrainingPreferenceTopic?

    private var visibleIndices: [Int] {
        guard let selectedTopic else { return Array(constraints.indices) }
        return constraints.indices.filter { TrainingPreferenceTopic.classify(constraints[$0]) == selectedTopic }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(visibleIndices.enumerated()), id: \.element) { offset, originalIndex in
                if offset > 0 {
                    Rectangle()
                        .fill(AppTheme.breathingDivider)
                        .frame(height: 0.5)
                        .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : 38)
                }
                PreferenceRuleRow(
                    number: offset + 1,
                    text: constraints[originalIndex]
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PreferenceRuleRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let number: Int
    let text: String

    private var numberBadge: some View {
        Text(String(format: "%02d", number))
            .font(AppTheme.Typography.caption.weight(.bold))
            .foregroundStyle(AppTheme.secondaryText)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityHidden(true)
    }

    private var ruleBody: some View {
        Text(text)
            .font(AppTheme.Typography.bodyRegular)
            .foregroundStyle(AppTheme.ink)
            .lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                numberBadge
                ruleBody
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                numberBadge
                    .frame(minWidth: 28, alignment: .leading)
                    .padding(.top, 2)
                ruleBody
            }
        }
    }
}

private struct PreferenceMethodologyCard: View {
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text("编排方法与说明")
                        .font(AppTheme.Typography.body.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(minHeight: 28)

            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    Text("结合近期重量、次数、RIR 与恢复状态制定工作组，技术与特殊动作单独校准。")
                    Text("计划调整需确认后生效，热身组不计入工作量。")
                }
                .font(AppTheme.Typography.subheadline)
                .foregroundStyle(AppTheme.secondaryText)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous))
    }
}

enum TrainingPreferenceTopic: String, CaseIterable, Identifiable {
    case schedule = "编排与频率"
    case strength = "容量与负重"
    case cardio = "有氧与体能"
    case recovery = "恢复与健康"
    case other = "其他规则"

    var id: Self { self }

    var shortTitle: String {
        switch self {
        case .schedule: return "编排"
        case .strength: return "容量"
        case .cardio: return "有氧"
        case .recovery: return "恢复"
        case .other: return "其他"
        }
    }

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

    static func orderedTopicCounts(for constraints: [String]) -> [(topic: Self, count: Int)] {
        let counts = allCases.enumerated().compactMap { index, topic -> (order: Int, topic: Self, count: Int)? in
            let count = constraints.filter { classify($0) == topic }.count
            return count > 0 ? (index, topic, count) : nil
        }
        return counts
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.order < rhs.order
            }
            .map { ($0.topic, $0.count) }
    }
}

private struct HomePullScheduleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Query(sort: \ScheduledWorkout.plannedDate) private var schedules: [ScheduledWorkout]
    @Query private var sessions: [WorkoutSession]
    @Query private var jumpRopeEntries: [JumpRopeEntry]
    @Query private var programLinks: [ProgramWorkoutLink]
    @Query private var programRevisions: [TrainingProgramRevision]

    let targetDate: Date
    let targetLocalDay: String
    let todayLocalDay: String
    let timeZone: TimeZone
    let hasSwappableTargetPlan: Bool
    let onRequestSwap: () -> Void
    let onPulled: (ScheduledWorkout, ScheduleManagementUndo) -> Void

    @State private var selectedCandidate: HomePullScheduleCandidate?
    @State private var errorMessage: String?

    private var isTargetingToday: Bool { targetLocalDay == todayLocalDay }
    private var zhLocale: Locale { Locale(identifier: "zh_CN") }

    private var model: HomeScheduleAdjustmentCandidates {
        HomeScheduleAdjustmentCandidates(
            targetLocalDay: targetLocalDay,
            todayLocalDay: todayLocalDay,
            schedules: schedules,
            sessions: sessions,
            jumpRopeEntries: jumpRopeEntries,
            links: programLinks,
            revisions: programRevisions,
            timeZone: timeZone
        )
    }

    var body: some View {
        let result = model
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    targetHeader
                    if result.candidates.isEmpty {
                        emptyStateCard
                    } else {
                        VStack(spacing: 10) {
                            ForEach(result.candidates) { candidate in
                                candidateRow(candidate)
                            }
                        }
                        if hasSwappableTargetPlan, result.candidates.contains(where: { !$0.canPullDirectly }) {
                            Button {
                                onRequestSwap()
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "arrow.left.arrow.right")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(EditorialTheme.ink)
                                        .accessibilityHidden(true)
                                    Text("与当天计划互换日期")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(EditorialTheme.ink)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(EditorialTheme.muted)
                                        .accessibilityHidden(true)
                                }
                                .padding(.horizontal, 16)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("调入日程-切换互换")
                        }
                    }
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 16)
            }
            .sprintPage()
            .navigationTitle(isTargetingToday ? "调到今天" : "调到这天")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .navigationDestination(item: $selectedCandidate) { candidate in
                confirmationView(for: candidate)
            }
            .alert("无法调入", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "未知错误")
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var targetHeader: some View {
        let dayLabel = targetDate.formatted(.dateTime.month().day().weekday(.abbreviated).locale(zhLocale))
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(isTargetingToday ? "调入目标 · 今天" : "调入目标")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(EditorialTheme.muted)
                Text(dayLabel)
                    .font(.title3.bold())
                    .tracking(-0.3)
                    .foregroundStyle(EditorialTheme.ink)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.down.left")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(EditorialTheme.ink)
                .frame(width: 36, height: 36)
                .background(EditorialTheme.lime, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
        }
        .padding(16)
        .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var emptyStateCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isTargetingToday ? "后续暂无可调入的安排" : "其他日期暂无可调入的安排")
                .font(.headline.bold())
                .foregroundStyle(EditorialTheme.ink)
            Text("仅未开始的待练安排支持调入；已完成或进行中的训练不受影响。")
                .font(.subheadline)
                .foregroundStyle(EditorialTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityIdentifier("调入日程-空状态")
    }

    private func candidateRow(_ candidate: HomePullScheduleCandidate) -> some View {
        let dateText = candidate.date.formatted(.dateTime.month().day().weekday(.abbreviated).locale(zhLocale))
        let content = HStack(alignment: .center, spacing: 12) {
            SprintIconBadge(systemName: candidate.symbolName, size: 42, tone: candidate.canPullDirectly ? .lime : .surface)
            VStack(alignment: .leading, spacing: 4) {
                Text(dateText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(EditorialTheme.muted)
                Text(candidate.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(candidate.canPullDirectly ? EditorialTheme.ink : EditorialTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let conflict = candidate.conflictReason {
                    Text(conflict)
                        .font(.caption)
                        .foregroundStyle(EditorialTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let subtitle = candidate.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(EditorialTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if candidate.canPullDirectly {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(EditorialTheme.muted)
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .opacity(candidate.canPullDirectly ? 1 : 0.65)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

        return Group {
            if candidate.canPullDirectly {
                Button {
                    selectedCandidate = candidate
                } label: {
                    content
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("调入日程-候选-" + candidate.scheduleID.uuidString)
            } else {
                content
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("调入日程-冲突-" + candidate.scheduleID.uuidString)
            }
        }
    }

    private func confirmationView(for candidate: HomePullScheduleCandidate) -> some View {
        let fromText = candidate.date.formatted(.dateTime.month().day().weekday(.abbreviated).locale(zhLocale))
        let toText = targetDate.formatted(.dateTime.month().day().weekday(.abbreviated).locale(zhLocale))
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        SprintIconBadge(systemName: candidate.symbolName, size: 42, tone: .lime)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(candidate.title)
                                .font(.headline.bold())
                                .foregroundStyle(EditorialTheme.ink)
                            if let subtitle = candidate.subtitle, !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.caption)
                                    .foregroundStyle(EditorialTheme.muted)
                            }
                        }
                    }
                    EditorialTheme.line.frame(height: 0.5)
                    layout {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("原日期").font(.caption).foregroundStyle(EditorialTheme.muted)
                            Text(fromText).font(.subheadline.weight(.semibold)).foregroundStyle(EditorialTheme.ink)
                        }
                        Image(systemName: stacked ? "arrow.down" : "arrow.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(EditorialTheme.muted)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isTargetingToday ? "调入今天" : "调入日期").font(.caption).foregroundStyle(EditorialTheme.muted)
                            Text(toText).font(.subheadline.weight(.semibold)).foregroundStyle(EditorialTheme.ink)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("调入日程-预览")

                Button(isTargetingToday ? "确认调到今天" : "确认调到这天") {
                    commitPull(candidate)
                }
                .buttonStyle(SprintPrimaryButtonStyle())
                .accessibilityIdentifier("调入日程-确认")
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.vertical, 16)
        }
        .sprintPage()
        .navigationTitle(isTargetingToday ? "确认调到今天" : "确认调入")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func commitPull(_ candidate: HomePullScheduleCandidate) {
        guard let schedule = schedules.first(where: { $0.id == candidate.scheduleID }) else {
            errorMessage = "该训练安排已更新，请返回重新选择。"
            selectedCandidate = nil
            return
        }
        do {
            guard TrainingLocalDate.key(targetDate, timeZone: timeZone) >= TrainingLocalDate.key(.now, timeZone: timeZone) else {
                errorMessage = "请选择今天或之后的日期。"
                return
            }
            try ScheduleService.validateManagedReschedule(schedule, to: targetDate, timeZone: timeZone, in: context)
            let undo = try ScheduleService.rescheduleManaged(schedule, to: targetDate, timeZone: timeZone, in: context)
            onPulled(schedule, undo)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
