import SwiftUI

struct ExerciseDetailCard<Content: View>: View {
    let title: String
    var symbol: String? = nil
    let content: Content

    init(_ title: String, symbol: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.subheadline)
                        .frame(width: 28, height: 28)
                        .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 9))
                        .accessibilityHidden(true)
                }
                Text(title).font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content
        }
        .foregroundStyle(AppTheme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

struct ExerciseTechniqueSections: View {
    let guide: ExerciseTechniqueGuide

    var body: some View {
        section("怎么做", lines: guide.steps, numbered: true)
        section("动作细节", lines: guide.details)
        section("注意事项", lines: guide.cautions)
    }

    private func section(_ title: String, lines: [String], numbered: Bool = false) -> some View {
        ExerciseDetailCard(title) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if numbered {
                        Text("\(index + 1).").font(.subheadline.weight(.semibold)).accessibilityHidden(true)
                    }
                    Text(line).font(.body).fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(numbered ? "第 \(index + 1) 步，\(line)" : line)
            }
        }
        .accessibilityIdentifier(title)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

struct ExerciseDetailGuidance: Equatable {
    struct Fact: Equatable, Identifiable {
        let title: String
        let value: String
        var id: String { title }
    }

    let facts: [Fact]
    let preparation: String?
    let loadGuidance: String?

    init(unit: ExerciseVolumeUnit, plans: [WorkoutSetPlan], notes: String) {
        var result: [Fact] = []
        if unit.usesMeasurementSide {
            let sides = Set(plans.map(\.repsSide))
            if sides.count == 1, let side = sides.first, side != .unknown {
                result.append(Fact(title: "次数", value: side == .single ? "每侧计次" : "双侧计次"))
            }
            let weightSides = Set(plans.map(\.weightSide))
            if weightSides.count == 1, let side = weightSides.first, side != .unknown {
                result.append(Fact(title: "重量", value: side.title))
            }
        }
        if result.isEmpty {
            let value: String
            switch unit {
            case .count: value = "按次数记录"
            case .second: value = "按秒记录"
            case .meter: value = "距离 × 趟数"
            case .bodyweight: value = "自重 × 次数"
            case .kilogram: value = "kg × 次数"
            }
            result.append(Fact(title: "记录单位", value: value))
        }
        let currentSetRules = ["本周前瞻性定义每侧次数，左右完成算1组",
                               "本周前瞻性定义每侧次数，左右完成算1组，不将原机数字换算为左右总和"]
        let sentences = notes.components(separatedBy: CharacterSet(charactersIn: "。\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if sentences.contains(where: currentSetRules.contains) {
            result.append(Fact(title: "一组", value: "左右都完成"))
        }
        facts = result
        loadGuidance = Self.loadGuidance(in: notes)
        preparation = notes.components(separatedBy: .newlines).compactMap { line -> String? in
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let marker = ["专项准备：", "专项准备:"].first(where: line.hasPrefix), Self.isExplicit(line) else { return nil }
            let value = String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
            return value.isEmpty ? nil : value
        }.first
    }

    private static func isExplicit(_ text: String) -> Bool {
        let uncertain = ["未知", "unknown", "未确认", "待确认", "不确定", "尚未", "不要", "不按", "不能", "并非", "不是"]
        return !uncertain.contains(where: text.lowercased().contains)
    }

    private static func loadGuidance(in notes: String) -> String? {
        guard let firstLine = notes.split(separator: "\n").first.map(String.init) else { return nil }
        let line = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        let completeLine = line.trimmingCharacters(in: CharacterSet(charactersIn: "。"))
        switch completeLine {
        case "每侧加片kg，不含杆或机器未知空载，数字不乘二写入每侧字段",
             "器械臀推；每侧加片kg，不含杆或机器未知空载，数字不乘二写入每侧字段",
             "每侧加片kg，不含杆或机器未知空载，数字不乘二写入每侧字段。本轮计量确认只绑定10/28本身份",
             "器械臀推；每侧加片kg，不含杆或机器未知空载，数字不乘二写入每侧字段。本轮计量明确覆盖10/28及10/30":
            return "每侧加片 kg，不含杆重或未知的器械空载；不将两侧相加。"
        case "坐姿双腿向外打开；数字为每侧加片kg，不含器械空载",
             "坐姿双腿向外打开；数字为每侧加片kg，不含器械空载。本人2026-11-07确认10/28本动作原记重口径；本周候选沿用，不迁移其他内收/外展身份":
            return "每侧加片 kg，不含器械空载。"
        case "站姿原机原kg数值，不迁移坐姿机重量；旧两种侧别仍unknown",
             "站姿原机原kg数值，不迁移坐姿机重量；旧两种侧别仍unknown。本周前瞻性定义每侧次数，左右完成算1组，不将原机数字换算为左右总和":
            return "按原器械 kg 读数记录，不套用坐姿器械重量。"
        case "每只哑铃的公斤数", "每只哑铃kg", "每只哑铃 kg":
            return "记录每只哑铃的重量。"
        default:
            if let guidance = TrainingWorkoutPresentation.loadGuidance(in: notes) { return guidance }
            let explicitLoadPrefixes = ["每只哑铃", "每侧片重", "站姿原机原kg数值", "记重口径：", "重量口径："]
            let firstDirective = line.components(separatedBy: CharacterSet(charactersIn: "。；，")).first ?? line
            return isExplicit(firstDirective) && explicitLoadPrefixes.contains(where: line.hasPrefix)
                && ["kg", "公斤", "片重"].contains(where: line.contains) ? line : nil
        }
    }
}

struct ExerciseDetailValue: Equatable, Identifiable {
    let title: String
    let value: String
    let unit: String?
    var id: String { title }

    init(title: String, value: String, unit: String? = nil) {
        self.title = title
        self.value = value
        self.unit = unit
    }

    var heading: String { [title, unit].compactMap { $0 }.joined(separator: " ") }
    var spokenValue: String { [title, value, unit].compactMap { $0 }.joined(separator: " ") }

    static func spokenValue(_ fields: [Self]) -> String {
        fields.map(\.spokenValue).joined(separator: "，")
    }

    static func planBasis(_ plan: WorkoutSetPlan, unit: ExerciseVolumeUnit) -> String? {
        guard unit.usesMeasurementSide else { return nil }
        return "计划重量\(plan.weightSide.title) · 计划次数\(plan.repsSide.title)"
    }

    static func fields(unit: ExerciseVolumeUnit, weight: Double, reps: Int, weightIsBlank: Bool = false,
                       missingWeightLabel: String = "未记录", recordsMachineAssistance: Bool = false) -> [Self] {
        if recordsMachineAssistance {
            return [
                Self(title: "辅助重量", value: MachineAssistance.recordedWeight(weight).map(TrainingFormatters.weight)
                    ?? missingWeightLabel, unit: "kg"),
                Self(title: "次数", value: "\(reps)")
            ]
        }
        switch unit {
        case .count:
            return [Self(title: "次数", value: "\(reps)")]
        case .second:
            return [Self(title: "时长", value: "\(reps)", unit: "秒")]
        case .bodyweight:
            return [Self(title: "负重", value: "自重"), Self(title: "次数", value: "\(reps)")]
        case .kilogram, .meter:
            return [Self(title: unit == .kilogram ? "重量" : "距离",
                         value: weightIsBlank ? missingWeightLabel : TrainingFormatters.weight(weight), unit: unit.symbol),
                    Self(title: unit.repetitionTitle, value: "\(reps)")]
        }
    }
}

struct ExerciseDetailValueHeader: View {
    let fields: [ExerciseDetailValue]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if !dynamicTypeSize.isAccessibilitySize {
            HStack(spacing: 12) {
                Text("组").frame(width: 28, alignment: .leading)
                ForEach(fields) { field in
                    Text(field.heading).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .font(.caption)
            .foregroundStyle(AppTheme.secondaryText)
            .accessibilityHidden(true)
        }
    }
}

struct ExerciseDetailValueRow: View {
    let number: Int
    let fields: [ExerciseDetailValue]
    let spokenValue: String
    var basis: String? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                Text("第 \(number) 组").font(.caption).foregroundStyle(AppTheme.secondaryText)
                ForEach(fields) { field in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(field.heading).font(.caption).foregroundStyle(AppTheme.secondaryText)
                        Text(field.value).font(.body.weight(.semibold).monospacedDigit())
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Text("\(number)").font(.caption).foregroundStyle(AppTheme.secondaryText)
                        .frame(width: 28, alignment: .leading)
                    ForEach(fields) { field in
                        Text(field.value).font(.body.weight(.semibold).monospacedDigit())
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            if let basis {
                Text(basis).font(.caption).foregroundStyle(AppTheme.secondaryText)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(AppTheme.line).frame(height: 0.5) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("第 \(number) 组，\(spokenValue)")
    }
}

struct ExerciseIdentityHeader: View {
    let exerciseID: UUID?
    let rawName: String
    var title: String? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 18))
        let hidesArtwork = ExerciseTechniqueCatalog.bundled.personalEntry(id: exerciseID,
            rawName: rawName, equipment: "")?.hidesArtwork == true
        layout {
            if !hidesArtwork {
                if let exerciseID {
                    ExerciseArtworkView(exerciseID: exerciseID, name: rawName, size: 96)
                } else {
                    Image(systemName: "dumbbell").font(.largeTitle)
                        .frame(width: 96, height: 96).accessibilityHidden(true)
                }
            }
            Text(title ?? ExerciseDisplayNames.resolve(id: exerciseID, rawName: rawName).title)
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("个人动作显示名")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }
}

struct ExerciseNameSourceDisclosure: View {
    let exerciseID: UUID?
    let rawName: String
    var originalNotes: String? = nil

    var body: some View {
        let display = ExerciseDisplayNames.resolve(id: exerciseID, rawName: rawName)
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("原始名称").font(.caption).foregroundStyle(AppTheme.secondaryText)
                    Text(rawName).font(.subheadline).textSelection(.enabled)
                        .accessibilityIdentifier("个人动作原始名称")
                }
                if let detail = display.detail {
                    Text(detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("个人动作已核实说明")
                }
                if let basis = display.basis {
                    Text(basis.explanation).font(.caption).foregroundStyle(AppTheme.secondaryText)
                        .accessibilityIdentifier("个人动作命名依据")
                }
                if let originalNotes, !originalNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("原始训练说明 · 只读").font(.caption).foregroundStyle(AppTheme.secondaryText)
                        Text(originalNotes).font(.subheadline).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("训练说明全文-\(rawName)")
                    }
                }
            }.padding(.top, 12).padding(.bottom, 8)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("原始记录与来源").font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("动作原始记录-\(rawName)")
                Text("原始名称、确认记录与训练说明").font(.caption).foregroundStyle(AppTheme.secondaryText)
            }.frame(minHeight: 48, alignment: .leading)
        }
        .tint(AppTheme.ink)
    }
}
