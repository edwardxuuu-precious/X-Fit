import SwiftData
import SwiftUI

/// A civil day's plans and actuals share one surface; reading never changes their state.
struct TrainingDateMenuView: View {
    @State private var localDay: String
    init(localDay: String) { _localDay = State(initialValue: localDay) }
    @Environment(\.modelContext) private var context
    @Environment(\.locale) private var locale
    @Query(sort: \ScheduledWorkout.createdAt) private var schedules: [ScheduledWorkout]
    @Query private var sessions: [WorkoutSession]
    @Query(sort: \JumpRopeEntry.date, order: .reverse) private var rope: [JumpRopeEntry]
    @Query private var links: [ProgramWorkoutLink]
    @Query private var revisions: [TrainingProgramRevision]
    @Query private var exercises: [Exercise]
    @State private var addingRope = false
    @State private var addingCardio = false
    @State private var editingRope: ScheduledWorkout?
    @State private var recordingRope: ScheduledWorkout?
    @State private var recordingRopeEarly = false
    @State private var recordingCardio: ScheduledWorkout?
    @State private var recordingCardioEarly = false
    @State private var earlyStartRequest: EarlyExecutionStartRequest?
    @State private var activeID: UUID?
    @State private var showActive = false
    @State private var starting = false
    @State private var error: String?
    @State private var progress: [UUID: TrainingWorkSetProgress] = [:]
    @State private var managing: ScheduledWorkout?
    @State private var canManageSelected = false
    @State private var rescheduling: ScheduledWorkout?
    @State private var skipping: ScheduledWorkout?
    @State private var restoring: ScheduledWorkout?
    @State private var editingSchedule: ScheduledWorkout?
    @State private var viewingSchedule: ScheduledWorkout?
    @State private var skipReason = ""
    @State private var managementUndo: ScheduleManagementUndo?
    @State private var managementMessage: String?
    @State private var lastManagedID: UUID?
    @State private var expandedRopeScheduleIDs: Set<UUID> = []

    private var date: Date? { TrainingLocalDate.date(localDay) }

    var body: some View {
        let retired = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
        let currentDaySchedules = schedules.filter { !retired.contains($0.id) && TrainingScheduleDate.localDay($0) == localDay }
        let currentDayRope = rope.filter { TrainingJumpRopeDate.localDay($0, schedules: schedules) == localDay }
        let currentSummary = TrainingDaySummary(localDay: localDay, schedules: schedules, sessions: sessions,
            progress: progress, jumpRopeEntries: rope, excludedScheduleIDs: retired)
        let currentDayScheduleIDs = Set(currentDaySchedules.map(\.id))
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    if let date {
                        DatePicker("训练日期", selection: Binding(get: {
                            TrainingLocalDate.date(localDay) ?? date
                        }, set: { localDay = TrainingLocalDate.key($0) }), displayedComponents: .date)
                            .labelsHidden().font(.headline)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(minHeight: 44)
                            .accessibilityLabel("训练日期，" + currentSummary.accessibilityLabel)
                            .accessibilityIdentifier("日期菜单-选择日期")
                    } else { Text(localDay).font(.title2.bold()) }
                    Spacer(minLength: 0)
                }.accessibilityElement(children: .contain).accessibilityIdentifier("日期菜单-" + localDay)

                let visible = currentDaySchedules.filter { $0.status != .skipped }
                if visible.isEmpty && !currentSummary.hasActualRecords && currentSummary.activeSessions.isEmpty {
                    ContentUnavailableView("这天还没有训练项目", systemImage: "calendar",
                        description: Text("从右上角添加当天要练的项目。"))
                }
                ForEach(visible) { schedule in
                    scheduleCard(schedule, summary: currentSummary, dayRope: currentDayRope)
                }

                let independent = (currentSummary.activeSessions + currentSummary.recordedSessions).filter { session in
                    guard let scheduleID = session.scheduledWorkoutID else { return true }
                    return !currentDayScheduleIDs.contains(scheduleID)
                }
                ForEach(independent) { session in
                    TrainingActualSessionRow(session: session, progress: progress[session.id])
                }
                let unlinkedRope = currentDayRope.filter { entry in
                    guard let scheduleID = entry.scheduledWorkoutID else { return true }
                    return !currentDayScheduleIDs.contains(scheduleID)
                }
                if !unlinkedRope.isEmpty {
                    Text("当天跳绳记录").font(.headline)
                    ForEach(unlinkedRope) { entry in recordRow(entry) }
                }
                let skipped = currentDaySchedules.filter { $0.status == .skipped }
                if !skipped.isEmpty {
                    DisclosureGroup("已跳过的安排（\(skipped.count)）") {
                        VStack(spacing: 16) {
                            ForEach(skipped) { schedule in
                                scheduleCard(schedule, summary: currentSummary, dayRope: currentDayRope)
                            }
                        }
                            .padding(.top, 12)
                    }.font(.subheadline)
                }
            }.padding(20).containerRelativeFrame(.horizontal)
        }
        .sprintPage().buttonStyle(.plain)
        .navigationTitle("训练菜单").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let date {
                    Menu {
                        NavigationLink { DailyWorkoutBuilderView(initialDate: date, intent: .append).legacyTrainingScreen() } label: {
                            Label("力量训练", systemImage: "dumbbell")
                        }
                        Button { addingCardio = true } label: { Label("有氧运动", systemImage: "bicycle") }
                            .accessibilityIdentifier("日期菜单-添加有氧")
                        Button { addingRope = true } label: { Label("跳绳", systemImage: "figure.jumprope") }
                            .accessibilityIdentifier("日期菜单-添加跳绳")
                    } label: {
                        Label("添加训练项目", systemImage: "plus").frame(minWidth: 44, minHeight: 44)
                    }.accessibilityIdentifier("日期菜单-添加项目")
                }
            }
        }
        .sheet(isPresented: $addingRope) { JumpRopeMenuPlanSheet(localDay: localDay) }
        .sheet(isPresented: $addingCardio) {
            if let date { AddCardioWorkoutSheet(date: date) }
        }
        .sheet(item: $editingRope) { JumpRopeMenuPlanSheet(localDay: localDay, editing: $0) }
        .sheet(item: $recordingRope, onDismiss: { recordingRopeEarly = false }) { schedule in
            JumpRopeMenuRecordSheet(schedule: schedule, allowEarlyCompletionToToday: recordingRopeEarly) {
                localDay = TrainingLocalDate.key(.now)
                TrainingDateSelection.shared.refresh(reason: .explicitToday)
                reloadProgress()
            }
        }
        .sheet(item: $recordingCardio, onDismiss: { recordingCardioEarly = false }) { schedule in
            CardioWorkoutRecordSheet(schedule: schedule, allowEarlyCompletionToToday: recordingCardioEarly) {
                localDay = TrainingLocalDate.key(.now)
                TrainingDateSelection.shared.refresh(reason: .explicitToday)
                reloadProgress()
            }
        }
        .sheet(item: $earlyStartRequest) { request in
            EarlyExecutionStartSheet(plan: request.plan) {
                start(request.schedule)
            }
        }
        .sheet(item: $rescheduling) { schedule in
            RescheduleWorkoutView(schedule: schedule, validate: { date in
                try ScheduleService.validateManagedReschedule(schedule, to: date, in: context)
            }, onSave: { date in
                let undo = try ScheduleService.rescheduleManaged(schedule, to: date, in: context)
                reportManagement(undo, message: "已改期至" + date.formatted(.dateTime.month().day().locale(locale)))
            }).tint(AppTheme.ink)
        }
        .confirmationDialog("管理安排", isPresented: Binding(
            get: { managing != nil }, set: { if !$0 { managing = nil } }
        ), titleVisibility: .visible) {
            if let schedule = managing {
                if canManageSelected {
                    Button("调整训练日期") { rescheduling = schedule }
                    if schedule.status == .skipped {
                        Button("恢复这次训练") { restoring = schedule }
                    } else {
                        Button("跳过这次训练", role: .destructive) {
                            skipReason = ""; skipping = schedule
                        }
                    }
                    if schedule.jumpRopePlan != nil {
                        Button("编辑本次训练内容") { editingRope = schedule }
                            .disabled(schedule.status != .planned)
                    } else if !isRope(schedule), CardioWorkoutPresentation.plan(schedule) == nil {
                        Button("编辑本次训练内容") { editingSchedule = schedule }
                            .disabled(schedule.status != .planned)
                    }
                }
                Button("查看训练安排") { viewingSchedule = schedule }
            }
            Button("取消", role: .cancel) {}
        } message: {
            if let schedule = managing {
                Text(schedule.templateName + " · " + TrainingScheduleDate.displayDate(schedule)
                    .formatted(.dateTime.month().day().locale(locale)))
            }
        }
        .alert("跳过这次训练？", isPresented: Binding(
            get: { skipping != nil }, set: { if !$0 { skipping = nil } }
        )) {
            TextField("原因（可选）", text: $skipReason)
            Button("取消", role: .cancel) { skipping = nil; skipReason = "" }
            Button("确认跳过", role: .destructive) { skipSelected() }
        } message: {
            Text("跳过后可随时恢复。")
        }
        .alert("恢复这次训练？", isPresented: Binding(
            get: { restoring != nil }, set: { if !$0 { restoring = nil } }
        )) {
            Button("取消", role: .cancel) { restoring = nil }
            Button("确认恢复") { restoreSelected() }
        } message: {
            if let schedule = restoring {
                Text("恢复为" + TrainingScheduleDate.displayDate(schedule).formatted(.dateTime.month().day().locale(locale)) + "的待练计划。")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let managementMessage {
                VStack(alignment: .leading, spacing: 2) {
                    Text(managementMessage).font(.caption).accessibilityIdentifier("计划管理-结果")
                    HStack(spacing: 14) {
                        if let schedule = schedules.first(where: { $0.id == lastManagedID }),
                           TrainingScheduleDate.localDay(schedule) != localDay {
                            Button { localDay = TrainingScheduleDate.localDay(schedule) } label: {
                                Text("查看计划").frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("计划管理-查看")
                        }
                        if managementUndo != nil {
                            Button { undoManagement() } label: {
                                Text("撤销").frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("计划管理-撤销")
                        }
                        Spacer()
                        Button { self.managementMessage = nil; managementUndo = nil } label: {
                            Text("关闭").frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("计划管理-关闭结果")
                    }.font(.caption.weight(.semibold))
                }.padding(.horizontal, 20).padding(.top, 8)
                    .background(AppTheme.surface).foregroundStyle(AppTheme.ink)
            }
        }
        .navigationDestination(isPresented: $showActive) {
            if let activeID { ActiveWorkoutView(sessionID: activeID).legacyTrainingScreen() }
        }
        .navigationDestination(isPresented: Binding(
            get: { editingSchedule != nil }, set: { if !$0 { editingSchedule = nil } }
        )) {
            if let schedule = editingSchedule {
                DailyWorkoutBuilderView(initialDate: TrainingScheduleDate.displayDate(schedule), initialScheduleID: schedule.id)
                    .legacyTrainingScreen()
            }
        }
        .navigationDestination(isPresented: Binding(
            get: { viewingSchedule != nil }, set: { if !$0 { viewingSchedule = nil } }
        )) {
            if let schedule = viewingSchedule { ScheduleView(initialScheduleID: schedule.id).legacyTrainingScreen() }
        }
        .onAppear { reloadProgress() }
        .onChange(of: localDay) { _, _ in reloadProgress() }
        .onChange(of: showActive) { _, active in
            if !active {
                if let activeID,
                   let finished = sessions.first(where: { $0.id == activeID && $0.status == .completed }) {
                    let linked = finished.scheduledWorkoutID.flatMap { id in schedules.first { $0.id == id } }
                    let completedDay = TrainingHistoryDate.localDay(finished, schedule: linked)
                    if completedDay != localDay {
                        localDay = completedDay
                    }
                }
                reloadProgress()
            }
        }
        .onChange(of: recordingRope?.id) { _, value in if value == nil { reloadProgress() } }
        .onChange(of: recordingCardio?.id) { _, value in if value == nil { reloadProgress() } }
        .alert("操作未完成", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("知道了", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
    }

    private func isRope(_ schedule: ScheduledWorkout) -> Bool {
        TrainingDateMenuService.isJumpRope(schedule, links: links, revisions: revisions, exercises: exercises)
    }

    private func scheduleCard(
        _ schedule: ScheduledWorkout,
        summary: TrainingDaySummary,
        dayRope: [JumpRopeEntry]
    ) -> some View {
        let ropeProject = isRope(schedule)
        let cardio = CardioWorkoutPresentation.plan(schedule)
        let linked = (summary.activeSessions + summary.recordedSessions).first { $0.scheduledWorkoutID == schedule.id }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SprintIconBadge(
                    systemName: ropeProject ? "figure.jumprope" : TrainingWorkoutPresentation.upcoming(schedule.templateName).symbolName,
                    size: 44,
                    tone: .lime
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(TrainingWorkoutPresentation.upcoming(schedule.templateName).title).font(.headline)
                    Text(statusLabel(schedule.status)).font(.caption).foregroundStyle(AppTheme.secondaryText)
                }
                Spacer(minLength: 8)
                Button {
                    canManageSelected = ScheduleService.canManage(schedule, in: context)
                    managing = schedule
                } label: {
                    Image(systemName: "ellipsis").font(.title3)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("管理安排")
                    .accessibilityIdentifier("日期菜单-管理安排-" + schedule.id.uuidString)
            }
            if ropeProject {
                if let plan = schedule.jumpRopePlan {
                    Text("目标 · " + RopeGoalLabel.from(plan).text).font(.subheadline)
                    ropeSource(plan.notes, scheduleID: schedule.id)
                } else if let cardio = TrainingPlanPresentation.cardioDraft(scheduleID: schedule.id, links: links, revisions: revisions) {
                    Text("目标 · " + RopeGoalLabel.from(cardio).text).font(.subheadline)
                    ropeSource([cardio.intervals, cardio.guidance].filter { !$0.isEmpty }.joined(separator: "\n\n"),
                        scheduleID: schedule.id)
                }
                ForEach(dayRope.filter { $0.scheduledWorkoutID == schedule.id }) { entry in recordRow(entry) }
                if schedule.status == .planned || schedule.status == .skipped {
                    if localDay <= TrainingLocalDate.key(.now) {
                        Button("记录完成") { recordingRopeEarly = false; recordingRope = schedule }
                            .buttonStyle(SprintPrimaryButtonStyle())
                            .accessibilityIdentifier("日期菜单-记录跳绳-" + schedule.id.uuidString)
                    } else if schedule.status == .planned {
                        Button("提前到今天记录") { recordingRopeEarly = true; recordingRope = schedule }
                            .buttonStyle(SprintPrimaryButtonStyle())
                            .accessibilityIdentifier("日期菜单-提前记录跳绳-" + schedule.id.uuidString)
                    } else {
                        Text("按计划日期训练后记录").font(.caption).foregroundStyle(AppTheme.secondaryText)
                    }
                }
            } else if let cardio {
                Text("目标 · " + cardio.durationLabel).font(.subheadline)
                if let linked {
                    if linked.status == .inProgress {
                        TrainingActualSessionRow(session: linked, progress: progress[linked.id])
                    } else {
                        NavigationLink { CardioWorkoutSummaryView(sessionID: linked.id) } label: {
                            EditorialRow(title: "训练总结", subtitle: "实际已记录", icon: "checkmark.circle")
                        }.accessibilityIdentifier("日期菜单-有氧总结")
                    }
                } else if schedule.status == .planned && localDay <= TrainingLocalDate.key(.now) {
                    Button("记录完成") { recordingCardioEarly = false; recordingCardio = schedule }
                        .buttonStyle(SprintPrimaryButtonStyle())
                        .accessibilityIdentifier("日期菜单-记录有氧")
                } else if schedule.status == .planned && localDay > TrainingLocalDate.key(.now) {
                    Button("提前到今天记录") { recordingCardioEarly = true; recordingCardio = schedule }
                        .buttonStyle(SprintPrimaryButtonStyle())
                        .accessibilityIdentifier("日期菜单-提前记录有氧")
                } else if localDay > TrainingLocalDate.key(.now) {
                    Text("按计划日期训练后记录").font(.caption).foregroundStyle(AppTheme.secondaryText)
                }
            } else if let linked {
                TrainingActualSessionRow(session: linked, progress: progress[linked.id])
            } else if schedule.status == .planned, let date {
                NavigationLink { DailyWorkoutBuilderView(initialDate: date, initialScheduleID: schedule.id).legacyTrainingScreen() } label: {
                    EditorialRow(title: "查看与调整", subtitle: schedule.planSnapshot.isEmpty ? nil : "\(schedule.planSnapshot.count) 个动作", icon: "list.bullet")
                }
                if localDay == TrainingLocalDate.key(.now) {
                    Button { start(schedule) } label: {
                        SprintActionButtonLabel(title: starting ? "准备中…" : "开始训练", icon: "play.fill")
                    }
                    .buttonStyle(SprintActionButtonStyle())
                    .disabled(starting).accessibilityIdentifier("日期菜单-开始力量")
                } else if localDay > TrainingLocalDate.key(.now) {
                    Button { prepareEarlyStart(schedule) } label: {
                        SprintActionButtonLabel(title: starting ? "准备中…" : "提前到今天开练", icon: "play.fill")
                    }
                    .buttonStyle(SprintActionButtonStyle())
                    .disabled(starting).accessibilityIdentifier("日期菜单-提前开始力量")
                }
            } else {
                NavigationLink {
                    SavedSchedulePlanView(
                        schedule: schedule,
                        draft: TrainingPlanPresentation.cardioDraft(scheduleID: schedule.id, links: links, revisions: revisions)
                    )
                } label: {
                    EditorialRow(
                        title: "查看原计划",
                        subtitle: schedule.planSnapshot.isEmpty ? nil : "\(schedule.planSnapshot.count) 个动作",
                        icon: "list.bullet"
                    )
                }
            }
        }.foregroundStyle(AppTheme.ink).softCardSurface(padding: 16)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("日期菜单-项目-" + schedule.id.uuidString)
    }

    @ViewBuilder private func ropeSource(_ text: String, scheduleID: UUID) -> some View {
        if !text.isEmpty {
            let expanded = expandedRopeScheduleIDs.contains(scheduleID)
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    if expanded { expandedRopeScheduleIDs.remove(scheduleID) }
                    else { expandedRopeScheduleIDs.insert(scheduleID) }
                } label: {
                    HStack(spacing: 8) {
                        Text("查看完整计划说明").fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: expanded ? "chevron.down" : "chevron.right").accessibilityHidden(true)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.font(.caption.weight(.medium)).foregroundStyle(AppTheme.ink)
                    .accessibilityValue(expanded ? "已展开" : "已折叠")
                    .accessibilityIdentifier("日期菜单-说明-" + scheduleID.uuidString)
                if expanded {
                    Text(text).font(.caption).foregroundStyle(AppTheme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func recordRow(_ entry: JumpRopeEntry) -> some View {
        NavigationLink { JumpRopeMenuRecordDetail(entry: entry) } label: {
            HStack(spacing: 12) {
                SprintIconBadge(systemName: "figure.jumprope", size: 38, tone: .ink)
                VStack(alignment: .leading, spacing: 4) {
                    Text("跳绳 · 已记录").font(.subheadline.weight(.semibold))
                    Text(entry.displaySummary).font(.caption).foregroundStyle(AppTheme.secondaryText)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(AppTheme.secondaryText).accessibilityHidden(true)
            }.frame(minHeight: 48).contentShape(Rectangle())
        }
        .borderedCardSurface(padding: 12)
        .accessibilityIdentifier("日期菜单-跳绳记录-" + entry.id.uuidString)
    }

    private func reloadProgress() {
        do {
            progress = try TrainingWorkingSetProgressLoader.load(
                schedules: schedules.filter { TrainingScheduleDate.localDay($0) == localDay }, sessions: sessions,
                includingLocalDays: [localDay], in: context)
        } catch { self.error = error.localizedDescription }
    }

    private func reportManagement(_ undo: ScheduleManagementUndo, message: String) {
        managementUndo = undo
        managementMessage = message
        lastManagedID = undo.scheduleID
        reloadProgress()
    }

    private func skipSelected() {
        guard let schedule = skipping else { return }
        do {
            let undo = try ScheduleService.skipManaged(schedule, reason: skipReason, in: context)
            reportManagement(undo, message: "已跳过这次训练")
        } catch { self.error = error.localizedDescription }
        skipping = nil
        skipReason = ""
    }

    private func restoreSelected() {
        guard let schedule = restoring else { return }
        do {
            let undo = try ScheduleService.restoreManaged(schedule, in: context)
            reportManagement(undo, message: "已恢复这次训练")
        } catch { self.error = error.localizedDescription }
        restoring = nil
    }

    private func undoManagement() {
        guard let undo = managementUndo else { return }
        do {
            try ScheduleService.undoManaged(undo, in: context)
            managementUndo = nil
            managementMessage = "已撤销本次调整"
            reloadProgress()
        } catch { self.error = error.localizedDescription }
    }

    private func statusLabel(_ status: ScheduleStatus) -> String {
        switch status {
        case .planned: return "待练"
        case .inProgress: return "进行中"
        case .completed: return "已完成"
        case .skipped: return "已跳过"
        }
    }

    private func prepareEarlyStart(_ schedule: ScheduledWorkout) {
        do {
            if let plan = try ScheduleService.previewEarlyExecutionShift(for: schedule, in: context) {
                earlyStartRequest = EarlyExecutionStartRequest(schedule: schedule, plan: plan)
            } else {
                start(schedule)
            }
        } catch { self.error = error.localizedDescription }
    }

    private func start(_ schedule: ScheduledWorkout) {
        starting = true
        Task { @MainActor in
            defer { starting = false }
            do {
                activeID = try await WorkoutService.startUsingAvailableBodyWeight(schedule: schedule, in: context)
                showActive = true
            } catch { self.error = error.localizedDescription }
        }
    }
}

private struct RopeGoalLabel {
    let text: String

    static func from(_ plan: JumpRopeMenuPlan) -> Self {
        var parts: [String] = []
        if let count = plan.targetCount { parts.append("\(count) 次") }
        if let active = plan.activeSeconds { parts.append("有效 " + minutesSeconds(active)) }
        if let elapsed = plan.elapsedSeconds { parts.append("含休息 " + minutesSeconds(elapsed)) }
        return Self(text: parts.isEmpty ? "目标未记录" : parts.joined(separator: " · "))
    }

    static func from(_ draft: ProgramCardioDraft) -> Self {
        var parts: [String] = []
        if let active = draft.activeSeconds {
            if let upper = draft.activeSecondsUpper, upper > active {
                parts.append("有效 " + minutesSeconds(active) + " 至 " + minutesSeconds(upper))
            } else {
                parts.append("有效 " + minutesSeconds(active))
            }
        } else if let upper = draft.activeSecondsUpper {
            parts.append("有效时长上限 " + minutesSeconds(upper))
        }
        if let elapsed = draft.elapsedSeconds { parts.append("含休息 " + minutesSeconds(elapsed)) }
        return Self(text: parts.isEmpty ? "目标未记录" : parts.joined(separator: " · "))
    }

    private static func minutesSeconds(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let remainder = seconds % 60
        if remainder == 0 { return "\(minutes) 分钟" }
        if minutes == 0 { return "\(remainder) 秒" }
        return "\(minutes) 分 \(remainder) 秒"
    }
}

struct JumpRopeMenuInput {
    var count = ""
    var activeMinutes = ""
    var elapsedMinutes = ""
    var countValue: Int? { Int(count.trimmingCharacters(in: .whitespacesAndNewlines)) }
    var activeSeconds: Int? { seconds(activeMinutes) }
    var elapsedSeconds: Int? { seconds(elapsedMinutes) }
    var isValid: Bool {
        (count.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || countValue != nil)
            && (activeMinutes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || activeSeconds != nil)
            && (elapsedMinutes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || elapsedSeconds != nil)
            && JumpRopeDurationValidation.isValidRecord(count: countValue, active: activeSeconds, elapsed: elapsedSeconds)
    }
    private func seconds(_ text: String) -> Int? {
        guard let value = TrainingNumericInput.parseDecimal(text),
              value > 0, value <= 1_440 else { return nil }
        let seconds = Int((value * 60).rounded())
        return seconds > 0 ? seconds : nil
    }
}

struct JumpRopeMenuFields: View {
    @Binding var input: JumpRopeMenuInput
    let scope: String
    var setCountText: Binding<String>? = nil
    var flatRows = false
    var showsKeyboardToolbar = true
    private enum Field: Hashable { case count, active, elapsed, setCount }
    @FocusState private var focused: Field?
    var body: some View {
        TextField(flatRows ? "可留空" : "次数（可留空）", text: $input.count).keyboardType(.numberPad)
            .focused($focused, equals: .count)
            .accessibilityIdentifier("跳绳菜单-" + scope + "次数")
            .modifier(JumpRopeFieldLayout(flatRows: flatRows, label: "次数"))
            .toolbar {
                if showsKeyboardToolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("完成") {
                            focused = nil
                            KeyboardDismissal.dismiss()
                        }
                        .accessibilityIdentifier("跳绳菜单-收起键盘")
                    }
                }
            }
        if let setCountText {
            TextField(flatRows ? "可留空" : "总组数（可留空）", text: setCountText).keyboardType(.numberPad)
                .focused($focused, equals: .setCount)
                .accessibilityIdentifier("跳绳菜单-实际总组数")
                .modifier(JumpRopeFieldLayout(flatRows: flatRows, label: "总组数"))
        }
        TextField(flatRows ? "可留空" : "有效时长（分钟，可留空）", text: $input.activeMinutes).keyboardType(.decimalPad)
            .focused($focused, equals: .active)
            .accessibilityIdentifier("跳绳菜单-" + scope + "有效分钟")
            .modifier(JumpRopeFieldLayout(flatRows: flatRows, label: "有效时长（分钟）"))
        TextField(flatRows ? "可留空" : "含休息总时长（分钟，可留空）", text: $input.elapsedMinutes).keyboardType(.decimalPad)
            .focused($focused, equals: .elapsed)
            .accessibilityIdentifier("跳绳菜单-" + scope + "总分钟")
            .modifier(JumpRopeFieldLayout(flatRows: flatRows, label: "含休息总时长（分钟）"))
    }
}

private struct JumpRopeFieldLayout: ViewModifier {
    let flatRows: Bool
    let label: String
    func body(content: Content) -> some View {
        if flatRows { content.accessibilityLabel(label).trainingEntryField(label: label) }
        else { content }
    }
}

struct JumpRopeMenuPlanSheet: View {
    let localDay: String
    var editing: ScheduledWorkout? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var input = JumpRopeMenuInput()
    @State private var notes = ""
    @State private var saving = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SprintContextHeader(
                        eyebrow: localDay,
                        eyebrowIcon: "calendar",
                        title: editing == nil ? "安排跳绳" : "调整跳绳",
                        subtitle: "规划本次跳绳目标与间歇备注",
                        trailingSymbol: "figure.jumprope"
                    )
                    SprintFormSection(
                        title: "计划目标",
                        footer: "填写次数或时长之一。这里保存训练计划，实际完成后再记录。"
                    ) {
                        VStack(alignment: .leading, spacing: 12) {
                            JumpRopeMenuFields(input: $input, scope: "计划", flatRows: true)
                            TextField("间歇或训练备注（可选）", text: $notes, axis: .vertical)
                                .lineLimit(2...5)
                                .trainingEntryField(label: "备注（可选）")
                        }
                        .padding(16)
                    }
                    Button { save() } label: {
                        SprintActionButtonLabel(title: "保存安排", icon: "checkmark")
                    }
                    .buttonStyle(SprintActionButtonStyle())
                    .disabled(saving || !input.isValid)
                    .accessibilityIdentifier("跳绳菜单-保存安排")
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 18)
            }
            .scrollDismissesKeyboard(.interactively)
            .sprintPage()
            .navigationTitle(editing == nil ? "安排跳绳" : "调整跳绳")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .onAppear {
                guard let plan = editing?.jumpRopePlan else { return }
                input.count = plan.targetCount.map(String.init) ?? ""
                input.activeMinutes = plan.activeSeconds.map { String(format: "%g", Double($0) / 60) } ?? ""
                input.elapsedMinutes = plan.elapsedSeconds.map { String(format: "%g", Double($0) / 60) } ?? ""
                notes = plan.notes
            }
            .alert("无法保存安排", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("知道了", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
        }
    }
    private func save() {
        guard !saving, input.isValid else { return }
        saving = true
        do {
            try TrainingDateMenuService.saveJumpRopePlan(.init(targetCount: input.countValue,
                activeSeconds: input.activeSeconds, elapsedSeconds: input.elapsedSeconds,
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)), localDay: localDay, editing: editing, in: context)
            dismiss()
        } catch { self.error = error.localizedDescription; saving = false }
    }
}

private struct JumpRopeMenuRecordSheet: View {
    let schedule: ScheduledWorkout
    let allowEarlyCompletionToToday: Bool
    var onEarlyCompleted: (() -> Void)? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var input = JumpRopeMenuInput()
    @State private var setCountText = ""
    @State private var completedAt: Date
    @State private var recordedTimeKnown: Bool
    @State private var earlyShiftPlan: EarlyExecutionShiftPlan?
    @State private var saving = false
    @State private var error: String?
    init(schedule: ScheduledWorkout, allowEarlyCompletionToToday: Bool = false, onEarlyCompleted: (() -> Void)? = nil) {
        self.schedule = schedule
        self.allowEarlyCompletionToToday = allowEarlyCompletionToToday
        self.onEarlyCompleted = onEarlyCompleted
        let todayDay = TrainingLocalDate.key(.now)
        let scheduleDay = TrainingScheduleDate.localDay(schedule)
        let sameDay = scheduleDay == todayDay
        let earlyFuture = allowEarlyCompletionToToday && scheduleDay > todayDay
        _completedAt = State(initialValue: (sameDay || earlyFuture) ? .now : TrainingScheduleDate.displayDate(schedule))
        _recordedTimeKnown = State(initialValue: sameDay || earlyFuture)
    }
    private var isEarlyFuture: Bool {
        allowEarlyCompletionToToday && TrainingScheduleDate.localDay(schedule) > TrainingLocalDate.key(.now)
    }
    private var setCountValue: Int? { Int(setCountText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var setCountInputValid: Bool {
        setCountText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || (setCountValue.map { (1...10_000).contains($0) } ?? false)
    }
    private var timeRange: ClosedRange<Date> {
        let anchor = isEarlyFuture ? Date.now : TrainingScheduleDate.displayDate(schedule)
        let start = anchor.startOfDay
        return start...max(start, min(start.addingDays(1).addingTimeInterval(-1), .now))
    }
    var body: some View {
        NavigationStack {
            TrainingRecordLayout(name: TrainingWorkoutPresentation.upcoming(schedule.templateName).title,
                date: earlyShiftPlan != nil ? .now : TrainingScheduleDate.displayDate(schedule), symbol: "figure.jumprope") {
                if let earlyShiftPlan {
                    EarlyExecutionShiftBanner(plan: earlyShiftPlan)
                }
                JumpRopeMenuFields(input: $input, scope: "实际", setCountText: $setCountText, flatRows: true)
                if !setCountInputValid {
                    Text("组数需为 1 到 10000 的整数，或留空。").foregroundStyle(.red)
                }
                Toggle("记录具体完成时间", isOn: $recordedTimeKnown)
                    .accessibilityIdentifier("跳绳菜单-记录具体时间").trainingEntryField()
                if recordedTimeKnown {
                    DatePicker("完成时间", selection: $completedAt, in: timeRange, displayedComponents: .hourAndMinute)
                        .trainingEntryField()
                }
            } footer: {
                Button(earlyShiftPlan != nil ? "改到今天并保存记录" : "保存完成记录") { save() }.buttonStyle(SprintPrimaryButtonStyle())
                    .disabled(saving || !input.isValid || !setCountInputValid).accessibilityIdentifier("跳绳菜单-保存实际")
            }
                .navigationTitle(earlyShiftPlan != nil ? "提前记录跳绳" : "记录跳绳").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
                .onAppear {
                    guard isEarlyFuture else { earlyShiftPlan = nil; return }
                    do { earlyShiftPlan = try ScheduleService.previewEarlyExecutionShift(for: schedule, in: context) }
                    catch { self.error = error.localizedDescription }
                }
                .alert("无法保存记录", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                    Button("知道了", role: .cancel) { error = nil }
                } message: { Text(error ?? "") }
        }
    }
    private func save() {
        guard !saving, input.isValid, setCountInputValid else { return }
        saving = true
        do {
            let now = Date.now
            let todayDay = TrainingLocalDate.key(now)
            let currentScheduleDay = TrainingScheduleDate.localDay(schedule)
            let recordTime: Date
            if allowEarlyCompletionToToday, currentScheduleDay >= todayDay {
                if !recordedTimeKnown || TrainingLocalDate.key(completedAt) != todayDay {
                    recordTime = now
                } else {
                    recordTime = min(completedAt, now)
                }
            } else {
                recordTime = completedAt
            }
            try TrainingDateMenuService.recordJumpRope(schedule: schedule, count: input.countValue,
                active: input.activeSeconds, elapsed: input.elapsedSeconds, at: recordTime,
                totalSetCount: setCountValue, recordedTimeKnown: recordedTimeKnown,
                allowEarlyCompletionToToday: allowEarlyCompletionToToday, now: now, in: context)
            if earlyShiftPlan != nil { onEarlyCompleted?() }
            dismiss()
        } catch { self.error = error.localizedDescription; saving = false }
    }
}

struct JumpRopeMenuRecordDetail: View {
    let entry: JumpRopeEntry
    @Query private var schedules: [ScheduledWorkout]
    var body: some View {
        let localDay = TrainingJumpRopeDate.localDay(entry, schedules: schedules)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SprintContextHeader(
                    eyebrow: localDay,
                    eyebrowIcon: "calendar",
                    title: "跳绳",
                    subtitle: "实际完成",
                    trailingSymbol: "figure.jumprope"
                )
                SprintFormSection(title: "实际完成") {
                    detailRow("次数", value: entry.count.map { "\($0) 次" } ?? "未知", id: "次数")
                    SprintFormDivider()
                    detailRow("总组数", value: entry.totalSetCount.map { "\($0) 组" } ?? "未记录", id: "总组数")
                    SprintFormDivider()
                    detailRow("有效时长", value: entry.activeDurationSeconds.map { "\($0) 秒" } ?? "未记录", id: "有效时长")
                    SprintFormDivider()
                    detailRow("含休息总时长", value: entry.elapsedDurationSeconds.map { "\($0) 秒" } ?? "未记录", id: "总时长")
                    if let legacy = entry.durationSeconds {
                        SprintFormDivider()
                        detailRow("旧口径时长", value: "\(legacy) 秒", id: "旧时长")
                    }
                }
                SprintFormSection(title: "记录信息", soft: true) {
                    detailRow("训练日期", value: localDay, id: "日期")
                    SprintFormDivider()
                    LabeledContent("完成时间", value: entry.recordedTimeKnown == false
                        ? "未记录" : entry.date.formatted(date: .omitted, time: .shortened))
                        .font(.subheadline)
                        .padding(.horizontal, 16).padding(.vertical, 13)
                        .frame(minHeight: 46)
                }
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.vertical, 18)
        }
        .sprintPage()
        .navigationTitle("跳绳记录").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
    private func detailRow(_ title: String, value: String, id: String) -> some View {
        LabeledContent(title, value: value)
            .font(.subheadline)
            .padding(.horizontal, 16).padding(.vertical, 13)
            .frame(minHeight: 46)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title).accessibilityValue(value)
            .accessibilityIdentifier("跳绳记录-" + id)
    }
}
