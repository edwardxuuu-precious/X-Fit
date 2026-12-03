import Foundation
import UserNotifications

protocol RestNotificationCenter: Sendable {
    func add(_ request: UNNotificationRequest) async throws
    func removePending(withIdentifiers identifiers: [String]) async
    func removeDelivered(withIdentifiers identifiers: [String]) async
}

struct WorkoutReminderSnapshot: Sendable, Equatable {
    let id: UUID
    let templateName: String
    let displayDate: Date
}

protocol WorkoutReminderNotificationCenter: Sendable {
    func pendingRequestIdentifiers() async -> [String]
    func removePending(withIdentifiers identifiers: [String]) async
    func add(_ request: UNNotificationRequest) async throws
}

private struct SystemWorkoutReminderNotificationCenter: WorkoutReminderNotificationCenter, @unchecked Sendable {
    func pendingRequestIdentifiers() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
    }

    func removePending(withIdentifiers identifiers: [String]) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }
}

actor WorkoutReminderSyncCoordinator {
    static let shared = WorkoutReminderSyncCoordinator()
    private var latestGeneration: UInt64 = 0
    private var tail: Task<Void, Never>?

    func sync(
        generation: UInt64,
        enabled: Bool,
        hour: Int,
        minute: Int,
        snapshots: [WorkoutReminderSnapshot],
        workoutPrefix: String,
        now: Date = .now,
        calendar: Calendar = .current,
        limit: Int = NotificationService.maxPendingWorkoutReminders,
        center: any WorkoutReminderNotificationCenter = SystemWorkoutReminderNotificationCenter()
    ) async {
        latestGeneration = max(latestGeneration, generation)
        let previous = tail
        let current = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            guard await self.isCurrent(generation) else { return }

            let pending = await center.pendingRequestIdentifiers()
            guard await self.isCurrent(generation) else { return }

            let oldIdentifiers = pending.filter { $0.hasPrefix(workoutPrefix) }
            if !oldIdentifiers.isEmpty {
                await center.removePending(withIdentifiers: oldIdentifiers)
            }
            guard enabled, await self.isCurrent(generation) else { return }

            let requests = NotificationService.buildWorkoutReminderRequests(
                from: snapshots,
                workoutPrefix: workoutPrefix,
                now: now,
                calendar: calendar,
                hour: hour,
                minute: minute,
                limit: limit
            )
            for request in requests {
                guard await self.isCurrent(generation) else { return }
                do {
                    try await center.add(request)
                } catch {
                    continue
                }
            }
        }
        tail = current
        await current.value
    }

    private func isCurrent(_ generation: UInt64) -> Bool {
        generation == latestGeneration
    }
}

enum NotificationService {
    static let workoutEnabledKey = "workoutRemindersEnabled"
    static let workoutHourKey = "workoutReminderHour"
    static let workoutMinuteKey = "workoutReminderMinute"
    static let restEnabledKey = "restTimerNotificationsEnabled"
    static let maxPendingWorkoutReminders = 48

    private static let workoutPrefix = "xfit.workout."
    private static let restPrefix = "xfit.rest."
    @MainActor private static var workoutSyncGeneration: UInt64 = 0
    @MainActor private(set) static var lastRestSchedulingErrorDescription: String?

    private static var activeDefaults: UserDefaults {
#if DEBUG
        if CloudSyncRuntime.isUITesting,
           let suite = UserDefaults(suiteName: "com.edward.FitnessApp.UITestingPreferences") {
            return suite
        }
#endif
        return .standard
    }

    static func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func buildWorkoutReminderRequests(
        from snapshots: [WorkoutReminderSnapshot],
        workoutPrefix: String = workoutPrefix,
        now: Date = .now,
        calendar: Calendar = .current,
        hour: Int,
        minute: Int,
        limit: Int = maxPendingWorkoutReminders
    ) -> [UNNotificationRequest] {
        guard limit > 0 else { return [] }
        let latest = now.addingDays(30)
        var candidates: [(reminderDate: Date, snapshot: WorkoutReminderSnapshot)] = []
        candidates.reserveCapacity(snapshots.count)

        for snapshot in snapshots {
            guard snapshot.displayDate <= latest else { continue }
            var components = calendar.dateComponents([.year, .month, .day], from: snapshot.displayDate)
            components.hour = hour
            components.minute = minute
            guard let reminderDate = calendar.date(from: components), reminderDate > now else { continue }
            candidates.append((reminderDate, snapshot))
        }

        candidates.sort { lhs, rhs in
            if lhs.reminderDate != rhs.reminderDate {
                return lhs.reminderDate < rhs.reminderDate
            }
            return lhs.snapshot.id.uuidString < rhs.snapshot.id.uuidString
        }

        return candidates.prefix(limit).map { entry in
            let content = UNMutableNotificationContent()
            content.title = "今天的训练"
            content.body = "\(entry.snapshot.templateName) 已经准备好，打开 PeakEra 开始记录。"
            content.sound = .default
            content.userInfo = ["scheduleID": entry.snapshot.id.uuidString]

            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: entry.reminderDate),
                repeats: false
            )
            return UNNotificationRequest(
                identifier: workoutPrefix + entry.snapshot.id.uuidString,
                content: content,
                trigger: trigger
            )
        }
    }

    @MainActor
    static func syncWorkoutReminders(_ schedules: [ScheduledWorkout]) async {
        guard CloudSyncRuntime.shouldSyncWorkoutReminders() else { return }
        let defaults = activeDefaults
        let enabled = defaults.bool(forKey: workoutEnabledKey)
        let hour = defaults.object(forKey: workoutHourKey) as? Int ?? 18
        let minute = defaults.object(forKey: workoutMinuteKey) as? Int ?? 0
        let snapshots: [WorkoutReminderSnapshot] = enabled
            ? schedules.compactMap { schedule in
                guard schedule.status == .planned else { return nil }
                return WorkoutReminderSnapshot(
                    id: schedule.id,
                    templateName: schedule.templateName,
                    displayDate: TrainingScheduleDate.displayDate(schedule)
                )
            }
            : []
        workoutSyncGeneration &+= 1
        let generation = workoutSyncGeneration
        await WorkoutReminderSyncCoordinator.shared.sync(
            generation: generation,
            enabled: enabled,
            hour: hour,
            minute: minute,
            snapshots: snapshots,
            workoutPrefix: workoutPrefix
        )
    }

    static func restRequestIdentifier(sessionID: UUID) -> String {
        restPrefix + sessionID.uuidString
    }

    static func isRestRequestIdentifier(_ identifier: String) -> Bool {
        identifier.hasPrefix(restPrefix)
    }

    static func makeRestEndRequest(sessionID: UUID, at endDate: Date) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "休息结束"
        content.body = "下一组可以开始了。"
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, endDate.timeIntervalSinceNow),
            repeats: false
        )
        return UNNotificationRequest(
            identifier: restRequestIdentifier(sessionID: sessionID),
            content: content,
            trigger: trigger
        )
    }

    @MainActor
    static func scheduleRestEnd(sessionID: UUID, at endDate: Date) {
        let defaults = activeDefaults
        guard defaults.object(forKey: restEnabledKey) == nil
                || defaults.bool(forKey: restEnabledKey) else { return }
        let request = makeRestEndRequest(sessionID: sessionID, at: endDate)
        lastRestSchedulingErrorDescription = nil

        // Submit immediately from the user's tap. Deferring this call to a new
        // MainActor task can leave the request unscheduled when the app is sent
        // to the background immediately after completing a set. Adding another
        // request with the same identifier replaces the existing request.
        let center = UNUserNotificationCenter.current()
        center.add(request) { error in
            Task { @MainActor in
                lastRestSchedulingErrorDescription = error?.localizedDescription
            }
        }
        guard !CloudSyncRuntime.isUITesting else { return }
        Task {
            let status = await center.notificationSettings().authorizationStatus
            guard status == .notDetermined else { return }
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard granted, endDate > .now else { return }
            try? await center.add(makeRestEndRequest(sessionID: sessionID, at: endDate))
        }
    }

    @MainActor
    static func cancelRestEnd(sessionID: UUID) {
        let identifier = restRequestIdentifier(sessionID: sessionID)
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [identifier]
        )
        UNUserNotificationCenter.current().removeDeliveredNotifications(
            withIdentifiers: [identifier]
        )
    }

    @MainActor
    static func cancelAllRestEnd() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let identifiers = requests.map(\.identifier).filter(isRestRequestIdentifier)
            guard !identifiers.isEmpty else { return }
            center.removePendingNotificationRequests(withIdentifiers: identifiers)
        }
        center.getDeliveredNotifications { notifications in
            let identifiers = notifications.map(\.request.identifier).filter(isRestRequestIdentifier)
            guard !identifiers.isEmpty else { return }
            center.removeDeliveredNotifications(withIdentifiers: identifiers)
        }
    }

    static func replaceRestEndRequest(
        _ request: UNNotificationRequest,
        identifier: String,
        using center: any RestNotificationCenter
    ) async throws {
        await center.removePending(withIdentifiers: [identifier])
        try await center.add(request)
    }

    static func cancelRestEndRequest(
        identifier: String,
        using center: any RestNotificationCenter
    ) async {
        await center.removePending(withIdentifiers: [identifier])
    }

}
