import SwiftData
import SwiftUI

struct CardioWorkoutRecordSheet: View {
    let schedule: ScheduledWorkout
    var editingSessionID: UUID? = nil
    var allowEarlyCompletionToToday: Bool = false
    var onEarlyCompleted: (() -> Void)? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = ""
    @State private var level = ""
    @State private var error: String?
    @State private var earlyShiftPlan: EarlyExecutionShiftPlan?
    private enum Field: Hashable { case minutes, level }
    @FocusState private var focused: Field?

    private var seconds: Int? {
        guard let value = number(minutes), value > 0, value <= 1_440 else { return nil }
        let seconds = Int((value * 60).rounded())
        return seconds > 0 ? seconds : nil
    }
    private var parsedLevel: Double? { number(level) }
    private var valid: Bool {
        seconds != nil && (level.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedLevel.map { $0 >= 0 } == true)
    }
    private func number(_ text: String) -> Double? {
        TrainingNumericInput.parseDecimal(text)
    }
    var body: some View {
        let summary = CardioWorkoutPresentation.plan(schedule)
        let name = schedule.planSnapshot.first?.displayName
            ?? TrainingWorkoutPresentation.upcoming(schedule.templateName).title
        NavigationStack {
            TrainingRecordLayout(name: name,
                date: earlyShiftPlan != nil ? .now : TrainingScheduleDate.displayDate(schedule),
                symbol: summary?.symbolName ?? "figure.indoor.cycle") {
                if let earlyShiftPlan {
                    EarlyExecutionShiftBanner(plan: earlyShiftPlan)
                }
                TextField("输入分钟数", text: $minutes).keyboardType(.decimalPad)
                    .focused($focused, equals: .minutes).accessibilityIdentifier("有氧-实际分钟")
                    .accessibilityLabel("实际时长（分钟）")
                    .trainingEntryField(label: "实际时长（分钟）")
                if schedule.planSnapshot.first?.exerciseID != CardioWorkoutService.outdoorCyclingID {
                    TextField("可留空", text: $level).keyboardType(.decimalPad)
                        .focused($focused, equals: .level).accessibilityIdentifier("有氧-Level")
                        .accessibilityLabel("阻力档位（选填）")
                        .trainingEntryField(label: "阻力档位（选填）")
                }
            } footer: {
                if let error { Text(error).foregroundStyle(.red).accessibilityIdentifier("有氧-错误") }
                Button(earlyShiftPlan != nil ? "改到今天并保存记录" : "保存记录") { save() }
                    .buttonStyle(SprintPrimaryButtonStyle())
                    .disabled(!valid).accessibilityIdentifier("有氧-保存实际")
            }
                .navigationTitle(editingSessionID == nil ? (earlyShiftPlan != nil ? "提前记录有氧" : "记录有氧") : "修改有氧记录")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer(); Button("完成") { focused = nil }.accessibilityIdentifier("有氧-收起键盘")
                    }
                }
                .onAppear {
                    loadActual()
                    loadEarlyShiftPreview()
                }
        }.tint(AppTheme.ink)
    }
    private func loadEarlyShiftPreview() {
        guard allowEarlyCompletionToToday, editingSessionID == nil else {
            earlyShiftPlan = nil
            return
        }
        do {
            earlyShiftPlan = try ScheduleService.previewEarlyExecutionShift(for: schedule, in: context)
        } catch {
            self.error = error.localizedDescription
        }
    }
    private func loadActual() {
        guard let id = editingSessionID else { return }
        do {
            var sessionRequest = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.id == id })
            sessionRequest.fetchLimit = 1
            guard let session = try context.fetch(sessionRequest).first,
                  let summary = CardioWorkoutPresentation.actual(
                    session,
                    exercises: try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.sessionID == id })),
                    logs: try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate { $0.sessionID == id }))
                  ) else { return }
            if let seconds = summary.durationSeconds { minutes = TrainingFormatters.weight(Double(seconds) / 60) }
            level = summary.level.map { TrainingFormatters.weight($0) } ?? ""
        } catch { self.error = error.localizedDescription }
    }
    private func save() {
        guard valid, let seconds else { return }
        do {
            try CardioWorkoutService.record(schedule: schedule, seconds: seconds, level: parsedLevel,
                editingSessionID: editingSessionID, allowEarlyCompletionToToday: allowEarlyCompletionToToday, in: context)
            if earlyShiftPlan != nil {
                onEarlyCompleted?()
            }
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct CardioWorkoutSummaryView: View {
    let sessionID: UUID
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var sessions: [WorkoutSession]
    @Query private var exercises: [SessionExercise]
    @Query private var logs: [SetLog]
    @Query private var schedules: [ScheduledWorkout]
    @State private var editing = false

    init(sessionID: UUID) {
        self.sessionID = sessionID
        let id = sessionID
        _sessions = Query(filter: #Predicate<WorkoutSession> { $0.id == id })
        _exercises = Query(filter: #Predicate<SessionExercise> { $0.sessionID == id })
        _logs = Query(filter: #Predicate<SetLog> { $0.sessionID == id })
    }
    var body: some View {
        Group {
            if let session = sessions.first, session.status == .completed,
               let summary = CardioWorkoutPresentation.actual(session, exercises: exercises, logs: logs) {
                let schedule = schedules.first { $0.id == session.scheduledWorkoutID }
                let dateText = TrainingHistoryDate.displayDate(session, schedule: schedule)
                    .formatted(.dateTime.year().month().day().weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        SprintContextHeader(
                            eyebrow: dateText,
                            eyebrowIcon: "calendar",
                            title: summary.title,
                            subtitle: "已完成",
                            trailingSymbol: summary.symbolName
                        )
                        VStack(alignment: .leading, spacing: 10) {
                            (dynamicTypeSize.isAccessibilitySize
                                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14))) {
                                HStack(alignment: .firstTextBaseline, spacing: 5) {
                                    Text(summary.durationValue).font(.title.bold()).monospacedDigit()
                                    Text(summary.durationUnit).font(.caption).foregroundStyle(AppTheme.secondaryText)
                                }
                                if let level = summary.level {
                                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                                        Text("Level").font(.caption).foregroundStyle(AppTheme.secondaryText)
                                        Text(TrainingFormatters.weight(level)).font(.title.bold()).monospacedDigit()
                                    }
                                }
                            }
                            .accessibilityElement(children: .ignore).accessibilityLabel(summary.label)
                            .accessibilityIdentifier("有氧-实际摘要")
                            if !session.notes.isEmpty {
                                Text(session.notes).font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .softCardSurface(padding: 18)
                        if let schedule {
                            Button { editing = true } label: {
                                HStack(spacing: 12) {
                                    SprintIconBadge(systemName: "pencil", size: 36, tone: .ink)
                                    Text("修改记录")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(AppTheme.ink)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.secondaryText)
                                        .accessibilityHidden(true)
                                }
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .borderedCardSurface(padding: 14)
                            .accessibilityIdentifier("有氧-修改记录")
                            .sheet(isPresented: $editing) { CardioWorkoutRecordSheet(schedule: schedule, editingSessionID: session.id) }
                        }
                    }
                    .padding(.horizontal, AppTheme.pageMargin)
                    .padding(.vertical, 18)
                }.sprintPage().buttonStyle(.plain)
            } else { ContentUnavailableView("未找到有氧记录", systemImage: "figure.indoor.cycle") }
        }.navigationTitle("训练总结").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }
}

struct AddCardioWorkoutSheet: View {
    let date: Date
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var exercises: [Exercise]
    @State private var exerciseID = CardioWorkoutService.outdoorCyclingID
    @State private var title = ""
    @State private var minutes = ""
    @State private var error: String?
    @State private var saving = false

    private var choices: [Exercise] {
        exercises.filter { !$0.isArchived && $0.id != CardioWorkoutService.outdoorCyclingID && $0.name != "户外骑行"
            && CardioWorkoutPresentation.symbol(name: $0.name, muscle: $0.muscleGroup, equipment: $0.equipment, unit: $0.volumeUnit) != nil }
            .sorted { $0.displayName < $1.displayName }
    }
    private var trimmedMinutes: String {
        minutes.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var seconds: Int? {
        guard let value = TrainingNumericInput.parseDecimal(minutes),
              value > 0, value <= 1440 else { return nil }
        let result = Int((value * 60).rounded())
        return result > 0 ? result : nil
    }
    private var selectedChoice: Exercise? {
        choices.first { $0.id == exerciseID }
    }
    private var selectedTitle: String {
        let custom = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { return custom }
        return selectedChoice?.displayName ?? "户外骑行"
    }
    private var selectedSymbol: String {
        if let selectedChoice,
           let sym = CardioWorkoutPresentation.symbol(name: selectedChoice.name, muscle: selectedChoice.muscleGroup,
               equipment: selectedChoice.equipment, unit: selectedChoice.volumeUnit) {
            return sym
        }
        return "figure.outdoor.cycle"
    }
    var body: some View {
        let dayLabel = date.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN")))
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 14) {
                        SprintIconBadge(systemName: selectedSymbol, size: 50, tone: .lime)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(selectedTitle)
                                .font(.headline)
                                .foregroundStyle(AppTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("添加至 \(dayLabel) · 有氧运动")
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .softCardSurface(padding: 16)

                    SprintFormSection(title: "运动项目") {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 12) {
                                SprintIconBadge(systemName: selectedSymbol, size: 32, tone: .surface, iconColor: AppTheme.ink)
                                Text("运动").font(.subheadline)
                                Spacer(minLength: 12)
                                Picker("运动", selection: $exerciseID) {
                                    Text("户外骑行").tag(CardioWorkoutService.outdoorCyclingID)
                                    ForEach(choices) { Text($0.displayName).tag($0.id) }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                            }
                            .frame(minHeight: 44)
                            .overlay(alignment: .bottom) { Rectangle().fill(AppTheme.line).frame(height: 0.5) }
                            HStack(spacing: 12) {
                                SprintIconBadge(systemName: "tag", size: 32, tone: .surface)
                                TextField("名称（选填）", text: $title)
                                    .trainingEntryField(label: "名称（选填）")
                            }
                            HStack(spacing: 12) {
                                SprintIconBadge(systemName: "clock", size: 32, tone: .surface)
                                TextField("计划时长（分钟，选填）", text: $minutes)
                                    .keyboardType(.decimalPad)
                                    .trainingEntryField(label: "计划时长（分钟，选填）")
                            }
                        }
                        .padding(16)
                    }
                    if let error {
                        Text(error)
                            .font(.caption).foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button { save() } label: {
                        SprintActionButtonLabel(title: "添加运动", icon: "plus")
                    }
                    .buttonStyle(SprintActionButtonStyle())
                    .disabled(saving || (!trimmedMinutes.isEmpty && seconds == nil))
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 18)
            }
            .scrollDismissesKeyboard(.interactively)
            .sprintPage()
            .navigationTitle("添加有氧").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { KeyboardDismissal.dismiss() }
                }
            }
        }
    }
    private func save() {
        KeyboardDismissal.dismiss()
        saving = true
        do {
            _ = try CardioWorkoutService.append(date: date, exerciseID: exerciseID, name: title, targetSeconds: seconds, in: context)
            dismiss()
        } catch { self.error = error.localizedDescription; saving = false }
    }
}
