import SwiftData
import SwiftUI

struct ActivePlanRemainingEditor: View {
    enum Mode {
        case remaining
        case order
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var catalog: [Exercise]

    let sessionID: UUID
    var mode: Mode = .remaining
    let onSaved: () -> Void

    private typealias Group = WorkoutExerciseReplacementReview.SetState
    private typealias Movement = ActiveRemainingPlan.Movement

    private struct TargetInput {
        var weight: String?
        var reps: String?

        func target(for group: Group) -> ActiveRemainingPlanChanges.Target? {
            let count = reps?.trimmingCharacters(in: .whitespaces)
            let parsedWeight: Double? = if let weight {
                TrainingNumericInput.parseDecimal(weight)
            } else {
                group.targetWeight
            }
            guard let kg = parsedWeight,
                  let repetitions = count == nil ? group.targetReps : Int(count ?? ""),
                  kg.isFinite, kg >= 0, (1...86_400).contains(repetitions) else { return nil }
            return .init(weight: kg, reps: repetitions)
        }
    }

    @State private var review: ActiveRemainingPlan?
    @State private var order: [UUID] = []
    @State private var edits: [UUID: TargetInput] = [:]
    @State private var expanded: Set<UUID> = []
    @State private var pickingMovement: Movement?
    @State private var replacement: ActiveRemainingPlanChanges.Replacement?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let review {
                    VStack(alignment: .leading, spacing: 18) {
                        SprintContextHeader(
                            eyebrow: mode == .order ? "调整尚未开始的动作顺序" : "调整剩余未完成目标",
                            title: TrainingWorkoutPresentation.title(review.title),
                            trailingSymbol: mode == .order ? "arrow.up.arrow.down" : "slider.horizontal.3"
                        )
                        switch mode {
                        case .remaining:
                            if let invalidInputMessage {
                                Label(invalidInputMessage, systemImage: "exclamationmark.circle")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.orange)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .softCardSurface(padding: 12)
                            }
                            ForEach(orderedMovements) { movement in
                                movementRow(movement)
                            }
                            if !review.movements.contains(where: { !$0.editableSets.isEmpty }) {
                                Text("本次没有可调整的剩余组。")
                                    .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .softCardSurface()
                            }
                        case .order:
                            let movable = movableIDs
                            if movable.count < 2 {
                                Text("至少需要两个尚未开始且没有录入的动作才能调整顺序。")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .softCardSurface(padding: 14)
                                    .accessibilityIdentifier("remaining-order-unavailable")
                            }
                            SprintFormSection(title: "本次动作顺序") {
                                ForEach(Array(orderedMovements.enumerated()), id: \.element.id) { index, movement in
                                    orderRow(movement, rank: index + 1, movable: movable)
                                        .padding(.horizontal, 16).padding(.vertical, 6)
                                    if index < orderedMovements.count - 1 {
                                        SprintFormDivider()
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, mode == .remaining ? AppTheme.trainingPageMargin : AppTheme.pageMargin)
                    .padding(.vertical, 18)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .sprintPage()
            .navigationTitle(mode == .order ? "动作顺序" : "调整剩余")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(mode == .order ? "保存顺序" : "保存调整", action: save)
                        .disabled(changes == nil)
                        .accessibilityIdentifier("remaining-plan-save")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { KeyboardDismissal.dismiss() }
                }
            }
            .sheet(item: $pickingMovement) { movement in
                ExercisePickerSheet(title: "替换剩余动作",
                    excludedExerciseIDs: excludedExerciseIDs,
                    defaultSetCount: movement.editableSets.count,
                    existingCatalogOnly: true,
                    onConfiguredSelect: { exercise, draft in
                        replacement = .init(movementID: movement.id, exerciseID: exercise.id, configuration: draft)
                        for group in movement.editableSets { edits[group.id] = nil }
                        expanded.insert(movement.id)
                    }) { _ in }
            }
            .alert("无法调整本次训练", isPresented: Binding(get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } })) {
                Button("重新载入") { load() }
                Button("知道了", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
            .onAppear { if review == nil && errorMessage == nil { load() } }
        }
        .tint(AppTheme.ink)
    }

    private var orderedMovements: [Movement] {
        guard let review else { return [] }
        let byID = Dictionary(review.movements.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return order.compactMap { byID[$0] }
    }

    private var excludedExerciseIDs: Set<UUID> {
        Set(review?.movements.map(\.exerciseID) ?? []).union(catalog
            .filter { !WorkoutService.canUseInRemainingStrengthPlan($0) }.map(\.id))
    }

    private var movableIDs: [UUID] { orderedMovements.filter(\.canReorder).map(\.id) }

    private func orderRow(_ movement: Movement, rank: Int, movable: [UUID]) -> some View {
        let title = ExerciseDisplayNames.resolve(id: movement.exerciseID, rawName: movement.exerciseName).title
        let controls: TrainingExerciseOrderRow.Controls
        if let position = movable.firstIndex(of: movement.id) {
            controls = .move(up: position > 0 ? { move(movement.id, by: -1) } : nil,
                down: position + 1 < movable.count ? { move(movement.id, by: 1) } : nil)
        } else {
            controls = .locked
        }
        return TrainingExerciseOrderRow(rank: rank, exerciseID: movement.exerciseID, rawName: movement.exerciseName, title: title, controls: controls)
    }

    private func movementRow(_ movement: Movement) -> some View {
        let name = ExerciseDisplayNames.resolve(id: movement.exerciseID, rawName: movement.exerciseName).title
        let isExpanded = expanded.contains(movement.id)
        let isReplacing = replacement?.movementID == movement.id
        let editableIDs = Set(movement.editableSets.map(\.id))
        return VStack(alignment: .leading, spacing: 10) {
            TrainingExerciseHeader(exerciseID: movement.exerciseID, name: movement.exerciseName,
                title: name, subtitle: "\(movement.editableSets.count) 组可调整", expanded: isExpanded,
                identifier: "remaining-movement-\(movement.exerciseName)", announcesExpansion: true,
                onToggle: {
                    if isExpanded { expanded.remove(movement.id) } else { expanded.insert(movement.id) }
                }) {
                HStack(spacing: 4) {
                    if !movement.editableSets.isEmpty {
                        TrainingRowAction(symbol: "arrow.left.arrow.right", label: "替换\(name)剩余动作",
                            identifier: "remaining-replace-\(movement.exerciseName)") {
                            pickingMovement = movement
                        }
                        .disabled(replacement != nil && !isReplacing)
                    }
                    if let position = movableIDs.firstIndex(of: movement.id), movableIDs.count > 1 {
                        Menu {
                            Button("上移") { move(movement.id, by: -1) }.disabled(position == 0)
                            Button("下移") { move(movement.id, by: 1) }.disabled(position + 1 == movableIDs.count)
                        } label: {
                            Image(systemName: "arrow.up.arrow.down").frame(width: 44, height: 44)
                        }.accessibilityLabel("调整\(name)顺序")
                    }
                }
            }
            if isExpanded {
                if isReplacing, let replacement, let exercise = catalog.first(where: { $0.id == replacement.exerciseID }) {
                    HStack {
                        Text("换为 \(exercise.displayName) · \(replacement.configuration.plannedSets.count) 组")
                            .font(.subheadline)
                        Spacer()
                        Button("取消替换") { self.replacement = nil }
                            .font(.subheadline).frame(minHeight: 44)
                    }
                }
                ForEach(movement.sets, id: \.id) { group in
                    if editableIDs.contains(group.id) && isReplacing {
                        groupSummary(group, unit: movement.unit, status: "待替换", symbol: "arrow.left.arrow.right")
                    } else if editableIDs.contains(group.id) {
                        targetFields(group, unit: movement.unit)
                    } else {
                        groupSummary(group, unit: movement.unit, status: "已锁定", symbol: "lock")
                    }
                }
            }
        }
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) { Rectangle().fill(AppTheme.line).frame(height: 0.5) }
    }

    private func groupSummary(_ group: Group, unit: ExerciseVolumeUnit, status: String, symbol: String) -> some View {
        HStack {
            Text("第 \(group.setNumber) 组")
            if unit.recordsNumericLoad { Text("\(TrainingFormatters.weight(group.targetWeight)) \(unit.symbol)") }
            Text("\(group.targetReps) \(unit.recordsSingleAmount ? unit.symbol : "次")")
            Spacer()
            Label(status, systemImage: symbol)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(minHeight: 44)
    }

    private func targetFields(_ group: Group, unit: ExerciseVolumeUnit) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return layout {
            Text("第 \(group.setNumber) 组").font(.subheadline)
            if unit.recordsNumericLoad {
                HStack {
                    TextField("重量", text: input(group, field: \.weight, fallback: TrainingFormatters.weight(group.targetWeight)))
                        .keyboardType(.decimalPad)
                        .accessibilityLabel("第 \(group.setNumber) 组目标重量")
                        .accessibilityIdentifier("remaining-target-weight-\(group.setNumber)")
                    Text(unit.symbol).foregroundStyle(.secondary)
                }
            }
            HStack {
                TextField("目标", text: input(group, field: \.reps, fallback: String(group.targetReps)))
                    .keyboardType(.numberPad)
                    .accessibilityLabel("第 \(group.setNumber) 组目标\(unit.recordsSingleAmount ? unit.inputTitle : "次数")")
                    .accessibilityIdentifier("remaining-target-reps-\(group.setNumber)")
                Text(unit.recordsSingleAmount ? unit.symbol : "次").foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .textFieldStyle(.roundedBorder)
        .frame(minHeight: 46)
    }

    private func input(_ group: Group, field: WritableKeyPath<TargetInput, String?>, fallback: String) -> Binding<String> {
        Binding {
            edits[group.id]?[keyPath: field] ?? fallback
        } set: { value in
            var draft = edits[group.id] ?? .init()
            draft[keyPath: field] = value == fallback ? nil : value
            edits[group.id] = draft.weight == nil && draft.reps == nil ? nil : draft
        }
    }

    private var invalidInputMessage: String? {
        guard let review else { return nil }
        for group in review.movements.flatMap(\.editableSets) {
            guard let edit = edits[group.id] else { continue }
            if edit.target(for: group) == nil {
                return "请填写有效目标：重量需大于等于 0，次数或数值需在 1 至 86400 之间。"
            }
        }
        return nil
    }

    private var changes: ActiveRemainingPlanChanges? {
        guard let review else { return nil }
        var targets: [UUID: ActiveRemainingPlanChanges.Target] = [:]
        for group in review.movements.flatMap(\.editableSets) {
            guard let edit = edits[group.id] else { continue }
            guard let target = edit.target(for: group) else { return nil }
            if target.weight != group.targetWeight || target.reps != group.targetReps { targets[group.id] = target }
        }
        guard !targets.isEmpty || replacement != nil || order != review.movements.map(\.id) else { return nil }
        return .init(order: order, targets: targets, replacement: replacement)
    }

    private func move(_ id: UUID, by offset: Int) {
        let movable = movableIDs
        guard let position = movable.firstIndex(of: id), movable.indices.contains(position + offset),
              let lhs = order.firstIndex(of: id), let rhs = order.firstIndex(of: movable[position + offset]) else { return }
        order.swapAt(lhs, rhs)
    }

    private func load() {
        do {
            let fresh = try WorkoutService.reviewRemainingPlan(sessionID: sessionID, in: context)
            review = fresh
            order = fresh.movements.map(\.id)
            expanded = Set(fresh.movements.first(where: { !$0.editableSets.isEmpty }).map { [$0.id] } ?? [])
            edits.removeAll()
            replacement = nil
        } catch {
            review = nil
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        guard let changes, let review else { return }
        do {
            try WorkoutService.saveRemainingPlan(changes, expected: review, in: context)
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
