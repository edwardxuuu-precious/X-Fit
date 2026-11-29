import Compression
import Foundation

struct Coach32CourseContract: Codable, Equatable {
    var localDay: String
    var disposition: Coach32Disposition
    var execution: Coach32Execution
}

enum Coach32Disposition: Codable, Equatable {
    case normal
    case adjusted(Coach32Adjustment)
}

struct Coach32Adjustment: Codable, Equatable {
    var localDay: String
    var reason: String
    var baseline: [CoachWeekMovement]
    var baselineDigest: String
    var changes: [Coach32DoseChange]
}

enum Coach32DoseChange: Codable, Equatable {
    case omit(exerciseID: UUID)
    case retainSets(exerciseID: UUID, setIDs: [UUID])
    case substitute(exerciseID: UUID, replacement: CoachWeekMovement)

    var exerciseID: UUID {
        switch self {
        case .omit(let id), .retainSets(let id, _), .substitute(let id, _): return id
        }
    }
}

struct Coach32Execution: Codable, Equatable {
    var blocks: [Coach32ExecutionBlock]
    var preparationSeconds: Int = 660
    var bufferSeconds: Int = 300
}

enum Coach32ExecutionBlock: Codable, Equatable {
    case serial(exerciseID: UUID)
    case auxiliaryAlternation(firstID: UUID, secondID: UUID)

    var exerciseIDs: [UUID] {
        switch self {
        case .serial(let id): return [id]
        case .auxiliaryAlternation(let first, let second): return [first, second]
        }
    }
}

struct Coach32ReviewEvidence: Codable, Equatable {
    let sessionID: UUID
    let localDay: String
    let sourceFingerprint: String
    let observations: [CoachObservation]
    let after: CoachFeedback
    let morning: CoachFeedback
    let existingRecovery: [String]

    init(_ review: CoachReview) {
        sessionID = review.sessionID; localDay = review.localDay
        sourceFingerprint = review.sourceFingerprint; observations = review.observations
        after = review.after; morning = review.morning; existingRecovery = review.existingRecovery
    }
}

struct Coach32SourceProof: Codable, Equatable {
    let sourceJSON: String
    let schedule: ConfirmedTrainingScheduleReadback
    private let compressedSource: Data?
    private static let maximumSourceBytes = 4_194_304

    private enum CodingKeys: String, CodingKey {
        case sourceJSON, schedule, sourceEncoding, compressedSource
    }

    init(sourceJSON: String, schedule: ConfirmedTrainingScheduleReadback) {
        self.sourceJSON = sourceJSON
        self.schedule = schedule
        compressedSource = Self.compress(Data(sourceJSON.utf8))
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        schedule = try values.decode(ConfirmedTrainingScheduleReadback.self, forKey: .schedule)
        if values.contains(.sourceJSON) {
            guard !values.contains(.compressedSource), !values.contains(.sourceEncoding) else {
                throw DecodingError.dataCorruptedError(forKey: .sourceJSON, in: values, debugDescription: "Conflicting source representations")
            }
            sourceJSON = try values.decode(String.self, forKey: .sourceJSON)
            compressedSource = nil
        } else {
            guard try values.decode(String.self, forKey: .sourceEncoding) == "zlib-v1" else {
                throw DecodingError.dataCorruptedError(forKey: .sourceEncoding, in: values, debugDescription: "Unsupported source encoding")
            }
            let archive = try values.decode(Data.self, forKey: .compressedSource)
            guard let data = Self.decompress(archive), let text = String(data: data, encoding: .utf8) else {
                throw DecodingError.dataCorruptedError(forKey: .compressedSource, in: values, debugDescription: "Invalid or oversized source archive")
            }
            sourceJSON = text
            compressedSource = archive
        }
        guard sourceJSON.utf8.count <= Self.maximumSourceBytes else {
            throw DecodingError.dataCorruptedError(forKey: .sourceJSON, in: values, debugDescription: "Source evidence exceeds existing limit")
        }
    }

    func encode(to encoder: Encoder) throws {
        guard sourceJSON.utf8.count <= Self.maximumSourceBytes else {
            throw EncodingError.invalidValue(sourceJSON, .init(codingPath: encoder.codingPath, debugDescription: "Source evidence exceeds existing limit"))
        }
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(schedule, forKey: .schedule)
        if let compressedSource {
            try values.encode("zlib-v1", forKey: .sourceEncoding)
            try values.encode(compressedSource, forKey: .compressedSource)
        } else {
            try values.encode(sourceJSON, forKey: .sourceJSON)
        }
    }

    private static func compress(_ source: Data) -> Data? {
        guard !source.isEmpty, source.count <= maximumSourceBytes else { return nil }
        let capacity = source.count + source.count / 100 + 256
        var output = Data(count: capacity)
        let count = output.withUnsafeMutableBytes { destination in
            source.withUnsafeBytes { input in
                compression_encode_buffer(destination.bindMemory(to: UInt8.self).baseAddress!, capacity,
                    input.bindMemory(to: UInt8.self).baseAddress!, source.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard count > 0 else { return nil }
        output.count = count
        return output
    }

    private static func decompress(_ source: Data) -> Data? {
        guard !source.isEmpty, source.count <= maximumSourceBytes else { return nil }
        let capacity = maximumSourceBytes + 1
        var output = Data(count: capacity)
        let count = output.withUnsafeMutableBytes { destination in
            source.withUnsafeBytes { input in
                compression_decode_buffer(destination.bindMemory(to: UInt8.self).baseAddress!, capacity,
                    input.bindMemory(to: UInt8.self).baseAddress!, source.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard count > 0, count <= maximumSourceBytes else { return nil }
        output.count = count
        return output
    }
}

struct Coach32Request {
    var input: CoachWeekInput
    var goal: CoachWeekGoal
    var surroundingDays: [CoachWeekDay] = []
    var observation: Coach32ReviewEvidence? = nil
}

struct Coach32Assessment {
    var day: CoachWeekDay
    var issues: [String]
}

struct Coach32WorkInterval: Equatable {
    let exerciseID: UUID
    let setID: UUID
    let startSeconds: Int
    let endSeconds: Int
    let requiredRestAfterSeconds: Int
}

struct Coach32TimeBreakdown: Equatable {
    var preparation = 0
    var buffer = 0
    var exercisePreparation = 0
    var transition = 0
    var execution = 0
    var sideSwitch = 0
    var auxiliarySwitch = 0
    var rest = 0
    var drop = 0
    var intervals: [Coach32WorkInterval] = []
    var issues: [String] = []
    var totalSeconds: Int {
        preparation + buffer + exercisePreparation + transition + execution + sideSwitch + auxiliarySwitch + rest + drop
    }
}
