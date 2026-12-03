import Foundation
import SwiftData

enum RemoteScheduleAdjustmentKind: String, Codable, Equatable {
    case reschedule
    case swap
}

enum RemoteScheduleAdjustmentAction: Codable, Equatable {
    case reschedule(
        scheduleID: UUID,
        expectedFromLocalDay: String,
        targetLocalDay: String,
        timeZoneIdentifier: String
    )
    case swap(
        firstScheduleID: UUID,
        expectedFirstLocalDay: String,
        secondScheduleID: UUID,
        expectedSecondLocalDay: String,
        timeZoneIdentifier: String
    )

    private enum CodingKeys: String, CodingKey {
        case kind
        case scheduleID
        case expectedFromLocalDay
        case targetLocalDay
        case firstScheduleID
        case expectedFirstLocalDay
        case secondScheduleID
        case expectedSecondLocalDay
        case timeZoneIdentifier
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(RemoteScheduleAdjustmentKind.self, forKey: .kind)
        let timeZoneIdentifier = try container.decode(String.self, forKey: .timeZoneIdentifier)
        switch kind {
        case .reschedule:
            self = .reschedule(
                scheduleID: try container.decode(UUID.self, forKey: .scheduleID),
                expectedFromLocalDay: try container.decode(String.self, forKey: .expectedFromLocalDay),
                targetLocalDay: try container.decode(String.self, forKey: .targetLocalDay),
                timeZoneIdentifier: timeZoneIdentifier
            )
        case .swap:
            self = .swap(
                firstScheduleID: try container.decode(UUID.self, forKey: .firstScheduleID),
                expectedFirstLocalDay: try container.decode(String.self, forKey: .expectedFirstLocalDay),
                secondScheduleID: try container.decode(UUID.self, forKey: .secondScheduleID),
                expectedSecondLocalDay: try container.decode(String.self, forKey: .expectedSecondLocalDay),
                timeZoneIdentifier: timeZoneIdentifier
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .reschedule(scheduleID, expectedFromLocalDay, targetLocalDay, timeZoneIdentifier):
            try container.encode(RemoteScheduleAdjustmentKind.reschedule, forKey: .kind)
            try container.encode(scheduleID, forKey: .scheduleID)
            try container.encode(expectedFromLocalDay, forKey: .expectedFromLocalDay)
            try container.encode(targetLocalDay, forKey: .targetLocalDay)
            try container.encode(timeZoneIdentifier, forKey: .timeZoneIdentifier)
        case let .swap(firstScheduleID, expectedFirstLocalDay, secondScheduleID, expectedSecondLocalDay, timeZoneIdentifier):
            try container.encode(RemoteScheduleAdjustmentKind.swap, forKey: .kind)
            try container.encode(firstScheduleID, forKey: .firstScheduleID)
            try container.encode(expectedFirstLocalDay, forKey: .expectedFirstLocalDay)
            try container.encode(secondScheduleID, forKey: .secondScheduleID)
            try container.encode(expectedSecondLocalDay, forKey: .expectedSecondLocalDay)
            try container.encode(timeZoneIdentifier, forKey: .timeZoneIdentifier)
        }
    }

    var kind: RemoteScheduleAdjustmentKind {
        switch self {
        case .reschedule: return .reschedule
        case .swap: return .swap
        }
    }

    var timeZoneIdentifier: String {
        switch self {
        case let .reschedule(_, _, _, timeZoneIdentifier),
             let .swap(_, _, _, _, timeZoneIdentifier):
            return timeZoneIdentifier
        }
    }
}

struct RemoteScheduleAdjustmentPacket: Codable, Equatable {
    let version: Int
    let confirmationReference: String
    let reason: String
    let action: RemoteScheduleAdjustmentAction
}

struct RemoteScheduleAdjustmentRecord: Codable, Equatable {
    let scheduleID: UUID
    let templateName: String
    let previousLocalDay: String
    let currentLocalDay: String
    let timeZoneIdentifier: String
    let statusRaw: String
    let dailyAdjustmentCount: Int
    let weeklyAdjustmentCounts: [Int]
}

struct RemoteScheduleAdjustmentResult: Codable, Equatable {
    let applied: Bool
    let kind: RemoteScheduleAdjustmentKind
    let confirmationReference: String
    let schedules: [RemoteScheduleAdjustmentRecord]
}

enum RemoteScheduleAdjustmentError: LocalizedError, Equatable {
    case invalidPacket(String)
    case scheduleNotFound(UUID)
    case staleScheduleState(String)

    var errorDescription: String? {
        switch self {
        case .invalidPacket(let detail):
            return "日程调整包无效：\(detail)。未写入。"
        case .scheduleNotFound(let id):
            return "未找到目标日程（\(id.uuidString)），未修改记录。"
        case .staleScheduleState(let detail):
            return "日程当前状态与预期不一致：\(detail)。未写入。"
        }
    }
}

@MainActor
enum RemoteScheduleAdjustmentService {
    private enum ValidatedTarget {
        case reschedule(
            scheduleID: UUID,
            expectedFromLocalDay: String,
            targetLocalDay: String,
            targetAnchor: Date
        )
        case swap(
            firstScheduleID: UUID,
            expectedFirstLocalDay: String,
            firstAnchor: Date,
            secondScheduleID: UUID,
            expectedSecondLocalDay: String,
            secondAnchor: Date
        )
    }

    static func apply(
        _ packet: RemoteScheduleAdjustmentPacket,
        in context: ModelContext,
        commit: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> RemoteScheduleAdjustmentResult {
        let (confirmationReference, zone, target) = try validateBoundary(packet)
        guard !context.hasChanges else { throw ScheduleServiceError.unsavedChanges }
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())

        switch target {
        case let .reschedule(scheduleID, expectedFromLocalDay, targetLocalDay, targetAnchor):
            let schedule = try uniqueSchedule(id: scheduleID, in: schedules, zone: zone)
            let currentDay = TrainingScheduleDate.localDay(schedule, timeZone: zone)
            if currentDay == expectedFromLocalDay {
                try ScheduleService.validateUnstarted(schedule, in: context)
                guard schedule.status == .planned else { throw ScheduleServiceError.immutableSchedule }
                _ = try ScheduleService.rescheduleManaged(
                    schedule,
                    to: targetAnchor,
                    timeZone: zone,
                    in: context,
                    commit: commit
                )
                let record = try buildRecord(
                    for: schedule,
                    previousLocalDay: expectedFromLocalDay,
                    timeZone: zone,
                    in: context
                )
                return RemoteScheduleAdjustmentResult(
                    applied: true,
                    kind: .reschedule,
                    confirmationReference: confirmationReference,
                    schedules: [record]
                )
            } else if currentDay == targetLocalDay {
                let record = try verifyRescheduledPostCondition(
                    for: schedule,
                    from: expectedFromLocalDay,
                    to: targetLocalDay,
                    anchor: targetAnchor,
                    timeZone: zone,
                    in: context
                )
                return RemoteScheduleAdjustmentResult(
                    applied: false,
                    kind: .reschedule,
                    confirmationReference: confirmationReference,
                    schedules: [record]
                )
            } else {
                throw RemoteScheduleAdjustmentError.staleScheduleState("日程当前位于 \(currentDay)")
            }

        case let .swap(firstID, expectedFirstDay, firstAnchor, secondID, expectedSecondDay, secondAnchor):
            let first = try uniqueSchedule(id: firstID, in: schedules, zone: zone)
            let second = try uniqueSchedule(id: secondID, in: schedules, zone: zone)
            let firstCurrentDay = TrainingScheduleDate.localDay(first, timeZone: zone)
            let secondCurrentDay = TrainingScheduleDate.localDay(second, timeZone: zone)

            if firstCurrentDay == expectedFirstDay && secondCurrentDay == expectedSecondDay {
                let preview = try ScheduleService.previewSwap(
                    firstID: firstID,
                    secondID: secondID,
                    timeZone: zone,
                    in: context
                )
                guard preview.first.localDay == expectedFirstDay,
                      preview.second.localDay == expectedSecondDay else {
                    throw RemoteScheduleAdjustmentError.staleScheduleState("互换日程日期与预期不一致")
                }
                try ScheduleService.swap(preview, in: context, commit: commit)
                let firstRecord = try buildRecord(
                    for: first,
                    previousLocalDay: expectedFirstDay,
                    timeZone: zone,
                    in: context
                )
                let secondRecord = try buildRecord(
                    for: second,
                    previousLocalDay: expectedSecondDay,
                    timeZone: zone,
                    in: context
                )
                return RemoteScheduleAdjustmentResult(
                    applied: true,
                    kind: .swap,
                    confirmationReference: confirmationReference,
                    schedules: [firstRecord, secondRecord]
                )
            } else if firstCurrentDay == expectedSecondDay && secondCurrentDay == expectedFirstDay {
                let firstRecord = try verifyRescheduledPostCondition(
                    for: first,
                    from: expectedFirstDay,
                    to: expectedSecondDay,
                    anchor: secondAnchor,
                    timeZone: zone,
                    in: context
                )
                let secondRecord = try verifyRescheduledPostCondition(
                    for: second,
                    from: expectedSecondDay,
                    to: expectedFirstDay,
                    anchor: firstAnchor,
                    timeZone: zone,
                    in: context
                )
                return RemoteScheduleAdjustmentResult(
                    applied: false,
                    kind: .swap,
                    confirmationReference: confirmationReference,
                    schedules: [firstRecord, secondRecord]
                )
            } else {
                throw RemoteScheduleAdjustmentError.staleScheduleState(
                    "两项日程当前分别位于 \(firstCurrentDay) 与 \(secondCurrentDay)"
                )
            }
        }
    }

    private static func validateBoundary(
        _ packet: RemoteScheduleAdjustmentPacket
    ) throws -> (confirmationReference: String, zone: TimeZone, target: ValidatedTarget) {
        guard packet.version == 1 else {
            throw RemoteScheduleAdjustmentError.invalidPacket("版本不受支持")
        }
        let trimmedRef = packet.confirmationReference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRef.isEmpty, trimmedRef.utf8.count <= 4096 else {
            throw RemoteScheduleAdjustmentError.invalidPacket("缺少有效的确认依据")
        }
        let trimmedReason = packet.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedReason.isEmpty, trimmedReason.utf8.count <= 4096 else {
            throw RemoteScheduleAdjustmentError.invalidPacket("缺少有效的调整说明")
        }
        guard let zone = TimeZone(identifier: packet.action.timeZoneIdentifier) else {
            throw RemoteScheduleAdjustmentError.invalidPacket("时区标识无效")
        }

        switch packet.action {
        case let .reschedule(scheduleID, expectedFromLocalDay, targetLocalDay, _):
            guard expectedFromLocalDay != targetLocalDay,
                  MealLocalDay.date(expectedFromLocalDay, timeZone: zone) != nil,
                  let targetAnchor = MealLocalDay.date(targetLocalDay, timeZone: zone) else {
                throw RemoteScheduleAdjustmentError.invalidPacket("改期日期无效或目标日与原日相同")
            }
            return (
                trimmedRef,
                zone,
                .reschedule(
                    scheduleID: scheduleID,
                    expectedFromLocalDay: expectedFromLocalDay,
                    targetLocalDay: targetLocalDay,
                    targetAnchor: targetAnchor
                )
            )
        case let .swap(firstScheduleID, expectedFirstLocalDay, secondScheduleID, expectedSecondLocalDay, _):
            guard firstScheduleID != secondScheduleID,
                  expectedFirstLocalDay != expectedSecondLocalDay,
                  let firstAnchor = MealLocalDay.date(expectedFirstLocalDay, timeZone: zone),
                  let secondAnchor = MealLocalDay.date(expectedSecondLocalDay, timeZone: zone) else {
                throw RemoteScheduleAdjustmentError.invalidPacket("互换日程标识或日期无效")
            }
            return (
                trimmedRef,
                zone,
                .swap(
                    firstScheduleID: firstScheduleID,
                    expectedFirstLocalDay: expectedFirstLocalDay,
                    firstAnchor: firstAnchor,
                    secondScheduleID: secondScheduleID,
                    expectedSecondLocalDay: expectedSecondLocalDay,
                    secondAnchor: secondAnchor
                )
            )
        }
    }

    private static func uniqueSchedule(
        id: UUID,
        in schedules: [ScheduledWorkout],
        zone: TimeZone
    ) throws -> ScheduledWorkout {
        let matches = schedules.filter { $0.id == id }
        guard !matches.isEmpty else {
            throw RemoteScheduleAdjustmentError.scheduleNotFound(id)
        }
        guard matches.count == 1, let schedule = matches.first else {
            throw RemoteScheduleAdjustmentError.staleScheduleState("日程标识重复")
        }
        if let plannedZone = schedule.plannedTimeZoneIdentifier, plannedZone != zone.identifier {
            throw RemoteScheduleAdjustmentError.staleScheduleState("日程时区 \(plannedZone) 与预期时区 \(zone.identifier) 不一致")
        }
        return schedule
    }

    private static func buildRecord(
        for schedule: ScheduledWorkout,
        previousLocalDay: String,
        timeZone: TimeZone,
        in context: ModelContext
    ) throws -> RemoteScheduleAdjustmentRecord {
        let capture = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
        let history = try ConfirmedTrainingPlanService.recordedScheduleAdjustments(for: schedule, capture: capture)
        return record(for: schedule, previousLocalDay: previousLocalDay, history: history, timeZone: timeZone)
    }

    private static func verifyRescheduledPostCondition(
        for schedule: ScheduledWorkout,
        from expectedFromLocalDay: String,
        to targetLocalDay: String,
        anchor targetAnchor: Date,
        timeZone: TimeZone,
        in context: ModelContext
    ) throws -> RemoteScheduleAdjustmentRecord {
        try ScheduleService.validateUnstarted(schedule, in: context)
        guard schedule.status == .planned else { throw ScheduleServiceError.immutableSchedule }
        guard schedule.plannedLocalDay == targetLocalDay,
              schedule.plannedTimeZoneIdentifier == timeZone.identifier,
              schedule.plannedDate == targetAnchor,
              schedule.originalPlannedDate != nil else {
            throw RemoteScheduleAdjustmentError.staleScheduleState("日程锚点或原始日期不符合已改期状态")
        }
        let capture = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: context)
        let history = try ConfirmedTrainingPlanService.recordedScheduleAdjustments(for: schedule, capture: capture)
        if let daily = history.daily {
            guard let last = daily.last(where: { $0.kind == "reschedule" }),
                  last.before.localDay == expectedFromLocalDay,
                  last.after.localDay == targetLocalDay else {
                throw RemoteScheduleAdjustmentError.staleScheduleState("单日确认调整记录与目标改期不一致")
            }
        }
        for weeklyList in history.weekly {
            guard let last = weeklyList.last(where: { $0.kind == "reschedule" }),
                  last.before.localDay == expectedFromLocalDay,
                  last.after.localDay == targetLocalDay else {
                throw RemoteScheduleAdjustmentError.staleScheduleState("周计划确认调整记录与目标改期不一致")
            }
        }
        return record(for: schedule, previousLocalDay: expectedFromLocalDay, history: history, timeZone: timeZone)
    }

    private static func record(
        for schedule: ScheduledWorkout,
        previousLocalDay: String,
        history: ConfirmedScheduleAdjustmentHistory,
        timeZone: TimeZone
    ) -> RemoteScheduleAdjustmentRecord {
        RemoteScheduleAdjustmentRecord(
            scheduleID: schedule.id,
            templateName: schedule.templateName,
            previousLocalDay: previousLocalDay,
            currentLocalDay: TrainingScheduleDate.localDay(schedule, timeZone: timeZone),
            timeZoneIdentifier: schedule.plannedTimeZoneIdentifier ?? timeZone.identifier,
            statusRaw: schedule.statusRaw,
            dailyAdjustmentCount: history.daily?.count ?? 0,
            weeklyAdjustmentCounts: history.weekly.map(\.count)
        )
    }
}
