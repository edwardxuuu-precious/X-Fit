import SwiftUI

struct JumpRopeQuickEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var countText = ""
    @State private var setCountText = ""
    @State private var activeMinutes = 10
    @State private var elapsedMinutes = 15
    @State private var includesDuration = true
    @State private var date = Date.now
    @State private var recordedTimeKnown: Bool
    let onSave: (JumpRopeActualInput) -> Void

    init(initialDate: Date = .now, onSave: @escaping (JumpRopeActualInput) -> Void) {
        let sameDay = Calendar.current.isDateInToday(initialDate)
        let hasTime = sameDay && initialDate != Calendar.current.startOfDay(for: initialDate)
        _date = State(initialValue: initialDate)
        _recordedTimeKnown = State(initialValue: hasTime)
        self.onSave = onSave
    }

    private var parsedCount: Int? { Int(countText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var parsedSetCount: Int? { Int(setCountText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var countInputValid: Bool {
        countText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || (parsedCount.map { (1...100_000).contains($0) } ?? false)
    }
    private var setCountInputValid: Bool {
        setCountText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || (parsedSetCount.map { (1...10_000).contains($0) } ?? false)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SprintContextHeader(
                        eyebrow: "跳绳补录",
                        title: "记录跳绳完成情况",
                        subtitle: "填写次数或时长，自动写入训练记录",
                        trailingSymbol: "figure.jumprope"
                    )
                    SprintFormSection(
                        title: "实际完成",
                        footer: parsedCount == nil ? "次数未知，不会按时长推算。" : "次数以本人实际记录为准。"
                    ) {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField("未记录次数（可留空）", text: $countText)
                                .keyboardType(.numberPad)
                                .accessibilityIdentifier("跳绳-次数")
                                .trainingEntryField(label: "次数（可留空）")
                            if !countInputValid {
                                Text("次数需为 1 到 100000 的整数，或留空。")
                                    .font(.caption).foregroundStyle(.red)
                            }
                            TextField("总组数（可留空）", text: $setCountText)
                                .keyboardType(.numberPad)
                                .accessibilityIdentifier("跳绳-总组数")
                                .trainingEntryField(label: "总组数（可留空）")
                            if !setCountInputValid {
                                Text("组数需为 1 到 10000 的整数，或留空。")
                                    .font(.caption).foregroundStyle(.red)
                            }
                            Toggle("记录时长", isOn: $includesDuration)
                                .font(.subheadline)
                                .trainingEntryField()
                            if includesDuration {
                                Stepper("有效跳绳：\(activeMinutes) 分钟", value: $activeMinutes, in: 1...1_440)
                                    .font(.subheadline)
                                    .trainingEntryField()
                                Stepper("含休息总时长：\(elapsedMinutes) 分钟", value: $elapsedMinutes, in: 1...1_440)
                                    .font(.subheadline)
                                    .frame(minHeight: 44)
                                if activeMinutes > elapsedMinutes {
                                    Text("有效时长不能超过总时长")
                                        .font(.caption).foregroundStyle(.red)
                                }
                            }
                        }
                        .padding(16)
                    }

                    SprintFormSection(title: "时间") {
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle("记录具体完成时间", isOn: $recordedTimeKnown)
                                .font(.subheadline)
                                .accessibilityIdentifier("跳绳-记录具体时间")
                                .trainingEntryField()
                            if recordedTimeKnown {
                                DatePicker("完成时间", selection: $date, in: ...Date.now)
                                    .font(.subheadline)
                                    .accessibilityIdentifier("跳绳-完成时间")
                                    .frame(minHeight: 44)
                            } else {
                                DatePicker("训练日期", selection: $date, in: ...Date.now, displayedComponents: .date)
                                    .font(.subheadline)
                                    .accessibilityIdentifier("跳绳-训练日期")
                                    .frame(minHeight: 44)
                            }
                        }
                        .padding(16)
                    }

                    Button {
                        onSave(JumpRopeActualInput(count: parsedCount, totalSetCount: parsedSetCount,
                            activeDurationSeconds: includesDuration ? activeMinutes * 60 : nil,
                            elapsedDurationSeconds: includesDuration ? elapsedMinutes * 60 : nil,
                            date: date, recordedTimeKnown: recordedTimeKnown))
                        dismiss()
                    } label: {
                        SprintActionButtonLabel(title: "保存跳绳记录", icon: "checkmark")
                    }
                    .buttonStyle(SprintActionButtonStyle())
                    .accessibilityIdentifier("保存跳绳记录")
                    .disabled(!countInputValid || !setCountInputValid || (includesDuration && activeMinutes > elapsedMinutes)
                              || (!includesDuration && parsedCount == nil))
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 18)
            }
            .scrollDismissesKeyboard(.interactively)
            .sprintPage()
            .navigationTitle("跳绳")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { KeyboardDismissal.dismiss() }
                        .accessibilityIdentifier("跳绳-收起键盘")
                }
            }
        }
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.light)
        .tint(AppTheme.ink)
    }
}
