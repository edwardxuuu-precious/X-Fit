import SwiftUI

struct TrainingExerciseHeader<Actions: View>: View {
    let exerciseID: UUID?
    let name: String
    let title: String
    var subtitle: String? = nil
    var symbol: String? = nil
    var symbolBadgeTone: SprintIconBadge.Tone? = nil
    var expanded = false
    var completed = false
    var disabled = false
    var feelingAsset: String? = nil
    var artworkSize: CGFloat? = nil
    var identifier = ""
    var titleIdentifier = ""
    var spokenTitle: String? = nil
    var accessibilityHintText: String = ""
    var announcesExpansion = false
    let onToggle: () -> Void
    @ViewBuilder let actions: () -> Actions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        layout {
            Button(action: onToggle) {
                HStack(spacing: 13) {
                    artwork
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                                .font(.caption.bold()).accessibilityHidden(true)
                            Text(title)
                                .font(.subheadline.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier(titleIdentifier)
                        }
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle).font(.caption).foregroundStyle(AppTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                    if let feelingAsset {
                        Image(feelingAsset).renderingMode(.template).resizable().scaledToFit()
                            .frame(width: 20, height: 20).foregroundStyle(AppTheme.secondaryText)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(disabled)
            .accessibilityLabel(spokenTitle ?? title)
            .accessibilityHint(accessibilityHintText)
            .accessibilityValue(announcesExpansion ? (expanded ? "已展开" : "已收起") : "")
            .accessibilityIdentifier(identifier)
            actions()
        }
        .foregroundStyle(AppTheme.ink)
        .overlay(alignment: .bottom) { Rectangle().fill(AppTheme.line).frame(height: 0.5) }
    }

    private var artwork: some View {
        let size: CGFloat = artworkSize ?? (expanded && !completed ? 58 : 52)
        return Group {
            if let symbol {
                if let symbolBadgeTone {
                    SprintIconBadge(systemName: symbol, size: size, tone: symbolBadgeTone)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.43, weight: .medium))
                        .frame(width: size, height: size)
                }
            } else if let exerciseID {
                ExerciseArtworkView(exerciseID: exerciseID, name: name, size: size)
            } else {
                Image(systemName: "dumbbell").frame(width: size, height: size)
            }
        }.overlay(alignment: .bottomTrailing) {
            if completed {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                    .frame(width: 19, height: 19)
                    .background(AppTheme.accent, in: Circle())
                    .overlay { Circle().stroke(AppTheme.background, lineWidth: 2) }
            }
        }.accessibilityHidden(true)
    }
}

struct TrainingRowAction: View {
    let symbol: String
    let label: String
    var identifier = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.subheadline.weight(.medium))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(AppTheme.secondaryText)
        .accessibilityLabel(label).accessibilityIdentifier(identifier)
    }
}

private let trainingSetNumberWidth: CGFloat = 30
private let trainingSetColumnSpacing: CGFloat = 8

struct TrainingSetColumnLabels: View {
    let load: String?
    let amount: String
    var showsCompletion = false

    var body: some View {
        HStack(spacing: trainingSetColumnSpacing) {
            Text("组").frame(width: trainingSetNumberWidth)
            if let load { Text(load).frame(maxWidth: .infinity) }
            Text(amount).frame(maxWidth: .infinity)
            if showsCompletion {
                Image(systemName: "checkmark").frame(width: 44).accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.center)
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}

struct TrainingSetGridRow<Columns: View, Trailing: View>: View {
    let number: Int
    @ViewBuilder let columns: () -> Columns
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: trainingSetColumnSpacing) {
            Text("\(number)").font(.subheadline.bold().monospacedDigit())
                .frame(width: trainingSetNumberWidth)
            HStack(spacing: trainingSetColumnSpacing, content: columns)
            trailing()
        }
    }
}

struct TrainingRecordLayout<Fields: View, Footer: View>: View {
    let name: String
    let date: Date
    let symbol: String
    @ViewBuilder let fields: () -> Fields
    @ViewBuilder let footer: () -> Footer
    @State private var expanded = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 5) {
                    Image(systemName: "calendar").font(.caption).accessibilityHidden(true)
                    Text(date.formatted(.dateTime.year().month().day().locale(Locale(identifier: "zh_CN"))))
                        .font(.caption.weight(.medium))
                }.foregroundStyle(AppTheme.secondaryText)
                TrainingExerciseHeader(exerciseID: nil, name: name, title: name, symbol: symbol,
                    symbolBadgeTone: .lime,
                    expanded: expanded, identifier: "训练记录-动作", announcesExpansion: true,
                    onToggle: { expanded.toggle() }) { EmptyView() }
                if expanded {
                    Text("实际完成").font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.secondaryText)
                    fields()
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, AppTheme.pageMargin).padding(.vertical, 18)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                footer()
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.vertical, 12)
            .background(AppTheme.background)
        }
        .scrollDismissesKeyboard(.interactively).sprintPage()
    }
}

enum TrainingSetValueRole {
    case target
    case input
}

extension View {
    func trainingSetValueSurface(_ role: TrainingSetValueRole) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTouchTarget)
            .background(role == .input ? AppTheme.surface : AppTheme.background, in: shape)
            .overlay {
                if role == .target {
                    shape.strokeBorder(AppTheme.line, lineWidth: 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    func trainingEntryField(label: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let label {
                Text(label).font(.caption).foregroundStyle(AppTheme.secondaryText)
                    .accessibilityHidden(true)
            }
            frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(AppTheme.line).frame(height: 0.5) }
    }
}

struct TrainingExerciseOrderRow: View {
    enum Controls {
        case move(up: (() -> Void)?, down: (() -> Void)?)
        case locked
        case preview
    }

    let rank: Int
    var exerciseID: UUID? = nil
    let rawName: String
    let title: String
    let controls: Controls

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            HStack(alignment: .center, spacing: 10) {
                Text("\(rank)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(AppTheme.ink)
                    .frame(width: 24, height: 24)
                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(AppTheme.line, lineWidth: 1)
                    }
                    .accessibilityLabel("第 \(rank) 个动作")
                    .accessibilityIdentifier("排序位置-\(rawName)")
                if let exerciseID {
                    ExerciseArtworkView(exerciseID: exerciseID, name: rawName, size: 44)
                        .overlay {
                            RoundedRectangle(cornerRadius: 44 * 0.21, style: .continuous)
                                .strokeBorder(AppTheme.line, lineWidth: 1)
                                .allowsHitTesting(false)
                        }
                }
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            switch controls {
            case .move(let up, let down):
                HStack(spacing: 4) {
                    TrainingRowAction(symbol: "arrow.up", label: "上移\(title)",
                        identifier: "上移动作-\(rawName)") { up?() }
                        .disabled(up == nil)
                    TrainingRowAction(symbol: "arrow.down", label: "下移\(title)",
                        identifier: "下移动作-\(rawName)") { down?() }
                        .disabled(down == nil)
                }
            case .locked:
                Label("已锁定", systemImage: "lock")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityIdentifier("排序锁定-\(rawName)")
            case .preview:
                EmptyView()
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
        .accessibilityActions {
            if case .move(let up, let down) = controls {
                if let up { Button("上移", action: up) }
                if let down { Button("下移", action: down) }
            }
        }
    }
}
