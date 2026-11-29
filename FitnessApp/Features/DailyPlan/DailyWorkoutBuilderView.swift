import SwiftData
import SwiftUI

private typealias DailyExerciseTarget = DailyPlanPatternTarget

private enum DailyPlanningStage: Int {
    case muscles = 1
    case exercises = 2
    case review = 3
}

private enum DailyBuilderMode: Equatable {
    case draft
    case planned
    case active
}

enum DailyBuilderIntent { case existing, append }

struct DailyWorkoutBuilderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Exercise.createdAt) private var exercises: [Exercise]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var sessionExercises: [SessionExercise]
    @Query private var setLogs: [SetLog]
    @Query private var templateExercises: [TemplateExercise]
    @Query private var templates: [WorkoutTemplate]
    @Query private var schedules: [ScheduledWorkout]
    @Query private var programLinks: [ProgramWorkoutLink]
    @Query private var programRevisions: [TrainingProgramRevision]
    @Query(sort: \TrainingPreferenceRevision.effectiveAt, order: .reverse)
    private var trainingPreferenceRevisions: [TrainingPreferenceRevision]

    @AppStorage(TrainingGoalMode.storageKey)
    private var trainingGoalRaw = TrainingGoalMode.cuttingVolume.rawValue

    let isEmbedded: Bool

    @State private var selectedDate = Date.now.startOfDay
    @State private var selectedMuscleGroups: Set<String> = []
    @State private var selectedExerciseIDs: [UUID] = []
    @State private var targets: [UUID: DailyExerciseTarget] = [:]
    @State private var frozenExerciseNotes: [UUID: String] = [:]
    @State private var loadedPlanTitle = ""
    @State private var recommendationVariant = 0
    @State private var replaceExistingPlans = true
    @State private var loadedDate: Date?
    @State private var workoutSessionID: UUID?
    @State private var showWorkout = false
    @State private var draggingExerciseID: UUID?
    @State private var showExercisePicker = false
    @State private var hasPersistedPlan = false
    @State private var isEditingPlan = false
    @State private var planningStage = DailyPlanningStage.muscles
    @State private var expandedExerciseID: UUID?
    @State private var editingExerciseID: UUID?
    @State private var replacingExerciseID: UUID?
    @State private var dayPlanPattern = SetPlanPattern.fixed
    @State private var savedMessage: String?
    @State private var errorMessage: String?
    private let initialScheduleID: UUID?
    private let intent: DailyBuilderIntent
    @State private var appendedScheduleID: UUID?
    @State private var loadedScheduleID: UUID?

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

    @ViewBuilder
    private var draftPlanningContent: some View {
        planningIntroCard

        planningStepHeader(
            number: 1,
            title: "训练部位",
            summary: selectedMuscleGroups.isEmpty ? "先确定今天练哪里" : selectedMuscleGroups.sorted().joined(separator: "、"),
            stage: .muscles
        )
        if planningStage == .muscles {
            DisclosureGroup {
                trainingGoalCard
                    .padding(.top, 10)
            } label: {
                Label("编排偏好 · \(trainingGoalMode.title)", systemImage: "slider.horizontal.3")
                    .font(.subheadline.bold())
                    .foregroundStyle(AppTheme.ink)
            }
            .cardSurface()

            muscleGroupPicker
            if !advice.isEmpty {
                ForEach(advice) { item in
                    adviceCard(item)
                }
            }
        }

        if planningStage.rawValue >= DailyPlanningStage.exercises.rawValue {
            planningStepHeader(
                number: 2,
                title: "动作清单",
                summary: selectedExerciseIDs.isEmpty ? "选择今天要完成的动作" : "\(selectedExerciseIDs.count) 个动作 · \(totalPlannedSets) 组",
                stage: .exercises
            )
            if planningStage == .exercises {
                menuBuilderHeader
                ForEach(selectedExerciseIDs, id: \.self) { exerciseID in
                    if let exercise = exercises.first(where: { $0.id == exerciseID }) {
                        exerciseSummaryCard(exercise)
                    }
                }

                if !recommendations.isEmpty {
                    HStack {
                        SectionHeader(title: "推荐动作", actionTitle: "\(recommendations.count) 个可选")
                        Spacer()
                        Button("换一组") { recommendationVariant += 1 }
                            .font(.caption.bold())
                            .foregroundStyle(AppTheme.ink)
                    }
                    ForEach(groupedRecommendations, id: \.id) { group in
                        SectionHeader(
                            title: "\(group.equipment) · \(group.muscleGroup)",
                            actionTitle: "\(group.items.count) 个动作"
                        )
                        ForEach(group.items) { recommendation in
                            recommendationCard(recommendation)
                        }
                    }
                } else {
                    emptyMenuCard
                }
            }
        }

        if planningStage == .review {
            planningStepHeader(
                number: 3,
                title: "确认计划",
                summary: "\(selectedExerciseIDs.count) 个动作 · \(totalPlannedSets) 组",
                stage: .review
            )
            planSummaryCard
            ForEach(selectedExerciseIDs, id: \.self) { exerciseID in
                if let exercise = exercises.first(where: { $0.id == exerciseID }) {
                    exerciseSummaryCard(exercise)
                }
            }
        }
    }

    @ViewBuilder
    private func plannedOverviewContent(isActive: Bool) -> some View {
        planSummaryCard

        HStack {
            Text("动作清单").font(.headline).foregroundStyle(AppTheme.ink)
            Spacer()
            if isEditingPlan {
                Button {
                    replacingExerciseID = nil
                    showExercisePicker = true
                } label: {
                    Label("添加动作", systemImage: "plus")
                        .font(.caption.bold())
                }
                .buttonStyle(SprintSecondaryButtonStyle())
                .fixedSize(horizontal: true, vertical: false)
                .tint(AppTheme.ink)
                .accessibilityIdentifier("当天菜单添加动作")
            }
        }

        ForEach(selectedExerciseIDs, id: \.self) { exerciseID in
            if let exercise = exercises.first(where: { $0.id == exerciseID }) {
                exerciseSummaryCard(exercise)
            }
        }

        if isActive {
            Text("零完成组的动作可以删除；已有完成组的动作和记录保持不变。")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText)
        } else if !isEditingPlan {
            Text("点动作查看完整目标；需要时进入调整。")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText)
        }
    }

    private func planningStepHeader(
        number: Int,
        title: String,
        summary: String,
        stage: DailyPlanningStage
    ) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { planningStage = stage }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: stage == .muscles ? "figure.stand" : (stage == .exercises ? "dumbbell" : "checklist"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(AppTheme.ink)
                    .frame(width: 48, height: 48)
                    .background(planningStage == stage ? AppTheme.accent : AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 15))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline.bold())
                        .foregroundStyle(AppTheme.ink)
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: planningStage == stage ? "chevron.down" : "chevron.right")
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .cardSurface()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("编排步骤-\(number)")
    }

    private var planSummaryCard: some View {
        HStack(spacing: 8) {
            summaryPill("\(selectedExerciseIDs.count) 个动作")
            summaryPill("\(totalPlannedSets) 组")
            Spacer()
        }
        .padding(.vertical, 6)
        .accessibilityIdentifier("今日计划摘要")
    }

    private func summaryPill(_ text: String) -> some View {
        Text(text)
            .font(.caption2.bold())
            .foregroundStyle(AppTheme.secondaryText)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(AppTheme.elevatedSurface, in: Capsule())
    }

    private func exerciseSummaryCard(_ exercise: Exercise) -> some View {
        let index = selectedExerciseIDs.firstIndex(of: exercise.id) ?? 0
        let isExpanded = expandedExerciseID == exercise.id

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        expandedExerciseID = isExpanded ? nil : exercise.id
                    }
                } label: {
                    HStack(spacing: 11) {
                        Text("\(index + 1)")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(AppTheme.ink)
                            .frame(width: 26, height: 26)
                            .background(AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(exercise.displayName)
                                .font(.headline.bold())
                                .foregroundStyle(AppTheme.ink)
                            Text(exercisePlanSummary(exercise))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("展开动作-\(exercise.name)")

                ExerciseExplanationButton(exerciseID: exercise.id, name: exercise.name,
                    equipment: exercise.equipment, referenceURL: exercise.referenceURL)
                exerciseReorderHandle(exercise)
                exerciseActionMenu(exercise, index: index)
            }
            .padding(.vertical, 12)

            if let target = targets[exercise.id] {
                TrainingPlanHistoryComparison(history: history(for: exercise), plans: target.plannedSets,
                    unit: exercise.volumeUnit, exerciseName: exercise.name)
            }
            if isExpanded {
                Divider().overlay(AppTheme.line)
                exerciseReadOnlyDetails(exercise)
                    .padding(.vertical, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(AppTheme.surface)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityAction(named: "上移") { moveExercise(exercise.id, offset: -1) }
        .accessibilityAction(named: "下移") { moveExercise(exercise.id, offset: 1) }
        .opacity(draggingExerciseID == exercise.id ? 0.72 : 1)
    }

    private func exerciseReorderHandle(_ exercise: Exercise) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.subheadline.bold())
            .foregroundStyle(AppTheme.secondaryText)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel("\(exercise.displayName)排序把手")
            .accessibilityIdentifier("排序把手-\(exercise.name)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: "上移") { moveExercise(exercise.id, offset: -1) }
            .accessibilityAction(named: "下移") { moveExercise(exercise.id, offset: 1) }
            .gesture(
                LongPressGesture(minimumDuration: 0.35)
                    .sequenced(before: DragGesture(minimumDistance: 4))
                    .onChanged { value in
                        if case .second(true, _) = value { draggingExerciseID = exercise.id }
                    }
                    .onEnded { value in
                        if case let .second(true, drag?) = value {
                            reorderExercise(exercise.id, verticalTranslation: drag.translation.height)
                        }
                        draggingExerciseID = nil
                    }
            )
    }

    private func exerciseActionMenu(_ exercise: Exercise, index: Int) -> some View {
        Menu {
            Button {
                editExercisePlan(exercise.id)
            } label: {
                Label("单独调整", systemImage: "slider.horizontal.3")
            }
            Button {
                if builderMode != .draft { isEditingPlan = true }
                replacingExerciseID = exercise.id
                showExercisePicker = true
            } label: {
                Label("替换动作", systemImage: "arrow.triangle.2.circlepath")
            }
            Button { moveExercise(exercise.id, offset: -1) } label: {
                Label("上移", systemImage: "arrow.up")
            }
            .disabled(index == 0)
            Button { moveExercise(exercise.id, offset: 1) } label: {
                Label("下移", systemImage: "arrow.down")
            }
            .disabled(index == selectedExerciseIDs.count - 1)
            Button {
                withAnimation { expandedExerciseID = exercise.id }
            } label: {
                Label("查看动作资料", systemImage: "info.circle")
            }
            Button(role: .destructive) { removeExercise(exercise.id) } label: {
                Label("删除动作", systemImage: "trash")
            }
            .disabled(!canRemoveExerciseFromCurrentMenu(exercise.id))
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline.bold())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("\(exercise.displayName)更多操作")
        .accessibilityIdentifier("动作菜单-\(exercise.name)")
    }

    private func exerciseReadOnlyDetails(_ exercise: Exercise) -> some View {
        let target = targets[exercise.id]
        let plans = target?.plannedSets ?? []
        let prescriptions = plans.compactMap(\.prescription)
        let sharedTarget = prescriptions.count == plans.count
            && Set(prescriptions.map(TrainingWorkoutPresentation.compactTarget)).count == 1
        let sharedRest = prescriptions.count == plans.count
            && Set(prescriptions.map(TrainingWorkoutPresentation.rest)).count == 1
        let showsTargets = !prescriptions.isEmpty && !sharedTarget
        let showsLabels = Set(prescriptions.map(\.label)).count > 1
        let notes = frozenExerciseNotes[exercise.id] ?? exercise.notes
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("组").frame(width: showsLabels ? 50 : 26)
                Text(exercise.volumeUnit.recordsNumericLoad ? "建议 kg × 次" : "建议值（\(exercise.volumeUnit.symbol)）")
                    .frame(maxWidth: .infinity)
                if showsTargets { Text("目标次数").frame(maxWidth: .infinity) }
            }.font(.caption2).foregroundStyle(AppTheme.secondaryText)
            ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                HStack(spacing: 8) {
                    VStack(spacing: 2) {
                        Text("\(index + 1)")
                        if showsLabels, let prescription = plan.prescription {
                            Text(prescription.label).font(.caption2)
                        }
                    }.frame(width: showsLabels ? 50 : 26)
                    Text(TrainingWorkoutPresentation.planValue(plan, unit: exercise.volumeUnit))
                        .frame(maxWidth: .infinity)
                    if showsTargets {
                        VStack(spacing: 2) {
                            if let prescription = plan.prescription {
                                Text(TrainingWorkoutPresentation.compactTarget(prescription))
                                if !sharedRest { Text(TrainingWorkoutPresentation.rest(prescription)) }
                            } else { Text("—") }
                        }.font(.caption2).frame(maxWidth: .infinity)
                    }
                }.font(.subheadline.monospacedDigit()).frame(minHeight: 44)
                    .padding(.horizontal, 6)
                    .background(AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 6))
            }
            DisclosureGroup("动作资料与备注") {
                ExerciseNameSourceDetails(exerciseID: exercise.id, rawName: exercise.name)
            Text(TrainingWorkoutPresentation.loadGuidance(in: notes) ?? recordingBasis(for: exercise, target: target))
                .font(.caption).foregroundStyle(AppTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("动作详情-\(exercise.name)")
            if let first = prescriptions.first, sharedTarget || sharedRest {
                Text([sharedTarget ? TrainingWorkoutPresentation.compactTarget(first) : nil,
                      sharedRest ? TrainingWorkoutPresentation.rest(first) : nil]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
            } else if prescriptions.isEmpty {
                Text("休息 \(target?.restSeconds ?? exercise.defaultRestSeconds)秒")
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
            }
                ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                    if let prescription = plan.prescription {
                        Text("第 \(index + 1) 组 · \(prescription.trainingSummary)")
                            .font(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !notes.isEmpty {
                    Text(notes).font(.caption).foregroundStyle(AppTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("单日计划说明-\(exercise.name)")
                }
                if let url = URL(string: exercise.referenceURL), !exercise.referenceURL.isEmpty {
                    Link("打开动作资料", destination: url).font(.caption.bold())
                }
            }.font(.caption).foregroundStyle(AppTheme.secondaryText)
        }
    }

    @ViewBuilder
    private var bottomActionBar: some View {
        VStack(spacing: 9) {
            switch builderMode {
            case .draft:
                if planningStage == .muscles {
                    primaryBottomButton("选好部位，继续", icon: "arrow.right") {
                        withAnimation { planningStage = .exercises }
                    }
                    .disabled(selectedMuscleGroups.isEmpty)
                } else if planningStage == .exercises {
                    primaryBottomButton("选好动作，继续", icon: "arrow.right") {
                        withAnimation { planningStage = .review }
                    }
                    .disabled(selectedExerciseIDs.isEmpty)
                } else {
                    primaryBottomButton("保存并开始记录", icon: "play.fill") {
                        savePlan(startAfterSaving: true)
                    }
                    Button("保存计划，稍后记录") { savePlan(startAfterSaving: false) }
                        .font(.subheadline.bold())
                    .frame(minHeight: 44)
                }
            case .planned:
                if isEditingPlan {
                    if planningStage == .muscles {
                        primaryBottomButton("选好部位，继续", icon: "arrow.right") {
                            withAnimation { planningStage = .exercises }
                        }
                        .disabled(selectedMuscleGroups.isEmpty)
                    } else if planningStage == .exercises {
                        primaryBottomButton("选好动作，继续", icon: "arrow.right") {
                            withAnimation { planningStage = .review }
                        }
                        .disabled(selectedExerciseIDs.isEmpty)
                    } else {
                        primaryBottomButton("保存今日计划", icon: "checkmark.circle.fill") {
                            savePlan(startAfterSaving: false)
                        }
                    }
                    Button("取消重新编排") {
                        isEditingPlan = false
                        loadExistingPlan(for: selectedDate, force: true)
                    }
                    .font(.subheadline.bold())
                    .frame(minHeight: 44)
                } else {
                    primaryBottomButton("开始训练", icon: "play.fill") {
                        savePlan(startAfterSaving: true)
                    }
                    Button("重新编排") {
                        isEditingPlan = true
                        planningStage = .muscles
                        expandedExerciseID = nil
                    }
                        .font(.subheadline.bold())
                    .frame(minHeight: 44)
                        .accessibilityIdentifier("调整计划")
                }
            case .active:
                if isEditingPlan {
                    if planningStage == .muscles {
                        primaryBottomButton("选好部位，继续", icon: "arrow.right") {
                            withAnimation { planningStage = .exercises }
                        }
                        .disabled(selectedMuscleGroups.isEmpty)
                    } else if planningStage == .exercises {
                        primaryBottomButton("选好动作，继续", icon: "arrow.right") {
                            withAnimation { planningStage = .review }
                        }
                        .disabled(selectedExerciseIDs.isEmpty)
                    } else {
                        primaryBottomButton("保存当前训练", icon: "checkmark.circle.fill") {
                            if syncActiveWorkoutMenu(showConfirmation: true) {
                                isEditingPlan = false
                            }
                        }
                    }
                    Button("取消重新编排") {
                        isEditingPlan = false
                        loadExistingPlan(for: selectedDate, force: true)
                    }
                    .font(.subheadline.bold())
                    .frame(minHeight: 44)
                } else {
                    primaryBottomButton("继续训练", icon: "play.fill") {
                        if let activeSessionForSelectedDate {
                            workoutSessionID = activeSessionForSelectedDate.id
                            showWorkout = true
                        }
                    }
                    Button("重新编排") {
                        isEditingPlan = true
                        planningStage = .muscles
                        expandedExerciseID = nil
                    }
                    .font(.subheadline.bold())
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("重新编排")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(AppTheme.background)
    }

    private func primaryBottomButton(
        _ title: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
        }
        .buttonStyle(SprintPrimaryButtonStyle())
        .accessibilityIdentifier(title)
    }

    private var muscleGroups: [String] {
        let groups = Set(exercises.filter { !$0.isArchived }.map(\.muscleGroup))
        let preferred = ["胸部", "背部", "肩部", "手臂", "腿部", "臀部", "小腿", "核心"]
        let ordered = preferred.filter(groups.contains)
        return ordered + groups.subtracting(ordered).sorted()
    }

    private var recommendations: [ExerciseRecommendation] {
        guard let trainingPreference, trainingPreference.isValid else { return [] }
        let matchingDefinitions = exercises.filter { !$0.isArchived && selectedMuscleGroups.contains($0.muscleGroup) }
        let eligible = ExerciseSelectionCatalog.project(
            matchingDefinitions, in: exercises, excluding: Set(selectedExerciseIDs)
        )
        return WorkoutRecommendationService.recommendations(
            selectedMuscleGroups: selectedMuscleGroups,
            exercises: exercises,
            eligibleExerciseIDs: Set(eligible.map(\.id)),
            sessions: sessions,
            sessionExercises: sessionExercises,
            setLogs: setLogs,
            templateExercises: templateExercises,
            preference: trainingPreference,
            variant: recommendationVariant,
            goalMode: trainingGoalMode
        )
    }

    private var groupedRecommendations: [(id: String, equipment: String, muscleGroup: String, items: [ExerciseRecommendation])] {
        Dictionary(grouping: recommendations) { recommendation in
            let equipment = recommendation.equipment.isEmpty ? "未分类器械" : recommendation.equipment
            let muscleGroup = recommendation.muscleGroup.isEmpty ? "未分类肌群" : recommendation.muscleGroup
            return "\(equipment)␟\(muscleGroup)"
        }
            .map { entry in
                let items = entry.value.sorted { lhs, rhs in
                    let lhsKey = ExerciseCatalogService.pinyinSortKey(for: lhs.name)
                    let rhsKey = ExerciseCatalogService.pinyinSortKey(for: rhs.name)
                    if lhsKey != rhsKey { return lhsKey < rhsKey }
                    return lhs.exerciseID.uuidString < rhs.exerciseID.uuidString
                }
                let parts = entry.key.split(separator: "␟", omittingEmptySubsequences: false)
                let equipment = parts.first.map(String.init) ?? "未分类器械"
                let muscleGroup = parts.dropFirst().first.map(String.init) ?? "未分类肌群"
                return (id: entry.key, equipment: equipment, muscleGroup: muscleGroup, items: items)
            }
            .sorted { lhs, rhs in
                let lhsEquipment = ExerciseCatalogService.pinyinSortKey(for: lhs.equipment)
                let rhsEquipment = ExerciseCatalogService.pinyinSortKey(for: rhs.equipment)
                if lhsEquipment != rhsEquipment { return lhsEquipment < rhsEquipment }
                let lhsMuscle = ExerciseCatalogService.pinyinSortKey(for: lhs.muscleGroup)
                let rhsMuscle = ExerciseCatalogService.pinyinSortKey(for: rhs.muscleGroup)
                if lhsMuscle != rhsMuscle { return lhsMuscle < rhsMuscle }
                return lhs.id < rhs.id
            }
    }

    private var trainingGoalMode: TrainingGoalMode {
        TrainingGoalMode(rawValue: trainingGoalRaw) ?? .cuttingVolume
    }

    private var trainingPreference: TrainingPreferenceSnapshot? {
        TrainingPreferenceService.effective(trainingPreferenceRevisions, on: FatLossCalendar.day(selectedDate))?.snapshot
    }

    private var advice: [MuscleGroupAdvice] {
        WorkoutRecommendationService.muscleGroupAdvice(
            selectedMuscleGroups: selectedMuscleGroups,
            exercises: exercises,
            sessions: sessions,
            sessionExercises: sessionExercises,
            setLogs: setLogs
        )
    }

    private var activeSessionForSelectedDate: WorkoutSession? {
        sessions.first { session in
            session.status == .inProgress && session.plannedDate.isSameDay(as: selectedDate)
                && (intent == .append ? appendedScheduleID.map { session.scheduledWorkoutID == $0 } ?? false : ((initialScheduleID ?? loadedScheduleID).map { session.scheduledWorkoutID == $0 } ?? true))
        }
    }

    private var builderMode: DailyBuilderMode {
        if activeSessionForSelectedDate != nil { return .active }
        return hasPersistedPlan ? .planned : .draft
    }

    private var totalPlannedSets: Int {
        selectedExerciseIDs.reduce(0) { $0 + (targets[$1]?.plannedSets.count ?? 0) }
    }

    private var displayPlanTitle: String {
        guard !loadedPlanTitle.isEmpty else { return "当天训练" }
        return TrainingWorkoutPresentation.title(loadedPlanTitle)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if !isEmbedded {
                        if builderMode == .draft {
                            SprintPageHeader(title: "当天训练", icon: "dumbbell", subtitle: "编排草案")
                        }
                        dateCard
                    }

                    switch builderMode {
                    case .draft:
                        draftPlanningContent
                    case .planned:
                        if isEditingPlan {
                            draftPlanningContent
                        } else {
                            plannedOverviewContent(isActive: false)
                        }
                    case .active:
                        if let activeSessionForSelectedDate {
                            activeWorkoutCard(activeSessionForSelectedDate)
                        }
                        if isEditingPlan {
                            draftPlanningContent
                        } else {
                            plannedOverviewContent(isActive: true)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }

            bottomActionBar
        }
        .sprintPage()
        .navigationTitle(displayPlanTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            if !isEmbedded {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { recommendationVariant += 1 } label: {
                        Label("换一组推荐", systemImage: "arrow.triangle.2.circlepath")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityIdentifier("换一组推荐")
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { KeyboardDismissal.dismiss() }
            }
        }
        .onAppear {
            loadExistingPlan(for: selectedDate)
        }
        .onChange(of: selectedDate) { _, newDate in
            if intent == .append { appendedScheduleID = nil }
            loadExistingPlan(for: newDate, force: true)
        }
        .navigationDestination(isPresented: $showWorkout) {
            if let workoutSessionID {
                ActiveWorkoutView(sessionID: workoutSessionID)
            }
        }
        .sheet(isPresented: $showExercisePicker) {
            ExercisePickerSheet(
                title: "添加训练动作",
                initialMuscleGroup: selectedMuscleGroups.sorted().first ?? "",
                excludedExerciseIDs: Set(selectedExerciseIDs),
                onConfiguredSelect: { exercise, draft in
                    handlePickedExercise(exercise, draft: draft)
                }
            ) { exercise in
                handlePickedExercise(exercise, draft: nil)
            }
            .sprintPage()
            .tint(AppTheme.ink)
        }
        .sheet(isPresented: Binding(
            get: { editingExerciseID != nil },
            set: { if !$0 { editingExerciseID = nil } }
        )) {
            NavigationStack {
                ScrollView {
                    if let editingExerciseID,
                       let exercise = exercises.first(where: { $0.id == editingExerciseID }) {
                        selectedExerciseCard(exercise, showsListActions: false)
                            .padding(16)
                    }
                }
                .sprintPage()
                .navigationTitle("单独调整")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { self.editingExerciseID = nil }
                    }
                }
            }
            .sprintPage()
            .tint(AppTheme.ink)
        }
        .alert("无法保存训练安排", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "未知错误")
        }
        .alert("训练安排已保存", isPresented: Binding(
            get: { savedMessage != nil },
            set: { if !$0 { savedMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { savedMessage = nil }
        } message: {
            Text(savedMessage ?? "")
        }
    }

    private var menuBuilderHeader: some View {
        HStack(alignment: .center) {
            SectionHeader(
                title: selectedDate.isSameDay(as: .now) ? "今天的训练安排" : "当天训练安排",
                actionTitle: "\(selectedExerciseIDs.count) 个动作"
            )
            Spacer()
            Button {
                showExercisePicker = true
            } label: {
                Label("添加动作", systemImage: "plus.circle.fill")
                    .font(.caption.bold())
            }
            .buttonStyle(SprintSecondaryButtonStyle())
            .fixedSize(horizontal: true, vertical: false)
            .tint(AppTheme.ink)
            .accessibilityIdentifier("当天菜单添加动作")
        }
    }

    private var emptyMenuCard: some View {
        Button {
            showExercisePicker = true
        } label: {
            VStack(spacing: 10) {
                SprintIcon(systemName: "plus", size: 48, prominent: true)
                Text("添加动作")
                    .font(.subheadline.bold())
                    .foregroundStyle(AppTheme.ink)
                Text("从动作库选择，或新建动作。")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .cardSurface()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("空菜单添加动作")
    }

    private var planningIntroCard: some View {
        HStack(alignment: .top, spacing: 13) {
            SprintIcon(systemName: "figure.strengthtraining.traditional", size: 48, prominent: true)

            VStack(alignment: .leading, spacing: 5) {
                Text("练哪里 · 选动作 · 确认")
                    .font(.headline.bold())
                    .foregroundStyle(AppTheme.ink)
                Text("参考近期训练与恢复；开始后仍可调整未完成组。")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private var trainingGoalCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label("当前训练策略", systemImage: "scope")
                    .font(.subheadline.bold())
                    .foregroundStyle(AppTheme.ink)
                Spacer()
                Text(trainingGoalMode.title)
                    .font(.caption.bold())
                    .foregroundStyle(AppTheme.ink)
            }

            Picker("训练策略", selection: $trainingGoalRaw) {
                Text("减脂容量").tag(TrainingGoalMode.cuttingVolume.rawValue)
                Text("均衡进阶").tag(TrainingGoalMode.balancedProgression.rawValue)
            }
            .pickerStyle(.segmented)

            Text(trainingGoalMode.detail)
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText)
        }
        .cardSurface()
    }

    private func activeWorkoutCard(_ session: WorkoutSession) -> some View {
        HStack(spacing: 13) {
            Image(systemName: "bolt.fill")
                .font(.headline.bold())
                .foregroundStyle(AppTheme.ink)
                .frame(width: 44, height: 44)
                .background(AppTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text("当前训练进行中")
                    .font(.caption.bold())
                    .foregroundStyle(AppTheme.ink)
                Text(session.templateName)
                    .font(.subheadline.bold())
                    .foregroundStyle(AppTheme.ink)
                Text("调整动作后会同步到正在记录的训练")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            Spacer()
            Button("继续训练") {
                workoutSessionID = session.id
                showWorkout = true
            }
            .font(.caption.bold())
            .buttonStyle(SprintSecondaryButtonStyle())
            .fixedSize(horizontal: true, vertical: false)
            .tint(AppTheme.ink)
        }
        .cardSurface()
    }

    private var dateCard: some View {
        DatePicker(
            "训练日期",
            selection: $selectedDate,
            in: Date.now.addingDays(-28)...Date.now.addingDays(30),
            displayedComponents: .date
        )
        .datePickerStyle(.compact)
        .font(.subheadline)
        .tint(AppTheme.ink)
        .frame(minHeight: 44)
        .accessibilityIdentifier("编排训练日期")
        .disabled(initialScheduleID != nil)
        .accessibilityHint(initialScheduleID == nil ? "选择训练日期" : "本次计划的日期通过管理安排调整")
    }

    private var muscleGroupPicker: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 9)], spacing: 9) {
            ForEach(muscleGroups, id: \.self) { group in
                Button {
                    toggleMuscleGroup(group)
                } label: {
                    Text(group)
                        .font(.subheadline.bold())
                        .foregroundStyle(selectedMuscleGroups.contains(group) ? .black : AppTheme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            selectedMuscleGroups.contains(group) ? AppTheme.accent : AppTheme.surface,
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line, lineWidth: 1))
                }
                .accessibilityValue(selectedMuscleGroups.contains(group) ? "已选择" : "未选择")
            }
        }
    }

    private func adviceCard(_ item: MuscleGroupAdvice) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: readinessIcon(item.readiness))
                .font(.headline.bold())
                .foregroundStyle(readinessColor(item.readiness))
                .frame(width: 44, height: 44)
                .background(readinessColor(item.readiness).opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(item.muscleGroup)
                        .font(.headline.bold())
                        .foregroundStyle(AppTheme.ink)
                    Text(item.title)
                        .font(.caption2.bold())
                        .foregroundStyle(readinessColor(item.readiness))
                }
                Text(item.detail)
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                if let lastWorkoutName = item.lastWorkoutName, let date = item.lastTrainedAt {
                    Text(
                        "上次 \(date.formatted(.dateTime.month().day())) · \(lastWorkoutName)"
                            + (item.lastVolumeSummaries.isEmpty ? "" : " · \(item.lastVolumeSummaries.joined(separator: " / "))")
                    )
                    .font(.caption2.bold())
                    .foregroundStyle(AppTheme.ink)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func recommendationCard(_ recommendation: ExerciseRecommendation) -> some View {
        let isSelected = selectedExerciseIDs.contains(recommendation.exerciseID)
        let exercise = exercises.first(where: { $0.id == recommendation.exerciseID })
        let unit = exercise?.volumeUnit ?? .kilogram
        let recordsMachineAssistance = exercise?.recordsMachineAssistance ?? false

        let isExpanded = expandedExerciseID == recommendation.exerciseID
        return VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .top, spacing: 12) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            expandedExerciseID = isExpanded ? nil : recommendation.exerciseID
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 7) {
                                Text(ExerciseDisplayNames.resolve(id: recommendation.exerciseID, rawName: recommendation.name).title)
                                    .font(.headline.bold())
                                    .foregroundStyle(AppTheme.ink)
                                if recommendation.appearedInLastMenu {
                                    Text("上次训练")
                                        .font(.caption2.bold())
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.12), in: Capsule())
                                }
                            }
                            if let exercise = exercises.first(where: { $0.id == recommendation.exerciseID }),
                               let distinction = ExerciseSelectionCatalog.distinction(for: exercise, in: exercises) {
                                Text(distinction).font(.caption2).foregroundStyle(.secondary)
                            }
                            Text("\(recommendation.muscleGroup) · \(recommendation.equipment)")
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText)

                            if let last = recommendation.lastPerformance {
                                Text(
                                    "最近 \(last.date.formatted(.dateTime.month().day())) · "
                                        + (unit == .bodyweight && last.bodyWeightKgSnapshot == nil
                                            ? "暂无体重"
                                            : "\(Int(last.volume)) \(unit.symbol)")
                                )
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText)
                            } else {
                                Text("暂无记录")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.secondaryText)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("推荐动作-\(recommendation.name)")

                    Button {
                        toggleExercise(recommendation)
                    } label: {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle")
                            .font(.title2)
                            .foregroundStyle(isSelected ? AppTheme.ink : AppTheme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isSelected ? "移出今日动作" : "加入今日动作")
                }

                if isExpanded {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(recommendation.reason)
                            .font(.caption)
                            .foregroundStyle(recommendation.appearedInLastMenu ? .orange : AppTheme.ink)
                        if let last = recommendation.lastPerformance {
                            lastPerformanceView(last, unit: unit, recordsMachineAssistance: recordsMachineAssistance)
                        }
                        Text(recommendation.progressionTitle)
                            .font(.caption.bold())
                            .foregroundStyle(AppTheme.ink)
                        Text(recommendation.progressionDetail)
                            .font(.caption2)
                            .foregroundStyle(AppTheme.secondaryText)
                        Text(recommendationSummary(recommendation, unit: unit))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppTheme.ink)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AppTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityIdentifier("推荐详情-\(recommendation.name)")

                    Label(recommendation.attentionText, systemImage: "exclamationmark.circle")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.secondaryText)
                        .multilineTextAlignment(.leading)
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(isSelected ? AppTheme.accent.opacity(0.75) : .clear, lineWidth: 1.5)
        }
    }

    private func lastPerformanceView(
        _ last: ExerciseLastPerformance,
        unit: ExerciseVolumeUnit,
        recordsMachineAssistance: Bool
    ) -> some View {
        let best = recordsMachineAssistance ? last.sets.max { $0.reps < $1.reps } : last.bestSet
        return VStack(alignment: .leading, spacing: 5) {
            Text("上次：\(last.date.formatted(.dateTime.month().day())) · \(last.workoutName)")
                .font(.caption2.bold())
                .foregroundStyle(AppTheme.ink)
            if let best {
                Text(
                    unit == .bodyweight || recordsMachineAssistance
                        ? "上次：\(last.sets.count) 组 · 最多 \(best.reps) 次"
                        : "上次：\(last.sets.count) 组 · 工作均重 \(TrainingFormatters.weight(last.workingWeight)) \(unit.symbol) · 最重 \(TrainingFormatters.weight(best.weight)) \(unit.symbol) × \(best.reps)"
                )
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                Text(
                    (unit == .bodyweight && last.bodyWeightKgSnapshot == nil
                        ? "容量 暂无体重"
                        : "容量 \(Int(last.volume)) \(unit.symbol)")
                )
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 11))
    }

    private func recommendationSummary(
        _ recommendation: ExerciseRecommendation,
        unit: ExerciseVolumeUnit
    ) -> String {
        if unit == .second {
            return "建议 \(recommendation.suggestedSets) 组 × \(recommendation.minReps)–\(recommendation.maxReps) 秒"
                + " · 目标约 \(Int(recommendation.suggestedVolume)) 秒"
        }
        let base = "建议 \(recommendation.suggestedSets) 组 × \(recommendation.minReps)–\(recommendation.maxReps) 次"
        if unit == .bodyweight {
            return base + " · 自重容量按训练时体重快照计算"
        }
        if unit == .count {
            return base + " · 目标约 \(Int(recommendation.suggestedVolume)) 个"
        }
        return base
            + " · \(TrainingFormatters.weight(recommendation.suggestedWeight)) \(unit.symbol)"
            + " · 目标容量约 \(Int(recommendation.suggestedVolume)) \(unit.symbol)"
    }

    private func selectedExerciseCard(
        _ exercise: Exercise,
        showsListActions: Bool = true
    ) -> some View {
        let binding = targetBinding(for: exercise.id)
        let index = selectedExerciseIDs.firstIndex(of: exercise.id) ?? 0

        return VStack(alignment: .leading, spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    ExerciseExplanationButton(exerciseID: exercise.id, name: exercise.name,
                        equipment: exercise.equipment, referenceURL: exercise.referenceURL, showsName: true)
                        .font(.headline.bold()).foregroundStyle(AppTheme.ink)
                    Text("\(exercise.muscleGroup) · \(exercise.equipment)")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                    if let url = URL(string: exercise.referenceURL), !exercise.referenceURL.isEmpty {
                        Link(destination: url) {
                            Label("查看动作资料", systemImage: "link")
                                .font(.caption2.bold())
                        }
                        .foregroundStyle(AppTheme.ink)
                    }
                }
                Spacer()
                if showsListActions {
                    Button {
                        moveExercise(exercise.id, offset: -1)
                    } label: {
                        Image(systemName: "arrow.up")
                    }
                    .disabled(index == 0)
                    Button {
                        moveExercise(exercise.id, offset: 1)
                    } label: {
                        Image(systemName: "arrow.down")
                    }
                    .disabled(index == selectedExerciseIDs.count - 1)
                    Button(role: .destructive) {
                        removeExercise(exercise.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }

            if exercise.volumeUnit.usesMeasurementSide {
                Picker("记录口径", selection: measurementSideBinding(for: exercise.id)) {
                    ForEach(MeasurementSide.allCases) { side in
                        Text(side.title).tag(side)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("plan-measurement-side-\(exercise.name)")
            }

            if exercise.volumeUnit == .kilogram {
                Picker("训练方式", selection: Binding(get: { binding.wrappedValue.pattern }, set: { value in
                    var target = binding.wrappedValue
                    target.pattern = value; target.patternSource = .exerciseOverride
                    binding.wrappedValue = target
                })) {
                    ForEach(SetPlanPattern.allCases) { Text($0.title).tag($0) }
                }.accessibilityIdentifier("计划训练方式-\(exercise.name)")
                Text("组型不自动换算器械档位，请逐组核对重量和次数。").font(.caption)
            }
            Stepper(
                "计划组数：\(binding.wrappedValue.plannedSets.count)",
                value: plannedSetCountBinding(for: exercise.id),
                in: 1...12
            )
            .foregroundStyle(AppTheme.ink)

            HStack(spacing: 8) {
                Text("组").frame(width: 26)
                if exercise.volumeUnit.recordsSingleAmount {
                    Text("计划\(exercise.volumeUnit.inputTitle) · \(exercise.volumeUnit.symbol)")
                        .frame(maxWidth: .infinity)
                } else if exercise.volumeUnit == .bodyweight {
                    Text("负重").frame(maxWidth: .infinity)
                    Text("计划次数").frame(maxWidth: .infinity)
                } else {
                    Text("计划\(exercise.volumeUnit.inputTitle) · \(exercise.volumeUnit.symbol)")
                        .frame(maxWidth: .infinity)
                    Text("计划\(exercise.volumeUnit.repetitionTitle)").frame(maxWidth: .infinity)
                }
            }
            .font(.caption2)
            .foregroundStyle(AppTheme.secondaryText)

            ForEach(binding.wrappedValue.plannedSets.indices, id: \.self) { setIndex in
                plannedSetRow(
                    index: setIndex,
                    binding: plannedSetBinding(for: exercise.id, index: setIndex),
                    unit: exercise.volumeUnit,
                    exerciseName: exercise.name
                )
            }

            Picker("组间休息", selection: binding.restSeconds) {
                ForEach([30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { seconds in
                    Text("\(seconds) 秒").tag(seconds)
                }
            }
            .foregroundStyle(AppTheme.ink)
        }
        .cardSurface()
    }

    private func toggleMuscleGroup(_ group: String) {
        if selectedMuscleGroups.contains(group) {
            selectedMuscleGroups.remove(group)
            let removedIDs = exercises
                .filter { $0.muscleGroup == group }
                .map(\.id)
            selectedExerciseIDs.removeAll { removedIDs.contains($0) }
            removedIDs.forEach { targets.removeValue(forKey: $0) }
        } else {
            selectedMuscleGroups.insert(group)
        }
        recommendationVariant = 0
    }

    private func history(for exercise: Exercise) -> TrainingPlanHistory {
        TrainingPlanHistory.resolve(exercise: exercise, before: min(.now, selectedDate.startOfDay.addingDays(1)),
            excludingSessionID: activeSessionForSelectedDate?.id,
            sessions: sessions, snapshots: sessionExercises, logs: setLogs, schedules: schedules)
    }

    private func newTarget(for exercise: Exercise, count: Int, weight: Double, reps: Int, rest: Int) -> DailyExerciseTarget {
        let pattern = trainingPreference?.defaultPattern(for: exercise) ?? .fixed
        return DailyExerciseTarget(pattern: pattern, patternSource: .dayDefault,
            plannedSets: history(for: exercise).initialPlans(pattern: pattern, count: count, weight: weight, reps: reps),
            restSeconds: rest)
    }

    private func toggleExercise(_ recommendation: ExerciseRecommendation) {
        if selectedExerciseIDs.contains(recommendation.exerciseID) {
            removeExercise(recommendation.exerciseID)
        } else if let candidate = exercises.first(where: { $0.id == recommendation.exerciseID }),
                  let exercise = ExerciseSelectionCatalog.selection(for: candidate, in: exercises, excluding: Set(selectedExerciseIDs)) {
            guard exercise.id == recommendation.exerciseID else {
                addExerciseToMenu(exercise)
                return
            }
            selectedExerciseIDs.append(exercise.id)
            targets[exercise.id] = newTarget(for: exercise, count: recommendation.suggestedSets,
                weight: recommendation.suggestedWeight, reps: recommendation.minReps, rest: recommendation.restSeconds)
        }
    }

    private func addExerciseToMenu(_ candidate: Exercise) {
        guard let exercise = ExerciseSelectionCatalog.selection(for: candidate, in: exercises, excluding: Set(selectedExerciseIDs)) else { return }
        selectedMuscleGroups.insert(exercise.muscleGroup)
        selectedExerciseIDs.append(exercise.id)

        let recommendation = trainingPreference.flatMap { preference -> ExerciseRecommendation? in
            guard preference.isValid else { return nil }
            return WorkoutRecommendationService.recommendations(
            selectedMuscleGroups: [exercise.muscleGroup],
            exercises: exercises,
            sessions: sessions,
            sessionExercises: sessionExercises,
            setLogs: setLogs,
            templateExercises: templateExercises,
            preference: preference,
            variant: recommendationVariant,
            goalMode: trainingGoalMode
            ).first { $0.exerciseID == exercise.id }
        }

        targets[exercise.id] = newTarget(for: exercise,
            count: recommendation?.suggestedSets ?? trainingPreference?.defaultSetCount(for: exercise.muscleGroup) ?? 3,
            weight: recommendation?.suggestedWeight ?? 0,
            reps: recommendation?.minReps ?? (trainingGoalMode == .cuttingVolume ? 10 : 8),
            rest: recommendation?.restSeconds ?? exercise.defaultRestSeconds)
    }

    private func addExerciseToMenu(_ candidate: Exercise, draft: ExerciseSetupDraft) {
        guard let exercise = ExerciseSelectionCatalog.selection(for: candidate, in: exercises, excluding: Set(selectedExerciseIDs)) else { return }
        guard exercise.id == candidate.id else {
            errorMessage = "动作定义已更新，请重新选择并设置本次训练。"
            return
        }
        selectedMuscleGroups.insert(exercise.muscleGroup)
        selectedExerciseIDs.append(exercise.id)
        targets[exercise.id] = DailyExerciseTarget(
            pattern: draft.pattern,
            patternSource: .exerciseOverride,
            plannedSets: draft.plannedSets,
            restSeconds: draft.restSeconds
        )
    }

    private func handlePickedExercise(_ candidate: Exercise, draft: ExerciseSetupDraft?) {
        guard let exercise = ExerciseSelectionCatalog.selection(for: candidate, in: exercises, excluding: Set(selectedExerciseIDs)) else {
            errorMessage = "此动作已在本次选择中。"
            return
        }
        guard draft == nil || exercise.id == candidate.id else {
            errorMessage = "动作定义已更新，请重新选择并设置本次训练。"
            return
        }
        if let replacingExerciseID,
           let index = selectedExerciseIDs.firstIndex(of: replacingExerciseID) {
            let oldTarget = targets[replacingExerciseID]
            selectedExerciseIDs[index] = exercise.id
            targets.removeValue(forKey: replacingExerciseID)
            selectedMuscleGroups.insert(exercise.muscleGroup)
            if let draft {
                targets[exercise.id] = DailyExerciseTarget(
                    pattern: draft.pattern,
                    patternSource: .exerciseOverride,
                    plannedSets: draft.plannedSets,
                    restSeconds: draft.restSeconds
                )
            } else if let oldTarget {
                targets[exercise.id] = DailyExerciseTarget(
                    pattern: .fixed,
                    patternSource: .dayDefault,
                    plannedSets: WorkoutSetPlan.preset(
                        .fixed,
                        count: oldTarget.plannedSets.count,
                        baseWeight: 0,
                        baseReps: oldTarget.plannedSets.map(\.reps).max() ?? 8
                    ),
                    restSeconds: exercise.defaultRestSeconds
                )
            } else {
                addExerciseToMenu(exercise)
            }
            self.replacingExerciseID = nil
            return
        }

        if let draft {
            addExerciseToMenu(exercise, draft: draft)
        } else {
            addExerciseToMenu(exercise)
        }
    }

    private func removeExercise(_ id: UUID) {
        guard canRemoveExerciseFromCurrentMenu(id) else { return }
        if builderMode != .draft { isEditingPlan = true }
        selectedExerciseIDs.removeAll { $0 == id }
        targets.removeValue(forKey: id)
    }

    private func canRemoveExerciseFromCurrentMenu(_ exerciseID: UUID) -> Bool {
        guard selectedExerciseIDs.count > 1 else { return false }
        guard let activeSessionForSelectedDate,
              let snapshot = sessionExercises.first(where: {
                  $0.sessionID == activeSessionForSelectedDate.id && $0.exerciseID == exerciseID
              }) else {
            return true
        }
        return !setLogs.contains {
            $0.sessionExerciseID == snapshot.id && ($0.isCompleted || $0.reductionOrder != nil)
        }
    }

    private func editExercisePlan(_ id: UUID) {
        guard targets[id] != nil else { return }
        if builderMode != .draft { isEditingPlan = true }
        editingExerciseID = id
    }

    private func exercisePlanSummary(_ exercise: Exercise) -> String {
        guard let target = targets[exercise.id], !target.plannedSets.isEmpty else { return "尚未设置" }
        let plans = target.plannedSets
        if plans.allSatisfy({ $0.prescription != nil }) {
            let lower = plans.compactMap { $0.prescription?.repsLower }.min() ?? 1
            let upper = plans.compactMap { $0.prescription?.repsUpper }.max() ?? lower
            let range = lower == upper ? "\(lower)" : "\(lower)–\(upper)"
            let loads = plans.reduce(into: [String]()) { values, plan in
                let value = TrainingFormatters.weight(plan.weight)
                if !values.contains(value) { values.append(value) }
            }
            let load = plans.allSatisfy { $0.actualDefaultPolicy == .blank } ? "重量待校准"
                : exercise.volumeUnit.recordsNumericLoad ? loads.joined(separator: "/") + " " + exercise.volumeUnit.symbol
                : exercise.volumeUnit == .bodyweight ? "自重" : exercise.volumeUnit.symbol
            return "\(plans.count) 组 · \(load) · \(range) 次"
        }
        if exercise.volumeUnit.recordsSingleAmount {
            let amount = Set(plans.map(\.reps)).count == 1
                ? "\(plans.count)×\(plans[0].reps) \(exercise.volumeUnit.symbol)"
                : "\(plans.count) 组 · \(exercise.volumeUnit.symbol)"
            return amount
        }
        let reps = Set(plans.map(\.reps)).count == 1
            ? "\(plans.count)×\(plans[0].reps)"
            : "\(plans.count) 组"
        let load: String
        if exercise.volumeUnit.recordsNumericLoad {
            let first = TrainingFormatters.weight(plans.first?.weight ?? 0)
            let last = TrainingFormatters.weight(plans.last?.weight ?? 0)
            load = first == last
                ? "\(first) \(exercise.volumeUnit.symbol)"
                : "\(first)→\(last) \(exercise.volumeUnit.symbol)"
        } else if exercise.volumeUnit == .bodyweight {
            load = "自重"
        } else {
            load = "按数量"
        }
        return "\(reps) · \(load)"
    }

    private func readOnlySetSummary(
        _ plan: WorkoutSetPlan,
        unit: ExerciseVolumeUnit
    ) -> String {
        if let prescription = plan.prescription { return prescription.trainingSummary }
        if unit.recordsNumericLoad {
            return "\(TrainingFormatters.weight(plan.weight)) \(unit.symbol) × \(plan.reps)"
        }
        if unit == .bodyweight { return "自重 × \(plan.reps)" }
        return "\(plan.reps) \(unit.symbol)"
    }

    private func recordingBasis(
        for exercise: Exercise,
        target: DailyExerciseTarget?
    ) -> String {
        guard exercise.volumeUnit.usesMeasurementSide else {
            return exercise.volumeUnit == .bodyweight
                ? "自重次数"
                : exercise.volumeUnit.inputTitle
        }
        let side = target?.plannedSets.first?.weightSide ?? .bilateral
        return "\(exercise.volumeUnit.inputTitle) · \(side.title)"
    }

    private func moveExercise(_ id: UUID, offset: Int) {
        guard let index = selectedExerciseIDs.firstIndex(of: id) else { return }
        let target = index + offset
        guard selectedExerciseIDs.indices.contains(target) else { return }
        selectedExerciseIDs.swapAt(index, target)
        if activeSessionForSelectedDate != nil {
            syncActiveWorkoutMenu(showConfirmation: false)
        } else if hasPersistedPlan, !isEditingPlan {
            persistCurrentPlanSilently()
        }
    }

    private func reorderExercise(_ id: UUID, verticalTranslation: CGFloat) {
        guard let sourceIndex = selectedExerciseIDs.firstIndex(of: id) else { return }
        let rowStride: CGFloat = 66
        let offset = Int((verticalTranslation / rowStride).rounded())
        guard offset != 0 else { return }

        let destinationIndex = min(
            max(sourceIndex + offset, selectedExerciseIDs.startIndex),
            selectedExerciseIDs.index(before: selectedExerciseIDs.endIndex)
        )
        guard destinationIndex != sourceIndex else { return }

        withAnimation(.easeInOut(duration: 0.18)) {
            selectedExerciseIDs.move(
                fromOffsets: IndexSet(integer: sourceIndex),
                toOffset: destinationIndex > sourceIndex ? destinationIndex + 1 : destinationIndex
            )
        }

        if activeSessionForSelectedDate != nil {
            syncActiveWorkoutMenu(showConfirmation: false)
        } else if hasPersistedPlan, !isEditingPlan {
            persistCurrentPlanSilently()
        }
    }

    private func targetBinding(for id: UUID) -> Binding<DailyExerciseTarget> {
        Binding {
            targets[id] ?? DailyExerciseTarget(
                pattern: .fixed,
                patternSource: .dayDefault,
                plannedSets: WorkoutSetPlan.preset(.fixed, count: 3, baseWeight: 0, baseReps: 8),
                restSeconds: 90
            )
        } set: { newValue in
            targets[id] = newValue
        }
    }

    private func plannedSetBinding(for exerciseID: UUID, index: Int) -> Binding<WorkoutSetPlan> {
        Binding {
            guard let target = targets[exerciseID], target.plannedSets.indices.contains(index) else {
                return WorkoutSetPlan(weight: 0, reps: 1)
            }
            return target.plannedSets[index]
        } set: { newValue in
            guard var target = targets[exerciseID], target.plannedSets.indices.contains(index) else { return }
            target.plannedSets[index] = newValue
            targets[exerciseID] = target
        }
    }

    private func plannedSetCountBinding(for exerciseID: UUID) -> Binding<Int> {
        Binding {
            targets[exerciseID]?.plannedSets.count ?? 1
        } set: { newCount in
            guard var target = targets[exerciseID] else { return }
            let safeCount = min(max(1, newCount), 12)
            if safeCount > target.plannedSets.count {
                let seed = target.plannedSets.last ?? WorkoutSetPlan(weight: 0, reps: 8)
                for _ in target.plannedSets.count..<safeCount {
                    target.plannedSets.append(
                        WorkoutSetPlan(
                            weight: seed.weight,
                            reps: seed.reps,
                            weightSide: seed.weightSide,
                            repsSide: seed.repsSide
                        )
                    )
                }
            } else if safeCount < target.plannedSets.count {
                target.plannedSets.removeLast(target.plannedSets.count - safeCount)
            }
            targets[exerciseID] = target
        }
    }

    private func plannedSetRow(
        index: Int,
        binding: Binding<WorkoutSetPlan>,
        unit: ExerciseVolumeUnit,
        exerciseName: String
    ) -> some View {
        HStack(spacing: 8) {
            Text("\(index + 1)")
                .font(.caption.bold().monospacedDigit())
                .frame(width: 26)

            if unit.recordsNumericLoad {
                StableNumericTextField(
                    unit.symbol,
                    value: binding.weight,
                    maximumFractionDigits: 3,
                    accessibilityIdentifier: "planned-weight-\(exerciseName)-\(index + 1)"
                )
                .padding(.vertical, 8)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: .infinity)
            } else if unit == .bodyweight {
                Text("自重")
                    .font(.caption.bold())
                    .foregroundStyle(AppTheme.ink)
                    .frame(maxWidth: .infinity)
            }

            StableNumericTextField(
                unit.recordsSingleAmount ? unit.inputTitle : unit.repetitionTitle,
                value: binding.reps,
                accessibilityIdentifier: "planned-reps-\(exerciseName)-\(index + 1)"
            )
                .padding(.vertical, 8)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: .infinity)

        }
    }

    private func measurementSideBinding(for exerciseID: UUID) -> Binding<MeasurementSide> {
        Binding {
            targets[exerciseID]?.plannedSets.first?.weightSide ?? .bilateral
        } set: { side in
            guard var target = targets[exerciseID] else { return }
            target.plannedSets = target.plannedSets.map { plan in
                WorkoutSetPlan(
                    id: plan.id,
                    weight: plan.weight,
                    reps: plan.reps,
                    weightSide: side,
                    repsSide: side
                )
            }
            targets[exerciseID] = target
        }
    }

    private func loadExistingPlan(for date: Date, force: Bool = false) {
        let targetDate = date.startOfDay
        if !force, loadedDate?.isSameDay(as: targetDate) == true { return }
        loadedDate = targetDate
        selectedMuscleGroups = []
        selectedExerciseIDs = []
        targets = [:]
        frozenExerciseNotes = [:]
        loadedPlanTitle = ""
        loadedScheduleID = nil
        hasPersistedPlan = false
        isEditingPlan = false
        planningStage = .muscles
        expandedExerciseID = nil
        dayPlanPattern = trainingPreference?.preferredSetPlanPattern ?? .fixed

        if let active = activeSessionForSelectedDate,
           active.plannedDate.isSameDay(as: targetDate) {
            loadedPlanTitle = active.templateName
            let snapshots = sessionExercises
                .filter { $0.sessionID == active.id }
                .sorted { $0.order < $1.order }
            selectedExerciseIDs = snapshots.map(\.exerciseID)
            frozenExerciseNotes = Dictionary(uniqueKeysWithValues: snapshots.map { ($0.exerciseID, $0.exerciseNotes) })
            targets = Dictionary(uniqueKeysWithValues: snapshots.map { snapshot in
                (
                    snapshot.exerciseID,
                    DailyExerciseTarget(
                        pattern: snapshot.planPattern,
                        patternSource: snapshot.patternSource,
                        plannedSets: snapshot.plannedSets,
                        restSeconds: snapshot.restSeconds
                    )
                )
            })
            selectedMuscleGroups = Set(
                activeReplannedMuscleGroups(from: active.templateName)
                    ?? snapshots.map(\.muscleGroup).filter { !$0.isEmpty }
            )
            applyLoadedPatternMetadata(
                explicitPatternRaw: active.defaultPlanPatternRaw,
                itemPatterns: snapshots.map { ($0.exerciseID, $0.planPattern, $0.patternSourceRaw) }
            )
            hasPersistedPlan = true
            replaceExistingPlans = false
            return
        }

        if intent == .append && appendedScheduleID == nil { return }
        let cardioIDs = TrainingDateMenuService.cardioScheduleIDs(schedules: schedules, links: programLinks, revisions: programRevisions)
        let candidates = schedules
            .filter {
                $0.plannedDate.isSameDay(as: targetDate)
                    && !cardioIDs.contains($0.id)
                    && ($0.status == .planned || $0.status == .skipped)
            }
            .sorted { left, right in
                let leftOneOff = templates.first(where: { $0.id == left.templateID })?.isOneOff == true
                let rightOneOff = templates.first(where: { $0.id == right.templateID })?.isOneOff == true
                if leftOneOff != rightOneOff { return leftOneOff }
                return left.createdAt > right.createdAt
            }
        let preferredSchedule: ScheduledWorkout?
        if let scheduleID = initialScheduleID ?? appendedScheduleID {
            preferredSchedule = candidates.first { $0.id == scheduleID }
        } else {
            preferredSchedule = candidates.first(where: { $0.status == .planned }) ?? candidates.first
        }
        guard let schedule = preferredSchedule,
              let template = templates.first(where: { $0.id == schedule.templateID }) else {
            return
        }

        let items = templateExercises
            .filter { $0.templateID == template.id }
            .sorted { $0.order < $1.order }
        loadedScheduleID = schedule.id
        loadedPlanTitle = schedule.templateName
        frozenExerciseNotes = Dictionary(uniqueKeysWithValues: schedule.planSnapshot.map { ($0.exerciseID, $0.exerciseNotes) })
        selectedExerciseIDs = items.map(\.exerciseID)
        targets = Dictionary(uniqueKeysWithValues: items.map { item in
            (
                item.exerciseID,
                    DailyExerciseTarget(
                        pattern: item.planPattern,
                        patternSource: item.patternSource,
                        plannedSets: item.plannedSets,
                    restSeconds: item.restSeconds
                )
            )
        })
        let derivedGroups = items.compactMap { item in
            exercises.first(where: { $0.id == item.exerciseID })?.muscleGroup
        }
        selectedMuscleGroups = Set(
            template.focusMuscleGroups.isEmpty ? derivedGroups : template.focusMuscleGroups
        )
        applyLoadedPatternMetadata(
            explicitPatternRaw: template.defaultPlanPatternRaw,
            itemPatterns: items.map { ($0.exerciseID, $0.planPattern, $0.patternSourceRaw) }
        )
        hasPersistedPlan = true
        replaceExistingPlans = true
    }

    private func applyLoadedPatternMetadata(
        explicitPatternRaw: String?,
        itemPatterns: [(UUID, SetPlanPattern, String?)]
    ) {
        let resolution = DailyPlanPatternMetadataPolicy.resolve(
            explicitPatternRaw: explicitPatternRaw,
            itemPatterns: itemPatterns
        )
        dayPlanPattern = resolution.dayPattern
        for (id, source) in resolution.sources {
            guard var target = targets[id] else { continue }
            target.patternSource = source
            targets[id] = target
        }
    }

    private func savePlan(startAfterSaving: Bool) {
        if activeSessionForSelectedDate != nil {
            syncActiveWorkoutMenu(showConfirmation: true)
            return
        }

        let inputs = currentMenuInputs

        do {
            let schedule = try persistPlanInputs(inputs)
            loadedDate = selectedDate.startOfDay
            hasPersistedPlan = true
            isEditingPlan = false
            if startAfterSaving {
                Task { @MainActor in
                    do {
                        workoutSessionID = try await WorkoutService.startUsingAvailableBodyWeight(
                            schedule: schedule,
                            in: modelContext
                        )
                        showWorkout = true
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            } else if isEmbedded {
                savedMessage = "今天的训练安排已更新。开始训练后仍可按身体状态临时调整动作和组数。"
            } else {
                dismiss()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var currentMenuInputs: [DailyPlanExerciseInput] {
        selectedExerciseIDs.compactMap { id -> DailyPlanExerciseInput? in
            guard let target = targets[id] else { return nil }
            return DailyPlanExerciseInput(
                exerciseID: id,
                plannedSets: target.plannedSets,
                planPattern: target.pattern,
                patternSource: target.patternSource,
                restSeconds: target.restSeconds
            )
        }
    }

    private func persistCurrentPlanSilently() {
        do {
            _ = try persistPlanInputs(currentMenuInputs)
            loadedDate = selectedDate.startOfDay
            hasPersistedPlan = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func persistPlanInputs(_ inputs: [DailyPlanExerciseInput]) throws -> ScheduledWorkout {
        if let scheduleID = initialScheduleID ?? appendedScheduleID ?? loadedScheduleID {
            return try DailyPlanService.update(scheduleID: scheduleID,
                muscleGroups: selectedMuscleGroups.sorted(), defaultPlanPattern: dayPlanPattern,
                exercises: inputs, in: modelContext)
        }
        if intent == .append {
            let schedule = try DailyPlanService.append(on: selectedDate, muscleGroups: selectedMuscleGroups.sorted(),
                defaultPlanPattern: dayPlanPattern, exercises: inputs, in: modelContext)
            appendedScheduleID = schedule.id
            return schedule
        }
        return try DailyPlanService.create(on: selectedDate, muscleGroups: selectedMuscleGroups.sorted(),
            defaultPlanPattern: dayPlanPattern, exercises: inputs, replaceExistingPlans: replaceExistingPlans, in: modelContext)
    }

    @discardableResult
    private func syncActiveWorkoutMenu(showConfirmation: Bool) -> Bool {
        guard let activeSessionForSelectedDate else { return false }
        do {
            try WorkoutService.syncMenu(
                currentMenuInputs,
                to: activeSessionForSelectedDate,
                muscleGroups: selectedMuscleGroups.sorted(),
                defaultPlanPattern: dayPlanPattern,
                in: modelContext
            )
            loadedDate = selectedDate.startOfDay
            if showConfirmation {
                savedMessage = "进行中的训练安排已同步；返回训练页即可继续记录。"
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func activeReplannedMuscleGroups(from title: String) -> [String]? {
        let suffix = " · 当天菜单"
        guard title.hasSuffix(suffix) else { return nil }
        let prefix = String(title.dropLast(suffix.count))
        let groups = prefix.split(separator: "+").map {
            String($0).trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        return groups.isEmpty ? nil : groups
    }

    private func readinessColor(_ readiness: MuscleGroupAdvice.Readiness) -> Color {
        switch readiness {
        case .ready: return AppTheme.ink
        case .moderate: return Color(red: 0.50, green: 0.36, blue: 0.03)
        case .recover: return AppTheme.orange
        case .noHistory: return AppTheme.purple
        }
    }

    private func readinessIcon(_ readiness: MuscleGroupAdvice.Readiness) -> String {
        switch readiness {
        case .ready: return "checkmark.circle.fill"
        case .moderate: return "gauge.with.dots.needle.50percent"
        case .recover: return "bed.double.fill"
        case .noHistory: return "sparkles"
        }
    }
}

private extension Binding where Value == DailyExerciseTarget {
    var pattern: Binding<SetPlanPattern> {
        Binding<SetPlanPattern>(
            get: { wrappedValue.pattern },
            set: {
                var value = wrappedValue
                value.pattern = $0
                wrappedValue = value
            }
        )
    }

    var restSeconds: Binding<Int> {
        Binding<Int>(
            get: { wrappedValue.restSeconds },
            set: {
                var value = wrappedValue
                value.restSeconds = $0
                wrappedValue = value
            }
        )
    }
}

private extension Binding where Value == WorkoutSetPlan {
    var weight: Binding<Double> {
        Binding<Double>(
            get: { wrappedValue.weight },
            set: {
                var value = wrappedValue
                value.weight = Swift.max(0, $0)
                wrappedValue = value
            }
        )
    }

    var reps: Binding<Int> {
        Binding<Int>(
            get: { wrappedValue.reps },
            set: {
                var value = wrappedValue
                value.reps = Swift.max(1, $0)
                wrappedValue = value
            }
        )
    }

    var weightSide: Binding<MeasurementSide> {
        Binding<MeasurementSide>(
            get: { wrappedValue.weightSide },
            set: {
                var value = wrappedValue
                value.weightSide = $0
                wrappedValue = value
            }
        )
    }

    var repsSide: Binding<MeasurementSide> {
        Binding<MeasurementSide>(
            get: { wrappedValue.repsSide },
            set: {
                var value = wrappedValue
                value.repsSide = $0
                wrappedValue = value
            }
        )
    }
}
