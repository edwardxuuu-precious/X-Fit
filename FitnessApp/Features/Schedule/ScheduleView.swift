import SwiftData
import SwiftUI

struct ScheduleView: View {
    private let initialScheduleID: UUID?
    private let weekDays: [String]?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var cardTitleSize = 16.0
    @Query(sort: \ScheduledWorkout.plannedDate) private var schedules: [ScheduledWorkout]
    @Query(sort: \WorkoutTemplate.name) private var templates: [WorkoutTemplate]
    @Query private var programWorkoutLinks: [ProgramWorkoutLink]
    @Query private var programRevisions: [TrainingProgramRevision]
    @Query private var exercises: [Exercise]
    @Query private var sessions: [WorkoutSession]
    @Query private var jumpRopeEntries: [JumpRopeEntry]

    @State private var dateSelection = TrainingDateSelection.shared
    @State private var displayedMonth = TrainingScheduleMonth.key(TrainingDateSelection.shared.selectedDate)
    @State private var locatedLocalDay = TrainingDateSelection.shared.selectedLocalDay
    @State private var calendarExpanded = false
    @State private var showMonthPicker = false
    @State private var pickerYear = Calendar.current.component(.year, from: .now)
    @State private var scrollRevision = 0
    @State private var isVisible = false
    @State private var isEditing = false
    @State private var hasLocatedSelection = false
    @State private var workingSetProgress: [UUID: TrainingWorkSetProgress] = [:]
    @State private var showAddOptions = false
    @State private var showAdd = false
    @State private var showDailyBuilder = false
    @State private var rescheduling: ScheduledWorkout?
    @State private var backfillingJumpRope: ScheduledWorkout?
    @State private var skipping: ScheduledWorkout?
    @State private var skipReason = ""
    @State private var errorMessage: String?

    init(initialScheduleID: UUID? = nil) {
        self.initialScheduleID = initialScheduleID
        self.weekDays = nil
    }

    init(weekDays: [String]) {
        self.initialScheduleID = nil
        self.weekDays = weekDays
    }

    private var showsMonthControls: Bool { initialScheduleID == nil && weekDays == nil }

    private var supersededScheduleIDs: Set<UUID> {
        ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: schedules)
    }

    private var scheduleContent: TrainingScheduleMonthContent {
        if let weekDays {
            return TrainingScheduleMonthContent(days: weekDays, schedules: schedules,
                sessions: sessions, jumpRopeEntries: jumpRopeEntries)
        }
        return TrainingScheduleMonthContent(month: displayedMonth, schedules: schedules,
            sessions: sessions, jumpRopeEntries: jumpRopeEntries)
    }

    private var visibleSchedules: [ScheduledWorkout] {
        if let initialScheduleID { return schedules.filter { $0.id == initialScheduleID } }
        let days = Set(weekDays ?? TrainingScheduleMonth.days(displayedMonth))
        return schedules.filter { days.contains(TrainingScheduleDate.localDay($0)) }
    }

    private var visibleDays: [String] {
        if initialScheduleID != nil { return Array(Set(visibleSchedules.map { TrainingScheduleDate.localDay($0) })).sorted() }
        return weekDays ?? scheduleContent.days.map(\.localDay)
    }

    var body: some View {
        let supersededIDs = supersededScheduleIDs
        let content: TrainingScheduleMonthContent? = initialScheduleID == nil ? scheduleContent : nil
        let days = content?.days.map(\.localDay) ?? visibleDays
        let markedDays = Set(days)
        let entriesByDay: [String: [TrainingScheduleMonthContent.Entry]] = Dictionary(
            (content?.days ?? []).map { ($0.localDay, $0.entries) },
            uniquingKeysWith: { first, _ in first }
        )
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                if showsMonthControls { scheduleControls(markedDays: markedDays) }
                if let weekDays, let first = weekDays.first, let last = weekDays.last {
                    Text("\(first) 至 \(last)")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.vertical, 12)
                        .accessibilityIdentifier("日程-本周范围")
                }
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        if initialScheduleID != nil && visibleSchedules.isEmpty {
                            Text("这条安排已不存在").foregroundStyle(AppTheme.secondaryText)
                        }
                        if showsMonthControls && days.isEmpty {
                            Text("本月暂无训练安排或记录")
                                .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                                .frame(maxWidth: .infinity, minHeight: 160)
                                .accessibilityIdentifier("日程-空月份")
                        }
                        if showsMonthControls && locatedLocalDay.hasPrefix(displayedMonth)
                            && !markedDays.contains(locatedLocalDay) {
                            NavigationLink { TrainingDateMenuView(localDay: locatedLocalDay) } label: {
                                Text("\(locatedLocalDay) · 暂无安排或记录")
                                    .font(.caption).foregroundStyle(AppTheme.secondaryText).frame(minHeight: 44)
                            }.accessibilityIdentifier("日程-空日期").id(locatedLocalDay)
                        }
                        ForEach(days, id: \.self) { day in
                            HStack(alignment: .top, spacing: 12) {
                                dayHeading(day)
                                    .frame(width: 44)
                                VStack(spacing: 8) {
                                    if initialScheduleID != nil {
                                        ForEach(visibleSchedules) { schedule in
                                            scheduleRow(schedule, supersededIDs: supersededIDs)
                                        }
                                        ForEach(sessions.filter { $0.scheduledWorkoutID == initialScheduleID && $0.status == .completed }) { session in
                                            actualSessionRow(session)
                                        }
                                        ForEach(jumpRopeEntries.filter { $0.scheduledWorkoutID == initialScheduleID }) { entry in
                                            actualRopeRow(entry)
                                        }
                                    } else {
                                        let entries = entriesByDay[day] ?? []
                                        if weekDays != nil && entries.isEmpty {
                                            Text("暂无安排或记录")
                                                .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                                                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                                        }
                                        ForEach(entries) { entry in entryRow(entry, supersededIDs: supersededIDs) }
                                    }
                                }
                            }.id(day)
                        }
                    }
                    .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 28)
                }.accessibilityIdentifier("训练日程列表")
            }
            .onAppear {
                isVisible = true
                reloadWorkingSetProgress()
                if !hasLocatedSelection {
                    hasLocatedSelection = true
                    if weekDays == nil {
                        proxy.scrollTo(visibleSchedules.first(where: { $0.id == initialScheduleID }).map { TrainingScheduleDate.localDay($0) }
                            ?? locatedLocalDay, anchor: .top)
                    }
                }
            }
            .onDisappear { isVisible = false }
            .onChange(of: displayedMonth) { _, _ in
                reloadWorkingSetProgress()
                if locatedLocalDay.isEmpty, let first = visibleDays.first { proxy.scrollTo(first, anchor: .top) }
            }
            .onChange(of: scrollRevision) { _, _ in proxy.scrollTo(locatedLocalDay, anchor: .top) }
        }
        .sprintPage()
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshDate(.foreground) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refreshDate(.dayOrTimeZoneChanged) }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in refreshDate(.dayOrTimeZoneChanged) }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refreshDate(.dayOrTimeZoneChanged) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in isEditing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in isEditing = false }
        .navigationTitle(initialScheduleID == nil ? "训练日程" : "训练安排")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if #available(iOS 26.0, *) {
                scheduleNavigationActions.sharedBackgroundVisibility(.hidden)
            } else {
                scheduleNavigationActions
            }
        }
        .navigationDestination(isPresented: $showDailyBuilder) {
            DailyWorkoutBuilderView(
                initialDate: TrainingLocalDate.date(locatedLocalDay) ?? .now,
                intent: .append
            )
        }
        .confirmationDialog(
            "新增训练安排",
            isPresented: $showAddOptions,
            titleVisibility: .visible
        ) {
            Button("自选动作编排") {
                showDailyBuilder = true
            }
            Button("从现有模板安排") {
                showAdd = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("自选动作，或复用已有模板。")
        }
        .sheet(isPresented: $showMonthPicker) {
            NavigationStack {
                monthPicker
                .navigationTitle("选择月份").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { showMonthPicker = false } }
                }
            }.sprintPage().presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showAdd) {
            AddScheduledWorkoutView(templates: templates)
                .sprintPage()
                .tint(AppTheme.ink)
        }
        .sheet(item: $rescheduling) { schedule in
            RescheduleWorkoutView(schedule: schedule)
                .sprintPage()
                .tint(AppTheme.ink)
        }
        .sheet(item: $backfillingJumpRope) { schedule in
            JumpRopeQuickEntrySheet(initialDate: TrainingScheduleDate.displayDate(schedule)) { input in
                do {
                    _ = try WellnessToolService.recordJumpRope(
                        count: input.count,
                        activeDurationSeconds: input.activeDurationSeconds,
                        elapsedDurationSeconds: input.elapsedDurationSeconds,
                        at: input.date,
                        scheduledWorkoutID: schedule.id,
                        totalSetCount: input.totalSetCount,
                        recordedTimeKnown: input.recordedTimeKnown,
                        in: modelContext
                    )
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
        .alert("跳过这次训练？", isPresented: Binding(
            get: { skipping != nil },
            set: { if !$0 { skipping = nil } }
        )) {
            TextField("原因（可选）", text: $skipReason)
            Button("取消", role: .cancel) {
                skipping = nil
                skipReason = ""
            }
            Button("确认跳过", role: .destructive) {
                skipSelected()
            }
        } message: {
            Text("跳过后可在日程中恢复。")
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

    @ToolbarContentBuilder private var scheduleNavigationActions: some ToolbarContent {
            ToolbarItem(placement: .topBarTrailing) {
                if showsMonthControls {
                    Button("今天") {
                        dateSelection.refresh(reason: .explicitToday)
                        displayedMonth = TrainingScheduleMonth.key(dateSelection.today)
                        locate(dateSelection.todayLocalDay)
                    }
                        .font(.subheadline)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier("日程-回到今天")
                } else if initialScheduleID != nil {
                    NavigationLink { ScheduleView() } label: { Label("完整日程", systemImage: "calendar") }
                        .accessibilityIdentifier("安排-完整日程")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if showsMonthControls {
                    Button { showAddOptions = true } label: {
                        Label("新增训练安排", systemImage: "plus")
                            .font(.system(size: 19, weight: .regular))
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityIdentifier("新增训练安排")
                }
            }
    }

    private func scheduleControls(markedDays: Set<String>) -> some View {
        VStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { monthLocator; Spacer(minLength: 0); monthActions }
                VStack(alignment: .leading, spacing: 0) { monthLocator; monthActions }
            }
            if calendarExpanded { calendarPanel(markedDays: markedDays) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
    }

    private var monthLocator: some View {
        Button {
            pickerYear = Int(displayedMonth.prefix(4)) ?? 2026
            showMonthPicker = true
        } label: {
            HStack(spacing: 6) {
                Text(monthTitle).font(.title3.weight(.bold)).fixedSize()
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .regular))
                    .foregroundStyle(AppTheme.secondaryText)
            }.foregroundStyle(AppTheme.ink).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("选择训练月份")
            .accessibilityValue(displayedMonth)
            .accessibilityIdentifier("日程-选择月份")
    }

    private var monthTitle: String {
        let parts = displayedMonth.split(separator: "-")
        return "\(parts.first ?? "")年\(Int(parts.last ?? "") ?? 1)月"
    }

    private var monthActions: some View {
        HStack(spacing: 0) {
            Button { changeMonth(by: -1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel("上个月").accessibilityIdentifier("日程-上个月")
            Button { changeMonth(by: 1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel("下个月").accessibilityIdentifier("日程-下个月")
            Button { calendarExpanded.toggle() } label: {
                Image(systemName: "calendar").frame(width: 44, height: 44)
                    .foregroundStyle(calendarExpanded ? AppTheme.accent : AppTheme.ink)
                    .background(calendarExpanded ? AppTheme.ink : .clear, in: RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
                    .contentShape(Rectangle())
            }.accessibilityLabel(calendarExpanded ? "收起日历" : "展开日历")
                .accessibilityValue(calendarExpanded ? "展开" : "折叠").accessibilityIdentifier("日程-折叠日历")
        }.font(AppTheme.Typography.bodyRegular).foregroundStyle(AppTheme.ink).buttonStyle(.plain)
    }

    private func calendarPanel(markedDays: Set<String>) -> some View {
        let days = TrainingScheduleMonth.days(displayedMonth)
        let first = TrainingLocalDate.date(days.first ?? "") ?? dateSelection.today
        let offset = (TrainingLocalDate.gregorianCalendar().component(.weekday, from: first) + 5) % 7
        return VStack(spacing: 6) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { Text($0).font(.caption2).foregroundStyle(AppTheme.secondaryText) }
                ForEach(0..<offset, id: \.self) { _ in Color.clear.frame(height: 44) }
                ForEach(days, id: \.self) { day in
                    Button { locate(day) } label: {
                        VStack(spacing: 3) {
                            Text(String(Int(day.suffix(2)) ?? 1)).font(.subheadline)
                                .frame(width: 34, height: 30)
                                .background(day == locatedLocalDay ? AppTheme.accent : .clear, in: RoundedRectangle(cornerRadius: 10))
                            Circle().fill(markedDays.contains(day) ? AppTheme.secondaryText : .clear).frame(width: 4, height: 4)
                        }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("\(day)，定位当天训练")
                        .accessibilityIdentifier("日程-日历日期-" + day)
                }
            }
            HStack {
                Text("点日期定位训练").font(.caption2).foregroundStyle(AppTheme.secondaryText)
                Spacer()
                Button("收起", systemImage: "chevron.up") { calendarExpanded = false }.font(.caption).frame(minHeight: 44)
            }
        }.foregroundStyle(AppTheme.ink).padding(.horizontal, -10)
            .accessibilityIdentifier("日程-月历")
    }

    private var monthPicker: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    Button { pickerYear = max(1, pickerYear - 1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("上一年")
                    Spacer(); Text(String(pickerYear)).font(.title2.bold()); Spacer()
                    Button { pickerYear = min(9998, pickerYear + 1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("下一年")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                    ForEach(1...12, id: \.self) { month in
                        let key = String(format: "%04d-%02d", pickerYear, month)
                        let selected = displayedMonth == key
                        let shape = RoundedRectangle(cornerRadius: AppTheme.secondaryButtonCornerRadius, style: .continuous)
                        Button {
                            displayedMonth = key; locatedLocalDay = ""; calendarExpanded = false; showMonthPicker = false
                        } label: {
                            Text("\(month)月")
                                .font(AppTheme.Typography.bodyRegular.weight(selected ? .semibold : .regular))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(selected ? AppTheme.accent : AppTheme.surface, in: shape)
                        }.accessibilityIdentifier("日程-月份-" + key)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }.padding(AppTheme.pageMargin)
        }.foregroundStyle(AppTheme.ink).buttonStyle(.plain)
    }

    private func changeMonth(by offset: Int) {
        guard let next = TrainingScheduleMonth.shifted(displayedMonth, by: offset) else { return }
        displayedMonth = next; locatedLocalDay = ""; calendarExpanded = false
    }

    private func locate(_ day: String) {
        locatedLocalDay = day; calendarExpanded = false; scrollRevision += 1
    }

    private func dayHeading(_ day: String) -> some View {
        let date = TrainingLocalDate.date(day) ?? dateSelection.today
        return NavigationLink { TrainingDateMenuView(localDay: day) } label: {
            VStack(spacing: 5) {
                Text(String(Int(day.suffix(2)) ?? 1)).font(.system(size: 22, weight: .bold)).monospacedDigit()
                    .frame(minWidth: 36, minHeight: 32)
                    .background(day == dateSelection.todayLocalDay ? AppTheme.accent : .clear, in: RoundedRectangle(cornerRadius: 10))
                Text(day == dateSelection.todayLocalDay ? "今天" : date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "zh_Hans_CN"))))
                    .font(.caption2).foregroundStyle(AppTheme.secondaryText)
            }.foregroundStyle(AppTheme.ink).frame(minWidth: 44, minHeight: 54).contentShape(Rectangle())
                .padding(.top, 6)
        }.buttonStyle(.plain).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityIdentifier("日程-日期菜单-" + day)
            .accessibilityLabel("\(day)，查看当天训练菜单")
    }

    private func refreshDate(_ reason: TrainingDateSelection.RefreshReason) {
        if weekDays == nil {
            dateSelection.refresh(reason: reason,
                isEditing: isEditing || showMonthPicker || showAdd || showAddOptions || rescheduling != nil || backfillingJumpRope != nil || skipping != nil,
                isShowingDetail: !isVisible || showDailyBuilder)
        }
        if isVisible && !isEditing && !sessions.contains(where: { $0.status == .inProgress }) { reloadWorkingSetProgress() }
    }
    private func feedback(for schedules: [ScheduledWorkout], supersededIDs: Set<UUID>) -> TrainingDayFeedback {
        return TrainingDayFeedback(schedules: schedules.filter { !supersededIDs.contains($0.id) },
            sessions: sessions, progress: workingSetProgress)
    }
    private func reloadWorkingSetProgress() {
        do {
            workingSetProgress = try TrainingWorkingSetProgressLoader.load(
                schedules: visibleSchedules, sessions: sessions, includingLocalDays: Set(visibleDays), in: modelContext)
        } catch { errorMessage = error.localizedDescription }
    }

    private func scheduleRow(_ schedule: ScheduledWorkout, supersededIDs: Set<UUID>) -> some View {
        let presentation = TrainingWorkoutPresentation.upcoming(schedule.templateName)
        let isSuperseded = supersededIDs.contains(schedule.id)
        let feedback = feedback(for: [schedule], supersededIDs: supersededIDs)
        let active = sessions.first { $0.scheduledWorkoutID == schedule.id && $0.status == .inProgress }
        return Group {
                if isSuperseded {
                    supersededScheduleRow(schedule, presentation: presentation)
                } else if let active {
                    NavigationLink { ActiveWorkoutView(sessionID: active.id) } label: {
                        scheduleLabel(schedule, presentation: presentation, feedback: feedback)
                    }.accessibilityIdentifier("日程-继续训练-\(active.id.uuidString)")
                } else if schedule.status == .completed || schedule.status == .inProgress {
                    NavigationLink { TrainingDateMenuView(localDay: TrainingScheduleDate.localDay(schedule)) } label: {
                        scheduleLabel(schedule, presentation: presentation, feedback: feedback)
                    }.accessibilityIdentifier("日程-历史安排-\(schedule.id.uuidString)")
                } else if isJumpRopeSchedule(schedule) && isPast(schedule) {
                    Button { backfillingJumpRope = schedule } label: {
                        scheduleLabel(schedule, presentation: presentation, feedback: feedback)
                    }.accessibilityIdentifier("补录完成情况-跳绳")
                } else if isJumpRopeSchedule(schedule) || CardioWorkoutPresentation.plan(schedule) != nil {
                    NavigationLink { TrainingDateMenuView(localDay: TrainingScheduleDate.localDay(schedule)) } label: {
                        scheduleLabel(schedule, presentation: presentation, feedback: feedback)
                    }.accessibilityIdentifier(isJumpRopeSchedule(schedule) ? "跳绳日程" : "日程-有氧安排-\(schedule.id.uuidString)")
                } else if schedule.status == .skipped {
                    NavigationLink {
                        SavedSchedulePlanView(
                            schedule: schedule,
                            draft: TrainingPlanPresentation.cardioDraft(scheduleID: schedule.id, links: programWorkoutLinks, revisions: programRevisions)
                        )
                    } label: {
                        scheduleLabel(schedule, presentation: presentation, feedback: feedback)
                    }.accessibilityIdentifier("日程-已跳过安排-\(schedule.id.uuidString)")
                } else if isPast(schedule) {
                    NavigationLink {
                        HistoricalWorkoutEntryView(scheduleID: schedule.id)
                    } label: {
                        scheduleLabel(schedule, presentation: presentation, feedback: feedback)
                    }.accessibilityIdentifier("补录完成情况-力量")
                } else {
                    NavigationLink {
                        DailyWorkoutBuilderView(
                            initialDate: TrainingScheduleDate.displayDate(schedule),
                            initialScheduleID: schedule.id
                        )
                    } label: {
                        scheduleLabel(schedule, presentation: presentation, feedback: feedback)
                    }.accessibilityIdentifier("调整当天动作")
                }
        }.buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 74)
            .softCardSurface(padding: 0)
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
            .contextMenu {
                if !isSuperseded, schedule.status == .planned || schedule.status == .skipped {
                    if schedule.status == .planned {
                        Button { rescheduling = schedule } label: { Label("调整日期", systemImage: "calendar.badge.clock") }
                        Button(role: .destructive) { skipReason = ""; skipping = schedule } label: {
                            Label("跳过训练", systemImage: "forward.end")
                        }
                    } else {
                        if !schedule.skipReason.isEmpty {
                            Section("跳过原因") { Text(schedule.skipReason) }
                        }
                        Button { restore(schedule) } label: { Label("恢复训练", systemImage: "arrow.uturn.backward") }
                        Button { rescheduling = schedule } label: { Label("改期并恢复", systemImage: "calendar.badge.clock") }
                    }
                    if ScheduleService.canDeleteManual(
                        schedule,
                        schedules: schedules,
                        links: programWorkoutLinks,
                        revisions: programRevisions,
                        sessions: sessions,
                        jumpRopeEntries: jumpRopeEntries
                    ) {
                        Button(role: .destructive) { deleteManual(schedule) } label: {
                            Label("删除临时安排", systemImage: "trash")
                        }
                    }
                }
            }
    }

    private func supersededScheduleRow(_ schedule: ScheduledWorkout, presentation: TrainingWorkoutPresentation.Upcoming) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                Text("原计划目标").font(AppTheme.Typography.caption)
                if let rope = schedule.jumpRopePlan { Text(rope.summary).font(.subheadline) }
                ForEach(schedule.planSnapshot) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.displayName).font(.subheadline.weight(.semibold))
                        ForEach(Array(item.plannedSets.enumerated()), id: \.offset) { index, set in
                            if item.volumeUnit.recordsSingleAmount {
                                Text("第 \(index + 1) 组计划 · \(set.reps) \(item.volumeUnit.symbol)").font(.caption)
                            } else if item.volumeUnit == .bodyweight {
                                Text("第 \(index + 1) 组计划 · 自重 × \(set.reps) 次").font(.caption)
                            } else {
                                let repetitionUnit = item.volumeUnit == .meter ? "趟" : "次"
                                Text("第 \(index + 1) 组计划 · \(TrainingFormatters.weight(set.weight)) \(item.volumeUnit.symbol) × \(set.reps) \(repetitionUnit)").font(.caption)
                            }
                            if item.volumeUnit.usesMeasurementSide {
                                Text("负重口径 · \(set.weightSide.title) · 次数口径 · \(set.repsSide.title)").font(.caption)
                            }
                            if let target = set.prescription { Text("第 \(index + 1) 组 · " + target.trainingSummary).font(.caption) }
                        }
                        if !item.exerciseNotes.isEmpty { Text(item.exerciseNotes).font(.caption) }
                    }
                }
                NavigationLink { TrainingDateMenuView(localDay: TrainingScheduleDate.localDay(schedule)) } label: {
                    Label("查看当天训练菜单", systemImage: "calendar")
                        .font(.subheadline).frame(minHeight: 44)
                }
            }.foregroundStyle(AppTheme.secondaryText).padding(.top, 10)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(presentation.title).font(AppTheme.Typography.body).foregroundStyle(AppTheme.ink)
                Text("已被新版替代").font(AppTheme.Typography.caption).foregroundStyle(AppTheme.secondaryText)
            }.frame(minHeight: 44, alignment: .leading)
        }.accessibilityIdentifier("日程-被替代安排-" + schedule.id.uuidString)
    }

    private func scheduleLabel(_ schedule: ScheduledWorkout, presentation: TrainingWorkoutPresentation.Upcoming,
                               feedback: TrainingDayFeedback) -> some View {
        let actual = sessions.filter { $0.scheduledWorkoutID == schedule.id && $0.status == .completed }
            .max { ($0.completedAt ?? $0.startedAt) < ($1.completedAt ?? $1.startedAt) }
        let progress = actual.flatMap { workingSetProgress[$0.id] }
        return compactLabel(title: presentation.title,
            symbol: isJumpRopeSchedule(schedule) ? "figure.jumprope" : presentation.symbolName,
            feedback: feedback, progress: progress,
            completionVerified: actual != nil && ((progress?.total ?? 0) > 0 || CardioWorkoutPresentation.plan(schedule) != nil))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(schedule.templateName)，\(schedule.status == .completed ? completedArrangementLabel(schedule) : feedback.label)")
            .accessibilityHint("查看训练详情与具体数据；长按可调整日期、跳过或恢复")
    }

    @ViewBuilder private func entryRow(_ entry: TrainingScheduleMonthContent.Entry, supersededIDs: Set<UUID>) -> some View {
        switch entry {
        case .arrangement(let schedule): scheduleRow(schedule, supersededIDs: supersededIDs)
        case .session(let session, let plan): actualSessionRow(session, linkedSchedule: plan)
        case .jumpRope(let entry, let plan): actualRopeRow(entry, linkedSchedule: plan)
        }
    }

    private func compactLabel(title: String, symbol: String, feedback: TrainingDayFeedback,
                              progress: TrainingWorkSetProgress? = nil, completionVerified: Bool = true) -> some View {
        HStack(spacing: 12) {
            SprintIconBadge(
                systemName: symbol == "figure.indoor.cycle" ? "bicycle" : symbol,
                size: 36,
                tone: feedback.tone == .green ? .ink : .white
            )
            Text(title).font(.system(size: cardTitleSize, weight: .semibold)).foregroundStyle(AppTheme.ink)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            ScheduleStatusGraphic(feedback: feedback, progress: progress, completionVerified: completionVerified).accessibilityHidden(true)
        }.frame(minHeight: 40).contentShape(Rectangle())
    }

    private func actualSessionRow(_ session: WorkoutSession, linkedSchedule: ScheduledWorkout? = nil) -> some View {
        let presentation = TrainingWorkoutPresentation.upcoming(session.templateName)
        let progress = workingSetProgress[session.id]
        let completionVerified = (progress?.total ?? 0) > 0 || session.cardioResistanceLevel != nil
            || linkedSchedule.map { CardioWorkoutPresentation.plan($0) != nil } == true
        let feedback = session.status == .inProgress ? TrainingDayFeedback(states: [.inProgress])
            : TrainingDayFeedback(recordedEvents: [.init(state: .completed, workingSets: progress)])
        return NavigationLink {
            Group {
                if session.status == .inProgress { ActiveWorkoutView(sessionID: session.id) }
                else { WorkoutDetailView(sessionID: session.id) }
            }.toolbar {
                if let plan = linkedSchedule {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink { ScheduleView(initialScheduleID: plan.id) } label: { Image(systemName: "calendar") }
                            .accessibilityLabel("查看关联安排").accessibilityIdentifier("日程-关联安排")
                    }
                }
            }
        } label: {
            compactLabel(title: presentation.title, symbol: presentation.symbolName, feedback: feedback,
                progress: progress, completionVerified: completionVerified)
                .padding(.horizontal, 16).padding(.vertical, 16)
                .softCardSurface(padding: 0)
        }.buttonStyle(.plain)
            .accessibilityIdentifier("实际训练-\(session.id.uuidString)")
            .accessibilityLabel("\(session.templateName)，\(feedback.label)\(session.status == .completed && !completionVerified ? "，工作组进度未知" : "")")
            .accessibilityHint(session.status == .inProgress ? "继续本次训练" : "查看具体组数、重量、时长与训练记录")
    }

    private func actualRopeRow(_ entry: JumpRopeEntry, linkedSchedule: ScheduledWorkout? = nil) -> some View {
        NavigationLink {
            JumpRopeMenuRecordDetail(entry: entry).toolbar {
                if let plan = linkedSchedule {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink { ScheduleView(initialScheduleID: plan.id) } label: { Image(systemName: "calendar") }
                            .accessibilityLabel("查看关联安排")
                    }
                }
            }
        } label: {
            compactLabel(title: "跳绳", symbol: "figure.jumprope", feedback: TrainingDayFeedback(states: [.completed]))
                .padding(.horizontal, 16).padding(.vertical, 16)
                .softCardSurface(padding: 0)
        }.buttonStyle(.plain)
            .accessibilityIdentifier("跳绳实际-\(entry.id.uuidString)")
            .accessibilityLabel("已记录跳绳，\(entry.displaySummary)")
            .accessibilityHint("查看跳绳具体数据")
    }

    private func completedArrangementLabel(_ schedule: ScheduledWorkout) -> String {
        let hasActual = sessions.contains { $0.scheduledWorkoutID == schedule.id && $0.status == .completed }
            || jumpRopeEntries.contains { $0.scheduledWorkoutID == schedule.id }
        return hasActual ? "安排已完成 · 已有训练记录" : "安排已完成 · 暂无关联记录"
    }

    private func isJumpRopeSchedule(_ schedule: ScheduledWorkout) -> Bool {
        if TrainingDateMenuService.isJumpRope(schedule, links: programWorkoutLinks,
            revisions: programRevisions, exercises: exercises) { return true }
        return programWorkoutLinks.contains {
            $0.scheduledWorkoutID == schedule.id && $0.templateCode.hasPrefix("ROPE_")
        }
    }

    private func isPast(_ schedule: ScheduledWorkout) -> Bool {
        TrainingScheduleDate.localDay(schedule) < dateSelection.todayLocalDay
    }

    private func skipSelected() {
        guard let skipping else { return }
        do {
            try ScheduleService.skip(skipping, reason: skipReason, in: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
        self.skipping = nil
        skipReason = ""
    }

    private func restore(_ schedule: ScheduledWorkout) {
        do {
            try ScheduleService.restore(schedule, in: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteManual(_ schedule: ScheduledWorkout) {
        do {
            try ScheduleService.deleteManual(schedule, in: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ScheduleStatusGraphic: View {
    let feedback: TrainingDayFeedback
    var progress: TrainingWorkSetProgress?
    var completionVerified = true

    var body: some View {
        Group {
            if feedback.isPartial, let fraction = progress?.completionFraction {
                ZStack {
                    Circle().stroke(AppTheme.line, lineWidth: 2)
                    Circle().trim(from: 0, to: fraction)
                        .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }.frame(width: 23, height: 23)
            } else if feedback.tone == .green && completionVerified {
                Circle().stroke(color, lineWidth: 1.6)
                    .overlay {
                        Path { path in
                            path.move(to: CGPoint(x: 7, y: 12))
                            path.addLine(to: CGPoint(x: 11, y: 16))
                            path.addLine(to: CGPoint(x: 18, y: 8))
                        }.stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    }.frame(width: 24, height: 24)
            } else if feedback.tone == .amber && !feedback.isPartial {
                Circle().stroke(color, lineWidth: 1.5)
                    .overlay {
                        Path { path in
                            path.move(to: CGPoint(x: 12, y: 6))
                            path.addLine(to: CGPoint(x: 12, y: 12))
                            path.addLine(to: CGPoint(x: 17, y: 12))
                        }.stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    }.frame(width: 23, height: 23)
            } else {
                Image(systemName: symbol).font(.system(size: 25, weight: .ultraLight))
                    .foregroundStyle(color)
            }
        }.frame(width: 30, height: 30)
    }

    private var symbol: String {
        if feedback.tone == .green && !completionVerified { return "doc.text" }
        if feedback.isPartial { return "circle.lefthalf.filled" }
        switch feedback.tone {
        case .green: return "checkmark.circle"
        case .purple: return "play.circle"
        case .gray: return "forward.end.circle"
        case .amber: return "clock"
        case .none: return "questionmark.circle"
        }
    }

    private var color: Color {
        if feedback.isPartial { return Color(red: 0.608, green: 0.396, blue: 0.051) }
        if feedback.tone == .green && completionVerified { return Color(red: 0.031, green: 0.49, blue: 0.314) }
        if feedback.tone == .amber { return Color(red: 0.486, green: 0.537, blue: 0.51) }
        if feedback.tone == .green { return AppTheme.secondaryText }
        return feedback.color
    }
}

private struct AddScheduledWorkoutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let templates: [WorkoutTemplate]

    @State private var selectedTemplateID: UUID?
    @State private var selectedDate = Date.now.startOfDay
    @State private var errorMessage: String?

    private var availableTemplates: [WorkoutTemplate] {
        templates.filter { !$0.isOneOff }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SprintContextHeader(
                        eyebrow: "日程加练",
                        title: "从专项模板安排",
                        subtitle: "选好模板与日期即可加入训练日程",
                        trailingSymbol: "calendar.badge.plus"
                    )
                    SprintFormSection(title: "训练计划") {
                        if availableTemplates.isEmpty {
                            Text("请先在“我的 → 动作”创建一个专项模板。")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.secondaryText)
                                .padding(16)
                        } else {
                            HStack(spacing: 12) {
                                SprintIconBadge(systemName: "dumbbell", size: 32, tone: .surface, iconColor: AppTheme.ink)
                                Text("选择计划").font(.subheadline)
                                Spacer(minLength: 12)
                                Picker("选择计划", selection: $selectedTemplateID) {
                                    ForEach(availableTemplates) { template in
                                        Text(template.name).tag(Optional(template.id))
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .frame(minHeight: 54)
                        }
                    }

                    SprintFormSection(title: "训练日期") {
                        HStack(spacing: 12) {
                            SprintIconBadge(systemName: "calendar", size: 32, tone: .surface)
                            DatePicker(
                                "日期",
                                selection: $selectedDate,
                                in: Date.now.addingDays(-7)...Date.now.addingDays(90),
                                displayedComponents: .date
                            )
                            .datePickerStyle(.compact)
                            .font(.subheadline)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .frame(minHeight: 54)
                    }

                    Button { addSchedule() } label: {
                        SprintActionButtonLabel(title: "添加", icon: "plus")
                    }
                    .buttonStyle(SprintActionButtonStyle())
                    .disabled(selectedTemplateID == nil)
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 18)
            }
            .sprintPage()
            .navigationTitle("临时加练")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onAppear {
                selectedTemplateID = selectedTemplateID ?? availableTemplates.first?.id
            }
            .alert("无法添加", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "未知错误")
            }
        }
    }

    private func addSchedule() {
        guard let template = availableTemplates.first(where: { $0.id == selectedTemplateID }) else { return }
        do {
            _ = try ScheduleService.addManual(template: template, on: selectedDate, in: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct RescheduleWorkoutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Query(sort: \ScheduledWorkout.plannedDate) private var schedules: [ScheduledWorkout]
    @Query private var sessions: [WorkoutSession]
    @Query private var jumpRopeEntries: [JumpRopeEntry]
    @Query private var programWorkoutLinks: [ProgramWorkoutLink]
    @Query private var programRevisions: [TrainingProgramRevision]

    let schedule: ScheduledWorkout
    let validate: ((Date) throws -> Void)?
    let onSave: ((Date) throws -> Void)?
    let onSwapSaved: (() -> Void)?
    let minimumDate: Date?
    let resultDestination: String

    @State private var selectedDate: Date
    @State private var anchorWeekMonday: String
    @State private var displayedMonth: String
    @State private var showsFullMonth = false
    @State private var isSwapIntent = false
    @State private var cachedValidationMessage: String?
    @State private var cachedSwapPreview: ScheduleSwapPreview?
    @State private var activeSwapPreview: ScheduleSwapPreview?
    @State private var errorMessage: String?
    @State private var showPreview = false
    @State private var confirmationDetent = RescheduleWorkoutView.compactConfirmation

    private static let compactConfirmation = PresentationDetent.height(390)

    private var scheduleSymbol: String {
        if let cardio = CardioWorkoutPresentation.plan(schedule) { return cardio.symbolName }
        if schedule.jumpRopePlan != nil || schedule.templateName.contains("跳绳") { return "figure.jumprope" }
        return TrainingWorkoutPresentation.upcoming(schedule).symbolName
    }

    private var isSourceCardio: Bool {
        if CardioWorkoutPresentation.plan(schedule) != nil || schedule.jumpRopePlan != nil { return true }
        let cardioIDs = TrainingDateMenuService.cardioScheduleIDs(
            schedules: schedules, links: programWorkoutLinks, revisions: programRevisions
        )
        return cardioIDs.contains(schedule.id)
    }

    private var usesCompactConfirmation: Bool {
        showPreview && !dynamicTypeSize.isAccessibilitySize
    }

    private var dateRange: ClosedRange<Date> {
        let lower = minimumDate ?? Date.now.addingDays(-7)
        let upper = max(lower, Date.now.addingDays(90))
        return lower...upper
    }

    private var lowerLocalDay: String { TrainingLocalDate.key(dateRange.lowerBound) }
    private var upperLocalDay: String { TrainingLocalDate.key(dateRange.upperBound) }
    private var selectedLocalDay: String { TrainingLocalDate.key(selectedDate) }
    private var todayLocalDay: String { TrainingLocalDate.key(Date.now) }
    private var originalLocalDay: String { TrainingScheduleDate.localDay(schedule) }

    init(schedule: ScheduledWorkout, minimumDate: Date? = nil, resultDestination: String = "当前训练菜单",
         validate: ((Date) throws -> Void)? = nil,
         onSave: ((Date) throws -> Void)? = nil,
         onSwapSaved: (() -> Void)? = nil) {
        self.schedule = schedule
        self.validate = validate
        self.onSave = onSave
        self.onSwapSaved = onSwapSaved
        self.minimumDate = minimumDate
        self.resultDestination = resultDestination
        let originalDate = TrainingScheduleDate.displayDate(schedule)
        let lower = minimumDate ?? Date.now.addingDays(-7)
        let upper = max(lower, Date.now.addingDays(90))
        let clamped = min(max(originalDate, lower), upper)
        let clampedKey = TrainingLocalDate.key(clamped)
        _selectedDate = State(initialValue: clamped)
        _anchorWeekMonday = State(initialValue: RescheduleCalendarWindow.mondayOfWeek(containing: clampedKey))
        _displayedMonth = State(initialValue: TrainingScheduleMonth.key(clamped))
    }

    private func buildTwoWeeks() -> RescheduleCalendarWindow {
        RescheduleCalendarWindow.buildTwoWeeks(
            anchorMondayLocalDay: anchorWeekMonday,
            sourceSchedule: schedule,
            selectedLocalDay: selectedLocalDay,
            lowerLocalDay: lowerLocalDay,
            upperLocalDay: upperLocalDay,
            todayLocalDay: todayLocalDay,
            checksStrictConflicts: validate != nil,
            schedules: schedules,
            sessions: sessions,
            jumpRopeEntries: jumpRopeEntries,
            links: programWorkoutLinks,
            revisions: programRevisions
        )
    }

    private func buildMonth(_ monthKey: String) -> RescheduleCalendarMonth {
        RescheduleCalendarMonth.build(
            monthKey: monthKey,
            sourceSchedule: schedule,
            selectedLocalDay: selectedLocalDay,
            lowerLocalDay: lowerLocalDay,
            upperLocalDay: upperLocalDay,
            todayLocalDay: todayLocalDay,
            checksStrictConflicts: validate != nil,
            schedules: schedules,
            sessions: sessions,
            jumpRopeEntries: jumpRopeEntries,
            links: programWorkoutLinks,
            revisions: programRevisions
        )
    }

    private func buildSingleCell(_ localDay: String) -> RescheduleDayCell? {
        RescheduleCalendarMonth.buildCells(
            for: [localDay],
            sourceSchedule: schedule,
            selectedLocalDay: selectedLocalDay,
            lowerLocalDay: lowerLocalDay,
            upperLocalDay: upperLocalDay,
            todayLocalDay: todayLocalDay,
            checksStrictConflicts: validate != nil,
            schedules: schedules,
            sessions: sessions,
            jumpRopeEntries: jumpRopeEntries,
            links: programWorkoutLinks,
            revisions: programRevisions
        ).first
    }

    private struct CalendarDayButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
        }
    }

    private static let cardioDotColor = Color(red: 0.549, green: 0.722, blue: 0.0)

    var body: some View {
        NavigationStack {
            let originalDate = TrainingScheduleDate.displayDate(schedule)
            let twoWeeks = buildTwoWeeks()
            let fullMonth = showsFullMonth ? buildMonth(displayedMonth) : nil
            let visibleCells = fullMonth?.cells ?? twoWeeks.allCells
            let selectedCell = visibleCells.first(where: { $0.localDay == selectedLocalDay }) ?? buildSingleCell(selectedLocalDay)
            let sourceCell = visibleCells.first(where: { $0.localDay == originalLocalDay }) ?? buildSingleCell(originalLocalDay)
            let isEffectiveSwap = isSwapIntent && cachedSwapPreview != nil
            let hasMovedAway: Bool = {
                guard let selectedCell, !selectedCell.isOriginalDay, selectedCell.isSelectable else { return false }
                if isEffectiveSwap { return true }
                return !selectedCell.occupancy.isConflict && (onSave == nil || cachedValidationMessage == nil)
            }()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    currentWorkoutHeader(originalDate: originalDate)

                    calendarSection(
                        twoWeeks: twoWeeks,
                        fullMonth: fullMonth,
                        hasMovedAway: hasMovedAway,
                        isEffectiveSwap: isEffectiveSwap
                    )

                    if let selectedCell {
                        targetDayComparisonCard(
                            selectedCell: selectedCell,
                            sourceCell: sourceCell,
                            originalDate: originalDate,
                            isEffectiveSwap: isEffectiveSwap
                        )
                    }
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomActionBar(selectedCell: selectedCell, isEffectiveSwap: isEffectiveSwap)
            }
            .sprintPage()
            .navigationTitle("调整训练日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(showsFullMonth ? "两周" : "整月") {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            showsFullMonth.toggle()
                            if showsFullMonth {
                                displayedMonth = TrainingScheduleMonth.key(selectedDate)
                            } else {
                                anchorWeekMonday = RescheduleCalendarWindow.mondayOfWeek(containing: selectedLocalDay)
                            }
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .accessibilityIdentifier("计划管理-切换视图")
                }
            }
            .onAppear { refreshValidation() }
            .onChange(of: selectedDate) { _, _ in
                isSwapIntent = false
                refreshValidation()
            }
            .navigationDestination(isPresented: $showPreview) {
                if let swapPreview = activeSwapPreview {
                    swapConfirmation(swapPreview)
                } else {
                    confirmation
                }
            }
            .alert("无法改期", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "未知错误")
            }
        }
        .presentationDetents(usesCompactConfirmation ? [Self.compactConfirmation, .large] : [.large], selection: Binding(
            get: { usesCompactConfirmation ? confirmationDetent : .large },
            set: { if usesCompactConfirmation { confirmationDetent = $0 } }
        ))
        .presentationDragIndicator(.visible)
        .presentationContentInteraction(.scrolls)
    }

    private func selectDateInstantly(_ date: Date, syncWindow: Bool = false) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            selectedDate = date
            if syncWindow {
                let dayKey = TrainingLocalDate.key(date)
                anchorWeekMonday = RescheduleCalendarWindow.mondayOfWeek(containing: dayKey)
                displayedMonth = TrainingScheduleMonth.key(date)
            }
        }
    }

    private func currentWorkoutHeader(originalDate: Date) -> some View {
        let dayText = originalDate.formatted(.dateTime.month().day().weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(dayText) · \(isSourceCardio ? "有氧" : "力量")")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(AppTheme.secondaryText)
                Text(schedule.templateName)
                    .font(.title2.bold())
                    .tracking(-0.4)
                    .foregroundStyle(AppTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            SprintIconBadge(systemName: scheduleSymbol, size: 44, tone: .lime)
        }
    }

    private func calendarSection(
        twoWeeks: RescheduleCalendarWindow,
        fullMonth: RescheduleCalendarMonth?,
        hasMovedAway: Bool,
        isEffectiveSwap: Bool
    ) -> some View {
        let canPrev = fullMonth?.canGoPreviousMonth ?? twoWeeks.canGoPrevious
        let canNext = fullMonth?.canGoNextMonth ?? twoWeeks.canGoNext
        let title = fullMonth?.title ?? twoWeeks.title

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Button {
                    if showsFullMonth {
                        if let prev = TrainingScheduleMonth.shifted(displayedMonth, by: -1) {
                            displayedMonth = prev
                        }
                    } else {
                        anchorWeekMonday = twoWeeks.previousAnchorMonday
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(canPrev ? AppTheme.ink : AppTheme.secondaryText.opacity(0.32))
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canPrev)
                .accessibilityLabel(showsFullMonth ? "上个月" : "前两周")
                .accessibilityIdentifier("计划管理-上个月")

                Spacer(minLength: 0)

                Text(title)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.ink)
                    .accessibilityIdentifier("计划管理-当前月份")

                Spacer(minLength: 0)

                Button {
                    if showsFullMonth {
                        if let next = TrainingScheduleMonth.shifted(displayedMonth, by: 1) {
                            displayedMonth = next
                        }
                    } else {
                        anchorWeekMonday = twoWeeks.nextAnchorMonday
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(canNext ? AppTheme.ink : AppTheme.secondaryText.opacity(0.32))
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canNext)
                .accessibilityLabel(showsFullMonth ? "下个月" : "后两周")
                .accessibilityIdentifier("计划管理-下个月")
            }

            VStack(spacing: 8) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                    ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { label in
                        Text(label)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppTheme.secondaryText.opacity(0.75))
                            .frame(maxWidth: .infinity)
                    }
                }

                if let fullMonth {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 8) {
                        ForEach(0..<fullMonth.leadingEmptySlots, id: \.self) { _ in
                            Color.clear.frame(height: 50)
                        }
                        ForEach(fullMonth.cells) { cell in
                            calendarDayCell(
                                cell,
                                compact: true,
                                hasMovedAway: hasMovedAway,
                                isEffectiveSwap: isEffectiveSwap
                            )
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        ForEach(Array(twoWeeks.weeks.enumerated()), id: \.element.id) { index, week in
                            if index > 0 {
                                Rectangle()
                                    .fill(AppTheme.line.opacity(0.7))
                                    .frame(height: 0.5)
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                Text(week.label)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(AppTheme.secondaryText.opacity(0.75))
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                                    ForEach(week.cells) { cell in
                                        calendarDayCell(
                                            cell,
                                            compact: false,
                                            hasMovedAway: hasMovedAway,
                                            isEffectiveSwap: isEffectiveSwap
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)

            HStack(spacing: 14) {
                legendDot(color: AppTheme.ink, text: "力量")
                legendDot(color: Self.cardioDotColor, text: "有氧")
                Text("留白 空档")
                Spacer(minLength: 0)
                Text("✓ 已完成")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.completedGreen)
            }
            .font(.caption)
            .foregroundStyle(AppTheme.secondaryText.opacity(0.85))
            .padding(.top, 4)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("计划管理-新日期")
    }

    private func calendarDayCell(
        _ cell: RescheduleDayCell,
        compact: Bool,
        hasMovedAway: Bool,
        isEffectiveSwap: Bool
    ) -> some View {
        let isConflictSelected = cell.isSelected && cell.occupancy.isConflict && !isEffectiveSwap
        let circleSize: CGFloat = compact ? 32 : 36

        let numberColor: Color = {
            if isConflictSelected { return .white }
            if cell.isSelected { return AppTheme.ink }
            if !cell.isSelectable { return AppTheme.secondaryText.opacity(0.42) }
            if cell.occupancy.isConflict { return AppTheme.orange }
            return AppTheme.ink
        }()

        return Button {
            selectDateInstantly(cell.date)
        } label: {
            VStack(spacing: compact ? 3 : 5) {
                Text("\(cell.dayNumber)")
                    .font(.subheadline.weight(cell.isSelected || cell.isOriginalDay ? .bold : .semibold))
                    .monospacedDigit()
                    .foregroundStyle(numberColor)
                    .frame(width: circleSize, height: circleSize)
                    .background {
                        if isConflictSelected {
                            Circle().fill(AppTheme.orange)
                        } else if cell.isSelected {
                            Circle().fill(AppTheme.accent)
                        }
                    }
                    .overlay {
                        if cell.isOriginalDay && !cell.isSelected {
                            Circle().strokeBorder(AppTheme.ink, lineWidth: 1.5)
                        }
                    }

                cellSublabel(
                    cell,
                    isConflictSelected: isConflictSelected,
                    hasMovedAway: hasMovedAway,
                    isEffectiveSwap: isEffectiveSwap
                )
                .frame(height: 15)
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 50 : 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(CalendarDayButtonStyle())
        .transaction { $0.animation = nil }
        .disabled(!cell.isSelectable)
        .accessibilityLabel(cell.accessibilitySummary)
        .accessibilityAddTraits(cell.isSelected ? .isSelected : [])
        .accessibilityIdentifier("计划管理-日期-" + cell.localDay)
    }

    @ViewBuilder
    private func cellSublabel(
        _ cell: RescheduleDayCell,
        isConflictSelected: Bool,
        hasMovedAway: Bool,
        isEffectiveSwap: Bool
    ) -> some View {
        if cell.isSelected {
            let text: String = {
                if isConflictSelected { return "冲突" }
                if cell.isOriginalDay { return "原日" }
                if isEffectiveSwap { return "互换" }
                if let primary = cell.primaryOtherItem { return primary.shortBadge + "+" }
                return "移入"
            }()
            Text(text)
                .font(.caption2.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(isConflictSelected ? AppTheme.orange : AppTheme.ink)
        } else if cell.isOriginalDay {
            Text(hasMovedAway ? "移出" : "原日")
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(AppTheme.secondaryText)
        } else if cell.showsCompletedCheck, let badge = cell.primaryOtherItem?.shortBadge {
            HStack(spacing: 1) {
                Text(badge)
                    .foregroundStyle(AppTheme.secondaryText.opacity(cell.isSelectable ? 0.8 : 0.65))
                Text("✓")
                    .foregroundStyle(AppTheme.completedGreen)
            }
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        } else if cell.occupancy.isConflict {
            Text("冲突")
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(AppTheme.orange)
        } else if let primary = cell.primaryOtherItem {
            let label = cell.otherItems.count > 1 ? primary.shortBadge + "+" : primary.shortBadge
            HStack(spacing: 3) {
                if cell.isSelectable {
                    Circle()
                        .fill(primary.isCardio ? Self.cardioDotColor : AppTheme.ink)
                        .frame(width: 4, height: 4)
                }
                Text(label)
                    .foregroundStyle(
                        !cell.isSelectable
                            ? AppTheme.secondaryText.opacity(0.65)
                            : (primary.isCardio ? AppTheme.secondaryText : AppTheme.ink)
                    )
            }
            .font(.caption2.weight(primary.isCardio || !cell.isSelectable ? .medium : .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        } else {
            Color.clear
        }
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(text)
        }
    }

    @ViewBuilder
    private func targetDayComparisonCard(
        selectedCell: RescheduleDayCell,
        sourceCell: RescheduleDayCell?,
        originalDate: Date,
        isEffectiveSwap: Bool
    ) -> some View {
        let isUnchangedOriginalDay = selectedCell.isOriginalDay
            && !selectedCell.occupancy.isConflict
            && (cachedValidationMessage == nil || cachedValidationMessage == "请选择与原来不同的日期。")
        let isConflict = !isUnchangedOriginalDay
            && !isEffectiveSwap
            && ((onSave != nil && cachedValidationMessage != nil) || selectedCell.occupancy.isConflict)
        let canSwap = cachedSwapPreview != nil

        if isUnchangedOriginalDay {
            let dayHeader = selectedCell.date.formatted(.dateTime.month().day().weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
            HStack {
                Text(dayHeader)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                Spacer()
                Text("当前所在日期")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .cardSurface(padding: 16)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("计划管理-目标日详情")
        } else if isConflict {
            let dayHeader = selectedCell.date.formatted(.dateTime.month().day().weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(dayHeader)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                    Spacer(minLength: 4)
                    Text("日期冲突")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.orange)
                }

                if !selectedCell.otherItems.isEmpty {
                    ForEach(selectedCell.otherItems) { item in
                        HStack(spacing: 10) {
                            SprintIconBadge(
                                systemName: item.symbolName,
                                size: 30,
                                tone: item.isCardio ? .lime : .ink
                            )
                            Text(item.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(AppTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Text(item.status.label)
                                .font(.caption)
                                .foregroundStyle(item.status == .completed ? AppTheme.completedGreen : AppTheme.secondaryText)
                        }
                    }
                }

                if onSave != nil, let validationMessage = cachedValidationMessage {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(AppTheme.orange).padding(.top, 2)
                            .accessibilityHidden(true)
                        Text(validationMessage)
                            .font(.caption.weight(.medium)).foregroundStyle(AppTheme.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityIdentifier("计划管理-日期冲突")
                }

                if canSwap, let peer = selectedCell.primaryOtherItem {
                    Button {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) { isSwapIntent = true }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.caption.weight(.semibold))
                            Text("改为与 \(shortMonthDay(selectedCell.date))「\(peer.shortBadge)」互换")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(AppTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(AppTheme.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(CalendarDayButtonStyle())
                    .accessibilityIdentifier("计划管理-切换互换")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 16)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("计划管理-目标日详情")
        } else {
            let stacked = dynamicTypeSize.isAccessibilitySize
            let columnLayout = stacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 14))

            let sourceTitle = TrainingWorkoutPresentation.title(schedule.templateName)
            let remainingOnSource = (sourceCell?.otherItems ?? []).map(\.title)
            let leftAfterText: String = {
                if isEffectiveSwap, let swap = cachedSwapPreview {
                    return swap.second.title
                }
                if remainingOnSource.isEmpty { return "空档" }
                return remainingOnSource.joined(separator: "、")
            }()
            let rightAfterText: String = {
                if isEffectiveSwap { return sourceTitle }
                if selectedCell.otherItems.isEmpty { return sourceTitle }
                let existing = selectedCell.otherItems.map(\.title).joined(separator: "、")
                return "\(existing) + \(sourceTitle)"
            }()
            let statusText: String = {
                if isEffectiveSwap { return "互换两天" }
                if selectedCell.otherItems.isEmpty { return "移入空档" }
                return "同日 \(selectedCell.otherItems.count + 1) 项"
            }()

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(canSwap
                        ? (isEffectiveSwap ? "互换结果" : "调整结果 · \(statusText)")
                        : (isEffectiveSwap ? "互换结果" : "调整结果"))
                        .font(AppTheme.Typography.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                    Spacer(minLength: 4)
                    if canSwap {
                        Button {
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) { isSwapIntent.toggle() }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.left.arrow.right")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(isEffectiveSwap ? (selectedCell.occupancy.isConflict ? "取消互换" : "改同日") : "改为互换")
                                    .font(AppTheme.Typography.caption.weight(.semibold))
                            }
                            .foregroundStyle(AppTheme.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(AppTheme.background, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("计划管理-切换互换")
                    } else {
                        Text(statusText)
                            .font(AppTheme.Typography.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.ink)
                    }
                }

                columnLayout {
                    comparisonColumn(
                        date: originalDate,
                        afterTitle: leftAfterText,
                        afterMuted: !isEffectiveSwap && remainingOnSource.isEmpty
                    )

                    directionBadge(isSwap: isEffectiveSwap, vertical: stacked)
                        .accessibilityHidden(true)

                    comparisonColumn(
                        date: selectedCell.date,
                        afterTitle: rightAfterText,
                        afterMuted: false
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 16)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("计划管理-目标日详情")
        }
    }

    private func comparisonColumn(
        date: Date,
        afterTitle: String,
        afterMuted: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(shortMonthDay(date))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(AppTheme.ink)
                Text(shortWeekday(date))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            Text(afterTitle)
                .font(.subheadline.weight(afterMuted ? .medium : .semibold))
                .foregroundStyle(afterMuted ? AppTheme.secondaryText : AppTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func directionBadge(isSwap: Bool, vertical: Bool) -> some View {
        let icon: String = isSwap
            ? (vertical ? "arrow.up.arrow.down" : "arrow.left.arrow.right")
            : (vertical ? "arrow.down" : "arrow.right")
        return Image(systemName: icon)
            .font(.caption.weight(.bold))
            .foregroundStyle(AppTheme.accent)
            .frame(width: 28, height: 28)
            .background(AppTheme.ink, in: Circle())
    }

    private func bottomActionBar(selectedCell: RescheduleDayCell?, isEffectiveSwap: Bool) -> some View {
        let canProceed: Bool = {
            if isEffectiveSwap { return cachedSwapPreview != nil }
            return onSave == nil || cachedValidationMessage == nil
        }()
        let title: String = {
            if isEffectiveSwap, let cell = selectedCell {
                return "互换到 \(shortMonthDay(cell.date))"
            }
            if onSave == nil { return "保存" }
            if canProceed, let cell = selectedCell, !cell.isOriginalDay {
                return "移到 \(shortMonthDay(cell.date))"
            }
            return "预览"
        }()

        return Button(title) {
            if isEffectiveSwap {
                previewSwap()
            } else if onSave == nil {
                save()
            } else {
                preview()
            }
        }
        .buttonStyle(SprintPrimaryButtonStyle())
        .disabled(!canProceed)
        .accessibilityIdentifier("计划管理-预览改期")
        .padding(.horizontal, AppTheme.pageMargin)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(AppTheme.background)
    }

    private func shortMonthDay(_ date: Date) -> String {
        date.formatted(.dateTime.month(.defaultDigits).day())
    }

    private func shortWeekday(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
    }

    private func refreshValidation() {
        if let validate {
            do {
                try validate(selectedDate)
                cachedValidationMessage = nil
            } catch {
                cachedValidationMessage = error.localizedDescription
            }
        } else {
            cachedValidationMessage = nil
        }

        guard onSave != nil,
              schedule.status == .planned,
              originalLocalDay >= todayLocalDay,
              selectedLocalDay != originalLocalDay,
              let cell = buildSingleCell(selectedLocalDay),
              let peerID = cell.singleSwappableScheduleID,
              let preview = try? ScheduleService.previewSwap(firstID: schedule.id, secondID: peerID, in: modelContext) else {
            cachedSwapPreview = nil
            return
        }
        cachedSwapPreview = preview
    }

    private var confirmation: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        SprintIconBadge(systemName: scheduleSymbol, size: 40, tone: .lime)
                        Text(schedule.templateName)
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    Rectangle().fill(AppTheme.line).frame(height: 0.5)
                    LabeledContent("原日期") {
                        Text(TrainingScheduleDate.displayDate(schedule), format: .dateTime.month().day().weekday())
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("计划管理-原日期")
                    LabeledContent("新日期") {
                        Text(selectedDate, format: .dateTime.month().day().weekday())
                            .fontWeight(.semibold)
                            .foregroundStyle(AppTheme.ink)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("计划管理-新日期预览")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface(padding: 16)

                Button("确认改期") { save() }
                    .buttonStyle(SprintPrimaryButtonStyle())
                    .accessibilityIdentifier("计划管理-确认改期")
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.vertical, 16)
        }
        .sprintPage()
        .navigationTitle("确认改期").navigationBarTitleDisplayMode(.inline)
    }

    private func swapConfirmation(_ preview: ScheduleSwapPreview) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        let firstDate = TrainingLocalDate.date(preview.first.localDay) ?? TrainingScheduleDate.displayDate(schedule)
        let secondDate = TrainingLocalDate.date(preview.second.localDay) ?? selectedDate

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                layout {
                    comparisonColumn(date: firstDate, afterTitle: preview.second.title, afterMuted: false)
                    directionBadge(isSwap: true, vertical: stacked).accessibilityHidden(true)
                    comparisonColumn(date: secondDate, afterTitle: preview.first.title, afterMuted: false)
                }
                .cardSurface(padding: 16)

                Button("确认互换") { commitSwap(preview) }
                    .buttonStyle(SprintPrimaryButtonStyle())
                    .accessibilityIdentifier("计划管理-确认互换")
            }
            .padding(.horizontal, AppTheme.pageMargin)
            .padding(.vertical, 16)
        }
        .sprintPage()
        .navigationTitle("互换预览").navigationBarTitleDisplayMode(.inline)
    }

    private func preview() {
        do {
            try validate?(selectedDate)
            activeSwapPreview = nil
            confirmationDetent = Self.compactConfirmation
            showPreview = true
        } catch { errorMessage = error.localizedDescription }
    }

    private func previewSwap() {
        guard let cached = cachedSwapPreview else { return }
        do {
            let fresh = try ScheduleService.previewSwap(firstID: cached.first.id, secondID: cached.second.id, in: modelContext)
            cachedSwapPreview = fresh
            activeSwapPreview = fresh
            confirmationDetent = Self.compactConfirmation
            showPreview = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        do {
            if let onSave { try onSave(selectedDate) }
            else { try ScheduleService.reschedule(schedule, to: selectedDate, in: modelContext) }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func commitSwap(_ preview: ScheduleSwapPreview) {
        do {
            try ScheduleService.swap(preview, in: modelContext)
            onSwapSaved?()
            dismiss()
        } catch {
            activeSwapPreview = nil
            showPreview = false
            errorMessage = error.localizedDescription
        }
    }
}

struct EarlyExecutionStartRequest: Identifiable {
    let id = UUID()
    let schedule: ScheduledWorkout
    let plan: EarlyExecutionShiftPlan
}

struct EarlyExecutionShiftBanner: View {
    let plan: EarlyExecutionShiftPlan

    private func formattedDay(_ key: String) -> String {
        guard let date = TrainingLocalDate.date(key) else { return key }
        return date.formatted(.dateTime.month().day().weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("提前到今天执行", systemImage: "calendar.badge.clock")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.ink)
            VStack(alignment: .leading, spacing: 4) {
                Text(plan.targetTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("原计划 \(formattedDay(plan.originalLocalDay)) → 移至今天（\(formattedDay(plan.targetLocalDay))）")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !plan.shiftedItems.isEmpty {
                Rectangle().fill(AppTheme.line).frame(height: 0.5)
                VStack(alignment: .leading, spacing: 6) {
                    Text("以下未开始计划将顺延")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                    ForEach(plan.shiftedItems) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("\(formattedDay(item.fromLocalDay)) → \(formattedDay(item.toLocalDay))")
                                .font(.caption2)
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("提前训练-顺延项-" + item.scheduleID.uuidString)
                    }
                }
            } else {
                Text("无其他待练安排受影响。")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCardSurface(padding: 14)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("提前训练-顺延预览")
    }
}

struct EarlyExecutionStartSheet: View {
    let plan: EarlyExecutionShiftPlan
    var confirmTitle: String = "确认并开始训练"
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    EarlyExecutionShiftBanner(plan: plan)
                    Text("完成本次训练后生效，放弃则保持原排期。")
                        .font(AppTheme.Typography.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(confirmTitle) {
                        dismiss()
                        onConfirm()
                    }
                    .buttonStyle(SprintPrimaryButtonStyle())
                    .accessibilityIdentifier("提前训练-确认开始")
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 18)
            }
            .sprintPage()
            .navigationTitle("提前到今天开练")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .accessibilityIdentifier("提前训练-取消")
                }
            }
        }
        .tint(AppTheme.ink)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
