import Foundation
import HealthKit
import os

struct HealthBodySnapshot {
    let weightKg: Double?
    let weightDate: Date?
    let bodyFatPercent: Double?
    let bodyFatDate: Date?
    let date: Date

    init(
        weightKg: Double?,
        weightDate: Date? = nil,
        bodyFatPercent: Double?,
        bodyFatDate: Date? = nil,
        date: Date
    ) {
        self.weightKg = weightKg
        self.weightDate = weightDate ?? (weightKg == nil ? nil : date)
        self.bodyFatPercent = bodyFatPercent
        self.bodyFatDate = bodyFatDate ?? (bodyFatPercent == nil ? nil : date)
        self.date = date
    }

    /// Splits cross-day weight & body-fat samples so an older metric is never stamped onto a newer date.
    func datedEntries(calendar: Calendar = .current) -> [HealthBodySnapshot] {
        switch (weightKg, weightDate, bodyFatPercent, bodyFatDate) {
        case let (w?, wd?, bf?, bfd?):
            if calendar.isDate(wd, inSameDayAs: bfd) {
                return [HealthBodySnapshot(weightKg: w, weightDate: wd, bodyFatPercent: bf, bodyFatDate: bfd, date: max(wd, bfd))]
            }
            return [
                HealthBodySnapshot(weightKg: w, weightDate: wd, bodyFatPercent: nil, bodyFatDate: nil, date: wd),
                HealthBodySnapshot(weightKg: nil, weightDate: nil, bodyFatPercent: bf, bodyFatDate: bfd, date: bfd)
            ].sorted { $0.date < $1.date }
        case let (w?, wd?, nil, _):
            return [HealthBodySnapshot(weightKg: w, weightDate: wd, bodyFatPercent: nil, bodyFatDate: nil, date: wd)]
        case let (nil, _, bf?, bfd?):
            return [HealthBodySnapshot(weightKg: nil, weightDate: nil, bodyFatPercent: bf, bodyFatDate: bfd, date: bfd)]
        default:
            return []
        }
    }

    static func deduplicatedEntries(
        from entries: [HealthBodySnapshot],
        existing: [BodyMeasurement],
        calendar: Calendar = .current
    ) -> [HealthBodySnapshot] {
        let healthRows = existing.filter { $0.source == .healthKit }
        return entries.compactMap { entry in
            let sameDayRows = healthRows.filter { calendar.isDate($0.date, inSameDayAs: entry.date) }
            let newWeight: Double?
            if let weight = entry.weightKg,
               sameDayRows.contains(where: { $0.weightKg == weight }) {
                newWeight = nil
            } else {
                newWeight = entry.weightKg
            }
            let newBodyFat: Double?
            if let bodyFat = entry.bodyFatPercent,
               sameDayRows.contains(where: { $0.bodyFatPercent == bodyFat }) {
                newBodyFat = nil
            } else {
                newBodyFat = entry.bodyFatPercent
            }
            guard newWeight != nil || newBodyFat != nil else { return nil }
            let resolvedDate: Date
            switch (newWeight, newBodyFat) {
            case (.some, .some):
                resolvedDate = entry.date
            case (.some, .none):
                resolvedDate = entry.weightDate ?? entry.date
            case (.none, .some):
                resolvedDate = entry.bodyFatDate ?? entry.date
            case (.none, .none):
                return nil
            }
            return HealthBodySnapshot(
                weightKg: newWeight,
                weightDate: newWeight != nil ? (entry.weightDate ?? resolvedDate) : nil,
                bodyFatPercent: newBodyFat,
                bodyFatDate: newBodyFat != nil ? (entry.bodyFatDate ?? resolvedDate) : nil,
                date: resolvedDate
            )
        }
    }
}

final class HealthKitService {
    static let shared = HealthKitService()
    static let enabledKey = "healthKitEnabled"

    private let healthStoreLock = OSAllocatedUnfairLock<HKHealthStore?>(initialState: nil)
    private var healthStore: HKHealthStore {
        healthStoreLock.withLock { store in
            if let store { return store }
            let created = HKHealthStore()
            store = created
            return created
        }
    }
    private let healthDataAvailable: () -> Bool
    private let customWorkoutWriter: ((Date, Date) async throws -> Void)?
    private let arguments: [String]
    private let isXCTestHost: Bool

    init(
        arguments: [String] = CommandLine.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        healthDataAvailable: @escaping () -> Bool = HKHealthStore.isHealthDataAvailable,
        workoutWriter: ((Date, Date) async throws -> Void)? = nil
    ) {
        self.arguments = arguments
        self.isXCTestHost = environment["XCTestConfigurationFilePath"] != nil
        self.healthDataAvailable = healthDataAvailable
        self.customWorkoutWriter = workoutWriter
    }

    var isAvailable: Bool {
        healthDataAvailable()
    }

    var isWorkoutWriteAuthorized: Bool {
        guard isAvailable else { return false }
        return healthStore.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }

    @discardableResult
    func requestAuthorization() async throws -> Bool {
        guard isAvailable else {
            throw CocoaError(.featureUnsupported, userInfo: [
                NSLocalizedDescriptionKey: "这台设备不支持 Apple 健康。"
            ])
        }

        let workoutType = HKObjectType.workoutType()
        let weightType = HKObjectType.quantityType(forIdentifier: .bodyMass)!
        let bodyFatType = HKObjectType.quantityType(forIdentifier: .bodyFatPercentage)!
        try await healthStore.requestAuthorization(
            toShare: [workoutType],
            read: [workoutType, weightType, bodyFatType]
        )
        return healthStore.authorizationStatus(for: workoutType) == .sharingAuthorized
    }

    func saveWorkout(
        start: Date,
        end: Date,
        activityType: HKWorkoutActivityType = .traditionalStrengthTraining
    ) async throws {
        // Persistent UI tests deliberately bypass the in-memory store flag;
        // both UI modes and XCTest hosts must still suppress external writes.
        guard !arguments.contains("--ui-testing"),
              !arguments.contains("--ui-testing-persistent"),
              !isXCTestHost,
              isAvailable, end > start else { return }
        if let customWorkoutWriter {
            try await customWorkoutWriter(start, end)
            return
        }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = activityType
        configuration.locationType = .indoor

        let builder = HKWorkoutBuilder(
            healthStore: healthStore,
            configuration: configuration,
            device: .local()
        )
        try await builder.beginCollection(at: start)
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
    }

    func latestBodySnapshot() async throws -> HealthBodySnapshot? {
        guard isAvailable else { return nil }
        let weightType = HKObjectType.quantityType(forIdentifier: .bodyMass)!
        let bodyFatType = HKObjectType.quantityType(forIdentifier: .bodyFatPercentage)!
        async let weightSample = latestSample(for: weightType)
        async let bodyFatSample = latestSample(for: bodyFatType)
        let (weight, bodyFat) = try await (weightSample, bodyFatSample)

        guard weight != nil || bodyFat != nil else { return nil }
        let latestDate = max(weight?.endDate ?? .distantPast, bodyFat?.endDate ?? .distantPast)
        return HealthBodySnapshot(
            weightKg: weight?.quantity.doubleValue(for: .gramUnit(with: .kilo)),
            weightDate: weight?.endDate,
            bodyFatPercent: bodyFat.map { $0.quantity.doubleValue(for: .percent()) * 100 },
            bodyFatDate: bodyFat?.endDate,
            date: latestDate
        )
    }

    func weightKg(onOrBefore date: Date) async throws -> Double? {
        guard isAvailable else { return nil }
        let weightType = HKObjectType.quantityType(forIdentifier: .bodyMass)!
        let predicate = HKQuery.predicateForSamples(
            withStart: nil,
            end: date,
            options: .strictEndDate
        )
        return try await latestSample(for: weightType, predicate: predicate)?
            .quantity.doubleValue(for: .gramUnit(with: .kilo))
    }

    private func latestSample(
        for type: HKQuantityType,
        predicate: NSPredicate? = nil
    ) async throws -> HKQuantitySample? {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: 1,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: samples?.first as? HKQuantitySample)
                }
            }
            healthStore.execute(query)
        }
    }
}
