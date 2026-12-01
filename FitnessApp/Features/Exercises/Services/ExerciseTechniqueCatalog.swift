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

    struct StarterEntry: Decodable {
        let equipment: String
        let guide: ExerciseTechniqueGuide
    }

    let personal: [String: PersonalEntry]
    let starter: [String: StarterEntry]?
    let unresolvedPersonal: [String: String]

    static let bundled = (try? load()) ?? Self(personal: [:], starter: nil, unresolvedPersonal: [:])
    private static let completePersonalByID: [String: PersonalEntry] = bundled.personal.filter { $0.value.guide.isComplete }

    static func load(bundle: Bundle = .main) throws -> Self {
        guard let url = bundle.url(forResource: "ExerciseTechniqueCatalog", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    func personalEntry(id: UUID?, rawName: String, equipment: String) -> PersonalEntry? {
        guard let id, let entry = personal[id.uuidString],
              entry.names.contains(rawName), equipment.isEmpty || entry.equipment == equipment,
              entry.guide.isComplete else { return nil }
        return entry
    }

    static func bundledPersonalEntry(id: UUID?, rawName: String, equipment: String) -> PersonalEntry? {
        guard let id, let entry = completePersonalByID[id.uuidString],
              entry.names.contains(rawName), equipment.isEmpty || entry.equipment == equipment else { return nil }
        return entry
    }

    static func bundledHidesArtwork(id: UUID, rawName: String) -> Bool {
        guard let entry = completePersonalByID[id.uuidString],
              entry.hidesArtwork == true,
              entry.names.contains(rawName) else { return false }
        return true
    }

    func personalIssue(id: UUID?) -> String? {
        id.flatMap { unresolvedPersonal[$0.uuidString] }
    }

    func starterGuide(name: String, equipment: String) -> ExerciseTechniqueGuide? {
        guard let entry = starter?[name], entry.equipment == equipment, entry.guide.isComplete else { return nil }
        return entry.guide
    }
}
