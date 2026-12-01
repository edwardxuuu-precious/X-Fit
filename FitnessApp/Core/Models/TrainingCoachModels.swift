import Foundation
import SwiftData

/// Append-only sidecar records. No relationship or delete rule owns a workout or its sets.
@Model
final class TrainingCoachRecord {
    var id: UUID = UUID()
    var sessionID: UUID = UUID()
    var kind: String = ""
    var payloadJSON: String = ""
    var createdAt: Date = Date.now
    var sequence: Int64 = 0

    init(id: UUID = UUID(), sessionID: UUID, kind: String, payloadJSON: String, createdAt: Date = .now, sequence: Int64 = 0) {
        self.id = id
        self.sessionID = sessionID
        self.kind = kind
        self.payloadJSON = payloadJSON
        self.createdAt = createdAt
        self.sequence = sequence
    }
}

enum TrainingCoachError: LocalizedError, Equatable {
    case invalid(String)
    var errorDescription: String? {
        if case .invalid(let message) = self { return message }
        return nil
    }
}

@MainActor
enum TrainingCoachRecordCodec {
    static let validKinds: Set<String> = [
        "after", "morning", "draft", "confirmation", "receipt", "cancelled",
        "week_rule_activation", "week_rope_origin", "active_plan_remaining_edit",
        "week_rope_schedule_adjustment", "week_rope_adjustment", "week_confirmation", "week_draft"
    ]

    static func encode<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let text = String(data: try encoder.encode(value), encoding: .utf8) else {
            throw TrainingCoachError.invalid("训练记录无法编码。")
        }
        return text
    }

    static func decode<T: Decodable>(_ type: T.Type, _ record: TrainingCoachRecord) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do { return try decoder.decode(type, from: Data(record.payloadJSON.utf8)) }
        catch { throw TrainingCoachError.invalid("训练记录损坏。") }
    }

    static func ordered(_ rows: [TrainingCoachRecord]) -> [TrainingCoachRecord] {
        rows.sorted {
            if $0.sequence != $1.sequence { return $0.sequence < $1.sequence }
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    static func records(sessionID: UUID, in context: ModelContext) throws -> [TrainingCoachRecord] {
        ordered(try context.fetch(FetchDescriptor<TrainingCoachRecord>(predicate: #Predicate { $0.sessionID == sessionID })))
    }
}
