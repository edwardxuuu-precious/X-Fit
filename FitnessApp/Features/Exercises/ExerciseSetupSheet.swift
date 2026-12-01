import SwiftUI

struct ExerciseSetupDraft: Equatable {
    var pattern: SetPlanPattern
    var plannedSets: [WorkoutSetPlan]
    var restSeconds: Int
    var previousDate: Date?
    var history: TrainingPlanHistory? = nil

    var measurementSide: MeasurementSide {
        plannedSets.first?.weightSide ?? .bilateral
    }

    func withSetCount(_ preferredCount: Int?) -> ExerciseSetupDraft {
        guard let preferredCount else { return self }
        let count = max(1, preferredCount)
        var draft = self
        draft.plannedSets = Array(plannedSets.prefix(count))
        let seed = draft.plannedSets.last ?? WorkoutSetPlan(weight: 0, reps: 8)
        while draft.plannedSets.count < count {
            draft.plannedSets.append(WorkoutSetPlan(weight: seed.weight, reps: seed.reps,
                weightSide: seed.weightSide, repsSide: seed.repsSide,
                actualDefaultPolicy: seed.actualDefaultPolicy))
        }
        return draft
    }

    static func suggested(
        for exercise: Exercise,
        sessions: [WorkoutSession],
        sessionExercises: [SessionExercise],
        setLogs: [SetLog],
        schedules: [ScheduledWorkout] = [],
        fallbackSets: Int = 3,
        preferredSetCount: Int? = nil,
        fallbackReps: Int = 8,
        fallbackWeight: Double = 0,
        defaultPattern: SetPlanPattern = .fixed
    ) -> ExerciseSetupDraft {
        let history = TrainingPlanHistory.resolve(exercise: exercise, before: .now, purpose: .display,
            sessions: sessions, snapshots: sessionExercises, logs: setLogs, schedules: schedules)
        let reference = WorkoutHistoryResolver.latest(exerciseID: exercise.id, unit: exercise.volumeUnit,
            equipment: exercise.equipment, before: .now, sessions: sessions,
            snapshots: sessionExercises, logs: setLogs, schedules: schedules, identityIDs: exercise.historyIdentityIDs)
        let previousSetCount = history.rows.isEmpty ? nil : history.rows.count
        let setCount = max(1, preferredSetCount ?? previousSetCount ?? fallbackSets)
        if defaultPattern == .fixed, let reference, reference.sets.count == setCount, reference.equipmentVerified,
           reference.sets.indices.allSatisfy({ reference.prefillableSet(at: $0, unit: exercise.volumeUnit) != nil }) {
            let firstSetID = reference.sets.first?.id
            let targetSnapshotID = firstSetID.flatMap { id in setLogs.first { $0.id == id }?.sessionExerciseID }
            let matchedPattern = targetSnapshotID.flatMap { snapID in
                sessionExercises.first { $0.sessionID == reference.sessionID && $0.id == snapID }?.planPattern
            } ?? .fixed
            return ExerciseSetupDraft(pattern: matchedPattern,
                plannedSets: reference.sets.map { WorkoutSetPlan(weight: exercise.volumeUnit.recordsNumericLoad ? $0.weight : 0,
                    reps: $0.reps, weightSide: $0.weightSide, repsSide: $0.repsSide, actualDefaultPolicy: .history) },
                restSeconds: reference.restSeconds, previousDate: reference.date, history: history)
        }
        let pattern = exercise.volumeUnit == .kilogram ? defaultPattern : .fixed
        var draft = ExerciseSetupDraft(pattern: pattern,
            plannedSets: history.initialPlans(pattern: pattern, count: setCount,
                weight: exercise.volumeUnit.recordsNumericLoad ? fallbackWeight : 0, reps: fallbackReps),
            restSeconds: exercise.defaultRestSeconds, previousDate: nil, history: history)
        for index in draft.plannedSets.indices {
            guard let previous = reference?.prefillableSet(at: index, unit: exercise.volumeUnit) else { continue }
            draft.plannedSets[index].weight = exercise.volumeUnit.recordsNumericLoad ? previous.weight : 0
            draft.plannedSets[index].reps = previous.reps
            draft.plannedSets[index].weightSide = previous.weightSide
            draft.plannedSets[index].repsSide = previous.repsSide
            draft.plannedSets[index].actualDefaultPolicyRaw = WorkoutActualDefaultPolicy.history.rawValue
            draft.previousDate = reference?.date
        }
        return draft
    }
}

struct ExerciseSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let exercise: Exercise
    let onConfirm: (ExerciseSetupDraft) -> Void

    @State private var draft: ExerciseSetupDraft

    init(
        exercise: Exercise,
        draft: ExerciseSetupDraft,
        onConfirm: @escaping (ExerciseSetupDraft) -> Void
    ) {
        self.exercise = exercise
        self.onConfirm = onConfirm
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SprintPageHeader(title: "本次设置", icon: "slider.horizontal.3", subtitle: "计划设置 · 可调整")
                    sourceCard
                    if let history = draft.history {
                        TrainingPlanHistoryComparison(history: history, plans: draft.plannedSets,
                            unit: exercise.volumeUnit, exerciseName: exercise.name)
                    }
                    if exercise.volumeUnit == .kilogram {
                        Picker("训练方式", selection: $draft.pattern) {
                            ForEach(SetPlanPattern.allCases) { Text($0.title).tag($0) }
                        }.accessibilityIdentifier("动作训练方式")
                        Text("请逐组设置实际可用的器械档位，组型不自动生成重量。").font(.caption)
                    }

                    if exercise.volumeUnit.usesMeasurementSide {
                        Picker("记录口径", selection: measurementSideBinding) {
                            ForEach(MeasurementSide.allCases) { side in
                                Text(side.title).tag(side)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("动作记录口径")
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Stepper("组数：\(draft.plannedSets.count)", value: setCountBinding, in: 1...12)
                            .frame(minHeight: 44)
                        Picker("休息", selection: $draft.restSeconds) {
                            let options = Array(Set([0, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300, draft.restSeconds])).sorted()
                            ForEach(options, id: \.self) { seconds in
                                Text("\(seconds) 秒").tag(seconds)
                            }
                        }
                    }

                    VStack(spacing: 10) {
                        HStack {
                            Text("组").frame(width: 26)
                            if exercise.volumeUnit.recordsNumericLoad {
                                Text("\(exercise.volumeUnit.inputTitle) \(exercise.volumeUnit.symbol)")
                                    .frame(maxWidth: .infinity)
                            } else if exercise.volumeUnit == .bodyweight {
                                Text("负重").frame(maxWidth: .infinity)
                            }
                            Text(exercise.volumeUnit.recordsSingleAmount ? exercise.volumeUnit.symbol : exercise.volumeUnit.repetitionTitle)
                                .frame(maxWidth: .infinity)
                        }
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                        ForEach(Array(draft.plannedSets.enumerated()), id: \.element.id) { index, plan in
                            setupRow(planID: plan.id, number: index + 1)
                        }
                    }

                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button {
                    KeyboardDismissal.dismiss()
                    var sanitized = draft
                    sanitized.plannedSets = sanitized.plannedSets.map { plan in
                        var updated = plan
                        updated.weight = updated.weight.isFinite ? max(0, updated.weight) : 0
                        updated.reps = max(1, updated.reps)
                        return updated
                    }
                    sanitized.restSeconds = max(0, sanitized.restSeconds)
                    onConfirm(sanitized)
                    dismiss()
                } label: {
                    Label("使用设置", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(SprintPrimaryButtonStyle())
                .accessibilityIdentifier("使用上次设置")
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(AppTheme.background)
            }
            .background(AppTheme.background)
            .navigationTitle("本次设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { KeyboardDismissal.dismiss() }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .sprintPage()
        .tint(AppTheme.ink)
    }

    private var sourceCard: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return VStack(alignment: .leading, spacing: 7) {
            layout {
                ExerciseArtworkView(exerciseID: exercise.id, name: exercise.name, size: 104,
                    previewTitle: exercise.displayName)
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.displayName)
                        .font(.headline.bold())
                    if !ExerciseDisplayNames.resolve(id: exercise.id, rawName: exercise.name).isReviewed,
                       let english = exercise.terminologyStandardNameEN, !english.isEmpty {
                        Text(english)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(draft.previousDate == nil ? (draft.history?.date == nil ? "首次设置" : "历史参考") : "上次实际默认")
                        .font(.caption.bold())
                        .foregroundStyle(AppTheme.ink)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            if let previousDate = draft.previousDate {
                Text("来自 \(previousDate.formatted(.dateTime.year().month().day())) 的完成记录；对应组使用上次实际默认，其余沿用默认。可逐组调整。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if draft.history?.date != nil {
                Text("上次实际见逐组对比；自动建议与历史参考分开，缺项时逐组核对，不推算器械档位。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("暂无可核验的兼容记录，使用动作默认值；可调整。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private func setupRow(planID: UUID, number: Int) -> some View {
        let weightBinding = Binding<Double>(
            get: {
                guard let index = draft.plannedSets.firstIndex(where: { $0.id == planID }) else { return 0 }
                return draft.plannedSets[index].weight
            },
            set: { newValue in
                guard let index = draft.plannedSets.firstIndex(where: { $0.id == planID }) else { return }
                draft.plannedSets[index].weight = newValue.isFinite ? max(0, newValue) : 0
                draft.plannedSets[index].actualDefaultPolicyRaw = WorkoutActualDefaultPolicy.plan.rawValue
            }
        )
        let repsBinding = Binding<Int>(
            get: {
                guard let index = draft.plannedSets.firstIndex(where: { $0.id == planID }) else { return 8 }
                return draft.plannedSets[index].reps
            },
            set: { newValue in
                guard let index = draft.plannedSets.firstIndex(where: { $0.id == planID }) else { return }
                draft.plannedSets[index].reps = max(1, newValue)
            }
        )

        HStack(spacing: 10) {
            Text("\(number)")
                .font(.subheadline.bold().monospacedDigit())
                .frame(width: 26)

            if exercise.volumeUnit.recordsNumericLoad {
                TextField(
                    exercise.volumeUnit.symbol,
                    value: weightBinding,
                    format: .number.grouping(.never).precision(.fractionLength(0...3))
                )
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .textFieldStyle(.roundedBorder)
                .frame(minHeight: 44)
                .accessibilityIdentifier("planned-weight-\(exercise.name)-\(number)")
            } else if exercise.volumeUnit == .bodyweight {
                Text("自重")
                    .font(.subheadline.bold())
                    .foregroundStyle(AppTheme.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 9))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9).strokeBorder(AppTheme.line, lineWidth: 1)
                    }
            }

            TextField(
                exercise.volumeUnit.recordsSingleAmount
                    ? exercise.volumeUnit.inputTitle
                    : exercise.volumeUnit.repetitionTitle,
                value: repsBinding,
                format: .number.grouping(.never)
            )
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .textFieldStyle(.roundedBorder)
            .frame(minHeight: 44)
            .accessibilityIdentifier("planned-reps-\(exercise.name)-\(number)")
        }
        .opacity(draft.previousDate == nil ? 0.82 : 1)
    }

    private var measurementSideBinding: Binding<MeasurementSide> {
        Binding {
            draft.measurementSide
        } set: { side in
            draft.plannedSets = draft.plannedSets.map { plan in
                WorkoutSetPlan(
                    id: plan.id,
                    weight: plan.weight,
                    reps: plan.reps,
                    weightSide: side,
                    repsSide: side,
                    actualDefaultPolicy: plan.actualDefaultPolicy
                )
            }
        }
    }

    private var setCountBinding: Binding<Int> {
        Binding {
            draft.plannedSets.count
        } set: { requested in
            let count = min(max(1, requested), 12)
            if count > draft.plannedSets.count {
                let seed = draft.plannedSets.last ?? WorkoutSetPlan(weight: 0, reps: 8)
                for _ in draft.plannedSets.count..<count {
                    draft.plannedSets.append(
                        WorkoutSetPlan(
                            weight: seed.weight,
                            reps: seed.reps,
                            weightSide: seed.weightSide,
                            repsSide: seed.repsSide,
                            actualDefaultPolicy: seed.actualDefaultPolicy
                        )
                    )
                }
            } else if count < draft.plannedSets.count {
                KeyboardDismissal.dismiss()
                draft.plannedSets.removeLast(draft.plannedSets.count - count)
            }
        }
    }
}
