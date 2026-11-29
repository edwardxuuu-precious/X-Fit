import Foundation

enum BackupTestWire {
    static func legacy(_ object: [String: Any], version: Int) -> [String: Any] {
        let dateKeys: Set<String> = ["exportedAt", "createdAt", "updatedAt", "date", "plannedDate",
            "plannedForDate", "originalPlannedDate", "reminderDate", "startedAt", "completedAt",
            "restEndDate", "exerciseStartedAt", "exerciseCompletedAt", "bodyWeightSnapshotSourceDate",
            "restStartedAt", "restEndedAt", "endedAt", "effectiveAt", "effectiveDate", "startDate",
            "endDate", "measuredAt", "weekStart", "weekEnd", "originalDate", "terminologyReviewedAt",
            "capturedAt", "reviewedAt"]
        let formatter = ISO8601DateFormatter()
        func convert(_ value: Any, key: String = "") -> Any {
            if key == "preciseDates" { return value }
            if dateKeys.contains(key), let encoded = value as? String,
               let bits = UInt64(encoded), String(bits) == encoded {
                return formatter.string(from: Date(timeIntervalSinceReferenceDate: Double(bitPattern: bits)))
            }
            if let dictionary = value as? [String: Any] {
                return dictionary.mapValues { $0 }.reduce(into: [String: Any]()) { result, entry in
                    result[entry.key] = convert(entry.value, key: entry.key)
                }
            }
            if let array = value as? [Any] { return array.map { convert($0) } }
            return value
        }
        var result = convert(object) as! [String: Any]
        result["schemaVersion"] = version
        return result
    }
}
