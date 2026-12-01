import SwiftData
import SwiftUI

struct MealEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let meal: MealEntry?
    let date: Date

    @State private var name: String
    @State private var mealType: MealType
    @State private var calories: String
    @State private var protein: String
    @State private var carbs: String
    @State private var fat: String
    @State private var errorMessage: String?

    init(meal: MealEntry?, date: Date, initialMealType: MealType = .breakfast) {
        self.meal = meal
        self.date = meal?.date ?? date
        _name = State(initialValue: meal?.name ?? "")
        _mealType = State(initialValue: meal?.mealType ?? initialMealType)
        _calories = State(initialValue: meal.flatMap { $0.isCalorieKnown ? String($0.calories) : nil } ?? "")
        _protein = State(initialValue: meal.flatMap { $0.isProteinKnown ? String($0.proteinGrams) : nil } ?? "")
        _carbs = State(initialValue: meal.flatMap { $0.isCarbsKnown ? String($0.carbsGrams) : nil } ?? "")
        _fat = State(initialValue: meal.flatMap { $0.isFatKnown ? String($0.fatGrams) : nil } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名称", text: $name)
                    Picker("餐次", selection: $mealType) {
                        ForEach(MealType.allCases) { type in
                            Text(type.title).tag(type)
                        }
                    }
                    Text(meal?.stableLocalDay ?? MealLocalDay.string(for: date))
                        .foregroundStyle(.secondary)
                } header: {
                    SprintSectionHeading(title: "餐食", icon: "fork.knife")
                }
                Section {
                    numberField("热量", value: $calories, unit: "kcal")
                    numberField("蛋白质", value: $protein, unit: "g")
                    numberField("碳水", value: $carbs, unit: "g")
                    numberField("脂肪", value: $fat, unit: "g")
                    Text("知道哪项填哪项；未知留空，实际为零请填写 0。")
                        .font(.caption).foregroundStyle(.secondary)
                } header: {
                    SprintSectionHeading(title: "营养 · 选填", icon: "chart.bar")
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .sprintPage()
            .navigationTitle(meal == nil ? "记录餐食" : "编辑餐食")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成输入") { KeyboardDismissal.dismiss() }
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

    private func numberField(_ title: String, value: Binding<String>, unit: String) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Text(title)
            if !large { Spacer() }
            HStack(spacing: 8) {
                TextField("未知", text: value)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(large ? .leading : .trailing)
                    .frame(width: large ? nil : 80)
                    .frame(minHeight: AppTheme.minimumTouchTarget)
                    .accessibilityLabel(title)
                    .accessibilityIdentifier("餐食-营养-" + title)
                Text(unit).foregroundStyle(AppTheme.secondaryText)
            }
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !(meal?.mealPhotos.isEmpty ?? true)
    }

    private func save() {
        KeyboardDismissal.dismiss()
        guard (meal?.stableLocalDay ?? MealLocalDay.string(for: date)) <= MealLocalDay.string(for: .now) else {
            errorMessage = "未来日期不能提前记录实际餐食。"
            return
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty || !(meal?.mealPhotos.isEmpty ?? true) else {
            errorMessage = "请填写餐食名称。"
            return
        }
        let autosave = modelContext.autosaveEnabled
        modelContext.autosaveEnabled = false
        defer { modelContext.autosaveEnabled = autosave }
        do {
            let values = try MealNutritionInput(calories: calories, protein: protein, carbs: carbs, fat: fat)
            let entry = meal ?? MealEntry(date: date, mealType: mealType, name: cleanName,
                                         calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
            if meal == nil {
                entry.recordedLocalDay = MealLocalDay.string(for: date)
                entry.captureTimeZoneIdentifier = TimeZone.current.identifier
                entry.recordedTimeKnown = false
                modelContext.insert(entry)
            }
            entry.name = cleanName
            entry.mealType = mealType
            values.apply(to: entry)
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            errorMessage = error.localizedDescription
        }
    }
}

struct MealNutritionInput {
    let values: [Int?]
    static let keys = ["calories", "protein", "carbs", "fat"]

    init(calories: String, protein: String, carbs: String, fat: String) throws {
        values = try [calories, protein, carbs, fat].map { raw in
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { return nil }
            guard let value = Int(text), (0...100_000).contains(value) else {
                throw WellnessToolError.invalidValue("营养值请填非负整数；未知留空。")
            }
            return value
        }
    }

    @MainActor func apply(to meal: MealEntry) {
        let newCalories = values[0] ?? 0
        let newProtein = values[1] ?? 0
        let newCarbs = values[2] ?? 0
        let newFat = values[3] ?? 0
        let newKnownFields = zip(Self.keys, values).compactMap { key, value in value == nil ? nil : key }.joined(separator: ",")
        let newNutritionKnown = values.allSatisfy { $0 != nil }
        let nutritionChanged = meal.calories != newCalories
            || meal.proteinGrams != newProtein
            || meal.carbsGrams != newCarbs
            || meal.fatGrams != newFat
            || (meal.knownNutritionFieldsRaw ?? "") != newKnownFields
            || meal.nutritionKnown != newNutritionKnown
        meal.calories = newCalories
        meal.proteinGrams = newProtein
        meal.carbsGrams = newCarbs
        meal.fatGrams = newFat
        meal.knownNutritionFieldsRaw = newKnownFields
        meal.nutritionKnown = newNutritionKnown
        if nutritionChanged || meal.estimationMethod == nil {
            meal.estimationMethod = values.contains(where: { $0 != nil }) ? "本人手动核算" : "未核算"
        }
        meal.updatedAt = .now
    }
}
