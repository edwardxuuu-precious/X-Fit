import SwiftData
import SwiftUI
import UIKit
import Observation

/// Stable, explicitly refreshed membership for one workout. The model instances
/// remain observed by SwiftUI/@Bindable; ordinary field edits require no refetch.
@MainActor @Observable
final class ActiveWorkoutData {
    let sessionID: UUID
    private(set) var session: WorkoutSession?
    private(set) var exercises: [SessionExercise] = []
    private(set) var logs: [SetLog] = []
    private(set) var schedules: [ScheduledWorkout] = []
    private(set) var hasLoaded = false

    init(sessionID: UUID) { self.sessionID = sessionID }

    func reload(in context: ModelContext) throws {
        let currentID = sessionID
        var sessionRequest = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.id == currentID })
        sessionRequest.fetchLimit = 1
        let loadedSession = try context.fetch(sessionRequest).first
        let loadedExercises = try context.fetch(FetchDescriptor<SessionExercise>(
            predicate: #Predicate { $0.sessionID == currentID },
            sortBy: [SortDescriptor(\SessionExercise.order), SortDescriptor(\SessionExercise.id)]
        ))
        let loadedLogs = try context.fetch(FetchDescriptor<SetLog>(
            predicate: #Predicate { $0.sessionID == currentID },
            sortBy: [SortDescriptor(\SetLog.setNumber), SortDescriptor(\SetLog.id)]
        ))
        let loadedSchedules: [ScheduledWorkout]
        if let scheduleID = loadedSession?.scheduledWorkoutID {
            loadedSchedules = try context.fetch(FetchDescriptor<ScheduledWorkout>(predicate: #Predicate { $0.id == scheduleID }))
        } else {
            loadedSchedules = []
        }
        // Publish only after every fetch succeeds; never reseed or save actual values.
        session = loadedSession
        exercises = loadedSession == nil ? [] : loadedExercises
        logs = loadedSession == nil ? [] : loadedLogs
        schedules = loadedSchedules
        hasLoaded = true
    }
}

struct ActiveWorkoutView: View {
    private struct ExerciseNoteScrollID: Hashable {
        let sessionExerciseID: UUID
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(WorkoutSaveIssueState.self) private var saveIssues
    @ScaledMetric(relativeTo: .subheadline) private var actionIconSize: CGFloat = 16
    @State private var workoutData: ActiveWorkoutData

    let sessionID: UUID
    init(sessionID: UUID) {
        self.sessionID = sessionID
        _workoutData = State(initialValue: ActiveWorkoutData(sessionID: sessionID))
    }

    @State private var pendingReduction: (exercise: SessionExercise, candidateID: UUID)?
    @State private var showReductionConfirmation = false
    @State private var showFinishConfirmation = false
    @State private var showDiscardConfirmation = false
    @State private var showExercisePicker = false
    @State private var replacementPresentation: WorkoutExerciseReplacementPresentation?
    @State private var exerciseList: WorkoutExerciseList?
    @State private var inputBeforeExerciseList: WorkoutOrderInputFocus?
    // Legacy rest helpers remain decode-compatible but are no longer reachable from the workout UI.
    @State private var showRestEndedAlert = false
    @State private var restPromptedForEndDate: Date?
    @State private var selectedExerciseID: UUID?
    @State private var detailExercise: SessionExercise?
    @State private var editingNotesExerciseIDs: Set<UUID> = []
    @State private var focusedExerciseNote: ExerciseNoteScrollID?
    @AppStorage("xfit.active.expandedExercise") private var storedExpandedExercise = ""
    @State private var showsSessionNotes = false
    @State private var pendingFeelingExerciseIDs: Set<UUID> = []
    @State private var errorMessage: String?
    @State private var historyReferences: [UUID: WorkoutHistoryReference] = [:]
    @State private var historyDatesBySetID: [UUID: Date] = [:]
    @State private var completionSummary: WorkoutCompletionSummary?
    @State private var isKeyboardVisible = false

    private var session: WorkoutSession? { workoutData.session }
    private var sessionExercises: [SessionExercise] { workoutData.exercises }
    private var schedules: [ScheduledWorkout] { workoutData.schedules }

    private var orderedExercises: [SessionExercise] {
        MuscleCoverageService.stableOrder(sessionExercises, sessionID: sessionID)
    }

    private var logs: [SetLog] { workoutData.logs.filter { $0.reductionOrder == nil } }

    private var completedCount: Int {
        logs.filter(\.isCompleted).count
    }

    // Read-only legacy helpers keep old persisted rest state recoverable while the
    // active workout flow no longer exposes or starts rest tracking.
    private var activeRestLog: SetLog? {
        WorkoutRestTracking.activeLog(in: logs)
    }

    private var hasActiveRest: Bool {
        activeRestLog != nil || session?.restEndDate != nil
    }

    var body: some View {
        workoutContent
        .alert("剩余组已有输入", isPresented: replacementConfirmationPresented) {
            if case let .confirming(review)? = replacementPresentation {
                Button("继续选择替换动作") {
                    replacementPresentation = .choosing(review, confirmingEnteredData: true)
                }
            }
            Button("取消", role: .cancel) { replacementPresentation = nil }
        } message: {
            if case let .confirming(review)? = replacementPresentation {
                Text(review.sets.contains(where: \.isCompleted)
                    ? "已完成组保持原样。替换后，剩余组输入会保留为已减组记录，不会带给新动作。使用新动作设置后才会替换，取消保持原记录。"
                    : "使用新动作设置后，原动作及未完成输入会移除，不会带给新动作。选择或取消不会立即替换。")
            }
        }
        .sheet(item: replacementPickerPresented) { presentation in
            if case let .choosing(review, confirmingEnteredData) = presentation {
                ExercisePickerSheet(
                    title: "替换剩余动作",
                    excludedExerciseIDs: Set(orderedExercises.map(\.exerciseID)),
                    defaultSetCount: review.defaultSetCount,
                    onConfiguredSelect: { exercise, draft in
                        replaceExercise(exercise, configuration: draft, review: review,
                            confirmingEnteredData: confirmingEnteredData)
                    }
                ) { _ in }
                .sprintPage()
                .tint(AppTheme.ink)
            }
        }
    }

    private var workoutContent: some View {
        ScrollViewReader { proxy in
            if let session {
                ScrollView {
                    VStack(spacing: 12) {
                        workoutHeader(session)

                        ForEach(orderedExercises) { exercise in
                            exerciseCard(exercise, session: session)
                        }

                        DisclosureGroup("训练备注", isExpanded: $showsSessionNotes) {
                            notesCard(session)
                        }.font(.subheadline).foregroundStyle(AppTheme.secondaryText)

                        if !isKeyboardVisible {
                            workoutCompletionFooter
                        }
                    }
                    .padding(.horizontal, AppTheme.trainingPageMargin)
                    .padding(.vertical, 12)
                }
                .accessibilityIdentifier("active-workout-scroll")
                .scrollDismissesKeyboard(.immediately)
                .dismissKeyboardWhenScrolling {
                    dismissKeyboard()
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { _ in dismissKeyboard() }
                )
                .background(AppTheme.background)
                .contentShape(Rectangle())
                .onTapGesture { dismissKeyboard() }
                .navigationTitle(TrainingWorkoutPresentation.title(session.templateName))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { workoutToolbar }
                .interactiveDismissDisabled()
                .onChange(of: selectedExerciseID) { _, id in
                    storedExpandedExercise = id.map { "\(sessionID.uuidString):\($0.uuidString)" } ?? ""
                }
                .onChange(of: focusedExerciseNote) { _, _ in
                    revealFocusedExerciseNote(using: proxy)
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidChangeFrameNotification)) { _ in
                    revealFocusedExerciseNote(using: proxy)
                }
            } else if !workoutData.hasLoaded {
                ProgressView("读取本次训练…")
            } else {
                ContentUnavailableView("训练记录不存在", systemImage: "questionmark.folder")
            }
        }
        .sprintPage()
        .toolbarBackground(.hidden, for: .navigationBar)
        .onAppear { prepareWorkoutView() }
        .onDisappear {
            _ = flushPendingInput()
            WorkoutInputProfiler.shared.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .disabled(completionSummary != nil)
        .accessibilityHidden(completionSummary != nil)
        .fullScreenCover(item: $completionSummary, onDismiss: { dismiss() }) { summary in
            WorkoutCompletionCelebration(summary: summary) { setCompletionPresentation(nil) }
                .presentationBackground(.clear)
                .interactiveDismissDisabled()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { prepareWorkoutView() }
            else { _ = flushPendingInput(); WorkoutInputProfiler.shared.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            isKeyboardVisible = false
        }
        .confirmationDialog(
            "结束本次训练？",
            isPresented: $showFinishConfirmation,
            titleVisibility: .visible
        ) {
            Button("完成训练") { finishWorkout() }
            Button("继续记录", role: .cancel) {}
        } message: {
            Text(completedCount < logs.count ? "还有 \(logs.count - completedCount) 组未完成，未勾选的组不会计入训练容量。" : "所有工作组都已完成。")
        }
        .confirmationDialog(
            "放弃本次训练？",
            isPresented: $showDiscardConfirmation,
            titleVisibility: .visible
        ) {
            Button("放弃并退出", role: .destructive) { discardWorkout() }
            Button("继续训练", role: .cancel) {}
        } message: {
            Text("本次训练不会计入历史和统计，原训练日程会恢复为等待开始。")
        }
        .alert("这组已有输入", isPresented: $showReductionConfirmation) {
            Button("确认减组", role: .destructive) {
                if let pending = pendingReduction { reduceSet(pending.exercise, candidateID: pending.candidateID, confirmed: true) }
                pendingReduction = nil
            }
            Button("取消", role: .cancel) { pendingReduction = nil }
        } message: {
            Text("减组后内容会保留，结束训练前可撤销减组恢复。")
        }
        .alert("操作失败", isPresented: Binding(
            get: { detailExercise == nil && errorMessage != nil },
            set: { if !$0 && detailExercise == nil { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "未知错误")
        }
        .sheet(item: $detailExercise) { selection in
            exerciseDetailsSheet(for: selection)
        }
        .sheet(item: $exerciseList, onDismiss: {
            do { try reloadWorkoutData() }
            catch { errorMessage = "本次训练读取失败：\(error.localizedDescription)" }
            let inputFocus = inputBeforeExerciseList
            inputBeforeExerciseList = nil
            DispatchQueue.main.async { inputFocus?.restore() }
        }) { list in
            if let session {
                switch list {
                case .adjustment:
                    WorkoutExerciseAdjustmentSheet(
                        sessionID: sessionID,
                        plannedDate: session.plannedDate,
                        onReorder: reorderExercises,
                        onAdd: { exercise, draft in
                            guard flushPendingInput() else { throw WorkoutExerciseListError.inputSaveFailed }
                            try WorkoutService.addExercise(exercise, to: session, configuration: draft, in: modelContext)
                            refreshAfterExerciseAdjustment()
                        },
                        onRemove: { exercise in
                            guard flushPendingInput() else { throw WorkoutExerciseListError.inputSaveFailed }
                            try WorkoutService.removeExercise(exercise, from: session, confirmingDraftRemoval: true, in: modelContext)
                            refreshAfterExerciseAdjustment()
                        }
                    )
                    .sprintPage()
                    .tint(AppTheme.ink)
                case .order:
                    NavigationStack {
                        WorkoutExerciseOrderView(sessionID: sessionID, plannedDate: session.plannedDate,
                            onReorder: reorderExercises)
                    }
                    .sprintPage()
                    .tint(AppTheme.ink)
                }
            }
        }
        .sheet(isPresented: $showExercisePicker) {
            ExercisePickerSheet(
                title: "添加临时动作",
                excludedExerciseIDs: Set(orderedExercises.map(\.exerciseID)),
                onConfiguredSelect: { exercise, draft in
                    addExercise(exercise, configuration: draft)
                }
            ) { exercise in
                addExercise(exercise)
            }
            .sprintPage()
            .tint(AppTheme.ink)
        }

    }

    private func revealFocusedExerciseNote(using proxy: ScrollViewProxy) {
        guard isKeyboardVisible, let focusedExerciseNote else { return }
        proxy.scrollTo(focusedExerciseNote)
    }

    private var replacementConfirmationPresented: Binding<Bool> {
        Binding {
            if case .confirming? = replacementPresentation { return true }
            return false
        } set: { presented in
            if !presented, case .confirming? = replacementPresentation { replacementPresentation = nil }
        }
    }

    private var replacementPickerPresented: Binding<WorkoutExerciseReplacementPresentation?> {
        Binding {
            if case .choosing? = replacementPresentation { return replacementPresentation }
            return nil
        } set: { replacementPresentation = $0 }
    }

    @ToolbarContentBuilder
    private var workoutToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                Button {
                    presentExerciseList(.order)
                } label: {
                    Label("动作列表与排序", systemImage: "list.bullet")
                }
                .accessibilityIdentifier("调整今日菜单")

                Button {
                    showExercisePicker = true
                } label: {
                    Label("临时加动作", systemImage: "plus")
                }

                Divider()

                Button(role: .destructive) {
                    showDiscardConfirmation = true
                } label: {
                    Label("放弃本次训练", systemImage: "xmark.circle")
                }
                .accessibilityIdentifier("放弃本次训练")
            } label: {
                Label("更多训练操作", systemImage: "ellipsis")
            }
            .accessibilityIdentifier("训练更多操作")
            .simultaneousGesture(TapGesture().onEnded {
                inputBeforeExerciseList = WorkoutOrderInputFocus.capture()
            })
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("完成") { dismissKeyboard() }
        }
    }

    private func presentExerciseList(_ list: WorkoutExerciseList) {
        let inputFocus = WorkoutOrderInputFocus.capture() ?? (list == .order ? inputBeforeExerciseList : nil)
        guard flushPendingInput() else { return }
        inputBeforeExerciseList = inputFocus
        dismissKeyboard()
        exerciseList = list
    }

    private func reorderExercises(_ ids: [UUID]) throws {
        guard flushPendingInput() else { throw WorkoutExerciseListError.inputSaveFailed }
        try WorkoutService.reorderExercises(sessionID: sessionID, orderedSessionExerciseIDs: ids, in: modelContext)
    }

    private func refreshAfterExerciseAdjustment() {
        do { try reloadWorkoutData(refreshHistory: true) }
        catch { errorMessage = "本次训练读取失败：\(error.localizedDescription)" }
    }

    private func workoutHeader(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            let overviewLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            let metadataLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                : AnyLayout(HStackLayout(spacing: 5))
            overviewLayout {
                metadataLayout {
                    Label(session.status == .completed ? "已记录" : "进行中", systemImage: "record.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                    Text("开始于 \(session.startedAt, format: .dateTime.hour().minute())")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.secondaryText)
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(completedCount)")
                        .font(.title2.weight(.black).monospacedDigit())
                        .fontWidth(.condensed)
                        .foregroundStyle(AppTheme.ink)
                    Text("/ \(logs.count) 组")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(AppTheme.secondaryText)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(completedCount)/\(logs.count) 组")
                .accessibilityAddTraits(.isStaticText)
            }
            ProgressView(value: Double(completedCount), total: Double(max(1, logs.count)))
                .tint(AppTheme.accent)
            if session.status == .inProgress {
                Button {
                    presentExerciseList(.adjustment)
                } label: {
                    Label("调整动作", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(SprintSecondaryButtonStyle())
                .accessibilityIdentifier("active-workout-adjust-exercises")
            }
        }
        .padding(.top, 3).padding(.bottom, 12)
    }

    private func restModeCard(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("组间休息模式", systemImage: "stopwatch")
                    .font(.headline)
                Spacer()
                if hasActiveRest {
                    Text("本段结束后可切换")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Picker(
                "组间休息模式",
                selection: Binding(
                    get: { session.restMode.rawValue },
                    set: { rawValue in
                        session.restModeRaw = rawValue
                        session.restEndDate = nil
                        NotificationService.cancelRestEnd(sessionID: session.id)
                        saveQuietly()
                    }
                )
            ) {
                ForEach(WorkoutRestMode.allCases) { mode in
                    Text(mode.title).tag(mode.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .disabled(hasActiveRest)
            .accessibilityIdentifier("组间休息模式")

            Text(
                session.restMode == .countdown
                    ? "完成一组后按计划倒计时，仍可临时增减 30 秒。"
                    : "每组开始前点“开始本组”；完成后正向记录休息，下一组开始时自动保存真实间歇。"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .cardSurface()
    }

    private var adjustmentCard: some View {
        HStack(alignment: .center, spacing: 13) {
            Image(systemName: "slider.horizontal.3")
                .font(.headline.bold())
                .foregroundStyle(AppTheme.ink)
                .frame(width: 42, height: 42)
                .background(AppTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 4) {
                Text("按今天状态调整训练量")
                    .font(.subheadline.bold())
                Text("可增减未完成组、修改重量与次数；需要时也可临时增加动作。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 6)

            Button("临时加动作") {
                showExercisePicker = true
            }
            .font(.caption.bold())
            .buttonStyle(SprintSecondaryButtonStyle())
            .fixedSize(horizontal: true, vertical: false)
            .tint(AppTheme.ink)
        }
        .cardSurface()
    }

    @ViewBuilder
    private func restTimer(_ session: WorkoutSession, plannedRestSeconds: Int?) -> some View {
        if session.restMode == .freestyle, let startedAt = activeRestLog?.restStartedAt {
            freestyleRestTimer(session, startedAt: startedAt)
        } else {
            countdownRestTimer(session, plannedRestSeconds: plannedRestSeconds)
        }
    }

    private func countdownRestTimer(_ session: WorkoutSession, plannedRestSeconds: Int?) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let remaining = max(0, Int((session.restEndDate ?? timeline.date).timeIntervalSince(timeline.date).rounded(.up)))

            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(AppTheme.accent.opacity(0.14))
                        Image(systemName: "timer")
                            .font(.title2.bold())
                            .foregroundStyle(AppTheme.ink)
                    }
                    .frame(width: 52, height: 52)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(remaining > 0 ? "组间休息" : "休息结束")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text(TrainingFormatters.clock(remaining))
                            .font(.title.bold().monospacedDigit())
                            .accessibilityIdentifier("rest-timer-value")
                        if let plannedRestSeconds {
                            Text("计划默认休息 \(plannedRestSeconds) 秒")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    Button {
                        endRest(session)
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(SprintSecondaryButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("结束休息")
                }

                HStack(spacing: 12) {
                    Button {
                        adjustRest(session, by: -30)
                    } label: {
                        Label("−30 秒", systemImage: "minus")
                            .font(.subheadline.bold().monospacedDigit())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SprintSecondaryButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("减少 30 秒休息")

                    Button {
                        adjustRest(session, by: 30)
                    } label: {
                        Label("+30 秒", systemImage: "plus")
                            .font(.subheadline.bold().monospacedDigit())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SprintPrimaryButtonStyle())
                    .accessibilityLabel("增加 30 秒休息")
                }
            }
            .cardSurface()
            .onChange(of: remaining) { _, value in
                // A newly backgrounded app can continue receiving timeline ticks
                // during iOS's short suspension grace period. Cancelling the
                // request there races notificationd and can suppress the alert
                // exactly when the user locks the phone. Let the system deliver
                // in the background; scene activation reconciles the expired rest.
                if value == 0, session.restEndDate != nil, scenePhase == .active {
                    presentRestEndedAlert(session)
                }
            }
        }
    }

    private func freestyleRestTimer(_ session: WorkoutSession, startedAt: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let elapsed = max(0, Int(timeline.date.timeIntervalSince(startedAt).rounded(.down)))

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(AppTheme.accent.opacity(0.14))
                        Image(systemName: "stopwatch.fill")
                            .font(.title2.bold())
                            .foregroundStyle(AppTheme.ink)
                    }
                    .frame(width: 52, height: 52)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("自由组间计时")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text(TrainingFormatters.clock(elapsed))
                            .font(.title.bold().monospacedDigit())
                            .accessibilityIdentifier("freestyle-rest-timer-value")
                        Text("下一组开始前点对应的“开始本组”")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                }

                HStack(spacing: 12) {
                    Button {
                        finishRest(session)
                    } label: {
                        Label("仅结束休息", systemImage: "stop.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SprintPrimaryButtonStyle())
                    .accessibilityLabel("结束自由休息")

                    Button {
                        abandonRest(session)
                    } label: {
                        Text("漏点了，稍后补录")
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SprintSecondaryButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("取消本段休息并稍后补录")
                }
            }
            .cardSurface()
        }
    }

    @ViewBuilder
    private func exerciseCard(_ exercise: SessionExercise, session: WorkoutSession) -> some View {
        let exerciseLogs = logs
            .filter { $0.sessionExerciseID == exercise.id }
            .sorted { $0.setNumber < $1.setNumber }
        let isExerciseComplete = !exerciseLogs.isEmpty && exerciseLogs.allSatisfy(\.isCompleted)

        if selectedExerciseID != exercise.id {
            completedExerciseCard(exercise, logs: exerciseLogs)
        } else {
        VStack(alignment: .leading, spacing: AppTheme.trainingSetSpacing) {
            TrainingExerciseHeader(exerciseID: exercise.exerciseID, name: exercise.exerciseName,
                title: exercise.displayName + (exercise.volumeUnit == .bodyweight ? " · 自重" : ""),
                expanded: true, completed: isExerciseComplete,
                disabled: pendingFeelingExerciseIDs.contains(exercise.id),
                titleIdentifier: "展开动作标题-\(exercise.exerciseName)", spokenTitle: "折叠",
                onToggle: {
                    guard !pendingFeelingExerciseIDs.contains(exercise.id), flushPendingInput() else { return }
                    selectedExerciseID = nil
                }) {
                HStack(spacing: 8) {
                    replacementButton(for: exercise)
                    exerciseDetailsButton(for: exercise)
                }.fixedSize(horizontal: true, vertical: false)
            }

            if exercise.volumeUnit.usesMeasurementSide && !exerciseLogs.isEmpty {
                Text(actualMeasurementBasis(exerciseLogs))
                    .font(.caption2).foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("实际口径-\(exercise.exerciseName)")
            }

            if !dynamicTypeSize.isAccessibilitySize {
                if exercise.recordsBandResistance {
                    TrainingSetColumnLabels(load: "阻力", amount: "数量 个", showsCompletion: true)
                } else if exercise.recordsMachineAssistance {
                    TrainingSetColumnLabels(load: "辅助重量 kg", amount: "次数", showsCompletion: true)
                } else if exercise.volumeUnit.recordsSingleAmount {
                    TrainingSetColumnLabels(load: nil, amount: "\(exercise.volumeUnit.inputTitle) \(exercise.volumeUnit.symbol)",
                        showsCompletion: true)
                } else if exercise.volumeUnit == .bodyweight {
                    TrainingSetColumnLabels(load: nil, amount: "次数", showsCompletion: true)
                } else {
                    TrainingSetColumnLabels(load: "\(exercise.volumeUnit.inputTitle) \(exercise.volumeUnit.symbol)",
                        amount: exercise.volumeUnit.repetitionTitle, showsCompletion: true)
                }
            }
            ForEach(exerciseLogs) { log in
                SetLogRow(
                    log: log,
                    exerciseName: exercise.exerciseName,
                    volumeUnit: exercise.volumeUnit,
                    recordsMachineAssistance: exercise.recordsMachineAssistance,
                    recordsBandResistance: exercise.recordsBandResistance,
                    beforeOpenRIR: { flushPendingInput() },
                    onEdit: {
                        WorkoutExerciseTracking.recordInteraction(with: exercise)
                        saveQuietly(isInputCommit: true)
                    },
                    onToggle: { toggle(log, exercise: exercise) }
                )
            }

            if exerciseLogs.isEmpty {
                Text("本次不做")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("active-skipped-\(exercise.exerciseName)")
            }

            HStack(spacing: 8) {
                Button { addSet(to: exercise) } label: {
                    exerciseActionLabel("加组", systemImage: "plus")
                }
                .buttonStyle(WorkoutSetCountButtonStyle(isPrimary: false))
                .accessibilityIdentifier("active-add-set-\(exercise.exerciseName)")
                Button { requestReduction(for: exercise) } label: {
                    exerciseActionLabel("减组", systemImage: "minus")
                }
                .buttonStyle(WorkoutSetCountButtonStyle(isPrimary: false))
                .disabled(!exerciseLogs.contains { !$0.isCompleted })
                .accessibilityIdentifier("active-reduce-set-\(exercise.exerciseName)")
                Button {
                    if editingNotesExerciseIDs.contains(exercise.id) {
                        guard flushPendingInput() else { return }
                        editingNotesExerciseIDs.remove(exercise.id)
                    } else {
                        editingNotesExerciseIDs.insert(exercise.id)
                    }
                } label: {
                    exerciseActionLabel("备注", systemImage: exercise.performanceNotes.isEmpty ? "note.text" : "checkmark.circle.fill")
                }
                .buttonStyle(WorkoutSetCountButtonStyle(isPrimary: false))
                .accessibilityLabel(exercise.performanceNotes.isEmpty ? "备注，添加本次备注" : "备注，已填，\(exercise.performanceNotes)")
                .accessibilityValue(editingNotesExerciseIDs.contains(exercise.id) ? "展开" : "收起")
                .accessibilityIdentifier("动作备注入口-\(exercise.exerciseName)")
            }

            if workoutData.logs.contains(where: { $0.sessionExerciseID == exercise.id && $0.reductionOrder != nil }) {
                Button { restoreReducedSet(for: exercise) } label: {
                    Label("撤销减组", systemImage: "arrow.uturn.backward")
                        .font(.caption).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppTheme.secondaryText)
                .accessibilityIdentifier("active-restore-reduced-set-\(exercise.exerciseName)")
            }

            if isExerciseComplete {
                exerciseFeeling(exercise)
            }

            if editingNotesExerciseIDs.contains(exercise.id) {
                let noteID = ExerciseNoteScrollID(sessionExerciseID: exercise.id)
                BufferedWorkoutTextEditor(
                    placeholder: "记录这个动作的状态、疼痛或技术提醒",
                    text: Binding(
                        get: { exercise.performanceNotes },
                        set: {
                            exercise.performanceNotes = $0
                            saveQuietly(isInputCommit: true)
                        }
                    ),
                    accessibilityIdentifier: "动作备注-\(exercise.exerciseName)",
                    onEditingChanged: { isEditing in
                        if isEditing {
                            focusedExerciseNote = noteID
                        } else if focusedExerciseNote == noteID {
                            focusedExerciseNote = nil
                        }
                    }
                )
                .frame(height: 88)
                .font(.caption)
                .padding(10)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                .id(noteID)
            }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(AppTheme.line).frame(height: 0.5)
        }
        }
    }

    private func exerciseActionLabel(_ title: String, systemImage: String) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            Image(systemName: systemImage)
                .frame(width: actionIconSize, height: actionIconSize)
                .accessibilityHidden(true)
            Text(title).lineLimit(1).fixedSize()
        }
        .font(.subheadline.weight(.medium))
        .frame(maxWidth: .infinity, minHeight: 48)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 8 : 0)
        .contentShape(Rectangle())
    }

    private func exerciseDetailsButton(for exercise: SessionExercise) -> some View {
        Button {
            guard flushPendingInput() else { return }
            detailExercise = exercise
        } label: {
            Image(systemName: "info.circle")
                .font(.subheadline.weight(.medium))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(AppTheme.secondaryText)
        .accessibilityLabel("\(exercise.displayName)，查看动作详情")
        .accessibilityIdentifier("active-exercise-details-\(exercise.exerciseName)")
    }

    private func exerciseDetailsSheet(for selection: SessionExercise) -> some View {
        NavigationStack {
            Group {
                if let exercise = workoutData.exercises.first(where: { $0.id == selection.id }) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            ExerciseIdentityHeader(exerciseID: exercise.exerciseID, rawName: exercise.exerciseName)
                            prTestMenu(for: exercise)
                            exerciseDetailsContent(ExerciseDetailReadContext(exercise: exercise,
                                logs: logs.filter { $0.sessionExerciseID == exercise.id }, history: historyReferences[exercise.id]))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                    }
                    .accessibilityIdentifier("workout-exercise-details-scroll")
                } else {
                    ContentUnavailableView("动作记录不可用", systemImage: "questionmark.folder")
                }
            }
            .navigationTitle("动作详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { closeExerciseDetails() }
                        .accessibilityIdentifier("关闭动作详情")
                }
            }
        }
        .sprintPage()
        .tint(AppTheme.ink)
        .presentationDetents([.large])
        .safeAreaInset(edge: .bottom) {
            if saveIssues.issue?.sessionID == sessionID {
                HStack(spacing: 12) {
                    Text("训练保存失败，请保持 App 打开并重试。")
                        .font(.caption)
                        .accessibilityIdentifier("动作详情-训练保存失败")
                    Spacer(minLength: 0)
                    Button("重试保存") { saveIssues.retry(in: modelContext) }
                        .font(.subheadline.bold())
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("动作详情-重试训练保存")
                }
                .padding(16)
                .background(AppTheme.surface)
            }
        }
        .alert("操作失败", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "未知错误")
        }
    }

    @ViewBuilder
    private func prTestMenu(for exercise: SessionExercise) -> some View {
        let workSets = logs.filter { $0.sessionExerciseID == exercise.id && !$0.isWarmup }
            .sorted { $0.setNumber < $1.setNumber }
        if !workSets.isEmpty, !exercise.volumeUnit.recordsSingleAmount {
            Menu {
                ForEach(workSets) { log in
                    Button {
                        togglePRTest(log, exercise: exercise)
                    } label: {
                        Label(log.isPRTest == true ? "取消第 \(log.setNumber) 组的 PR 测试" : "第 \(log.setNumber) 组 · PR 测试",
                              systemImage: log.isPRTest == true ? "checkmark.circle" : "flag")
                    }
                    .accessibilityIdentifier("pr-test-set-\(log.setNumber)")
                }
            } label: {
                Label("PR 测试组", systemImage: "flag")
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("active-pr-tests-\(exercise.exerciseName)")
        }
    }

    private func togglePRTest(_ log: SetLog, exercise: SessionExercise) {
        guard flushPendingInput() else { return }
        let previous = log.isPRTest
        log.isPRTest = previous == true ? nil : true
        do {
            try modelContext.save()
            selectedExerciseID = exercise.id
            closeExerciseDetails()
        } catch {
            log.isPRTest = previous
            errorMessage = "无法保存 PR 测试组：\(error.localizedDescription)"
        }
    }

    private func closeExerciseDetails() {
        detailExercise = nil
    }

    private struct ExerciseDetailReadContext {
        let exercise: SessionExercise
        let logs: [SetLog]
        let history: WorkoutHistoryReference?
    }

    private func exerciseExplanationLink(for exercise: SessionExercise) -> some View {
        NavigationLink {
            ExerciseExplanationView(exerciseID: exercise.exerciseID, name: exercise.exerciseName,
                equipment: exercise.equipmentSnapshot ?? "", referenceURL: exercise.referenceURL,
                onClose: { closeExerciseDetails() })
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "viewfinder").accessibilityHidden(true)
                Text("怎么做和注意事项").font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
            }.frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .padding(.horizontal, 16)
                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("动作说明与演示")
    }

    @ViewBuilder
    private func exerciseDetailsContent(_ context: ExerciseDetailReadContext) -> some View {
        let exercise = context.exercise
        let exerciseLogs = context.logs
        let guidance = ExerciseDetailGuidance(unit: exercise.volumeUnit, plans: exercise.plannedSets, notes: exercise.exerciseNotes)
        exerciseExplanationLink(for: exercise)
        if let notice = TrainingWorkoutPresentation.conditionNotice(in: exercise.exerciseNotes) {
            Label(notice, systemImage: "exclamationmark.circle")
                .font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("训练条件-\(exercise.exerciseName)")
        }
        ExerciseDetailCard("本次怎么记录", symbol: "clipboard") {
            Text("按本次计划").font(.caption).foregroundStyle(AppTheme.secondaryText)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
            layout {
                ForEach(guidance.facts) { fact in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(fact.title).font(.caption).foregroundStyle(AppTheme.secondaryText)
                        Text(fact.value).font(.body.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("详情记录提示-\(exercise.exerciseName)-\(fact.title)")
                }
            }
            if let loadGuidance = guidance.loadGuidance {
                Label(loadGuidance, systemImage: "scalemass")
                    .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("详情载荷口径-\(exercise.exerciseName)")
            }
            if let preparation = guidance.preparation {
                Label("准备组 · \(preparation)", systemImage: "flame")
                    .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("详情准备组-\(exercise.exerciseName)")
            }
        }
        .accessibilityIdentifier("训练口径-\(exercise.exerciseName)")

        previousWorkoutSummary(for: exercise, history: context.history)

        if exercise.volumeUnit == .bodyweight {
            let bodyWeightSnapshot = exercise.bodyWeightKgSnapshot.flatMap { weight -> Double? in
                weight.isFinite && weight > 0 ? weight : nil
            }
            ExerciseDetailCard("体重快照") {
                Text(bodyWeightSnapshot.map { "\(TrainingFormatters.weight($0)) kg" } ?? "暂无体重快照")
                    .font(.body.weight(.semibold))
                    .accessibilityLabel(bodyWeightSnapshot.map { "体重快照 · \(TrainingFormatters.weight($0)) kg" } ?? "暂无体重快照")
                    .accessibilityIdentifier("体重快照-\(exercise.exerciseName)")
                if bodyWeightSnapshot != nil {
                    Text(exercise.bodyWeightSnapshotSourceDate.map {
                        "来源测量 \($0.formatted(date: .abbreviated, time: .omitted))"
                    } ?? "来源日期未知")
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                        .accessibilityIdentifier("体重快照来源-\(exercise.exerciseName)")
                }
            }
        }
        if exerciseLogs.contains(where: { $0.actualEntrySource == .history }) {
            Label("历史预填，非本次负重建议 · 可修改", systemImage: "clock.arrow.circlepath")
                .font(.caption).foregroundStyle(AppTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("详情历史预填-\(exercise.exerciseName)")
        } else {
            Text("实际记录与原计划分别保留").font(.caption).foregroundStyle(AppTheme.secondaryText)
        }
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                if let firstPlan = exercise.plannedSets.first {
                    ExerciseDetailValueHeader(fields: ExerciseDetailValue.fields(unit: exercise.volumeUnit,
                        weight: firstPlan.weight, reps: firstPlan.reps))
                }
                ForEach(Array(exercise.plannedSets.enumerated()), id: \.element.id) { index, plan in
                    let value = TrainingWorkoutPresentation.planValue(plan, unit: exercise.volumeUnit)
                    let fields = ExerciseDetailValue.fields(unit: exercise.volumeUnit, weight: plan.weight, reps: plan.reps,
                        weightIsBlank: exercise.volumeUnit.recordsNumericLoad && plan.actualDefaultPolicy == .blank && plan.weight == 0,
                        missingWeightLabel: "待校准")
                    let basis = ExerciseDetailValue.planBasis(plan, unit: exercise.volumeUnit)
                    ExerciseDetailValueRow(number: index + 1,
                        fields: fields,
                        spokenValue: [ExerciseDetailValue.spokenValue(fields), basis].compactMap { $0 }.joined(separator: "，"),
                        basis: basis)
                        .accessibilityIdentifier("详情计划组-\(exercise.exerciseName)-\(index + 1)")
                    if let target = plan.prescription {
                        Text("第 \(index + 1) 组 · \(value) · \(target.trainingSummary)")
                            .font(.caption).foregroundStyle(AppTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("完整训练目标-\(exercise.exerciseName)-\(index + 1)")
                    } else {
                        Text("第 \(index + 1) 组 · \(value)")
                            .font(.caption).foregroundStyle(AppTheme.secondaryText)
                            .accessibilityIdentifier("完整训练目标-\(exercise.exerciseName)-\(index + 1)")
                    }
                }
                Text("计划目标与实际记录分别保留")
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
            }.padding(.top, 12)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("本次计划").font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("详情本次计划-\(exercise.exerciseName)")
                Text("\(exercise.plannedSets.count) 组 · 查看逐组目标与休息")
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
            }.frame(minHeight: 48, alignment: .leading)
        }

        ExerciseNameSourceDisclosure(exerciseID: exercise.exerciseID, rawName: exercise.exerciseName,
            originalNotes: exercise.exerciseNotes)
        if let url = URL(string: exercise.referenceURL), !exercise.referenceURL.isEmpty {
            Link(destination: url) { Label("查看动作资料", systemImage: "link") }
                .font(.subheadline).foregroundStyle(AppTheme.ink)
        }
        if exercise.volumeUnit.usesMeasurementSide {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("记录口径", selection: measurementSideBinding(for: exercise)) {
                        ForEach(MeasurementSide.allCases) { side in Text(side.title).tag(side) }
                    }.pickerStyle(.segmented)
                        .disabled(exerciseLogs.allSatisfy(\.isCompleted))
                        .accessibilityIdentifier("active-measurement-side-\(exercise.exerciseName)")
                    Text("仅调整尚未完成的组。历史记录保留原口径。")
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                }.padding(.top, 12)
            } label: {
                Text("记录设置").font(.subheadline.weight(.medium)).frame(minHeight: 44)
                    .accessibilityIdentifier("详情记录设置-\(exercise.exerciseName)")
            }
        }
        Button("恢复计划值") {
            guard flushPendingInput() else { return }
            do { try WorkoutService.restorePlanDefaults(for: exercise, in: modelContext) }
            catch { errorMessage = error.localizedDescription }
        }
        .frame(minHeight: 44)
        .disabled(exerciseLogs.allSatisfy { $0.isCompleted || $0.startedAt != nil })
        .accessibilityLabel("恢复计划默认值")
        .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
    }

    @ViewBuilder
    private func exerciseFeeling(_ exercise: SessionExercise) -> some View {
        if pendingFeelingExerciseIDs.contains(exercise.id) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("动作感受").font(.caption.weight(.semibold))
                    Spacer()
                    Text("选一个").font(.caption2).foregroundStyle(AppTheme.secondaryText)
                }
                feelingChoices(for: exercise)
            }
            .padding(.top, 6)
        } else {
            DisclosureGroup {
                feelingChoices(for: exercise)
            } label: {
                HStack {
                    Text("动作感受")
                    Spacer(minLength: 8)
                    if let feeling = exercise.feeling {
                        feelingIcon(feeling)
                    } else {
                        Text("未记录")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("动作感受，\(exercise.feeling?.title ?? "未记录")")
                .accessibilityIdentifier("动作感受入口-\(exercise.exerciseName)")
            }
            .font(.caption)
            .foregroundStyle(AppTheme.secondaryText)
            .tint(AppTheme.secondaryText)
        }
    }

    private func feelingChoices(for exercise: SessionExercise) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(WorkoutFeeling.allCases) { feeling in
                    Button {
                        completeFeeling(feeling, for: exercise)
                    } label: {
                        feelingIcon(feeling, size: 24)
                            .frame(width: 44, height: 44)
                            .background(exercise.feeling == feeling ? AppTheme.accent : .clear,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .frame(width: 52, height: 52)
                            .overlay(alignment: .topTrailing) {
                                if exercise.feeling == feeling {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 7, weight: .bold))
                                        .foregroundStyle(AppTheme.accent)
                                        .frame(width: 12, height: 12)
                                        .background(AppTheme.ink, in: Circle())
                                        .padding(2)
                                        .accessibilityHidden(true)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(exercise.feeling == feeling ? AppTheme.ink : AppTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .contextMenu { Text(feeling.title) }
                    .accessibilityLabel(feeling.title)
                    .accessibilityHint("轻点记录感受，长按查看含义")
                    .accessibilityIdentifier("动作感受-\(feeling.rawValue)")
                    .accessibilityAddTraits(exercise.feeling == feeling ? .isSelected : [])
                }
            }
            Button("跳过感受并收起") {
                skipFeeling(for: exercise)
            }
            .font(.caption)
            .foregroundStyle(AppTheme.secondaryText)
            .frame(minHeight: 44)
            .buttonStyle(.plain)
            .accessibilityIdentifier("跳过感受并收起")
        }
    }

    private func feelingIcon(_ feeling: WorkoutFeeling, size: CGFloat = 20) -> some View {
        Image(feelingAssetName(feeling))
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private func feelingAssetName(_ feeling: WorkoutFeeling) -> String {
        switch feeling {
        case .painful: return "WorkoutFeelingPainful"
        case .exhausted: return "WorkoutFeelingExhausted"
        case .hard: return "WorkoutFeelingHard"
        case .good: return "WorkoutFeelingGood"
        case .strong: return "WorkoutFeelingStrong"
        }
    }

    private func actualMeasurementBasis(_ logs: [SetLog]) -> String {
        let sides = logs.map { log in
            (log.actualWeightSideRaw.flatMap(MeasurementSide.init(rawValue:)) ?? .unknown,
             log.actualRepsSideRaw.flatMap(MeasurementSide.init(rawValue:)) ?? .unknown)
        }
        guard let first = sides.first else { return "重量未注明 · 次数未注明" }
        guard sides.allSatisfy({ $0.0 == first.0 && $0.1 == first.1 }) else { return "口径按各组记录" }
        return "重量\(first.0.title) · 次数\(first.1.title)"
    }

    private func completedExerciseCard(
        _ exercise: SessionExercise,
        logs exerciseLogs: [SetLog]
    ) -> some View {
        let completed = exerciseLogs.filter(\.isCompleted).count
        let complete = !exerciseLogs.isEmpty && completed == exerciseLogs.count
        let typeDescription = exercise.volumeUnit == .bodyweight ? "，自重" : ""
        let progressDescription: String = exerciseLogs.isEmpty ? "本次不做"
            : (complete ? "已完成 \(completed) 组" : "已完成 \(completed)/\(exerciseLogs.count) 组")
        let feelingDescription = exercise.feeling.map { "，感受 \($0.title)" } ?? ""
        let subtitle = (exerciseLogs.isEmpty ? "本次不做" : "\(completed)/\(exerciseLogs.count) 组")
            + (exercise.durationSeconds.map { " · 用时 \(TrainingFormatters.clock($0))" } ?? "")
        return TrainingExerciseHeader(exerciseID: exercise.exerciseID, name: exercise.exerciseName,
            title: exercise.displayName + (exercise.volumeUnit == .bodyweight ? " · 自重" : ""),
            subtitle: subtitle, completed: complete, feelingAsset: exercise.feeling.map(feelingAssetName),
            identifier: "切换动作-\(exercise.exerciseName)",
            spokenTitle: "\(exercise.displayName)\(typeDescription)，\(progressDescription)\(feelingDescription)，点按展开记录",
            onToggle: {
                guard flushPendingInput() else { return }
                selectedExerciseID = exercise.id
            }) {
            HStack(spacing: 8) {
                replacementButton(for: exercise)
                exerciseDetailsButton(for: exercise)
            }.fixedSize(horizontal: true, vertical: false)
        }
    }

    private func replacementButton(for exercise: SessionExercise) -> some View {
        TrainingRowAction(symbol: "arrow.left.arrow.right", label: "替换\(exercise.displayName)剩余动作",
            identifier: "active-replace-exercise-\(exercise.exerciseName)") { requestReplacement(for: exercise) }
            .disabled(session?.status != .inProgress || !logs.contains {
                $0.sessionExerciseID == exercise.id && !$0.isCompleted
            })
    }

    private func isExerciseCompleted(_ exercise: SessionExercise) -> Bool {
        let exerciseLogs = logs.filter { $0.sessionExerciseID == exercise.id }
        return !exerciseLogs.isEmpty && exerciseLogs.allSatisfy(\.isCompleted)
    }

    private func completeFeeling(_ feeling: WorkoutFeeling, for exercise: SessionExercise) {
        exercise.feeling = feeling
        pendingFeelingExerciseIDs.remove(exercise.id)
        selectedExerciseID = MuscleCoverageService.initialExpandedID(orderedExercises.filter { $0.id != exercise.id }, logs: logs)
        saveQuietly()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func skipFeeling(for exercise: SessionExercise) {
        pendingFeelingExerciseIDs.remove(exercise.id)
        selectedExerciseID = MuscleCoverageService.initialExpandedID(orderedExercises.filter { $0.id != exercise.id }, logs: logs)
        saveQuietly()
    }

    private func addExercise(_ exercise: Exercise, configuration: ExerciseSetupDraft? = nil) {
        guard let session, flushPendingInput() else { return }
        do {
            try WorkoutService.addExercise(
                exercise,
                to: session,
                configuration: configuration,
                in: modelContext
            )
            try reloadWorkoutData(refreshHistory: true)
            showExercisePicker = false
            selectedExerciseID = orderedExercises.last { $0.exerciseID == exercise.id }?.id
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func requestReplacement(for exercise: SessionExercise) {
        guard replacementPresentation == nil, flushPendingInput() else { return }
        do {
            let review = try WorkoutService.replacementReview(sessionID: sessionID,
                sourceSessionExerciseID: exercise.id, in: modelContext)
            dismissKeyboard()
            replacementPresentation = review.requiresEnteredDataConfirmation
                ? .confirming(review) : .choosing(review, confirmingEnteredData: false)
        } catch { errorMessage = error.localizedDescription }
    }

    private func replaceExercise(
        _ exercise: Exercise,
        configuration: ExerciseSetupDraft,
        review: WorkoutExerciseReplacementReview,
        confirmingEnteredData: Bool
    ) {
        guard flushPendingInput() else { return }
        do {
            let replacement = try WorkoutService.replaceRemainingExercise(review: review,
                with: exercise, configuration: configuration, confirmingEnteredData: confirmingEnteredData,
                in: modelContext)
            replacementPresentation = nil
            pendingFeelingExerciseIDs.remove(review.sourceSessionExerciseID)
            try reloadWorkoutData(refreshHistory: true)
            selectedExerciseID = replacement.id
        } catch {
            replacementPresentation = nil
            errorMessage = error.localizedDescription
        }
    }

    private func measurementSideBinding(for exercise: SessionExercise) -> Binding<MeasurementSide> {
        Binding {
            WorkoutMeasurementSideEditing.selected(in: logs.filter { $0.sessionExerciseID == exercise.id })
        } set: { side in
            guard flushPendingInput() else { return }
            WorkoutMeasurementSideEditing.apply(side, to: exercise, logs: logs)
            saveQuietly()
        }
    }

    private func addSet(to exercise: SessionExercise) {
        guard flushPendingInput() else { return }
        do {
            try WorkoutService.addSet(to: exercise, in: modelContext)
            try reloadWorkoutData()
            pendingFeelingExerciseIDs.remove(exercise.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func requestReduction(for exercise: SessionExercise) {
        guard flushPendingInput() else { return }
        do {
            guard let candidate = try WorkoutService.reductionCandidate(for: exercise, in: modelContext) else { return }
            if WorkoutService.reductionNeedsConfirmation(candidate) {
                pendingReduction = (exercise, candidate.id)
                showReductionConfirmation = true
            } else {
                reduceSet(exercise, candidateID: candidate.id, confirmed: false)
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private func reduceSet(_ exercise: SessionExercise, candidateID: UUID, confirmed: Bool) {
        guard flushPendingInput() else { return }
        do {
            let wasComplete = isExerciseCompleted(exercise)
            try WorkoutService.reduceSet(from: exercise, candidateID: candidateID, confirmingEnteredData: confirmed, in: modelContext)
            try reloadWorkoutData()
            if !wasComplete && isExerciseCompleted(exercise) {
                pendingFeelingExerciseIDs.insert(exercise.id)
                selectedExerciseID = exercise.id
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private func restoreReducedSet(for exercise: SessionExercise) {
        guard flushPendingInput() else { return }
        do {
            try WorkoutService.restoreReducedSet(for: exercise, in: modelContext)
            try reloadWorkoutData()
            pendingFeelingExerciseIDs.remove(exercise.id)
        } catch { errorMessage = error.localizedDescription }
    }

    private var workoutCompletionFooter: some View {
        finishButton
        .padding(.vertical, 10)
        .background(AppTheme.background)
        .overlay(alignment: .top) {
            Rectangle().fill(AppTheme.line).frame(height: 1)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("active-workout-finish-footer")
    }

    private var finishButton: some View {
        Button {
            guard flushPendingInput() else { return }
            dismissKeyboard()
            showFinishConfirmation = true
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    finishButtonTitle.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    finishButtonProgress.fixedSize(horizontal: true, vertical: false)
                }
                VStack(spacing: 4) {
                    finishButtonTitle
                    finishButtonProgress
                }
            }
        }
        .buttonStyle(WorkoutCompletionButtonStyle())
        .disabled(completedCount == 0)
        .accessibilityLabel("完成本次训练")
        .accessibilityValue("已完成 \(completedCount) 组，共 \(logs.count) 组")
        .accessibilityIdentifier("active-workout-finish")
    }

    private var finishButtonTitle: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .accessibilityHidden(true)
            Text("完成本次训练")
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline.weight(.semibold))
    }

    private var finishButtonProgress: some View {
        Text("\(completedCount) / \(logs.count) 组")
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(AppTheme.ink.opacity(0.72))
            .accessibilityIdentifier("active-workout-finish-progress")
    }

    private struct WorkoutCompletionButtonStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .foregroundStyle(AppTheme.ink)
                .padding(.horizontal, 18)
                .padding(.vertical, 15)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.78 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 15))
        }
    }

    private func notesCard(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("训练备注", systemImage: "note.text")
                .font(.headline)
            BufferedWorkoutTextEditor(placeholder: "记录状态、疼痛、器械调整等", text: Binding(
                get: { session.notes },
                set: {
                    session.notes = $0
                    saveQuietly(isInputCommit: true)
                }
            ), accessibilityIdentifier: "训练备注输入")
            .frame(height: 110)
            .padding(12)
            .background(AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 12))
        }
        .cardSurface()
    }

    private func toggle(_ log: SetLog, exercise: SessionExercise) {
        guard flushPendingInput() else { return }
        if !log.isCompleted, exercise.volumeUnit.recordsNumericLoad, log.isActualWeightBlank {
            errorMessage = "这组计划要求重量留空，请先填写今天实际使用的重量，再勾选完成。"
            return
        }
        let now = Date.now
        let isCompletingExercise = !log.isCompleted && logs
            .filter { $0.sessionExerciseID == log.sessionExerciseID }
            .allSatisfy { $0.id == log.id || $0.isCompleted }
        log.isCompleted.toggle()
        log.completedAt = log.isCompleted ? now : nil

        if isCompletingExercise {
            pendingFeelingExerciseIDs.insert(log.sessionExerciseID)
            selectedExerciseID = log.sessionExerciseID
        } else if !log.isCompleted {
            pendingFeelingExerciseIDs.remove(log.sessionExerciseID)
            selectedExerciseID = log.sessionExerciseID
        }

        let exerciseLogs = logs.filter { $0.sessionExerciseID == exercise.id }
        let following = sessionExercises
            .filter { $0.sessionID == sessionID && $0.order > exercise.order }
            .min { $0.order < $1.order }
        WorkoutExerciseTracking.updateAfterSetChange(
            exercise: exercise,
            logs: exerciseLogs,
            followingExercise: following,
            at: now
        )
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        saveQuietly()
    }

    private func startSet(_ log: SetLog, session: WorkoutSession) {
        guard session.restMode == .freestyle, !log.isCompleted, log.startedAt == nil else { return }
        NotificationService.cancelRestEnd(sessionID: session.id)
        _ = WorkoutRestTracking.startSet(log, session: session, logs: logs)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        saveQuietly()
    }

    private func adjustRest(_ session: WorkoutSession, by seconds: Int) {
        let now = Date.now
        let currentEndDate = max(session.restEndDate ?? now, now)
        let adjustedEndDate = currentEndDate.addingTimeInterval(TimeInterval(seconds))

        guard adjustedEndDate > now else {
            finishRest(session, at: now)
            return
        }

        session.restEndDate = adjustedEndDate
        saveQuietly()
        NotificationService.scheduleRestEnd(sessionID: session.id, at: adjustedEndDate)
    }

    private func endRest(_ session: WorkoutSession) {
        finishRest(session)
    }

    private func finishRest(_ session: WorkoutSession, at date: Date = .now) {
        _ = WorkoutRestTracking.finish(session: session, logs: logs, at: date)
        NotificationService.cancelRestEnd(sessionID: session.id)
        saveQuietly()
    }

    private func abandonRest(_ session: WorkoutSession, save: Bool = true) {
        WorkoutRestTracking.abandon(session: session, logs: logs)
        NotificationService.cancelRestEnd(sessionID: session.id)
        if save { saveQuietly() }
    }

    private func finishExpiredCountdownIfNeeded(_ session: WorkoutSession) {
        guard session.restMode == .countdown,
              let endDate = session.restEndDate,
              endDate <= .now else { return }
        presentRestEndedAlert(session)
    }

    private func presentRestEndedAlert(_ session: WorkoutSession) {
        guard let endDate = session.restEndDate,
              restPromptedForEndDate != endDate else { return }
        restPromptedForEndDate = endDate
        showRestEndedAlert = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func recoverRestState(_ session: WorkoutSession) {
        let repaired = WorkoutRestTracking.reconcile(session: session, logs: logs)
        finishExpiredCountdownIfNeeded(session)
        if repaired { saveQuietly() }
    }

    private func finishWorkout() {
        guard completionSummary == nil, let session, flushPendingInput() else { return }
        do {
            try WorkoutService.finish(session: session, schedules: schedules, in: modelContext)
            NotificationService.cancelRestEnd(sessionID: session.id)
            if UserDefaults.standard.bool(forKey: HealthKitService.enabledKey),
               let completedAt = session.completedAt {
                let startedAt = session.startedAt
                Task {
                    try? await HealthKitService.shared.saveWorkout(start: startedAt, end: completedAt)
                }
            }
            let summary = WorkoutCompletionFeedback.shared.receiveSavedCompletion(
                session: session, logs: logs, allDaySchedulesCompleted: allTodaySchedulesCompleted(for: session)
            )
            if let summary { setCompletionPresentation(summary) }
            else { dismiss() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func setCompletionPresentation(_ summary: WorkoutCompletionSummary?) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { completionSummary = summary }
    }

    private func discardWorkout() {
        guard let session else { return }
        guard flushPendingInput() else { return }
        do {
            try WorkoutService.discard(session: session, schedules: schedules, in: modelContext)
            NotificationService.cancelRestEnd(sessionID: session.id)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult private func saveQuietly(isInputCommit: Bool = false) -> Bool {
        saveIssues.save(sessionID: sessionID, in: modelContext, isInputCommit: isInputCommit)
    }

    private func flushPendingInput() -> Bool {
        WorkoutInputDraft.flushAll()
        return saveQuietly()
    }

    private func prepareWorkoutView() {
        UIApplication.shared.isIdleTimerDisabled = true
        WorkoutInputProfiler.shared.start()
        do {
            // This outer lifecycle also runs when returning from the menu editor.
            // It must not be attached only to the initially absent session branch.
            guard flushPendingInput() else { return }
            try WorkoutService.backfillInitialBlankActuals(sessionID: sessionID, in: modelContext)
            try reloadWorkoutData(refreshHistory: true)
            guard let session, session.status == .inProgress else { return }
            // Returning from sorting must not retroactively start the newly first
            // exercise at the session's original start time.
            if orderedExercises.allSatisfy({ $0.exerciseStartedAt == nil && $0.exerciseCompletedAt == nil }) {
                WorkoutExerciseTracking.startFirstExercise(in: orderedExercises, at: session.startedAt)
            }
            saveQuietly()
        } catch { errorMessage = "本次训练读取失败：\(error.localizedDescription)" }
    }

    private func reloadWorkoutData(refreshHistory: Bool = false) throws {
        try workoutData.reload(in: modelContext)
        if refreshHistory { refreshHistoryReferences() }
        if let selectedExerciseID, orderedExercises.contains(where: { $0.id == selectedExerciseID }) { return }
        let parts = storedExpandedExercise.split(separator: ":")
        let restored = parts.count == 2 && parts[0] == sessionID.uuidString
            ? UUID(uuidString: String(parts[1])) : nil
        selectedExerciseID = orderedExercises.contains { $0.id == restored }
            ? restored : MuscleCoverageService.initialExpandedID(orderedExercises, logs: logs)
    }

    @ViewBuilder
    private func previousWorkoutSummary(for exercise: SessionExercise, history: WorkoutHistoryReference?) -> some View {
        ExerciseDetailCard("上次完成") {
            if let history {
                let first = history.sets.first
                let commonBasis = history.sets.allSatisfy {
                    $0.weightSide == first?.weightSide && $0.repsSide == first?.repsSide
                }
                let reference = WorkoutHistoryResolver.display(history, unit: exercise.volumeUnit,
                    includeMeasurementBasis: !commonBasis)
                HStack(alignment: .firstTextBaseline) {
                    Text(reference.date.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityIdentifier("上次实际日期-\(exercise.exerciseName)")
                    Spacer(minLength: 8)
                    Text("\(history.sets.count) 组")
                        .accessibilityIdentifier("上次实际组数-\(exercise.exerciseName)")
                }.font(.caption).foregroundStyle(AppTheme.secondaryText)
                if let first {
                    ExerciseDetailValueHeader(fields: ExerciseDetailValue.fields(unit: exercise.volumeUnit,
                        weight: first.weight, reps: first.reps, weightIsBlank: first.weightIsBlank,
                        recordsMachineAssistance: exercise.recordsMachineAssistance))
                }
                VStack(spacing: 0) {
                    ForEach(Array(history.sets.enumerated()), id: \.element.id) { index, set in
                        let fields = ExerciseDetailValue.fields(unit: exercise.volumeUnit, weight: set.weight,
                            reps: set.reps, weightIsBlank: set.weightIsBlank,
                            recordsMachineAssistance: exercise.recordsMachineAssistance)
                        ExerciseDetailValueRow(number: index + 1, fields: fields,
                            spokenValue: exercise.recordsMachineAssistance
                                ? ExerciseDetailValue.spokenValue(fields) : reference.rows[index],
                            basis: !commonBasis && exercise.volumeUnit.usesMeasurementSide
                                ? "重量\(set.weightSide.title) · 次数\(set.repsSide.title)" : nil)
                            .accessibilityIdentifier("详情历史组-\(exercise.exerciseName)-\(index + 1)")
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("上次实际逐组-\(exercise.exerciseName)")
                if commonBasis, exercise.volumeUnit.usesMeasurementSide, let first {
                    Text("重量\(first.weightSide.title) · 次数\(first.repsSide.title)")
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                        .accessibilityIdentifier("历史记录口径-\(exercise.exerciseName)")
                }
                if !history.equipmentVerified {
                    Label(history.equipmentMatch == .different ? "历史器械与本次不同" : "器械信息未填写", systemImage: "info.circle")
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                        .accessibilityIdentifier("历史器械提示-\(exercise.exerciseName)")
                }
                if let sourceNote = historicalDefaultSourceNote(for: exercise, displayed: history) {
                    Text(sourceNote).font(.caption).foregroundStyle(AppTheme.secondaryText)
                        .accessibilityIdentifier("历史默认来源-\(exercise.exerciseName)")
                }
            } else {
                Label("暂无上次完成记录", systemImage: "clock")
                    .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                    .accessibilityIdentifier("上次实际为空-\(exercise.exerciseName)")
            }
        }
        .accessibilityIdentifier("上次实际-\(exercise.exerciseName)")
    }

    private func historicalDefaultSourceNote(for exercise: SessionExercise, displayed: WorkoutHistoryReference) -> String? {
        let displayedIDs = Set(displayed.sets.map(\.id))
        let sourceIDs = Set(logs.filter { $0.sessionExerciseID == exercise.id && $0.actualEntrySource == .history }
            .compactMap(\.sourceHistorySetID)).subtracting(displayedIDs)
        guard !sourceIDs.isEmpty else { return nil }
        let dates = Set(sourceIDs.compactMap { historyDatesBySetID[$0] }).sorted()
        guard !dates.isEmpty else { return "本次默认来自其他历史记录，来源日期未知" }
        return "本次默认来自\(dates.map { $0.formatted(date: .abbreviated, time: .omitted) }.joined(separator: "、"))的兼容记录"
    }

    private func refreshHistoryReferences() {
        do {
            let identity = try ExerciseIdentityIndex(modelContext.fetch(FetchDescriptor<Exercise>()))
            let exerciseIDs = Array(Set(orderedExercises.flatMap { identity.family(for: $0.exerciseID) }))
            guard !exerciseIDs.isEmpty else { historyReferences = [:]; historyDatesBySetID = [:]; return }
            let currentID = sessionID
            let snapshots = try modelContext.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate {
                exerciseIDs.contains($0.exerciseID) && $0.sessionID != currentID
            }))
            let sessionIDs = snapshots.map(\.sessionID)
            let completedStatus = WorkoutSessionStatus.completed.rawValue
            let historySessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate {
                sessionIDs.contains($0.id) && $0.statusRaw == completedStatus
            }))
            let snapshotIDs = snapshots.map(\.id)
            let historicalLogs = try modelContext.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
                snapshotIDs.contains($0.sessionExerciseID) && $0.isCompleted && !$0.isWarmup
            }))
            let scheduleIDs = historySessions.compactMap(\.scheduledWorkoutID)
            let historySchedules = try modelContext.fetch(FetchDescriptor<ScheduledWorkout>(predicate: #Predicate {
                scheduleIDs.contains($0.id)
            }))
            let referenceSessions = historySessions + [session].compactMap { $0 }
            let referenceSchedules = historySchedules + schedules
            let sessionDates = Dictionary(uniqueKeysWithValues: historySessions.map { ($0.id, $0.startedAt) })
            let sourceDates = Dictionary(uniqueKeysWithValues: historicalLogs.compactMap { log -> (UUID, Date)? in
                sessionDates[log.sessionID].map { (log.id, $0) }
            })
            var result: [UUID: WorkoutHistoryReference] = [:]
            for exercise in orderedExercises {
                let equipment = WorkoutHistoryResolver.equipment(for: exercise, sessions: referenceSessions, schedules: referenceSchedules) ?? ""
                if let reference = WorkoutHistoryResolver.latest(
                    exerciseID: exercise.exerciseID, unit: exercise.volumeUnit, equipment: equipment,
                    before: session?.startedAt ?? .now, purpose: .display, excludingSessionID: sessionID,
                    sessions: historySessions, snapshots: snapshots, logs: historicalLogs, schedules: historySchedules,
                    identityIDs: identity.family(for: exercise.exerciseID)
                ) { result[exercise.id] = reference }
            }
            historyReferences = result
            historyDatesBySetID = sourceDates
        } catch { errorMessage = "上次记录读取失败：\(error.localizedDescription)" }
    }

    private func allTodaySchedulesCompleted(for session: WorkoutSession) -> Bool? {
        guard let schedule = schedules.first(where: { $0.id == session.scheduledWorkoutID }),
              TrainingScheduleDate.localDay(schedule) == TrainingLocalDate.key(.now) else { return nil }
        let day = TrainingScheduleDate.localDay(schedule)
        do {
            // Read day membership once after completion, never while typing or rendering.
            let daySchedules = try modelContext.fetch(FetchDescriptor<ScheduledWorkout>()).filter { TrainingScheduleDate.localDay($0) == day }
            let dayScheduleIDs = daySchedules.map(\.id)
            let completedStatus = WorkoutSessionStatus.completed.rawValue
            let completed = try modelContext.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate {
                $0.statusRaw == completedStatus
            })).filter { $0.scheduledWorkoutID.map(dayScheduleIDs.contains) ?? false }
            let progress = try TrainingWorkingSetProgressLoader.load(schedules: daySchedules, sessions: completed, in: modelContext)
            return TrainingDayFeedback(schedules: daySchedules, sessions: completed, progress: progress).tone == .green
        } catch { return nil }
    }

    private func dismissKeyboard() {
        KeyboardDismissal.dismiss()
    }
}

private enum WorkoutExerciseReplacementPresentation: Identifiable {
    case confirming(WorkoutExerciseReplacementReview)
    case choosing(WorkoutExerciseReplacementReview, confirmingEnteredData: Bool)

    var id: UUID {
        switch self {
        case let .confirming(review), let .choosing(review, _): return review.sourceSessionExerciseID
        }
    }
}

/// Keep the same unfinished input and selection across the ordering sheet.
/// A weak view reference does not keep removed/completed input controls alive.
@MainActor
private final class WorkoutOrderInputFocus {
    private weak var field: UITextField?
    private let identifier: String
    private let selection: Range<Int>?

    private init(_ field: UITextField, identifier: String) {
        self.field = field
        self.identifier = identifier
        if let range = field.selectedTextRange {
            selection = field.offset(from: field.beginningOfDocument, to: range.start)..<field.offset(from: field.beginningOfDocument, to: range.end)
        } else { selection = nil }
    }

    static func capture() -> WorkoutOrderInputFocus? {
        guard let field = fields().first(where: \.isFirstResponder),
              let id = field.accessibilityIdentifier, id.hasPrefix("actual-") else { return nil }
        return WorkoutOrderInputFocus(field, identifier: id)
    }

    func restore() {
        let candidate = field?.window != nil ? field : Self.fields().first { $0.accessibilityIdentifier == identifier }
        guard let candidate, candidate.isEnabled, candidate.window != nil,
              candidate.accessibilityIdentifier == identifier else { return }
        candidate.becomeFirstResponder()
        if let selection {
            // Numeric fields select all on the next main-queue turn when
            // editing begins. Restore afterwards so resuming does not replace
            // the entire value with the next typed digit.
            DispatchQueue.main.async { [weak candidate] in
                guard let candidate, candidate.isFirstResponder else { return }
                let length = (candidate.text ?? "").utf16.count
                if let start = candidate.position(from: candidate.beginningOfDocument, offset: min(selection.lowerBound, length)),
                   let end = candidate.position(from: candidate.beginningOfDocument, offset: min(selection.upperBound, length)) {
                    candidate.selectedTextRange = candidate.textRange(from: start, to: end)
                }
            }
        }
    }

    private static func fields() -> [UITextField] {
        func collect(_ view: UIView) -> [UITextField] {
            (view as? UITextField).map { [$0] } ?? view.subviews.flatMap(collect)
        }
        return UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }.flatMap(\.windows).flatMap(collect)
    }
}

private struct LegacyWorkoutExercisePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    let excludedExerciseIDs: Set<UUID>
    let onSelect: (Exercise) -> Void

    @State private var searchText = ""

    private var availableExercises: [Exercise] {
        exercises.filter {
            !$0.isArchived
                && !excludedExerciseIDs.contains($0.id)
                && (searchText.isEmpty || ExerciseDisplayNames.resolve(id: $0.id, rawName: $0.name).searchTerms
                    .contains(where: { $0.localizedCaseInsensitiveContains(searchText) }))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if availableExercises.isEmpty {
                    ContentUnavailableView(
                        "没有可添加的动作",
                        systemImage: "dumbbell",
                        description: Text("可先在动作库新增动作，或尝试其他搜索词。")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(availableExercises) { exercise in
                        Button {
                            onSelect(exercise)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(AppTheme.ink)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(exercise.displayName)
                                        .foregroundStyle(.primary)
                                    Text("\(exercise.muscleGroup) · \(exercise.equipment) · 默认休息 \(exercise.defaultRestSeconds) 秒")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .sprintPage()
            .searchable(text: $searchText, prompt: "搜索动作")
            .navigationTitle("添加临时动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}

private enum WorkoutExerciseList: String, Identifiable {
    case adjustment
    case order

    var id: String { rawValue }
}

private enum WorkoutExerciseListError: LocalizedError {
    case inputSaveFailed
    var errorDescription: String? { "训练输入尚未保存，请先解决保存提示后重试。" }
}

private struct WorkoutExerciseAdjustmentSheet: View {
    private struct Removal {
        let id: UUID
        let name: String
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var exercises: [SessionExercise]
    @Query private var logs: [SetLog]
    @State private var showsPicker = false
    @State private var removal: Removal?
    @State private var errorMessage: String?
    let sessionID: UUID
    let plannedDate: Date
    let onReorder: ([UUID]) throws -> Void
    let onAdd: (Exercise, ExerciseSetupDraft?) throws -> Void
    let onRemove: (SessionExercise) throws -> Void

    init(
        sessionID: UUID,
        plannedDate: Date,
        onReorder: @escaping ([UUID]) throws -> Void,
        onAdd: @escaping (Exercise, ExerciseSetupDraft?) throws -> Void,
        onRemove: @escaping (SessionExercise) throws -> Void
    ) {
        self.sessionID = sessionID
        self.plannedDate = plannedDate
        self.onReorder = onReorder
        self.onAdd = onAdd
        self.onRemove = onRemove
        _exercises = Query(filter: #Predicate<SessionExercise> { $0.sessionID == sessionID })
        _logs = Query(filter: #Predicate<SetLog> { $0.sessionID == sessionID })
    }

    var body: some View {
        let ordered = MuscleCoverageService.stableOrder(exercises, sessionID: sessionID)
        let byExercise = Dictionary(grouping: logs, by: \.sessionExerciseID)
        NavigationStack {
            List {
                Button {
                    showsPicker = true
                } label: {
                    Label("添加动作", systemImage: "plus")
                }
                .buttonStyle(SprintPrimaryButtonStyle())
                .accessibilityIdentifier("active-adjust-add")
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                NavigationLink {
                    WorkoutExerciseOrderView(sessionID: sessionID, plannedDate: plannedDate, onReorder: onReorder)
                } label: {
                    Label("调整顺序", systemImage: "arrow.up.arrow.down")
                        .frame(minHeight: 44)
                }
                .disabled(ordered.count < 2)
                .accessibilityIdentifier("active-adjust-order")
                .listRowBackground(Color.clear)

                ForEach(ordered) { exercise in
                    exerciseRow(exercise, logs: byExercise[exercise.id] ?? [])
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .sprintPage()
            .navigationTitle("调整动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .accessibilityIdentifier("active-adjust-done")
                }
            }
            .sheet(isPresented: $showsPicker) {
                ExercisePickerSheet(
                    title: "添加临时动作",
                    excludedExerciseIDs: Set(exercises.map(\.exerciseID)),
                    onConfiguredSelect: add
                ) { exercise in
                    add(exercise, draft: nil)
                }
                .sprintPage()
                .tint(AppTheme.ink)
            }
            .alert("移除动作？", isPresented: Binding(
                get: { removal != nil },
                set: { if !$0 { removal = nil } }
            ), presenting: removal) { selection in
                Button("确认移除", role: .destructive) {
                    do {
                        guard let exercise = exercises.first(where: { $0.id == selection.id }) else {
                            throw WorkoutServiceError.invalidExerciseRemoval
                        }
                        try onRemove(exercise)
                    } catch { errorMessage = error.localizedDescription }
                }
                Button("取消", role: .cancel) {}
            } message: { selection in
                Text("将从本次训练移除「\(selection.name)」。该动作的未完成组及已填写的内容也会移除。")
            }
            .alert("动作未调整", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func exerciseRow(_ exercise: SessionExercise, logs: [SetLog]) -> some View {
        let visible = logs.filter { $0.reductionOrder == nil }
        let recorded = visible.filter(\.isCompleted).count
        let blocker = WorkoutService.removalBlocker(for: exercise, logs: logs, exerciseCount: exercises.count)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.displayName)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(visible.count) 组 · 已记录 \(recorded) 组")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let blocker {
                Label(protectionLabel(blocker), systemImage: "lock")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityIdentifier("active-adjust-protected-\(exercise.exerciseName)")
            } else {
                Button(role: .destructive) {
                    removal = Removal(id: exercise.id, name: exercise.displayName)
                } label: {
                    Label("移除", systemImage: "minus.circle")
                        .font(.subheadline)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.red)
                .accessibilityLabel("移除\(exercise.displayName)")
                .accessibilityIdentifier("active-adjust-remove-\(exercise.exerciseName)")
            }
        }
        .padding(.vertical, 4)
    }

    private func protectionLabel(_ blocker: WorkoutServiceError) -> String {
        switch blocker {
        case .reducedExercisePlanLocked: return "已减组"
        case .cannotRemoveLastExercise: return "至少保留一个动作"
        default: return "已有训练记录"
        }
    }

    private func add(_ exercise: Exercise, draft: ExerciseSetupDraft?) {
        do { try onAdd(exercise, draft) }
        catch { errorMessage = error.localizedDescription }
    }
}

private struct WorkoutExerciseOrderView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var exercises: [SessionExercise]
    @State private var errorMessage: String?
    @State private var showsDailyMenu = false
    let sessionID: UUID
    let plannedDate: Date
    let onReorder: ([UUID]) throws -> Void

    init(sessionID: UUID, plannedDate: Date, onReorder: @escaping ([UUID]) throws -> Void) {
        self.sessionID = sessionID
        self.plannedDate = plannedDate
        self.onReorder = onReorder
        _exercises = Query(filter: #Predicate<SessionExercise> { $0.sessionID == sessionID },
                           sort: [SortDescriptor(\SessionExercise.order), SortDescriptor(\SessionExercise.id)])
    }

    private var orderedExercises: [SessionExercise] {
        MuscleCoverageService.stableOrder(exercises, sessionID: sessionID)
    }

    var body: some View {
        List {
            Section {
                ForEach(Array(orderedExercises.enumerated()), id: \.element.id) { index, exercise in
                    TrainingExerciseOrderRow(rank: index + 1, rawName: exercise.exerciseName,
                        title: exercise.displayName, controls: .move(
                            up: index > 0 ? { move(exercise.id, by: -1) } : nil,
                            down: index + 1 < orderedExercises.count ? { move(exercise.id, by: 1) } : nil))
                }
                .onMove { source, destination in
                    var ids = orderedExercises.map(\.id)
                    ids.move(fromOffsets: source, toOffset: destination)
                    save(ids)
                }
            } header: {
                Text("本次动作顺序")
            } footer: {
                Text("拖动右侧手柄或点按箭头，调整后立即保存。")
            }
            Section {
                Button {
                    showsDailyMenu = true
                } label: {
                    Label("调整今日菜单", systemImage: "slider.horizontal.3")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("排序页-调整今日菜单")
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .sprintPage()
        .navigationTitle("动作顺序")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showsDailyMenu) {
            DailyWorkoutBuilderView(initialDate: plannedDate)
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("完成") { dismiss() }.accessibilityIdentifier("完成动作排序")
            }
        }
        .alert("顺序未保存", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "请重试。")
        }
        .accessibilityIdentifier("本次动作排序")
    }

    private func move(_ id: UUID, by offset: Int) {
        var ids = orderedExercises.map(\.id)
        guard let index = ids.firstIndex(of: id), ids.indices.contains(index + offset) else { return }
        ids.swapAt(index, index + offset)
        save(ids)
    }

    private func save(_ ids: [UUID]) {
        do { try onReorder(ids) }
        catch { errorMessage = error.localizedDescription }
    }
}

private struct BandResistanceTextField: UIViewRepresentable {
    @Binding var value: String
    let identifier: String

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.text = value
        field.placeholder = "选填"
        field.accessibilityIdentifier = identifier
        field.accessibilityLabel = "弹力带阻力"
        field.font = .preferredFont(forTextStyle: .subheadline)
        field.adjustsFontForContentSizeCategory = true
        field.textAlignment = .center
        field.returnKeyType = .done
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        context.coordinator.field = field
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        if !field.isFirstResponder, field.text != value { field.text = value }
    }

    static func dismantleUIView(_ field: UITextField, coordinator: Coordinator) {
        coordinator.flush()
        NotificationCenter.default.removeObserver(coordinator)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: BandResistanceTextField
        weak var field: UITextField?
        lazy var draft = WorkoutInputDraft { [weak self] text in self?.parent.value = text }

        init(parent: BandResistanceTextField) {
            self.parent = parent
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(flush),
                name: WorkoutInputDraft.flushNotification, object: nil)
        }

        @objc func textChanged(_ field: UITextField) {
            draft.edit(field.text ?? "", isComposing: field.markedTextRange != nil)
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            return true
        }

        func textFieldDidEndEditing(_ textField: UITextField) { flush() }

        @objc func flush() {
            if let field, field.markedTextRange != nil {
                field.unmarkText()
                draft.edit(field.text ?? "", isComposing: false)
            }
            draft.flush()
        }
    }
}

private struct SetLogRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var log: SetLog
    @State private var showRIRPicker = false
    let exerciseName: String
    let volumeUnit: ExerciseVolumeUnit
    let recordsMachineAssistance: Bool
    let recordsBandResistance: Bool
    let beforeOpenRIR: () -> Bool
    let onEdit: () -> Void
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if log.isCompleted {
                completedRow
            } else {
                editableRow
            }
            if log.isPRTest == true {
                HStack {
                    Text("PR 测试 · 余力").font(.caption).foregroundStyle(AppTheme.secondaryText)
                    Spacer()
                    rirButton
                }
            }
        }
        .padding(.vertical, log.isCompleted ? 4 : 0)
        .overlay(alignment: .bottom) {
            if log.isCompleted {
                Rectangle().fill(AppTheme.line).frame(height: 0.5)
            }
        }
        .sheet(isPresented: $showRIRPicker) { rirSheet }
    }

    private var rirSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("第 \(log.setNumber) 组 · \(ExerciseDisplayNames.resolve(id: log.exerciseID, rawName: exerciseName).title)")
                        .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                    Text("动作标准不变，你估计还能再完成几次？0 表示已无余力，5 表示大约还能做 5 次。不确定时可以不记录。")
                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    if dynamicTypeSize.isAccessibilitySize {
                        rirGrid
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) {
                                ForEach(0...5, id: \.self) { value in rirChoice(value).frame(width: 44) }
                            }
                            rirGrid
                        }.frame(maxWidth: .infinity)
                    }
                    Button { selectRIR(nil) } label: {
                        Text("不记录 RIR").frame(maxWidth: .infinity, minHeight: 48)
                    }.buttonStyle(WorkoutSetCountButtonStyle(isPrimary: false))
                }.padding(20)
            }
            .background(AppTheme.background)
            .navigationTitle("记录余力")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { showRIRPicker = false } } }
        }
        .tint(AppTheme.ink)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("workout-rir-sheet")
    }

    private var rirGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(0...5, id: \.self) { value in rirChoice(value) }
        }
    }

    private func rirChoice(_ value: Int) -> some View {
        Button { selectRIR(value) } label: {
            Text("\(value)").font(.title2.bold().monospacedDigit())
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(log.rir == value ? AppTheme.background : AppTheme.ink)
                .background(log.rir == value ? AppTheme.ink : AppTheme.surface,
                    in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).accessibilityLabel(rirOptionTitle(value))
            .accessibilityAddTraits(log.rir == value ? .isSelected : [])
    }

    private var completedRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            if dynamicTypeSize.isAccessibilitySize {
                HStack {
                    Text("第 \(log.setNumber) 组已完成").font(.subheadline.bold())
                    Spacer()
                    completedButton
                }
                Text(completedSummary).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            } else {
                TrainingSetGridRow(number: log.setNumber) {
                    if recordsBandResistance {
                        Text(log.actualBandResistance ?? "—")
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                    } else if recordsMachineAssistance {
                        Text(MachineAssistance.recordedWeight(log.actualWeight).map(TrainingFormatters.weight) ?? "—")
                            .frame(maxWidth: .infinity)
                    } else if volumeUnit.recordsNumericLoad {
                        Text(TrainingFormatters.weight(log.actualWeight)).frame(maxWidth: .infinity)
                    }
                    Text("\(log.actualReps)").frame(maxWidth: .infinity)
                } trailing: {
                    completedButton
                }.font(.subheadline.monospacedDigit())
            }
        }
    }

    private var completedButton: some View {
        Button(action: onToggle) {
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                .foregroundStyle(AppTheme.ink)
                .frame(width: 24, height: 24)
                .background(AppTheme.accent, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("第 \(log.setNumber) 组已完成，\(completedSummary)，点按撤销完成")
            .accessibilityIdentifier("第 \(log.setNumber) 组已完成")
            .accessibilityValue("已完成")
    }

    private var editableRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                HStack {
                    Text("第 \(log.setNumber) 组").font(.subheadline.bold())
                    Spacer()
                    completionButton
                }
                HStack {
                    if recordsBandResistance {
                        Text("阻力").frame(maxWidth: .infinity)
                    } else if recordsMachineAssistance {
                        Text("辅助重量 kg").frame(maxWidth: .infinity)
                    } else if volumeUnit.recordsNumericLoad {
                        Text("\(volumeUnit.inputTitle) \(volumeUnit.symbol)").frame(maxWidth: .infinity)
                    }
                    Text(repetitionInputTitle)
                        .frame(maxWidth: .infinity)
                }.font(.caption).foregroundStyle(AppTheme.secondaryText)
                amountInputs
            } else {
                TrainingSetGridRow(number: log.setNumber) {
                    amountFields
                } trailing: {
                    completionButton
                }
            }
        }
    }

    private var repetitionInputTitle: String {
        if recordsMachineAssistance { return "次数" }
        return volumeUnit.recordsSingleAmount ? volumeUnit.inputTitle : volumeUnit.repetitionTitle
    }

    private var amountInputs: some View {
        HStack(spacing: 8) { amountFields }
    }

    @ViewBuilder private var amountFields: some View {
        if recordsBandResistance {
            bandResistanceInput
        } else if recordsMachineAssistance || volumeUnit.recordsNumericLoad {
            StableNumericTextField(recordsMachineAssistance ? "辅助重量" : volumeUnit.inputTitle,
                value: $log.actualWeight, maximumFractionDigits: 3,
                accessibilityIdentifier: "actual-\(recordsMachineAssistance ? "assistance" : "weight")-\(exerciseName)-\(log.setNumber)",
                commitDelay: 0.3,
                showsEmptyValue: recordsMachineAssistance
                    ? MachineAssistance.recordedWeight(log.actualWeight) == nil : log.isActualWeightBlank,
                onCommit: {
                    log.actualWeightIsBlank = recordsMachineAssistance && log.actualWeight == 0
                    log.markActualEntryEdited()
                    onEdit()
                })
                .trainingSetValueSurface(.input)
        }
        StableNumericTextField(repetitionInputTitle,
            value: $log.actualReps, accessibilityIdentifier: "actual-reps-\(exerciseName)-\(log.setNumber)",
            commitDelay: 0.3, onCommit: { log.markActualEntryEdited(); onEdit() })
            .trainingSetValueSurface(.input)
    }

    private var bandResistanceInput: some View {
        let value = Binding(
            get: { log.actualBandResistance ?? "" },
            set: { text in
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                let resistance = trimmed.isEmpty ? nil : trimmed
                guard log.actualBandResistance != resistance else { return }
                log.actualBandResistance = resistance
                onEdit()
            }
        )
        return BandResistanceTextField(value: value,
            identifier: "actual-band-resistance-\(exerciseName)-\(log.setNumber)")
            .padding(.horizontal, 6).frame(height: 44)
            .frame(maxWidth: .infinity)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private var completionButton: some View {
        Button(action: onToggle) {
            Image(systemName: "circle").font(.title2.weight(.regular)).foregroundStyle(AppTheme.secondaryText)
                .frame(width: 44, height: 44)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("完成第 \(log.setNumber) 组")
            .accessibilityIdentifier("完成第 \(log.setNumber) 组")
            .accessibilityValue("未完成")
    }

    private var rirButton: some View {
        Button {
            guard beforeOpenRIR() else { return }
            showRIRPicker = true
        } label: {
            Text(log.rir.map(String.init) ?? "—")
                .font(.subheadline.weight(log.rir == nil || log.isCompleted ? .regular : .bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: dynamicTypeSize.isAccessibilitySize ? 84 : 48)
                .frame(minHeight: 44)
                .background(log.isCompleted ? Color.clear : AppTheme.surface,
                    in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).foregroundStyle(AppTheme.ink).contentShape(Rectangle())
            .accessibilityLabel(rirAccessibilityLabel)
            .accessibilityValue(log.rir.map(String.init) ?? "—")
            .accessibilityIdentifier("rir-\(exerciseName)-\(log.setNumber)")
    }

    private func selectRIR(_ value: Int?) {
        if log.isPRTest == true, log.rir != value {
            log.rir = value
            log.markActualEntryEdited()
            onEdit()
        }
        showRIRPicker = false
    }

    private var completedSummary: String {
        var parts: [String] = []
        if recordsMachineAssistance {
            parts.append("\(log.actualReps) 次")
            if let weight = MachineAssistance.recordedWeight(log.actualWeight) {
                parts.append("辅助 \(TrainingFormatters.weight(weight)) kg")
            }
        } else if volumeUnit.recordsSingleAmount {
            parts.append("\(log.actualReps) \(volumeUnit.symbol)")
        } else if volumeUnit == .bodyweight {
            parts.append("自重 × \(log.actualReps) 次")
        } else {
            if volumeUnit.usesMeasurementSide {
                parts.append("\(TrainingFormatters.weight(log.actualWeight)) \(volumeUnit.symbol)（\(log.actualWeightSide.title)） × \(log.actualReps)（\(log.actualRepsSide.title)）")
            } else {
                parts.append("\(TrainingFormatters.weight(log.actualWeight)) \(volumeUnit.symbol) × \(log.actualReps)")
            }
        }
        if let resistance = log.actualBandResistance { parts.append("阻力 \(resistance)") }
        if let rir = log.prTestRIR { parts.append("RIR \(rir)") }
        return parts.joined(separator: " · ")
    }

    private func rirOptionTitle(_ value: Int) -> String {
        if value == 0 {
            return "RIR 0 · 已无余力"
        }
        return "RIR \(value) · 还能做 \(value) 次"
    }

    private var rirAccessibilityLabel: String {
        guard let rir = log.rir else {
            return "第 \(log.setNumber) 组 RIR，未记录"
        }
        if rir == 0 {
            return "第 \(log.setNumber) 组 RIR 0，已无余力"
        }
        return "第 \(log.setNumber) 组 RIR \(rir)，还能做 \(rir) 次"
    }
}

private struct WorkoutSetCountButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    let isPrimary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isPrimary ? AppTheme.background : AppTheme.ink)
            .background(isPrimary ? AppTheme.ink : AppTheme.background,
                in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(AppTheme.ink.opacity(isPrimary ? 0 : 0.18), lineWidth: 1) }
            .opacity(isEnabled ? (configuration.isPressed ? 0.68 : 1) : 0.35)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}
