import SwiftData
import SwiftUI

struct ScheduledPlanEditor: View {
    private enum InputSheet: Identifiable {
        case strengthPicker(UUID?)
        case strengthSetup(UUID)
        case cardioPicker

        var id: String {
            switch self {
            case .strengthPicker(let id): return "picker-\(id?.uuidString ?? "add")"
            case .strengthSetup(let id): return "setup-\(id.uuidString)"
            case .cardioPicker: return "cardio"
            }
        }
    }

    let baseline: ScheduledPlanEditBaseline
    let localDay: String
    let onSaved: (ScheduledWorkout) -> Void

    @Query private var catalog: [Exercise]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @FocusState private var textInputFocused: Bool
    @State private var kind: ScheduledPlanKind
    @State private var strength: StrengthScheduledPlanDraft
    @State private var cardioChoice: CardioScheduledPlanChoice?
    @State private var minutes: String
    @State private var cardioNotes: String
    @State private var rope: JumpRopeMenuInput
    @State private var ropeNotes: String
    @State private var inputSheet: InputSheet?
    @State private var expandedStrength: Set<UUID> = []
    @State private var historyReferenceDates: [UUID: Date] = [:]
    @State private var preview: ScheduledPlanDraft?
    @State private var showsFullPreview = false
    @State private var expandedPreview: Set<UUID> = []
    @State private var error: String?

    init(baseline: ScheduledPlanEditBaseline, localDay: String, replacingExerciseID: UUID?,
         onSaved: @escaping (ScheduledWorkout) -> Void) {
        self.baseline = baseline
        self.localDay = localDay
        self.onSaved = onSaved
        _kind = State(initialValue: baseline.kind)
        var strength = StrengthScheduledPlanDraft(muscleGroups: [], defaultPlanPattern: .fixed, exercises: [])
        var choice: CardioScheduledPlanChoice?
        var minutes = ""
        var cardioNotes = ""
        var rope = JumpRopeMenuInput()
        var ropeNotes = ""
        switch baseline.draft {
        case .strength(let draft):
            strength = draft
        case .cardio(let draft):
            choice = CardioScheduledPlanChoice(exerciseID: draft.exerciseID, exerciseName: draft.exerciseName)
            minutes = Self.minutes(draft.targetSeconds)
            cardioNotes = draft.notes
        case .jumpRope(let draft):
            rope = JumpRopeMenuInput(count: draft.targetCount.map(String.init) ?? "",
                activeMinutes: Self.minutes(draft.activeSeconds), elapsedMinutes: Self.minutes(draft.elapsedSeconds))
            ropeNotes = draft.notes
        case nil:
            break
        }
        _strength = State(initialValue: strength)
        _cardioChoice = State(initialValue: choice)
        _minutes = State(initialValue: minutes)
        _cardioNotes = State(initialValue: cardioNotes)
        _rope = State(initialValue: rope)
        _ropeNotes = State(initialValue: ropeNotes)
        if let replacingExerciseID {
            _inputSheet = State(initialValue: baseline.kind == .cardio ? .cardioPicker : .strengthPicker(replacingExerciseID))
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Label(localDay, systemImage: "calendar")
                            .font(.caption).foregroundStyle(AppTheme.secondaryText)
                        if let preview {
                            previewContent(preview)
                        } else {
                            Picker("训练类型", selection: $kind) {
                                ForEach(ScheduledPlanKind.allCases) { type in Text(type.title).tag(type) }
                            }
                            .trainingEntryField(label: "训练类型")
                            .accessibilityIdentifier("计划编辑-训练类型")
                            draftFields
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, AppTheme.trainingPageMargin)
                    .padding(.vertical, 18)
                }
                .id(preview != nil)
                .accessibilityIdentifier(preview == nil ? "计划编辑-正文" : "计划确认-正文")
                .scrollDismissesKeyboard(.interactively)
                if !textInputFocused { planFooter }
            }
            .sprintPage()
                .navigationTitle(preview == nil ? "编辑计划" : "确认计划")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        if preview != nil {
                            Button("返回编辑") { preview = nil }
                                .accessibilityIdentifier("计划编辑-返回编辑")
                        } else {
                            Button("取消") { dismiss() }
                        }
                    }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("完成") {
                            textInputFocused = false
                            KeyboardDismissal.dismiss()
                        }
                        .accessibilityIdentifier(kind == .jumpRope ? "跳绳菜单-收起键盘" : "计划编辑-收起键盘")
                    }
                }
                .sheet(item: $inputSheet) { sheet in
                    switch sheet {
                    case .strengthPicker(let replacing):
                        let excluded = Set(strength.exercises.map(\.exerciseID))
                            .union(catalog.filter { !ScheduledPlanEditService.isStrengthExercise($0) }.map(\.id))
                        let setCount = replacing.flatMap { id in
                            strength.exercises.first { $0.exerciseID == id }?.plannedSets.count
                        }
                        ExercisePickerSheet(title: replacing == nil ? "添加动作" : "替换动作",
                            excludedExerciseIDs: excluded, defaultSetCount: setCount, existingCatalogOnly: true,
                            onConfiguredSelect: { exercise, setup in
                                applyStrength(exerciseID: exercise.id, setup: setup, replacing: replacing)
                            }, onSelect: { _ in })
                    case .strengthSetup(let exerciseID):
                        if let exercise = catalog.first(where: { $0.id == exerciseID }),
                           let input = strength.exercises.first(where: { $0.exerciseID == exerciseID }) {
                            ExerciseSetupSheet(exercise: exercise, draft: ExerciseSetupDraft(pattern: input.planPattern,
                                plannedSets: input.plannedSets, restSeconds: input.restSeconds,
                                previousDate: historyReferenceDates[exerciseID])) { setup in
                                applyStrength(exerciseID: exerciseID, setup: setup, replacing: exerciseID)
                            }
                        }
                    case .cardioPicker:
                        cardioPicker
                    }
                }
                .alert("无法保存计划", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                    Button("知道了", role: .cancel) { error = nil }
                } message: { Text(error ?? "") }
        }
    }

    private var planFooter: some View {
        Group {
            if let preview {
                Button { save(preview) } label: {
                    Label("保存计划", systemImage: "checkmark")
                }.buttonStyle(SprintPrimaryButtonStyle()).accessibilityIdentifier("计划编辑-确认保存")
            } else {
                Button {
                    KeyboardDismissal.dismiss()
                    showsFullPreview = false
                    expandedPreview = []
                    preview = candidate
                } label: {
                    Label("预览并保存", systemImage: "arrow.right")
                }.buttonStyle(SprintPrimaryButtonStyle())
                    .disabled(candidate == nil || candidate == baseline.draft)
                    .accessibilityIdentifier("计划编辑-预览")
            }
        }
        .padding(.horizontal, AppTheme.trainingPageMargin)
        .padding(.vertical, 10)
        .background(AppTheme.background)
        .overlay(alignment: .top) { Rectangle().fill(AppTheme.line).frame(height: 0.5) }
    }

    @ViewBuilder private var draftFields: some View {
        switch kind {
        case .strength:
            strengthFields
        case .cardio:
            Button { inputSheet = .cardioPicker } label: {
                HStack {
                    Text(cardioChoice?.exerciseName ?? "选择有氧项目")
                    Spacer()
                    Image(systemName: "arrow.left.arrow.right").accessibilityHidden(true)
                }.trainingEntryField().contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("计划编辑-有氧项目")
            TextField("可留空", text: $minutes)
                .keyboardType(.decimalPad).focused($textInputFocused)
                .accessibilityLabel("计划时长（分钟）").accessibilityIdentifier("计划编辑-有氧时长")
                .trainingEntryField(label: "计划时长（分钟）")
            TextField("分段与备注（可选）", text: $cardioNotes, axis: .vertical)
                .lineLimit(3...7).focused($textInputFocused).trainingEntryField().accessibilityIdentifier("计划编辑-有氧备注")
        case .jumpRope:
            JumpRopeMenuFields(input: $rope, scope: "计划", flatRows: true, showsKeyboardToolbar: false)
            TextField("间歇或训练备注（可选）", text: $ropeNotes, axis: .vertical)
                .lineLimit(3...7).focused($textInputFocused).trainingEntryField().accessibilityIdentifier("计划编辑-跳绳备注")
        }
    }

    private var strengthFields: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(strength.exercises.enumerated()), id: \.element.exerciseID) { index, input in
                let id = input.exerciseID
                let exercise = catalog.first { $0.id == id }
                let name = exercise?.displayName ?? "动作已不在动作库"
                VStack(alignment: .leading, spacing: 6) {
                    TrainingExerciseHeader(exerciseID: id, name: exercise?.name ?? name, title: name,
                        subtitle: exerciseSubtitle(input, equipment: exercise?.equipment),
                        expanded: expandedStrength.contains(id), identifier: "计划编辑-动作-\(id.uuidString)",
                        spokenTitle: name + "，" + exerciseSubtitle(input, equipment: exercise?.equipment),
                        announcesExpansion: true, onToggle: {
                            if expandedStrength.contains(id) { expandedStrength.remove(id) }
                            else { expandedStrength.insert(id) }
                        }) {
                        TrainingRowAction(symbol: "arrow.left.arrow.right", label: "替换\(name)",
                            identifier: "计划编辑-替换-\(id.uuidString)") {
                            inputSheet = .strengthPicker(id)
                        }
                        Menu {
                            Button("调整目标", systemImage: "slider.horizontal.3") { inputSheet = .strengthSetup(id) }
                                .disabled(exercise?.isArchived != false)
                            Button("上移", systemImage: "arrow.up") { strength.exercises.swapAt(index, index - 1) }.disabled(index == 0)
                            Button("下移", systemImage: "arrow.down") { strength.exercises.swapAt(index, index + 1) }
                                .disabled(index == strength.exercises.count - 1)
                            Button("移除动作", systemImage: "minus.circle", role: .destructive) {
                                strength.exercises.removeAll { $0.exerciseID == id }
                                expandedStrength.remove(id)
                                historyReferenceDates[id] = nil
                            }
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                        }.accessibilityLabel("\(name)更多操作")
                    }
                    historyReference(for: id, scope: "计划编辑")
                    if expandedStrength.contains(id) {
                        setGrid(input, exercise: exercise, scope: "计划编辑")
                            .padding(.vertical, 8)
                        Button { inputSheet = .strengthSetup(id) } label: {
                            Label("调整逐组目标", systemImage: "slider.horizontal.3")
                                .font(.subheadline.weight(.semibold))
                                .frame(minHeight: AppTheme.minimumTouchTarget)
                        }.buttonStyle(.plain)
                            .disabled(exercise?.isArchived != false)
                            .accessibilityIdentifier("计划编辑-逐组目标-\(id.uuidString)")
                        TextField("添加说明（可选）", text: Binding(
                            get: { strength.exercises.first { $0.exerciseID == id }?.exerciseNotes ?? exercise?.notes ?? "" },
                            set: { notes in
                                guard let row = strength.exercises.firstIndex(where: { $0.exerciseID == id }) else { return }
                                strength.exercises[row].exerciseNotes = notes
                            }
                        ), axis: .vertical)
                        .lineLimit(2...6)
                        .focused($textInputFocused)
                        .trainingEntryField(label: "本次动作说明")
                        .accessibilityLabel("本次动作说明")
                        .accessibilityIdentifier("计划编辑-本次动作说明-\(id.uuidString)")
                    }
                }
            }
            Button { inputSheet = .strengthPicker(nil) } label: {
                Label("添加动作", systemImage: "plus.circle").frame(minHeight: 44)
            }.buttonStyle(.plain).accessibilityIdentifier("计划编辑-添加动作")
        }
    }

    private var cardioPicker: some View {
        NavigationStack {
            let choices = ScheduledPlanEditService.cardioChoices(from: catalog)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SprintContextHeader(
                        eyebrow: "切换有氧项目",
                        title: "选择本次有氧",
                        trailingSymbol: cardioSymbol(for: cardioChoice?.exerciseName ?? "")
                    )
                    if choices.isEmpty {
                        Text("动作库里没有可选的常规有氧项目")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .softCardSurface()
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("可选有氧运动")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.secondaryText)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(choices) { choice in
                                let selected = choice == cardioChoice
                                let shape = RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                                Button {
                                    pickCardio(choice)
                                    inputSheet = nil
                                } label: {
                                    HStack(spacing: 14) {
                                        SprintIconBadge(
                                            systemName: cardioSymbol(for: choice.exerciseName),
                                            size: 44,
                                            tone: selected ? .lime : .surface,
                                            iconColor: AppTheme.ink
                                        )
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(choice.exerciseName)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(AppTheme.ink)
                                                .fixedSize(horizontal: false, vertical: true)
                                            Text(cardioSubtitle(for: choice.exerciseName))
                                                .font(.caption)
                                                .foregroundStyle(AppTheme.secondaryText)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        Spacer(minLength: 8)
                                        if selected {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(AppTheme.ink)
                                                .frame(width: 26, height: 26)
                                                .background(AppTheme.accent, in: Circle())
                                                .accessibilityHidden(true)
                                        }
                                    }
                                    .padding(14)
                                    .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                                    .background(AppTheme.background, in: shape)
                                    .overlay {
                                        shape.strokeBorder(selected ? AppTheme.ink : AppTheme.line, lineWidth: selected ? 1.5 : 1)
                                    }
                                    .contentShape(shape)
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(selected ? .isSelected : [])
                                .accessibilityIdentifier("计划编辑-有氧选项-" + choice.exerciseName)
                            }
                        }
                    }
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 18)
            }
            .sprintPage().navigationTitle("选择有氧项目").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { inputSheet = nil } } }
        }
    }

    private func cardioSymbol(for name: String) -> String {
        if name.contains("椭圆") { return "figure.elliptical" }
        if name.contains("跑") || name.contains("爬坡") || name.contains("走") { return "figure.run" }
        if name.contains("户外") || name.contains("骑行") { return "figure.outdoor.cycle" }
        return CardioWorkoutPresentation.symbol(name: name, muscle: "有氧", equipment: "", unit: .second) ?? "figure.indoor.cycle"
    }

    private func cardioSubtitle(for name: String) -> String {
        if name.contains("椭圆") { return "低冲击全身有氧 · 关节友好" }
        if name.contains("跑") || name.contains("爬坡") || name.contains("走") { return "坡度有氧 · 持续燃脂与下肢耐力" }
        if name.contains("户外") || name.contains("骑行") { return "户外耐力骑行 · 同步心率与距离" }
        if name.contains("单车") { return "室内固定单车 · 稳定心率与阻力控制" }
        return "常规有氧训练"
    }

    private func exerciseSubtitle(_ input: DailyPlanExerciseInput, equipment: String?) -> String {
        let count = "\(input.plannedSets.count) 组"
        guard let equipment, !equipment.isEmpty else { return count }
        return "\(count) · \(equipment)"
    }

    @ViewBuilder private func historyReference(for id: UUID, scope: String) -> some View {
        if let date = historyReferenceDates[id] {
            Text("历史参考 · \(TrainingLocalDate.key(date))")
                .font(.caption).foregroundStyle(AppTheme.secondaryText)
                .accessibilityIdentifier("\(scope)-历史参考-\(id.uuidString)")
        }
    }

    private func setGrid(_ input: DailyPlanExerciseInput, exercise: Exercise?, scope: String) -> SavedPlanSetGrid {
        let name = exercise?.name ?? "动作已不在动作库"
        let equipment = exercise?.equipment ?? ""
        let targets = SavedPlanSetTargets(exerciseID: input.exerciseID, exerciseName: name, equipment: equipment,
            unit: exercise?.volumeUnit ?? .kilogram, plannedSets: input.plannedSets, restSeconds: input.restSeconds)
        return SavedPlanSetGrid(targets: targets, exerciseName: name, equipment: equipment, scope: scope,
            showsPrescriptionDetails: true)
    }

    @ViewBuilder private func previewContent(_ draft: ScheduledPlanDraft) -> some View {
        let headerSymbol: String = switch draft {
        case .strength: "dumbbell"
        case .cardio(let cardio): cardioSymbol(for: cardio.exerciseName)
        case .jumpRope: "figure.jumprope"
        }
        SprintContextHeader(
            title: draft.kind.title,
            subtitle: draft.kind != baseline.kind ? "将这堂\(baseline.kind.title)改为\(draft.kind.title)" : nil,
            trailingSymbol: headerSymbol
        )
        switch draft {
        case .strength(let draft):
            strengthPreview(draft)
        case .cardio(let draft):
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    SprintIconBadge(systemName: cardioSymbol(for: draft.exerciseName), size: 42, tone: .white)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(draft.exerciseName).font(.headline).foregroundStyle(AppTheme.ink)
                        Text("计划变更确认").font(.caption).foregroundStyle(AppTheme.secondaryText)
                    }
                    Spacer(minLength: 0)
                }
                Rectangle().fill(AppTheme.line).frame(height: 0.5)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Label("计划时长", systemImage: "clock")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText)
                    Spacer()
                    if let seconds = draft.targetSeconds {
                        (Text(Self.minutes(seconds))
                            .font(.title2.bold().monospacedDigit())
                            .foregroundStyle(AppTheme.ink)
                         + Text(" 分钟")
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText))
                    } else {
                        Text("计划时长待定").font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.ink)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .softCardSurface(padding: 16)
            if !draft.notes.isEmpty {
                SprintFormSection(title: "训练说明") {
                    HStack(alignment: .top, spacing: 12) {
                        SprintIconBadge(systemName: "note.text", size: 34, tone: .surface, iconColor: AppTheme.ink)
                        Text(draft.notes)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                }
            }
        case .jumpRope(let draft):
            HStack(spacing: 12) {
                SprintIconBadge(systemName: "figure.jumprope", size: 42, tone: .white)
                VStack(alignment: .leading, spacing: 3) {
                    Text(draft.summary).font(.headline).foregroundStyle(AppTheme.ink)
                    Text("计划变更确认").font(.caption).foregroundStyle(AppTheme.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .softCardSurface(padding: 16)
            if !draft.notes.isEmpty {
                SprintFormSection(title: "训练说明") {
                    HStack(alignment: .top, spacing: 12) {
                        SprintIconBadge(systemName: "note.text", size: 34, tone: .surface, iconColor: AppTheme.ink)
                        Text(draft.notes)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                }
            }
        }
    }

    private func strengthPreview(_ draft: StrengthScheduledPlanDraft) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            let changes = strengthChanges(for: draft)
            if !changes.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("本次变更").font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("计划确认-变更摘要")
                    ForEach(changes) { change in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(change.title).font(.subheadline.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                            Text(change.detail).font(.caption).foregroundStyle(AppTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                            if change.showsReference { historyReference(for: change.id, scope: "计划确认") }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
            }
            Button { showsFullPreview.toggle() } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("完整计划").font(.subheadline.weight(.semibold))
                        let sets = draft.exercises.reduce(0) { $0 + $1.plannedSets.count }
                        Text("\(draft.exercises.count) 个动作 · \(sets) 组")
                            .font(.caption).foregroundStyle(AppTheme.secondaryText)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: showsFullPreview ? "chevron.up" : "chevron.down")
                        .font(.caption.bold()).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTouchTarget, alignment: .leading)
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityValue(showsFullPreview ? "已展开" : "已收起")
                .accessibilityIdentifier("计划确认-完整计划")
            if showsFullPreview {
                ForEach(draft.exercises, id: \.exerciseID) { input in
                    let id = input.exerciseID
                    let exercise = catalog.first { $0.id == id }
                    let name = exercise?.displayName ?? "动作已不在动作库"
                    let subtitle = exerciseSubtitle(input, equipment: exercise?.equipment)
                    VStack(alignment: .leading, spacing: 0) {
                        TrainingExerciseHeader(exerciseID: id, name: exercise?.name ?? name, title: name,
                            subtitle: subtitle, expanded: expandedPreview.contains(id),
                            identifier: "计划确认-动作-\(id.uuidString)", spokenTitle: name + "，" + subtitle,
                            announcesExpansion: true, onToggle: {
                                if expandedPreview.contains(id) { expandedPreview.remove(id) }
                                else { expandedPreview.insert(id) }
                            }) { EmptyView() }
                        if expandedPreview.contains(id) {
                            setGrid(input, exercise: exercise, scope: "计划确认")
                                .padding(.vertical, 12)
                            if let notes = input.exerciseNotes ?? exercise?.notes, !notes.isEmpty {
                                Text(notes).font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    private struct StrengthChange: Identifiable {
        let id: UUID
        let title: String
        let detail: String
        let showsReference: Bool
    }

    private func strengthChanges(for draft: StrengthScheduledPlanDraft) -> [StrengthChange] {
        let original: [DailyPlanExerciseInput]
        if case .strength(let plan) = baseline.draft { original = plan.exercises }
        else { original = [] }

        let currentIDs = draft.exercises.map(\.exerciseID)
        let originalIDs = original.map(\.exerciseID)
        let originalOrder = originalIDs.filter(currentIDs.contains)
        let currentOrder = currentIDs.filter(originalIDs.contains)
        func name(_ id: UUID) -> String { catalog.first { $0.id == id }?.displayName ?? "动作已不在动作库" }

        let currentChanges = draft.exercises.enumerated().compactMap { index, item -> StrengthChange? in
            let id = item.exerciseID
            let exerciseName = name(id)
            guard let before = original.first(where: { $0.exerciseID == id }) else {
                return StrengthChange(id: id, title: "添加 \(exerciseName)",
                    detail: "第 \(index + 1) 项 · \(item.plannedSets.count) 组", showsReference: true)
            }
            var details: [String] = []
            if originalOrder.firstIndex(of: id) != currentOrder.firstIndex(of: id) {
                details.append("现为第 \(index + 1) 项")
            }
            if item.plannedSets.count != before.plannedSets.count {
                details.append("\(before.plannedSets.count) 组改为 \(item.plannedSets.count) 组")
            } else if item.plannedSets != before.plannedSets {
                details.append("逐组目标已调整")
            }
            if item.restSeconds != before.restSeconds {
                details.append("组间休息 \(before.restSeconds) 秒改为 \(item.restSeconds) 秒")
            }
            if item.planPattern != before.planPattern { details.append("训练方式改为\(item.planPattern.title)") }
            if item.exerciseNotes != before.exerciseNotes {
                if let notes = item.exerciseNotes, !notes.isEmpty { details.append(notes) }
                else { details.append("已清空本次动作说明") }
            }
            guard !details.isEmpty else { return nil }
            return StrengthChange(id: id, title: exerciseName, detail: details.joined(separator: "\n"),
                showsReference: true)
        }
        let removed = original.enumerated().compactMap { index, item -> StrengthChange? in
            let id = item.exerciseID
            guard !currentIDs.contains(id) else { return nil }
            return StrengthChange(id: id, title: "移除 \(name(id))", detail: "原第 \(index + 1) 项",
                showsReference: false)
        }
        return currentChanges + removed
    }

    private var candidate: ScheduledPlanDraft? {
        switch kind {
        case .strength:
            guard !strength.exercises.isEmpty,
                  strength.exercises.allSatisfy({ input in
                      !input.plannedSets.isEmpty && input.plannedSets.allSatisfy { $0.reps > 0 && $0.weight.isFinite && $0.weight >= 0 }
                  }) else { return nil }
            var draft = strength
            if draft.muscleGroups.isEmpty {
                draft.muscleGroups = Array(Set(draft.exercises.compactMap { input in
                    catalog.first { $0.id == input.exerciseID }?.muscleGroup
                })).sorted()
            }
            return draft.muscleGroups.isEmpty ? nil : .strength(draft)
        case .cardio:
            guard let cardioChoice else { return nil }
            let value = minutes.trimmingCharacters(in: .whitespacesAndNewlines)
            var seconds: Int?
            if !value.isEmpty {
                guard let amount = TrainingNumericInput.parseDecimal(value),
                      (1...86_400).contains((amount * 60).rounded()) else { return nil }
                seconds = Int((amount * 60).rounded())
            }
            return .cardio(.init(exerciseID: cardioChoice.exerciseID, exerciseName: cardioChoice.exerciseName,
                targetSeconds: seconds, notes: cardioNotes))
        case .jumpRope:
            guard rope.isValid else { return nil }
            return .jumpRope(.init(targetCount: rope.countValue, activeSeconds: rope.activeSeconds,
                elapsedSeconds: rope.elapsedSeconds, notes: ropeNotes))
        }
    }

    private func applyStrength(exerciseID: UUID, setup: ExerciseSetupDraft, replacing: UUID?) {
        let index = strength.exercises.firstIndex { $0.exerciseID == replacing }
        let prior = index.map { strength.exercises[$0] }
        let sameExercise = prior?.exerciseID == exerciseID
        let plans = setup.plannedSets.map { updated -> WorkoutSetPlan in
            var updated = updated
            if sameExercise, let before = prior?.plannedSets.first(where: { $0.id == updated.id }),
               var prescription = before.prescription {
                if before.reps != updated.reps {
                    prescription.repsLower = updated.reps
                    prescription.repsUpper = updated.reps
                }
                if before.weight != updated.weight {
                    prescription.effortCue = nil
                }
                if prior?.restSeconds != setup.restSeconds {
                    prescription.restLowerSeconds = setup.restSeconds
                    prescription.restUpperSeconds = setup.restSeconds
                }
                updated.prescription = prescription
            }
            return updated
        }
        let input = DailyPlanExerciseInput(exerciseID: exerciseID, plannedSets: plans, planPattern: setup.pattern,
            patternSource: sameExercise && prior?.planPattern == setup.pattern ? (prior?.patternSource ?? .exerciseOverride) : .exerciseOverride,
            restSeconds: setup.restSeconds, exerciseNotes: sameExercise ? prior?.exerciseNotes : nil)
        if !sameExercise {
            if let replacing {
                historyReferenceDates[replacing] = nil
                expandedStrength.remove(replacing)
            }
            historyReferenceDates[exerciseID] = setup.previousDate
        }
        if let index { strength.exercises[index] = input }
        else { strength.exercises.append(input) }
    }

    private func pickCardio(_ choice: CardioScheduledPlanChoice) {
        if let previous = cardioChoice, previous != choice {
            let oldIntroduction = "本次做\(previous.exerciseName)。"
            if cardioNotes.hasPrefix(oldIntroduction) {
                cardioNotes.replaceSubrange(cardioNotes.startIndex..<cardioNotes.index(cardioNotes.startIndex,
                    offsetBy: oldIntroduction.count), with: "本次做\(choice.exerciseName)。")
            }
        }
        cardioChoice = choice
    }

    private func save(_ draft: ScheduledPlanDraft) {
        do {
            let updated = try ScheduledPlanEditService.save(draft, expected: baseline, in: context)
            onSaved(updated)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    private static func minutes(_ seconds: Int?) -> String {
        guard let seconds else { return "" }
        return (Double(seconds) / 60).formatted(.number.precision(.fractionLength(0...3))
            .grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
}

struct TrainingPlanDateSwapSheet: View {
    let firstID: UUID
    let onSaved: () -> Void
    @Query(filter: #Predicate<ScheduledWorkout> { $0.statusRaw == "planned" })
    private var planned: [ScheduledWorkout]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var candidateDateWidth: CGFloat = 78
    private static let compactReview = PresentationDetent.height(330)
    @State private var preview: ScheduleSwapPreview?
    @State private var reviewDetent = TrainingPlanDateSwapSheet.compactReview
    @State private var error: String?

    private var usesCompactReview: Bool {
        preview != nil && !dynamicTypeSize.isAccessibilitySize
    }

    private var source: ScheduledWorkout? {
        planned.first { $0.id == firstID }
    }

    private var candidates: [ScheduledWorkout] {
        guard let source else { return [] }
        let day = TrainingScheduleDate.localDay(source)
        return planned.filter { TrainingScheduleDate.localDay($0) != day }
            .sorted {
                let firstKey = TrainingScheduleDate.localDay($0)
                let secondKey = TrainingScheduleDate.localDay($1)
                return firstKey == secondKey ? $0.templateName < $1.templateName : firstKey < secondKey
            }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    if let source {
                        sourceCard(source)
                    }
                    candidateSelection
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 16)
            }
            .sprintPage()
            .navigationTitle("选日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { cancelButton }
            }
            .navigationDestination(isPresented: Binding(
                get: { preview != nil },
                set: { if !$0 { preview = nil } }
            )) {
                if let preview { confirmation(preview) }
            }
        }
        .presentationDetents(usesCompactReview ? [Self.compactReview, .large] : [.large], selection: Binding(
            get: { usesCompactReview ? reviewDetent : .large },
            set: { if usesCompactReview { reviewDetent = $0 } }
        ))
        .presentationDragIndicator(.visible)
        .presentationContentInteraction(.scrolls)
        .alert("无法互换", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("知道了", role: .cancel) { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private var cancelButton: some View {
        Button("关闭", systemImage: "xmark") { dismiss() }
            .labelStyle(.iconOnly)
            .accessibilityIdentifier("计划互换-取消")
    }

    private var dateAndTitleLayout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        } else {
            AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        }
    }

    private func sourceCard(_ source: ScheduledWorkout) -> some View {
        let day = TrainingScheduleDate.localDay(source)
        return dateAndTitleLayout {
            dayStamp(day, inverted: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(AppTheme.ink, in: RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
                .accessibilityLabel(day)
                .accessibilityIdentifier("计划互换-当前日期")

            VStack(alignment: .leading, spacing: 4) {
                Text("当前课次")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityAddTraits(.isHeader)
                Text(source.templateName)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(swapCardFill, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(AppTheme.line)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("计划互换-当前课次")
    }

    private var candidateSelection: some View {
        let available = candidates
        return VStack(alignment: .leading, spacing: 10) {
            Text("选择另一堂课")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if let first = available.first {
                let panel = RoundedRectangle(cornerRadius: 16)
                LazyVStack(spacing: 0) {
                    ForEach(available) { other in
                        if other.id != first.id {
                            Rectangle()
                                .fill(AppTheme.line)
                                .frame(height: 1)
                                .padding(.horizontal, 14)
                                .accessibilityHidden(true)
                        }
                        candidateRow(other)
                    }
                }
                .background(AppTheme.background)
                .clipShape(panel)
                .overlay { panel.strokeBorder(AppTheme.line).allowsHitTesting(false) }
            } else {
                Text("其他日期没有待练安排")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
                    .accessibilityIdentifier("计划互换-无候选")
            }
        }
    }

    private func candidateRow(_ other: ScheduledWorkout) -> some View {
        let day = TrainingScheduleDate.localDay(other)
        return Button {
            do {
                let next = try ScheduleService.previewSwap(firstID: firstID, secondID: other.id, in: context)
                reviewDetent = Self.compactReview
                preview = next
            } catch {
                self.error = error.localizedDescription
            }
        } label: {
            HStack(spacing: 12) {
                dateAndTitleLayout {
                    dayStamp(day)
                        .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : candidateDateWidth, alignment: .leading)
                    Text(other.templateName)
                        .font(.body.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(CandidateButtonStyle())
        .accessibilityLabel("\(other.templateName)，\(day)")
        .accessibilityHint("查看互换预览")
        .accessibilityIdentifier("计划互换-候选-" + other.id.uuidString)
    }

    private func confirmation(_ preview: ScheduleSwapPreview) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("互换后的安排")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityAddTraits(.isHeader)
                swapPair(preview)
                Text("仅交换这两堂课的日期")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                commitButton(preview)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.vertical, 16)
        }
        .accessibilityIdentifier("计划互换-预览")
        .sprintPage()
        .navigationTitle("互换预览")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { cancelButton }
        }
    }

    private var swapCardFill: LinearGradient {
        LinearGradient(colors: [AppTheme.elevatedSurface, AppTheme.background],
                       startPoint: .top, endPoint: .bottom)
    }

    private func swapPair(_ preview: ScheduleSwapPreview) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 38))
        let card = RoundedRectangle(cornerRadius: 16)
        return layout {
            swapDay(original: preview.first, incoming: preview.second, position: "第一天")
            if stacked {
                Divider().overlay { swapBadge }
                    .padding(.vertical, 12)
                    .accessibilityHidden(true)
            }
            swapDay(original: preview.second, incoming: preview.first, position: "第二天")
        }
        .padding(16)
        .background(swapCardFill, in: card)
        .overlay(alignment: .top) {
            if !stacked {
                ZStack(alignment: .top) {
                    Rectangle()
                        .fill(AppTheme.line)
                        .frame(width: 1)
                        .padding(.top, 30)
                        .padding(.bottom, 18)
                    swapBadge.padding(.top, 17)
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
        }
        .overlay { card.strokeBorder(AppTheme.line).allowsHitTesting(false) }
    }

    private var swapBadge: some View {
        Image(systemName: dynamicTypeSize.isAccessibilitySize ? "arrow.up.arrow.down" : "arrow.left.arrow.right")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(AppTheme.accent)
            .frame(width: 28, height: 28)
            .background(AppTheme.ink, in: Circle())
            .accessibilityHidden(true)
    }

    private func swapDay(original: ScheduleSwapPreview.Entry, incoming: ScheduleSwapPreview.Entry,
                         position: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            dayStamp(original.localDay, prominent: true)
                .accessibilityLabel(original.localDay)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("计划互换-\(position)-日期")
                .padding(.bottom, 8)
            Text(incoming.title)
                .font(.headline)
                .foregroundStyle(AppTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityValue("换入课次")
                .accessibilityIdentifier("计划互换-\(position)-换入")
            Text("原定 \(original.title)")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(original.title)
                .accessibilityValue("原定课次")
                .accessibilityIdentifier("计划互换-\(position)-原课次")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dayStamp(_ key: String, prominent: Bool = false, inverted: Bool = false) -> some View {
        let day = dateParts(key)
        let font: Font = prominent ? .title3.weight(.bold) : .subheadline.weight(.semibold)
        let date = Text(day.date).font(font.monospacedDigit()).foregroundColor(inverted ? .white : AppTheme.ink)
        let weekday = Text(day.weekday)
            .font(inverted ? .caption.weight(.semibold) : .caption)
            .foregroundColor(inverted ? AppTheme.accent : AppTheme.secondaryText)
        let separator = prominent && !dynamicTypeSize.isAccessibilitySize ? "  " : "\n"
        return (day.weekday.isEmpty ? date : Text("\(date)\(separator)\(weekday)"))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func dateParts(_ key: String) -> (date: String, weekday: String) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.timeZone = .current
        guard let date = TrainingLocalDate.date(key, timeZone: calendar.timeZone) else { return (key, "") }
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let weekday = calendar.component(.weekday, from: date)
        let yearPrefix = year == calendar.component(.year, from: .now) ? "" : "\(year)/"
        return ("\(yearPrefix)\(month)/\(day)", calendar.shortWeekdaySymbols[weekday - 1])
    }

    private func commitButton(_ preview: ScheduleSwapPreview) -> some View {
        Button("确认互换") {
            do {
                try ScheduleService.swap(preview, in: context)
                onSaved()
                dismiss()
            } catch {
                self.preview = nil
                self.error = error.localizedDescription
            }
        }
        .buttonStyle(SprintPrimaryButtonStyle())
        .accessibilityIdentifier("计划互换-确认")
    }

    private struct CandidateButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .foregroundStyle(AppTheme.ink)
                .background(configuration.isPressed ? AppTheme.elevatedSurface : AppTheme.background)
        }
    }
}

struct ScheduledPlanExerciseOrderEditor: View {
    let baseline: ScheduledPlanEditBaseline
    let snapshots: [ScheduledWorkoutExerciseSnapshot]
    let onSaved: (ScheduledWorkout) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: StrengthScheduledPlanDraft
    @State private var previewing = false
    @State private var errorMessage: String?

    init(baseline: ScheduledPlanEditBaseline, draft: StrengthScheduledPlanDraft,
         snapshots: [ScheduledWorkoutExerciseSnapshot], onSaved: @escaping (ScheduledWorkout) -> Void) {
        self.baseline = baseline
        self.snapshots = snapshots
        self.onSaved = onSaved
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SprintContextHeader(
                        eyebrow: previewing ? "保存前预览" : "待练计划排序",
                        title: previewing ? "确认后的顺序" : "调整动作顺序",
                        trailingSymbol: "arrow.up.arrow.down"
                    )
                    SprintFormSection(
                        title: previewing ? "排序结果" : "点按箭头调整顺序",
                        footer: previewing ? "仅更新这堂课的动作顺序，原有重量与次数目标保留。" : nil,
                        soft: previewing
                    ) {
                        ForEach(Array(draft.exercises.enumerated()), id: \.element.exerciseID) { index, input in
                            let snapshot = snapshots.first { $0.exerciseID == input.exerciseID }
                            TrainingExerciseOrderRow(rank: index + 1, exerciseID: input.exerciseID,
                                rawName: snapshot?.exerciseName ?? "未知动作",
                                title: snapshot?.displayName ?? "未知动作",
                                controls: previewing ? .preview : .move(
                                    up: index > 0 ? { move(input.exerciseID, by: -1) } : nil,
                                    down: index + 1 < draft.exercises.count ? { move(input.exerciseID, by: 1) } : nil))
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            if index < draft.exercises.count - 1 {
                                SprintFormDivider()
                            }
                        }
                    }
                    if previewing {
                        Button("保存顺序", action: save)
                            .buttonStyle(SprintPrimaryButtonStyle())
                            .accessibilityIdentifier("计划编辑-确认保存")
                    } else {
                        Button("预览并保存") { previewing = true }
                            .buttonStyle(SprintPrimaryButtonStyle())
                            .disabled(!hasChanges)
                            .accessibilityIdentifier("计划编辑-预览")
                    }
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 18)
            }
            .sprintPage()
            .navigationTitle(previewing ? "确认动作顺序" : "动作顺序")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if previewing {
                        Button("返回编辑") { previewing = false }
                    } else {
                        Button("取消") { dismiss() }
                    }
                }
            }
            .alert("无法保存计划", isPresented: Binding(get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
        .tint(AppTheme.ink)
    }

    private var hasChanges: Bool {
        ScheduledPlanDraft.strength(draft) != baseline.draft
    }

    private func move(_ exerciseID: UUID, by offset: Int) {
        guard let index = draft.exercises.firstIndex(where: { $0.exerciseID == exerciseID }),
              draft.exercises.indices.contains(index + offset) else { return }
        draft.exercises.swapAt(index, index + offset)
    }

    private func save() {
        guard previewing, hasChanges else { return }
        do {
            let updated = try ScheduledPlanEditService.save(.strength(draft), expected: baseline, in: context)
            onSaved(updated)
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}
