import SwiftData
import SwiftUI

struct ExerciseExplanationButton: View {
    let exerciseID: UUID?
    let name: String
    let equipment: String
    var referenceURL: String = ""
    var showsName = false
    var titleAccessibilityID: String? = nil
    var beforeOpen: () -> Bool = { true }
    var lookupName: String? = nil
    @State private var showing = false

    private var displayName: String {
        ExerciseDisplayNames.resolve(id: exerciseID, rawName: lookupName ?? name).title
    }

    var body: some View {
        Button {
            if beforeOpen() { showing = true }
        } label: {
            HStack(spacing: 6) {
                if showsName {
                    Text(displayName).accessibilityIdentifier(titleAccessibilityID ?? "动作名-\(name)")
                }
                Image(systemName: "info.circle")
                    .accessibilityHidden(true)
            }
            .frame(minWidth: showsName ? nil : 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(displayName)，查看动作说明")
        .accessibilityIdentifier("动作说明-\(name)")
        .sheet(isPresented: $showing) {
            NavigationStack {
                ExerciseExplanationView(exerciseID: exerciseID, name: lookupName ?? name, equipment: equipment,
                    referenceURL: referenceURL, onClose: { showing = false })
            }
        }
    }
}

struct ExerciseExplanationView: View {
    @Query private var exercises: [Exercise]
    let exerciseID: UUID?
    let name: String
    let equipment: String
    let referenceURL: String
    let savedPlanDetails: SavedPlanExerciseDetails?
    let onClose: () -> Void

    init(exerciseID: UUID?, name: String, equipment: String, referenceURL: String,
         savedPlanDetails: SavedPlanExerciseDetails? = nil, onClose: @escaping () -> Void) {
        self.exerciseID = exerciseID
        self.name = name
        self.equipment = equipment
        self.referenceURL = referenceURL
        self.savedPlanDetails = savedPlanDetails
        self.onClose = onClose
    }

    private func resolvedPersonalExercise() -> Exercise? {
        guard let id = exerciseID else { return nil }
        guard let personal = ExerciseIdentityIndex.resolvedCatalog(exercises)[id],
              equipment.isEmpty || personal.equipment == equipment else { return nil }
        return personal
    }

    private func resolvedBundledGuide(personal: Exercise?) -> ExerciseTechniqueCatalog.PersonalEntry? {
        let resolvedEquipment = equipment.isEmpty ? (personal?.equipment ?? "") : equipment
        if let direct = ExerciseTechniqueCatalog.bundledPersonalEntry(
            id: exerciseID,
            rawName: name,
            equipment: resolvedEquipment
        ) {
            return direct
        }
        guard let personal, personal.id != exerciseID else { return nil }
        return ExerciseTechniqueCatalog.bundledPersonalEntry(
            id: personal.id,
            rawName: personal.name,
            equipment: resolvedEquipment
        )
    }

    private func resolvedCustomGuide(personal: Exercise?, bundled: ExerciseTechniqueCatalog.PersonalEntry?) -> ExerciseTechniqueGuide? {
        guard let personal else { return nil }
        let matchesIdentity = exerciseID.map { personal.historyIdentityIDs.contains($0) } ?? false
        guard matchesIdentity,
              personal.name == name
                || personal.id != exerciseID
                || bundled?.names.contains(personal.name) == true else { return nil }
        return ExerciseTechniqueGuide.decode(personal.techniqueGuideJSON)
    }

    private func resolvedStarterGuide(personal: Exercise?) -> ExerciseTechniqueGuide? {
        guard let personal, personal.isBuiltIn else { return nil }
        let matchesIdentity = exerciseID.map { personal.historyIdentityIDs.contains($0) } ?? false
        guard matchesIdentity else { return nil }
        if personal.name == name {
            return ExerciseTechniqueCatalog.bundled.starterGuide(name: name, equipment: personal.equipment)
        }
        if personal.id != exerciseID {
            return ExerciseTechniqueCatalog.bundled.starterGuide(name: personal.name, equipment: personal.equipment)
        }
        return nil
    }

    private func resolvedReferenceURL(personal: Exercise?) -> URL? {
        let candidate = referenceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = candidate.isEmpty ? (personal?.referenceURL ?? "") : candidate
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return nil }
        return url
    }

    var body: some View {
        let personal = resolvedPersonalExercise()
        let bundled = resolvedBundledGuide(personal: personal)
        let custom = resolvedCustomGuide(personal: personal, bundled: bundled)
        let starter = resolvedStarterGuide(personal: personal)
        let refURL = resolvedReferenceURL(personal: personal)
        return Group {
            if let custom {
                personalExplanation(title: bundled?.title ?? personal?.displayName ?? name, guide: custom, referenceURL: refURL)
            } else if let personalGuide = bundled {
                personalExplanation(title: personalGuide.title, guide: personalGuide.guide, referenceURL: refURL)
            } else if let starter {
                personalExplanation(title: name, guide: starter, referenceURL: refURL)
            } else {
                List {
                    ExerciseIdentityHeader(exerciseID: exerciseID, rawName: name)
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    savedPlanDetails
                    ExerciseDetailCard("动作资料") {
                        if !equipment.isEmpty { LabeledContent("器械", value: equipment) }
                        Label("尚未关联动作说明", systemImage: "info.circle")
                            .font(.subheadline.weight(.medium))
                        Text(ExerciseTechniqueCatalog.bundled.personalIssue(id: exerciseID)
                             ?? "当前动作暂未记录做法、细节和注意事项，可在动作编辑中补充。")
                            .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                        if let personal, personal.name != name {
                            Text("对应动作：\(personal.displayName)")
                                .font(AppTheme.Typography.caption).foregroundStyle(AppTheme.secondaryText)
                        }
                        if let refURL {
                            Link("打开参考链接", destination: refURL)
                                .font(.subheadline.weight(.medium))
                        }
                    }.listRowBackground(Color.clear).listRowSeparator(.hidden)
                    ExerciseNameSourceDisclosure(exerciseID: exerciseID, rawName: name)
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(AppTheme.background)
                .navigationTitle("动作说明")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成", action: onClose) } }
            }
        }
    }

    private func personalExplanation(title: String, guide: ExerciseTechniqueGuide, referenceURL: URL?) -> some View {
        List {
            ExerciseIdentityHeader(exerciseID: exerciseID, rawName: name, title: title)
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            savedPlanDetails
            ExerciseTechniqueSections(guide: guide)
            if let url = referenceURL {
                ExerciseDetailCard("参考资料", symbol: "link") {
                    Link("打开参考链接", destination: url)
                        .font(.subheadline.weight(.medium))
                }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            ExerciseNameSourceDisclosure(exerciseID: exerciseID, rawName: name)
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppTheme.background)
        .navigationTitle("动作说明")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成", action: onClose) } }
    }
}

struct ExerciseNameSourceDetails: View {
    let exerciseID: UUID?
    let rawName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ExerciseIdentityHeader(exerciseID: exerciseID, rawName: rawName)
            ExerciseNameSourceDisclosure(exerciseID: exerciseID, rawName: rawName)
        }
    }
}
