import Foundation
import HealthKit

@MainActor
final class AppleWatchCyclingHealthKit: AppleWatchCyclingReading {
    private lazy var store = HKHealthStore()
    private let workoutType = HKObjectType.workoutType()
    private let distanceType = HKQuantityType(.distanceCycling)
    private let heartRateType = HKQuantityType(.heartRate)

    func requestReadAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw CocoaError(.featureUnsupported, userInfo: [
                NSLocalizedDescriptionKey: "这台设备不支持 Apple 健康。"
            ])
        }
        try await store.requestAuthorization(toShare: [], read: [workoutType, distanceType, heartRateType])
    }

    func completedRides(from cutoff: Date, through now: Date) async throws -> [AppleWatchCyclingSample] {
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForWorkouts(with: .cycling),
            HKQuery.predicateForSamples(withStart: cutoff, end: now, options: [.strictEndDate])
        ])
        let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [])
        return try await query.result(for: store).compactMap { workout in
            guard Self.isAppleWatch(productType: workout.sourceRevision.productType),
                  workout.metadata?[HKMetadataKeyWasUserEntered] as? Bool != true
            else { return nil }
            return AppleWatchCyclingSample(
                id: workout.uuid, startDate: workout.startDate, endDate: workout.endDate,
                duration: workout.duration,
                distanceMeters: workout.statistics(for: distanceType)?.sumQuantity()?.doubleValue(for: .meter()),
                averageHeartRate: workout.statistics(for: heartRateType)?.averageQuantity()?
                    .doubleValue(for: HKUnit.count().unitDivided(by: .minute())),
                timeZoneIdentifier: workout.metadata?[HKMetadataKeyTimeZone] as? String,
                kind: (workout.metadata?[HKMetadataKeyIndoorWorkout] as? Bool).map { $0 ? .indoor : .outdoor }
            )
        }
    }

    nonisolated static func isAppleWatch(productType: String?) -> Bool {
        guard let productType else { return false }
        return productType.range(of: "^[Ww]atch[0-9]+,[0-9]+$", options: .regularExpression) != nil
    }
}

@MainActor
struct DisabledAppleWatchCyclingReader: AppleWatchCyclingReading {
    func requestReadAuthorization() async throws { throw CocoaError(.featureUnsupported) }

    func completedRides(from cutoff: Date, through now: Date) async throws -> [AppleWatchCyclingSample] { [] }
}
