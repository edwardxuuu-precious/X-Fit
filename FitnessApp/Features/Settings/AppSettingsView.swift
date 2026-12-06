import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct AppSettingsView: View {
    enum Mode: String, CaseIterable {
        case preferences = "通用"
        case data = "数据"
    }

    @State private var selectedMode: Mode

    init(initialMode: Mode = .preferences) {
        _selectedMode = State(initialValue: initialMode)
    }

    @Environment(AppleWatchCyclingSync.self) private var cycling
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(NotificationService.workoutEnabledKey) private var workoutRemindersEnabled = false
    @AppStorage(NotificationService.workoutHourKey) private var workoutReminderHour = 18
    @AppStorage(NotificationService.workoutMinuteKey) private var workoutReminderMinute = 0
    @AppStorage(NotificationService.restEnabledKey) private var restNotificationsEnabled = true
    @AppStorage(HealthKitService.enabledKey) private var healthKitEnabled = false

    @State private var notificationStatus = "未检查"
    @State private var healthStatus = "未连接"
    @State private var isImportingHealth = false
    @State private var isBusyWithData = false
    @State private var backupURL: URL?
    @State private var csvURL: URL?
    @State private var showImporter = false
    @State private var pendingBackupData: Data?
    @State private var backupPreview: BackupPreview?
    @State private var showImportConfirmation = false
    @State private var resultMessage: String?
    @State private var errorMessage: String?

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: workoutReminderHour, minute: workoutReminderMinute, second: 0, of: .now) ?? .now
        } set: { date in
            workoutReminderHour = Calendar.current.component(.hour, from: date)
            workoutReminderMinute = Calendar.current.component(.minute, from: date)
            let schedules = fetchSchedulesForReminders()
            Task { await NotificationService.syncWorkoutReminders(schedules) }
        }
    }

    private var dataStorageDescription: String {
        if !CloudSyncRuntime.isDisabled {
            return "数据保存在本机并通过私人 iCloud 同步，支持导出 JSON / CSV。"
        }
        return "数据保存在本机，支持导出 JSON / CSV。"
    }

    var body: some View {
        VStack(spacing: 0) {
            modeSelector
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    if selectedMode == .preferences {
                        SprintPageHeader(title: "设置", icon: "slider.horizontal.3")
                        reminderCard
                        healthCard
                        #if DEBUG
                        NavigationLink {
                            DesignSystemGalleryView()
                        } label: {
                            settingsAction("UI 组件图鉴", detail: "色彩、6 级字阶与公共组件", icon: "swatchpalette.fill")
                        }
                        .buttonStyle(.plain)
                        .cardSurface(padding: 0)
                        .accessibilityIdentifier("设置-UI组件图鉴")
                        #endif
                    } else {
                        dataCard
                    }
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 8) {
                            Image("BrandMark").resizable().scaledToFit()
                                .frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .accessibilityHidden(true)
                            Text(appVersionText).font(.subheadline.weight(.semibold))
                            Text(dataStorageDescription)
                                .font(.caption).foregroundStyle(AppTheme.secondaryText)
                            VStack(alignment: .leading, spacing: 4) {
                                Link("动作感受表情：OpenMoji", destination: URL(string: "https://openmoji.org/")!)
                                    .frame(minHeight: AppTheme.minimumTouchTarget, alignment: .leading)
                                    .accessibilityIdentifier("设置-OpenMoji")
                                Link("许可：CC BY-SA 4.0", destination: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!)
                                    .frame(minHeight: AppTheme.minimumTouchTarget, alignment: .leading)
                                    .accessibilityIdentifier("设置-表情许可")
                                Text("线稿已裁切并随主题着色。")
                            }
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText)
                            .tint(AppTheme.secondaryText)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
                    } label: {
                        Text("关于 PeakEra")
                            .frame(minHeight: AppTheme.minimumTouchTarget, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .font(.subheadline).tint(AppTheme.secondaryText)
                    .padding(.vertical, 6)
                    .accessibilityIdentifier("设置-关于")
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
        }
        .sprintPage()
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task {
            await refreshExternalStatuses()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task { await refreshExternalStatuses() }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleImportSelection(result)
        }
        .confirmationDialog(
            "导入 PeakEra 备份？",
            isPresented: $showImportConfirmation,
            titleVisibility: .visible
        ) {
            Button("导入缺失记录") { importPendingBackup() }
            Button("取消", role: .cancel) {
                pendingBackupData = nil
                backupPreview = nil
            }
        } message: {
            if let preview = backupPreview {
                Text("将检查 \(preview.total) 条记录，已有数据自动跳过。")
            }
        }
        .alert("完成", isPresented: Binding(
            get: { resultMessage != nil },
            set: { if !$0 { resultMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { resultMessage = nil }
        } message: {
            Text(resultMessage ?? "")
        }
        .alert("操作失败", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "未知错误")
        }
    }

    private var modeSelector: some View {
        HStack(spacing: 4) {
            ForEach(Mode.allCases, id: \.self) { mode in
                Button {
                    selectedMode = mode
                } label: {
                    modeLabel(mode)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selectedMode == mode ? Color.black : AppTheme.secondaryText)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selectedMode == mode ? AppTheme.accent : .clear, in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("设置-\(mode.rawValue)")
                .accessibilityAddTraits(selectedMode == mode ? .isSelected : [])
            }
        }.padding(4).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func modeLabel(_ mode: Mode) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            // Decorative symbols otherwise force two-character labels onto
            // separate lines and consume the small screen's scroll viewport.
            Text(mode.rawValue)
        } else {
            Label(mode.rawValue, systemImage: mode == .preferences ? "slider.horizontal.3" : "externaldrive")
        }
    }

    private var appVersionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "未知"
        let build = info?["CFBundleVersion"] as? String ?? "未知"
        return "PeakEra \(version) (\(build))"
    }

    private var reminderCard: some View {
        VStack(spacing: 0) {
            Toggle(isOn: Binding(
                get: { workoutRemindersEnabled },
                set: { enabled in setWorkoutReminders(enabled) }
            )) {
                settingsLabel("训练日提醒", detail: notificationStatus, icon: "bell.badge.fill")
            }
            .tint(AppTheme.ink)
            .padding(14)

            if workoutRemindersEnabled {
                Divider().overlay(AppTheme.line).padding(.leading, 54)
                DatePicker("默认提醒时间", selection: reminderTime, displayedComponents: .hourAndMinute)
                    .padding(14)
            }

            Divider().overlay(AppTheme.line).padding(.leading, 54)
            Toggle(isOn: Binding(
                get: { restNotificationsEnabled },
                set: { enabled in setRestNotifications(enabled) }
            )) {
                settingsLabel("休息结束提醒", detail: "锁屏或切到后台时仍提醒", icon: "timer")
            }
            .tint(AppTheme.ink)
            .padding(14)
        }
        .cardSurface(padding: 0, cornerRadius: 18)
    }

    private var healthCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            settingsLabel("Apple 健康", detail: healthStatus, icon: "heart.fill")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { healthActions }
                VStack(alignment: .leading, spacing: 10) { healthActions }
            }
            DisclosureGroup("数据同步范围") {
                Text("写入已完成力量训练；身体数据仅主动导入时读取。")
                    .font(AppTheme.Typography.caption).foregroundStyle(AppTheme.secondaryText)
                    .padding(.top, 8)
            }
            .font(AppTheme.Typography.caption).tint(AppTheme.secondaryText)
            .accessibilityIdentifier("设置-健康数据说明")
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Toggle("同步 Apple Watch 骑行", isOn: Binding(
                    get: { cycling.isEnabled }, set: { enabled in
                        Task {
                            do { try await cycling.setEnabled(enabled) }
                            catch { errorMessage = "未能更改骑行同步。\(error.localizedDescription)" }
                        }
                    }
                ))
                .tint(AppTheme.ink)
                .disabled(cycling.isRequestingAuthorization)
                .accessibilityIdentifier("设置-同步 Apple Watch 骑行")
                Text("打开 App 时同步新完成的骑行摘要。")
                    .font(AppTheme.Typography.caption).foregroundStyle(AppTheme.secondaryText)
                if cycling.isEnabled || cycling.status == .storageUnavailable || cycling.isRequestingAuthorization {
                    Text(cycling.isRequestingAuthorization ? "正在请求读取权限" : cycling.status.label)
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                        .accessibilityIdentifier("设置-骑行同步状态")
                }
            }
            Divider()
            HealthSnapshotExportSettingsSection(
                onMessage: { resultMessage = $0 },
                onError: { errorMessage = $0 }
            )
        }.cardSurface()
    }

    @ViewBuilder
    private var healthActions: some View {
        Button(healthKitEnabled ? "重新授权" : "连接") { connectHealthKit() }
            .buttonStyle(SprintSecondaryButtonStyle())
            .disabled(isImportingHealth)
        if healthKitEnabled {
            Button(isImportingHealth ? "正在导入…" : "导入身体数据") { importHealthBodyData() }
                .buttonStyle(SprintSecondaryButtonStyle())
                .disabled(isImportingHealth)
        }
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 14) {
                SprintPageHeader(title: "数据", icon: "externaldrive")
                Button { prepareBackup() } label: {
                    Label(isBusyWithData ? "正在处理…" : "生成 JSON 备份", systemImage: "arrow.up.doc")
                }
                .buttonStyle(SprintPrimaryButtonStyle())
                .disabled(isBusyWithData)
                .accessibilityIdentifier("设置-生成备份")
                if let backupURL {
                    ShareLink(item: backupURL) {
                        Label("分享最新备份", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                    }.tint(AppTheme.ink)
                }
            }.padding(.vertical, 4)

            VStack(spacing: 0) {
                NavigationLink { HistoricalWorkoutImportView().legacyTrainingScreen() } label: {
                    settingsAction("导入历史训练", detail: "预览并核对逐组记录", icon: "square.and.arrow.down")
                }.accessibilityIdentifier("设置-导入历史训练")
                Divider().overlay(AppTheme.line).padding(.leading, 64)
                Button { showImporter = true } label: {
                    settingsAction("导入 JSON", detail: "预检后补入缺失记录", icon: "arrow.down.doc")
                }
                .disabled(isBusyWithData)
                .accessibilityIdentifier("设置-导入备份")
                Divider().overlay(AppTheme.line).padding(.leading, 64)
                Button { prepareCSV() } label: {
                    settingsAction("导出训练 CSV", detail: "逐组重量、次数与 RIR", icon: "tablecells")
                }
                .disabled(isBusyWithData)
                .accessibilityIdentifier("设置-生成训练CSV")
                if let csvURL {
                    ShareLink(item: csvURL) {
                        Label("分享最新 CSV", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                    }.tint(AppTheme.ink).padding(.bottom, 8)
                }
            }.buttonStyle(.plain).cardSurface(padding: 0)

            DisclosureGroup("备份格式说明") {
                Text("JSON 用于备份恢复；CSV 用于查看逐组记录。")
                    .font(AppTheme.Typography.caption).foregroundStyle(AppTheme.secondaryText).padding(.top, 8)
            }
            .font(AppTheme.Typography.bodyRegular).tint(AppTheme.secondaryText)
            .accessibilityIdentifier("设置-备份说明")
        }
    }

    private func settingsAction(_ title: String, detail: String, icon: String) -> some View {
        HStack(spacing: 12) {
            settingsLabel(title, detail: detail, icon: icon)
            Image(systemName: "chevron.right")
                .font(dynamicTypeSize.isAccessibilitySize ? .system(size: 16, weight: .bold) : AppTheme.Typography.caption.weight(.bold))
                .foregroundStyle(AppTheme.secondaryText).accessibilityHidden(true)
        }.padding(16).frame(minHeight: 64).contentShape(Rectangle())
    }

    @ViewBuilder
    private func settingsLabel(_ title: String, detail: String, icon: String) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(AppTheme.Typography.body).foregroundStyle(AppTheme.ink)
                Text(detail).font(AppTheme.Typography.caption).foregroundStyle(AppTheme.secondaryText)
            }.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        } else {
        HStack(spacing: 12) {
            SprintIcon(systemName: icon, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(AppTheme.Typography.body)
                    .foregroundStyle(AppTheme.ink)
                Text(detail)
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            Spacer()
        }
        }
    }

    private func fetchSchedulesForReminders() -> [ScheduledWorkout] {
        (try? modelContext.fetch(FetchDescriptor<ScheduledWorkout>())) ?? []
    }

    private func setWorkoutReminders(_ enabled: Bool) {
        guard enabled else {
            workoutRemindersEnabled = false
            let schedules = fetchSchedulesForReminders()
            Task {
                await NotificationService.syncWorkoutReminders(schedules)
                await refreshNotificationStatus()
            }
            return
        }

        let schedules = fetchSchedulesForReminders()
        Task {
            do {
                let granted = try await NotificationService.requestAuthorization()
                workoutRemindersEnabled = granted
                await NotificationService.syncWorkoutReminders(schedules)
                await refreshNotificationStatus()
            } catch {
                workoutRemindersEnabled = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func setRestNotifications(_ enabled: Bool) {
        guard enabled else {
            restNotificationsEnabled = false
            NotificationService.cancelAllRestEnd()
            return
        }
        Task {
            do {
                let granted = try await NotificationService.requestAuthorization()
                restNotificationsEnabled = granted
                await refreshNotificationStatus()
            } catch {
                restNotificationsEnabled = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func refreshExternalStatuses() async {
        await refreshNotificationStatus()
        refreshHealthStatus()
    }

    private func refreshHealthStatus() {
        guard HealthKitService.shared.isAvailable else {
            healthStatus = "当前设备不支持 Apple 健康"
            return
        }
        guard healthKitEnabled else {
            healthStatus = "未启用"
            return
        }
        if HealthKitService.shared.isWorkoutWriteAuthorized {
            healthStatus = "已授权；完成训练后自动写入"
        } else {
            healthStatus = "已连接（仅读取身体数据；可在“健康”中开启训练写入）"
        }
    }

    private func refreshNotificationStatus() async {
        switch await NotificationService.authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            notificationStatus = "系统通知已授权"
        case .denied:
            notificationStatus = "系统通知已拒绝，请到设置中开启"
        case .notDetermined:
            notificationStatus = "尚未请求系统权限"
        @unknown default:
            notificationStatus = "状态未知"
        }
    }

    private func connectHealthKit() {
        Task {
            do {
                let writeAuthorized = try await HealthKitService.shared.requestAuthorization()
                healthKitEnabled = true
                healthStatus = writeAuthorized
                    ? "已授权；完成训练后自动写入"
                    : "已连接（仅读取身体数据；可在“健康”中开启训练写入）"
            } catch {
                healthKitEnabled = false
                healthStatus = "授权失败"
                errorMessage = error.localizedDescription
            }
        }
    }

    private func importHealthBodyData() {
        guard !isImportingHealth else { return }
        isImportingHealth = true
        Task {
            defer { isImportingHealth = false }
            do {
                guard let snapshot = try await HealthKitService.shared.latestBodySnapshot() else {
                    resultMessage = "Apple 健康里暂时没有可读取的体重或体脂数据。"
                    return
                }
                let entries = snapshot.datedEntries()
                guard !entries.isEmpty else {
                    resultMessage = "Apple 健康里暂时没有可读取的体重或体脂数据。"
                    return
                }
                let existing = try modelContext.fetch(FetchDescriptor<BodyMeasurement>())
                let newEntries = HealthBodySnapshot.deduplicatedEntries(from: entries, existing: existing)
                guard !newEntries.isEmpty else {
                    resultMessage = "这条 Apple 健康身体数据已经导入过了。"
                    return
                }
                let previousAutosave = modelContext.autosaveEnabled
                modelContext.autosaveEnabled = false
                defer { modelContext.autosaveEnabled = previousAutosave }
                do {
                    for entry in newEntries {
                        modelContext.insert(BodyMeasurement(
                            date: entry.date,
                            weightKg: entry.weightKg,
                            bodyFatPercent: entry.bodyFatPercent,
                            source: .healthKit
                        ))
                    }
                    try modelContext.save()
                } catch {
                    modelContext.rollback()
                    throw error
                }
                resultMessage = newEntries.count == 1
                    ? "已导入 Apple 健康中最新的身体数据。"
                    : "已按各自测量日期导入 \(newEntries.count) 条 Apple 健康身体数据。"
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func prepareBackup() {
        guard !isBusyWithData else { return }
        isBusyWithData = true
        defer { isBusyWithData = false }
        do {
            backupURL = try DataExportService.createBackup(in: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func prepareCSV() {
        guard !isBusyWithData else { return }
        isBusyWithData = true
        defer { isBusyWithData = false }
        do {
            csvURL = try DataExportService.createCSV(in: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleImportSelection(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let data = try DataExportService.loadBackupData(from: url)
            backupPreview = try DataExportService.preview(data)
            pendingBackupData = data
            showImportConfirmation = true
        } catch {
            pendingBackupData = nil
            backupPreview = nil
            errorMessage = error.localizedDescription
        }
    }

    private func importPendingBackup() {
        guard !isBusyWithData, let data = pendingBackupData else { return }
        isBusyWithData = true
        defer {
            isBusyWithData = false
            pendingBackupData = nil
            backupPreview = nil
        }
        do {
            let summary = try DataExportService.importBackup(data, into: modelContext)
            resultMessage = "导入 \(summary.imported) 条记录，跳过 \(summary.skipped) 条已有记录。"
                + (summary.warning.map { "\n\($0)" } ?? "")
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct HealthSnapshotExportSettingsSection: View {
    @AppStorage(HealthSnapshotExportService.enabledKey) private var isEnabled = false
    @AppStorage(HealthSnapshotExportService.lastRefreshAtKey) private var lastRefreshAt: Double = 0
    @State private var isWorking = false
    let onMessage: (String) -> Void
    let onError: (String) -> Void

    private var statusText: String {
        guard isEnabled else { return "未开启" }
        guard lastRefreshAt > 0 else { return "已授权；打开 App 时自动刷新近 14 天快照" }
        let date = Date(timeIntervalSince1970: lastRefreshAt)
        return "最近刷新：" + date.formatted(.dateTime.month().day().hour().minute())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("健康摘要只读导出（Mac 复盘）")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                Text("仅本机读取步数、步行/骑行距离、活动能量、锻炼时长、睡眠、静息心率、HRV 与体能训练，供配对 Mac 无线只读复盘，不上传云端。")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                Text(statusText)
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityIdentifier("设置-健康摘要状态")
            }
            HStack(spacing: 10) {
                Button(isWorking ? "处理中…" : (isEnabled ? "重新授权" : "授权读取")) {
                    authorizeAndRefresh()
                }
                .buttonStyle(SprintSecondaryButtonStyle())
                .disabled(isWorking)
                .accessibilityIdentifier("设置-授权健康摘要")

                if isEnabled {
                    Button(isWorking ? "刷新中…" : "立即刷新") {
                        refreshNow()
                    }
                    .buttonStyle(SprintSecondaryButtonStyle())
                    .disabled(isWorking)
                    .accessibilityIdentifier("设置-刷新健康摘要")
                }
            }
        }
    }

    private func authorizeAndRefresh() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await HealthSnapshotExportService.shared.requestReadOnlyAuthorization()
                isEnabled = true
                if let pkg = try await HealthSnapshotExportService.shared.refreshRollingCache(days: 14, force: true) {
                    onMessage("已授权并刷新近 \(pkg.dailySummaries.count) 天健康摘要（含 \(pkg.workouts.count) 场体能训练）。现在可在 Mac 无线拉取。")
                } else {
                    onMessage("已完成健康摘要只读授权。")
                }
            } catch {
                onError(error.localizedDescription)
            }
        }
    }

    private func refreshNow() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                if let pkg = try await HealthSnapshotExportService.shared.refreshRollingCache(days: 14, force: true) {
                    onMessage("已刷新近 \(pkg.dailySummaries.count) 天健康摘要（含 \(pkg.workouts.count) 场体能训练）。")
                } else {
                    onMessage("当前设备暂无法读取 Apple 健康快照。")
                }
            } catch {
                onError(error.localizedDescription)
            }
        }
    }
}
