import SwiftUI
import SwiftData
import UIKit
import os.signpost
import Observation

enum AppTheme {
    static let pageMargin: CGFloat = 20
    static let trainingPageMargin: CGFloat = 16
    static let trainingSetSpacing: CGFloat = 10
    static let minimumTouchTarget: CGFloat = 44
    static let sectionSpacing: CGFloat = 24
    static let heroCardCornerRadius: CGFloat = 24
    static let standardCardCornerRadius: CGFloat = 20
    static let cardCornerRadius: CGFloat = 16
    static let primaryButtonCornerRadius: CGFloat = 16
    static let secondaryButtonCornerRadius: CGFloat = 14
    static let chipCornerRadius: CGFloat = 10
    static let pageTitle = Typography.pageTitle
    static let metricValue = Typography.heroMetric

    static let ink = Color(red: 0.067, green: 0.082, blue: 0.094)
    static let accent = Color(red: 0.773, green: 0.957, blue: 0.259)
    static let accentSoft = Color(red: 0.918, green: 0.937, blue: 0.953)
    static let background = Color.white
    static let surface = Color(red: 0.957, green: 0.965, blue: 0.973)
    static let elevatedSurface = Color(red: 0.918, green: 0.937, blue: 0.953)
    static let streakRibbon = Color(red: 0.937, green: 0.949, blue: 0.961)
    static let breathingDivider = Color(red: 0.933, green: 0.945, blue: 0.957)
    static let line = Color(red: 0.886, green: 0.906, blue: 0.925)
    static let secondaryText = Color(red: 0.369, green: 0.400, blue: 0.439)
    static let eyebrowText = Color(red: 0.333, green: 0.365, blue: 0.400)
    static let mutedLabel = Color(red: 0.420, green: 0.455, blue: 0.502)
    static let subtleMark = Color(red: 0.541, green: 0.576, blue: 0.620)
    static let plannedDot = Color(red: 0.608, green: 0.647, blue: 0.698)
    static let skippedAccent = Color(red: 0.796, green: 0.824, blue: 0.851)
    static let outOfMonthText = Color(red: 0.831, green: 0.855, blue: 0.878)
    static let grabberPill = Color(red: 0.863, green: 0.886, blue: 0.910)
    static let carbonStageHighlight = Color(red: 0.122, green: 0.149, blue: 0.173)
    static let carbonStageSubtle = Color(red: 0.149, green: 0.173, blue: 0.200)
    static let carbonStageJoint = Color(red: 0.133, green: 0.153, blue: 0.176)
    static let carbonStageGradient = RadialGradient(
        colors: [carbonStageHighlight, ink],
        center: UnitPoint(x: 0.95, y: 0.0),
        startRadius: 12,
        endRadius: 340
    )
    static let tabBar = background
    static let posterBackground = surface
    static let posterWarmWhite = ink
    static let orange = Color(red: 0.851, green: 0.365, blue: 0.086)
    static let completedGreen = Color(red: 0.051, green: 0.478, blue: 0.322)
    static let danger = Color(red: 0.863, green: 0.149, blue: 0.149)
    static let dangerSoft = Color(red: 0.863, green: 0.149, blue: 0.149).opacity(0.09)

    /// 6-level upright tabular typography scale (SF Pro / PingFang SC).
    /// All levels stay strictly upright (`design: .default`, non-italic) with a 12pt floor.
    /// The only registered kinetic italic exception is the `TR-01` training home hero.
    enum Typography {
        /// L1: Hero metrics & key totals (28pt Bold, upright, tabular).
        static let heroMetric = Font.system(.title, design: .default).weight(.bold).monospacedDigit()
        /// L2: Context & page titles (22pt Bold, upright).
        static let pageTitle = Font.system(.title2, design: .default).weight(.bold)
        /// L3: Section & card headings (17pt Semibold, upright).
        static let sectionTitle = Font.system(.headline, design: .default).weight(.semibold)
        /// L4: List titles & button labels (15pt Semibold, upright).
        static let body = Font.system(.subheadline, design: .default).weight(.semibold)
        /// L4 Regular: Body paragraphs & text inputs (15pt Regular, upright).
        static let bodyRegular = Font.system(.subheadline, design: .default)
        /// L5: Subtitles, filter chips & secondary labels (13pt Medium, upright).
        static let subheadline = Font.system(.footnote, design: .default).weight(.medium)
        /// L6: Metadata, units & calendar subtitles (12pt Medium, upright, tabular).
        static let caption = Font.system(.caption, design: .default).weight(.medium).monospacedDigit()

        static func metric(_ style: Font.TextStyle = .title3, weight: Font.Weight = .bold) -> Font {
            Font.system(style, design: .default).weight(weight).monospacedDigit()
        }
    }
}

struct CardSurface: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = AppTheme.cardCornerRadius

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct BorderedCardSurface: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = AppTheme.cardCornerRadius
    var fill: Color = AppTheme.surface

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct FloatingGlassSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    let cornerRadius: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency || contrast == .increased {
            content
                .background(AppTheme.background, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(AppTheme.secondaryText.opacity(contrast == .increased ? 0.7 : 0.15), lineWidth: 1)
                }
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            content.background(.thinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

extension View {
    func cardSurface(padding: CGFloat = 16, cornerRadius: CGFloat = AppTheme.cardCornerRadius) -> some View {
        modifier(CardSurface(padding: padding, cornerRadius: cornerRadius))
    }

    func borderedCardSurface(padding: CGFloat = 16, cornerRadius: CGFloat = AppTheme.cardCornerRadius) -> some View {
        modifier(CardSurface(padding: padding, cornerRadius: cornerRadius))
    }

    func softCardSurface(padding: CGFloat = 16, cornerRadius: CGFloat = AppTheme.cardCornerRadius) -> some View {
        modifier(CardSurface(padding: padding, cornerRadius: cornerRadius))
    }

    func screenBackground() -> some View {
        sprintPage()
    }

    func homeScreenBackground() -> some View {
        sprintPage()
    }

    func floatingGlassSurface(cornerRadius: CGFloat) -> some View {
        modifier(FloatingGlassSurface(cornerRadius: cornerRadius))
    }
}

private struct SprintPageModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .tint(AppTheme.ink)
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
            .toolbarBackground(AppTheme.background, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .environment(\.colorScheme, .light)
            .preferredColorScheme(.light)
    }
}

extension View {
    func sprintPage() -> some View { modifier(SprintPageModifier()) }

    /// Chart ticks stay compact while the surrounding values and record lists
    /// continue to honor the full accessibility text size.
    func sprintChart() -> some View { dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
}

struct SprintIcon: View {
    let systemName: String
    var size: CGFloat = 48
    var prominent = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.52, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(AppTheme.ink)
            .frame(width: size, height: size)
            .background(prominent ? AppTheme.accent : AppTheme.surface,
                        in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct SprintSectionHeading: View {
    let title: String
    let icon: String

    var body: some View {
        Label(title, systemImage: icon)
            .font(AppTheme.Typography.body)
            .foregroundStyle(AppTheme.ink)
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SprintPageHeader: View {
    let title: String
    let icon: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SprintIcon(systemName: icon, size: 56, prominent: true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(AppTheme.Typography.heroMetric).tracking(-0.4)
                    .accessibilityIdentifier("页标题-" + title).accessibilityAddTraits(.isHeader)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(AppTheme.Typography.bodyRegular).foregroundStyle(AppTheme.secondaryText)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
    }
}

struct SprintPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTheme.Typography.body)
            .foregroundStyle(.white)
            .padding(.horizontal, 18).padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(AppTheme.ink, in: RoundedRectangle(cornerRadius: AppTheme.primaryButtonCornerRadius, style: .continuous))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.78 : 1)
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.primaryButtonCornerRadius))
    }
}

struct SprintPrimaryLabel: View {
    let title: String
    var icon: String? = nil
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(AppTheme.Typography.body)
                    .accessibilityHidden(true)
            }
            Text(title)
        }
        .font(AppTheme.Typography.body)
        .foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.vertical, 15)
        .frame(maxWidth: .infinity, minHeight: 54)
        .background(AppTheme.ink, in: RoundedRectangle(cornerRadius: AppTheme.primaryButtonCornerRadius, style: .continuous))
        .opacity(isEnabled ? 1 : 0.4)
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.primaryButtonCornerRadius))
    }
}

struct SprintSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTheme.Typography.body)
            .foregroundStyle(AppTheme.ink)
            .padding(.horizontal, 16).padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.secondaryButtonCornerRadius, style: .continuous))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.secondaryButtonCornerRadius))
    }
}

struct SprintDestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTheme.Typography.body)
            .foregroundStyle(AppTheme.danger)
            .padding(.horizontal, 16).padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(AppTheme.dangerSoft, in: RoundedRectangle(cornerRadius: AppTheme.secondaryButtonCornerRadius, style: .continuous))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.72 : 1)
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.secondaryButtonCornerRadius))
    }
}

struct SprintOutlineButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.secondaryButtonCornerRadius, style: .continuous)
        configuration.label
            .font(AppTheme.Typography.body)
            .foregroundStyle(AppTheme.ink)
            .padding(.horizontal, 16).padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(AppTheme.surface, in: shape)
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
            .contentShape(shape)
    }
}

/// Unified borderless capsule filter chip (idle `#F4F6F8`, selected Volt Lime `#C5F442`).
struct SprintFilterChip: View {
    let title: String
    let isSelected: Bool
    var icon: String? = nil
    var fullWidth = false
    var minHeight: CGFloat = 36
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                    .lineLimit(1)
                if let icon {
                    Image(systemName: icon)
                        .font(AppTheme.Typography.caption)
                        .accessibilityHidden(true)
                }
            }
            .font(AppTheme.Typography.subheadline.weight(isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? AppTheme.ink : AppTheme.secondaryText)
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: minHeight)
            .background(isSelected ? AppTheme.accent : AppTheme.surface, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(isSelected ? "已选择" : "未选择")
    }
}

/// Unified borderless capsule search bar for SwiftUI screens.
struct SprintSearchBar: View {
    let placeholder: String
    @Binding var text: String
    var accessibilityIdentifier: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(AppTheme.Typography.bodyRegular.weight(.medium))
                .foregroundStyle(AppTheme.secondaryText)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .font(AppTheme.Typography.bodyRegular)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(AppTheme.ink)
                .accessibilityIdentifier(accessibilityIdentifier)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(AppTheme.Typography.bodyRegular)
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: AppTheme.minimumTouchTarget)
        .background(AppTheme.surface, in: Capsule())
    }
}

/// Unified borderless capsule search bar backed by `UISearchBar` for heavy catalogs.
/// Preserves native search-field accessibility (`app.searchFields`) and Chinese IME composition buffering.
struct SprintBufferedSearchBar: View {
    let placeholder: String
    @Binding var text: String
    @Binding var isEditing: Bool
    var accessibilityIdentifier: String

    var body: some View {
        BufferedUISearchBarRepresentable(
            placeholder: placeholder,
            text: $text,
            isEditing: $isEditing,
            accessibilityIdentifier: accessibilityIdentifier
        )
        .frame(minHeight: AppTheme.minimumTouchTarget)
        .padding(.horizontal, 4)
        .background(AppTheme.surface, in: Capsule())
    }
}

private struct BufferedUISearchBarRepresentable: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    @Binding var isEditing: Bool
    let accessibilityIdentifier: String

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UISearchBar {
        let bar = UISearchBar()
        bar.searchBarStyle = .minimal
        bar.backgroundImage = UIImage()
        bar.setSearchFieldBackgroundImage(UIImage(), for: .normal)
        bar.placeholder = placeholder
        bar.searchTextField.backgroundColor = .clear
        bar.searchTextField.borderStyle = .none
        bar.searchTextField.font = .preferredFont(forTextStyle: .subheadline)
        bar.searchTextField.adjustsFontForContentSizeCategory = true
        bar.searchTextField.textColor = UIColor(AppTheme.ink)
        bar.searchTextField.tintColor = UIColor(AppTheme.ink)
        bar.searchTextField.accessibilityLabel = placeholder
        bar.searchTextField.accessibilityIdentifier = accessibilityIdentifier
        bar.autocapitalizationType = .none
        bar.text = text
        bar.delegate = context.coordinator
        return bar
    }

    func updateUIView(_ bar: UISearchBar, context: Context) {
        context.coordinator.parent = self
        bar.placeholder = placeholder
        bar.searchTextField.accessibilityLabel = placeholder
        bar.searchTextField.accessibilityIdentifier = accessibilityIdentifier
        guard !bar.searchTextField.isFirstResponder, bar.searchTextField.markedTextRange == nil,
              bar.text != text else { return }
        bar.text = text
        context.coordinator.input = ExerciseSearchInputState(initialQuery: text)
    }

    static func dismantleUIView(_ bar: UISearchBar, coordinator: Coordinator) {
        coordinator.pending?.cancel()
        bar.delegate = nil
    }

    final class Coordinator: NSObject, UISearchBarDelegate {
        var parent: BufferedUISearchBarRepresentable
        var input: ExerciseSearchInputState
        var pending: DispatchWorkItem?

        init(parent: BufferedUISearchBarRepresentable) {
            self.parent = parent
            input = ExerciseSearchInputState(initialQuery: parent.text)
        }

        func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
            WorkoutInputProfiler.shared.inputReceived()
            pending?.cancel()
            let composing = searchBar.searchTextField.markedTextRange != nil
            input.receive(searchText, isComposing: composing, at: ProcessInfo.processInfo.systemUptime)
            guard !composing else { return }
            let work = DispatchWorkItem { [weak self] in self?.publish(force: false) }
            pending = work
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(300), execute: work)
        }

        func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) { parent.isEditing = true }

        func searchBarTextDidEndEditing(_ searchBar: UISearchBar) {
            pending?.cancel()
            input.receive(
                searchBar.text ?? "",
                isComposing: searchBar.searchTextField.markedTextRange != nil,
                at: ProcessInfo.processInfo.systemUptime
            )
            publish(force: true)
            parent.isEditing = false
        }

        func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
            searchBar.searchTextField.resignFirstResponder()
        }

        private func publish(force: Bool) {
            if let value = input.publishIfReady(at: ProcessInfo.processInfo.systemUptime, force: force) {
                parent.text = value
            }
        }
    }
}

struct SprintIconBadge: View {
    enum Tone {
        case lime
        case ink
        case surface
        case white
    }

    let systemName: String
    var size: CGFloat = 44
    var tone: Tone = .lime
    var iconColor: Color? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        let fill: Color = switch tone {
        case .lime: AppTheme.accent
        case .ink: AppTheme.ink
        case .surface: AppTheme.elevatedSurface
        case .white: AppTheme.background
        }
        let defaultForeground: Color = switch tone {
        case .lime: AppTheme.ink
        case .ink: AppTheme.accent
        case .surface: AppTheme.secondaryText
        case .white: AppTheme.ink
        }
        let fg: Color = iconColor ?? defaultForeground
        Image(systemName: systemName)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(fg)
            .frame(width: size, height: size)
            .background(fill, in: shape)
            .accessibilityHidden(true)
    }
}

struct SprintActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTheme.Typography.body)
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(AppTheme.ink, in: RoundedRectangle(cornerRadius: AppTheme.primaryButtonCornerRadius, style: .continuous))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.78 : 1)
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.primaryButtonCornerRadius))
    }
}

struct SprintActionButtonLabel: View {
    let title: String
    let icon: String
    var showsChevron = true

    var body: some View {
        HStack(spacing: 12) {
            SprintIconBadge(systemName: icon, size: 36, tone: .lime)
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(AppTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.trailing, 8)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct SprintActionLinkLabel: View {
    let title: String
    let icon: String
    var showsChevron = true
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        SprintActionButtonLabel(title: title, icon: icon, showsChevron: showsChevron)
            .font(AppTheme.Typography.body)
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(AppTheme.ink, in: RoundedRectangle(cornerRadius: AppTheme.primaryButtonCornerRadius, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.primaryButtonCornerRadius))
    }
}

struct SprintContextHeader: View {
    var eyebrow: String? = nil
    var eyebrowIcon: String? = nil
    let title: String
    var subtitle: String? = nil
    var trailingSymbol: String? = nil
    var trailingTone: SprintIconBadge.Tone = .lime

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                if let eyebrow, !eyebrow.isEmpty {
                    HStack(spacing: 5) {
                        if let eyebrowIcon {
                            Image(systemName: eyebrowIcon).font(AppTheme.Typography.caption).accessibilityHidden(true)
                        }
                        Text(eyebrow).font(AppTheme.Typography.caption)
                    }
                    .foregroundStyle(AppTheme.secondaryText)
                }
                Text(title)
                    .font(AppTheme.Typography.pageTitle)
                    .tracking(-0.3)
                    .foregroundStyle(AppTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(AppTheme.Typography.bodyRegular)
                        .foregroundStyle(AppTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let trailingSymbol {
                SprintIconBadge(systemName: trailingSymbol, size: 48, tone: trailingTone)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SprintFormSection<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    var soft = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title, !title.isEmpty {
                Text(title)
                    .font(AppTheme.Typography.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 0, cornerRadius: AppTheme.cardCornerRadius)
            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SprintFormDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppTheme.line)
            .frame(height: 0.5)
            .padding(.leading, 16)
            .accessibilityHidden(true)
    }
}

// MARK: - PeakEra Global 2.0 Core Components (REQ-20261206-140321)

/// 1. Editorial context header with large display title, muted secondary tag, and compact trailing tally.
struct PeakEditorialHeader: View {
    let title: String
    var subtitle: String? = nil
    var showsChevron: Bool = false
    var trailingHighlight: String? = nil
    var trailingSuffix: String? = nil
    var titleAccessibilityLabel: String? = nil
    var titleAccessibilityValue: String? = nil
    var titleIdentifier: String? = nil
    var trailingAccessibilityLabel: String? = nil
    var trailingIdentifier: String? = nil
    var onTitleTap: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            titleControl
            Spacer(minLength: 8)
            if let trailingHighlight, let trailingSuffix {
                trailingSummary(highlight: trailingHighlight, suffix: trailingSuffix)
            }
        }
    }

    @ViewBuilder
    private var titleControl: some View {
        let labelView = HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.system(size: 34, weight: .heavy))
                .tracking(-1.0)
                .foregroundStyle(AppTheme.ink)
                .monospacedDigit()
                .fixedSize()
            if let subtitle, !subtitle.isEmpty {
                HStack(spacing: 4) {
                    Text(subtitle)
                        .font(.system(size: 15, weight: .medium))
                        .monospacedDigit()
                    if showsChevron {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                }
                .foregroundStyle(AppTheme.mutedLabel)
                .fixedSize()
            }
        }
        .frame(minHeight: AppTheme.minimumTouchTarget, alignment: .leading)
        .contentShape(Rectangle())

        if let onTitleTap {
            let btn = Button(action: onTitleTap) { labelView }.buttonStyle(.plain)
            applyTitleAccessibility(to: btn)
        } else {
            applyTitleAccessibility(to: labelView)
        }
    }

    @ViewBuilder
    private func applyTitleAccessibility<V: View>(to view: V) -> some View {
        let labeled = view.accessibilityLabel(titleAccessibilityLabel ?? title)
        let valued = titleAccessibilityValue.map { labeled.accessibilityValue($0) }
        if let valued, let titleIdentifier {
            valued.accessibilityIdentifier(titleIdentifier)
        } else if let valued {
            valued
        } else if let titleIdentifier {
            labeled.accessibilityIdentifier(titleIdentifier)
        } else {
            labeled
        }
    }

    @ViewBuilder
    private func trailingSummary(highlight: String, suffix: String) -> some View {
        let content = HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(highlight)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AppTheme.ink)
            Text(suffix)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppTheme.mutedLabel)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(trailingAccessibilityLabel ?? "\(highlight) \(suffix)")

        if let trailingIdentifier {
            content.accessibilityIdentifier(trailingIdentifier)
        } else {
            content
        }
    }
}

/// 2. Unified quiet section eyebrow aligned cleanly to a fixed vertical rail.
struct PeakSectionEyebrow: View {
    let title: String
    var leadingInset: CGFloat = 0
    var topPadding: CGFloat = 0
    var bottomPadding: CGFloat = 13

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .tracking(0.1)
            .foregroundStyle(AppTheme.eyebrowText)
            .padding(.leading, leadingInset)
            .padding(.top, topPadding)
            .padding(.bottom, bottomPadding)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 3. Global 6-state trailing micro status mark strictly within PeakEra's 5-token palette.
struct PeakStatusMark: View {
    enum State: Equatable {
        case completed
        case partial(fraction: Double)
        case inProgress
        case planned
        case skipped
        case unverified
    }

    let state: State

    var body: some View {
        Group {
            switch state {
            case .completed:
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.completedGreen)
            case .partial(let fraction):
                ZStack {
                    Circle().stroke(AppTheme.line, lineWidth: 2)
                    Circle().trim(from: 0, to: min(1, max(0, fraction)))
                        .stroke(AppTheme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 18, height: 18)
            case .inProgress:
                Image(systemName: "play.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.ink)
            case .planned:
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.subtleMark)
            case .skipped:
                Image(systemName: "forward.end")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AppTheme.secondaryText)
            case .unverified:
                Image(systemName: "doc.text")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
        .frame(width: 20, height: 20)
    }
}

/// 4. Icon-free zero-border 20pt list card with a 3.5pt vertical accent bar (schedule/history/template feeds).
struct PeakAccentRowCard: View {
    enum AccentTone: Equatable {
        case completed
        case strength
        case cardio
        case skipped

        var color: Color {
            switch self {
            case .completed: return AppTheme.completedGreen
            case .strength: return AppTheme.ink
            case .cardio: return AppTheme.plannedDot
            case .skipped: return AppTheme.skippedAccent
            }
        }
    }

    let title: String
    var subtitle: String? = nil
    let accent: AccentTone
    let status: PeakStatusMark.State
    var titleSize: CGFloat = 16
    var isMutedTitle: Bool = false

    var body: some View {
        HStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(accent.color)
                .frame(width: 3.5, height: 30)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: titleSize, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(isMutedTitle ? AppTheme.secondaryText : AppTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            PeakStatusMark(state: status)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 34)
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, minHeight: 64)
        .softCardSurface(padding: 0, cornerRadius: AppTheme.standardCardCornerRadius)
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous))
    }
}

/// 5. Borderless 20pt tactile bottom action card (standardized from TR-01 dual action footer).
struct PeakTactileActionCard: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AppTheme.ink)
                .frame(width: 34, height: 34)
                .background(AppTheme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AppTheme.ink)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, minHeight: 60)
        .softCardSurface(padding: 0, cornerRadius: AppTheme.standardCardCornerRadius)
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.standardCardCornerRadius, style: .continuous))
    }
}

/// 6. Global monochrome + single-Volt calendar engine with continuous completed streak ribbons.
enum PeakCalendarDot: Equatable {
    case completed
    case planned
}

struct PeakCalendarDayItem: Identifiable, Equatable {
    let localDay: String
    let dayNumber: Int
    let isInDisplayedMonth: Bool
    let isToday: Bool
    let isSelected: Bool
    let dots: [PeakCalendarDot]

    var id: String { localDay }
    var hasActivity: Bool { !dots.isEmpty }
    var hasCompletedActivity: Bool { dots.contains(.completed) }
}

struct PeakCalendarStreakRun: Equatable {
    let startColumn: Int
    let endColumn: Int

    var length: Int { endColumn - startColumn + 1 }

    /// Computes maximal contiguous runs (>= 2 days) of completed in-month days within a single 7-day calendar row.
    static func runs(in row: [PeakCalendarDayItem]) -> [PeakCalendarStreakRun] {
        var result: [PeakCalendarStreakRun] = []
        var runStart: Int? = nil

        for (index, cell) in row.enumerated() {
            let qualifies = cell.isInDisplayedMonth && cell.hasCompletedActivity
            if qualifies {
                if runStart == nil { runStart = index }
            } else if let start = runStart {
                if index - start >= 2 {
                    result.append(PeakCalendarStreakRun(startColumn: start, endColumn: index - 1))
                }
                runStart = nil
            }
        }
        if let start = runStart, row.count - start >= 2 {
            result.append(PeakCalendarStreakRun(startColumn: start, endColumn: row.count - 1))
        }
        return result
    }
}

struct PeakCalendarStrip: View {
    let cells: [PeakCalendarDayItem]
    let isExpanded: Bool
    var gridIdentifier: String = "日程-月历"
    var toggleIdentifier: String = "日程-折叠日历"
    var dateIdentifierPrefix: String = "日程-日历日期-"
    var collapsedAccessibilityValue: String = "两周"
    var expandedAccessibilityValue: String = "整月"
    var onSelectDay: (PeakCalendarDayItem) -> Void
    var onToggleExpanded: () -> Void
    var onSetExpanded: ((Bool) -> Void)? = nil
    var onShiftMonth: ((Int) -> Void)? = nil

    private var weekRows: [[PeakCalendarDayItem]] {
        stride(from: 0, to: cells.count, by: 7).map { start in
            Array(cells[start..<min(start + 7, cells.count)])
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { label in
                    Text(label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(AppTheme.mutedLabel)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 10)
                }
            }
            .padding(.horizontal, 16)

            VStack(spacing: 8) {
                ForEach(Array(weekRows.enumerated()), id: \.offset) { _, row in
                    calendarRow(row)
                }
            }
            .padding(.horizontal, 16)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(gridIdentifier)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        if abs(dx) > abs(dy), abs(dx) > 36 {
                            onShiftMonth?(dx < 0 ? 1 : -1)
                        } else if abs(dy) > abs(dx), abs(dy) > 22 {
                            onSetExpanded?(dy > 0)
                        }
                    }
            )

            Button(action: onToggleExpanded) {
                Capsule()
                    .fill(AppTheme.grabberPill)
                    .frame(width: 34, height: 3.5)
                    .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTouchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isExpanded ? "收起为两周日历" : "展开整月日历")
            .accessibilityValue(isExpanded ? expandedAccessibilityValue : collapsedAccessibilityValue)
            .accessibilityIdentifier(toggleIdentifier)

            Rectangle()
                .fill(AppTheme.breathingDivider)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }

    private func calendarRow(_ row: [PeakCalendarDayItem]) -> some View {
        let runs = PeakCalendarStreakRun.runs(in: row)
        return HStack(spacing: 0) {
            ForEach(row) { cell in
                dayButton(cell)
            }
            if row.count < 7 {
                ForEach(0..<(7 - row.count), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity, minHeight: 40)
                }
            }
        }
        .background(alignment: .topLeading) {
            GeometryReader { geo in
                let colWidth = geo.size.width / 7.0
                ForEach(Array(runs.enumerated()), id: \.offset) { _, run in
                    let inset: CGFloat = 6
                    Capsule()
                        .fill(AppTheme.streakRibbon)
                        .frame(
                            width: max(0, CGFloat(run.length) * colWidth - inset * 2),
                            height: 28
                        )
                        .offset(x: CGFloat(run.startColumn) * colWidth + inset, y: 1)
                }
            }
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func dayButton(_ cell: PeakCalendarDayItem) -> some View {
        let button = Button {
            onSelectDay(cell)
        } label: {
            VStack(spacing: 5) {
                Text("\(cell.dayNumber)")
                    .font(.system(size: 15, weight: dayNumberWeight(for: cell)))
                    .monospacedDigit()
                    .foregroundStyle(dayNumberColor(for: cell))
                    .frame(width: 30, height: 30)
                    .background(dayNumberBackground(for: cell), in: Circle())
                HStack(spacing: 3) {
                    ForEach(Array(cell.dots.enumerated()), id: \.offset) { _, dot in
                        Circle()
                            .fill(dot == .completed ? AppTheme.ink : AppTheme.plannedDot)
                            .frame(
                                width: cell.dots.count > 1 ? 3.5 : 4,
                                height: cell.dots.count > 1 ? 3.5 : 4
                            )
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(cell.localDay)，定位当天训练")

        if cell.isInDisplayedMonth {
            button.accessibilityIdentifier(dateIdentifierPrefix + cell.localDay)
        } else {
            button
        }
    }

    private func dayNumberWeight(for cell: PeakCalendarDayItem) -> Font.Weight {
        if cell.isToday { return .bold }
        if cell.isSelected || (cell.isInDisplayedMonth && cell.hasActivity) { return .semibold }
        return .regular
    }

    private func dayNumberColor(for cell: PeakCalendarDayItem) -> Color {
        if cell.isToday { return AppTheme.ink }
        if cell.isSelected { return .white }
        if !cell.isInDisplayedMonth { return AppTheme.outOfMonthText }
        return cell.hasActivity ? AppTheme.ink : AppTheme.subtleMark
    }

    private func dayNumberBackground(for cell: PeakCalendarDayItem) -> Color {
        if cell.isToday { return AppTheme.accent }
        if cell.isSelected { return AppTheme.ink }
        return .clear
    }
}

/// Tactile damped micro-scale feedback for interactive PeakEra 2.0 cards (respects Reduce Motion).
struct PeakTactileCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shouldScale = configuration.isPressed && isEnabled && !reduceMotion
        configuration.label
            .scaleEffect(shouldScale ? 0.985 : 1.0)
            .opacity(!isEnabled ? 0.5 : (configuration.isPressed ? 0.94 : 1.0))
            .animation(
                reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.78),
                value: configuration.isPressed
            )
    }
}

/// Authoritative registry of the 7 specialized UI modules exempted from generic public components.
enum DesignSystemSpecializedRegistry {
    struct Entry: Identifiable {
        let id: String
        let title: String
        let location: String
        let reason: String
    }

    static let entries: [Entry] = [
        Entry(id: "TR-01", title: "训练首页动感英雄区", location: "EditorialHomeViews.swift", reason: "保留首屏 Kinetic 品牌氛围与周日历动感胶囊"),
        Entry(id: "TR-06", title: "日程感知调期月历", location: "ScheduleView.swift", reason: "纯白无框周行网格、单一亮绿圆选中态与互换对照卡"),
        Entry(id: "TR-10", title: "互换双列结果卡", location: "ScheduledPlanEditor.swift", reason: "两天并排互换预览与独立日期签布局"),
        Entry(id: "TR-14", title: "进行中训练组表", location: "ActiveWorkoutView.swift", reason: "健身房高频大触控完成圈、快速加减组与计时条"),
        Entry(id: "PR-01", title: "进展动能数据舞台", location: "ProgressDashboard.swift / ProgressMuscleFigure.swift", reason: "单屏至多 1 张哑光碳黑 #111518 舞台卡，承载暗房 3 阶极光亮绿肌群热力图与体重趋势曲线（REQ-20261206-202339）"),
        Entry(id: "ART", title: "动作精确图示", location: "ExerciseArtworkView.swift", reason: "按 UUID + 完整原名精确绑定离线插图资源"),
        Entry(id: "MAP", title: "300×600 解剖肌群图", location: "MuscleSelectionView.swift", reason: "矢量解剖路径同步承担渲染与点击命中判定")
    ]
}

#if DEBUG
struct DesignSystemGalleryView: View {
    @State private var demoQuery = ""
    @State private var selectedChip = "肩部"
    private let demoChips = ["全部", "胸部", "背部", "肩部", "手臂", "腿部"]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                SprintContextHeader(
                    eyebrow: "PeakEra Design System",
                    eyebrowIcon: "square.grid.2x2.fill",
                    title: "UI 组件与字体图鉴",
                    subtitle: "Carbon & Volt · 无框轻层 · 6 级直体等宽字阶",
                    trailingSymbol: "swatchpalette.fill"
                )

                colorSwatchesSection
                peakGlobalV2Section
                typographySection
                searchAndChipsSection
                buttonsSection
                cardsAndBadgesSection
                specializedRegistrySection
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .sprintPage()
        .navigationTitle("UI 组件图鉴")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .accessibilityIdentifier("UI组件图鉴页")
    }

    private var colorSwatchesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "色彩 Token", actionTitle: "Carbon & Volt")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                swatch("Ink", "#111518", AppTheme.ink, lightText: true)
                swatch("Volt", "#C5F442", AppTheme.accent, lightText: false)
                swatch("Surface", "#F4F6F8", AppTheme.surface, lightText: false)
                swatch("Secondary", "#5E6670", AppTheme.secondaryText, lightText: true)
                swatch("Completed", "#0D7A52", AppTheme.completedGreen, lightText: true)
                swatch("Danger", "#DC2626", AppTheme.danger, lightText: true)
            }
        }
    }

    private func swatch(_ name: String, _ hex: String, _ color: Color, lightText: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .font(AppTheme.Typography.subheadline.weight(.semibold))
                .foregroundStyle(lightText ? .white : AppTheme.ink)
            Text(hex)
                .font(AppTheme.Typography.caption)
                .foregroundStyle(lightText ? .white.opacity(0.78) : AppTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .bottomLeading)
        .padding(10)
        .background(color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var peakGlobalV2Section: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "全局 2.0 核心组件", actionTitle: "静奢碳黑 · 零线框")
            PeakEditorialHeader(
                title: "12月",
                subtitle: "2026",
                showsChevron: true,
                trailingHighlight: "4",
                trailingSuffix: "/ 10 练"
            )
            PeakSectionEyebrow(title: "本周 · 上肢周", bottomPadding: 0)
            PeakAccentRowCard(
                title: "上肢综合",
                subtitle: "10 动作 · 45 组",
                accent: .completed,
                status: .completed
            )
            PeakAccentRowCard(
                title: "下肢前链＋小腿＋核心",
                subtitle: "8 动作 · 32 组",
                accent: .strength,
                status: .planned
            )
            PeakAccentRowCard(
                title: "椭圆机",
                subtitle: "30 分钟",
                accent: .cardio,
                status: .partial(fraction: 0.65)
            )
            HStack(spacing: 10) {
                PeakTactileActionCard(title: "添加运动", subtitle: "力量 · 有氧 · 跳绳", systemImage: "plus")
                PeakTactileActionCard(title: "调整日程", subtitle: "改期 · 调入 · 互换", systemImage: "arrow.left.arrow.right")
            }
        }
    }

    private var typographySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "6 级直体等宽字阶", actionTitle: "最小 12pt")
            VStack(alignment: .leading, spacing: 14) {
                typeRow("L1 · Hero", "24 组 · 12,480 kg", AppTheme.Typography.heroMetric)
                SprintFormDivider()
                typeRow("L2 · Page Title", "调整训练日期", AppTheme.Typography.pageTitle)
                SprintFormDivider()
                typeRow("L3 · Section", "肩部专项 · 6 个动作", AppTheme.Typography.sectionTitle)
                SprintFormDivider()
                typeRow("L4 · Body", "固定器械侧平举 · 4 组 × 12 次", AppTheme.Typography.body)
                SprintFormDivider()
                typeRow("L5 · Subheadline", "肩中束 · 固定器械 · 休息 90 秒", AppTheme.Typography.subheadline)
                SprintFormDivider()
                typeRow("L6 · Caption", "12月03日 周四 · 上次 25 kg × 12", AppTheme.Typography.caption)
            }
            .cardSurface(padding: 16)
        }
    }

    private func typeRow(_ tag: String, _ sample: String, _ font: Font) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tag)
                .font(AppTheme.Typography.caption)
                .foregroundStyle(AppTheme.secondaryText)
            Text(sample)
                .font(font)
                .foregroundStyle(AppTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var searchAndChipsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "搜索栏与筛选胶囊", actionTitle: "无框胶囊")
            SprintSearchBar(
                placeholder: "搜索动作或肌群…",
                text: $demoQuery,
                accessibilityIdentifier: "组件图鉴-示例搜索"
            )
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(demoChips, id: \.self) { chip in
                        SprintFilterChip(title: chip, isSelected: selectedChip == chip) {
                            selectedChip = chip
                        }
                    }
                }
            }
        }
    }

    private var buttonsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "4 级无框按钮体系", actionTitle: "统一规范")
            VStack(spacing: 10) {
                Button("L1 · 主操作（确认调整日期）") {}
                    .buttonStyle(SprintPrimaryButtonStyle())
                Button {} label: {
                    SprintActionButtonLabel(title: "L1b · 引导操作（开始今日训练）", icon: "play.fill")
                }
                .buttonStyle(SprintActionButtonStyle())
                Button("L2 · 次操作（查看全部记录）") {}
                    .buttonStyle(SprintSecondaryButtonStyle())
                Button("L3 · 危险操作（删除本次安排）") {}
                    .buttonStyle(SprintDestructiveButtonStyle())
            }
        }
    }

    private var cardsAndBadgesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "无框卡片与语义徽章", actionTitle: "0 灰框线")
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    SprintIconBadge(systemName: "dumbbell.fill", size: 42, tone: .lime)
                    SprintIconBadge(systemName: "calendar", size: 42, tone: .ink)
                    SprintIconBadge(systemName: "figure.stand", size: 42, tone: .surface, iconColor: AppTheme.ink)
                    SprintIconBadge(systemName: "checkmark", size: 42, tone: .white, iconColor: AppTheme.completedGreen)
                }
                Text("中性卡片统一使用 #F4F6F8 实色软底区分层级，取消嵌套灰线边框。")
                    .font(AppTheme.Typography.subheadline)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
    }

    private var specializedRegistrySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "专门组件登记表", actionTitle: "\(DesignSystemSpecializedRegistry.entries.count) 项")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(DesignSystemSpecializedRegistry.entries.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { SprintFormDivider() }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(entry.id)
                                .font(AppTheme.Typography.caption.weight(.bold))
                                .foregroundStyle(AppTheme.ink)
                            Text(entry.title)
                                .font(AppTheme.Typography.body)
                                .foregroundStyle(AppTheme.ink)
                            Spacer(minLength: 8)
                            Text(entry.location)
                                .font(AppTheme.Typography.caption)
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        Text(entry.reason)
                            .font(AppTheme.Typography.caption)
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .cardSurface(padding: 0)
        }
    }
}
#endif

@MainActor
enum KeyboardDismissal {
    static func dismiss() {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .forEach { $0.endEditing(true) }

        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }
}

private struct DismissKeyboardOnScrollPhaseModifier: ViewModifier {
    let action: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, newPhase in
                if newPhase == .tracking || newPhase == .interacting {
                    action()
                }
            }
        } else {
            content
        }
    }
}

extension View {
    /// Uses the real scroll phase so keyboard dismissal still fires when a
    /// SwiftUI drag gesture is consumed by the scroll view itself.
    func dismissKeyboardWhenScrolling(perform action: @escaping () -> Void) -> some View {
        modifier(DismissKeyboardOnScrollPhaseModifier(action: action))
    }
}

/// A compact numeric field for workout logging. It selects the current value
/// when editing begins and never rewrites the visible text while the field owns
/// focus. That keeps rapid gym-floor entry from appending to an old value or
/// losing the cursor when SwiftData publishes an edit.
struct StableNumericTextField: UIViewRepresentable {
    private enum Kind {
        case decimal(maximumFractionDigits: Int)
        case integer
    }

    private let decimalValue: Binding<Double>?
    private let integerValue: Binding<Int>?
    private let kind: Kind
    private let placeholder: String
    private let accessibilityIdentifier: String
    private let commitDelay: TimeInterval
    private let onClear: (() -> Void)?
    private let onCommit: () -> Void
    private let showsEmptyValue: Bool

    init(
        _ placeholder: String,
        value: Binding<Double>,
        maximumFractionDigits: Int = 3,
        accessibilityIdentifier: String,
        commitDelay: TimeInterval = 0,
        showsEmptyValue: Bool = false,
        onClear: (() -> Void)? = nil,
        onCommit: @escaping () -> Void = {}
    ) {
        decimalValue = value
        integerValue = nil
        kind = .decimal(maximumFractionDigits: maximumFractionDigits)
        self.placeholder = placeholder
        self.accessibilityIdentifier = accessibilityIdentifier
        self.commitDelay = commitDelay
        self.onClear = onClear
        self.onCommit = onCommit
        self.showsEmptyValue = showsEmptyValue
    }

    init(
        _ placeholder: String,
        value: Binding<Int>,
        accessibilityIdentifier: String,
        commitDelay: TimeInterval = 0,
        onCommit: @escaping () -> Void = {}
    ) {
        decimalValue = nil
        integerValue = value
        kind = .integer
        self.placeholder = placeholder
        self.accessibilityIdentifier = accessibilityIdentifier
        self.commitDelay = commitDelay
        self.onClear = nil
        self.onCommit = onCommit
        self.showsEmptyValue = false
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        field.placeholder = placeholder
        field.accessibilityIdentifier = accessibilityIdentifier
        field.textAlignment = .center
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = .label
        field.tintColor = UIColor(AppTheme.ink)
        field.keyboardType = keyboardType
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        toolbar.items = [
            UIBarButtonItem(systemItem: .flexibleSpace),
            UIBarButtonItem(
                title: "完成",
                style: .done,
                target: context.coordinator,
                action: #selector(Coordinator.dismissKeyboard)
            )
        ]
        toolbar.sizeToFit()
        field.inputAccessoryView = toolbar
        field.text = formattedValue
        context.coordinator.field = field
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        field.placeholder = placeholder
        field.accessibilityIdentifier = accessibilityIdentifier
        field.keyboardType = keyboardType

        // Reformat only after editing ends. Replacing text during an active edit
        // resets UIKit selection and was the source of the visible page/input jump.
        if !field.isFirstResponder, field.text != formattedValue {
            field.text = formattedValue
        }
    }

    private var keyboardType: UIKeyboardType {
        switch kind {
        case .decimal: .decimalPad
        case .integer: .numberPad
        }
    }

    private var formattedValue: String {
        if showsEmptyValue { return "" }
        switch kind {
        case .decimal:
            return TrainingFormatters.weight(decimalValue?.wrappedValue ?? 0)
        case .integer:
            return String(integerValue?.wrappedValue ?? 0)
        }
    }

    private func accepts(_ candidate: String) -> Bool {
        guard !candidate.isEmpty else { return true }
        switch kind {
        case let .decimal(maximumFractionDigits):
            return TrainingNumericInput.acceptsDecimal(candidate, maximumFractionDigits: maximumFractionDigits)
        case .integer:
            return candidate.allSatisfy { $0.isASCII && $0.isNumber }
        }
    }

    private func commit(_ text: String, isFinalFlush: Bool = false) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if let onClear {
                onClear()
                return
            }
            if showsEmptyValue || !isFinalFlush { return }
            switch kind {
            case .decimal:
                if decimalValue?.wrappedValue != 0 { decimalValue?.wrappedValue = 0 }
            case .integer:
                if integerValue?.wrappedValue != 0 { integerValue?.wrappedValue = 0 }
            }
            onCommit()
            return
        }
        switch kind {
        case .decimal:
            guard let value = TrainingNumericInput.parseDecimal(trimmed) else { return }
            if decimalValue?.wrappedValue != value { decimalValue?.wrappedValue = value }
        case .integer:
            guard let value = Int(trimmed) else { return }
            if integerValue?.wrappedValue != value { integerValue?.wrappedValue = value }
        }
        onCommit()
    }

    static func dismantleUIView(_ field: UITextField, coordinator: Coordinator) {
        coordinator.flush()
        NotificationCenter.default.removeObserver(coordinator)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: StableNumericTextField
        weak var field: UITextField?
        private var isFlushingFinal = false
        lazy var draft = WorkoutInputDraft(delay: parent.commitDelay) { [weak self] text in
            guard let self else { return }
            self.parent.commit(text, isFinalFlush: self.isFlushingFinal)
        }

        init(parent: StableNumericTextField) {
            self.parent = parent
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(flush), name: WorkoutInputDraft.flushNotification, object: nil)
        }

        @objc func editingChanged(_ field: UITextField) {
            self.field = field
            WorkoutInputProfiler.shared.inputReceived()
            draft.edit(field.text ?? "", isComposing: field.markedTextRange != nil)
        }

        @objc func flush() {
            guard let field else { return }
            if field.markedTextRange != nil {
                field.unmarkText()
                draft.edit(field.text ?? "", isComposing: false)
            }
            isFlushingFinal = true
            defer { isFlushingFinal = false }
            draft.flush()
        }

        @objc func dismissKeyboard() {
            KeyboardDismissal.dismiss()
        }

        func textFieldDidBeginEditing(_ field: UITextField) {
            DispatchQueue.main.async { [weak field] in
                guard let field, field.isFirstResponder else { return }
                field.selectAll(nil)
            }
        }

        func textFieldDidEndEditing(_ field: UITextField) {
            self.field = field
            let wasEmpty = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            flush()
            if wasEmpty && parent.onClear != nil {
                field.text = ""
            } else {
                field.text = parent.formattedValue
            }
        }

        func textField(
            _ field: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            guard let current = field.text,
                  let swiftRange = Range(range, in: current)
            else { return false }
            return parent.accepts(current.replacingCharacters(in: swiftRange, with: string))
        }
    }
}

/// A root-owned acknowledgement of a failed save, never a copy of user input.
struct WorkoutSaveIssue: Identifiable {
    let id: UUID
    let sessionID: UUID
    let contextID: ObjectIdentifier
    var retryFailedCount: Int = 0
}

@MainActor @Observable
final class WorkoutSaveIssueState {
    private(set) var issue: WorkoutSaveIssue?
    @ObservationIgnored private let persist: (ModelContext) throws -> Void

    init(persist: @escaping (ModelContext) throws -> Void = { try $0.save() }) {
        self.persist = persist
    }

    @discardableResult
    func save(sessionID: UUID, in context: ModelContext, isInputCommit: Bool = false) -> Bool {
        let priorEvent = issue.flatMap {
            $0.sessionID == sessionID && $0.contextID == ObjectIdentifier(context) ? $0.id : nil
        }
        do {
            #if DEBUG && targetEnvironment(simulator)
            try injectFailureIfRequested(in: context, isInputCommit: isInputCommit)
            #endif
            if context.hasChanges || priorEvent != nil {
                try WorkoutInputProfiler.shared.measureSave { try persist(context) }
            }
            if let priorEvent { resolveSavedEvent(priorEvent, in: context) }
            return true
        } catch {
            // Do not rollback, dismiss, complete the session, or copy input/error payloads.
            issue = WorkoutSaveIssue(id: UUID(), sessionID: sessionID, contextID: ObjectIdentifier(context))
            return false
        }
    }

    @discardableResult
    func retry(in context: ModelContext) -> Bool {
        guard let pending = issue, pending.contextID == ObjectIdentifier(context) else { return false }
        do {
            // Explicit retry confirms the same context, even if autosave already ran.
            try WorkoutInputProfiler.shared.measureSave { try persist(context) }
            resolveSavedEvent(pending.id, in: context)
            #if DEBUG && targetEnvironment(simulator)
            if let autosaveBeforeFault {
                context.autosaveEnabled = autosaveBeforeFault
                self.autosaveBeforeFault = nil
                faultArmed = false
                faultConsumed = true
            }
            #endif
            return true
        } catch {
            issue = WorkoutSaveIssue(
                id: UUID(),
                sessionID: pending.sessionID,
                contextID: pending.contextID,
                retryFailedCount: pending.retryFailedCount + 1
            )
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return false
        }
    }

    func resolveSavedEvent(_ eventID: UUID, in context: ModelContext) {
        guard issue?.id == eventID, issue?.contextID == ObjectIdentifier(context) else { return }
        issue = nil
    }

    #if DEBUG && targetEnvironment(simulator)
    @ObservationIgnored private var faultArmed = false
    @ObservationIgnored private var faultConsumed = false
    @ObservationIgnored private var autosaveBeforeFault: Bool?

    private func injectFailureIfRequested(in context: ModelContext, isInputCommit: Bool) throws {
        guard CommandLine.arguments.contains("--ui-testing"),
              CommandLine.arguments.contains("--ui-testing-workout-save-failure"),
              !faultConsumed else { return }
        if isInputCommit && context.hasChanges && !faultArmed {
            // Only the isolated simulator test reaches this branch. Prevent an
            // unrelated autosave from turning a failed-save test into a false pass.
            autosaveBeforeFault = context.autosaveEnabled
            context.autosaveEnabled = false
            faultArmed = true
        }
        if faultArmed { throw NSError(domain: "XFit.UITest.WorkoutSave", code: 1) }
    }
    #endif
}

/// Owns only an editing draft; no model or database mutation until a committed
/// input has been quiet for 300 ms (or the caller explicitly flushes).
@MainActor
final class WorkoutInputDraft {
    static let flushNotification = Notification.Name("XFit.flushWorkoutInput")
    private let delay: TimeInterval
    private let commit: (String) -> Void
    private var task: Task<Void, Never>?
    private var pending: String?
    private var composing = false

    init(delay: TimeInterval = 0.3, commit: @escaping (String) -> Void) {
        self.delay = delay
        self.commit = commit
    }

    func edit(_ text: String, isComposing: Bool) {
        task?.cancel()
        composing = isComposing
        pending = text
        guard !isComposing else { return }
        guard delay > 0 else { flush(); return }
        task = Task { @MainActor [weak self, delay] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    func flush() {
        task?.cancel()
        task = nil
        guard !composing, let value = pending else { return }
        pending = nil
        commit(value)
    }

    static func flushAll() {
        KeyboardDismissal.dismiss()
        NotificationCenter.default.post(name: flushNotification, object: nil)
    }
}

/// UIKit keeps Chinese marked text and caret local; SwiftData receives only a
/// committed draft, never the transient pinyin/candidate composition.
struct BufferedWorkoutTextEditor: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    var accessibilityIdentifier: String
    var onEditingChanged: (Bool) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .preferredFont(forTextStyle: .subheadline)
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textColor = .label
        view.tintColor = UIColor(AppTheme.ink)
        view.text = text
        view.accessibilityIdentifier = accessibilityIdentifier
        view.accessibilityLabel = placeholder
        view.textContainerInset = UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        toolbar.items = [
            UIBarButtonItem(systemItem: .flexibleSpace),
            UIBarButtonItem(
                title: "完成",
                style: .done,
                target: context.coordinator,
                action: #selector(Coordinator.dismissKeyboard)
            )
        ]
        toolbar.sizeToFit()
        view.inputAccessoryView = toolbar

        let placeholderLabel = UILabel()
        placeholderLabel.text = placeholder
        placeholderLabel.font = .preferredFont(forTextStyle: .subheadline)
        placeholderLabel.adjustsFontForContentSizeCategory = true
        placeholderLabel.textColor = UIColor(AppTheme.secondaryText).withAlphaComponent(0.72)
        placeholderLabel.numberOfLines = 0
        placeholderLabel.isAccessibilityElement = false
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        placeholderLabel.isHidden = !text.isEmpty
        view.addSubview(placeholderLabel)
        NSLayoutConstraint.activate([
            placeholderLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            placeholderLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 5),
            placeholderLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.frameLayoutGuide.trailingAnchor, constant: -5)
        ])
        context.coordinator.placeholderLabel = placeholderLabel
        context.coordinator.view = view
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        if !view.isFirstResponder, view.text != text { view.text = text }
        context.coordinator.placeholderLabel?.text = placeholder
        context.coordinator.placeholderLabel?.isHidden = !(view.text ?? "").isEmpty
    }
    static func dismantleUIView(_ view: UITextView, coordinator: Coordinator) {
        coordinator.flush()
        NotificationCenter.default.removeObserver(coordinator)
    }
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: BufferedWorkoutTextEditor
        weak var view: UITextView?
        weak var placeholderLabel: UILabel?
        lazy var draft = WorkoutInputDraft { [weak self] text in
            guard let self, self.parent.text != text else { return }
            self.parent.text = text
        }
        init(parent: BufferedWorkoutTextEditor) {
            self.parent = parent
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(flush), name: WorkoutInputDraft.flushNotification, object: nil)
        }
        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.onEditingChanged(true)
        }
        func textViewDidChange(_ textView: UITextView) {
            view = textView
            placeholderLabel?.isHidden = !(textView.text ?? "").isEmpty
            WorkoutInputProfiler.shared.inputReceived()
            draft.edit(textView.text, isComposing: textView.markedTextRange != nil)
        }
        func textViewDidEndEditing(_ textView: UITextView) {
            flush()
            placeholderLabel?.isHidden = !(textView.text ?? "").isEmpty
            parent.onEditingChanged(false)
        }
        @objc func dismissKeyboard() {
            KeyboardDismissal.dismiss()
        }
        @objc func flush() {
            if let view, view.markedTextRange != nil {
                view.unmarkText()
                draft.edit(view.text, isComposing: false)
            }
            draft.flush()
        }
    }
}

/// Opt-in timestamps only: the next display-link callback is a proxy, not proof
/// of keyboard-to-pixel latency. No input content or model values are logged.
@MainActor
final class WorkoutInputProfiler: NSObject {
    static let shared = WorkoutInputProfiler()
    private let enabled = ProcessInfo.processInfo.arguments.contains("--workout-input-profiling")
    private let log = OSLog(subsystem: "com.xfit.input", category: .pointsOfInterest)
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval?
    private var pendingInputs: [(CFTimeInterval, OSSignpostID)] = []
    private var samples: [Double] = []
    private var stalls = 0
    private var saves = 0
    private var owners: Set<String> = []
    func start(owner: String = "workout") {
        owners.insert(owner)
        guard enabled, link == nil else { return }
        lastFrame = nil
        let link = CADisplayLink(target: self, selector: #selector(frame(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    func stop(owner: String = "workout") {
        owners.remove(owner)
        guard owners.isEmpty else { return }
        guard enabled else { return }
        link?.invalidate(); link = nil; lastFrame = nil
        for (_, id) in pendingInputs { os_signpost(.end, log: log, name: "InputNextFrame", signpostID: id, "cancelled") }
        pendingInputs.removeAll()
        let sorted = samples.sorted()
        let p95 = sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(ceil(Double(sorted.count) * 0.95)) - 1)]
        os_log("Input summary count=%d p95_ms=%.2f max_ms=%.2f gaps_over_250ms=%d saves=%d", log: log, type: .info, sorted.count, p95, sorted.last ?? 0, stalls, saves)
        samples.removeAll(); stalls = 0; saves = 0
    }
    func inputReceived() {
        guard enabled, link != nil else { return }
        let id = OSSignpostID(log: log)
        pendingInputs.append((CACurrentMediaTime(), id))
        os_signpost(.begin, log: log, name: "InputNextFrame", signpostID: id)
    }
    func measureSave<T>(_ action: () throws -> T) rethrows -> T {
        guard enabled else { return try action() }
        let id = OSSignpostID(log: log)
        saves += 1
        os_signpost(.begin, log: log, name: "WorkoutSave", signpostID: id)
        defer { os_signpost(.end, log: log, name: "WorkoutSave", signpostID: id) }
        return try action()
    }
    @objc private func frame(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        if let lastFrame, now - lastFrame > 0.250 {
            stalls += 1
            os_signpost(.event, log: log, name: "FrameGapOver250ms", "gap_ms=%.2f", (now - lastFrame) * 1000)
        }
        lastFrame = now
        for (at, id) in pendingInputs {
            if samples.count < 10000 { samples.append((now - at) * 1000) }
            os_signpost(.end, log: log, name: "InputNextFrame", signpostID: id)
        }
        pendingInputs.removeAll()
    }
}

struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(AppTheme.Typography.sectionTitle)
                .foregroundStyle(AppTheme.ink)
            Spacer()
            if let actionTitle {
                Text(actionTitle)
                    .font(AppTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
    }
}

struct ExerciseMuscleCategory: Equatable {
    let majorGroup: String
    let minorGroup: String
}

enum ExerciseMuscleTaxonomy {
    static let majorGroupOrder = ["胸部", "背部", "肩部", "手臂", "腿部", "核心", "其他"]

    static let minorGroupOrder: [String: [String]] = [
        "胸部": ["上胸", "中胸", "下胸"],
        "背部": ["上背", "中背", "背阔肌"],
        "肩部": ["前束", "中束", "后束"],
        "手臂": ["肱二头肌", "肱三头肌", "前臂"],
        "腿部": ["股四头肌", "腘绳肌", "臀肌", "小腿"],
        "核心": ["腹直肌", "腹斜肌"],
        "其他": ["其他"]
    ]

    /// Browse-only anatomy. Workload statistics continue to use the stored primary
    /// muscleGroup and category(_:), never this expanded list.
    static func filterCategories(name: String, muscleGroup: String) -> [ExerciseMuscleCategory] {
        let primary = category(name: name, muscleGroup: muscleGroup)
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard ["坐姿器械臂屈伸", "三头下压机", "seated dip"].contains(key),
              primary.majorGroup != "胸部" else { return [primary] }
        return [primary, .init(majorGroup: "胸部", minorGroup: "辅助参与")]
    }

    static func category(name: String, muscleGroup: String) -> ExerciseMuscleCategory {
        let normalizedName = name.replacingOccurrences(of: " ", with: "").lowercased()
        let normalizedGroup = muscleGroup.replacingOccurrences(of: " ", with: "").lowercased()
        let combined = normalizedName + "|" + normalizedGroup

        let majorGroup: String
        if containsAny(normalizedGroup, terms: ["胸"]) {
            majorGroup = "胸部"
        } else if containsAny(normalizedGroup, terms: ["背", "背阔"]) {
            majorGroup = "背部"
        } else if containsAny(normalizedGroup, terms: ["肩", "三角肌"]) {
            majorGroup = "肩部"
        } else if containsAny(normalizedGroup, terms: ["手臂", "二头", "三头", "前臂"]) {
            majorGroup = "手臂"
        } else if containsAny(normalizedGroup, terms: ["腿", "臀", "小腿", "股四头", "腘绳"]) {
            majorGroup = "腿部"
        } else if containsAny(normalizedGroup, terms: ["核心", "腹", "躯干"]) {
            majorGroup = "核心"
        } else {
            majorGroup = inferredMajorGroup(from: combined)
        }

        let minorGroup: String
        switch majorGroup {
        case "胸部":
            if containsAny(combined, terms: ["上斜", "上胸"]) {
                minorGroup = "上胸"
            } else if containsAny(combined, terms: ["下斜", "下胸"]) {
                minorGroup = "下胸"
            } else {
                minorGroup = "中胸"
            }
        case "背部":
            if containsAny(combined, terms: ["上背"]) {
                minorGroup = "上背"
            } else if containsAny(combined, terms: ["划船", "中背"]) {
                minorGroup = "中背"
            } else {
                minorGroup = "背阔肌"
            }
        case "肩部":
            if containsAny(combined, terms: ["反向飞鸟", "面拉", "后束"]) {
                minorGroup = "后束"
            } else if containsAny(combined, terms: ["侧平举", "三角肌训练", "中束"]) {
                minorGroup = "中束"
            } else {
                minorGroup = "前束"
            }
        case "手臂":
            if containsAny(combined, terms: ["三头", "下压", "臂屈伸", "seateddip"]) {
                minorGroup = "肱三头肌"
            } else if containsAny(combined, terms: ["前臂", "腕弯举"]) {
                minorGroup = "前臂"
            } else {
                minorGroup = "肱二头肌"
            }
        case "腿部":
            if containsAny(combined, terms: ["小腿", "提踵"]) {
                minorGroup = "小腿"
            } else if containsAny(combined, terms: ["腿弯举", "硬拉", "腘绳", "股二头"]) {
                minorGroup = "腘绳肌"
            } else if containsAny(combined, terms: ["髋推", "臀推", "臀部", "臀肌"]) {
                minorGroup = "臀肌"
            } else {
                minorGroup = "股四头肌"
            }
        case "核心":
            minorGroup = containsAny(combined, terms: ["旋转", "伐木", "腹斜"])
                ? "腹斜肌"
                : "腹直肌"
        default:
            minorGroup = "其他"
        }

        return ExerciseMuscleCategory(majorGroup: majorGroup, minorGroup: minorGroup)
    }

    static func orderedMajorGroups(in categories: [ExerciseMuscleCategory]) -> [String] {
        ordered(Set(categories.map(\.majorGroup)), preferredOrder: majorGroupOrder)
    }

    static func orderedMinorGroups(
        for majorGroup: String,
        in categories: [ExerciseMuscleCategory]
    ) -> [String] {
        let available = Set(
            categories
                .filter { $0.majorGroup == majorGroup }
                .map(\.minorGroup)
        )
        return ordered(available, preferredOrder: minorGroupOrder[majorGroup] ?? [])
    }

    private static func inferredMajorGroup(from value: String) -> String {
        if containsAny(value, terms: ["卧推", "夹胸", "飞鸟", "推胸"]) { return "胸部" }
        if containsAny(value, terms: ["划船", "下拉", "引体"]) { return "背部" }
        if containsAny(value, terms: ["肩推", "侧平举", "面拉"]) { return "肩部" }
        if containsAny(value, terms: ["弯举", "下压", "臂屈伸", "seateddip"]) { return "手臂" }
        if containsAny(value, terms: ["深蹲", "腿举", "硬拉", "髋推", "提踵", "弓步"]) { return "腿部" }
        if containsAny(value, terms: ["卷腹", "举腿", "躯干旋转"]) { return "核心" }
        return "其他"
    }

    private static func ordered(_ values: Set<String>, preferredOrder: [String]) -> [String] {
        let preferred = preferredOrder.filter(values.contains)
        let remaining = values.subtracting(preferredOrder).sorted()
        return preferred + remaining
    }

    private static func containsAny(_ value: String, terms: [String]) -> Bool {
        terms.contains(where: value.contains)
    }
}

enum ExerciseGlyphKind: String, CaseIterable {
    case chestPress
    case chestFly
    case shoulderPress
    case lateralRaise
    case armExtension
    case armCurl
    case verticalPull
    case row
    case squat
    case hinge
    case legPress
    case lunge
    case hipThrust
    case legCurl
    case calfRaise
    case olympicLift
    case crunch
    case legRaise
    case rotation
    case general

    static func resolve(name: String, muscleGroup: String, equipment: String) -> ExerciseGlyphKind {
        let normalizedName = name
            .replacingOccurrences(of: " ", with: "")
            .lowercased()
        let normalizedGroup = muscleGroup.lowercased()
        let normalizedEquipment = equipment.lowercased()

        func nameContains(_ terms: [String]) -> Bool {
            terms.contains(where: normalizedName.contains)
        }

        if nameContains(["举腿"]) { return .legRaise }
        if nameContains(["卷腹"]) { return .crunch }
        if nameContains(["旋转", "伐木"]) { return .rotation }
        if nameContains(["夹胸", "飞鸟"]) && normalizedGroup.contains("胸") { return .chestFly }
        if nameContains(["侧平举", "反向飞鸟", "面拉", "三角肌"]) { return .lateralRaise }
        if nameContains(["三头下压", "绳索下压", "臂屈伸"]) { return .armExtension }
        if nameContains(["腿弯举", "腿弯曲"]) { return .legCurl }
        if nameContains(["弯举"]) { return .armCurl }
        if nameContains(["划船"]) { return .row }
        if nameContains(["下拉", "引体向上"]) { return .verticalPull }
        if nameContains(["提踵"]) { return .calfRaise }
        if nameContains(["弓步"]) { return .lunge }
        if nameContains(["腿举", "钟摆推举"]) { return .legPress }
        if nameContains(["髋推", "臀推"]) { return .hipThrust }
        if nameContains(["高翻", "抓举", "挺举"]) { return .olympicLift }
        if nameContains(["硬拉"]) { return .hinge }
        if nameContains(["深蹲"]) { return .squat }

        if normalizedGroup.contains("胸") { return .chestPress }
        if normalizedGroup.contains("背") { return .verticalPull }
        if normalizedGroup.contains("肩") { return .shoulderPress }
        if normalizedGroup.contains("手臂") || normalizedGroup.contains("二头") {
            return normalizedEquipment.contains("龙门") ? .armExtension : .armCurl
        }
        if normalizedGroup.contains("三头") { return .armExtension }
        if normalizedGroup.contains("核心") || normalizedGroup.contains("腹") { return .crunch }
        if normalizedGroup.contains("小腿") { return .calfRaise }
        if normalizedGroup.contains("腿") || normalizedGroup.contains("臀") { return .squat }
        return .general
    }
}

struct ExerciseGlyph: View {
    let kind: ExerciseGlyphKind

    var body: some View {
        Canvas { context, size in
            let geometry = kind.geometry
            let scale = min(size.width, size.height) / 24
            let offset = CGPoint(
                x: (size.width - 24 * scale) / 2,
                y: (size.height - 24 * scale) / 2
            )
            let stroke = StrokeStyle(
                lineWidth: max(1.8, 2.05 * scale),
                lineCap: .round,
                lineJoin: .round
            )

            func renderedPoint(_ point: CGPoint) -> CGPoint {
                CGPoint(x: offset.x + point.x * scale, y: offset.y + point.y * scale)
            }

            for segment in geometry.segments {
                guard let first = segment.first else { continue }
                var path = Path()
                path.move(to: renderedPoint(first))
                for point in segment.dropFirst() {
                    path.addLine(to: renderedPoint(point))
                }
                context.stroke(path, with: .color(AppTheme.ink), style: stroke)
            }

            for circle in geometry.circles {
                let rect = CGRect(
                    x: offset.x + circle.origin.x * scale,
                    y: offset.y + circle.origin.y * scale,
                    width: circle.width * scale,
                    height: circle.height * scale
                )
                context.fill(Path(ellipseIn: rect), with: .color(AppTheme.ink))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct ExerciseGlyphGeometry {
    let segments: [[CGPoint]]
    let circles: [CGRect]
}

private extension ExerciseGlyphKind {
    var geometry: ExerciseGlyphGeometry {
        switch self {
        case .chestPress:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 3, y: 18.5), CGPoint(x: 19, y: 18.5)],
                    [CGPoint(x: 7, y: 15), CGPoint(x: 14, y: 15), CGPoint(x: 18.5, y: 19.5)],
                    [CGPoint(x: 10.5, y: 15), CGPoint(x: 12, y: 10), CGPoint(x: 16.5, y: 7.5)],
                    [CGPoint(x: 7, y: 7.5), CGPoint(x: 21, y: 7.5)]
                ],
                circles: [CGRect(x: 3.5, y: 12.5, width: 3.8, height: 3.8)]
            )
        case .chestFly:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 12, y: 7), CGPoint(x: 12, y: 16)],
                    [CGPoint(x: 11, y: 10), CGPoint(x: 7, y: 9), CGPoint(x: 3, y: 6.5)],
                    [CGPoint(x: 13, y: 10), CGPoint(x: 17, y: 9), CGPoint(x: 21, y: 6.5)],
                    [CGPoint(x: 12, y: 16), CGPoint(x: 8, y: 21), CGPoint(x: 12, y: 16), CGPoint(x: 16, y: 21)]
                ],
                circles: [CGRect(x: 10.1, y: 2, width: 3.8, height: 3.8)]
            )
        case .shoulderPress:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 12, y: 8), CGPoint(x: 12, y: 16)],
                    [CGPoint(x: 11, y: 10), CGPoint(x: 7, y: 7), CGPoint(x: 7, y: 3)],
                    [CGPoint(x: 13, y: 10), CGPoint(x: 17, y: 7), CGPoint(x: 17, y: 3)],
                    [CGPoint(x: 5, y: 3), CGPoint(x: 19, y: 3)],
                    [CGPoint(x: 12, y: 16), CGPoint(x: 8, y: 21), CGPoint(x: 12, y: 16), CGPoint(x: 16, y: 21)]
                ],
                circles: [CGRect(x: 10.1, y: 3.7, width: 3.8, height: 3.8)]
            )
        case .lateralRaise:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 12, y: 7), CGPoint(x: 12, y: 16)],
                    [CGPoint(x: 2.5, y: 8.5), CGPoint(x: 7, y: 9.5), CGPoint(x: 12, y: 10), CGPoint(x: 17, y: 9.5), CGPoint(x: 21.5, y: 8.5)],
                    [CGPoint(x: 12, y: 16), CGPoint(x: 8, y: 21), CGPoint(x: 12, y: 16), CGPoint(x: 16, y: 21)]
                ],
                circles: [CGRect(x: 10.1, y: 2, width: 3.8, height: 3.8)]
            )
        case .armExtension:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 8, y: 8), CGPoint(x: 8, y: 20)],
                    [CGPoint(x: 8, y: 10), CGPoint(x: 13, y: 11.5), CGPoint(x: 17, y: 17)],
                    [CGPoint(x: 18.5, y: 3), CGPoint(x: 18.5, y: 17)],
                    [CGPoint(x: 15.5, y: 17), CGPoint(x: 20.5, y: 17)],
                    [CGPoint(x: 6, y: 20), CGPoint(x: 12, y: 20)]
                ],
                circles: [CGRect(x: 4.3, y: 3, width: 3.8, height: 3.8)]
            )
        case .armCurl:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 8, y: 8), CGPoint(x: 8, y: 20)],
                    [CGPoint(x: 8, y: 10), CGPoint(x: 12, y: 15), CGPoint(x: 17, y: 9)],
                    [CGPoint(x: 15.5, y: 7.5), CGPoint(x: 19.5, y: 10.5)],
                    [CGPoint(x: 6, y: 20), CGPoint(x: 12, y: 20)]
                ],
                circles: [CGRect(x: 4.3, y: 3, width: 3.8, height: 3.8)]
            )
        case .verticalPull:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 3, y: 3), CGPoint(x: 21, y: 3)],
                    [CGPoint(x: 12, y: 8), CGPoint(x: 12, y: 16)],
                    [CGPoint(x: 11, y: 10), CGPoint(x: 7, y: 7), CGPoint(x: 5, y: 3), CGPoint(x: 7, y: 7), CGPoint(x: 12, y: 10), CGPoint(x: 17, y: 7), CGPoint(x: 19, y: 3)],
                    [CGPoint(x: 12, y: 16), CGPoint(x: 8, y: 21), CGPoint(x: 12, y: 16), CGPoint(x: 16, y: 21)]
                ],
                circles: [CGRect(x: 10.1, y: 3.9, width: 3.8, height: 3.8)]
            )
        case .row:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 4, y: 18), CGPoint(x: 11, y: 18)],
                    [CGPoint(x: 8, y: 13), CGPoint(x: 12, y: 15), CGPoint(x: 18, y: 18)],
                    [CGPoint(x: 11, y: 14), CGPoint(x: 15, y: 11), CGPoint(x: 20, y: 12)],
                    [CGPoint(x: 20, y: 5), CGPoint(x: 20, y: 20)]
                ],
                circles: [CGRect(x: 4.1, y: 9, width: 3.8, height: 3.8)]
            )
        case .squat:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 4, y: 8), CGPoint(x: 20, y: 8)],
                    [CGPoint(x: 12, y: 8), CGPoint(x: 13, y: 14)],
                    [CGPoint(x: 13, y: 14), CGPoint(x: 8, y: 16), CGPoint(x: 6, y: 21), CGPoint(x: 8, y: 16), CGPoint(x: 13, y: 14), CGPoint(x: 18, y: 16), CGPoint(x: 20, y: 21)],
                    [CGPoint(x: 8, y: 8), CGPoint(x: 6.5, y: 11), CGPoint(x: 8, y: 8), CGPoint(x: 16, y: 8), CGPoint(x: 17.5, y: 11)]
                ],
                circles: [CGRect(x: 10.1, y: 3, width: 3.8, height: 3.8)]
            )
        case .hinge:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 8, y: 8), CGPoint(x: 14, y: 12), CGPoint(x: 18, y: 17)],
                    [CGPoint(x: 14, y: 12), CGPoint(x: 11, y: 21), CGPoint(x: 14, y: 12), CGPoint(x: 18, y: 21)],
                    [CGPoint(x: 11, y: 10), CGPoint(x: 8.5, y: 17)],
                    [CGPoint(x: 4, y: 18), CGPoint(x: 21, y: 18)]
                ],
                circles: [CGRect(x: 4.1, y: 3.7, width: 3.8, height: 3.8)]
            )
        case .legPress:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 4, y: 19), CGPoint(x: 9, y: 13), CGPoint(x: 14, y: 15)],
                    [CGPoint(x: 13, y: 15), CGPoint(x: 18, y: 9), CGPoint(x: 21, y: 11)],
                    [CGPoint(x: 18, y: 4), CGPoint(x: 22, y: 8)],
                    [CGPoint(x: 4, y: 20.5), CGPoint(x: 12, y: 20.5)]
                ],
                circles: [CGRect(x: 3.7, y: 9.2, width: 3.8, height: 3.8)]
            )
        case .lunge:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 11, y: 7), CGPoint(x: 12, y: 14)],
                    [CGPoint(x: 12, y: 14), CGPoint(x: 7, y: 17), CGPoint(x: 3, y: 21), CGPoint(x: 7, y: 17), CGPoint(x: 12, y: 14), CGPoint(x: 18, y: 18), CGPoint(x: 21, y: 18)],
                    [CGPoint(x: 11, y: 10), CGPoint(x: 6, y: 12), CGPoint(x: 11, y: 10), CGPoint(x: 16, y: 12)]
                ],
                circles: [CGRect(x: 9.1, y: 2, width: 3.8, height: 3.8)]
            )
        case .hipThrust:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 3, y: 15), CGPoint(x: 8, y: 15)],
                    [CGPoint(x: 7, y: 13), CGPoint(x: 14, y: 11), CGPoint(x: 19, y: 14)],
                    [CGPoint(x: 19, y: 14), CGPoint(x: 17, y: 20), CGPoint(x: 19, y: 14), CGPoint(x: 22, y: 20)],
                    [CGPoint(x: 11, y: 10), CGPoint(x: 17, y: 10)]
                ],
                circles: [CGRect(x: 3.8, y: 9.7, width: 3.8, height: 3.8)]
            )
        case .legCurl:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 3, y: 15), CGPoint(x: 15, y: 15)],
                    [CGPoint(x: 7, y: 12), CGPoint(x: 14, y: 13), CGPoint(x: 18, y: 9), CGPoint(x: 20, y: 6)],
                    [CGPoint(x: 16, y: 17.5), CGPoint(x: 21, y: 17.5)]
                ],
                circles: [CGRect(x: 2.8, y: 9, width: 3.8, height: 3.8)]
            )
        case .calfRaise:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 11, y: 7), CGPoint(x: 11, y: 15)],
                    [CGPoint(x: 11, y: 10), CGPoint(x: 7, y: 12), CGPoint(x: 11, y: 10), CGPoint(x: 15, y: 12)],
                    [CGPoint(x: 11, y: 15), CGPoint(x: 9, y: 20), CGPoint(x: 6, y: 20), CGPoint(x: 9, y: 20), CGPoint(x: 11, y: 15), CGPoint(x: 15, y: 19), CGPoint(x: 18, y: 18)],
                    [CGPoint(x: 14, y: 21), CGPoint(x: 22, y: 21)]
                ],
                circles: [CGRect(x: 9.1, y: 2, width: 3.8, height: 3.8)]
            )
        case .olympicLift:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 4, y: 3), CGPoint(x: 20, y: 3)],
                    [CGPoint(x: 12, y: 9), CGPoint(x: 12, y: 15)],
                    [CGPoint(x: 11, y: 10), CGPoint(x: 7, y: 7), CGPoint(x: 6, y: 3), CGPoint(x: 7, y: 7), CGPoint(x: 12, y: 10), CGPoint(x: 17, y: 7), CGPoint(x: 18, y: 3)],
                    [CGPoint(x: 12, y: 15), CGPoint(x: 7, y: 20), CGPoint(x: 4, y: 20), CGPoint(x: 7, y: 20), CGPoint(x: 12, y: 15), CGPoint(x: 17, y: 20), CGPoint(x: 20, y: 20)]
                ],
                circles: [CGRect(x: 10.1, y: 4, width: 3.8, height: 3.8)]
            )
        case .crunch:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 7, y: 10), CGPoint(x: 11, y: 13), CGPoint(x: 14, y: 17)],
                    [CGPoint(x: 14, y: 17), CGPoint(x: 19, y: 17), CGPoint(x: 21, y: 20)],
                    [CGPoint(x: 12, y: 14), CGPoint(x: 8, y: 17)],
                    [CGPoint(x: 4, y: 21), CGPoint(x: 22, y: 21)]
                ],
                circles: [CGRect(x: 3, y: 6, width: 3.8, height: 3.8)]
            )
        case .legRaise:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 4, y: 3), CGPoint(x: 20, y: 3)],
                    [CGPoint(x: 12, y: 8), CGPoint(x: 12, y: 15)],
                    [CGPoint(x: 11, y: 9), CGPoint(x: 7, y: 3), CGPoint(x: 11, y: 9), CGPoint(x: 17, y: 3)],
                    [CGPoint(x: 12, y: 15), CGPoint(x: 18, y: 15), CGPoint(x: 21, y: 12)]
                ],
                circles: [CGRect(x: 10.1, y: 4, width: 3.8, height: 3.8)]
            )
        case .rotation:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 12, y: 7), CGPoint(x: 12, y: 16)],
                    [CGPoint(x: 11, y: 10), CGPoint(x: 16, y: 9), CGPoint(x: 21, y: 6)],
                    [CGPoint(x: 12, y: 16), CGPoint(x: 8, y: 21), CGPoint(x: 12, y: 16), CGPoint(x: 16, y: 21)],
                    [CGPoint(x: 19, y: 3), CGPoint(x: 22, y: 6), CGPoint(x: 19, y: 9)]
                ],
                circles: [CGRect(x: 10.1, y: 2, width: 3.8, height: 3.8)]
            )
        case .general:
            ExerciseGlyphGeometry(
                segments: [
                    [CGPoint(x: 5, y: 8), CGPoint(x: 5, y: 16)],
                    [CGPoint(x: 8, y: 10), CGPoint(x: 8, y: 14)],
                    [CGPoint(x: 8, y: 12), CGPoint(x: 16, y: 12)],
                    [CGPoint(x: 16, y: 10), CGPoint(x: 16, y: 14)],
                    [CGPoint(x: 19, y: 8), CGPoint(x: 19, y: 16)]
                ],
                circles: []
            )
        }
    }
}

enum TrainingNumericInput {
    /// Parses a decimal input string without misinterpreting thousands grouping
    /// commas (such as "1,000" or "1,250.5") as a decimal point.
    static func parseDecimal(_ raw: String, locale: Locale = .current) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let commaCount = trimmed.filter { $0 == "," }.count
        let dotCount = trimmed.filter { $0 == "." }.count
        let normalized: String
        if commaCount > 0 && dotCount > 0 {
            guard dotCount == 1,
                  let lastComma = trimmed.lastIndex(of: ","),
                  let firstDot = trimmed.firstIndex(of: "."),
                  lastComma < firstDot else {
                return nil
            }
            let integerPart = String(trimmed[..<firstDot])
            guard isValidGroupedInteger(integerPart, separator: ",") else { return nil }
            normalized = integerPart.replacingOccurrences(of: ",", with: "") + String(trimmed[firstDot...])
        } else if commaCount > 1 {
            guard isValidGroupedInteger(trimmed, separator: ",") else { return nil }
            normalized = trimmed.replacingOccurrences(of: ",", with: "")
        } else if commaCount == 1 {
            let decimalSeparator = locale.decimalSeparator ?? "."
            let groupingSeparator = locale.groupingSeparator ?? ","
            if decimalSeparator == "." && groupingSeparator == "," && isValidGroupedInteger(trimmed, separator: ",") {
                normalized = trimmed.replacingOccurrences(of: ",", with: "")
            } else {
                normalized = trimmed.replacingOccurrences(of: ",", with: ".")
            }
        } else {
            guard dotCount <= 1 else { return nil }
            normalized = trimmed
        }
        guard normalized.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              normalized != ".",
              let value = Double(normalized),
              value.isFinite else {
            return nil
        }
        return value
    }

    static func acceptsDecimal(_ candidate: String, maximumFractionDigits: Int, locale: Locale = .current) -> Bool {
        guard !candidate.isEmpty else { return true }
        guard candidate.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }) else {
            return false
        }
        let commaCount = candidate.filter { $0 == "," }.count
        let dotCount = candidate.filter { $0 == "." }.count
        if dotCount > 1 { return false }
        if commaCount > 0 && dotCount > 0 {
            guard let lastComma = candidate.lastIndex(of: ","),
                  let firstDot = candidate.firstIndex(of: "."),
                  lastComma < firstDot else {
                return false
            }
            let integerPart = String(candidate[..<firstDot])
            guard isValidGroupedInteger(integerPart, separator: ",") else { return false }
            let fraction = candidate[candidate.index(after: firstDot)...]
            return fraction.count <= maximumFractionDigits
        }
        if commaCount > 1 {
            return isValidGroupedInteger(candidate, separator: ",")
        }
        if commaCount == 1 {
            let decimalSeparator = locale.decimalSeparator ?? "."
            let groupingSeparator = locale.groupingSeparator ?? ","
            if decimalSeparator == "." && groupingSeparator == "," && isValidGroupedInteger(candidate, separator: ",") {
                return true
            }
            let pieces = candidate.split(separator: ",", omittingEmptySubsequences: false)
            return pieces.count == 2 && pieces[1].count <= maximumFractionDigits
        }
        let pieces = candidate.split(separator: ".", omittingEmptySubsequences: false)
        return pieces.count <= 1 || pieces[1].count <= maximumFractionDigits
    }

    private static func isValidGroupedInteger(_ text: String, separator: Character) -> Bool {
        let groups = text.split(separator: separator, omittingEmptySubsequences: false)
        guard groups.count >= 2,
              let first = groups.first,
              (1...3).contains(first.count),
              first.first != "0",
              first.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return false
        }
        return groups.dropFirst().allSatisfy { group in
            group.count == 3 && group.allSatisfy({ $0.isASCII && $0.isNumber })
        }
    }
}

enum TrainingFormatters {
    static func weight(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...3)))
    }

    static func duration(from start: Date, to end: Date) -> String {
        let minutes = max(1, Int(end.timeIntervalSince(start) / 60))
        return "\(minutes) 分钟"
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%02d:%02d", max(0, seconds) / 60, max(0, seconds) % 60)
    }
}
