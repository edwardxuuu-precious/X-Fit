import SwiftData
import SwiftUI

struct CardioWorkoutRecordSheet: View {
    let schedule: ScheduledWorkout
    var editingSessionID: UUID? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = ""
    @State private var level = ""
    @State private var error: String?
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
        guard let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")), value.isFinite else { return nil }
        return value
    }
    var body: some View {
        let summary = CardioWorkoutPresentation.plan(schedule)
        let name = schedule.planSnapshot.first?.displayName
            ?? TrainingWorkoutPresentation.upcoming(schedule.templateName).title
        NavigationStack {
            TrainingRecordLayout(name: name, date: TrainingScheduleDate.displayDate(schedule),
                symbol: summary?.symbolName ?? "figure.indoor.cycle") {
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
                Button { save() } label: { EditorialPrimary(title: "保存记录", icon: "checkmark") }
                    .disabled(!valid).accessibilityIdentifier("有氧-保存实际")
            }
                .navigationTitle(editingSessionID == nil ? "记录有氧" : "修改有氧记录")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer(); Button("完成") { focused = nil }.accessibilityIdentifier("有氧-收起键盘")
                    }
                }
                .onAppear { loadActual() }
        }.tint(AppTheme.ink)
    }
    private func loadActual() {
        guard let id = editingSessionID else { return }
        do {
            guard let session = try context.fetch(FetchDescriptor<WorkoutSession>()).first(where: { $0.id == id }),
                  let summary = CardioWorkoutPresentation.actual(session,
                    exercises: try context.fetch(FetchDescriptor<SessionExercise>()), logs: try context.fetch(FetchDescriptor<SetLog>())) else { return }
            if let seconds = summary.durationSeconds { minutes = TrainingFormatters.weight(Double(seconds) / 60) }
            level = summary.level.map { TrainingFormatters.weight($0) } ?? ""
        } catch { self.error = error.localizedDescription }
    }
    private func save() {
        guard valid, let seconds else { return }
        do {
            try CardioWorkoutService.record(schedule: schedule, seconds: seconds, level: parsedLevel,
                editingSessionID: editingSessionID, in: context)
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
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        SprintPageHeader(title: summary.title, icon: summary.symbolName, subtitle: "已完成")
                        Text(TrainingHistoryDate.displayDate(session, schedule: schedule), format: .dateTime.year().month().day().weekday(.wide))
                            .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                        (dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))) {
                            Text(summary.durationValue).font(.title.bold().italic()).monospacedDigit()
                            Text(summary.durationUnit).font(.caption).foregroundStyle(AppTheme.secondaryText)
                            if let level = summary.level {
                                Text("Level").font(.caption).foregroundStyle(AppTheme.secondaryText)
                                Text(TrainingFormatters.weight(level)).font(.title.bold().italic()).monospacedDigit()
                            }
                        }.accessibilityElement(children: .ignore).accessibilityLabel(summary.label)
                            .accessibilityIdentifier("有氧-实际摘要")
                        if !session.notes.isEmpty { Text(session.notes).font(.subheadline) }
                        if let schedule {
                            Button { editing = true } label: { EditorialRow(title: "修改记录", icon: "pencil") }
                                .accessibilityIdentifier("有氧-修改记录")
                                .sheet(isPresented: $editing) { CardioWorkoutRecordSheet(schedule: schedule, editingSessionID: session.id) }
                        }
                    }.padding(23)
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
            .sorted { $0.name < $1.name }
    }
    private var seconds: Int? {
        guard let value = Double(minutes.replacingOccurrences(of: ",", with: ".")), value.isFinite,
              value > 0, value <= 1440 else { return nil }
        let result = Int((value * 60).rounded())
        return result > 0 ? result : nil
    }
    var body: some View {
        NavigationStack {
            Form {
                Picker("运动", selection: $exerciseID) {
                    Text("户外骑行").tag(CardioWorkoutService.outdoorCyclingID)
                    ForEach(choices) { Text($0.name).tag($0.id) }
                }
                TextField("名称（选填）", text: $title)
                TextField("计划时长（分钟，选填）", text: $minutes).keyboardType(.decimalPad)
                if let error { Text(error).foregroundStyle(.red) }
                Button("添加运动") { save() }
                    .buttonStyle(SprintPrimaryButtonStyle())
                    .disabled(saving || (!minutes.isEmpty && seconds == nil))
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            .sprintPage()
            .navigationTitle("添加有氧").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
    }
    private func save() {
        saving = true
        do {
            _ = try CardioWorkoutService.append(date: date, exerciseID: exerciseID, name: title, targetSeconds: seconds, in: context)
            dismiss()
        } catch { self.error = error.localizedDescription; saving = false }
    }
}
