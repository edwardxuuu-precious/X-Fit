import SwiftData
import SwiftUI

enum MuscleGroupCatalogService {
    static let commonChoices = [
        "胸部", "背部", "肩部", "手臂", "腿部", "臀部", "小腿", "核心"
    ]
    static let customChoice = "其他"
}

struct ExerciseEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var allExercises: [Exercise]

    private let exercise: Exercise?
    private let onSave: ((Exercise) -> Void)?

    @State private var name: String
    @State private var muscleGroup: String
    @State private var muscleGroupChoice: String
    @State private var equipment: String
    @State private var equipmentChoice: String
    @State private var volumeUnit: ExerciseVolumeUnit
    @State private var restSeconds: Int
    @State private var notes: String
    @State private var referenceURL: String
    @State private var techniqueSteps: String
    @State private var techniqueDetails: String
    @State private var techniqueCautions: String
    @State private var errorMessage: String?

    init(
        exercise: Exercise? = nil,
        initialName: String = "",
        initialMuscleGroup: String = "",
        initialNotes: String = "",
        initialReferenceURL: String = "",
        onSave: ((Exercise) -> Void)? = nil
    ) {
        self.exercise = exercise
        self.onSave = onSave

        _name = State(initialValue: exercise?.name ?? initialName)
        let resolvedMuscleGroup = exercise?.muscleGroup
            ?? (initialMuscleGroup.isEmpty ? MuscleGroupCatalogService.customChoice : initialMuscleGroup)
        _muscleGroup = State(initialValue: resolvedMuscleGroup)
        _muscleGroupChoice = State(
            initialValue: MuscleGroupCatalogService.commonChoices.contains(resolvedMuscleGroup)
                ? resolvedMuscleGroup
                : MuscleGroupCatalogService.customChoice
        )
        let initialEquipment = exercise?.equipment ?? "自重"
        _equipment = State(initialValue: initialEquipment)
        _equipmentChoice = State(
            initialValue: EquipmentCatalogService.commonChoices.contains(initialEquipment)
                ? initialEquipment
                : "其他"
        )
        _volumeUnit = State(initialValue: exercise?.volumeUnit ?? .kilogram)
        _restSeconds = State(initialValue: exercise?.defaultRestSeconds ?? 90)
        _notes = State(initialValue: exercise?.notes ?? initialNotes)
        _referenceURL = State(initialValue: exercise?.referenceURL ?? initialReferenceURL)
        let guide = ExerciseTechniqueGuide.decode(exercise?.techniqueGuideJSON)
        _techniqueSteps = State(initialValue: guide?.steps.joined(separator: "\n") ?? "")
        _techniqueDetails = State(initialValue: guide?.details.joined(separator: "\n") ?? "")
        _techniqueCautions = State(initialValue: guide?.cautions.joined(separator: "\n") ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SprintPageHeader(title: exercise == nil ? "新建动作" : "编辑动作", icon: "dumbbell")
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                        .listRowBackground(Color.clear)
                }
                Section {
                    TextField("动作名称", text: $name)
                        .textInputAutocapitalization(.never)
                    if let exercise {
                        ExerciseNameSourceDetails(exerciseID: exercise.id, rawName: name)
                    }
                    Picker("目标肌群", selection: $muscleGroupChoice) {
                        ForEach(MuscleGroupCatalogService.commonChoices, id: \.self) { choice in
                            Text(choice)
                                .accessibilityIdentifier("muscle-group-option-\(choice)")
                                .tag(choice)
                        }
                        Text(MuscleGroupCatalogService.customChoice)
                            .accessibilityIdentifier("muscle-group-option-其他")
                            .tag(MuscleGroupCatalogService.customChoice)
                    }
                    .accessibilityIdentifier("muscle-group-picker")
                    .accessibilityValue(muscleGroupChoice)
                    .onChange(of: muscleGroupChoice) { _, choice in
                        if choice != MuscleGroupCatalogService.customChoice {
                            muscleGroup = choice
                        } else if MuscleGroupCatalogService.commonChoices.contains(muscleGroup) {
                            muscleGroup = MuscleGroupCatalogService.customChoice
                        }
                    }

                    if muscleGroupChoice == MuscleGroupCatalogService.customChoice {
                        TextField("输入目标肌群", text: $muscleGroup)
                            .accessibilityIdentifier("custom-muscle-group-field")
                    }
                    Picker("器械类型", selection: $equipmentChoice) {
                        ForEach(EquipmentCatalogService.commonChoices, id: \.self) { choice in
                            Text(choice).tag(choice)
                        }
                        Text("其他").tag("其他")
                    }
                    .accessibilityIdentifier("equipment-picker")
                    .onChange(of: equipmentChoice) { _, choice in
                        if choice != "其他" {
                            equipment = choice
                        } else if EquipmentCatalogService.commonChoices.contains(equipment) {
                            equipment = ""
                        }
                    }

                    if equipmentChoice == "其他" {
                        TextField("输入器械名称", text: $equipment)
                            .accessibilityIdentifier("custom-equipment-field")
                    }
                    if let equipmentEN = EquipmentCatalogService.englishName(for: equipment) {
                        Text("标准英文：\(equipmentEN)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Picker("训练量单位", selection: $volumeUnit) {
                        ForEach(ExerciseVolumeUnit.allCases) { unit in
                            Text(unit.title)
                                .accessibilityIdentifier("volume-unit-\(unit.rawValue)")
                                .tag(unit)
                        }
                    }
                    .accessibilityIdentifier("volume-unit-picker")
                    DisclosureGroup("如何选择训练量单位") {
                        Text("个：直接记录数量；秒：每组时长；米：每趟距离 × 趟数；kg：重量 × 次数；自重：体重 × 次数。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Picker("默认休息", selection: $restSeconds) {
                        let options = Array(Set([0, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300, restSeconds])).sorted()
                        ForEach(options, id: \.self) { seconds in
                            Text("\(seconds) 秒").tag(seconds)
                        }
                    }
                } header: {
                    SprintSectionHeading(title: "动作信息", icon: "dumbbell")
                }

                Section {
                    TextField("参考链接（可选）", text: $referenceURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("动作提醒（最多 40 字）", text: $notes, axis: .vertical)
                        .lineLimit(1...2)
                    HStack {
                        let trimmedNotesCount = notes.trimmingCharacters(in: .whitespacesAndNewlines).count
                        Text("显示在训练动作下方")
                        Spacer()
                        Text("\(trimmedNotesCount)/40")
                            .foregroundStyle(trimmedNotesCount > 40 ? .red : .secondary)
                    }
                    .font(.caption2)
                } header: {
                    SprintSectionHeading(title: "资料与提醒", icon: "link")
                } footer: {
                    Text("可保存你学习这个动作时使用的视频或文章链接。")
                }

                Section {
                    TextField("怎么做", text: $techniqueSteps, axis: .vertical)
                        .lineLimit(2...5).accessibilityIdentifier("exercise-technique-steps")
                    TextField("动作细节", text: $techniqueDetails, axis: .vertical)
                        .lineLimit(2...5).accessibilityIdentifier("exercise-technique-details")
                    TextField("注意事项", text: $techniqueCautions, axis: .vertical)
                        .lineLimit(2...5).accessibilityIdentifier("exercise-technique-cautions")
                } header: {
                    SprintSectionHeading(title: "自己的动作说明", icon: "book")
                } footer: {
                    Text("每行一条，三项都填写后可在训练中离线查看。")
                }
            }
            .scrollContentBackground(.hidden)
            .sprintPage()
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { KeyboardDismissal.dismiss() }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .dismissKeyboardWhenScrolling {
                KeyboardDismissal.dismiss()
            }
            .navigationTitle(exercise == nil ? "新建动作" : "编辑动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                        .disabled(
                            name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || muscleGroup.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || equipment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || (notes.trimmingCharacters(in: .whitespacesAndNewlines).count > 40
                                    && notes.trimmingCharacters(in: .whitespacesAndNewlines) != exercise?.notes)
                                || (!guideIsEmpty && !techniqueGuide.isComplete)
                        )
                }
            }
            .alert("保存失败", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "未知错误")
            }
        }
    }

    private var techniqueGuide: ExerciseTechniqueGuide {
        func lines(_ text: String) -> [String] {
            text.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        return ExerciseTechniqueGuide(steps: lines(techniqueSteps), details: lines(techniqueDetails),
                                      cautions: lines(techniqueCautions))
    }

    private var guideIsEmpty: Bool {
        [techniqueSteps, techniqueDetails, techniqueCautions].allSatisfy {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private func save() {
        do {
            let result = try ExerciseCatalogService.save(
                exercise: exercise,
                name: name,
                muscleGroup: muscleGroup,
                equipment: equipment,
                volumeUnit: volumeUnit,
                defaultRestSeconds: restSeconds,
                notes: notes,
                referenceURL: referenceURL,
                techniqueGuide: techniqueGuide,
                allExercises: allExercises,
                in: modelContext
            )
            onSave?(result.exercise)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
