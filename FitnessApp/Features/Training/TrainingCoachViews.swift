import SwiftData
import SwiftUI

enum CoachPresentation {
    static func load(_ item: CoachPlanItem) -> String {
        if item.exercise.volumeUnit == .bodyweight { return "自重" }
        let weights = item.exercise.plannedSets.map(\.weight)
        guard let first = weights.first else { return "待编排" }
        if weights.allSatisfy({ $0 == 0 }) { return "热身后现场校准" }
        let value = Set(weights).count == 1 ? first.formatted() : "\(first.formatted()) → \(weights.last!.formatted())"
        if item.exercise.loadGuidance.contains("显示") { return "同机显示 \(value)" }
        return "\(value) \(item.exercise.volumeUnit.symbol) · \(item.exercise.plannedSets.first?.weightSide.title ?? "口径待核")"
    }
    static func setLoad(_ plan: WorkoutSetPlan, item: CoachPlanItem) -> String {
        if item.exercise.volumeUnit == .bodyweight { return "自重" }
        if !item.exercise.volumeUnit.recordsNumericLoad { return item.exercise.volumeUnit.title }
        if plan.weight == 0 { return "现场校准" }
        if item.exercise.loadGuidance.contains("显示") { return "同机显示 \(plan.weight.formatted())" }
        return "\(plan.weight.formatted()) \(item.exercise.volumeUnit.symbol)"
    }
    static func dose(_ item: CoachPlanItem) -> String {
        let plans = item.exercise.plannedSets
        let ranges = Set(plans.map { "\($0.prescription?.repsLower ?? $0.reps)–\($0.prescription?.repsUpper ?? $0.reps)" })
        return ranges.count == 1 ? "\(plans.count) × \(ranges.first!)" : "\(plans.count)组 · 逐组目标"
    }
    static func effort(_ plan: WorkoutSetPlan) -> String {
        guard let target = plan.prescription else { return "目标待补" }
        let effort = target.effortCue ?? "保持动作稳定"
        return "\(effort) · 休\(target.restLowerSeconds)–\(target.restUpperSeconds)秒"
    }
    static func actual(_ set: CoachActualSet, unit: ExerciseVolumeUnit) -> String {
        if unit == .second || unit == .count { return "\(set.reps) \(unit.symbol)" }
        if unit == .bodyweight { return "自重 × \(set.reps) · \(set.repsSide.title)" }
        let weight = set.weight.map { "\($0.formatted()) \(unit.symbol)" } ?? "重量未知"
        return "\(weight) × \(set.reps) · \(set.weightSide.title)"
    }
}

struct TrainingReviewView: View {
    private enum FeedbackStage: String, Identifiable {
        case after, morning
        var id: String { rawValue }
    }
    let sessionID: UUID
    var initialFeedbackStage: String? = nil
    @Environment(\.modelContext) private var context
    @State private var review: CoachReview?
    @State private var error: String?
    @State private var feedbackStage: FeedbackStage?
    @State private var initialStageUsed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let review {
                    SprintPageHeader(title: "训练总结", icon: "checklist", subtitle: review.localDay + " · " + review.name)
                    Text("已记录 \(review.completed)/\(review.total) 组 · 补充反馈单独保留")
                        .font(.caption).foregroundStyle(EditorialTheme.muted)
                    Button { feedbackStage = .morning } label: {
                        EditorialRow(title: review.morning.supportsNormalDose ? "次晨恢复已补" : "次晨恢复",
                            subtitle: TrainingLocalDate.key(.now) > review.localDay ? "关节腰背 · 日常活动 · 整体恢复" : "明早再补，不预填正常", icon: "moon")
                    }.accessibilityIdentifier("复盘-次晨恢复")
                    verdict(review)
                    SprintSectionHeading(title: "动作复盘", icon: "dumbbell")
                    ForEach(review.observations) { item in
                        DisclosureGroup {
                            if let feeling = item.feelingRaw.flatMap(WorkoutFeeling.init(rawValue:)) { Text("App动作感受：" + feeling.title).font(.caption) }
                            if !item.performanceNotes.isEmpty { Text("App动作反馈：" + item.performanceNotes).font(.caption) }
                            ForEach(item.working) { set in
                                Text(CoachPresentation.actual(set, unit: item.unit)).font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
                            }
                            ForEach(item.previous) { previous in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("可比历史 · \(previous.localDay)").bold()
                                    ForEach(previous.actual) { set in Text(CoachPresentation.actual(set, unit: item.unit)) }
                                }.font(.caption).foregroundStyle(EditorialTheme.muted).padding(.vertical, 7)
                            }
                            if item.previous.isEmpty { Text("近42天可比历史不足，不跨器械换算。").font(.caption).foregroundStyle(EditorialTheme.muted) }
                            if !item.loadGuidance.isEmpty { Text(item.loadGuidance).font(.caption) }
                            if item.working.isEmpty { Text("没有已完成组记录，不据此认定没练。").font(.caption) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.displayName).font(.subheadline.bold())
                                    Text(TrainingCoachService.insight(for: item, after: review.after)).lineLimit(2)
                                        .font(.caption).foregroundStyle(EditorialTheme.muted)
                                }
                                Spacer(minLength: 8)
                                if let last = item.working.last {
                                    Text(last.weight.map { $0.formatted() } ?? "—").font(.subheadline.bold())
                                }
                            }.padding(.vertical, 7)
                        }.cardSurface(padding: 14, cornerRadius: 20)
                    }
                    Button { feedbackStage = .after } label: {
                        EditorialRow(title: "练后反馈", subtitle: "只补缺项 · 可保留未知", icon: "text.bubble")
                    }.accessibilityIdentifier("复盘-补充练后反馈")
                    DisclosureGroup("已有反馈与依据") {
                        Text("练后不适：\(answer(review.after.pain))；次晨活动：\(answer(review.morning.function))；恢复：\(answer(review.morning.recovery))。")
                        if !review.after.note.isEmpty { Text(review.after.note) }
                        if !review.morning.note.isEmpty { Text(review.morning.note) }
                        ForEach(review.existingRecovery, id: \.self) { Text($0).padding(.top, 5) }
                        ForEach(review.coverage, id: \.self) { Text($0).padding(.top, 5) }
                        Text("偏好：\(review.preferenceCode.isEmpty ? "尚未取得" : review.preferenceCode)。只有可比记录支持选重；技术、热身和常规工作分开。")
                    }.font(.caption).foregroundStyle(EditorialTheme.muted)
                    NavigationLink { WorkoutDetailView(sessionID: sessionID).legacyTrainingScreen() } label: {
                        EditorialRow(title: "原始记录", icon: "list.bullet")
                    }
                } else if error == nil { ProgressView().frame(maxWidth: .infinity) }
                if let error { CoachInlineError(message: error) { reload() } }
            }.padding(24)
        }.sprintPage().buttonStyle(.plain).navigationTitle("训练总结").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                if review != nil {
                    NavigationLink { TrainingCoachPlanView(sessionID: sessionID) } label: {
                        EditorialPrimary(title: "下次计划")
                    }.accessibilityIdentifier("复盘-下一次计划").buttonStyle(.plain).padding(.horizontal, 24).padding(.vertical, 10).background(EditorialTheme.paper)
                }
            }
            .sheet(item: $feedbackStage, onDismiss: reload) { stage in
                if let review { TrainingCoachFeedbackView(review: review, stage: stage.rawValue) }
            }
            .task {
                reload()
                if !initialStageUsed, let initialFeedbackStage,
                   let stage = FeedbackStage(rawValue: initialFeedbackStage), review != nil {
                    initialStageUsed = true; feedbackStage = stage
                }
            }
    }

    private func verdict(_ source: CoachReview) -> some View {
        VStack(alignment: .leading, spacing: 17) {
            Label("下一步", systemImage: "bolt.fill").font(.subheadline.bold())
            Text(source.morning.pain == "yes" || source.morning.function == "limited" || source.morning.recovery == "poor" ? "先核实恢复，\n再定正常剂量。" : "校准强度，保留容量。")
                .font(.title2.weight(.black)).fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack {
                metric(source.technicalCount, "技术记录"); Spacer()
                metric(source.completed - source.technicalCount, "常规记录"); Spacer()
                metric(max(0, source.total - source.completed), "未记录")
            }
        }.padding(20).background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 24))
    }
    private func metric(_ count: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text("\(count)").font(.title2.bold()); Text(label).font(.caption2).foregroundStyle(EditorialTheme.muted) }
    }
    private func answer(_ value: String) -> String {
        ["none": "无不适", "yes": "有不适", "normal": "正常", "limited": "受影响", "good": "良好", "ordinary": "一般", "poor": "疲劳明显"][value] ?? "未知"
    }
    private func reload() {
        do { review = try TrainingCoachService.review(sessionID: sessionID, in: context); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

struct CoachInlineError: View {
    let message: String
    var retry: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(message, systemImage: "exclamationmark.circle").font(.subheadline).fixedSize(horizontal: false, vertical: true)
            if let retry { Button("重新检查", action: retry).font(.subheadline.bold()).frame(minHeight: 44) }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(EditorialTheme.sage, in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct CoachQuestion: Identifiable {
    var id: String
    var title: String
    var key: String
    var choices: [(String, String)] = []
    var observationID: String? = nil
}

struct TrainingCoachFeedbackView: View {
    let review: CoachReview
    let stage: String
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var feedback: CoachFeedback
    @State private var index = 0
    @State private var editAll = false
    @State private var error: String?

    init(review: CoachReview, stage: String) {
        self.review = review; self.stage = stage
        var initial = stage == "morning" ? review.morning : review.after
        if stage == "after", initial.pain == "unknown", review.observations.contains(where: { $0.feelingRaw == WorkoutFeeling.painful.rawValue }) {
            initial.pain = "yes"
            if initial.note.isEmpty { initial.note = "沿用App已有动作感受：不适/疼痛。" }
        }
        _feedback = State(initialValue: initial)
    }
    private var notDue: Bool { stage == "morning" && TrainingLocalDate.key(.now) <= review.localDay }
    private var questions: [CoachQuestion] {
        if stage == "morning" {
            return [CoachQuestion(id: "pain", title: "关节或腰背，\n有没有不适？", key: "pain", choices: [("none", "没有不适"), ("yes", "有不适"), ("unknown", "不清楚")]),
                    CoachQuestion(id: "function", title: "走路、楼梯和蹲起，\n和平时一样吗？", key: "function", choices: [("normal", "和平时一样"), ("limited", "有些受影响"), ("unknown", "不清楚")]),
                    CoachQuestion(id: "recovery", title: "整体恢复，\n现在感觉怎样？", key: "recovery", choices: [("good", "恢复不错"), ("ordinary", "一般，可以接受"), ("poor", "明显疲劳"), ("unknown", "还说不清")])]
        }
        var result: [CoachQuestion] = []
        if editAll || (review.after.pain == "unknown" && !review.observations.contains(where: { $0.feelingRaw == WorkoutFeeling.painful.rawValue })) {
            result.append(CoachQuestion(id: "pain", title: "练后关节或腰背，\n有没有不适？", key: "pain", choices: [("none", "没有不适"), ("yes", "有不适"), ("unknown", "不清楚")]))
        }
        for item in review.observations {
            if item.isTechnical && (editAll || review.after.quality[item.id.uuidString] == nil || review.after.quality[item.id.uuidString] == "unknown") {
                result.append(CoachQuestion(id: "quality:\(item.id)", title: "\(item.displayName)\n速度和动作稳定吗？", key: "quality", choices: [("stable", "动作稳定、速度可控"), ("unstable", "降速或动作不稳定"), ("unknown", "不清楚")], observationID: item.id.uuidString))
            }
            if item.working.last?.repsSide == .unknown && (editAll || review.after.repsSides[item.id.uuidString] == nil || review.after.repsSides[item.id.uuidString] == .unknown) {
                result.append(CoachQuestion(id: "repsSide:\(item.id)", title: "\(item.displayName)\n次数按每侧还是一次动作记？", key: "repsSide", choices: [("single", "每侧分别记次"), ("bilateral", "一次双侧动作或合计次数"), ("unknown", "不清楚")], observationID: item.id.uuidString))
            }
            if item.unit.recordsNumericLoad && item.loadGuidance.isEmpty && (editAll || review.after.loadConventions[item.id.uuidString] == nil || review.after.loadConventions[item.id.uuidString] == "unknown") {
                result.append(CoachQuestion(id: "unit:\(item.id)", title: "\(item.displayName)\n这些数字怎样记重？", key: "unit",
                    choices: [("含杆总重", "含杆总重"), ("每侧加片，不含杆或空载", "每侧加片，不含杆/空载"), ("单手哑铃重量", "单手哑铃重量"), ("两手负重合计", "两手负重合计"), ("同机显示值，不换算外部负荷", "同机显示值"), ("unknown", "未知，稍后核对")], observationID: item.id.uuidString))
            }
        }
        if review.completed < review.total && (editAll || review.after.omission == "unknown") {
            result.append(CoachQuestion(id: "omission", title: "部分组没有完成记录，\n主要是什么原因？", key: "omission", choices: [("unrecorded", "做了，只是没记录"), ("time", "时间安排，省去了"), ("fatigue", "因为疲劳或不适省去"), ("adjusted", "临时调整了内容"), ("unknown", "不清楚")]))
        }
        return result
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 25) {
                    if notDue {
                        SprintPageHeader(title: "明早再补", icon: "moon", subtitle: review.localDay)
                        Text("次晨恢复明早填写，当前保留未知。").font(.subheadline).foregroundStyle(EditorialTheme.muted)
                    } else if questions.isEmpty {
                        SprintPageHeader(title: "反馈已沿用", icon: "checkmark.bubble", subtitle: review.localDay)
                        Text("已有信息无需重填，有变化时再修订。").font(.subheadline).foregroundStyle(EditorialTheme.muted)
                        Button { editAll = true; index = 0 } label: { EditorialPrimary(title: "修订已有反馈") }
                    } else {
                        let question = questions[min(index, questions.count - 1)]
                        HStack {
                            Text(String(format: "%02d / %02d", index + 1, questions.count)).font(.caption.monospacedDigit())
                            Spacer(); Text("可以保留未知").font(.caption)
                        }.foregroundStyle(EditorialTheme.muted).padding(.top, 12)
                        if index == 0 && !review.existingRecovery.isEmpty {
                            DisclosureGroup("已有体感与睡眠") { ForEach(review.existingRecovery, id: \.self) { Text($0) } }.font(.caption).foregroundStyle(EditorialTheme.muted)
                        }
                        SprintIcon(systemName: feedbackIcon(question), size: 64, prominent: true)
                        Text(question.title).font(.title.weight(.bold)).fixedSize(horizontal: false, vertical: true).padding(.vertical, 10)
                        ForEach(question.choices, id: \.0) { choice in
                            Button { setValue(choice.0, question) } label: {
                                HStack {
                                    Text(choice.1); Spacer()
                                    Image(systemName: value(question) == choice.0 ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(value(question) == choice.0 ? AppTheme.ink : AppTheme.secondaryText)
                                }.font(.subheadline).padding(16).frame(maxWidth: .infinity, minHeight: 56)
                                    .background(value(question) == choice.0 ? AppTheme.accent : AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(EditorialTheme.line))
                            }.buttonStyle(.plain)
                                .accessibilityAddTraits(value(question) == choice.0 ? .isSelected : [])
                        }
                        if index == questions.count - 1 {
                            DisclosureGroup("补充说明或睡眠（可选）") {
                                TextField("不适部位、训练中断或其他说明", text: $feedback.note, axis: .vertical).lineLimit(3...6).padding(.vertical, 10)
                                if stage == "morning" {
                                    Picker("训练后当晚睡眠", selection: $feedback.sleep) {
                                        Text("未知").tag("unknown"); Text("良好").tag("good"); Text("一般").tag("ordinary"); Text("较差").tag("poor")
                                    }
                                }
                            }.font(.subheadline)
                        }
                    }
                    if let error { CoachInlineError(message: error) }
                }.padding(24)
            }.sprintPage().navigationTitle(stage == "morning" ? "次晨恢复" : "练后补充")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("稍后", role: .cancel) { dismiss() } } }
                .safeAreaInset(edge: .bottom) {
                    if !notDue && !questions.isEmpty {
                        VStack(spacing: 7) {
                            Button { advance() } label: { EditorialPrimary(title: index == questions.count - 1 ? "保存反馈" : "下一步") }
                                .accessibilityIdentifier("反馈-下一步或保存")
                            if index > 0 { Button("上一步") { index -= 1 }.font(.caption).frame(minHeight: 44) }
                        }.buttonStyle(.plain).padding(.horizontal, 24).padding(.vertical, 10).background(EditorialTheme.paper)
                    }
                }
        }
    }
    private func feedbackIcon(_ question: CoachQuestion) -> String {
        switch question.key {
        case "pain": return "figure.arms.open"
        case "function": return "figure.walk"
        case "recovery": return "battery.100percent"
        case "quality": return "figure.strengthtraining.traditional"
        case "unit", "repsSide": return "scalemass"
        default: return "checklist"
        }
    }
    private func value(_ q: CoachQuestion) -> String {
        switch q.key {
        case "pain": return feedback.pain
        case "function": return feedback.function
        case "recovery": return feedback.recovery
        case "omission": return feedback.omission
        case "quality": return feedback.quality[q.observationID!] ?? "unknown"
        case "unit": return feedback.loadConventions[q.observationID!] ?? "unknown"
        case "repsSide": return feedback.repsSides[q.observationID!]?.rawValue ?? "unknown"
        default: return "unknown"
        }
    }
    private func setValue(_ value: String, _ q: CoachQuestion) {
        switch q.key {
        case "pain": feedback.pain = value
        case "function": feedback.function = value
        case "recovery": feedback.recovery = value
        case "omission": feedback.omission = value
        case "quality": feedback.quality[q.observationID!] = value
        case "unit": feedback.loadConventions[q.observationID!] = value
        case "repsSide": feedback.repsSides[q.observationID!] = MeasurementSide(rawValue: value) ?? .unknown
        default: break
        }
    }
    private func advance() {
        if index < questions.count - 1 { index += 1; return }
        do { try TrainingCoachService.saveFeedback(feedback, sessionID: review.sessionID, in: context); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}

struct CoachPlanItemSummary: View {
    let item: CoachPlanItem
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.exercise.displayTitle).font(.subheadline.bold()); Spacer(minLength: 6)
                Text(CoachPresentation.dose(item)).font(.caption.bold())
            }
            Text(CoachPresentation.load(item)).font(.subheadline)
            if let pattern = item.exercise.planPattern { Text(pattern.title).font(.caption) }
            if let first = item.exercise.plannedSets.first { Text(CoachPresentation.effort(first)).font(.caption).foregroundStyle(EditorialTheme.muted) }
            if !item.unitVerified { Text("器械或记重口径待核对").font(.caption).foregroundStyle(EditorialTheme.muted) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 15)
            .overlay(alignment: .bottom) { EditorialTheme.line.frame(height: 0.5) }
    }
}

struct TrainingCoachPlanView: View {
    let sessionID: UUID
    @Environment(\.modelContext) private var context
    @State private var draft: CoachDraft?
    @State private var rows: [TrainingCoachRecord] = []
    @State private var error: String?
    @State private var showDate = false
    @State private var date = Date.now.addingDays(2)
    @State private var dateSelection = Date.now.addingDays(2)
    @State private var dateExplicit = false
    @State private var editing: CoachPlanItem?
    @State private var confirmation: CoachConfirmation?
    @State private var showRecovery = false
    @State private var showCourseEditor = false
    @State private var source: CoachReview?
    @State private var reasons: [String] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SprintPageHeader(title: "下次计划", icon: "calendar.badge.plus", subtitle: draft?.title)
                Label(draft.map { "V\($0.revision) 草案" } ?? "待生成", systemImage: "pencil.line")
                    .font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 7)
                    .background(AppTheme.accent, in: Capsule())
                if let draft {
                    Text("\(draft.items.count)动作 · \(draft.items.reduce(0) { $0 + $1.exercise.plannedSets.count })个计划位置 · 热身另计")
                        .font(.caption).foregroundStyle(EditorialTheme.muted)
                    Button {
                        dateSelection = date
                        showDate = true
                    } label: {
                        EditorialRow(title: "训练日期", subtitle: draft.localDay ?? "尚未选择", icon: "calendar")
                    }.accessibilityIdentifier("计划-选择日期")
                    if let target = draft.targetContext, draft.method == Coach32Planner.methodVersion {
                        Coach32CourseSummary(day: target.day, input: target.input)
                        Button("编辑本日减量、替换与执行顺序") { showCourseEditor = true }
                            .accessibilityIdentifier("32组-编辑单课")
                    }
                    ForEach(draft.items) { item in
                        HStack(alignment: .top) {
                            Button { editing = item } label: { CoachPlanItemSummary(item: item) }.buttonStyle(.plain)
                                .accessibilityIdentifier("计划动作-\(item.exercise.displayName)")
                            ExerciseExplanationButton(exerciseID: item.exercise.catalogExerciseID, name: item.exercise.displayName,
                                equipment: item.exercise.equipment, lookupName: item.exercise.catalogName)
                        }
                        if let observation = source?.observations.first(where: { $0.exerciseID == item.id }) {
                            TrainingPlanHistoryComparison(history: .observed(observation,
                                date: source.flatMap { TrainingLocalDate.date($0.localDay, timeZone: .current) }),
                                plans: item.exercise.plannedSets, unit: item.exercise.volumeUnit,
                                exerciseName: item.exercise.displayName)
                        }
                    }
                    DisclosureGroup("依据、热身与当天调整") {
                        ForEach(draft.items) { item in
                            VStack(alignment: .leading, spacing: 7) {
                                Text(item.exercise.displayTitle).bold(); Text(item.reason); Text(item.warmup); Text(item.adjustment)
                            }.padding(.vertical, 8)
                        }
                        ForEach(draft.coverage, id: \.self) { Text($0).padding(.top, 6) }
                        Text("偏好 \(draft.preferenceCode) · 方法 \(draft.method)").font(.caption2)
                    }.font(.caption).foregroundStyle(EditorialTheme.muted)
                    if !reasons.isEmpty {
                        VStack(alignment: .leading, spacing: 6) { ForEach(reasons, id: \.self) { Text($0) } }
                            .font(.caption).foregroundStyle(EditorialTheme.muted)
                    }
                    Button { generate() } label: { EditorialRow(title: "更新草案", subtitle: "使用最新实际与反馈 · 保留旧版", icon: "arrow.clockwise") }
                } else {
                    Text("根据实际完成、可比负重与恢复编排，可逐项编辑。").font(.subheadline).foregroundStyle(EditorialTheme.muted).padding(.vertical, 20)
                    Button { generate() } label: { EditorialPrimary(title: "生成同类训练草案") }.accessibilityIdentifier("计划-生成草案")
                }
                if let source {
                    Button { showRecovery = true } label: {
                        EditorialRow(title: source.morning.supportsNormalDose ? "恢复反馈" : "补充次晨恢复", icon: "moon")
                    }
                }
                NavigationLink { TrainingReviewView(sessionID: sessionID, initialFeedbackStage: "after") } label: {
                    EditorialRow(title: "动作质量与训练反馈", subtitle: "只补缺项 · 沿用已有记录", icon: "text.bubble")
                }
                let previous = (try? TrainingCoachService.confirmations(rows: rows)) ?? []
                if !previous.isEmpty {
                    SprintSectionHeading(title: "已确认版本", icon: "checkmark.seal").padding(.top, 10)
                    ForEach(previous.reversed()) { item in
                        NavigationLink { CoachConfirmedPlanView(confirmation: item) } label: {
                            EditorialRow(title: "\(item.preview.packet.localDay) · V\(item.draft.revision)",
                                subtitle: TrainingCoachService.isCancelled(item, rows: rows) ? "未保存请求已取消" : ((try? TrainingCoachService.hasReceipt(item, rows: rows)) == true ? "已保存 · 完整快照保留" : "保存结果待核对"))
                        }
                    }
                }
                if let error { CoachInlineError(message: error) }
            }.padding(24)
        }.sprintPage().buttonStyle(.plain).navigationTitle("下一次计划").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                if draft != nil {
                    Button { prepare() } label: { EditorialPrimary(title: "审阅完整计划") }
                        .disabled(!reasons.isEmpty).opacity(reasons.isEmpty ? 1 : 0.45).accessibilityIdentifier("计划-审阅确认")
                        .padding(.horizontal, 24).padding(.vertical, 10).background(EditorialTheme.paper)
                }
            }
            .sheet(isPresented: $showDate) {
                NavigationStack {
                    ScrollView {
                        DatePicker("训练日期", selection: $dateSelection, in: Date.now.startOfDay..., displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .padding(AppTheme.pageMargin)
                    }
                    .sprintPage()
                    .navigationTitle("选择训练日期")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消", role: .cancel) { showDate = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("选定日期") { saveDate(dateSelection) }
                        }
                    }
                }
            }
            .sheet(item: $editing) { item in
                CoachPlanItemEditor(item: item) { updated in
                    guard var current = draft, let index = current.items.firstIndex(where: { $0.id == updated.id }) else { return }
                    current.items[index] = updated
                    do { draft = try TrainingCoachService.revise(current, in: context); load() }
                    catch { self.error = error.localizedDescription }
                }
            }
            .sheet(isPresented: $showCourseEditor) {
                if let current = draft, let target = current.targetContext {
                    NavigationStack {
                        Coach32CourseEditor(day: target.day, input: target.input) { day, reason in
                            var proposed = current
                            proposed.targetContext?.day = day
                            proposed.items = day.movements.map { movement in
                                if var item = current.items.first(where: { $0.id == movement.id }) {
                                    item.exercise = movement.exercise; return item
                                }
                                return CoachPlanItem(exercise: movement.exercise, reason: movement.reason, warmup: "热身后校准", adjustment: reason,
                                    unitVerified: movement.exercise.volumeUnit == .bodyweight, technical: movement.roles.contains("技术"), minimumSets: 1)
                            }
                            draft = try TrainingCoachService.revise(proposed, in: context)
                            load()
                        }
                        .sprintPage()
                    }
                }
            }
            .sheet(item: $confirmation, onDismiss: load) { item in CoachConfirmationView(confirmation: item) }
            .sheet(isPresented: $showRecovery, onDismiss: load) {
                if let source { TrainingCoachFeedbackView(review: source, stage: "morning") }
            }
            .task { load() }
    }
    private func load() {
        do {
            rows = try TrainingCoachService.records(sessionID: sessionID, in: context)
            draft = try TrainingCoachService.latestDraft(rows: rows)
            let target = draft?.localDay.flatMap { TrainingLocalDate.date($0, timeZone: .current) }
            source = try TrainingCoachService.review(sessionID: sessionID, preferenceDate: target ?? .now, in: context)
            if let target { date = target; dateExplicit = true }
            reasons = try draft.map { try TrainingCoachService.blockingReasons($0, in: context) } ?? []
            error = nil
        } catch { self.error = error.localizedDescription }
    }
    private func generate() {
        do { draft = try TrainingCoachService.makeDraft(sessionID: sessionID, date: dateExplicit ? date : nil, in: context); load() }
        catch { self.error = error.localizedDescription }
    }
    private func saveDate(_ selectedDate: Date) {
        date = selectedDate
        dateExplicit = true; showDate = false
        guard var current = draft else { return }
        if current.localDay == TrainingLocalDate.key(date) { return }
        current.localDay = TrainingLocalDate.key(date)
        do { draft = try TrainingCoachService.revise(current, in: context); load() }
        catch { self.error = error.localizedDescription }
    }
    private func prepare() {
        guard let draft else { return }
        do { confirmation = try TrainingCoachService.prepareConfirmation(draft, in: context); error = nil }
        catch { let message = error.localizedDescription; load(); self.error = message }
    }
}

struct CoachPlanItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: CoachPlanItem
    let onSave: (CoachPlanItem) -> Void
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("如每侧加片、不含杆 / 单手 / 同机显示", text: $item.exercise.loadGuidance, axis: .vertical)
                    Toggle("已核对同一器械与记重含义", isOn: $item.unitVerified)
                } header: {
                    Label("记重口径", systemImage: "scalemass")
                }
                Section {
                    if item.exercise.volumeUnit == .kilogram && !item.technical {
                        Picker("训练方式", selection: Binding(get: { item.exercise.planPattern ?? .fixed },
                            set: { item.exercise.planPattern = $0 })) {
                            ForEach(SetPlanPattern.allCases) { Text($0.title).tag($0) }
                        }
                        Text("逐组核对重量和目标；不自动换算器械档位。").font(.caption)
                    }
                    Stepper("\(item.exercise.plannedSets.count)组", value: Binding(get: { item.exercise.plannedSets.count }, set: { count in
                        while item.exercise.plannedSets.count < count { var set = item.exercise.plannedSets.last!; set.id = UUID(); item.exercise.plannedSets.append(set) }
                        while item.exercise.plannedSets.count > count { item.exercise.plannedSets.removeLast() }
                    }), in: 1...20)
                    if !item.technical && item.exercise.plannedSets.count < item.minimumSets {
                        TextField("说明本次减量原因", text: $item.exceptionReason, axis: .vertical)
                    }
                } header: {
                    Label("组数与减量", systemImage: "square.stack")
                }
                ForEach(item.exercise.plannedSets.indices, id: \.self) { index in
                    Section("第\(index + 1)组") {
                        if item.exercise.volumeUnit.recordsNumericLoad {
                            TextField("重量（原口径）", value: $item.exercise.plannedSets[index].weight, format: .number).keyboardType(.decimalPad)
                            Picker("重量侧别", selection: $item.exercise.plannedSets[index].weightSide) {
                                ForEach(MeasurementSide.allCases) { Text($0.title).tag($0) }
                            }
                        }
                        Picker("次数侧别", selection: $item.exercise.plannedSets[index].repsSide) {
                            ForEach(MeasurementSide.allCases) { Text($0.title).tag($0) }
                        }
                        Stepper("次数下限 \(target(index).repsLower)", value: targetBinding(index, \.repsLower), in: 1...200)
                        Stepper("次数上限 \(target(index).repsUpper)", value: targetBinding(index, \.repsUpper), in: 1...200)
                        TextField("技术或质量目标", text: Binding(get: { target(index).effortCue ?? "" }, set: { item.exercise.plannedSets[index].prescription?.effortCue = $0 }))
                        Stepper("休息下限 \(target(index).restLowerSeconds)秒", value: targetBinding(index, \.restLowerSeconds), in: 0...900, step: 15)
                        Stepper("休息上限 \(target(index).restUpperSeconds)秒", value: targetBinding(index, \.restUpperSeconds), in: 0...900, step: 15)
                    }
                }
                Section("依据与当天调整") { Text(item.reason); Text(item.warmup); Text(item.adjustment) }.font(.caption)
                if let error { Text(error).foregroundStyle(.red) }
            }.scrollContentBackground(.hidden).sprintPage().navigationTitle(item.exercise.displayTitle).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存新版本") {
                            guard !item.exercise.loadGuidance.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                  item.exercise.plannedSets.allSatisfy({ $0.weight.isFinite && $0.weight >= 0 && $0.prescription?.isValid == true }) else {
                                error = "请检查记重说明、次数与休息范围。"; return
                            }
                            onSave(item); dismiss()
                        }
                    }
                }
        }
    }
    private func target(_ index: Int) -> WorkoutSetPrescription { item.exercise.plannedSets[index].prescription! }
    private func targetBinding(_ index: Int, _ path: WritableKeyPath<WorkoutSetPrescription, Int>) -> Binding<Int> {
        Binding(get: { target(index)[keyPath: path] }, set: {
            item.exercise.plannedSets[index].prescription?[keyPath: path] = $0
            item.exercise.plannedSets[index].reps = target(index).repsLower
        })
    }
}

struct CoachFullPlan: View {
    let draft: CoachDraft
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SprintPageHeader(title: draft.title, icon: "list.clipboard", subtitle: "\(draft.localDay ?? "未选日期") · V\(draft.revision)")
            if let target = draft.targetContext, draft.method == Coach32Planner.methodVersion {
                Coach32CourseSummary(day: target.day, input: target.input)
            }
            ForEach(draft.items) { item in
                CoachPlanItemSummary(item: item)
                Text(item.exercise.loadGuidance).font(.caption).foregroundStyle(EditorialTheme.muted)
                ForEach(Array(item.exercise.plannedSets.enumerated()), id: \.element.id) { index, set in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("第\(index + 1)组 · \(CoachPresentation.setLoad(set, item: item)) · \(set.weightSide.title)")
                        Text("\(set.prescription?.repsLower ?? set.reps)–\(set.prescription?.repsUpper ?? set.reps) · \(set.repsSide.title) · \(CoachPresentation.effort(set))")
                    }.font(.caption).padding(.vertical, 4)
                }
                DisclosureGroup("依据、热身与调整") { Text(item.reason); Text(item.warmup); Text(item.adjustment) }.font(.caption)
            }
            Text("偏好 \(draft.preferenceCode) · 热身另计").font(.caption2).foregroundStyle(EditorialTheme.muted)
        }
    }
}

struct CoachConfirmationView: View {
    let confirmation: CoachConfirmation
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var reviewed = false
    @State private var saving = false
    @State private var saved = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if saved {
                        SprintPageHeader(title: "已安排", icon: "checkmark.circle", subtitle: confirmation.preview.packet.localDay)
                        Text("完整版本已保存并核对，原始训练和旧安排保留。").font(.subheadline)
                        Button("完成") { dismiss() }.frame(minHeight: 44)
                    } else {
                        CoachFullPlan(draft: confirmation.draft)
                        Toggle("已核对这版动作、重量、组次、计量口径和日期", isOn: $reviewed)
                            .font(.subheadline).accessibilityIdentifier("确认-核对完整计划")
                    }
                    if let error { CoachInlineError(message: error) }
                }.padding(24)
            }.sprintPage().navigationTitle("确认完整计划").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(saved ? "关闭" : "返回") { dismiss() } } }
                .safeAreaInset(edge: .bottom) {
                    if !saved {
                        Button {
                            saving = true
                            defer { saving = false }
                            do { _ = try TrainingCoachService.confirm(confirmation, in: context); saved = true; error = nil }
                            catch { self.error = error.localizedDescription }
                        } label: { EditorialPrimary(title: saving ? "正在保存…" : "确认并安排") }
                            .disabled(!reviewed || saving).opacity(reviewed ? 1 : 0.45)
                            .accessibilityIdentifier("确认-保存安排")
                            .padding(.horizontal, 24).padding(.vertical, 10).background(EditorialTheme.paper)
                    }
                }
        }
    }
}

struct CoachConfirmedPlanView: View {
    let confirmation: CoachConfirmation
    @Environment(\.modelContext) private var context
    @State private var status = "已确认 · 正在核对保存结果"
    @State private var error: String?
    @State private var absent = false
    @State private var cancelled = false
    @State private var saved = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Label(status, systemImage: "lock.shield").font(.subheadline.bold()).padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading).background(AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityIdentifier("确认快照-保存状态")
                CoachFullPlan(draft: confirmation.draft)
                if !saved && !cancelled {
                    Button { check() } label: { EditorialPrimary(title: "检查同一请求的保存结果") }
                    if absent {
                        Button("继续保存这个确认版本") {
                            do { _ = try TrainingCoachService.confirm(confirmation, in: context); check() }
                            catch { self.error = error.localizedDescription }
                        }.frame(minHeight: 44)
                        Button("取消这次未保存请求") {
                            do { try TrainingCoachService.cancelUnwritten(confirmation, in: context); check() }
                            catch { self.error = error.localizedDescription }
                        }.frame(minHeight: 44)
                    }
                }
                if let error { CoachInlineError(message: error) }
            }.padding(24)
        }.sprintPage().navigationTitle("已确认版本 · 只读").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar).buttonStyle(.plain).task { check() }
    }
    private func check() {
        do {
            let rows = try TrainingCoachService.records(sessionID: confirmation.draft.sessionID, in: context)
            cancelled = TrainingCoachService.isCancelled(confirmation, rows: rows)
            if cancelled { status = "未保存请求已取消 · 原确认快照保留"; return }
            if try TrainingCoachService.reconcile(confirmation, in: context) != nil {
                status = "已保存安排 · 完整确认快照"; saved = true; absent = false
            } else { status = "暂未找到原安排 · 不重复创建"; absent = true }
            error = nil
        } catch { self.error = error.localizedDescription; status = "保存结果待核对" }
    }
}

struct CoachWeekView: View {
    private enum InputField: Hashable {
        case newExceptionReason, newCoreExceptionReason, confirmedExceptionReason, coreExceptionReason, customDay(Int)
    }
    private enum Destination: Hashable {
        case day(String), issues, exceptions, history, details, bodyAndFeedback, schedule(String), weekSchedule([String])
    }
    @Environment(\.modelContext) private var context
    @Query(sort: \TrainingCoachRecord.createdAt, order: .reverse) private var records: [TrainingCoachRecord]
    @Query private var scheduledWorkouts: [ScheduledWorkout]
    @Query private var preferenceRevisions: [TrainingPreferenceRevision]
    @Query private var programWorkoutLinks: [ProgramWorkoutLink]
    @Query private var programRevisions: [TrainingProgramRevision]
    @Query private var exercises: [Exercise]
    @Query private var bodyCheckIns: [DailyBodyCheckIn]
    @State private var start = Date.now
    @State private var flow: CoachWeekFlow = .setup
    @State private var adjustingWeekStart: String?
    @State private var destination: Destination?
    @State private var didLoad = false
    @State private var error: String?
    @State private var lowerChainWeek = false
    @State private var customWeek = false
    @State private var newCoreException = false
    @State private var newCoreExceptionReason = ""
    @State private var reviewedCoreException = false
    @State private var coreExceptionReason = ""
    @State private var customKinds: [CoachWeekDayKind] = [.strength, .strength, .cardio, .strength, .strength, .rest, .rest]
    @State private var customFocus = ["胸", "背", "跳绳", "腿", "肩", "休息", "休息"]
    @State private var exceptionReason = ""
    @State private var preferenceSummary: [String] = []
    @State private var ruleNotice: String?
    @FocusState private var focusedInput: InputField?
    private let pendingStore = CoachWeekPendingRequestStore()

    private var draft: CoachWeekDraft? { flow.draft }

    private var scheduledOverview: CoachWeekScheduledOverview? {
        guard case .setup = flow else { return nil }
        let days = selectedWeekDays
        guard days.count == 7, days.first != adjustingWeekStart else { return nil }
        let preferences = days.compactMap { day in
            TrainingLocalDate.date(day).flatMap { TrainingPreferenceService.effective(preferenceRevisions, on: $0)?.snapshot }
        }
        let jumpRopeIDs = Set(scheduledWorkouts.filter { schedule in
            days.contains(TrainingScheduleDate.localDay(schedule))
                && TrainingDateMenuService.isJumpRope(schedule, links: programWorkoutLinks, revisions: programRevisions, exercises: exercises)
        }.map(\.id))
        return CoachWeekScheduledOverview(days: days, preferences: preferences, schedules: scheduledWorkouts,
                                         jumpRopeScheduleIDs: jumpRopeIDs)
    }

    var body: some View {
        let overview = scheduledOverview
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                flowHeader(overview)
                if overview == nil, let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline).foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading).cardSurface()
                        .accessibilityIdentifier("周计划-错误")
                }
                switch flow {
                case .setup:
                    if overview == nil { setupContent } else { chooseWeek }
                case .preview(let draft): previewContent(draft)
                case .finalReview(let review): finalReviewContent(review)
                case .checkingOriginalRequest(let original): recoveryContent(original)
                case .saved(let request): savedContent(request)
                }
            }
            .padding(20)
        }
        .sprintPage()
        .safeAreaInset(edge: .bottom, spacing: 0) { primaryAction(overview) }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("周计划")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { destination = .history } label: { Image(systemName: "clock.arrow.circlepath") }
                    .accessibilityLabel("草案与历史")
                    .accessibilityIdentifier("周计划-历史")
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { focusedInput = nil }
                    .accessibilityIdentifier("整周教练-收起键盘")
            }
        }
        .navigationDestination(item: $destination) { target in secondaryDestination(target) }
        .onChange(of: start) { _, _ in
            newCoreException = false; newCoreExceptionReason = ""; loadPreferenceSummary()
        }
        .onChange(of: selectedWeekDays.first) { _, week in
            if adjustingWeekStart != week { adjustingWeekStart = nil }
        }
        .onChange(of: customKinds) { _, _ in newCoreException = false; newCoreExceptionReason = "" }
        .onChange(of: customFocus) { _, _ in newCoreException = false; newCoreExceptionReason = "" }
        .onChange(of: draft?.id) { _, _ in reviewedCoreException = false; coreExceptionReason = "" }
        .onAppear { loadInitialState() }
    }

    private func flowHeader(_ overview: CoachWeekScheduledOverview?) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            if let overview {
                Text("本周已排好").font(.largeTitle.bold())
                    .accessibilityIdentifier("周计划-已排好")
                Text("\(overview.retainedCount) 节课已保留").font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityIdentifier("周计划-已保留课次")
            } else {
                Text(stepTitle).font(.caption.weight(.semibold)).foregroundStyle(AppTheme.secondaryText)
                Text(headline).font(.largeTitle.bold()).fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("周计划-流程标题")
    }

    private var stepTitle: String {
        switch flow {
        case .setup: return "1 / 3 · 选择本周"
        case .preview: return "2 / 3 · 七日预览"
        case .finalReview: return "3 / 3 · 完整确认"
        case .checkingOriginalRequest: return "保存结果待核对"
        case .saved: return "已保存"
        }
    }

    private var headline: String {
        switch flow {
        case .setup: return "安排好这一周"
        case .preview: return "先看看，再调整"
        case .finalReview: return "确认完整的七天"
        case .checkingOriginalRequest: return "核对保存结果"
        case .saved: return "这周已安排好"
        }
    }

    private var subtitle: String {
        switch flow {
        case .setup: return "沿用已生效的训练偏好，生成后逐日查看。"
        case .preview: return "点开一天看动作与逐组目标。此时仍是草案。"
        case .finalReview: return "请核对全部安排和相关体感，明确确认后才保存。"
        case .checkingOriginalRequest: return "上次保存结果尚未确定。请先核对，再安排新的一周。"
        case .saved: return "已经加入日程。打开当天安排，即可开始训练。"
        }
    }

    private var setupContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            chooseWeek
            VStack(alignment: .leading, spacing: 12) {
                Label("沿用你的训练偏好", systemImage: "checkmark.seal").font(.headline)
                if preferenceSummary.isEmpty {
                    Text("生效偏好待核对，生成时会重新读取。")
                } else {
                    ForEach(preferenceSummary, id: \.self) { Text($0).font(.subheadline) }
                }
                Text("本周已有安排和实际记录会保留。")
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
            }.cardSurface()
            DisclosureGroup {
                setupAdjustments.padding(.top, 12)
            } label: {
                Label("本周调整（可选）", systemImage: "slider.horizontal.3").font(.headline)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("周计划-本周调整")
            .cardSurface()
            Label("生成和编辑只保存草案，不创建正式日程。", systemImage: "pencil.line")
                .font(.footnote).foregroundStyle(AppTheme.secondaryText)
        }
    }

    private var chooseWeek: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("选择一周", systemImage: "calendar").font(.headline)
            DatePicker("开始日期", selection: $start, displayedComponents: .date)
                .accessibilityIdentifier("周计划-选周")
            Text("\(selectedWeekRange) · 从周一开始")
                .font(.subheadline.weight(.medium))
        }.cardSurface()
    }

    private var selectedWeekDays: [String] {
        var calendar = Calendar(identifier: .iso8601); calendar.timeZone = .current
        guard let monday = calendar.dateInterval(of: .weekOfYear, for: start)?.start else { return [] }
        return CoachWeekService.dateKeys(start: monday, zone: .current)
    }

    private var selectedWeekRange: String {
        let days = selectedWeekDays
        guard let first = days.first, let last = days.last else { return "日期待核" }
        return "\(first) 至 \(last)"
    }

    private var setupAdjustments: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle("本周前链／后链／综合专项", isOn: $lowerChainWeek)
                .onChange(of: lowerChainWeek) { _, enabled in
                    if enabled { customWeek = false }
                    newCoreException = false; newCoreExceptionReason = ""
                }
            Toggle("本周自定七日目标例外", isOn: $customWeek)
                .onChange(of: customWeek) { _, enabled in
                    if enabled { lowerChainWeek = false }
                    newCoreException = false; newCoreExceptionReason = ""
                }
            if lowerChainWeek || customWeek {
                TextField("本周例外原因", text: $exceptionReason, axis: .vertical)
                    .focused($focusedInput, equals: .newExceptionReason).textFieldStyle(.roundedBorder)
            }
            if lowerChainWeek {
                Text("仅对所选七日有效：周一前链、周三后链、周五综合、周二及周六跳绳，周四及周日休息。含周六跳绳，到期不续排。")
                    .font(.footnote).foregroundStyle(AppTheme.secondaryText)
            }
            if customWeek {
                Text("仅适用本周。默认周末休息，可逐日修改，不修改长期偏好。")
                    .font(.footnote)
                Button("仅本周加入周六跳绳和周日Zone 2") {
                    customKinds[5] = .cardio; customFocus[5] = "跳绳"
                    customKinds[6] = .cardio; customFocus[6] = "Zone 2"
                }.buttonStyle(.bordered)
                ForEach(0..<7, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 7) {
                        Text(["周一", "周二", "周三", "周四", "周五", "周六", "周日"][index]).font(.subheadline.bold())
                        Picker("类型", selection: $customKinds[index]) {
                            Text("力量").tag(CoachWeekDayKind.strength)
                            Text("有氧").tag(CoachWeekDayKind.cardio)
                            Text("休息").tag(CoachWeekDayKind.rest)
                        }.pickerStyle(.segmented)
                        if customKinds[index] != .rest {
                            TextField("主肌群／跳绳／Zone 2", text: $customFocus[index])
                                .focused($focusedInput, equals: .customDay(index)).textFieldStyle(.roundedBorder)
                        }
                    }
                }
            }
            Divider()
            Toggle("仅本周允许腹部少于4个动作", isOn: $newCoreException)
                .accessibilityIdentifier("整周教练-生成时腹部例外")
            if newCoreException {
                TextField("生成时腹部例外原因", text: $newCoreExceptionReason, axis: .vertical)
                    .focused($focusedInput, equals: .newCoreExceptionReason).textFieldStyle(.roundedBorder)
                Text("仅处理腹部目标，力量与有氧缺额继续分别保留。")
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
            }
        }.toggleStyle(.switch)
    }

    private func previewContent(_ draft: CoachWeekDraft) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            weekSummary(draft)
            if !canConfirm(draft) {
                Button { destination = .issues } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(AppTheme.orange)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("还有 \(CoachWeekIssue.presented(in: draft).count) 项需要处理").font(.headline)
                            Text("点此查看缺项与具体处理入口。解决后才能确认保存。")
                                .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                    }.cardSurface()
                }.buttonStyle(.plain).accessibilityIdentifier("周计划-问题入口")
            }
            sevenDays(draft)
            Button { destination = .exceptions } label: {
                EditorialRow(title: "调整本周目标或腹部例外", icon: "slider.horizontal.3")
            }.buttonStyle(.plain).accessibilityIdentifier("周计划-例外入口")
            Button { destination = .bodyAndFeedback } label: {
                EditorialRow(title: "身体打卡与训练反馈", icon: "heart.text.square")
            }.buttonStyle(.plain)
            Button { destination = .details } label: {
                EditorialRow(title: "编排依据与版本详情", icon: "doc.text.magnifyingglass")
            }.buttonStyle(.plain).accessibilityIdentifier("周计划-详情")
        }.accessibilityElement(children: .contain).accessibilityIdentifier("周计划-预览")
    }

    private func weekSummary(_ draft: CoachWeekDraft) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(draft.days.first?.localDay ?? draft.input.startDay) 至 \(draft.days.last?.localDay ?? "")")
                .font(.headline)
            let preserved = draft.days.filter { $0.kind == .preserved }.count
            Text("\(draft.days.count) 天安排\(preserved > 0 ? " · \(preserved) 天保留原安排" : "")")
                .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
            Text("当前草案版本：第\(draft.revision)版")
                .font(.caption).foregroundStyle(AppTheme.secondaryText)
                .accessibilityIdentifier("周计划-草案版本")
            if let exception = draft.input.exception {
                Text("本周例外 \(exception.startDay) 至 \(exception.endDay)：\(exception.reason)；到期不续排。")
                    .font(.footnote)
            }
            if let core = draft.input.coreException {
                Text("本周腹部例外：\(core.reason)；长期目标不变。")
                    .font(.footnote).foregroundStyle(AppTheme.orange)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).cardSurface()
    }

    private func sevenDays(_ draft: CoachWeekDraft) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("七日安排").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ForEach(draft.days) { day in
                Button { destination = .day(day.localDay) } label: { dayCard(day) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("整周教练-日期-\(day.localDay)")
            }
        }
    }

    private func dayCard(_ day: CoachWeekDay) -> some View {
        let info = CoachWeekDayPresentation(day: day)
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 7) {
                Text(shortDay(day.localDay)).font(.caption.weight(.medium))
                Image(systemName: info.symbol).font(.title3)
            }
            .frame(width: 44).padding(.vertical, 12)
            .background(day.kind == .rest ? AppTheme.elevatedSurface : AppTheme.accentSoft,
                        in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(day.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                }
                Text(day.localDay).font(.caption).foregroundStyle(AppTheme.secondaryText)
                Text(day.focus.isEmpty ? day.kind.title : day.focus).font(.subheadline)
                Text(info.dose).font(.caption).foregroundStyle(AppTheme.secondaryText)
                Text(info.time).font(.caption).foregroundStyle(AppTheme.secondaryText)
                Text(info.status).font(.caption.weight(.semibold))
                    .foregroundStyle(day.blockers.isEmpty ? AppTheme.secondaryText : AppTheme.orange)
                if day.kind == .preserved {
                    ForEach(day.existing) { item in
                        Text("\(item.title) · \(CoachWeekDayPresentation.status(item.status))")
                            .font(.caption)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }

    private func shortDay(_ key: String) -> String {
        guard let date = TrainingLocalDate.date(key, timeZone: .current) else { return key }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "zh_CN"); formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }

    private func finalReviewContent(_ review: CoachWeekReview) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            weekSummary(review.draft)
            Text("以下是本次要保存的完整七日版本。点开任一天可核对完整逐组处方。")
                .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
            sevenDays(review.draft)
            if !review.draft.edits.isEmpty { editsContent(review.draft) }
            bodyAndFeedbackContent(review.draft)
            VStack(alignment: .leading, spacing: 16) {
                Toggle("我已逐日审阅全部七日，包括保留安排、有氧、缺项、逐组目标和本人修改", isOn: consentBinding(body: false))
                    .accessibilityIdentifier("整周教练-完整审阅")
                if !relevantBodyReports(review.draft).isEmpty {
                    Toggle("我已核对以上具体体感；若有疼痛、功能受限或恢复差，先补训练反馈并重新生成", isOn: consentBinding(body: true))
                        .accessibilityIdentifier("整周教练-体感核对")
                }
                Text("只确认当前显示的版本。调整并保存新版后，需要重新完整审阅。")
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
            }.toggleStyle(.switch).cardSurface()
            if !canConfirm(review.draft) {
                Text("当前有缺项或规则阻断；先修改并重新验证。")
                    .foregroundStyle(.red)
                Button("查看需要处理的问题") { destination = .issues }
            }
            Button("查看编排依据与版本详情") { destination = .details }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("周计划-完整确认")
    }

    private func consentBinding(body: Bool) -> Binding<Bool> {
        let expectedID = draft?.id
        return Binding(get: {
            guard case .finalReview(let review) = flow, review.draft.id == expectedID else { return false }
            return body ? review.reviewedBodyReports : review.reviewedAllDays
        }, set: { value in
            guard case .finalReview(var review) = flow, review.draft.id == expectedID else { return }
            if body { review.reviewedBodyReports = value } else { review.reviewedAllDays = value }
            flow = .finalReview(review)
        })
    }

    private func primaryAction(_ overview: CoachWeekScheduledOverview?) -> some View {
        VStack(spacing: 9) {
            switch flow {
            case .setup:
                if let overview {
                    primaryButton("查看训练日程", id: "周计划-查看本周日程") { destination = .weekSchedule(overview.days) }
                    Button("补排或调整") { adjustingWeekStart = overview.days.first; error = nil }
                        .font(.subheadline)
                        .accessibilityIdentifier("周计划-补排或调整")
                } else {
                    Text("先生成草案，确认前不会写入日程。")
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                    primaryButton("生成周计划", id: "整周教练-生成") { focusedInput = nil; generate() }
                }
            case .preview(let draft):
                if canConfirm(draft) {
                    primaryButton("审阅并确认这周", id: "周计划-前往确认") { flow = .finalReview(CoachWeekReview(draft: draft)) }
                } else {
                    primaryButton("处理 \(CoachWeekIssue.presented(in: draft).count) 项问题", id: "周计划-处理问题") { destination = .issues }
                }
                Button("重新选择本周") { returnToSetup() }.font(.subheadline)
            case .finalReview(let review):
                Text(!canConfirm(review.draft) ? "仍有未解决问题，暂不能保存。" : "明确确认后，才会写入正式七日日程。")
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
                primaryButton("确认加入日程", id: "整周教练-确认",
                    disabled: !canConfirm(review.draft) || !review.permitsSubmission(of: review.draft.id,
                        needsBodyReview: !relevantBodyReports(review.draft).isEmpty)) { confirm() }
                Button("返回七日预览") { flow = .preview(review.draft) }.font(.subheadline)
            case .checkingOriginalRequest(let original):
                switch original {
                case .available(let request, _):
                    primaryButton("核对保存结果", id: "周计划-恢复原请求") { recover(request) }
                case .unreadable:
                    primaryButton("重新读取本机请求", id: "周计划-重读请求") { restorePendingRequest() }
                }
            case .saved(let request):
                primaryButton("查看已保存日程", id: "周计划-查看日程") {
                    destination = .schedule(request.draft.days.first?.localDay ?? request.draft.input.startDay)
                }
                Button("安排另一周") { returnToSetup() }.font(.subheadline)
            }
        }
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .background(AppTheme.background.shadow(color: .black.opacity(0.07), radius: 12, y: -4))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("周计划-底部操作")
    }

    private func primaryButton(_ title: String, id: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 48).padding(.vertical, 5)
                .foregroundStyle(disabled ? AppTheme.secondaryText : AppTheme.ink)
                .background(disabled ? AppTheme.elevatedSurface : AppTheme.accent,
                            in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain).disabled(disabled).accessibilityIdentifier(id)
    }

    private func recoveryContent(_ original: CoachWeekOriginalRequest) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            switch original {
            case .unreadable(let message):
                Label(message, systemImage: "externaldrive.badge.exclamationmark")
                    .foregroundStyle(.red).cardSurface()
                Text("请求文件读取失败不能视作没有请求。请保留原文件，恢复读取后继续核对。")
                    .font(.subheadline)
            case .available(let request, let safelyAbsent):
                weekSummary(request.draft)
                Label("保存结果尚未核清，请继续核对这个原请求。", systemImage: "arrow.triangle.2.circlepath")
                    .font(.headline).cardSurface()
                sevenDays(request.draft)
                Button("查看原请求与编排依据") { destination = .details }
                if safelyAbsent {
                    Text("云同步已关闭，本机新鲜独立审计未发现原请求或成员写入。取消时会再次审计。")
                        .font(.footnote).foregroundStyle(AppTheme.secondaryText)
                    Button("取消本机未发现写入的原请求，重新生成") { cancelSafelyAbsentRequest(request) }
                        .buttonStyle(.bordered).accessibilityIdentifier("周计划-安全取消原请求")
                }
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("周计划-核对原请求")
    }

    private func savedContent(_ request: CoachWeekConfirmation) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Label("这一周已加入日程", systemImage: "checkmark.circle.fill")
                .font(.headline).foregroundStyle(AppTheme.ink).cardSurface()
                .accessibilityIdentifier("周计划-保存成功")
            Text("已核对本次保存结果，没有重复创建日程。")
                .font(.caption).foregroundStyle(AppTheme.secondaryText)
                .accessibilityIdentifier("周计划-保存结果核对")
            weekSummary(request.draft)
            ForEach(request.draft.days) { day in
                Button { destination = .schedule(day.localDay) } label: {
                    EditorialRow(title: "\(day.localDay) · \(day.title)", subtitle: "打开当天训练日程", icon: "calendar")
                }.buttonStyle(.plain)
            }
            Button("再次核对保存结果") { recover(request) }
                .accessibilityIdentifier("周计划-重新核对保存")
            NavigationLink("查看本周计划与训练回顾") {
                CoachWeekOutcomeReviewView(confirmation: request)
            }
            savedCardioLinks(request)
            Button("查看编排依据与版本详情") { destination = .details }
        }
    }

    @ViewBuilder
    private func secondaryDestination(_ target: Destination) -> some View {
        switch target {
        case .day(let date):
            if let draft, let day = draft.days.first(where: { $0.localDay == date }) {
                if day.coach32 != nil {
                    Coach32CourseEditor(day: day, input: draft.input, canEdit: flow.allowsEditing,
                        saveGoal: { kind, focus, reason in
                            _ = try revise(draftID: draft.id, day: day, kind: kind, focus: focus, reason: reason)
                        }) { updated, reason in
                            _ = try reviseMovements(draftID: draft.id, day: day, movements: updated.movements,
                                reason: reason, contract: updated.coach32)
                        }
                        .id("\(draft.id.uuidString)-\(date)")
                        .legacyTrainingScreen()
                } else {
                CoachWeekDayEditor(day: day, catalog: draft.input.catalog, canEdit: flow.allowsEditing,
                    saveGoal: { kind, focus, reason in
                        try revise(draftID: draft.id, day: day, kind: kind, focus: focus, reason: reason)
                    }, saveMovements: { movements, reason in
                        try reviseMovements(draftID: draft.id, day: day, movements: movements, reason: reason)
                    }, saveZone2: { id, reason in
                        try reviseZone2(draftID: draft.id, day: day, exerciseID: id, reason: reason)
                    }, savePreserved: { existingID, kind, focus, reason in
                        try reviewPreserved(draftID: draft.id, day: day, existingID: existingID, kind: kind, focus: focus, reason: reason)
                    })
                    .id("\(draft.id.uuidString)-\(date)")
                    .legacyTrainingScreen()
                }
            }
        case .schedule(let date): TrainingDateMenuView(localDay: date)
        case .weekSchedule(let days): ScheduleView(weekDays: days)
        case .history: historyContent
        case .issues:
            if let draft { issuesContent(draft) }
        case .exceptions:
            if let draft {
                Form { exceptionContent(draft) }
                    .navigationTitle("本周目标调整").legacyTrainingScreen()
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            Spacer()
                            Button("完成") {
                                focusedInput = nil
                                KeyboardDismissal.dismiss()
                            }
                        }
                    }
            }
        case .details:
            if let draft { detailsContent(draft) }
        case .bodyAndFeedback:
            if let draft {
                ScrollView { bodyAndFeedbackContent(draft).padding(20) }
                    .navigationTitle("身体与反馈").legacyTrainingScreen()
            }
        }
    }

    private func issuesContent(_ draft: CoachWeekDraft) -> some View {
        let issues = CoachWeekIssue.presented(in: draft)
        return List {
            Section("需要处理的问题") {
                Text("当前有缺项或规则阻断；先修改并重新验证。")
                    .foregroundStyle(.red)
                ForEach(Array(issues.enumerated()), id: \.offset) { index, issue in
                    switch issue {
                    case .week(let message):
                        VStack(alignment: .leading, spacing: 8) {
                            Text(message).font(.headline)
                            NavigationLink("查看相关日期并调整") {
                                List(draft.days) { day in
                                    Button { destination = .day(day.localDay) } label: {
                                        EditorialRow(title: day.title, subtitle: day.localDay)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .sprintPage()
                                .navigationTitle("选择要调整的一天")
                            }
                            Button("核对本周目标与腹部例外") { destination = .exceptions }
                                .disabled(!flow.allowsEditing)
                        }.padding(.vertical, 5)
                            .accessibilityIdentifier("周计划-周级问题-\(index)")
                    case .day(let localDay, let title, let message):
                        Button { destination = .day(localDay) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(localDay) · \(title)").font(.headline)
                                Text(message).font(.subheadline)
                                Label("打开当天处理", systemImage: "arrow.right").font(.caption.bold())
                            }.padding(.vertical, 5)
                        }.accessibilityIdentifier("周计划-问题日期-\(localDay)")
                    }
                }
            }
            Section("核对来源") {
                Button("打开本人身体打卡与训练反馈") { destination = .bodyAndFeedback }
                Button("查看原始编排依据与来源缺口") { destination = .details }
            }
        }.navigationTitle("处理本周问题").legacyTrainingScreen()
    }

    @ViewBuilder
    private func exceptionContent(_ draft: CoachWeekDraft) -> some View {
        Section("本周腹部目标") {
            TextField("本周腹部例外原因", text: $coreExceptionReason, axis: .vertical)
                .focused($focusedInput, equals: .coreExceptionReason)
            Toggle("本人确认本周腹部可少于4个动作", isOn: $reviewedCoreException)
                .accessibilityIdentifier("整周教练-确认本周腹部例外")
            Button("仅确认本周腹部例外") { confirmCurrentCoreException(draft) }
                .disabled(!reviewedCoreException || coreExceptionReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !flow.allowsEditing)
            Text("只处理本周腹部目标，力量与有氧缺额继续分别保留。")
                .font(.caption).foregroundStyle(AppTheme.secondaryText)
        }
        Section("当前七日目标例外") {
            TextField(draft.input.exception == nil ? "本周目标例外原因" : "重新确认本周目标原因", text: $exceptionReason, axis: .vertical)
                .focused($focusedInput, equals: .confirmedExceptionReason)
            Text("确认当前七日目标会同时采用显示的力量、跳绳和 Zone 2 次数。")
                .font(.caption)
            Button(draft.input.exception == nil ? "将当前七日目标确认为仅本周例外" : "重新确认当前七日为仅本周新例外") {
                confirmCurrentWeekException(draft)
            }.disabled(exceptionReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !flow.allowsEditing)
            Text("先核对原始来源，保留已编辑的逐组处方，生成新来源并重验整周。旧版保留，正式日程仍须完整确认。")
                .font(.caption).foregroundStyle(AppTheme.secondaryText)
        }
        if let error { Section { Text(error).foregroundStyle(.red) } }
    }

    private func bodyAndFeedbackContent(_ draft: CoachWeekDraft) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("相关身体打卡与训练反馈").font(.headline)
            let reports = relevantBodyReports(draft)
            let signals = relevantRecoverySignals(draft)
            if reports.isEmpty && signals.isEmpty {
                Text("本次来源中没有需单独审阅的体感原文。这不代表恢复正常。")
                    .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
            }
            ForEach(reports, id: \.id) { report in
                VStack(alignment: .leading, spacing: 8) {
                    Text(report.localDay).font(.subheadline.bold())
                    Text("说明：\(report.note.isEmpty ? "未写说明" : report.note)\(report.hasBodyMarkers ? "；另有身体标记" : "")")
                    Text("原记录未结构化，不能解释为恢复正常或具体诊断。")
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                    if let row = bodyCheckIns.first(where: { $0.id == report.id }) {
                        NavigationLink("打开本人原始身体打卡") {
                            DailyBodyCheckInEditor(checkIn: row, date: row.date)
                        }
                    } else {
                        Text("原始打卡当前不可读取，请重新生成核对来源。")
                            .foregroundStyle(AppTheme.orange)
                    }
                }.cardSurface()
            }
            ForEach(signals, id: \.id) { signal in
                NavigationLink("\(signal.trainingDay) · 打开原场次训练反馈") {
                    TrainingReviewView(sessionID: signal.sessionID)
                }.buttonStyle(.bordered)
            }
            if !signals.isEmpty {
                Text("明确异常仍由原规则阻断。修改反馈后须重新生成。")
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
            }
        }
    }

    private func editsContent(_ draft: CoachWeekDraft) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("本人修改与原草案差异").font(.headline)
            ForEach(draft.edits) { edit in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(edit.day) · \(edit.field)").font(.subheadline.bold())
                    Text("原：\(edit.before)")
                    Text("改：\(edit.after)")
                    Text("原因：\(edit.reason)")
                }.font(.caption).cardSurface()
            }
        }
    }

    private func detailsContent(_ draft: CoachWeekDraft) -> some View {
        List {
            Section("来源与冻结版本") {
                Text("当前草案版本：第\(draft.revision)版")
                Text("方法 \(draft.input.methodVersion) · 规则 \(draft.input.personalRuleVersion)")
                Text("项目编排来源：\(draft.input.sourceRuleVersions?.joined(separator: "、") ?? "来源版本待核")；适用起日 \(draft.input.supportedFromDay ?? "待核")。这些不是 App 偏好版本。")
                Text("原始来源：\(draft.input.startDay) · \(draft.sourceFingerprint)")
                Text("草案根 \(draft.rootID.uuidString)\(draft.parentDraftID.map { "；继承原草案 " + $0.uuidString } ?? "")")
                ForEach(draft.input.preferences) { preference in
                    Text("\(preference.localDay) App生效偏好：\(preference.code ?? "缺失，待核")")
                }
                ForEach(draft.input.recovery, id: \.self) { Text("已记录恢复背景：" + $0) }
                ForEach(draft.input.unknowns, id: \.self) { Text("来源缺口：" + $0) }
            }.font(.caption)
            if !draft.edits.isEmpty { Section { editsContent(draft) } }
            if let retained = draft.input.retainedReviews, !retained.isEmpty {
                Section("本人核对的保留安排") {
                    ForEach(retained) { review in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(review.localDay) · 原安排 \(review.existingID.uuidString)")
                            Text("本周目标：\(review.kind.title) · \(review.focus)")
                            Text("本人核对原因：\(review.reason)")
                            Text("原来源摘要：\(review.sourceDigest)；不改原始记录。")
                        }.font(.caption)
                    }
                }
            }
            if let exception = draft.input.exception {
                Section("本周例外") { Text("\(exception.startDay) 至 \(exception.endDay)：\(exception.reason)；到期不续排。") }
            }
            if let core = draft.input.coreException {
                Section("本周腹部例外") { Text("\(core.startDay) 至 \(core.endDay)：\(core.reason)；长期目标不变。") }
            }
            Section("规则变化候选与回放") {
                if draft.ruleCandidates.isEmpty { Text(ruleNotice ?? "当前没有可生效的规则变化候选。") }
                ForEach(draft.ruleCandidates) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.originalRule + " → " + item.proposedChange)
                        Text("回放：" + item.replayResult)
                        Text("状态：" + item.status + "；长期偏好仍需本人另行确认")
                        ForEach(item.evidence, id: \.self) { Text("依据：" + $0) }
                        ForEach(item.unknowns, id: \.self) { Text("未知：" + $0) }
                        if item.executableVersion != nil {
                            Button("本人确认该规则版本生效") { activate(item, draft: draft) }
                                .disabled(!flow.allowsEditing)
                                .accessibilityIdentifier("整周教练-规则生效-\(item.id.uuidString)")
                        } else { Text("未通过可执行回放，仅保留人工差异。") }
                    }.font(.caption)
                }
                if !draft.ruleCandidates.isEmpty {
                    if let ruleNotice { Text(ruleNotice) }
                    Button("回退上一生效规则版本") { rollbackRule() }.disabled(!flow.allowsEditing)
                }
            }
            switch flow {
            case .saved(let request), .checkingOriginalRequest(.available(let request, _)):
                Section("原确认请求") { Text(request.id.uuidString); Text(request.requestDigest) }.font(.caption)
            default: EmptyView()
            }
        }.navigationTitle("编排依据与版本").legacyTrainingScreen()
    }

    private var historyContent: some View {
        List {
            Section("已保存草案") {
                let rows = records.filter { $0.kind == "week_draft" }
                if rows.isEmpty { Text("还没有本地草案。") }
                ForEach(rows) { row in
                    if let item = try? TrainingCoachService.decode(CoachWeekDraft.self, row) {
                        Button("\(item.input.startDay) · 第\(item.revision)版") { openSavedDraft(item) }
                            .disabled(!flow.allowsEditing && !isSaved)
                    } else { Text("此草案无法读取，原记录已保留。可能需要恢复来源。至今未确认。") }
                }
            }
            Section("已提交请求与回读") {
                ForEach(records.filter { $0.kind == "week_confirmation" }) { row in
                    if let item = try? TrainingCoachService.decode(CoachWeekConfirmation.self, row) {
                        Button("\(item.draft.input.startDay) · 第\(item.draft.revision)版 · 核对原请求") {
                            destination = nil; recover(item)
                        }.disabled(isRecoveringDifferentRequest(item.id))
                        NavigationLink("回顾原草案、本人修改、实际与恢复") {
                            CoachWeekOutcomeReviewView(confirmation: item)
                        }
                    } else { Text("此请求无法读取，请保留原记录并恢复核对。") }
                }
            }
        }.navigationTitle("草案与历史").legacyTrainingScreen()
    }

    private var isSaved: Bool { if case .saved = flow { return true }; return false }

    private func isRecoveringDifferentRequest(_ id: UUID) -> Bool {
        switch flow {
        case .checkingOriginalRequest(.available(let request, _)): return request.id != id
        case .checkingOriginalRequest(.unreadable): return true
        default: return false
        }
    }

    @ViewBuilder
    private func savedCardioLinks(_ request: CoachWeekConfirmation) -> some View {
        ForEach(request.ropes, id: \.id) { rope in
            if let date = currentScheduledDay(id: rope.id) {
                NavigationLink("\(date) · 跳绳实际记录入口") { TrainingDateMenuView(localDay: date) }
            } else { Text("跳绳请求成员 \(rope.id.uuidString) 的当前日程待核").foregroundStyle(AppTheme.orange) }
        }
        ForEach(request.members.filter { member in
            member.packet.title.hasPrefix("Zone 2") && request.draft.days.contains { day in
                day.localDay == member.packet.localDay && day.zone2?.exerciseID == member.packet.exercises.first?.catalogExerciseID
            }
        }, id: \.packet.id) { member in
            if let date = currentScheduledDay(id: member.packet.id) {
                NavigationLink("\(date) · Zone 2实际记录入口") { TrainingDateMenuView(localDay: date) }
            } else { Text("Zone 2请求成员 \(member.packet.id.uuidString) 的当前日程待核").foregroundStyle(AppTheme.orange) }
        }
    }

    private func loadInitialState() {
        guard !didLoad else { return }
        didLoad = true
#if DEBUG
        if CommandLine.arguments.contains(CoachWeekUITestFixture.argument) {
            do {
                try CoachWeekUITestFixture.prepare(in: context)
                if CommandLine.arguments.contains("--ui-testing-coach-week-past-rest") {
                    var calendar = Calendar(identifier: .iso8601); calendar.timeZone = .current
                    if let week = calendar.dateInterval(of: .weekOfYear, for: .now)?.start {
                        start = calendar.isDateInToday(week) ? (calendar.date(byAdding: .day, value: -7, to: week) ?? week) : week
                    }
                } else if let date = TrainingLocalDate.date(CoachWeekUITestFixture.selectedStartDay, timeZone: .current) { start = date }
            } catch { self.error = error.localizedDescription }
        }
#endif
        loadPreferenceSummary()
        restorePendingRequest()
    }

    private func loadPreferenceSummary() {
        do {
            var calendar = Calendar(identifier: .iso8601); calendar.timeZone = .current
            guard let week = calendar.dateInterval(of: .weekOfYear, for: start)?.start else { return }
            let days = CoachWeekService.dateKeys(start: week, zone: .current)
            var summaries: [String] = []
            for key in days {
                guard let date = TrainingLocalDate.date(key, timeZone: .current),
                      let preference = try TrainingPreferenceService.current(in: context, on: date)?.snapshot else {
                    summaries.append("\(key) 生效偏好缺失，生成时需要核对。")
                    continue
                }
                let cardio = preference.totalCardioSessionsPerWeek.map { "\($0) 次有氧" }
                    ?? "\(preference.jumpRopeSessionsPerWeek) 次跳绳 · \(preference.zone2SessionsPerWeek) 次 Zone 2"
                let first = "\(preference.strengthDaysPerWeek) 次力量 · \(cardio)"
                let second = "\(preference.splitStyle.title) · 每次 \(preference.sessionMinutesLower)～\(preference.sessionMinutesUpper) 分钟"
                let third = [preference.preferredTrainingTime, preference.preferredLocations.joined(separator: "／")].filter { !$0.isEmpty }.joined(separator: " · ")
                for text in [first, second, third] where !text.isEmpty && !summaries.contains(text) { summaries.append(text) }
            }
            preferenceSummary = summaries
        } catch { self.error = "生效偏好读取失败：\(error.localizedDescription)" }
    }

    private func restorePendingRequest() {
        do {
            if let request = try pendingStore.load() { recover(request) }
            else if case .checkingOriginalRequest = flow { flow = .setup; error = nil }
        } catch {
            flow = .checkingOriginalRequest(.unreadable(error.localizedDescription))
            self.error = "无法读取本机原请求。已停止新建，请恢复读取后继续核对。"
        }
    }

    private func requireNoPendingRequest() throws {
        do {
            if let request = try pendingStore.load() {
                flow = .checkingOriginalRequest(.available(request, safelyAbsent: false))
                throw CoachWeekPendingRequestError.differentRequest
            }
        } catch {
            if case .checkingOriginalRequest(.available) = flow { throw error }
            flow = .checkingOriginalRequest(.unreadable(error.localizedDescription))
            throw error
        }
    }

    private func returnToSetup() {
        do {
            try requireNoPendingRequest()
            adjustingWeekStart = nil
            flow = .setup
            error = nil
            loadPreferenceSummary()
        }
        catch { self.error = error.localizedDescription }
    }

    private func openSavedDraft(_ item: CoachWeekDraft) {
        do {
            try requireNoPendingRequest()
            flow.showRevision(item); destination = nil; error = nil; exceptionReason = ""
        } catch { self.error = error.localizedDescription }
    }

    private func generate() {
        guard flow.allowsEditing else { return }
        do {
            try requireNoPendingRequest()
            let coreSelected = newCoreException
            let coreReason = newCoreExceptionReason
            let zone = TimeZone.current
            var calendar = Calendar(identifier: .iso8601)
            calendar.timeZone = zone
            guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: start)?.start else {
                throw TrainingCoachError.invalid("无法确定周一日期。")
            }
            start = weekStart
            let weekDays = CoachWeekService.dateKeys(start: weekStart, zone: zone)
            let hasFullBodyPolicy = try weekDays.contains { day in
                guard let date = TrainingLocalDate.date(day, timeZone: zone) else { return false }
                return try TrainingPreferenceService.current(in: context, on: date)?.snapshot?.strengthSessionPolicy == .normalSevenWithFullBody
            }
            let hasTargetPolicy = try weekDays.contains { day in
                guard let date = TrainingLocalDate.date(day, timeZone: zone) else { return false }
                return try TrainingPreferenceService.current(in: context, on: date)?.snapshot?.strengthSessionPolicy == .normalSevenWithTargetCompound
            }
            let hasCoach32Policy = try weekDays.contains { day in
                guard let date = TrainingLocalDate.date(day, timeZone: zone) else { return false }
                return try TrainingPreferenceService.current(in: context, on: date)?.snapshot?.strengthSessionPolicy == .normalEightWithTargetCompound
            }
            #if DEBUG
            let legacyFixture = CommandLine.arguments.contains(CoachWeekUITestFixture.argument)
                && !CommandLine.arguments.contains("--ui-testing-coach-week-alternating")
            #else
            let legacyFixture = false
            #endif
            let method = legacyFixture ? CoachWeekService.methodVersion
                : (hasCoach32Policy ? Coach32Planner.methodVersion
                    : hasTargetPolicy ? CoachWeekService.targetCompoundMethodVersion
                    : hasFullBodyPolicy ? CoachWeekService.fullBodyMethodVersion : CoachWeekService.alternatingMethodVersion)
            let defaults = CoachWeekService.defaultGoals(start: weekStart, zone: zone, ruleMethod: method)
            let exception: CoachWeekException?
            if lowerChainWeek || customWeek {
                guard !exceptionReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw TrainingCoachError.invalid("专项周须说明原因。")
                }
                let focus = lowerChainWeek ? ["前链", "跳绳", "后链", "休息", "综合", "跳绳", "休息"] : customFocus
                let kinds: [CoachWeekDayKind] = lowerChainWeek
                    ? [.strength, .cardio, .strength, .rest, .strength, .cardio, .rest]
                    : customKinds
                guard focus.count == 7, kinds.count == 7,
                      zip(kinds, focus).allSatisfy({ kind, label in
                          kind == .rest || !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      }) else {
                    throw TrainingCoachError.invalid("本周七日目标须填写完整。")
                }
                let goals = defaults.enumerated().map { index, item in
                    CoachWeekGoal(localDay: item.localDay, kind: kinds[index],
                        focus: kinds[index] == .rest ? "休息" : focus[index], reason: exceptionReason)
                }
                exception = CoachWeekException(id: UUID(), startDay: goals[0].localDay, endDay: goals[6].localDay,
                    reason: exceptionReason, goals: goals, confirmation: "本人在整周教练中选择本周专项目标")
            } else { exception = nil }
            let goals = exception?.goals ?? defaults
            if coreSelected && coreReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw TrainingCoachError.invalid("本周腹部例外须填写原因。")
            }
            let coreException = coreSelected ? CoachWeekCoreException(startDay: goals[0].localDay, endDay: goals[6].localDay,
                reason: coreReason, confirmation: CoachWeekService.coreExceptionConsent, goals: goals) : nil
            let input = try CoachWeekService.capture(start: weekStart, exception: exception, coreException: coreException, ruleMethod: method, in: context)
            let result = try CoachWeekService.generate(input: input, goals: goals)
            try CoachWeekService.save(result, in: context)
            flow.showRevision(result); error = nil
            exceptionReason = ""; newCoreExceptionReason = ""; coreExceptionReason = ""; newCoreException = false; reviewedCoreException = false
        } catch { self.error = error.localizedDescription }
    }

    private func canConfirm(_ draft: CoachWeekDraft) -> Bool {
        draft.days.count == 7 && draft.weeklyShortfall?.isEmpty == true &&
            draft.days.allSatisfy { $0.kind != .missing && $0.blockers.isEmpty }
    }

    private func relevantBodyReports(_ draft: CoachWeekDraft) -> [CoachWeekBodyReport] {
        guard let zone = TimeZone(identifier: draft.input.timeZone) else { return [] }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        return (draft.input.bodyReports ?? []).filter { report in
            guard !report.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || report.hasBodyMarkers,
                  let source = TrainingLocalDate.date(report.localDay, timeZone: zone) else { return false }
            return draft.days.contains { day in
                guard day.kind == .strength || day.kind == .cardio || day.kind == .preserved ||
                        day.cardio != nil || day.zone2 != nil,
                      let target = TrainingLocalDate.date(day.localDay, timeZone: zone),
                      let gap = calendar.dateComponents([.day], from: source, to: target).day else { return false }
                return (0...7).contains(gap)
            }
        }
    }

    private func relevantRecoverySignals(_ draft: CoachWeekDraft) -> [CoachWeekRecoverySignal] {
        guard let zone = TimeZone(identifier: draft.input.timeZone) else { return [] }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        return (draft.input.recoverySignals ?? []).filter { signal in
            guard let source = TrainingLocalDate.date(signal.trainingDay, timeZone: zone) else { return false }
            return draft.days.contains { day in
                guard day.kind == .strength || day.kind == .cardio || day.cardio != nil || day.zone2 != nil,
                      let target = TrainingLocalDate.date(day.localDay, timeZone: zone),
                      let gap = calendar.dateComponents([.day], from: source, to: target).day else { return false }
                return (0...7).contains(gap)
            }
        }
    }

    private func currentScheduledDay(id: UUID) -> String? {
        guard let schedule = scheduledWorkouts.first(where: { $0.id == id }) else { return nil }
        return TrainingScheduleDate.localDay(schedule)
    }

    private func confirmCurrentWeekException(_ original: CoachWeekDraft) {
        do {
            let current = try editableDraft(id: original.id)
            let revised = try CoachWeekService.confirmWeekException(current, reason: exceptionReason, in: context)
            acceptRevision(revised); destination = nil
        } catch { self.error = error.localizedDescription }
    }

    private func confirmCurrentCoreException(_ original: CoachWeekDraft) {
        guard reviewedCoreException else { return }
        do {
            let current = try editableDraft(id: original.id)
            let revised = try CoachWeekService.confirmCoreException(current, reason: coreExceptionReason, in: context)
            acceptRevision(revised); destination = nil
        } catch { self.error = error.localizedDescription }
    }

    private func confirm() {
        guard case .finalReview(let review) = flow, let draft, canConfirm(draft),
              review.permitsSubmission(of: draft.id, needsBodyReview: !relevantBodyReports(draft).isEmpty) else { return }
        do {
            try requireNoPendingRequest()
            let prepared = try CoachWeekService.prepareConfirmation(draft, in: context)
            do { try pendingStore.saveBeforeApplying(prepared) }
            catch {
                restorePendingRequest()
                if case .checkingOriginalRequest = flow {} else {
                    flow = .checkingOriginalRequest(.unreadable(error.localizedDescription))
                }
                self.error = "原确认包未能安全保存在本机，未调用日程写入。\(error.localizedDescription)"
                return
            }
            flow = .checkingOriginalRequest(.available(prepared, safelyAbsent: false))
            do {
                try ConfirmedDailyTrainingPlanService.applyCoachWeek(prepared, in: context)
                recover(prepared)
            } catch {
                self.error = error.localizedDescription
                recover(prepared)
            }
        } catch { self.error = error.localizedDescription }
    }

    private func recover(_ original: CoachWeekConfirmation) {
        do {
            if let stored = try pendingStore.load(), stored != original {
                flow = .checkingOriginalRequest(.available(stored, safelyAbsent: false))
                throw CoachWeekPendingRequestError.differentRequest
            }
        } catch {
            if case .checkingOriginalRequest(.available(let stored, _)) = flow, stored != original {
                self.error = error.localizedDescription
            } else {
                flow = .checkingOriginalRequest(.unreadable(error.localizedDescription))
                self.error = "原请求读取失败，已停止新建。"
            }
            return
        }
        switch ConfirmedDailyTrainingPlanService.auditCoachWeekRequest(original, in: context) {
        case .committed:
            do {
                try pendingStore.remove(original, after: .committed, cloudDisabled: CloudSyncRuntime.isDisabled)
                flow = .saved(original); error = nil
            } catch {
                flow = .checkingOriginalRequest(.available(original, safelyAbsent: false))
                self.error = "正式日程已完整回读，但本机原请求文件尚未清理。请继续核对，暂不新建。\(error.localizedDescription)"
            }
        case .safelyAbsent:
            do { try pendingStore.saveBeforeApplying(original) }
            catch {
                flow = .checkingOriginalRequest(.unreadable(error.localizedDescription))
                self.error = "原请求保留失败，已停止新建。"; return
            }
            flow = .checkingOriginalRequest(.available(original, safelyAbsent: CloudSyncRuntime.isDisabled))
            error = CloudSyncRuntime.isDisabled
                ? "本机独立回读未发现原请求及成员写入。可明确取消本机请求后重新生成。"
                : "本机独立回读未发现原请求及成员写入；云同步可能仍未决。请继续核对，暂不可新建。"
        case .unknown:
            do { try pendingStore.saveBeforeApplying(original) }
            catch {
                flow = .checkingOriginalRequest(.unreadable(error.localizedDescription))
                self.error = "原请求保留失败，已停止新建。"; return
            }
            flow = .checkingOriginalRequest(.available(original, safelyAbsent: false))
            error = "原请求有部分写入或读取不确定。已保留原请求，请继续核对。"
        }
    }

    private func cancelSafelyAbsentRequest(_ original: CoachWeekConfirmation) {
        let audit = ConfirmedDailyTrainingPlanService.auditCoachWeekRequest(original, in: context)
        guard CloudSyncRuntime.isDisabled, audit == .safelyAbsent else { recover(original); return }
        do {
            try pendingStore.remove(original, after: audit, explicitCancellation: true, cloudDisabled: true)
            flow = .setup
            error = "本机新鲜审计未发现原请求及成员写入，原本机请求已取消。请重新生成并审阅。此结论不代表其它设备或云端状态。"
        } catch { self.error = error.localizedDescription }
    }

    private func activate(_ candidate: CoachWeekRuleCandidate, draft: CoachWeekDraft) {
        do {
            _ = try editableDraft(id: draft.id)
            ruleNotice = try CoachWeekService.activateRuleCandidate(candidate, draft: draft, in: context)
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    private func rollbackRule() {
        guard flow.allowsEditing else { return }
        do { ruleNotice = try CoachWeekService.rollbackRule(in: context); error = nil }
        catch { self.error = error.localizedDescription }
    }

    private func editableDraft(id: UUID) throws -> CoachWeekDraft {
        guard flow.allowsEditing, let draft, draft.id == id else {
            throw TrainingCoachError.invalid("草案版本已经变化或原请求待核对。请返回预览，重新打开最新版本。")
        }
        return draft
    }

    @discardableResult
    private func acceptRevision(_ revised: CoachWeekDraft) -> CoachWeekDraft {
        flow.showRevision(revised); error = nil; exceptionReason = ""
        reviewedCoreException = false; coreExceptionReason = ""
        return revised
    }

    private func reviseMovements(draftID: UUID, day: CoachWeekDay, movements: [CoachWeekMovement], reason: String,
                                contract: Coach32CourseContract? = nil) throws -> CoachWeekDraft {
        let current = try editableDraft(id: draftID)
        guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let index = current.days.firstIndex(where: { $0.localDay == day.localDay }) else {
            throw TrainingCoachError.invalid("修改时请填写原因，并核对当前日期。")
        }
        var days = current.days
        days[index].movements = movements
        if let contract { days[index].coach32 = contract }
        days = CoachWeekService.revalidateWeek(days, input: current.input)
        let edit = CoachWeekEdit(id: UUID(), day: day.localDay, field: "逐组处方",
            before: movementSummary(day.movements), after: movementSummary(movements), reason: reason)
        let candidate = candidateForEdit(current, days: days, edit: edit)
        return acceptRevision(try CoachWeekService.revise(current, days: days, edits: [edit], candidates: candidate.map { [$0] } ?? [],
            weeklyShortfall: CoachWeekService.weeklyShortfalls(days, input: current.input), in: context))
    }

    private func revise(draftID: UUID, day: CoachWeekDay, kind: CoachWeekDayKind, focus: String, reason: String) throws -> CoachWeekDraft {
        let current = try editableDraft(id: draftID)
        guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TrainingCoachError.invalid("修改时请填写原因。")
        }
        let goal = CoachWeekGoal(localDay: day.localDay, kind: kind, focus: focus, reason: reason)
        let days = CoachWeekService.revalidateWeek(try CoachWeekService.regenerateDay(current, goal: goal), input: current.input)
        guard let replacement = days.first(where: { $0.localDay == day.localDay }) else {
            throw TrainingCoachError.invalid("重验后缺少本日安排，请返回预览核对。")
        }
        let edit = CoachWeekEdit(id: UUID(), day: day.localDay, field: "日安排", before: day.title, after: replacement.title, reason: reason)
        let candidate = candidateForEdit(current, days: days, edit: edit)
        return acceptRevision(try CoachWeekService.revise(current, days: days, edits: [edit], candidates: candidate.map { [$0] } ?? [],
            weeklyShortfall: CoachWeekService.weeklyShortfalls(days, input: current.input), in: context))
    }

    private func reviseZone2(draftID: UUID, day: CoachWeekDay, exerciseID: UUID, reason: String) throws -> CoachWeekDraft {
        let current = try editableDraft(id: draftID)
        guard let index = current.days.firstIndex(where: { $0.localDay == day.localDay }),
              let item = current.input.catalog.first(where: { $0.id == exerciseID }), day.zone2 != nil,
              !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TrainingCoachError.invalid("请核对 Zone 2 动作身份并填写原因。")
        }
        var days = current.days
        days[index].zone2?.exerciseID = exerciseID; days[index].zone2?.mode = item.name
        days = CoachWeekService.revalidateWeek(days, input: current.input)
        let edit = CoachWeekEdit(id: UUID(), day: day.localDay, field: "Zone 2器械身份",
            before: day.zone2?.mode ?? "未知", after: item.name + " · " + item.id.uuidString, reason: reason)
        let candidate = candidateForEdit(current, days: days, edit: edit)
        return acceptRevision(try CoachWeekService.revise(current, days: days, edits: [edit], candidates: candidate.map { [$0] } ?? [],
            weeklyShortfall: CoachWeekService.weeklyShortfalls(days, input: current.input), in: context))
    }

    private func reviewPreserved(draftID: UUID, day: CoachWeekDay, existingID: UUID, kind: CoachWeekDayKind,
                                 focus: String, reason: String) throws -> CoachWeekDraft {
        let current = try editableDraft(id: draftID)
        guard day.existing.contains(where: { $0.id == existingID }) else {
            throw TrainingCoachError.invalid("原安排身份不在此日期中，请重新打开本日核对。")
        }
        return acceptRevision(try CoachWeekService.reviewPreservedArrangement(current, existingID: existingID,
            kind: kind, focus: focus, reason: reason, in: context))
    }

    private func movementSummary(_ items: [CoachWeekMovement]) -> String {
        items.enumerated().map { index, item in
            let sets = item.exercise.plannedSets.map { set in
                let target = set.prescription
                return "\(set.weight.formatted())\(item.exercise.volumeUnit.symbol)×\(set.reps) 休\(target?.restUpperSeconds ?? 0)秒"
            }.joined(separator: "/")
            return "\(index + 1).\(item.exercise.displayName)[\(sets)]"
        }.joined(separator: "；")
    }

    private func candidateForEdit(_ original: CoachWeekDraft, days: [CoachWeekDay], edit: CoachWeekEdit) -> CoachWeekRuleCandidate? {
        do { return try CoachWeekService.ruleCandidate(original: original, revisedDays: days, edits: [edit]) }
        catch {
            ruleNotice = "人工修改可保存；规则回放未形成：\(error.localizedDescription)"
            return nil
        }
    }
}

private struct CoachWeekOutcomeReviewView: View {
    let confirmation: CoachWeekConfirmation
    @Environment(\.modelContext) private var context
    @State private var outcome: CoachWeekOutcome?
    @State private var outcomeCandidate: CoachWeekRuleCandidate?
    @State private var savedCandidateDraft: CoachWeekDraft?
    @State private var ruleNotice: String?
    @State private var error: String?

    var body: some View {
        List {
            Section("已确认版本与来源") {
                Text("\(confirmation.draft.input.startDay) · 第\(confirmation.draft.revision)版")
                Text("方法 \(confirmation.draft.input.methodVersion) · 规则 \(confirmation.draft.input.personalRuleVersion)")
                Text("项目方法来源：\(confirmation.draft.input.sourceRuleVersions?.joined(separator: "、") ?? "待核")；适用起日 \(confirmation.draft.input.supportedFromDay ?? "待核")。")
                    .font(.caption)
                ForEach(confirmation.draft.input.preferences) { preference in
                    Text("\(preference.localDay) App偏好：\(preference.code ?? "缺失，待核")")
                        .font(.caption)
                }
                Text("请求 \(confirmation.id.uuidString)；保存记录与本人接受、真实效果分别核对。")
            }
            Section("本人修改前后") {
                if confirmation.draft.edits.isEmpty { Text("此版本没有本人逐项修改记录。") }
                ForEach(confirmation.draft.edits) { edit in
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(edit.day) · \(edit.field)").font(.headline)
                        Text("原：\(edit.before)")
                        Text("本人：\(edit.after)")
                        Text("原因：\(edit.reason)")
                    }.font(.caption)
                }
            }
            Section("本周保留安排与来源") {
                let preserved = confirmation.draft.days.filter { $0.kind == .preserved || !$0.existing.isEmpty }
                if preserved.isEmpty { Text("本周草案没有标记为保留的既有安排。") }
                ForEach(preserved) { day in
                    if day.existing.isEmpty {
                        Text("\(day.localDay)：保留安排来源未知；待核对原日程或实际训练。")
                            .foregroundStyle(.orange)
                    } else {
                        ForEach(day.existing) { item in
                            Text("\(day.localDay) · \(item.title) · \(item.status) · 来源 \(item.source) · ID \(item.id.uuidString)")
                        }
                    }
                }
                ForEach(confirmation.draft.input.retainedReviews ?? []) { review in
                    Text("本人核对 \(review.localDay) · \(review.existingID.uuidString)：\(review.kind.title)\(review.focus.isEmpty ? "" : " · " + review.focus)；原因 \(review.reason)；原来源摘要 \(review.sourceDigest.prefix(12))")
                        .font(.caption)
                }
                Text("新增周请求成员与保留安排分开归属，不按同日合并实际。")
                    .font(.caption)
            }
            Section("已归属的实际训练") {
                if let outcome {
                    if outcome.actual.isEmpty && outcome.ropeActual.isEmpty {
                        Text("暂无可按已确认日程 ID 归属的实际记录；是否训练未知。")
                    }
                    ForEach(outcome.actual) { item in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(item.localDay) · \(item.displayName)").font(.headline)
                            Text("来源日程 \(item.scheduledWorkoutID?.uuidString ?? "未知")；" + (item.classificationKnown == true
                                ? "完成非热身 \(item.actual.filter { $0.completed && !$0.warmup }.count) 组"
                                : "完成 \(item.actual.filter(\.completed).count) 条；组别性质未知"))
                            ForEach(item.actual.filter(\.completed)) { set in
                                Text("\(set.weight.map { "\($0.formatted()) \(item.unit.symbol)" } ?? "重量未知") × \(set.reps)；\(item.classificationKnown == true ? (set.warmup ? "热身" : "工作组") : "组别性质未知")")
                            }
                        }.font(.caption)
                    }
                    ForEach(outcome.ropeActual, id: \.id) { rope in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("跳绳实际 · \(rope.date.formatted(date: .abbreviated, time: .omitted))").font(.headline)
                            Text("来源日程 \(rope.scheduleID.uuidString)；次数 \(rope.count.map(String.init) ?? "未知")；活动 \(rope.activeSeconds.map { "\($0)秒" } ?? "未知")；总时长 \(rope.elapsedSeconds.map { "\($0)秒" } ?? "未知")")
                        }.font(.caption)
                    }
                } else { Text("实际记录待读取。") }
            }
            Section("恢复观察与未知") {
                if let outcome {
                    if outcome.recovery.isEmpty { Text("暂无可核对的次晨恢复；状态未知。") }
                    ForEach(outcome.recovery, id: \.self) { Text($0) }
                    ForEach(outcome.provenance, id: \.self) { Text("归属依据：" + $0).font(.caption) }
                    ForEach(outcome.unknowns, id: \.self) { Text("未知：" + $0).foregroundStyle(.orange) }
                } else { Text("恢复状态待读取。") }
            }
            Section("规则候选与效果边界") {
                if confirmation.draft.ruleCandidates.isEmpty { Text("尚无可回放规则候选。") }
                ForEach(confirmation.draft.ruleCandidates) { candidate in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(candidate.originalRule + " → " + candidate.proposedChange)
                        Text(candidate.replayResult)
                        Text("依据：" + candidate.evidence.joined(separator: "；"))
                        Text("边界：" + candidate.unknowns.joined(separator: "；"))
                    }.font(.caption)
                }
                Text("结构回放通过不表示真人接受或训练效果改善；候选须经明确应用才改变之后的生成规则。")
                    .font(.caption)
                Button("按已确认版本回顾并预览规则候选") { previewOutcomeCandidate() }
                if let outcomeCandidate {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("原规则：" + outcomeCandidate.originalRule)
                        Text("建议：" + outcomeCandidate.proposedChange)
                        Text("同一冻结输入回放：" + outcomeCandidate.replayResult)
                        Text("状态：" + outcomeCandidate.status)
                        ForEach(outcomeCandidate.evidence, id: \.self) { Text("依据：" + $0) }
                        ForEach(outcomeCandidate.unknowns, id: \.self) { Text("未知或反证：" + $0) }
                        Text("预览未保存或生效；真实效果仍需未来同口径训练与恢复观察。")
                    }.font(.caption)
                    if savedCandidateDraft == nil {
                        Button("保存该结果规则候选为新草案版本") { saveOutcomeCandidate(outcomeCandidate) }
                    }
                }
                if let savedCandidateDraft, let saved = savedCandidateDraft.ruleCandidates.last {
                    Text("结果候选已保存为第\(savedCandidateDraft.revision)版；确认版处方与实际记录未改。")
                        .font(.caption)
                    if saved.executableVersion != nil {
                        Button("本人确认使该回放规则生效") { activateOutcomeCandidate(saved, draft: savedCandidateDraft) }
                    } else {
                        Text("该候选仅记录差异和观察，未通过生效条件。")
                    }
                }
                if let ruleNotice { Text(ruleNotice).font(.caption) }
            }
            if let error { Section("读取错误") { Text(error).foregroundStyle(.red) } }
            Button("刷新实际与恢复") { load() }
        }
        .sprintPage()
        .navigationTitle("整周训练回顾")
        .task { load() }
    }

    private func load() {
        do { outcome = try CoachWeekService.evaluateOutcome(confirmation.draft, in: context); error = nil }
        catch { outcome = nil; self.error = error.localizedDescription }
    }

    private func previewOutcomeCandidate() {
        do {
            let candidate = try CoachWeekService.ruleCandidateFromOutcome(confirmation.draft, in: context)
            guard candidate.outcome?.draftID == confirmation.draft.id else {
                throw TrainingCoachError.invalid("结果观察没有绑定此已确认草案版本。")
            }
            outcomeCandidate = candidate; savedCandidateDraft = nil; ruleNotice = nil; error = nil
        } catch { outcomeCandidate = nil; self.error = error.localizedDescription }
    }

    private func saveOutcomeCandidate(_ candidate: CoachWeekRuleCandidate) {
        do {
            savedCandidateDraft = try CoachWeekService.saveOutcomeRuleCandidate(confirmation.draft,
                candidate: candidate, in: context)
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    private func activateOutcomeCandidate(_ candidate: CoachWeekRuleCandidate, draft: CoachWeekDraft) {
        do { ruleNotice = try CoachWeekService.activateRuleCandidate(candidate, draft: draft, in: context); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

private struct CoachWeekDayEditor: View {
    private enum InputField: Hashable {
        case movementReason, goalReason, goalFocus, retainedReason, zone2Reason, weight(UUID)
    }
    let day: CoachWeekDay
    let catalog: [CoachWeekCatalogItem]
    let canEdit: Bool
    let saveGoal: (CoachWeekDayKind, String, String) throws -> CoachWeekDraft
    let saveMovements: ([CoachWeekMovement], String) throws -> CoachWeekDraft
    let saveZone2: (UUID, String) throws -> CoachWeekDraft
    let savePreserved: (UUID, CoachWeekDayKind, String, String) throws -> CoachWeekDraft
    @Environment(\.dismiss) private var dismiss
    @State private var kind: CoachWeekDayKind
    @State private var focus: String
    @State private var reason = ""
    @State private var saveError: String?
    @State private var didFailTestSave = false
    @State private var movements: [CoachWeekMovement]
    @State private var zone2ExerciseID: UUID?
    @State private var preservedID: UUID?
    @State private var preservedKind: CoachWeekDayKind = .strength
    @State private var preservedFocus = "胸"
    @FocusState private var focusedInput: InputField?

    init(day: CoachWeekDay, catalog: [CoachWeekCatalogItem], canEdit: Bool,
         saveGoal: @escaping (CoachWeekDayKind, String, String) throws -> CoachWeekDraft,
         saveMovements: @escaping ([CoachWeekMovement], String) throws -> CoachWeekDraft,
         saveZone2: @escaping (UUID, String) throws -> CoachWeekDraft,
         savePreserved: @escaping (UUID, CoachWeekDayKind, String, String) throws -> CoachWeekDraft) {
        self.day = day; self.catalog = catalog; self.canEdit = canEdit
        self.saveGoal = saveGoal; self.saveMovements = saveMovements
        self.saveZone2 = saveZone2
        self.savePreserved = savePreserved
        _kind = State(initialValue: day.kind)
        _focus = State(initialValue: day.focus)
        _movements = State(initialValue: day.movements)
        _zone2ExerciseID = State(initialValue: day.zone2?.exerciseID)
        _preservedID = State(initialValue: day.existing.first?.id)
    }

    var body: some View {
        Form {
            if let saveError, day.kind != .strength || !canEdit {
                Section("修改尚未保存") {
                    Text(saveError).foregroundStyle(.red).accessibilityIdentifier("周计划-编辑错误")
                    Text("输入仍保留，请修正后重试。保存成功才会返回七日预览。")
                        .font(.caption)
                }
            }
            if !canEdit {
                Section("原请求待核对") {
                    Text("可继续查看七日原草案；原确认请求未核清前不可修改或生成新版。")
                }
            }
            if day.kind != .preserved && day.blockers.contains(where: { $0.hasPrefix("过去日期") }) {
                Section("核对过去日期") {
                    TextField("过去日期核对原因", text: $reason)
                        .focused($focusedInput, equals: .goalReason)
                    Button("本人确认当天休息") { saveAndDismiss { try saveGoal(.rest, "", reason) } }
                        .disabled(!canEdit || reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            } else if day.kind != .preserved {
                Section { DisclosureGroup("调整当日目标") {
                    Picker("类型", selection: $kind) {
                        Text("力量").tag(CoachWeekDayKind.strength)
                        Text("有氧").tag(CoachWeekDayKind.cardio)
                        Text("休息").tag(CoachWeekDayKind.rest)
                    }
                    .accessibilityIdentifier("整周教练-当日类型")
                    TextField("肌群或有氧类型", text: $focus)
                        .focused($focusedInput, equals: .goalFocus)
                        .accessibilityIdentifier("整周教练-当日目标")
                    TextField("修改原因", text: $reason)
                        .focused($focusedInput, equals: .goalReason)
                        .accessibilityIdentifier("整周教练-目标修改原因")
                    Button("保存新版本") { saveAndDismiss { try saveGoal(kind, focus, reason) } }
                        .disabled(!canEdit || reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("周计划-调整目标")
            }
            Section("现有安排") {
                Text("\(day.kind.title) · \(day.focus.isEmpty ? day.title : day.focus)")
                if day.blockers.contains(where: { $0.hasPrefix("过去日期") }) {
                    Text("若你确认当天休息，可在下方选择休息并填写核对原因；不会新增历史训练记录。")
                        .font(.caption).foregroundStyle(.orange)
                }
                Text(day.estimatedSeconds.map { "完整预计 \(Int(ceil(Double($0) / 60))) 分钟（含热身、组间休息、换器械及缓冲）" } ?? "完整时间待核")
                    .font(.caption)
                ForEach(day.existing) { item in
                    Text("保留：\(item.title) · \(CoachWeekDayPresentation.status(item.status))")
                    DisclosureGroup("原安排详情与逐组快照") {
                        Text("来源：\(item.source) · ID \(item.id.uuidString)").font(.caption)
                        ForEach(Array((item.frozenExercises ?? []).enumerated()), id: \.offset) { _, frozen in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 12) {
                                    ExerciseArtworkView(exerciseID: frozen.exerciseID, name: frozen.name, size: 64)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(ExerciseDisplayNames.resolve(id: frozen.exerciseID, rawName: frozen.name).title).font(.headline)
                                        Text(frozen.equipment).font(.caption)
                                        Text(CoachWeekDayPresentation.dose(sets: [frozen.plannedSets], movementCount: 1)).font(.caption)
                                    }
                                }
                                ForEach(Array(frozen.plannedSets.enumerated()), id: \.element.id) { index, set in
                                    Text("第\(index + 1)组 · 原重量 \(set.weight.formatted()) · \(set.weightSide.title) · \(set.reps) 次 · 次数\(set.repsSide.title)\(set.prescription.map { " · " + $0.summary } ?? " · 组别待核")")
                                        .font(.caption)
                                }
                                Text("原快照未记录重量单位时，继续沿原记录核对。")
                                    .font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical, 8)
                        }
                    }

                    if item.frozenExercises?.isEmpty != false {
                        Text("原安排没有可核验的逐组快照；本人注记不补写历史组数。")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                ForEach(day.rationale, id: \.self) { Text($0) }
                ForEach(day.blockers, id: \.self) { Text("待解决：" + $0).foregroundStyle(.red) }
            }
            if let cardio = day.cardio {
                Section("跳绳 · 独立有氧") {
                    Text(cardio.summary)
                    Text(cardio.notes)
                    Text("预计总时长 \(cardio.elapsedSeconds.map { "\($0 / 60) 分钟" } ?? "待核")；实际跳绳由当天跳绳菜单记录。")
                }
            }
            if let zone2 = day.zone2 {
                Section("Zone 2 · 独立有氧") {
                    Text("\(zone2.mode) · 目标 \(zone2.durationSeconds / 60) 分钟")
                    Text(zone2.guidance)
                    Text(zone2.exerciseID == nil ? "记录动作身份待确认；当前不可写正式安排。" : "已关联记录动作；正式保存后在当天有氧页面记录实际时长。")
                }
                let compatible = catalog.filter { !$0.archived && $0.unit == .second &&
                    (CardioWorkoutPresentation.symbol(name: $0.name, muscle: $0.muscle,
                        equipment: $0.equipment, unit: $0.unit) != nil) }
                if !compatible.isEmpty {
                    Section("确认 Zone 2 记录器械") {
                        Picker("可记录动作", selection: $zone2ExerciseID) {
                            Text("请选择").tag(UUID?.none)
                            ForEach(compatible) { item in
                                Text("\(item.displayName) · \(item.equipment)").tag(Optional(item.id))
                            }
                        }
                        TextField("选择或变更原因", text: $reason)
                            .focused($focusedInput, equals: .zone2Reason)
                        Button("保存器械身份并重验整周") {
                            if let zone2ExerciseID { saveAndDismiss { try saveZone2(zone2ExerciseID, reason) } }
                        }.disabled(!canEdit || zone2ExerciseID == nil || zone2ExerciseID == day.zone2?.exerciseID ||
                            reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } else {
                    Section("器械信息缺口") {
                        Text("动作库中没有可识别、按秒记录的单车或椭圆机。请先核对器械名称、类型与单位，再重新生成整周草案。")
                            .foregroundStyle(.red)
                        NavigationLink("打开动作库核对器械") { PlanView().legacyTrainingScreen() }
                    }
                }
            }
            if day.kind == .preserved {
                Section("核对具体保留安排") {
                    Text("仅为原日程/实际的本周目标补充本人注记；原记录、历史快照和其他天处方不改。未知任务仍会阻断确认。")
                        .font(.footnote)
                    Picker("原安排身份", selection: $preservedID) {
                        Text("请选择").tag(UUID?.none)
                        ForEach(day.existing) { item in
                            Text("\(item.title) · \(item.source) · \(item.id.uuidString.prefix(8))")
                                .tag(Optional(item.id))
                        }
                    }
                    Picker("本人核对类型", selection: $preservedKind) {
                        Text("力量").tag(CoachWeekDayKind.strength)
                        Text("有氧").tag(CoachWeekDayKind.cardio)
                        Text("休息").tag(CoachWeekDayKind.rest)
                    }
                    .onChange(of: preservedKind) { _, newValue in
                        preservedFocus = newValue == .cardio ? "跳绳" : (newValue == .rest ? "休息" : "胸")
                    }
                    if preservedKind != .rest {
                        Picker("本人核对任务", selection: $preservedFocus) {
                            ForEach(preservedKind == .strength ? ["胸", "背", "腿", "肩"] : ["跳绳", "Zone 2"], id: \.self) { value in
                                Text(value).tag(value)
                            }
                        }
                    }
                    TextField("核对原因", text: $reason)
                        .focused($focusedInput, equals: .retainedReason)
                    Button("保存保留安排注记并重验整周") {
                        if let preservedID {
                            saveAndDismiss { try savePreserved(preservedID, preservedKind, preservedKind == .rest ? "" : preservedFocus, reason) }
                        }
                    }.disabled(!canEdit || preservedID == nil || reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            ForEach($movements) { $movement in
                Section {
                    DisclosureGroup {
                    Text("任务：\(movement.roles.joined(separator: "、")) · 来源：\(movement.roleSource)")
                    Picker("正式任务强度", selection: Binding(
                        get: { movement.exercise.plannedSets.first?.prescription?.label ?? "中等辅助" },
                        set: { role in
                            for index in movement.exercise.plannedSets.indices {
                                movement.exercise.plannedSets[index].prescription?.label = role
                            }
                        })) {
                        ForEach(allowedLoadRoles(for: movement), id: \.self) { role in Text(role).tag(role) }
                    }
                    Text("当前规则角色：\(movement.loadRole ?? "待重验")；保存后按动作身份、组数和完整时间重新验证。")
                        .font(.caption)
                    Text("编排理由：\(movement.reason)")
                    Text("器械：\(movement.exercise.equipment) · 单位：\(movement.exercise.volumeUnit.symbol)")
                    TextField("负重依据与现场校准", text: $movement.exercise.loadGuidance, axis: .vertical)
                    TextField("热身、备注及停止条件", text: $movement.exercise.notes, axis: .vertical)
                    if movement.plannedDrop != nil {
                        TextField("递减段说明", text: Binding(get: { movement.plannedDrop?.instruction ?? "" },
                            set: { movement.plannedDrop?.instruction = $0 }), axis: .vertical)
                        Stepper("递减段预计 \(movement.plannedDrop?.estimatedSeconds ?? 0) 秒", value: Binding(
                            get: { movement.plannedDrop?.estimatedSeconds ?? 0 },
                            set: { movement.plannedDrop?.estimatedSeconds = $0 }), in: 0...600, step: 15)
                    }
                    if movement.specialPrescriptionReviewed != nil {
                        Toggle("已单独核对本特殊动作的逐组次数与负荷", isOn: Binding(
                            get: { movement.specialPrescriptionReviewed == true },
                            set: { movement.specialPrescriptionReviewed = $0 }))
                        Text("根据本人的可比记录和当天情况逐组设置；未知负荷需现场校准。")
                            .font(.caption)
                    }
                    ForEach($movement.exercise.plannedSets) { $set in
                        VStack(alignment: .leading) {
                            Text("\(set.prescription?.label ?? "组别待核")")
                                .font(.subheadline.weight(.semibold))
                            HStack {
                                TextField("重量（\(movement.exercise.volumeUnit.symbol)）", value: $set.weight, format: .number)
                                    .keyboardType(.decimalPad)
                                    .focused($focusedInput, equals: .weight(set.id))
                                Stepper("\(set.reps) 次", value: Binding(get: { set.reps }, set: { value in
                                    set.reps = value
                                    set.prescription?.repsLower = value
                                    if let upper = set.prescription?.repsUpper, upper < value { set.prescription?.repsUpper = value }
                                }), in: 1...100)
                            }
                            Picker("重量侧别", selection: $set.weightSide) {
                                ForEach(MeasurementSide.allCases) { side in Text(side.title).tag(side) }
                            }
                            Picker("次数侧别", selection: $set.repsSide) {
                                ForEach(MeasurementSide.allCases) { side in Text(side.title).tag(side) }
                            }
                            Text(set.prescription?.effortCue ?? "努力程度待核").font(.footnote)
                            if let target = set.prescription {
                                Text("目标次数 \(target.repsLower)–\(target.repsUpper) · 休息 \(target.restLowerSeconds)–\(target.restUpperSeconds) 秒")
                                    .font(.caption)
                            }
                            if set.prescription != nil {
                                Stepper("目标次数下限 \(set.prescription?.repsLower ?? set.reps)", value: Binding(
                                    get: { set.prescription?.repsLower ?? set.reps }, set: { set.prescription?.repsLower = $0 }), in: 1...100)
                                Stepper("目标次数上限 \(set.prescription?.repsUpper ?? set.reps)", value: Binding(
                                    get: { set.prescription?.repsUpper ?? set.reps }, set: { set.prescription?.repsUpper = $0 }), in: 1...100)
                                TextField("努力程度与停止条件", text: Binding(get: { set.prescription?.effortCue ?? "" },
                                    set: { set.prescription?.effortCue = $0 }), axis: .vertical)
                                Stepper("休息下限 \(set.prescription?.restLowerSeconds ?? 0)秒", value: Binding(
                                    get: { set.prescription?.restLowerSeconds ?? 0 }, set: { set.prescription?.restLowerSeconds = $0 }), in: 0...600, step: 15)
                                Stepper("休息上限 \(set.prescription?.restUpperSeconds ?? 0)秒", value: Binding(
                                    get: { set.prescription?.restUpperSeconds ?? 0 }, set: { set.prescription?.restUpperSeconds = $0 }), in: 0...600, step: 15)
                            }
                        }
                    }
                    .onDelete { offsets in movement.exercise.plannedSets.remove(atOffsets: offsets) }
                    Button("添加工作组") {
                        var next = movement.exercise.plannedSets.last ?? WorkoutSetPlan(
                            weight: 0, reps: 8, weightSide: .unknown, repsSide: .unknown,
                            actualDefaultPolicy: .blank,
                            prescription: WorkoutSetPrescription(label: "中等辅助", repsLower: 8, repsUpper: 12,
                                restLowerSeconds: 90, restUpperSeconds: 120,
                                effortCue: "热身校准；疼痛或动作失稳时停止"))
                        next.id = UUID()
                        movement.exercise.plannedSets.append(next)
                    }
                    Text("向左滑动逐组删除；热身组不计工作组。保存后会重算主项／一般组数和整课时间。")
                        .font(.caption)
                    ForEach(movement.evidence, id: \.self) { Text("历史／来源：" + $0).font(.footnote) }
                    ForEach(movement.unknowns, id: \.self) { Text("待校准：" + $0).font(.footnote) }
                    ExerciseExplanationButton(exerciseID: movement.exercise.catalogExerciseID,
                        name: movement.exercise.displayTitle, equipment: movement.exercise.equipment, showsName: true,
                        lookupName: movement.exercise.catalogName)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            ExerciseArtworkView(exerciseID: movement.exercise.catalogExerciseID,
                                name: movement.exercise.catalogName, size: 72)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(movement.exercise.displayTitle).font(.headline)
                                Text(movement.exercise.equipment).font(.caption).foregroundStyle(.secondary)
                                Text(CoachWeekDayPresentation.dose(sets: [movement.exercise.plannedSets], movementCount: 1)).font(.caption)
                                if let first = movement.exercise.plannedSets.first {
                                    Text("首组 \(first.weight > 0 ? first.weight.formatted() + movement.exercise.volumeUnit.symbol : "负重待校准") · \(first.reps) 次").font(.caption)
                                }
                                if let drop = movement.plannedDrop { Text(drop.instruction).font(.caption) }
                                Text("展开逐组目标与完整编辑").font(.caption.weight(.semibold))
                            }
                        }.padding(.vertical, 6)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("周计划-动作-\(movement.id.uuidString)")
                }
            }
            .onMove { movements.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { movements.remove(atOffsets: $0) }
            if day.kind == .strength {
                Section("添加或替换动作") {
                    Menu("添加动作") {
                        ForEach(catalog.filter { !$0.archived && !$0.roles.isEmpty && !$0.equipment.isEmpty && !CoachWeekService.requiresAnkleAttachment(name: $0.name, equipment: $0.equipment) && !movements.map(\.id).contains($0.id) }) { item in
                            Button(item.displayName) { addMovement(item) }
                        }
                    }
                    Text("删除原动作再添加候选可替换；顺序可拖动。新增动作的负重需用可比历史或热身校准。")
                        .font(.footnote)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if day.kind == .strength && canEdit {
                VStack(spacing: 8) {
                    if let saveError {
                        Text(saveError)
                            .font(.footnote).foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("周计划-编辑错误")
                    }
                    TextField("修改原因", text: $reason)
                        .focused($focusedInput, equals: .movementReason)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("整周教练-逐组修改原因")
                    Button { saveAndDismiss { try saveMovements(movements, reason) } } label: {
                        Text("保存逐组新版本").font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                        .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || movements == day.movements)
                }.padding(.horizontal, 20).padding(.vertical, 10).background(AppTheme.background)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("周计划-底部操作")
            }
        }
        .navigationTitle(day.localDay)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { EditButton() }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { focusedInput = nil }
                    .accessibilityIdentifier("整周教练-编辑收起键盘")
            }
        }
    }

    private func saveAndDismiss(_ action: () throws -> CoachWeekDraft) {
        focusedInput = nil
#if DEBUG
        if CloudSyncRuntime.isUITesting, !CloudSyncRuntime.usesPersistentUITestStore,
           CommandLine.arguments.contains("--ui-testing-coach-week-edit-failure"), !didFailTestSave {
            didFailTestSave = true
            saveError = "独立 UI 测试模拟保存失败。再次保存将走原服务。"
            return
        }
#endif
        do { _ = try action(); saveError = nil; dismiss() }
        catch { saveError = error.localizedDescription }
    }

    private func addMovement(_ item: CoachWeekCatalogItem) {
        let technical = item.roles.contains("技术")
        let sets = (0..<3).map { _ in
            WorkoutSetPlan(weight: 0, reps: 8, weightSide: .unknown, repsSide: .unknown, actualDefaultPolicy: .blank,
                prescription: WorkoutSetPrescription(label: technical ? "技术/速度" : "中等辅助", repsLower: 8, repsUpper: 12,
                    restLowerSeconds: 90, restUpperSeconds: 120,
                    effortCue: "热身校准；出现不适或动作失稳时停止"))
        }
        let exercise = ConfirmedDailyPlanExercise(catalogExerciseID: item.id, catalogName: item.name,
            equipment: item.equipment, volumeUnit: item.unit, displayName: item.name,
            loadGuidance: "未有可比负重，需本人核实并现场校准。", notes: "手动添加", plannedSets: sets,
            planPattern: technical ? .fixed : nil)
        movements.append(CoachWeekMovement(exercise: exercise, roles: item.roles, roleSource: item.roleSource,
            reason: "本人手动添加", evidence: [], unknowns: ["器械和可比负重待核。"], unilateral: false,
            loadRole: technical ? "技术/速度" : "中等辅助"))
    }

    private func allowedLoadRoles(for movement: CoachWeekMovement) -> [String] {
        movement.loadRole == "技术/速度" ? ["技术/速度"] : ["重主项", "中等辅助", "轻负荷正式任务"]
    }
}
