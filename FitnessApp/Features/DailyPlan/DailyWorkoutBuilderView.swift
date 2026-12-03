import SwiftData
import SwiftUI

enum DailyBuilderIntent { case existing, append }

/// Minimal manual strength workout builder: pick date, add exercises with sets/load/reps, save or start.
struct DailyWorkoutBuilderView: View {
    private struct DraftItem: Identifiable, Equatable {
        let exerciseID: UUID
        var target: DailyPlanPatternTarget
        var notes: String?
        var id: UUID { exerciseID }
    }

    private struct EarlyStartPreview: Identifiable {
        let id = UUID()
        let plan: EarlyExecutionShiftPlan
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Exercise.createdAt) private var exercises: [Exercise]
    @Query private var schedules: [ScheduledWorkout]
    @Query private var templateExercises: [TemplateExercise]

    let isEmbedded: Bool
    private let initialScheduleID: UUID?
    private let intent: DailyBuilderIntent

    @State private var selectedDate: Date
    @State private var items: [DraftItem] = []
    @State private var loadedScheduleID: UUID?
    @State private var loadedScheduleTitle: String?
    @State private var showPicker = false
    @State private var editingItemID: UUID?
    @State private var activeSessionID: UUID?
    @State private var showActiveWorkout = false
    @State private var pendingEarlyStart: EarlyStartPreview?
    @State private var isSaving = false
    @State private var savedMessage: String?
    @State private var errorMessage: String?
    @State private var hasLoadedInitial = false

    init(
        initialDate: Date = .now,
        initialScheduleID: UUID? = nil,
        intent: DailyBuilderIntent = .existing,
        isEmbedded: Bool = false
    ) {
        self.isEmbedded = isEmbedded
        self.initialScheduleID = initialScheduleID
        self.intent = intent
        _selectedDate = State(initialValue: initialDate.startOfDay)
    }

    private var exerciseByID: [UUID: Exercise] {
        Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var isFutureDate: Bool {
        TrainingLocalDate.key(selectedDate) > TrainingLocalDate.key(.now)
    }

    private func inferredMuscleGroups(using exerciseLookup: [UUID: Exercise]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in items {
            let group = exerciseLookup[item.exerciseID]?.muscleGroup.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !group.isEmpty, seen.insert(group).inserted { result.append(group) }
        }
        return result.isEmpty ? ["综合"] : result
    }

    private var totalSets: Int {
        items.reduce(0) { $0 + $1.target.plannedSets.count }
    }

    private var editingExerciseBinding: Binding<Exercise?> {
        Binding(
            get: { editingItemID.flatMap { exerciseByID[$0] } },
            set: { if $0 == nil { editingItemID = nil } }
        )
    }

    private var savedAlertBinding: Binding<Bool> {
        Binding(
            get: { savedMessage != nil },
            set: { if !$0 { savedMessage = nil } }
        )
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    var body: some View {
        builderList
            .navigationTitle(loadedScheduleTitle ?? (loadedScheduleID == nil ? "手动安排力量训练" : "编辑力量计划"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbar {
                if !items.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { EditButton() }
                }
            }
            .onAppear {
                guard !hasLoadedInitial else { return }
                hasLoadedInitial = true
                loadExistingIfNeeded()
            }
            .sheet(isPresented: $showPicker) { pickerSheet }
            .sheet(item: editingExerciseBinding) { exercise in setupSheet(for: exercise) }
            .sheet(item: $pendingEarlyStart) { preview in
                EarlyExecutionStartSheet(plan: preview.plan) {
                    savePlan(andStart: true, allowFutureStart: true)
                }
            }
            .navigationDestination(isPresented: $showActiveWorkout) {
                if let activeSessionID {
                    ActiveWorkoutView(sessionID: activeSessionID).legacyTrainingScreen()
                }
            }
            .onChange(of: showActiveWorkout) { _, active in
                if !active, let loadedScheduleID,
                   let updated = schedules.first(where: { $0.id == loadedScheduleID }),
                   updated.status == .completed {
                    selectedDate = TrainingScheduleDate.displayDate(updated).startOfDay
                    if !isEmbedded { dismiss() }
                }
            }
            .alert("已保存", isPresented: savedAlertBinding) {
                Button("知道了", role: .cancel) {
                    savedMessage = nil
                    if !isEmbedded { dismiss() }
                }
            } message: {
                Text(savedMessage ?? "")
            }
            .alert("无法保存", isPresented: errorAlertBinding) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
    }

    private var pickerSheet: some View {
        ExercisePickerSheet(
            title: "添加训练动作",
            excludedExerciseIDs: Set(items.map(\.exerciseID)),
            onConfiguredSelect: { exercise, draft in
                append(exercise: exercise, draft: draft)
            },
            onSelect: { exercise in
                append(exercise: exercise, draft: defaultDraft(for: exercise))
            }
        )
    }

    @ViewBuilder
    private func setupSheet(for exercise: Exercise) -> some View {
        if let index = items.firstIndex(where: { $0.exerciseID == exercise.id }) {
            let current = items[index].target
            let draft = ExerciseSetupDraft(
                pattern: current.pattern,
                plannedSets: current.plannedSets,
                restSeconds: current.restSeconds,
                previousDate: nil
            )
            ExerciseSetupSheet(exercise: exercise, draft: draft) { updated in
                items[index].target = DailyPlanPatternTarget(
                    pattern: updated.pattern,
                    patternSource: .exerciseOverride,
                    plannedSets: updated.plannedSets,
                    restSeconds: updated.restSeconds
                )
                editingItemID = nil
            }
        }
    }

    private var builderList: some View {
        let exerciseLookup = exerciseByID
        return List {
            Section {
                HStack(spacing: 12) {
                    SprintIconBadge(systemName: "calendar", size: 30, tone: .ink)
                    DatePicker("训练日期", selection: $selectedDate, displayedComponents: .date)
                        .disabled(loadedScheduleID != nil)
                        .font(.subheadline)
                        .accessibilityIdentifier("今日编排-日期")
                }
                .listRowBackground(AppTheme.surface)
                .listRowSeparatorTint(AppTheme.line)
                HStack(spacing: 12) {
                    SprintIconBadge(systemName: "dumbbell", size: 30, tone: .white)
                    Text("已选动作").font(.subheadline)
                    Spacer()
                    Text("\(items.count) 个动作 · \(totalSets) 组")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(AppTheme.secondaryText)
                }
                .listRowBackground(AppTheme.surface)
                .listRowSeparatorTint(AppTheme.line)
            }

            Section {
                if items.isEmpty {
                    Text("还没有动作，点下方按钮从个人动作库选择。")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText)
                        .padding(.vertical, 8)
                        .listRowBackground(AppTheme.surface)
                } else {
                    ForEach(items) { item in
                        exerciseRow(item, exercise: exerciseLookup[item.exerciseID])
                            .listRowBackground(AppTheme.surface)
                            .listRowSeparatorTint(AppTheme.line)
                    }
                    .onMove { source, destination in
                        items.move(fromOffsets: source, toOffset: destination)
                    }
                    .onDelete { offsets in
                        items.remove(atOffsets: offsets)
                    }
                }

                Button {
                    showPicker = true
                } label: {
                    Label("从动作库添加动作", systemImage: "plus.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
                .listRowBackground(AppTheme.surface)
                .accessibilityIdentifier("今日编排-添加动作")
            } header: {
                Text("训练动作")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .textCase(nil)
            }

            Section {
                Button {
                    savePlan(andStart: false)
                } label: {
                    SprintActionButtonLabel(title: loadedScheduleID == nil ? "保存为当天训练" : "保存修改", icon: "checkmark")
                }
                .buttonStyle(SprintActionButtonStyle())
                .disabled(items.isEmpty || isSaving)
                .accessibilityIdentifier("今日编排-保存计划")
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 6, trailing: 0))

                if isFutureDate {
                    Button {
                        prepareEarlyStart()
                    } label: {
                        Text(isSaving ? "准备中…" : "保存并提前到今天开练")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SprintOutlineButtonStyle())
                    .disabled(items.isEmpty || isSaving)
                    .accessibilityIdentifier("今日编排-提前开始训练")
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 4, trailing: 0))

                    Text("提前开练将在完成训练时把日期移至今天，并顺延中间待练计划。")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 4, trailing: 0))
                } else {
                    Button {
                        savePlan(andStart: true)
                    } label: {
                        Text(isSaving ? "准备中…" : "保存并开始训练")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SprintOutlineButtonStyle())
                    .disabled(items.isEmpty || isSaving)
                    .accessibilityIdentifier("今日编排-开始训练")
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 4, trailing: 0))
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .sprintPage()
    }

    private func exerciseRow(_ item: DraftItem, exercise: Exercise?) -> some View {
        let name = exercise?.displayName ?? "未知动作"
        let sets = item.target.plannedSets
        let unit = exercise?.volumeUnit ?? .kilogram
        let summary = rowSummary(sets: sets, unit: unit, restSeconds: item.target.restSeconds)

        return Button {
            editingItemID = item.exerciseID
        } label: {
            HStack(spacing: 12) {
                if let exercise {
                    ExerciseArtworkView(exerciseID: exercise.id, name: exercise.name, size: 46)
                        .overlay {
                            RoundedRectangle(cornerRadius: 46 * 0.21, style: .continuous)
                                .strokeBorder(AppTheme.line, lineWidth: 1)
                                .allowsHitTesting(false)
                        }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "slider.horizontal.3")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("编辑动作-\(name)")
    }

    private func rowSummary(sets: [WorkoutSetPlan], unit: ExerciseVolumeUnit, restSeconds: Int) -> String {
        guard !sets.isEmpty else { return "0 组" }
        let repsValues = sets.map(\.reps)
        let minReps = repsValues.min() ?? 0
        let maxReps = repsValues.max() ?? 0
        let repsRange = minReps == maxReps ? "\(minReps)" : "\(minReps)–\(maxReps)"
        let amountText: String
        if unit.recordsSingleAmount {
            amountText = "\(sets.count) 组 × \(repsRange) \(unit.symbol)"
        } else if unit == .bodyweight {
            amountText = "\(sets.count) 组 × \(repsRange) 次 · 自重"
        } else {
            let weights = sets.map(\.weight)
            let minWeight = weights.min() ?? 0
            let maxWeight = weights.max() ?? 0
            let load: String
            if maxWeight > 0 {
                if minWeight == maxWeight {
                    load = " · \(TrainingFormatters.weight(maxWeight)) \(unit.symbol)"
                } else {
                    load = " · \(TrainingFormatters.weight(minWeight))–\(TrainingFormatters.weight(maxWeight)) \(unit.symbol)"
                }
            } else {
                load = ""
            }
            let repUnit = unit == .meter ? "趟" : "次"
            amountText = "\(sets.count) 组 × \(repsRange) \(repUnit)\(load)"
        }
        return "\(amountText) · 休 \(restSeconds) 秒"
    }

    private func loadExistingIfNeeded() {
        guard intent == .existing, let initialScheduleID,
              let schedule = schedules.first(where: { $0.id == initialScheduleID }),
              schedule.status == .planned else { return }
        loadedScheduleID = schedule.id
        loadedScheduleTitle = schedule.templateName
        selectedDate = TrainingScheduleDate.displayDate(schedule).startOfDay
        if !schedule.planSnapshot.isEmpty {
            items = schedule.planSnapshot.sorted { $0.order < $1.order }.map { snap in
                DraftItem(
                    exerciseID: snap.exerciseID,
                    target: DailyPlanPatternTarget(
                        pattern: snap.planPattern,
                        patternSource: snap.patternSource,
                        plannedSets: snap.plannedSets,
                        restSeconds: snap.restSeconds
                    ),
                    notes: snap.exerciseNotes
                )
            }
            return
        }
        let rows = templateExercises.filter { $0.templateID == schedule.templateID }.sorted { $0.order < $1.order }
        items = rows.map { row in
            DraftItem(
                exerciseID: row.exerciseID,
                target: DailyPlanPatternTarget(
                    pattern: row.planPattern,
                    patternSource: row.patternSource,
                    plannedSets: row.plannedSets,
                    restSeconds: row.restSeconds
                ),
                notes: nil
            )
        }
    }

    private func defaultDraft(for exercise: Exercise) -> ExerciseSetupDraft {
        ExerciseSetupDraft(
            pattern: .fixed,
            plannedSets: WorkoutSetPlan.preset(
                .fixed,
                count: 3,
                baseWeight: exercise.volumeUnit.recordsNumericLoad ? 10 : 0,
                baseReps: 8
            ),
            restSeconds: exercise.defaultRestSeconds,
            previousDate: nil
        )
    }

    private func append(exercise: Exercise, draft: ExerciseSetupDraft) {
        guard !items.contains(where: { $0.exerciseID == exercise.id }) else { return }
        items.append(
            DraftItem(
                exerciseID: exercise.id,
                target: DailyPlanPatternTarget(
                    pattern: draft.pattern,
                    patternSource: .exerciseOverride,
                    plannedSets: draft.plannedSets,
                    restSeconds: draft.restSeconds
                ),
                notes: nil
            )
        )
    }

    private func prepareEarlyStart() {
        guard !isSaving, !items.isEmpty else { return }
        do {
            let plan: EarlyExecutionShiftPlan?
            if let loadedScheduleID,
               let schedule = schedules.first(where: { $0.id == loadedScheduleID }) {
                plan = try ScheduleService.previewEarlyExecutionShift(for: schedule, in: modelContext)
            } else {
                let title = loadedScheduleTitle ?? (inferredMuscleGroups(using: exerciseByID).joined(separator: "＋") + "训练")
                plan = try ScheduleService.previewEarlyExecutionShift(
                    fromFutureLocalDay: TrainingLocalDate.key(selectedDate),
                    title: title,
                    in: modelContext
                )
            }
            if let plan {
                pendingEarlyStart = EarlyStartPreview(plan: plan)
            } else {
                savePlan(andStart: true, allowFutureStart: true)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func savePlan(andStart: Bool, allowFutureStart: Bool = false) {
        guard !isSaving else { return }
        if andStart && isFutureDate && !allowFutureStart {
            errorMessage = "请先确认提前到今天开练的顺延预览。"
            return
        }
        isSaving = true
        let muscleGroups = inferredMuscleGroups(using: exerciseByID)
        let inputs = items.map { item in
            DailyPlanExerciseInput(
                exerciseID: item.exerciseID,
                plannedSets: item.target.plannedSets,
                planPattern: item.target.pattern,
                patternSource: item.target.patternSource,
                restSeconds: item.target.restSeconds,
                exerciseNotes: item.notes
            )
        }
        do {
            let schedule: ScheduledWorkout
            if let loadedScheduleID {
                schedule = try DailyPlanService.update(
                    scheduleID: loadedScheduleID,
                    muscleGroups: muscleGroups,
                    exercises: inputs,
                    in: modelContext
                )
            } else if intent == .append {
                schedule = try DailyPlanService.append(
                    on: selectedDate,
                    muscleGroups: muscleGroups,
                    exercises: inputs,
                    in: modelContext
                )
            } else {
                schedule = try DailyPlanService.create(
                    on: selectedDate,
                    muscleGroups: muscleGroups,
                    exercises: inputs,
                    replaceExistingPlans: false,
                    in: modelContext
                )
            }
            loadedScheduleID = schedule.id
            loadedScheduleTitle = schedule.templateName
            if andStart {
                Task { @MainActor in
                    defer { isSaving = false }
                    do {
                        activeSessionID = try await WorkoutService.startUsingAvailableBodyWeight(schedule: schedule, in: modelContext)
                        showActiveWorkout = true
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            } else {
                isSaving = false
                savedMessage = "已保存 \(items.count) 个动作、共 \(totalSets) 组。"
            }
        } catch {
            isSaving = false
            errorMessage = error.localizedDescription
        }
    }
}
