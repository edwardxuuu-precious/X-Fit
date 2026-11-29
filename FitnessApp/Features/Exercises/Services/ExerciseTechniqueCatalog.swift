import Foundation

struct ExerciseTechniqueGuide: Codable, Equatable {
    let steps: [String]
    let details: [String]
    let cautions: [String]

    var isComplete: Bool {
        [steps, details, cautions].allSatisfy { section in
            !section.isEmpty && section.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
    }

    static func decode(_ text: String?) -> Self? {
        guard let text, let guide = try? JSONDecoder().decode(Self.self, from: Data(text.utf8)),
              guide.isComplete else { return nil }
        return guide
    }

    var encoded: String? {
        guard isComplete, let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

struct ExerciseTechniqueCatalog: Decodable {
    struct PersonalEntry: Decodable {
        let names: [String]
        let equipment: String
        let title: String
        let guide: ExerciseTechniqueGuide
        let hidesArtwork: Bool?
    }

    struct ExternalEntry: Decodable {
        struct DemonstrationVerification: Decodable {
            let observation: String
        }

        let steps: [String]?
        let details: [String]
        let cautions: [String]
        let verifiedDemonstration: DemonstrationVerification?
    }

    struct StarterEntry: Decodable {
        let equipment: String
        let guide: ExerciseTechniqueGuide
    }

    let personal: [String: PersonalEntry]
    let starter: [String: StarterEntry]?
    let external: [String: ExternalEntry]
    let externalCommit: String?
    let unresolvedPersonal: [String: String]
    let unresolvedExternal: [String: String]

    static let bundled = (try? load()) ?? Self(personal: [:], starter: nil, external: [:], externalCommit: nil,
                                               unresolvedPersonal: [:], unresolvedExternal: [:])

    static func load(bundle: Bundle = .main) throws -> Self {
        guard let url = bundle.url(forResource: "ExerciseTechniqueCatalog", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    func personalEntry(id: UUID?, rawName: String, equipment: String) -> PersonalEntry? {
        guard let id, let entry = personal[id.uuidString], entry.guide.isComplete,
              entry.names.contains(rawName), equipment.isEmpty || entry.equipment == equipment else { return nil }
        return entry
    }

    func personalIssue(id: UUID?) -> String? {
        id.flatMap { unresolvedPersonal[$0.uuidString] }
    }

    func starterGuide(name: String, equipment: String) -> ExerciseTechniqueGuide? {
        guard let entry = starter?[name], entry.equipment == equipment, entry.guide.isComplete else { return nil }
        return entry.guide
    }

    func externalGuide(for entry: ExternalExerciseEntry) -> ExerciseTechniqueGuide? {
        guard externalCommit == ExternalExerciseCatalogService.expectedCommit,
              unresolvedExternal[entry.sourceID] == nil, let content = external[entry.sourceID],
              !entry.needsReview || (content.steps != nil && content.verifiedDemonstration != nil) else { return nil }
        let guide = ExerciseTechniqueGuide(steps: content.steps ?? entry.stepsZH, details: content.details, cautions: content.cautions)
        return guide.isComplete ? guide : nil
    }

    func externalReviewObservation(for entry: ExternalExerciseEntry) -> String? {
        guard externalGuide(for: entry) != nil else { return nil }
        return external[entry.sourceID]?.verifiedDemonstration?.observation
    }

    func externalIssue(for entry: ExternalExerciseEntry) -> String? {
        unresolvedExternal[entry.sourceID]
            ?? (entry.needsReview && externalReviewObservation(for: entry) == nil ? entry.reviewNote : nil)
    }
}
