import Charts
import SwiftData
import SwiftUI

struct BodyMeasurementsView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]

    @State private var showQuickEditor = false
    @State private var fullEditor: BodyEditorRoute?

    private var latestWeight: BodyWeightDailyValue? {
        BodyMeasurementService.dailyRepresentativeWeights(from: measurements).last
    }

    private var latestBodyFat: BodyMeasurement? {
        measurements.first { measurement in
            guard let value = measurement.bodyFatPercent else { return false }
            return value.isFinite && value > 0
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                SprintPageHeader(title: "身体记录", icon: "figure.arms.open")
                latestCard
                Button {
                    fullEditor = BodyEditorRoute(measurement: nil)
                } label: {
                    Label("记录体脂与围度", systemImage: "ruler")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(SprintSecondaryButtonStyle())
                .accessibilityIdentifier("记录完整身体数据")

                BodyWeightTrendCard(measurements: measurements)
                (dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout())) {
                    Text("近期记录").font(.headline.bold())
                    if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                    NavigationLink { BodyMeasurementHistoryView() } label: {
                        Text("查看全部（\(measurements.count)）").font(.caption.bold())
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("身体历史-查看全部")
                }

                if measurements.isEmpty {
                    ContentUnavailableView(
                        "还没有身体数据",
                        systemImage: "scalemass",
                        description: Text("先记录一次体重，趋势会从这里开始。")
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                } else {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(measurements.prefix(3)) { measurement in
                            BodyMeasurementHistoryRow(measurement: measurement)
                        }
                    }
                    .accessibilityIdentifier("身体历史-近期")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.immediately)
        .sprintPage()
        .navigationTitle("身体数据")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    traceQuickWeight("button.action")
                    showQuickEditor = true
                } label: {
                    Label("快速记录体重", systemImage: "plus")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityIdentifier("快速记录体重")
            }
        }
        .sheet(isPresented: $showQuickEditor) {
            QuickBodyWeightEntryView()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.light)
                .tint(AppTheme.ink)
                .onAppear { traceQuickWeight("sheet.appear") }
                .onDisappear { traceQuickWeight("sheet.disappear") }
        }
        .onChange(of: showQuickEditor) { _, presented in
            traceQuickWeight(presented ? "presentation.true" : "presentation.false")
        }
        .sheet(item: $fullEditor) { route in
            BodyMeasurementEditorView(measurement: route.measurement)
                .preferredColorScheme(.light)
                .tint(AppTheme.ink)
        }
    }

    // Bounded diagnosis only: no user values, database writes or production logging.
    private func traceQuickWeight(_ event: String) {
#if DEBUG
        guard CloudSyncRuntime.isTesting, CloudSyncRuntime.isUITesting,
              CommandLine.arguments.contains("--ui-testing-quick-weight-diagnostics") else { return }
        NSLog("XFitQuickWeightTrace %@", event)
#endif
    }

    private var latestCard: some View {
        LazyVGrid(columns: [GridItem(dynamicTypeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: 145), alignment: .leading)], spacing: 14) {
            bodyMetric(
                title: latestWeight.map { sourceAndDate($0) } ?? "体重",
                value: latestWeight.map { "\(TrainingFormatters.weight($0.weightKg)) kg" } ?? "—",
                icon: "scalemass.fill"
            )
            bodyMetric(
                title: latestBodyFat.map { "\($0.source == .healthKit ? "Apple 健康" : "PeakEra") · 体脂" } ?? "体脂",
                value: latestBodyFat?.bodyFatPercent.map { "\(TrainingFormatters.weight($0))%" } ?? "—",
                icon: "percent"
            )
        }
        .accessibilityIdentifier("身体数据最新摘要")
    }

    private func bodyMetric(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SprintIcon(systemName: icon, size: 40)
            Text(value)
                .font(.title.bold().monospacedDigit())
                .foregroundStyle(AppTheme.ink)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func sourceAndDate(_ value: BodyWeightDailyValue) -> String {
        let source = value.source == .healthKit ? "Apple 健康" : "PeakEra"
        return "\(source) · \(value.date.formatted(.dateTime.month().day()))"
    }
}

private struct BodyMeasurementHistoryRow: View {
    let measurement: BodyMeasurement

    private var values: String {
        var parts: [String] = []
        if let value = measurement.weightKg { parts.append("\(TrainingFormatters.weight(value)) kg") }
        if let value = measurement.bodyFatPercent { parts.append("体脂 \(TrainingFormatters.weight(value))%") }
        if let value = measurement.waistCm { parts.append("腰 \(TrainingFormatters.weight(value)) cm") }
        if let value = measurement.chestCm { parts.append("胸 \(TrainingFormatters.weight(value)) cm") }
        if let value = measurement.armCm { parts.append("臂 \(TrainingFormatters.weight(value)) cm") }
        return parts.isEmpty ? "无测量数值" : parts.joined(separator: " · ")
    }

    var body: some View {
        NavigationLink { BodyMeasurementDetailView(measurement: measurement) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(measurement.date, format: .dateTime.year().month().day().hour().minute())
                        .font(.subheadline.bold())
                    Text(values).font(.subheadline.monospacedDigit())
                    Text(measurement.sourceRaw == BodyMeasurementSource.healthKit.rawValue ? "Apple 健康" : measurement.sourceRaw == BodyMeasurementSource.manual.rawValue ? "PeakEra 手动" : measurement.sourceRaw)
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(AppTheme.secondaryText)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(AppTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .cardSurface(padding: 14, cornerRadius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("身体历史-记录-\(measurement.id.uuidString)")
    }
}

private struct BodyMeasurementHistoryView: View {
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 10) {
                if measurements.isEmpty {
                    ContentUnavailableView("暂无身体记录", systemImage: "waveform.path.ecg",
                        description: Text("已保存的体重、腰围等记录会显示在这里。"))
                } else {
                    ForEach(measurements) { measurement in
                        BodyMeasurementHistoryRow(measurement: measurement)
                    }
                }
            }
            .padding(AppTheme.pageMargin)
        }
        .sprintPage()
        .navigationTitle("全部身体记录")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct BodyMeasurementDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let measurement: BodyMeasurement
    @State private var showingEditor = false
    @State private var confirmingDelete = false
    @State private var deleted = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            if !deleted {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label(measurement.date.formatted(date: .complete, time: .shortened), systemImage: "calendar")
                            .font(.subheadline.bold())
                        if let value = measurement.weightKg { metric("体重", value: value, unit: "kg") }
                        if let value = measurement.bodyFatPercent { metric("体脂", value: value, unit: "%") }
                        if let value = measurement.waistCm { metric("腰围", value: value, unit: "cm") }
                        if let value = measurement.chestCm { metric("胸围", value: value, unit: "cm") }
                        if let value = measurement.armCm { metric("臂围", value: value, unit: "cm") }
                    }.cardSurface()
                    VStack(alignment: .leading, spacing: 12) {
                        Text("来源与备注").font(.headline.bold())
                        Text("原始来源：\(localizedSource(measurement.sourceRaw))")
                        if measurement.sourceRaw == BodyMeasurementSource.healthKit.rawValue {
                            Label("来自 Apple 健康，只读", systemImage: "lock")
                        }
                        if !measurement.notes.isEmpty { Text(measurement.notes).textSelection(.enabled) }
                        Text("创建于 \(measurement.createdAt.formatted(date: .complete, time: .shortened))")
                        Text("更新于 \(measurement.updatedAt.formatted(date: .complete, time: .shortened))")
                    }
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .cardSurface()
                    if measurement.sourceRaw == BodyMeasurementSource.manual.rawValue {
                        Button { showingEditor = true } label: {
                            Label("编辑记录", systemImage: "pencil").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(SprintSecondaryButtonStyle())
                        .accessibilityIdentifier("身体详情-编辑")
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Label("删除记录", systemImage: "trash").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .accessibilityIdentifier("身体详情-删除")
                    }
                }
                .padding(20)
            }
        }
        .sprintPage()
        .navigationTitle("身体记录详情")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingEditor) {
            if !deleted {
                BodyMeasurementEditorView(measurement: measurement)
                    .preferredColorScheme(.light).tint(AppTheme.ink)
            }
        }
        .confirmationDialog("删除这条身体记录？", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("删除记录", role: .destructive) { delete() }
            Button("取消", role: .cancel) {}
        }
        .alert("删除失败", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "未知错误") }
    }

    private func localizedSource(_ raw: String) -> String {
        switch raw {
        case BodyMeasurementSource.healthKit.rawValue: return "Apple 健康"
        case BodyMeasurementSource.manual.rawValue: return "PeakEra 手动"
        default: return raw
        }
    }

    private func metric(_ title: String, value: Double, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(AppTheme.secondaryText)
            Text("\(TrainingFormatters.weight(value)) \(unit)").font(.title3.bold().monospacedDigit())
        }
    }

    private func delete() {
        guard !deleted, measurement.sourceRaw == BodyMeasurementSource.manual.rawValue else { return }
        guard !modelContext.hasChanges else {
            errorMessage = "还有尚未保存的修改，请先完成保存或取消，再删除这条记录。"
            return
        }
        modelContext.delete(measurement)
        do {
            try modelContext.save()
            deleted = true
            dismiss()
        } catch {
            modelContext.rollback()
            errorMessage = error.localizedDescription
        }
    }
}

struct BodyWeightTrendCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let measurements: [BodyMeasurement]
    var showsHistoryLink = false

    @State private var period: BodyWeightTrendPeriod = .oneMonth

    var body: some View {
        let currentDailyValues = BodyMeasurementService.dailyRepresentativeWeights(from: measurements)
        let currentPoints = BodyMeasurementService.filteredTrendPoints(
            BodyMeasurementService.trendPoints(from: currentDailyValues),
            period: period
        )
        let currentChange: Double? = {
            guard let first = currentPoints.first, let last = currentPoints.last, first.id != last.id else { return nil }
            return last.weightKg - first.weightKg
        }()
        let headerLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        let legendLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 14))
        return VStack(alignment: .leading, spacing: 16) {
            headerLayout {
                VStack(alignment: .leading, spacing: 4) {
                    Label("体重趋势", systemImage: "chart.line.uptrend.xyaxis")
                        .font(.headline.bold())
                        .foregroundStyle(AppTheme.ink)
                    if let latest = currentDailyValues.last {
                        Text("\(TrainingFormatters.weight(latest.weightKg)) kg")
                            .font(AppTheme.Typography.pageTitle.monospacedDigit())
                            .foregroundStyle(AppTheme.ink)
                    } else {
                        Text("暂无记录")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                if let currentChange {
                    VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                        Text(currentChange == 0 ? "0 kg" : String(format: "%+.1f kg", currentChange))
                            .font(.subheadline.bold().monospacedDigit())
                            .foregroundStyle(AppTheme.ink)
                        Text("本周期")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                }
            }

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Text("周期").font(.caption).foregroundStyle(AppTheme.secondaryText)
                    Picker("体重趋势周期", selection: $period) {
                        ForEach(BodyWeightTrendPeriod.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.menu).labelsHidden()
                    .accessibilityIdentifier("体重趋势周期")
                }
            } else {
                Picker("体重趋势周期", selection: $period) {
                    ForEach(BodyWeightTrendPeriod.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("体重趋势周期")
            }

            if currentPoints.isEmpty {
                VStack(spacing: 12) {
                    SprintIcon(systemName: "chart.line.uptrend.xyaxis", size: 46)
                    Text("记录后显示每日值与 7 日均线")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText)
                }.frame(maxWidth: .infinity, minHeight: 150)
            } else {
                Chart {
                    ForEach(currentPoints) { point in
                        PointMark(
                            x: .value("日期", point.date),
                            y: .value("每日体重", point.weightKg)
                        )
                        .foregroundStyle(AppTheme.secondaryText.opacity(0.75))
                        .symbolSize(24)
                    }
                    ForEach(currentPoints.filter { $0.movingAverageKg != nil }) { point in
                        LineMark(
                            x: .value("日期", point.date),
                            y: .value("7 日均线", point.movingAverageKg ?? point.weightKg)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(AppTheme.ink)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartLegend(.hidden)
                .frame(height: 180).sprintChart()
                .accessibilityIdentifier("体重趋势图")

                legendLayout {
                    Label("每日值", systemImage: "circle.fill")
                    Label("7 日均线", systemImage: "line.diagonal")
                }
                .font(.caption2)
                .foregroundStyle(AppTheme.secondaryText)
            }

            if showsHistoryLink {
                NavigationLink(destination: BodyMeasurementsView()) {
                    Label("查看完整记录", systemImage: "arrow.right")
                        .font(.caption.bold())
                        .foregroundStyle(AppTheme.ink)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("查看完整身体记录")
            }
        }
        .cardSurface()
        .accessibilityIdentifier("身体数据趋势卡片")
    }
}

struct QuickBodyWeightEntryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]

    @State private var weightText = ""
    @State private var date = Date.now
    @State private var showsMore = false
    @State private var bodyFatText = ""
    @State private var waistText = ""
    @State private var chestText = ""
    @State private var armText = ""
    @State private var notes = ""
    @State private var errorMessage: String?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case weight, bodyFat, waist, chest, arm, notes
    }

    private var latestWeight: Double? {
        BodyMeasurementService.dailyRepresentativeWeights(from: measurements).last?.weightKg
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 7) {
                        Label("体重", systemImage: "scalemass")
                            .font(.caption.bold())
                            .foregroundStyle(AppTheme.secondaryText)
                            .contentShape(Rectangle())
                            .onTapGesture { focusedField = nil }
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Button { adjustWeight(by: -0.1) } label: {
                                Image(systemName: "minus")
                                    .frame(width: 44, height: 44)
                                    .background(AppTheme.elevatedSurface, in: Circle())
                            }
                            .accessibilityLabel("体重减少 0.1 千克")

                            TextField("00.0", text: $weightText)
                                .keyboardType(.decimalPad)
                                .focused($focusedField, equals: .weight)
                                .font(AppTheme.metricValue)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(AppTheme.ink)
                                .minimumScaleFactor(0.6)
                                .accessibilityLabel("体重，单位千克")
                                .accessibilityIdentifier("快速体重输入")

                            Button { adjustWeight(by: 0.1) } label: {
                                Image(systemName: "plus")
                                    .frame(width: 44, height: 44)
                                    .background(AppTheme.elevatedSurface, in: Circle())
                            }
                            .accessibilityLabel("体重增加 0.1 千克")

                            Text("kg")
                                .font(.title3.bold())
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                    }
                    .padding(18)
                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(AppTheme.accent.opacity(0.22)))

                    if let latestWeight {
                        Text("上次 \(TrainingFormatters.weight(latestWeight)) kg")
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText)
                    }

                    DatePicker(
                        "测量时间",
                        selection: $date,
                        in: ...Date.now,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .datePickerStyle(.compact)

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showsMore.toggle()
                        }
                    } label: {
                        HStack {
                            Label("更多身体数据", systemImage: "ruler")
                            Spacer()
                            Image(systemName: showsMore ? "chevron.up" : "chevron.down")
                        }
                        .font(.subheadline.bold())
                        .foregroundStyle(AppTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("展开更多身体数据")

                    if showsMore {
                        VStack(spacing: 12) {
                            decimalRow("体脂", text: $bodyFatText, unit: "%", field: .bodyFat)
                            decimalRow("腰围", text: $waistText, unit: "cm", field: .waist)
                            decimalRow("胸围", text: $chestText, unit: "cm", field: .chest)
                            decimalRow("臂围", text: $armText, unit: "cm", field: .arm)
                            TextField("测量条件或身体状态（可选）", text: $notes, axis: .vertical)
                                .lineLimit(2...4)
                                .focused($focusedField, equals: .notes)
                                .padding(12)
                                .background(AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("更多身体数据表单")
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    Button("保存体重") { save() }
                        .buttonStyle(SprintPrimaryButtonStyle())
                        .disabled(parsed(weightText) == nil)
                        .accessibilityIdentifier("保存体重")
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .accessibilityIdentifier("quick-body-weight-scroll")
            .scrollDismissesKeyboard(.immediately)
            .dismissKeyboardWhenScrolling {
                focusedField = nil
                KeyboardDismissal.dismiss()
            }
            .sprintPage()
            .navigationTitle("记录体重")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { focusedField = nil }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                if weightText.isEmpty, let latestWeight {
                    weightText = TrainingFormatters.weight(latestWeight)
                }
            }
            .alert("保存失败", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "未知错误")
            }
        }
        .accessibilityIdentifier("快速记录体重")
    }

    private func decimalRow(_ title: String, text: Binding<String>, unit: String, field: Field) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(AppTheme.ink)
            Spacer()
            TextField("可选", text: text)
                .keyboardType(.decimalPad)
                .focused($focusedField, equals: field)
                .multilineTextAlignment(.trailing)
                .frame(width: 100)
                .accessibilityIdentifier("快速\(title)输入")
            Text(unit)
                .foregroundStyle(AppTheme.secondaryText)
        }
        .padding(12)
        .background(AppTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 12))
    }

    private func adjustWeight(by delta: Double) {
        let base = parsed(weightText) ?? latestWeight ?? 0
        let adjusted = min(BodyMeasurementService.validWeightRange.upperBound, max(0, (base + delta) * 10).rounded() / 10)
        weightText = adjusted > 0 ? TrainingFormatters.weight(adjusted) : ""
    }

    private func save() {
        focusedField = nil
        KeyboardDismissal.dismiss()
        guard let weight = parsed(weightText) else {
            errorMessage = "请输入有效体重。"
            return
        }
        var bodyFat: Double?
        var waist: Double?
        var chest: Double?
        var arm: Double?
        if showsMore {
            do {
                bodyFat = try parseOptionalPositive(bodyFatText, label: "体脂")
                waist = try parseOptionalPositive(waistText, label: "腰围")
                chest = try parseOptionalPositive(chestText, label: "胸围")
                arm = try parseOptionalPositive(armText, label: "臂围")
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }
        do {
            try BodyMeasurementService.saveQuickEntry(
                BodyMeasurementQuickEntry(
                    date: date,
                    weightKg: weight,
                    bodyFatPercent: bodyFat,
                    waistCm: waist,
                    chestCm: chest,
                    armCm: arm,
                    notes: notes,
                    includesExtendedFields: showsMore
                ),
                in: modelContext
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func parseOptionalPositive(_ text: String, label: String) throws -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let value = parsed(trimmed) else {
            throw WellnessToolError.invalidValue("\(label)请输入大于 0 的有效数值，或留空。")
        }
        return value
    }

    private func parsed(_ text: String) -> Double? {
        guard let value = TrainingNumericInput.parseDecimal(text), value > 0 else { return nil }
        return value
    }
}

private struct BodyEditorRoute: Identifiable {
    let id = UUID()
    let measurement: BodyMeasurement?
}

private struct BodyMeasurementEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let measurement: BodyMeasurement?

    @State private var date: Date
    @State private var weightText: String
    @State private var bodyFatText: String
    @State private var waistText: String
    @State private var chestText: String
    @State private var armText: String
    @State private var notes: String
    @State private var errorMessage: String?

    init(measurement: BodyMeasurement?) {
        self.measurement = measurement
        _date = State(initialValue: measurement?.date ?? .now)
        _weightText = State(initialValue: measurement?.weightKg.map(TrainingFormatters.weight) ?? "")
        _bodyFatText = State(initialValue: measurement?.bodyFatPercent.map(TrainingFormatters.weight) ?? "")
        _waistText = State(initialValue: measurement?.waistCm.map(TrainingFormatters.weight) ?? "")
        _chestText = State(initialValue: measurement?.chestCm.map(TrainingFormatters.weight) ?? "")
        _armText = State(initialValue: measurement?.armCm.map(TrainingFormatters.weight) ?? "")
        _notes = State(initialValue: measurement?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("记录日期", selection: $date, in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
                        .datePickerStyle(.compact)
                } header: {
                    Label("日期", systemImage: "calendar")
                }
                Section {
                    decimalField("体重", text: $weightText, unit: "kg")
                    decimalField("体脂", text: $bodyFatText, unit: "%")
                    decimalField("腰围", text: $waistText, unit: "cm")
                    decimalField("胸围", text: $chestText, unit: "cm")
                    decimalField("臂围", text: $armText, unit: "cm")
                } header: {
                    Label("身体数据", systemImage: "ruler")
                }
                Section {
                    TextField("测量条件或身体状态", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                        .accessibilityIdentifier("完整身体数据-备注")
                } header: {
                    Label("备注", systemImage: "text.alignleft")
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .dismissKeyboardWhenScrolling {
                KeyboardDismissal.dismiss()
            }
            .scrollContentBackground(.hidden)
            .sprintPage()
            .navigationTitle(measurement == nil ? "记录身体数据" : "编辑身体数据")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                        .disabled(allValuesEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") {
                        KeyboardDismissal.dismiss()
                    }
                }
            }
            .alert("保存失败", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "未知错误")
            }
        }
    }

    private var allValuesEmpty: Bool {
        [weightText, bodyFatText, waistText, chestText, armText].allSatisfy {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private func decimalField(_ title: String, text: Binding<String>, unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("可选", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
                .accessibilityIdentifier("完整身体数据-\(title)")
            Text(unit).foregroundStyle(.secondary)
        }
    }

    private func parseField(_ raw: String, label: String) throws -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let value = TrainingNumericInput.parseDecimal(trimmed), value.isFinite, value > 0 else {
            throw WellnessToolError.invalidValue("\(label)请输入大于 0 的有效数值，或留空。")
        }
        return value
    }

    private func save() {
        KeyboardDismissal.dismiss()
        guard !allValuesEmpty else { return }
        let weightValue: Double?
        let bodyFatValue: Double?
        let waistValue: Double?
        let chestValue: Double?
        let armValue: Double?
        do {
            weightValue = try parseField(weightText, label: "体重")
            bodyFatValue = try parseField(bodyFatText, label: "体脂")
            waistValue = try parseField(waistText, label: "腰围")
            chestValue = try parseField(chestText, label: "胸围")
            armValue = try parseField(armText, label: "臂围")
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        guard [weightValue, bodyFatValue, waistValue, chestValue, armValue].contains(where: { $0 != nil }) else {
            errorMessage = "请至少填写一项大于 0 的身体数据。"
            return
        }
        do {
            try BodyMeasurementService.validate(
                weightKg: weightValue,
                bodyFatPercent: bodyFatValue,
                waistCm: waistValue,
                chestCm: chestValue,
                armCm: armValue
            )
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        let autosave = modelContext.autosaveEnabled
        modelContext.autosaveEnabled = false
        defer { modelContext.autosaveEnabled = autosave }
        do {
            let saved = measurement ?? BodyMeasurement(source: .manual)
            if measurement == nil {
                modelContext.insert(saved)
            }
            saved.date = date
            saved.weightKg = weightValue
            saved.bodyFatPercent = bodyFatValue
            saved.waistCm = waistValue
            saved.chestCm = chestValue
            saved.armCm = armValue
            saved.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            saved.source = .manual
            saved.updatedAt = .now
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            errorMessage = error.localizedDescription
        }
    }
}
