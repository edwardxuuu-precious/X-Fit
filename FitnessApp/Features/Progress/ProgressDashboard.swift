import SwiftUI
import Charts

struct ProgressDashboard: View {
    let progress: ProgressProjection
    @State private var bodyMode = false
    @State private var selectedExerciseID: UUID?
    @State private var detail: Detail?
    @ScaledMetric(relativeTo: .largeTitle) private var metricSize = 43
    @ScaledMetric(relativeTo: .largeTitle) private var bodyMetricSize = 54
    @ScaledMetric(relativeTo: .title) private var summarySize = 32
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Detail: Identifiable {
        let title: String
        let explanation: String
        let rows: [ProgressEvidence]
        var id: String { title }
    }
    private var selectedExercise: ProgressProjection.Performance? {
        if let selectedExerciseID,
           let match = progress.performances.first(where: { $0.id == selectedExerciseID }) {
            return match
        }
        return progress.performances.first(where: { $0.unavailable == nil && !performancePoints($0).isEmpty })
            ?? progress.performances.first(where: { $0.unavailable == nil })
            ?? progress.performances.first
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("进展").font(.title.bold())
                    Spacer()
                    if bodyMode {
                        NavigationLink { BodyMeasurementsView().legacyTrainingScreen() } label: {
                            Image(systemName: "plus").font(.title3).frame(width: 44, height: 44)
                        }.accessibilityLabel("记录与查看身体数据").accessibilityIdentifier("进展-身体录入")
                    }
                    Menu {
                        NavigationLink("训练历史") { HistoryView().legacyTrainingScreen() }
                        NavigationLink("身体记录与录入") { BodyMeasurementsView().legacyTrainingScreen() }
                    } label: { Image(systemName: "ellipsis").font(.title3).frame(width: 44, height: 44) }
                    .accessibilityLabel("进展更多入口").accessibilityIdentifier("进展-更多")
                }
                HStack(spacing: 24) {
                    ForEach([false, true], id: \.self) { value in
                        Button { bodyMode = value } label: {
                            Text(value ? "身体" : "训练").font(.subheadline.weight(bodyMode == value ? .semibold : .regular))
                                .foregroundStyle(bodyMode == value ? EditorialTheme.ink : EditorialTheme.muted)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                                .overlay(alignment: .bottom) { if bodyMode == value { EditorialTheme.lime.frame(height: 3) } }
                        }.accessibilityIdentifier(value ? "进展-身体" : "进展-训练")
                            .accessibilityAddTraits(bodyMode == value ? .isSelected : [])
                    }
                    Spacer()
                }.overlay(alignment: .bottom) { EditorialTheme.line.frame(height: 0.5) }
                if bodyMode { bodyProgress } else { trainingProgress }
            }.padding(.horizontal, 22).padding(.top, 4).padding(.bottom, 12)
        }.editorialPage().buttonStyle(.plain).toolbar(.hidden, for: .navigationBar)
            .sheet(item: $detail) { value in evidenceSheet(value) }
    }
    private var trainingProgress: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                heading("本周执行", symbol: "calendar", trailing: weekLabel)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 18) { summaryStats }
                    VStack(alignment: .leading, spacing: 12) { summaryStats }
                }
                Group {
                    if typeSize.isAccessibilitySize {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) { ForEach(progress.days) { day in dayButton(day).frame(width: 86) } }
                        }
                    } else {
                        HStack(spacing: 5) { ForEach(progress.days) { day in dayButton(day) } }
                    }
                }.accessibilityIdentifier("进展-周历")
            }
            rule
            performance
            rule
            muscleDistribution
        }
    }
    private func dayButton(_ day: ProgressProjection.Day) -> some View {
        Button { show("当天记录", "实际场次与安排按原始身份分别保留；同日多场不会合并。", day.entries) } label: {
            VStack(spacing: 2) {
                Text(day.date, format: .dateTime.weekday(.narrow)).font(.caption2)
                Text(String(Calendar.current.component(.day, from: day.date))).font(.subheadline.weight(.medium))
                Image(systemName: day.inProgress > 0 ? "play.fill" : (day.completed > 0 ? "checkmark" : (day.planned > 0 ? "circle.fill" : "minus")))
                    .font(.system(size: 8, weight: .bold)).frame(height: 8)
            }.frame(maxWidth: .infinity, minHeight: 48)
                .background(day.completed > 0 ? EditorialTheme.lime : (day.inProgress > 0 || day.planned > 0 ? Color(white: 0.96) : .clear), in: RoundedRectangle(cornerRadius: 12))
        }.accessibilityLabel("\(day.date.formatted(date: .abbreviated, time: .omitted))，\(day.completed) 场已完成，\(day.inProgress) 场进行中，\(day.planned) 项安排")
    }
    @ViewBuilder private var summaryStats: some View {
        Button { show("本周执行来源", "共 \(progress.completedCount) 场实际记录；其中 \(progress.unplannedCount) 场未绑定安排。安排完成率只使用明确安排 ID，未来安排不算失败。", progress.days.flatMap(\.entries)) } label: {
            HStack(spacing: 7) {
                Image(systemName: "checkmark.circle").font(.subheadline)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(progress.plannedCount > 0 ? progress.completedPlans : progress.completedCount)").font(.system(size: summarySize, weight: .heavy).italic())
                    Text(progress.plannedCount > 0 ? "/ \(progress.plannedCount)" : "次").font(.subheadline).foregroundStyle(EditorialTheme.muted)
                }
            }.frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget)
        }.accessibilityIdentifier("进展-本周执行")
            .accessibilityLabel(progress.plannedCount > 0 ? "本周实际 \(progress.completedCount) 次，安排 \(progress.completedPlans) / \(progress.plannedCount) 项完成" : "本周实际 \(progress.completedCount) 次，当前没有安排")
        Button { show("实际工作组", "仅已完成场次的完成非热身力量组，按组 UUID 去重。递减子组计入；与肌群分布使用同一组集合。", progress.workSets.map(\.evidence)) } label: {
            HStack(spacing: 6) {
                Image(systemName: "dumbbell").font(.subheadline).foregroundStyle(EditorialTheme.muted)
                Text("\(progress.workSets.count)").font(.title2.weight(.semibold))
                Text("组").font(.caption).foregroundStyle(EditorialTheme.muted)
            }.frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget)
        }.accessibilityIdentifier("进展-工作组").accessibilityLabel("\(progress.workSets.count) 个实际工作组，查看来源")
        Button { durationDetails() } label: {
            HStack(spacing: 6) {
                Image(systemName: "timer").font(.subheadline).foregroundStyle(EditorialTheme.muted)
                let duration = progress.durations.first { $0.id.hasPrefix("混合") && $0.seconds != nil } ?? progress.durations.first { $0.seconds != nil }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(durationDisplay(duration?.seconds).value).font(.title2.weight(.semibold))
                        Text(durationDisplay(duration?.seconds).unit).font(.caption).foregroundStyle(EditorialTheme.muted)
                    }
                    if let duration { Text(duration.id.hasPrefix("混合") ? "混合" : duration.id.hasPrefix("力量") ? "力量" : duration.id.hasPrefix("有氧") ? "有氧" : duration.id.replacingOccurrences(of: "时长", with: "")).font(.caption2).foregroundStyle(EditorialTheme.muted) }
                }
            }.frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget)
        }.accessibilityIdentifier("进展-时长").accessibilityLabel("分口径训练时长，查看来源")
    }
    private func performancePoints(_ exercise: ProgressProjection.Performance) -> [ProgressProjection.Point] {
        exercise.points.filter { $0.date >= progress.bodyDays.first! && $0.date <= progress.bodyDays.last! }
    }
    private var performance: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let exercise = selectedExercise {
                HStack {
                    Menu {
                        ForEach(progress.performances) { item in Button(item.name) { selectedExerciseID = item.id } }
                    } label: {
                        HStack(spacing: 6) { Text(exercise.name).font(.subheadline.weight(.semibold)); Image(systemName: "chevron.down").font(.caption2) }
                            .frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget)
                    }.accessibilityIdentifier("进展-切换动作")
                    Spacer()
                    Text("近 4 周").font(.caption2).foregroundStyle(EditorialTheme.muted)
                }
                if let reason = exercise.unavailable {
                    Button { performanceDetails(exercise) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("暂无可比曲线").font(.headline)
                            Text(reason).font(.caption).foregroundStyle(EditorialTheme.muted)
                        }.frame(maxWidth: .infinity, minHeight: 70, alignment: .leading).contentShape(Rectangle())
                    }
                } else {
                    let points = performancePoints(exercise)
                    Button { performanceDetails(exercise) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                metric(points.last.map { String(Int($0.value)) } ?? "—", unit: "次", size: metricSize)
                                Spacer()
                                if points.count > 1 {
                                    Text(String(format: "%+.0f 次", points.last!.value - points.first!.value))
                                        .font(.caption).padding(.horizontal, 7).padding(.vertical, 5)
                                        .background(Color(white: 0.96), in: RoundedRectangle(cornerRadius: 8))
                                } else { Text(points.isEmpty ? "暂无观测" : "单次观测").font(.caption2).foregroundStyle(EditorialTheme.muted) }
                            }
                            Text((exercise.basis.components(separatedBy: "·").first ?? "") + " · 第 1 组")
                                .font(.caption2).foregroundStyle(EditorialTheme.muted)
                            if points.isEmpty { Text("近 4 周无可比记录").font(.caption).foregroundStyle(EditorialTheme.muted).frame(height: 70) }
                            else {
                                Chart(points) { point in
                                    LineMark(x: .value("日期", point.date), y: .value("次数", point.value)).foregroundStyle(EditorialTheme.ink)
                                    PointMark(x: .value("日期", point.date), y: .value("次数", point.value)).foregroundStyle(point.id == points.last?.id ? EditorialTheme.lime : EditorialTheme.ink).symbolSize(point.id == points.last?.id ? 40 : 25)
                                }.chartYScale(domain: .automatic(includesZero: false))
                                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { AxisValueLabel(format: .dateTime.month().day()) } }
                                    .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }.frame(height: 88).dynamicTypeSize(.large)
                            }
                        }.contentShape(Rectangle())
                    }.accessibilityIdentifier("进展-动作曲线")
                }
            } else {
                Text("完成力量训练后查看动作表现").font(.subheadline).foregroundStyle(EditorialTheme.muted).frame(minHeight: 70)
            }
        }.accessibilityIdentifier("进展-动作表现")
    }
    private func muscleCountsByGroup() -> [String: Int] {
        var counts: [String: Int] = [:]
        for set in progress.workSets {
            for group in set.groups {
                counts[group, default: 0] += 1
            }
        }
        return counts
    }
    private func sortedRecordedMuscles(counts: [String: Int]) -> [String] {
        progress.muscleGroups.filter { counts[$0, default: 0] > 0 }
            .sorted { left, right in
                let a = counts[left, default: 0]
                let b = counts[right, default: 0]
                return a == b ? left < right : a > b
            }
    }
    private var muscleDistribution: some View {
        let counts = muscleCountsByGroup()
        let recorded = sortedRecordedMuscles(counts: counts)
        return VStack(alignment: .leading, spacing: 7) {
            heading("训练分布", symbol: "figure.strengthtraining.traditional", trailing: "本周")
            if typeSize.isAccessibilitySize {
                VStack(spacing: 12) {
                    figures(counts: counts)
                    muscleList(recorded: recorded, counts: counts)
                }
            } else {
                HStack(alignment: .center, spacing: 16) {
                    figures(counts: counts)
                    muscleList(recorded: recorded, counts: counts).frame(width: 118)
                }
            }
        }
    }
    private func figures(counts: [String: Int]) -> some View {
        ProgressMuscleFigure(countsByGroup: counts) { muscleDetails($0) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("前后人体肌群分布")
            .accessibilityIdentifier("进展-人体肌群图")
    }
    private func muscleList(recorded: [String], counts: [String: Int]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(recorded.prefix(4)), id: \.self) { group in
                let count = counts[group, default: 0]
                Button { muscleDetails(group) } label: {
                    HStack(spacing: 4) {
                        Text(group).font(.caption)
                        Spacer(minLength: 2)
                        Text("\(count)").font(.title3.weight(.semibold))
                        Text("组").font(.caption2).foregroundStyle(EditorialTheme.muted)
                        Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(EditorialTheme.muted)
                    }.frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget).contentShape(Rectangle()).overlay(alignment: .bottom) { rule }
                }.accessibilityLabel("\(group)，\(count) 组，查看来源").accessibilityIdentifier("进展-肌群-" + group)
            }
            if recorded.isEmpty { Text("暂无工作组").font(.caption).foregroundStyle(EditorialTheme.muted) }
            Button { allMuscleDetails() } label: {
                HStack(spacing: 4) { Circle().fill(EditorialTheme.lime).frame(width: 6, height: 6); Text(recorded.count > 4 ? "全部 \(recorded.count) 类" : "组数来源"); Image(systemName: "info.circle") }
                    .font(.caption2).foregroundStyle(EditorialTheme.muted).frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget)
            }.accessibilityIdentifier("进展-全部肌群")
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var bodyProgress: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                heading("体重", symbol: "scalemass", trailing: "近 4 周 · 实测")
                Button { show("体重实测来源", "每个自然日沿用原身体记录的代表值。手工来源优先，再取当天最新有效体重。曲线按真实日期间隔展示，不插补缺失日。", progress.weights.isEmpty ? progress.latestWeight.map { [$0.evidence] } ?? [] : progress.weights.map(\.evidence)) } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        metric(progress.latestWeight.map { number($0.value) } ?? "—", unit: "kg", size: bodyMetricSize)
                        Text(progress.latestWeight.map { "最新记录 · " + $0.date.formatted(date: .abbreviated, time: .omitted) } ?? "尚无实测记录")
                            .font(.caption2).foregroundStyle(EditorialTheme.muted)
                        if progress.weights.isEmpty {
                            Text("近 4 周暂无体重记录").font(.caption).foregroundStyle(EditorialTheme.muted).frame(maxWidth: .infinity, minHeight: 90)
                        } else {
                            Chart(progress.weights) { point in
                                LineMark(x: .value("日期", point.date), y: .value("kg", point.value)).foregroundStyle(EditorialTheme.ink)
                                PointMark(x: .value("日期", point.date), y: .value("kg", point.value)).foregroundStyle(point.id == progress.weights.last?.id ? EditorialTheme.lime : EditorialTheme.ink).symbolSize(point.id == progress.weights.last?.id ? 40 : 25)
                            }.chartYScale(domain: .automatic(includesZero: false))
                                .chartXScale(domain: progress.bodyDays.first!...progress.bodyDays.last!)
                                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { AxisValueLabel(format: .dateTime.month().day()) } }
                                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }.frame(height: 132).dynamicTypeSize(.large)
                        }
                    }.contentShape(Rectangle())
                }.accessibilityIdentifier("进展-身体趋势图")
            }
            if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 16) { bodySummary } }
            else { HStack(alignment: .top, spacing: 20) { bodySummary } }
            rule
            waistRow
            fatRow
        }
    }
    @ViewBuilder private var bodySummary: some View {
        Button { weightDetails() } label: {
            VStack(alignment: .leading, spacing: 7) {
                Text("7 日均重").font(.caption2).foregroundStyle(EditorialTheme.muted)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(progress.currentWeight.mean.map { number($0) } ?? "—").font(.title.weight(.semibold))
                    Text("kg").font(.caption2).foregroundStyle(EditorialTheme.muted)
                }
                Text(progress.meanDifference.map { "较前 7 日 " + String(format: "%+.1f kg", $0) } ?? "暂无前期对照")
                    .font(.caption2).foregroundStyle(EditorialTheme.muted).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.accessibilityIdentifier("进展-7日均重")
        Button { coverageDetails() } label: {
            VStack(alignment: .leading, spacing: 7) {
                Text("近 7 日记录").font(.caption2).foregroundStyle(EditorialTheme.muted)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(progress.currentWeight.points.count)").font(.title.weight(.semibold))
                    Text("/ 7 天").font(.caption2).foregroundStyle(EditorialTheme.muted)
                }
                HStack(spacing: 3) {
                    ForEach(Array(progress.bodyDays.suffix(7)), id: \.self) { date in
                        VStack(spacing: 5) {
                            Circle().fill(progress.weights.contains { $0.date == date } ? EditorialTheme.lime : Color(white: 0.9)).frame(width: 7, height: 7)
                            Text(String(Calendar.current.component(.day, from: date))).font(.system(size: 10))
                        }.frame(maxWidth: .infinity)
                    }
                }.accessibilityHidden(true)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.accessibilityIdentifier("进展-身体点阵").accessibilityLabel("近7自然日，\(progress.currentWeight.points.count)/7天有记录，查看每日来源")
    }
    private var waistRow: some View {
        Button { show("腰围实测", "最近两次有效腰围，独立于体重代表值；没有测量不推算。", progress.waist.map(\.evidence)) } label: {
            Group {
                if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 10) { waistValue; waistChart } }
                else { HStack(alignment: .center, spacing: 12) { waistValue; Spacer(minLength: 0); waistChart } }
            }.frame(maxWidth: .infinity, minHeight: 69, alignment: .leading).contentShape(Rectangle())
        }.accessibilityIdentifier("进展-腰围")
    }
    private var waistValue: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("腰围").font(.caption).foregroundStyle(EditorialTheme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(progress.waist.last.map { number($0.value) } ?? "未记录").font(.title.weight(.semibold))
                if !progress.waist.isEmpty { Text("cm").font(.caption2).foregroundStyle(EditorialTheme.muted) }
            }
        }
    }
    @ViewBuilder private var waistChart: some View {
        if !progress.waist.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                if progress.waist.count == 2 { Text(number(progress.waist[0].value)).font(.system(size: 10)).foregroundStyle(EditorialTheme.muted) }
                Chart(progress.waist) { point in
                    LineMark(x: .value("日期", point.date), y: .value("cm", point.value)).foregroundStyle(EditorialTheme.ink)
                    PointMark(x: .value("日期", point.date), y: .value("cm", point.value))
                        .foregroundStyle(point.id == progress.waist.last?.id ? EditorialTheme.lime : EditorialTheme.ink).symbolSize(35)
                }.chartYScale(domain: .automatic(includesZero: false)).chartXAxis(.hidden).chartYAxis(.hidden).frame(height: 37)
                HStack {
                    if let first = progress.waist.first { Text(shortDate(first.date)) }
                    Spacer()
                    if progress.waist.count == 2, let last = progress.waist.last { Text(shortDate(last.date)) }
                }.font(.system(size: 10)).foregroundStyle(EditorialTheme.muted)
            }.frame(width: 132).dynamicTypeSize(.large)
        }
    }
    private var fatRow: some View {
        Button { show("体脂记录", "仅展示有效实测记录；不从体重或腰围推算体脂。", progress.bodyFat.map { [$0.evidence] } ?? []) } label: {
            HStack {
                Text("体脂").font(.caption).foregroundStyle(EditorialTheme.muted)
                Spacer()
                Text(progress.bodyFat.map { number($0.value) + "%" } ?? "未记录").font(.subheadline).foregroundStyle(EditorialTheme.muted)
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(EditorialTheme.muted)
            }.frame(minWidth: AppTheme.minimumTouchTarget, minHeight: AppTheme.minimumTouchTarget).contentShape(Rectangle()).overlay(alignment: .top) { rule }
        }.accessibilityIdentifier("进展-体脂")
    }
    private var weekLabel: String {
        guard let first = progress.days.first, let last = progress.days.last else { return "" }
        let sameMonth = Calendar.current.isDate(first.date, equalTo: last.date, toGranularity: .month)
        let endText = sameMonth
            ? last.date.formatted(.dateTime.day())
            : last.date.formatted(.dateTime.month().day())
        return "\(first.date.formatted(.dateTime.month().day()))–\(endText)"
    }
    private var rule: some View { EditorialTheme.line.frame(height: 0.5) }
    private func durationDisplay(_ seconds: Double?) -> (value: String, unit: String) {
        guard let seconds else { return ("—", "分") }
        let value = Int(seconds)
        if value < 60 { return (String(value), "秒") }
        if value % 60 == 0 { return (String(value / 60), "分") }
        return ("\(value / 60):\(String(format: "%02d", value % 60))", "分:秒")
    }
    private func shortDate(_ date: Date) -> String {
        let calendar = Calendar.current
        return "\(calendar.component(.month, from: date)).\(String(format: "%02d", calendar.component(.day, from: date)))"
    }
    private func number(_ value: Double) -> String { String(format: "%.1f", value) }
    private func metric(_ value: String, unit: String, size: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value).font(.system(size: size, weight: .heavy).italic()).tracking(-2).lineLimit(1).minimumScaleFactor(0.5)
            Text(unit).font(.caption).foregroundStyle(EditorialTheme.muted)
        }.fixedSize(horizontal: false, vertical: true)
    }
    private func heading(_ title: String, symbol: String, trailing: String = "") -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Label(title, systemImage: symbol).font(.caption.weight(.medium)).fixedSize()
                Spacer(minLength: 8)
                Text(trailing).font(.caption2).foregroundStyle(EditorialTheme.muted).fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: symbol).font(.caption.weight(.medium))
                if !trailing.isEmpty { Text(trailing).font(.caption2).foregroundStyle(EditorialTheme.muted) }
            }
        }
    }
    private func allMuscleDetails() {
        let counts = muscleCountsByGroup()
        let recorded = sortedRecordedMuscles(counts: counts)
        let rows = recorded.flatMap { group in
            let matching = progress.workSets.filter { $0.groups.contains(group) }
            return [ProgressEvidence(id: group, title: "\(group) · \(matching.count) 组", detail: "同组可归属多个粗肌群")]
                + matching.map { ProgressEvidence(id: group + $0.id.uuidString, title: $0.evidence.title, detail: $0.evidence.detail, sessionID: $0.sessionID) }
        }
        show("全部肌群与来源", "绿色表示本周有映射记录，灰色表示没有映射记录；粗肌群可重叠，不表示恢复程度。未知映射保留原肌群名称。", rows)
    }
    private func coverageDetails() {
        let rows = progress.bodyDays.suffix(7).map { date -> ProgressEvidence in
            progress.weights.first { $0.date == date }?.evidence
                ?? ProgressEvidence(id: date.description, title: date.formatted(date: .abbreviated, time: .omitted), detail: "当天没有有效体重每日代表值，保持未知。")
        }
        show("近 7 日记录", "7 个连续自然日；绿色为有有效体重每日代表值，灰色为缺失。", rows)
    }
    private func show(_ title: String, _ explanation: String, _ rows: [ProgressEvidence]) {
        detail = Detail(title: title, explanation: explanation, rows: rows)
    }
    private func muscleDetails(_ group: String) {
        show("\(group) · 工作组来源", "同一组可映射多个粗肌群；工作组总数不会把重叠肌群相加。绿色表示有映射记录，灰色表示本周无映射记录。", progress.workSets.filter { $0.groups.contains(group) }.map(\.evidence))
    }
    private func performanceDetails(_ exercise: ProgressProjection.Performance) {
        let points = performancePoints(exercise)
        let sources = exercise.unavailable != nil ? exercise.evidence : (points.isEmpty ? Array(exercise.points.suffix(1)).map(\.evidence) : points.map(\.evidence))
        let window = points.isEmpty && exercise.unavailable == nil ? "近4周没有可比点，以下保留最近实际记录的原日期。" : "图形仅展示近4周；差值为窗口内首末观测的次数之差，单点不产生变化结论。"
        show("动作表现来源", "\(exercise.basis)\n只比较同动作 UUID、冻结器械记录值一致、计量单位、明确实际侧别与相同实际负重。递减子组不进入首常规组曲线。\(exercise.unavailable ?? window)", sources)
    }
    private func durationDetails() {
        let rows = progress.durations.flatMap { duration in
            [ProgressEvidence(id: duration.id, title: duration.id,
                detail: "\(duration.seconds.map { ProgressProjection.durationLabel($0) } ?? "未记录") · \(duration.missing) 场此口径缺失")] + duration.rows.map { ProgressEvidence(id: duration.id + $0.id, title: $0.title, detail: $0.detail, sessionID: $0.sessionID) }
        }
        show("训练时长来源", "纯力量用时与混合场次用时分别取已完成场次中有限正数的结束减开始，包含休息；历史录入即使起始钟点未知，仍可保留明确时长。有氧仅汇总已完成非热身有氧组的实际秒数，包含混合场次中的有氧组；不使用场次用时补缺，也不与混合场次用时相加。跳绳有效、含休息、旧口径分别展示，不相加或互补。", rows)
    }
    private func weightDetails() {
        let current = progress.currentWeight, previous = progress.previousWeight
        let rows = [ProgressEvidence(id: "current", title: "本期 7 自然日 · \(current.points.count)/7 天", detail: "\(current.start.formatted(date: .abbreviated, time: .omitted)) 起，均值 \(current.mean.map { number($0) + " kg" } ?? "未知")")]
            + current.points.map(\.evidence)
            + [ProgressEvidence(id: "previous", title: "前期 7 自然日 · \(previous.points.count)/7 天", detail: "\(previous.start.formatted(date: .abbreviated, time: .omitted)) 起，均值 \(previous.mean.map { number($0) + " kg" } ?? "未知")")]
            + previous.points.map(\.evidence)
        show("自然日均重与记录日期", "每期恰好 7 个自然日，仅对有每日代表值的日期取算术均值；0 天为未知。差值仅在两期都有观测时展示。覆盖少时不能解释为确定趋势。", rows)
    }
    private func evidenceSheet(_ value: Detail) -> some View {
        NavigationStack {
            List {
                Text(value.explanation).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if value.rows.isEmpty { Text("暂无来源记录").foregroundStyle(.secondary) }
                ForEach(value.rows) { row in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(row.title).font(.headline)
                        Text(row.detail).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        if let sessionID = row.sessionID {
                            NavigationLink("查看原训练记录") { WorkoutDetailView(sessionID: sessionID).legacyTrainingScreen() }
                        }
                    }.padding(.vertical, 5)
                }
            }
            .sprintPage()
            .navigationTitle(value.title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { detail = nil }.accessibilityIdentifier("进展-来源关闭") } }
        }
    }
}
