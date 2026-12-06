import SwiftData
import SwiftUI
import UIKit
import UserNotifications

struct RootView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var isPrepared = false
    @State private var needsDeferredPreparation = false
    @State private var editorialTab = 0
    @State private var preparationError: String?
    @State private var emergencyBackupURL: URL?
    @State private var emergencyBackupError: String?
    @State private var launchImportMessage: String?
    @State private var deliveredRestNotificationCount = 0
    @State private var pendingRestNotificationCount = 0
    @State private var notificationAuthorizationGranted = false
    @State private var notificationAlertsEnabled = false
    @State private var notificationLockScreenEnabled = false
    @State private var notificationCenterEnabled = false
    @State private var notificationSoundsEnabled = false
    @State private var notificationScheduledDeliveryEnabled = false
    @State private var workoutSaveIssues = WorkoutSaveIssueState()
    @State private var cycling = RootView.makeCyclingSync()

    @MainActor private static func makeCyclingSync() -> AppleWatchCyclingSync {
        let testing = CloudSyncRuntime.isUITesting || CloudSyncRuntime.usesPersistentUITestStore || CloudSyncRuntime.isTesting
        if testing {
            #if DEBUG
            if AppleWatchCyclingUITestFixture.isActive {
                let fixture = AppleWatchCyclingUITestFixture()
                return AppleWatchCyclingSync(reader: fixture, file: nil, now: fixture.clock)
            }
            #endif
            return AppleWatchCyclingSync(reader: DisabledAppleWatchCyclingReader(), file: nil)
        }
        let directory = URL.applicationSupportDirectory.appendingPathComponent("AppleWatchCycling", isDirectory: true)
        return AppleWatchCyclingSync(reader: AppleWatchCyclingHealthKit(),
            file: AppleWatchCyclingFile(directory: directory))
    }

    private var appContent: some View {
        Group {
            if isPrepared {
                if isHistoryUITest {
                    NavigationStack {
                        HistoryView().legacyTrainingScreen()
                    }
                    .environment(\.locale, Locale(identifier: "zh_Hans_CN"))
                } else {
                    VStack(spacing: 0) {
                        TabView(selection: $editorialTab) {
                            NavigationStack { EditorialTrainingHomeView() }.tag(0)
                                .tabItem { Label("训练", systemImage: "dumbbell") }.toolbar(.hidden, for: .tabBar)
                            NavigationStack { EditorialNutritionHomeView() }.tag(1)
                                .tabItem { Label("饮食", systemImage: "fork.knife") }.toolbar(.hidden, for: .tabBar)
                            NavigationStack { EditorialProgressHomeView(isSelected: editorialTab == 2) }.tag(2)
                                .tabItem { Label("进展", systemImage: "chart.xyaxis.line") }.toolbar(.hidden, for: .tabBar)
                            NavigationStack { EditorialProfileHomeView() }.tag(3)
                                .tabItem { Label("我的", systemImage: "person") }.toolbar(.hidden, for: .tabBar)
                        }
                        KeyboardAwareEditorialTabBar(selection: $editorialTab)
                    }.background(EditorialTheme.paper).tint(EditorialTheme.ink)
                        .environment(\.locale, Locale(identifier: "zh_Hans_CN"))
                }
            } else if let preparationError {
                ContentUnavailableView {
                    Label("无法载入训练数据", systemImage: "exclamationmark.triangle")
                } description: {
                    VStack(spacing: 8) {
                        Text(preparationError)
                        if let emergencyBackupError {
                            Text("备份导出失败：\(emergencyBackupError)")
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                } actions: {
                    Button("重试载入") {
                        self.preparationError = nil
                        emergencyBackupError = nil
                        Task { await runStartupPreparation() }
                    }
                    .buttonStyle(SprintPrimaryButtonStyle())
                    .accessibilityIdentifier("重试载入训练数据")

                    if let emergencyBackupURL {
                        ShareLink(item: emergencyBackupURL) {
                            Label("分享紧急备份", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(SprintSecondaryButtonStyle())
                        .accessibilityIdentifier("分享紧急备份")
                    } else {
                        Button("导出当前数据备份") {
                            do {
                                emergencyBackupURL = try DataExportService.createBackup(in: modelContext)
                                emergencyBackupError = nil
                            } catch {
                                emergencyBackupError = error.localizedDescription
                            }
                        }
                        .buttonStyle(SprintSecondaryButtonStyle())
                        .accessibilityIdentifier("导出紧急备份")
                    }
                }
            } else {
                ZStack {
                    AppTheme.background.ignoresSafeArea()
                    VStack(spacing: 16) {
                        ProgressView()
                            .tint(AppTheme.ink)
                        Text("正在准备训练计划…")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                }
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let saveIssue = workoutSaveIssues.issue {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(AppTheme.orange)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("训练保存失败")
                            .font(.subheadline.bold())
                            .accessibilityIdentifier("训练保存失败提示")
                        Text(saveIssue.retryFailedCount > 0
                            ? "重试仍未成功（第 \(saveIssue.retryFailedCount) 次），请保持 App 打开稍后再试。"
                            : "请保持 App 打开，重试确认草稿已保存。")
                            .font(.caption).foregroundStyle(AppTheme.secondaryText)
                    }
                    Spacer(minLength: 0)
                    Button { workoutSaveIssues.retry(in: modelContext) } label: {
                        Text("重试保存")
                            .font(.subheadline.bold())
                            .frame(minWidth: 84, minHeight: AppTheme.minimumTouchTarget)
                            .background(AppTheme.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(AppTheme.orange)
                    .accessibilityIdentifier("重试训练保存")
                }
                .padding(.horizontal, AppTheme.pageMargin)
                .padding(.vertical, 8)
                .background(AppTheme.elevatedSurface)
            }
            appContent.frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(cycling)
        }
        .sprintPage()
        .environment(workoutSaveIssues)
        .overlay(alignment: .top) {
            if isNotificationUITest {
                VStack(spacing: 2) {
                    Text("已送达休息通知 \(deliveredRestNotificationCount)")
                        .accessibilityIdentifier("已送达休息通知计数")
                    Text("待发送休息通知 \(pendingRestNotificationCount)")
                        .accessibilityIdentifier("待发送休息通知计数")
                    Text(notificationAuthorizationGranted ? "通知授权已通过" : "通知授权未通过")
                        .accessibilityIdentifier("通知授权状态")
                    Text(notificationAlertsEnabled ? "通知横幅已启用" : "通知横幅未启用")
                        .accessibilityIdentifier("通知横幅状态")
                    Text(notificationLockScreenEnabled ? "锁屏通知已启用" : "锁屏通知未启用")
                        .accessibilityIdentifier("锁屏通知状态")
                    Text(notificationCenterEnabled ? "通知中心已启用" : "通知中心未启用")
                        .accessibilityIdentifier("通知中心状态")
                    Text(notificationSoundsEnabled ? "通知声音已启用" : "通知声音未启用")
                        .accessibilityIdentifier("通知声音状态")
                    Text(notificationScheduledDeliveryEnabled ? "定时摘要已启用" : "定时摘要未启用")
                        .accessibilityIdentifier("定时摘要状态")
                    if let error = NotificationService.lastRestSchedulingErrorDescription {
                        Text("通知提交失败：\(error)")
                            .accessibilityIdentifier("通知提交错误")
                    }
                }
                .font(.caption2)
                .padding(4)
                .background(.black.opacity(0.8), in: Capsule())
            }
        }
        .alert("数据同步", isPresented: Binding(
            get: { launchImportMessage != nil },
            set: { if !$0 { launchImportMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { launchImportMessage = nil }
        } message: {
            Text(launchImportMessage ?? "")
        }
        .task {
            await runStartupPreparation()
        }
        .task {
            guard isNotificationUITest else { return }
            while !Task.isCancelled {
                await refreshDeliveredRestNotificationCount()
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        .onChange(of: isPrepared && scenePhase == .active, initial: true) { _, readyAndActive in
            guard readyAndActive else { return }
            Task {
                await retryDeferredPreparationIfNeeded()
                await cycling.refreshIfEnabled()
                _ = try? await HealthSnapshotExportService.shared.refreshRollingCache()
            }
        }
        .onChange(of: editorialTab) { _, _ in
            guard isPrepared, needsDeferredPreparation else { return }
            Task { await retryDeferredPreparationIfNeeded() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, isNotificationUITest else { return }
            Task { await refreshDeliveredRestNotificationCount() }
        }
    }

    @MainActor
    private func runStartupPreparation() async {
        guard !isPrepared else { return }
        do {
            #if DEBUG
            if CommandLine.arguments.contains("--ui-testing-reset-rest-notifications") {
                await resetRestNotificationsForTesting()
            }
            if CommandLine.arguments.contains("--ui-testing-request-notification-authorization") {
                _ = try? await NotificationService.requestAuthorization()
                await refreshDeliveredRestNotificationCount()
            }
            #endif
            let outcome = try SeedDataService.prepareIfNeededWithOutcome(
                in: modelContext,
                allowInitialSeed: CloudSyncRuntime.allowsInitialSeed
            )
            needsDeferredPreparation = outcome == .deferred
            #if DEBUG
            try prepareRetainedUITestFixturesIfRequested()
            #endif
            do {
                if let message = try await MealExchangeService.processLaunchRequestAsync(arguments: CommandLine.arguments, in: modelContext) {
                    launchImportMessage = message
                }
            } catch {
                launchImportMessage = "同步未完成：\(error.localizedDescription)"
            }
            if launchImportMessage == nil {
                do {
                    launchImportMessage = try importDeviceHistoryMergeIfRequested()
                        ?? importLaunchHistoryIfRequested()
                        ?? launchImportMessage
                } catch {
                    launchImportMessage = "同步未完成：\(error.localizedDescription)"
                    if let mergeFileName = deviceHistoryMergeFileName {
                        try? writeDeviceHistoryMergeReceipt(
                            DeviceHistoryMergeReceipt(
                                completedAt: .now,
                                sourceFile: mergeFileName,
                                summary: nil,
                                errorMessage: error.localizedDescription
                            )
                        )
                    } else if let importFileName = launchImportFileName {
                        try? writeLaunchImportReceipt(
                            LaunchImportReceipt(
                                completedAt: .now,
                                sourceFile: importFileName,
                                previewSessions: 0,
                                previewSets: 0,
                                importedSessions: 0,
                                skippedSessions: 0,
                                importedSets: 0,
                                createdExercises: 0,
                                errorMessage: error.localizedDescription
                            )
                        )
                    }
                }
            }
            isPrepared = true
            Task { @MainActor in
                try? await BodyweightVolumeMigration.backfillMissingSnapshotsFromHealth(in: modelContext)
                if CloudSyncRuntime.shouldSyncWorkoutReminders(),
                   let schedules = try? modelContext.fetch(FetchDescriptor<ScheduledWorkout>()) {
                    await NotificationService.syncWorkoutReminders(schedules)
                }
            }
        } catch {
            preparationError = error.localizedDescription
        }
    }

    @MainActor
    private func retryDeferredPreparationIfNeeded() async {
        guard needsDeferredPreparation, !modelContext.hasChanges else { return }
        let hasActiveWorkout = (try? modelContext.fetch(FetchDescriptor<WorkoutSession>()))?
            .contains(where: { $0.status == .inProgress }) ?? true
        guard !hasActiveWorkout else { return }
        if let outcome = try? SeedDataService.prepareIfNeededWithOutcome(
            in: modelContext,
            allowInitialSeed: CloudSyncRuntime.allowsInitialSeed
        ), outcome == .completed {
            needsDeferredPreparation = false
            if CloudSyncRuntime.shouldSyncWorkoutReminders(),
               let schedules = try? modelContext.fetch(FetchDescriptor<ScheduledWorkout>()) {
                await NotificationService.syncWorkoutReminders(schedules)
            }
        }
    }

    private var isHistoryUITest: Bool {
        #if DEBUG
        return CloudSyncRuntime.isTesting && CommandLine.arguments.contains("--ui-testing-history")
        #else
        return false
        #endif
    }

    private var isNotificationUITest: Bool {
        #if DEBUG
        return CloudSyncRuntime.isUITesting && CommandLine.arguments.contains("--ui-testing-notification-status")
        #else
        return false
        #endif
    }

    private func refreshDeliveredRestNotificationCount() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let delivered = await center.deliveredNotifications()
        let pending = await center.pendingNotificationRequests()
        notificationAuthorizationGranted = [
            UNAuthorizationStatus.authorized, .provisional, .ephemeral
        ].contains(settings.authorizationStatus)
        notificationAlertsEnabled = settings.alertSetting == .enabled
        notificationLockScreenEnabled = settings.lockScreenSetting == .enabled
        notificationCenterEnabled = settings.notificationCenterSetting == .enabled
        notificationSoundsEnabled = settings.soundSetting == .enabled
        notificationScheduledDeliveryEnabled = settings.scheduledDeliverySetting == .enabled
        deliveredRestNotificationCount = delivered.filter {
            NotificationService.isRestRequestIdentifier($0.request.identifier)
        }.count
        pendingRestNotificationCount = pending.filter {
            NotificationService.isRestRequestIdentifier($0.identifier)
        }.count
    }

    private func resetRestNotificationsForTesting() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let pendingIdentifiers = pending.map(\.identifier).filter(NotificationService.isRestRequestIdentifier)
        center.removePendingNotificationRequests(withIdentifiers: pendingIdentifiers)
        let delivered = await center.deliveredNotifications()
        let deliveredIdentifiers = delivered.map(\.request.identifier).filter(NotificationService.isRestRequestIdentifier)
        center.removeDeliveredNotifications(withIdentifiers: deliveredIdentifiers)
        await refreshDeliveredRestNotificationCount()
    }

    private var launchImportFileName: String? { secureLaunchFileName(prefix: "--history-import-file=") }
    private var deviceHistoryMergeFileName: String? { secureLaunchFileName(prefix: "--history-merge-file=") }

    private func secureLaunchFileName(prefix: String) -> String? {
        guard let argument = CommandLine.arguments.first(where: { $0.hasPrefix(prefix) }) else { return nil }
        let rawName = String(argument.dropFirst(prefix.count))
        let fileName = URL(fileURLWithPath: rawName).lastPathComponent
        guard !fileName.isEmpty, rawName == fileName else { return nil }
        return fileName
    }

    @MainActor
    private func importDeviceHistoryMergeIfRequested() throws -> String? {
        guard let fileName = deviceHistoryMergeFileName else { return nil }
        let sourceURL = URL.documentsDirectory.appendingPathComponent(fileName)
        let data = try Data(contentsOf: sourceURL)
        let summary = try DeviceHistoryMergeService.importPackage(data, into: modelContext)
        try writeDeviceHistoryMergeReceipt(
            DeviceHistoryMergeReceipt(
                completedAt: .now,
                sourceFile: fileName,
                summary: summary,
                errorMessage: nil
            )
        )
        return "已无损合并 \(summary.importedSessions) 场训练、\(summary.importedSessionExercises) 个动作快照和 \(summary.importedSetLogs) 条组记录；跳过 \(summary.skippedSessions) 场已有训练。"
    }

    @MainActor
    private func importLaunchHistoryIfRequested() throws -> String? {
        guard let fileName = launchImportFileName else { return nil }
        let sourceURL = URL.documentsDirectory.appendingPathComponent(fileName)
        let data = try Data(contentsOf: sourceURL)
        let preview = try HistoricalWorkoutCSVService.preview(data, in: modelContext)
        let summary = try HistoricalWorkoutCSVService.importCSV(data, into: modelContext)
        try writeLaunchImportReceipt(
            LaunchImportReceipt(
                completedAt: .now,
                sourceFile: fileName,
                previewSessions: preview.sessions,
                previewSets: preview.sets,
                importedSessions: summary.importedSessions,
                skippedSessions: summary.skippedSessions,
                importedSets: summary.importedSets,
                createdExercises: summary.createdExercises,
                errorMessage: nil
            )
        )
        return "已同步 \(summary.importedSessions) 场训练、\(summary.importedSets) 个完成组；新建 \(summary.createdExercises) 个动作，跳过 \(summary.skippedSessions) 场重复记录。"
    }

    private func writeLaunchImportReceipt(_ receipt: LaunchImportReceipt) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(receipt)
        try data.write(
            to: URL.documentsDirectory.appendingPathComponent("history-import-receipt.json"),
            options: .atomic
        )
    }

    private func writeDeviceHistoryMergeReceipt(_ receipt: DeviceHistoryMergeReceipt) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(receipt)
        try data.write(
            to: URL.documentsDirectory.appendingPathComponent("device-history-merge-receipt.json"),
            options: .atomic
        )
    }
}

private struct KeyboardAwareEditorialTabBar: View {
    @Binding var selection: Int
    @State private var keyboardVisible = false

    private var hasPresentedSheet: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController?.presentedViewController != nil
    }

    var body: some View {
        Group {
            if !keyboardVisible {
                EditorialTabBar(selection: $selection)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: keyboardVisible)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            guard !hasPresentedSheet else { return }
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
    }
}

private struct LaunchImportReceipt: Codable {
    let completedAt: Date
    let sourceFile: String
    let previewSessions: Int
    let previewSets: Int
    let importedSessions: Int
    let skippedSessions: Int
    let importedSets: Int
    let createdExercises: Int
    let errorMessage: String?
}

private struct DeviceHistoryMergeReceipt: Codable {
    let completedAt: Date
    let sourceFile: String
    let summary: DeviceHistoryMergeSummary?
    let errorMessage: String?
}
