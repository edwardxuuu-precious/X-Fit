import Foundation
import Observation

enum AppleWatchCyclingKind: String, Codable {
    case indoor, outdoor
}

struct AppleWatchCyclingSample {
    let id: UUID
    let startDate: Date
    let endDate: Date
    let duration: TimeInterval
    let distanceMeters: Double?
    let averageHeartRate: Double?
    let timeZoneIdentifier: String?
    let kind: AppleWatchCyclingKind?
}

struct AppleWatchRide: Identifiable, Codable, Equatable {
    let id: UUID
    let startDate: Date
    let duration: TimeInterval
    let timeZoneIdentifier: String
    let localDay: String
    var distanceMeters: Double?
    var averageHeartRate: Double?
    var kind: AppleWatchCyclingKind?

    init(sample: AppleWatchCyclingSample, fallbackTimeZone: TimeZone) {
        let zone = sample.timeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? fallbackTimeZone
        self.id = sample.id
        self.startDate = sample.startDate
        self.duration = sample.duration
        self.timeZoneIdentifier = zone.identifier
        self.localDay = TrainingLocalDate.key(sample.startDate, timeZone: zone)
        self.distanceMeters = nil
        self.averageHeartRate = nil
        absorbAvailableMetrics(from: sample)
    }

    mutating func absorbAvailableMetrics(from sample: AppleWatchCyclingSample) {
        if let meters = sample.distanceMeters, meters.isFinite, meters >= 0 { distanceMeters = meters }
        if let bpm = sample.averageHeartRate, bpm.isFinite, bpm > 0 { averageHeartRate = bpm }
        if let sampleKind = sample.kind { kind = sampleKind }
    }
}

struct ManualCyclingRide {
    let id: UUID
    let localDay: String
    let kind: AppleWatchCyclingKind

    func canMatch(_ ride: AppleWatchRide) -> Bool {
        localDay == ride.localDay && (ride.kind == nil || ride.kind == kind)
    }
}

enum AppleWatchRideChoice: Codable, Equatable {
    case linked(UUID)
    case separate
}

@MainActor
protocol AppleWatchCyclingReading {
    func requestReadAuthorization() async throws
    func completedRides(from cutoff: Date, through now: Date) async throws -> [AppleWatchCyclingSample]
}

struct AppleWatchCyclingState: Codable, Equatable {
    static let currentVersion = 1
    var version = Self.currentVersion
    var enabledFrom: Date?
    var rides: [UUID: AppleWatchRide] = [:]
    var choices: [UUID: AppleWatchRideChoice] = [:]
}

struct AppleWatchCyclingFile {
    let directory: URL

    private var url: URL { directory.appendingPathComponent("cycling.json") }

    func load() throws -> AppleWatchCyclingState {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return AppleWatchCyclingState()
        }
        let state = try JSONDecoder().decode(AppleWatchCyclingState.self, from: data)
        guard state.version == AppleWatchCyclingState.currentVersion else {
            throw CocoaError(.fileReadUnknown)
        }
        return state
    }

    func save(_ state: AppleWatchCyclingState) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Exclude the parent before the atomic replacement creates a new protected file.
        var directory = directory
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try directory.setResourceValues(resourceValues)
        try JSONEncoder().encode(state).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

@MainActor @Observable
final class AppleWatchCyclingSync {
    enum Status: Equatable {
        case idle, checking, noVisibleRides, upToDate, readFailed, storageUnavailable

        var label: String {
            switch self {
            case .idle: return "会在打开 PeakEra 时检查"
            case .checking: return "正在检查 Apple 健康"
            case .noVisibleRides: return "暂未读到新的 Apple Watch 骑行"
            case .upToDate: return "已检查 Apple Watch 骑行"
            case .readFailed: return "暂时无法读取 Apple 健康，将在下次打开时重试"
            case .storageUnavailable: return "暂时无法读取本机骑行存储"
            }
        }
    }

    private enum MatchError: LocalizedError {
        case rideUnavailable, candidateUnavailable

        var errorDescription: String? {
            switch self {
            case .rideUnavailable: return "这条 Apple Watch 骑行已不可用。"
            case .candidateUnavailable: return "这条手填记录已变更或关联到其他骑行，请返回后重新确认。"
            }
        }
    }

    private let reader: any AppleWatchCyclingReading
    private let file: AppleWatchCyclingFile?
    private let now: () -> Date
    private let timeZone: () -> TimeZone
    private var state = AppleWatchCyclingState()
    private var needsLoad: Bool
    private var authorizationID: UUID?
    private var refreshID: UUID?
    private(set) var status: Status = .idle
    private var cachedSortedRides: [AppleWatchRide] = []

    init(reader: any AppleWatchCyclingReading, file: AppleWatchCyclingFile?,
         now: @escaping () -> Date = { .now }, timeZone: @escaping () -> TimeZone = { .current }) {
        self.reader = reader
        self.file = file
        self.now = now
        self.timeZone = timeZone
        self.needsLoad = file != nil
        do { try loadIfNeeded() } catch { status = .storageUnavailable }
        rebuildSortedRides()
    }

    var isEnabled: Bool { state.enabledFrom != nil }
    var isRequestingAuthorization: Bool { authorizationID != nil }
    var rides: [AppleWatchRide] { cachedSortedRides }
    var choices: [UUID: AppleWatchRideChoice] { state.choices }

    private func rebuildSortedRides() {
        cachedSortedRides = state.rides.values.sorted {
            if $0.startDate != $1.startDate { return $0.startDate > $1.startDate }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    func setEnabled(_ enabled: Bool) async throws {
        try loadIfNeeded()
        if !enabled { authorizationID = nil }
        guard enabled != isEnabled else { return }
        if enabled {
            guard authorizationID == nil else { return }
            let request = UUID()
            authorizationID = request
            defer { if authorizationID == request { authorizationID = nil } }
            try await reader.requestReadAuthorization()
            guard authorizationID == request, !Task.isCancelled else { return }
            var next = state
            next.enabledFrom = now()
            try commit(next)
            authorizationID = nil
            await refreshIfEnabled()
        } else {
            var next = state
            next.enabledFrom = nil
            try commit(next)
            refreshID = nil
            status = .idle
        }
    }

    func refreshIfEnabled() async {
        do { try loadIfNeeded() } catch { return }
        guard let cutoff = state.enabledFrom, refreshID == nil else { return }
        let id = UUID()
        let upperBound = now()
        let fallbackZone = timeZone()
        refreshID = id
        status = .checking
        defer { if refreshID == id { refreshID = nil } }

        let samples: [AppleWatchCyclingSample]
        do {
            samples = try await reader.completedRides(from: cutoff, through: upperBound)
        } catch {
            if refreshID == id { status = Task.isCancelled ? .idle : .readFailed }
            return
        }
        guard refreshID == id else { return }
        guard !Task.isCancelled else {
            status = .idle
            return
        }

        // Matching choices may have changed while HealthKit was queried.
        var next = state
        var found = false
        for sample in samples where sample.endDate >= cutoff && sample.endDate <= upperBound
            && sample.endDate > sample.startDate && sample.duration.isFinite && sample.duration > 0 {
            found = true
            if var current = next.rides[sample.id] {
                current.absorbAvailableMetrics(from: sample)
                next.rides[sample.id] = current
            } else {
                next.rides[sample.id] = AppleWatchRide(sample: sample, fallbackTimeZone: fallbackZone)
            }
        }
        do {
            try commit(next)
            status = found ? .upToDate : .noVisibleRides
        } catch {
            status = .storageUnavailable
        }
    }

    func link(_ rideID: UUID, to manualRide: ManualCyclingRide) throws {
        guard let ride = state.rides[rideID] else { throw MatchError.rideUnavailable }
        guard manualRide.canMatch(ride),
              !state.choices.contains(where: { $0.key != rideID && $0.value == .linked(manualRide.id) })
        else { throw MatchError.candidateUnavailable }
        try setChoice(.linked(manualRide.id), for: rideID)
    }

    func keepSeparate(_ rideID: UUID) throws {
        try setChoice(.separate, for: rideID)
    }

    private func setChoice(_ choice: AppleWatchRideChoice, for rideID: UUID) throws {
        guard state.rides[rideID] != nil else { throw MatchError.rideUnavailable }
        var next = state
        next.choices[rideID] = choice
        try commit(next)
    }

    private func loadIfNeeded() throws {
        guard needsLoad, let file else { return }
        do {
            state = try file.load()
            rebuildSortedRides()
            needsLoad = false
            status = .idle
        } catch {
            status = .storageUnavailable
            throw error
        }
    }

    private func commit(_ next: AppleWatchCyclingState) throws {
        guard state != next else { return }
        try file?.save(next)
        state = next
        rebuildSortedRides()
    }
}
