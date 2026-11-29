import SwiftUI

struct Coach32CourseSummary: View {
    let day: CoachWeekDay
    let input: CoachWeekInput
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let contract = day.coach32 {
                switch contract.disposition {
                case .normal:
                    Text("正常目标 · \(contract.localDay) · 8动作32组").font(.headline)
                case .adjusted(let adjustment):
                    Text("单日调整 · \(adjustment.localDay)").font(.headline)
                    Text("原因：" + adjustment.reason)
                    Text("仅适用本日；新日期或重新生成恢复正常目标。")
                    ForEach(Array(adjustment.changes.enumerated()), id: \.offset) { _, change in
                        Text(changeText(change, baseline: adjustment.baseline))
                    }
                    Text("实际\(day.movements.count)动作、\(day.movements.reduce(0) { $0 + $1.exercise.plannedSets.count })工作组；周覆盖仍独立核对。")
                }
                let time = Coach32Planner.timeline(day, input: input)
                Text("完整预计 \(Int(ceil(Double(time.totalSeconds) / 60))) 分钟（\(time.totalSeconds)秒）").bold()
                DisclosureGroup("查看执行顺序与用时构成") {
                Text("一般准备\(time.preparation)秒＋缓冲\(time.buffer)秒＋专项准备\(time.exercisePreparation)秒＋转场\(time.transition)秒＋执行\(time.execution)秒＋换侧\(time.sideSwitch)秒＋辅助切换\(time.auxiliarySwitch)秒＋等待休息\(time.rest)秒＋递减\(time.drop)秒")
                ForEach(Array(contract.execution.blocks.enumerated()), id: \.offset) { index, block in
                    switch block {
                    case .serial(let id): Text("\(index + 1). 串行 · \(name(id))")
                    case .auxiliaryAlternation(let first, let second):
                        Text("\(index + 1). 辅助交替 · \(name(first)) / \(name(second))；每次切换30秒，同动作休息按各组上限补足。")
                    }
                }
                Text("按此顺序逐组执行；两侧和换边完整计入。恢复不足需延长休息并重新调整内容，90分钟停止。")
                }
            }
        }.font(.caption).accessibilityElement(children: .contain).accessibilityIdentifier("32组-完整审阅")
    }
    private func name(_ id: UUID) -> String { day.movements.first(where: { $0.id == id })?.exercise.displayName ?? "身份待核" }
    private func changeText(_ change: Coach32DoseChange, baseline: [CoachWeekMovement]) -> String {
        let original = baseline.first { $0.id == change.exerciseID }
        let name = original?.exercise.displayName ?? "身份待核"
        switch change {
        case .omit: return "省去：\(name)原\(original?.exercise.plannedSets.count ?? 0)组。"
        case .retainSets(_, let ids):
            let positions = original?.exercise.plannedSets.enumerated().filter { ids.contains($0.element.id) }.map { String($0.offset + 1) }.joined(separator: "、") ?? ""
            return "减量：\(name)原\(original?.exercise.plannedSets.count ?? 0)组，保留原第\(positions)组，共\(ids.count)组。"
        case .substitute(_, let replacement): return "替换：\(name) → \(replacement.exercise.displayName)，\(replacement.exercise.equipment)，\(replacement.exercise.plannedSets.count)组。"
        }
    }
}

struct Coach32CourseEditor: View {
    private enum InputFocus: Hashable { case reason, weight(UUID), cue(UUID) }
    let original: CoachWeekDay
    let input: CoachWeekInput
    let canEdit: Bool
    let saveGoal: ((CoachWeekDayKind, String, String) throws -> Void)?
    let save: (CoachWeekDay, String) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var day: CoachWeekDay
    @State private var goalKind: CoachWeekDayKind
    @State private var goalFocus: String
    @State private var adjusted = false
    @State private var adjustmentExpanded = false
    @State private var reason = ""
    @State private var changes: [Coach32DoseChange] = []
    @State private var error: String?
    @FocusState private var focusedInput: InputFocus?

    init(day: CoachWeekDay, input: CoachWeekInput, canEdit: Bool = true,
         saveGoal: ((CoachWeekDayKind, String, String) throws -> Void)? = nil,
         save: @escaping (CoachWeekDay, String) throws -> Void) {
        original = day; self.input = input; self.canEdit = canEdit; self.saveGoal = saveGoal; self.save = save
        _goalKind = State(initialValue: day.kind); _goalFocus = State(initialValue: day.focus)
        _day = State(initialValue: day)
        if case .adjusted(let adjustment) = day.coach32?.disposition {
            _adjusted = State(initialValue: true); _reason = State(initialValue: adjustment.reason)
            _adjustmentExpanded = State(initialValue: true)
            _changes = State(initialValue: adjustment.changes)
        }
    }
    private var baseline: [CoachWeekMovement] {
        if case .adjusted(let adjustment) = original.coach32?.disposition { return adjustment.baseline }
        return original.movements
    }
    private var request: Coach32Request {
        Coach32Request(input: input, goal: CoachWeekGoal(localDay: original.localDay, kind: .strength, focus: original.focus, reason: "本人审阅"))
    }
    private var reviewed: CoachWeekDay {
        var candidate = day
        if adjusted {
            do { candidate = try Coach32Planner.adjusted(original, changes: changes, reason: reason, input: input) }
            catch { candidate.blockers = [error.localizedDescription]; return candidate }
        } else {
            candidate.coach32 = Coach32CourseContract(localDay: original.localDay, disposition: .normal,
                execution: Coach32Planner.recommendedExecution(candidate, input: input))
        }
        return Coach32Planner.assess(request, proposal: candidate).day
    }
    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                Text(adjusted ? "本日调整 · \(original.localDay)" : "正常目标 · \(original.localDay)")
                    .font(.headline)
                Text(original.focus).font(.subheadline)
                Text(CoachWeekDayPresentation(day: reviewed).dose).font(.headline)
                Text(CoachWeekDayPresentation(day: reviewed).time).font(.subheadline)
                Text("点开动作查看逐组目标。保存后返回七日预览，完整审阅后再加入日程。")
                    .font(.caption).foregroundStyle(.secondary)
                }.padding(.vertical, 8)
            }
            if let saveGoal {
                Section { DisclosureGroup("调整本日目标") {
                    Picker("类型", selection: $goalKind) {
                        Text("力量").tag(CoachWeekDayKind.strength); Text("有氧").tag(CoachWeekDayKind.cardio); Text("休息").tag(CoachWeekDayKind.rest)
                    }.accessibilityIdentifier("整周教练-当日类型")
                    TextField("肌群或有氧类型",text: $goalFocus).accessibilityIdentifier("整周教练-当日目标")
                    Text("重新生成会回到本日正常目标，单课减量不沿用。")
                    Button("重新生成本日正常课") { saveAndDismiss { try saveGoal(goalKind,goalFocus,reason) } }
                        .disabled(!canEdit || reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } }
            }
            Section { DisclosureGroup("本日减量或替换", isExpanded: $adjustmentExpanded) {
                Toggle("本日明确减量或替换", isOn: $adjusted).accessibilityIdentifier("32组-单日调整")
                Text(original.localDay + "；适用日期不可延长。新日期须重新生成正常课。")
                    .font(.caption).foregroundStyle(.secondary)
            } }
            if adjusted {
                ForEach(baseline) { movement in
                    Section {
                        movementHeader(movement)
                        Text("正常基线\(movement.exercise.plannedSets.count)组；\(movement.exercise.equipment)；\(movement.roles.joined(separator: "、"))")
                        Toggle("省去本动作", isOn: Binding(get: {
                            changes.contains { if case .omit(let id) = $0 { return id == movement.id }; return false }
                        }, set: { omit in
                            changes.removeAll { $0.exerciseID == movement.id }
                            if omit { changes.append(.omit(exerciseID: movement.id)) }
                        })).accessibilityIdentifier("32组-省去-\(movement.id)")
                        Stepper("保留原前\(retainedCount(movement))组", value: Binding(get: { retainedCount(movement) }, set: { count in
                            changes.removeAll { $0.exerciseID == movement.id }
                            if count < movement.exercise.plannedSets.count {
                                changes.append(.retainSets(exerciseID: movement.id, setIDs: Array(movement.exercise.plannedSets.prefix(count)).map(\.id)))
                            }
                        }), in: 1...max(1,movement.exercise.plannedSets.count))
                        .accessibilityIdentifier("32组-保留组-\(movement.id)")
                        Menu("替换为同任务动作") {
                            ForEach(input.catalog.filter { !$0.archived && $0.id != movement.id && !Set($0.roles).isDisjoint(with: movement.roles) && !baseline.map(\.id).contains($0.id) }) { item in
                                Button(item.name) {
                                    let replacement = Coach32Planner.replacement(movement, with: item, request: request)
                                    changes.removeAll { $0.exerciseID == movement.id }
                                    changes.append(.substitute(exerciseID: movement.id, replacement: replacement))
                                }
                            }
                        }
                        Button("恢复基线此动作") { changes.removeAll { $0.exerciseID == movement.id } }
                    }
                }
            } else {
                ForEach($day.movements) { $movement in
                    Section {
                        DisclosureGroup {
                        Text(movement.exercise.loadGuidance).font(.caption)
                        if movement.specialPrescriptionReviewed != nil {
                            Toggle("已逐组核对特殊处方", isOn: Binding(get: { movement.specialPrescriptionReviewed == true }, set: { movement.specialPrescriptionReviewed = $0 }))
                        }
                        ForEach($movement.exercise.plannedSets) { $set in
                            VStack(alignment: .leading, spacing: 6) {
                                Text("第\((movement.exercise.plannedSets.firstIndex { $0.id == set.id } ?? 0) + 1)组 · \(set.prescription?.label ?? "工作组")")
                                    .font(.subheadline.weight(.semibold))
                                TextField("重量", value: $set.weight, format: .number).keyboardType(.decimalPad)
                                    .focused($focusedInput, equals: .weight(set.id))
                                Picker("重量口径", selection: $set.weightSide) {
                                    ForEach(MeasurementSide.allCases) { Text($0.title).tag($0) }
                                }
                                Picker("次数侧别", selection: $set.repsSide) {
                                    ForEach(MeasurementSide.allCases) { Text($0.title).tag($0) }
                                }
                                Stepper("次数\(set.reps)", value: Binding(get: { set.reps }, set: { count in
                                    set.reps = count; set.prescription?.repsLower = count
                                    set.prescription?.repsUpper = max(count,set.prescription?.repsUpper ?? count)
                                }), in: 1...100)
                                if set.prescription != nil {
                                    Stepper("目标次数下限 \(set.prescription?.repsLower ?? set.reps)", value: Binding(
                                        get: { set.prescription?.repsLower ?? set.reps }, set: { set.prescription?.repsLower = $0 }), in: 1...100)
                                    Stepper("目标次数上限 \(set.prescription?.repsUpper ?? set.reps)", value: Binding(
                                        get: { set.prescription?.repsUpper ?? set.reps }, set: { set.prescription?.repsUpper = $0 }), in: 1...100)
                                    Stepper("休息下限 \(set.prescription?.restLowerSeconds ?? 0)秒", value: Binding(
                                        get: { set.prescription?.restLowerSeconds ?? 0 }, set: { set.prescription?.restLowerSeconds = $0 }), in: 0...600, step: 10)
                                    Stepper("休息上限 \(set.prescription?.restUpperSeconds ?? 0)秒", value: Binding(
                                        get: { set.prescription?.restUpperSeconds ?? 0 }, set: { set.prescription?.restUpperSeconds = $0 }), in: 0...600, step: 10)
                                    TextField("努力程度与停止条件", text: Binding(
                                        get: { set.prescription?.effortCue ?? "" }, set: { set.prescription?.effortCue = $0 }), axis: .vertical)
                                        .focused($focusedInput, equals: .cue(set.id))
                                        .accessibilityLabel("努力程度与停止条件")
                                        .accessibilityIdentifier("32组-努力条件-\(set.id)")
                                } else {
                                    Text("次数、休息与停止条件待核对。")
                                }
                            }
                        }
                        ForEach(movement.evidence, id: \.self) { Text("历史／来源：" + $0).font(.footnote) }
                        ForEach(movement.unknowns, id: \.self) { Text("待校准：" + $0).font(.footnote) }
                        ExerciseExplanationButton(exerciseID: movement.exercise.catalogExerciseID,
                            name: movement.exercise.displayTitle, equipment: movement.exercise.equipment, showsName: true,
                            lookupName: movement.exercise.catalogName)
                        } label: { movementHeader(movement) }
                    }
                }.onMove { day.movements.move(fromOffsets: $0, toOffset: $1) }
            }
            Section("完整复核") {
                Coach32CourseSummary(day: reviewed, input: input)
                ForEach(reviewed.blockers, id: \.self) { Text($0).foregroundStyle(.red) }
                Text("可保留尚有缺口的草案；正式安排仍需整课、恢复、周覆盖和最新来源全部核验。")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if canEdit {
                VStack(spacing: 8) {
                    if let error {
                        Text(error).font(.caption).foregroundStyle(.red)
                            .accessibilityIdentifier("周计划-编辑错误")
                    }
                    TextField(adjusted ? "本日调整原因" : "本次修改原因", text: $reason)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedInput, equals: .reason)
                        .accessibilityIdentifier("32组-调整原因")
                    Button("保存本日新版本") {
                        let candidate = reviewed
                        guard !candidate.movements.isEmpty else { error = "调整后课程不能为空。"; return }
                        saveAndDismiss { try save(candidate,reason) }
                    }
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                    .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 14))
                    .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("32组-保存本日新版本")
                }.padding(16).background(AppTheme.background)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("32组-底部操作")
            }
        }
        .navigationTitle(original.localDay)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { EditButton() }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { focusedInput = nil }
            }
        }
    }
    private func movementHeader(_ movement: CoachWeekMovement) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ExerciseArtworkView(exerciseID: movement.exercise.catalogExerciseID,
                name: movement.exercise.catalogName, size: 64)
            VStack(alignment: .leading, spacing: 6) {
                Text(movement.exercise.displayTitle).font(.headline)
                Text(movement.exercise.equipment).font(.caption).foregroundStyle(.secondary)
                Text(CoachWeekDayPresentation.dose(sets: [movement.exercise.plannedSets], movementCount: 1))
                    .font(.caption)
                Text("展开逐组目标与编辑").font(.caption.weight(.semibold))
            }
        }.padding(.vertical, 6)
            .accessibilityIdentifier("周计划-动作-\(movement.id.uuidString)")
    }
    private func saveAndDismiss(_ action: () throws -> Void) {
        focusedInput = nil
        do { try action(); error = nil; dismiss() }
        catch { self.error = error.localizedDescription }
    }
    private func retainedCount(_ movement: CoachWeekMovement) -> Int {
        for change in changes where change.exerciseID == movement.id {
            if case .retainSets(_, let ids) = change { return ids.count }
        }
        return movement.exercise.plannedSets.count
    }
}
