import SwiftData
import SwiftUI

struct SavedSchedulePlanView: View {
    private enum Destination: Identifiable {
        case edit(ScheduledPlanEditBaseline, UUID?)
        case pendingOrder(ScheduledPlanEditBaseline, StrengthScheduledPlanDraft)
        case remainingOrder(UUID)
        case remaining(UUID)
        case reschedule
        case swap
        case explanation(ScheduledWorkoutExerciseSnapshot)

        var id: String {
            switch self {
            case .edit: return "edit"
            case .pendingOrder: return "pending-order"
            case .remainingOrder: return "remaining-order"
            case .remaining: return "remaining"
            case .reschedule: return "reschedule"
            case .swap: return "swap"
            case .explanation(let item): return "explanation-\(item.id.uuidString)"
            }
        }
    }

    private struct SaveResult {
        let message: String
        let rescheduleUndo: ScheduleManagementUndo?

        init(_ message: String, rescheduleUndo: ScheduleManagementUndo? = nil) {
            self.message = message
            self.rescheduleUndo = rescheduleUndo
        }
    }

    @State private var schedule: ScheduledWorkout
    @State private var expanded: Set<UUID> = []
    @State private var destination: Destination?
    @State private var failure: String?
    @State private var saveResult: SaveResult?
    @State private var canManageSchedule = false
    @Query(filter: #Predicate<WorkoutSession> { $0.statusRaw == "inProgress" })
    private var activeSessions: [WorkoutSession]
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let initialScheduleID: UUID
    private let originalDraft: ProgramCardioDraft?

    init(schedule: ScheduledWorkout, draft: ProgramCardioDraft?) {
        _schedule = State(initialValue: schedule)
        initialScheduleID = schedule.id
        originalDraft = draft
    }

    private var activeSession: WorkoutSession? {
        activeSessions.first { $0.scheduledWorkoutID == schedule.id }
    }

    private var canEditPlan: Bool {
        schedule.status == .planned && activeSession == nil && canManageSchedule
    }

    private var manageCheckKey: String {
        "\(schedule.id.uuidString)-\(schedule.statusRaw)-\(schedule.plannedDate.timeIntervalSinceReferenceDate)-\(activeSession?.id.uuidString ?? "none")"
    }

    private func refreshCanManage() {
        canManageSchedule = schedule.status == .planned
            && activeSession == nil
            && ScheduleService.canManage(schedule, in: context)
    }

    private var items: [ScheduledWorkoutExerciseSnapshot] { schedule.planSnapshot }
    private var rope: JumpRopeMenuPlan? { schedule.jumpRopePlan }
    private var legacyCardio: ProgramCardioDraft? { schedule.id == initialScheduleID ? originalDraft : nil }
    private var cardio: CardioWorkoutSummary? { CardioWorkoutPresentation.plan(schedule) }

    private var activitySymbol: String {
        if rope != nil || legacyCardio?.code.hasPrefix("ROPE_") == true {
            return "figure.jumprope"
        }
        return cardio?.symbolName ?? "dumbbell"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                heading
                managementActions
                orderAction
                if let saveResult {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Label(saveResult.message, systemImage: "checkmark.circle")
                            .font(.subheadline).accessibilityIdentifier("计划-保存结果")
                        if let undo = saveResult.rescheduleUndo {
                            Spacer(minLength: 0)
                            Button { undoReschedule(undo) } label: {
                                Text("撤销").font(.subheadline.weight(.semibold))
                                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("计划-撤销改期")
                        }
                    }
                }
                if !items.isEmpty {
                    exerciseList
                } else if rope != nil || legacyCardio != nil {
                    activityRow
                } else {
                    Text("未保存计划明细").foregroundStyle(AppTheme.secondaryText)
                        .accessibilityIdentifier("计划-无保存明细")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AppTheme.trainingPageMargin)
            .padding(.vertical, 18)
        }.editorialPage().navigationTitle("查看计划").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .accessibilityIdentifier("训练-保存的计划")
            .task(id: manageCheckKey) {
                refreshCanManage()
            }
            .sheet(item: $destination, onDismiss: {
                refreshCanManage()
            }) { route in
                switch route {
                case .edit(let baseline, let exerciseID):
                    ScheduledPlanEditor(baseline: baseline, localDay: TrainingScheduleDate.localDay(schedule),
                        replacingExerciseID: exerciseID) { updated in
                        schedule = updated
                        expanded = []
                        saveResult = SaveResult("已保存计划")
                    }
                case .pendingOrder(let baseline, let draft):
                    ScheduledPlanExerciseOrderEditor(baseline: baseline, draft: draft, snapshots: items) { updated in
                        schedule = updated
                        expanded = []
                        saveResult = SaveResult("已保存计划动作顺序")
                    }
                case .remainingOrder(let sessionID):
                    ActivePlanRemainingEditor(sessionID: sessionID, mode: .order) {
                        saveResult = SaveResult("已保存本次训练的动作顺序")
                    }
                case .remaining(let sessionID):
                    ActivePlanRemainingEditor(sessionID: sessionID) { saveResult = SaveResult("已保存剩余训练调整") }
                case .reschedule:
                    RescheduleWorkoutView(schedule: schedule, minimumDate: Date.now.startOfDay,
                        resultDestination: "查看计划", validate: { date in
                            try validateRescheduleDay(date)
                            try ScheduleService.validateManagedReschedule(schedule, to: date, in: context)
                        }, onSave: { date in
                            try validateRescheduleDay(date)
                            let undo = try ScheduleService.rescheduleManaged(schedule, to: date, in: context)
                            let dateLabel = TrainingScheduleDate.displayDate(schedule)
                                .formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN")))
                            saveResult = SaveResult("已改期至" + dateLabel, rescheduleUndo: undo)
                        }, onSwapSaved: {
                            saveResult = SaveResult("已互换两天计划")
                        }).tint(AppTheme.ink)
                case .swap:
                    TrainingPlanDateSwapSheet(firstID: schedule.id) { saveResult = SaveResult("已互换两天计划") }
                case .explanation(let item):
                    NavigationStack {
                        ExerciseExplanationView(exerciseID: item.exerciseID, name: item.exerciseName,
                            equipment: item.equipment, referenceURL: item.referenceURL,
                            savedPlanDetails: SavedPlanExerciseDetails(schedule: schedule, item: item),
                            onClose: { destination = nil })
                    }
                }
            }
            .alert("无法调整计划", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("知道了", role: .cancel) { failure = nil }
            } message: { Text(failure ?? "") }
    }

    private var heading: some View {
        let day = TrainingScheduleDate.localDay(schedule)
        let titleParts = schedule.templateName.components(separatedBy: " · ")
        return HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    if let date = TrainingLocalDate.date(day) {
                        Text(date, format: .dateTime.month().day().weekday())
                    } else { Text(day) }
                } icon: { Image(systemName: "calendar").accessibilityHidden(true) }
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
                    .accessibilityIdentifier("计划-日期")
                Text(titleParts.first ?? schedule.templateName)
                    .font(.title.bold()).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("计划-标题")
                if cardio == nil, titleParts.count > 1 {
                    Text(titleParts.dropFirst().joined(separator: " · "))
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                }
            }
            Spacer(minLength: 0)
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: activitySymbol).font(.system(size: 30, weight: .semibold))
                    .frame(width: 58, height: 58).accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private var managementActions: some View {
        if let activeSession, cardio == nil, rope == nil, legacyCardio == nil {
            Button { destination = .remaining(activeSession.id) } label: {
                Label("调整剩余", systemImage: "slider.horizontal.3").frame(minHeight: 44)
            }.buttonStyle(.plain).accessibilityIdentifier("计划-调整剩余")
        } else if canEditPlan {
            HStack {
                Button { openEditor() } label: {
                    Label("编辑计划", systemImage: "pencil").frame(minHeight: 44)
                }.buttonStyle(.plain).accessibilityIdentifier("计划-编辑")
                Spacer()
                Menu {
                    Button("移动到其他日期", systemImage: "calendar.badge.clock") { destination = .reschedule }
                        .accessibilityIdentifier("计划-调整日期")
                    Button("互换两天", systemImage: "arrow.left.arrow.right") { destination = .swap }
                        .accessibilityIdentifier("计划-互换两天")
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("计划更多操作").accessibilityIdentifier("计划-更多")
            }
        }
    }

    @ViewBuilder private var orderAction: some View {
        if cardio == nil, rope == nil, legacyCardio == nil {
            if let activeSession, schedule.status == .inProgress || schedule.status == .planned {
                orderButton { destination = .remainingOrder(activeSession.id) }
            } else if canEditPlan, items.count > 1, Set(items.map(\.exerciseID)).count == items.count {
                orderButton {
                    do {
                        let baseline = try ScheduledPlanEditService.begin(scheduleID: schedule.id, in: context)
                        guard case .strength(let draft) = baseline.draft, draft.exercises.count > 1 else {
                            throw ConfirmedTrainingPlanError.changedPreview
                        }
                        destination = .pendingOrder(baseline, draft)
                    } catch { failure = error.localizedDescription }
                }
            }
        }
    }

    private func orderButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("调整顺序", systemImage: "arrow.up.arrow.down").frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("计划-调整顺序")
    }

    private var exerciseList: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("训练动作").font(.headline)
                    if cardio == nil {
                        Text("\(items.count) 个动作 · \(items.reduce(0) { $0 + $1.targetSets }) 组")
                            .font(.caption).foregroundStyle(AppTheme.secondaryText)
                    }
                }
                Spacer()
                Button {
                    expanded = expanded.count == items.count ? [] : Set(items.map(\.id))
                } label: {
                    Image(systemName: "chevron.up.chevron.down").frame(width: 44, height: 44)
                }.buttonStyle(.plain)
                    .accessibilityLabel(expanded.count == items.count ? "收起全部动作" : "展开全部动作")
                    .accessibilityIdentifier("计划-全部展开")
            }
            ForEach(items) { item in exerciseRow(item) }
            if let legacyCardio, cardio == nil, rope == nil,
               !legacyCardio.intervals.isEmpty || !legacyCardio.guidance.isEmpty {
                legacyDetails(legacyCardio).padding(.top, 8)
            }
        }
    }

    private func exerciseRow(_ item: ScheduledWorkoutExerciseSnapshot) -> some View {
        let isExpanded = expanded.contains(item.id)
        let subtitle = [cardio?.durationLabel ?? "\(item.targetSets) 组",
            item.equipment.isEmpty ? nil : item.equipment]
            .compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 0) {
            TrainingExerciseHeader(exerciseID: item.exerciseID, name: item.exerciseName,
                title: item.displayName, subtitle: subtitle, symbol: cardio?.symbolName, expanded: isExpanded,
                identifier: "计划-动作-" + item.id.uuidString, spokenTitle: item.displayName + "，" + subtitle,
                announcesExpansion: true, onToggle: { toggle(item.id, in: &expanded) }) {
                HStack(spacing: 8) {
                    if canEditPlan {
                        TrainingRowAction(symbol: "arrow.left.arrow.right", label: "替换\(item.displayName)",
                            identifier: "计划-替换-" + item.id.uuidString) { openEditor(replacing: item.exerciseID) }
                    }
                    TrainingRowAction(symbol: "info.circle", label: "\(item.displayName)的动作说明",
                        identifier: "计划-动作说明-" + item.exerciseName) { destination = .explanation(item) }
                }.fixedSize(horizontal: true, vertical: false)
            }
            if isExpanded {
                SavedPlanSetGrid(targets: SavedPlanSetTargets(item), exerciseName: item.exerciseName,
                    equipment: item.equipment, emptyMessage: SavedPlanDisplay.missingSets(item))
                    .padding(.vertical, 12)
            }
        }
    }

    private var activityRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            let isExpanded = expanded.contains(schedule.id)
            TrainingExerciseHeader(exerciseID: nil, name: schedule.templateName, title: legacyCardio?.title ?? "跳绳",
                subtitle: rope?.summary, symbol: activitySymbol, expanded: isExpanded,
                identifier: "计划-动作-" + schedule.id.uuidString, announcesExpansion: true,
                onToggle: { toggle(schedule.id, in: &expanded) }) {
                if canEditPlan {
                    TrainingRowAction(symbol: "pencil", label: "编辑项目目标",
                        identifier: "计划-编辑项目") { openEditor() }
                }
            }
            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    if let rope, !rope.notes.isEmpty { Text(rope.notes) }
                    if let legacyCardio, rope == nil { legacyDetails(legacyCardio) }
                }.font(.subheadline).padding(.vertical, 12)
            }
        }
    }

    private func legacyDetails(_ draft: ProgramCardioDraft) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let seconds = draft.activeSeconds { Text("有效时长 \(seconds) 秒") }
            if let seconds = draft.activeSecondsUpper { Text("有效时长上限 \(seconds) 秒") }
            if let seconds = draft.elapsedSeconds { Text("总时长 \(seconds) 秒") }
            if !draft.timing.isEmpty { Text(draft.timing) }
            if !draft.intervals.isEmpty { Text(draft.intervals) }
            if !draft.guidance.isEmpty { Text(draft.guidance) }
        }.font(.subheadline)
    }

    private func openEditor(replacing exerciseID: UUID? = nil) {
        do {
            let baseline = try ScheduledPlanEditService.begin(scheduleID: schedule.id, in: context)
            destination = .edit(baseline, exerciseID)
        } catch { failure = error.localizedDescription }
    }

    private func validateRescheduleDay(_ date: Date) throws {
        guard schedule.status == .planned else { throw ScheduleServiceError.immutableSchedule }
        let day = TrainingLocalDate.key(date)
        guard day >= TrainingLocalDate.key(.now) else {
            throw NSError(domain: "SavedPlanReschedule", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "请选择今天或之后的日期。"])
        }
        guard day != TrainingScheduleDate.localDay(schedule) else {
            throw NSError(domain: "SavedPlanReschedule", code: 2,
                userInfo: [NSLocalizedDescriptionKey: "请选择与原来不同的日期。"])
        }
    }

    private func undoReschedule(_ undo: ScheduleManagementUndo) {
        do {
            try ScheduleService.undoManaged(undo, in: context)
            saveResult = SaveResult("已撤销本次调整")
            refreshCanManage()
        } catch { failure = error.localizedDescription }
    }

    private func toggle(_ id: UUID, in values: inout Set<UUID>) {
        if values.contains(id) { values.remove(id) } else { values.insert(id) }
    }
}

struct SavedPlanSetGrid: View {
    let targets: SavedPlanSetTargets
    let exerciseName: String
    let equipment: String
    var scope = "计划"
    var emptyMessage = "逐组目标未保存"
    var showsPrescriptionDetails = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.trainingSetSpacing) {
            if targets.rows.isEmpty {
                Text(emptyMessage).font(.subheadline).foregroundStyle(AppTheme.secondaryText)
            } else {
                Text("计划目标")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityAddTraits(.isHeader)
                let context = [
                    targets.loadTitle == nil && targets.isBodyweight && equipment != "自重" ? "自重" : nil,
                    targets.commonRest.flatMap { $0 == "0秒" ? nil : "组间休息 \($0)" }
                ].compactMap { $0 }.joined(separator: " · ")
                if !context.isEmpty {
                    Text(context).font(.caption2).foregroundStyle(AppTheme.secondaryText)
                }
                if let basis = targets.mixedRepetitionSide {
                    Text(basis).font(.caption2).foregroundStyle(AppTheme.secondaryText)
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    TrainingSetColumnLabels(load: targets.loadTitle, amount: targets.amountTitle)
                }
                ForEach(Array(targets.rows.enumerated()), id: \.element.id) { index, target in
                    let number = index + 1
                    let amount = showsPrescriptionDetails ? target.gridAmountRange : target.gridAmount
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("第 \(number) 组").font(.subheadline.bold())
                            HStack(alignment: .bottom, spacing: 8) {
                                if let title = targets.loadTitle {
                                    largeValue(title, target.gridLoad ?? "—", identifier: "负重", number: number)
                                }
                                largeValue(targets.amountTitle, amount, identifier: "次数", number: number)
                            }
                        }
                    } else {
                        TrainingSetGridRow(number: number) {
                            if let title = targets.loadTitle {
                                value(target.gridLoad ?? "—", title: title, identifier: "负重", number: number)
                            }
                            value(amount, title: targets.amountTitle, identifier: "次数", number: number)
                        } trailing: { EmptyView() }
                    }
                    if showsPrescriptionDetails {
                        let detail = [
                            targets.commonRest == nil && target.rest != "0秒" ? "休息 \(target.rest)" : nil,
                            target.note
                        ].compactMap { $0 }.joined(separator: " · ")
                        if !detail.isEmpty {
                            Text(detail).font(.caption).foregroundStyle(AppTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private func largeValue(_ title: String, _ text: String, identifier: String, number: Int) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
            value(text, title: title, identifier: identifier, number: number)
        }
    }

    private func value(_ text: String, title: String, identifier: String, number: Int) -> some View {
        Text(text)
            .font(.body.monospacedDigit())
            .foregroundStyle(AppTheme.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .trainingSetValueSurface(.target)
            .accessibilityLabel(text)
            .accessibilityHint("第 \(number) 组 \(title)")
            .accessibilityIdentifier("\(scope)-\(identifier)-\(exerciseName)-\(number)")
    }
}

struct SavedPlanSetTargets {
    struct Row: Identifiable {
        let id: UUID
        let gridLoad: String?
        let gridAmount: String
        let gridAmountRange: String
        let load: String?
        let fullAmount: String
        let rest: String
        let note: String?
    }

    let loadTitle: String?
    let amountTitle: String
    let commonRest: String?
    let mixedRepetitionSide: String?
    let isBodyweight: Bool
    let rows: [Row]

    init(_ item: ScheduledWorkoutExerciseSnapshot) {
        self.init(exerciseID: item.exerciseID, exerciseName: item.exerciseName, equipment: item.equipment,
            unit: item.volumeUnit, plannedSets: item.plannedSets, restSeconds: item.restSeconds)
    }

    init(exerciseID: UUID, exerciseName: String, equipment: String, unit: ExerciseVolumeUnit,
         plannedSets: [WorkoutSetPlan], restSeconds: Int) {
        let assistance = MachineAssistance.applies(exerciseID: exerciseID, rawName: exerciseName, unit: unit)
        let band = !assistance && unit == .count && equipment.trimmingCharacters(in: .whitespacesAndNewlines) == "弹力带"
        let loads = plannedSets.map { Self.savedLoad($0, unit: unit, assistance: assistance, band: band) }
        let knownLoads = loads.compactMap { $0 }
        isBodyweight = !knownLoads.isEmpty && knownLoads.allSatisfy { $0 == "自重" }
        let perPlate = !knownLoads.isEmpty && knownLoads.allSatisfy { $0.hasPrefix("每侧加片 ") }
        let simpleKilograms = knownLoads.allSatisfy { $0.hasSuffix(" kg") && !$0.hasPrefix("每侧加片 ") }
        let singleWeight = plannedSets.allSatisfy { $0.weightSide == .single }
        let unilateralGroups = plannedSets.enumerated().compactMap { index, set in
            set.repsSide == .single ? String(index + 1) : nil
        }
        let everySide = !unilateralGroups.isEmpty && unilateralGroups.count == plannedSets.count
        mixedRepetitionSide = everySide || unilateralGroups.isEmpty ? nil
            : "第 \(unilateralGroups.joined(separator: "、")) 组按每侧\(unit == .second ? "计时" : "计次")"
        commonRest = SavedPlanDisplay.commonRest(plannedSets, defaultSeconds: restSeconds)

        if assistance { loadTitle = simpleKilograms ? "辅助重量 kg" : "辅助重量" }
        else if band { loadTitle = "阻力" }
        else if perPlate { loadTitle = "每侧加片 kg" }
        else if unit == .kilogram {
            loadTitle = simpleKilograms ? (singleWeight ? "单边重量 kg" : "重量 kg") : "负重"
        }
        else if unit == .meter { loadTitle = "距离 米" }
        else { loadTitle = nil }

        let amountLabel: String
        let amountUnit: String
        switch unit {
        case .second: (amountLabel, amountUnit) = ("时长 秒", "秒")
        case .count: (amountLabel, amountUnit) = assistance ? ("次数", "次") : ("数量 个", "个")
        case .meter: (amountLabel, amountUnit) = ("趟数", "趟")
        case .kilogram, .bodyweight: (amountLabel, amountUnit) = ("次数", "次")
        }
        amountTitle = everySide ? "每侧\(amountLabel)" : amountLabel
        rows = zip(plannedSets, loads).enumerated().map { index, entry in
            let (set, load) = entry
            let prescription = set.prescription
            let lower = prescription?.repsLower ?? set.reps
            let upper = prescription?.repsUpper ?? set.reps
            let bounds = lower > 0 && upper >= lower ? (lower, upper) : (set.reps, set.reps)
            let range = Self.formattedRange(bounds.0, bounds.1)
            let gridAmount = unit == .second ? range : String(bounds.0)
            let side = set.repsSide == .single ? "每侧 " : ""
            let rest = SavedPlanDisplay.rest(set, defaultSeconds: restSeconds)
            let label = prescription?.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedLabel = label?.filter { !$0.isWhitespace }
            let cue = prescription?.effortCue?.trimmingCharacters(in: .whitespacesAndNewlines)
            let directLoad = cue == "自重" || (unit == .kilogram || assistance) && Self.kilogramCue(cue) != nil
                || band && cue == load
            let note = [
                normalizedLabel == "第\(index + 1)组" ? nil : label,
                directLoad ? nil : cue
            ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            let gridLoad: String?
            if perPlate { gridLoad = load.map { String($0.dropFirst("每侧加片 ".count).dropLast(3)) } }
            else if unit == .meter { gridLoad = load.map { String($0.dropLast(2)) } }
            else if (unit == .kilogram || assistance) && simpleKilograms {
                gridLoad = load.map { String($0.dropLast(3)) }
            } else { gridLoad = load }
            let unknownBasis = set.repsSide == .unknown && unit.usesMeasurementSide ? "（口径未注明）" : ""
            return Row(id: set.id, gridLoad: gridLoad, gridAmount: gridAmount, gridAmountRange: range,
                load: load, fullAmount: "\(side)\(range) \(amountUnit)\(unknownBasis)",
                rest: rest, note: note.isEmpty ? nil : note)
        }
    }

    private static func savedLoad(_ set: WorkoutSetPlan, unit: ExerciseVolumeUnit,
                                  assistance: Bool, band: Bool) -> String? {
        let cue = set.prescription?.effortCue?.trimmingCharacters(in: .whitespacesAndNewlines)
        if unit == .bodyweight { return "自重" }
        if band { return cue.flatMap { $0.isEmpty ? nil : $0 } }
        if unit == .meter {
            return set.weight.isFinite && set.weight > 0 ? "\(TrainingFormatters.weight(set.weight)) 米" : nil
        }
        if unit == .kilogram || assistance {
            if set.weight.isFinite, set.weight > 0 {
                let prefix = set.weightSide == .single && kilogramCue(cue)?.hasPrefix("每侧加片 ") == true ? "每侧加片 " : ""
                return "\(prefix)\(TrainingFormatters.weight(set.weight)) kg"
            }
            if let load = kilogramCue(cue) { return load }
            if unit == .kilogram, set.weight == 0, set.actualDefaultPolicy != .blank, set.weightSide != .unknown {
                return "0 kg"
            }
        }
        return cue == "自重" ? cue : nil
    }

    private static func kilogramCue(_ cue: String?) -> String? {
        guard let cue, cue.hasSuffix(" kg") else { return nil }
        let prefix = cue.hasPrefix("每侧加片 ") ? "每侧加片 " : ""
        let number = cue.dropFirst(prefix.count).dropLast(3)
        guard let weight = Double(number), weight.isFinite, weight >= 0 else { return nil }
        return "\(prefix)\(TrainingFormatters.weight(weight)) kg"
    }

    private static func formattedRange(_ lower: Int, _ upper: Int) -> String {
        lower == upper ? String(lower) : "\(lower)–\(upper)"
    }
}

struct SavedPlanExerciseDetails: View {
    let schedule: ScheduledWorkout
    let item: ScheduledWorkoutExerciseSnapshot
    @Environment(\.modelContext) private var context
    @State private var history: SavedPlanActuals?
    @State private var historyUnavailable = false

    var body: some View {
        Group {
            ExerciseDetailCard("本次计划") {
                let targets = SavedPlanSetTargets(item)
                if targets.rows.isEmpty {
                    Text(SavedPlanDisplay.missingSets(item)).font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                }
                if let rest = targets.commonRest, rest != "0秒" {
                    Text("组间休息 \(rest)").font(.caption).foregroundStyle(AppTheme.secondaryText)
                }
                ForEach(Array(targets.rows.enumerated()), id: \.element.id) { index, target in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("第 \(index + 1) 组").foregroundStyle(AppTheme.secondaryText)
                            Text([target.load, target.fullAmount].compactMap { $0 }.joined(separator: " · "))
                                .fontWeight(.semibold).monospacedDigit()
                                .accessibilityIdentifier("计划-原目标-\(item.exerciseName)-\(index + 1)")
                        }
                        .font(.subheadline)
                        if targets.commonRest == nil, target.rest != "0秒" {
                            Text("休息 \(target.rest)").font(.caption).foregroundStyle(AppTheme.secondaryText)
                        }
                        if let note = target.note {
                            Text(note).font(.caption).foregroundStyle(AppTheme.secondaryText)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if !item.exerciseNotes.isEmpty {
                    Text(item.exerciseNotes).font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }
            .accessibilityIdentifier("计划-完整目标-\(item.exerciseName)")
            .task {
                do {
                    history = try SavedPlanActuals.load(item: item, schedule: schedule, in: context)
                    historyUnavailable = false
                } catch {
                    history = nil
                    historyUnavailable = true
                }
            }

            if let history {
                if let current = history.current {
                    records("本次实练", record: current)
                } else if history.hasMultipleCurrentRecords {
                    Text("本次有多笔实练，请到训练记录查看。")
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                }
                if let previous = history.previous {
                    records("上次实练", record: previous)
                }
            } else if historyUnavailable {
                Text("暂时无法读取实练记录").font(.caption).foregroundStyle(AppTheme.secondaryText)
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func records(_ title: String, record: SavedPlanActuals.Record) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                if let first = record.sets.first {
                    ExerciseDetailValueHeader(fields: actualFields(first))
                }
                ForEach(record.sets) { log in
                    let fields = actualFields(log)
                    let basis = actualBasis(log)
                    let spokenValue = [ExerciseDetailValue.spokenValue(fields), basis].compactMap { $0 }.joined(separator: "，")
                    ExerciseDetailValueRow(number: log.setNumber, fields: fields,
                        spokenValue: spokenValue, basis: basis)
                }
                if record.equipmentMatch == .different {
                    Text("上次使用的器械不同").font(.caption).foregroundStyle(AppTheme.secondaryText)
                } else if record.equipmentMatch == .unknown {
                    Text("器械口径未注明").font(.caption).foregroundStyle(AppTheme.secondaryText)
                }
            }.padding(.vertical, 8)
        } label: {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(record.date, format: .dateTime.month().day())
                Text("· \(record.sets.count) 工作组")
            }
            .font(.caption)
            .frame(minHeight: 44)
        }
        .tint(AppTheme.ink)
        .accessibilityIdentifier("计划-\(title)-\(item.exerciseName)")
    }

    private func actualFields(_ log: SetLog) -> [ExerciseDetailValue] {
        let assistance = MachineAssistance.applies(exerciseID: log.exerciseID,
            rawName: item.exerciseName, unit: item.volumeUnit)
        let values = ExerciseDetailValue.fields(unit: item.volumeUnit, weight: log.actualWeight,
            reps: log.actualReps, weightIsBlank: log.isActualWeightBlank || !log.actualWeight.isFinite,
            recordsMachineAssistance: assistance)
        if !assistance, item.volumeUnit == .count, item.equipment.trimmingCharacters(in: .whitespacesAndNewlines) == "弹力带" {
            return [ExerciseDetailValue(title: "阻力", value: log.actualBandResistance ?? "未记录")] + values
        }
        return values
    }

    private func actualBasis(_ log: SetLog) -> String? {
        let weightSide = log.actualWeightSideRaw.flatMap(MeasurementSide.init(rawValue:)) ?? .unknown
        let repsSide = TrainingMetrics.confirmedRepetitionSide(for: log)
            ?? log.actualRepsSideRaw.flatMap(MeasurementSide.init(rawValue:)) ?? .unknown
        if item.volumeUnit.usesMeasurementSide {
            return "重量\(weightSide.title) · 次数\(repsSide.title)"
        }
        guard item.plannedSets.contains(where: { $0.repsSide == .single }) || repsSide == .single else { return nil }
        return "\(item.volumeUnit == .second ? "计时" : "次数")\(repsSide.title)"
    }
}

private struct SavedPlanActuals {
    struct Record {
        let date: Date
        let sets: [SetLog]
        var equipmentMatch: WorkoutHistoryEquipmentMatch? = nil
    }

    let current: Record?
    let previous: Record?
    let hasMultipleCurrentRecords: Bool

    static func load(item: ScheduledWorkoutExerciseSnapshot, schedule: ScheduledWorkout,
                     in context: ModelContext) throws -> Self {
        let family = try ExerciseIdentityIndex(context.fetch(FetchDescriptor<Exercise>())).family(for: item.exerciseID)
        let exerciseIDs = Array(family)
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate {
            exerciseIDs.contains($0.exerciseID)
        })).filter { $0.volumeUnit == item.volumeUnit }
        let snapshotIDs = snapshots.map(\.id)
        let logs = snapshotIDs.isEmpty ? [] : try context.fetch(FetchDescriptor<SetLog>(predicate: #Predicate {
            snapshotIDs.contains($0.sessionExerciseID) && $0.isCompleted && !$0.isWarmup && $0.reductionOrder == nil
        }))

        let scheduleID = schedule.id
        let snapshotsWithSets = Set(logs.map(\.sessionExerciseID))
        let sessionIDs = Array(Set(snapshots.filter { snapshotsWithSets.contains($0.id) }.map(\.sessionID)))
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate {
            $0.scheduledWorkoutID == scheduleID || sessionIDs.contains($0.id)
        }))
        let linked = sessions.filter { $0.scheduledWorkoutID == scheduleID && $0.status != .discarded }
        let logsBySnapshot = Dictionary(grouping: logs, by: \.sessionExerciseID)
        let current = linked.flatMap { session in
            snapshots.filter { $0.sessionID == session.id }.compactMap { snapshot -> Record? in
                let sets = (logsBySnapshot[snapshot.id] ?? []).filter {
                    $0.sessionID == session.id && $0.exerciseID == snapshot.exerciseID
                }.sorted { ($0.setNumber, $0.id.uuidString) < ($1.setNumber, $1.id.uuidString) }
                guard !sets.isEmpty else { return nil }
                return Record(date: TrainingHistoryDate.displayDate(session, schedule: schedule), sets: sets)
            }
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = schedule.plannedTimeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? .current
        let dayStart = calendar.startOfDay(for: TrainingScheduleDate.displayDate(schedule, timeZone: calendar.timeZone))
        let cutoff = min(linked.filter(\.isStartTimeKnown).map(\.startedAt).min() ?? dayStart, .now)
        let earlier = sessions.filter { $0.scheduledWorkoutID != scheduleID && $0.status == .completed }
        let earlierScheduleIDs = earlier.compactMap(\.scheduledWorkoutID)
        let earlierSchedules = earlierScheduleIDs.isEmpty ? [] : try context.fetch(FetchDescriptor<ScheduledWorkout>(
            predicate: #Predicate { earlierScheduleIDs.contains($0.id) }))
        let reference = WorkoutHistoryResolver.latest(exerciseID: item.exerciseID, unit: item.volumeUnit,
            equipment: item.equipment, before: cutoff, purpose: .display,
            sessions: earlier, snapshots: snapshots, logs: logs, schedules: earlierSchedules, identityIDs: family)
        let previous = reference.flatMap { reference -> Record? in
            guard let session = earlier.first(where: { $0.id == reference.sessionID }) else { return nil }
            let logsByID = Dictionary(logs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let sets = reference.sets.compactMap { logsByID[$0.id] }
            let previousSchedule = earlierSchedules.first { $0.id == session.scheduledWorkoutID }
            return Record(date: TrainingHistoryDate.displayDate(session, schedule: previousSchedule),
                sets: sets, equipmentMatch: reference.equipmentMatch)
        }
        return Self(current: current.count == 1 ? current.first : nil, previous: previous,
            hasMultipleCurrentRecords: current.count > 1)
    }
}

enum SavedPlanDisplay {
    static func missingSets(_ item: ScheduledWorkoutExerciseSnapshot) -> String {
        "已保存 \(item.targetSets) 组，逐组目标未保存"
    }

    static func repetitionSummary(_ item: ScheduledWorkoutExerciseSnapshot) -> String {
        guard let first = item.plannedSets.first, let last = item.plannedSets.last else { return "目标未保存" }
        let values = item.plannedSets.map(\.reps)
        let suffix: String
        switch item.volumeUnit {
        case .second: suffix = "秒"
        case .meter: suffix = "趟"
        case .count: suffix = item.volumeUnit.symbol
        case .kilogram, .bodyweight: suffix = "次"
        }
        if values.allSatisfy({ $0 == first.reps }) { return "\(first.reps)\(suffix)" }
        if zip(values, values.dropFirst()).allSatisfy({ $0 >= $1 }) || zip(values, values.dropFirst()).allSatisfy({ $0 <= $1 }) {
            return "\(first.reps)→\(last.reps)\(suffix)"
        }
        return "\(values.min()!)–\(values.max()!)\(suffix)"
    }

    static func commonRest(_ item: ScheduledWorkoutExerciseSnapshot) -> String? {
        commonRest(item.plannedSets, defaultSeconds: item.restSeconds)
    }

    static func commonRest(_ plannedSets: [WorkoutSetPlan], defaultSeconds: Int) -> String? {
        let rests = plannedSets.map { rest($0, defaultSeconds: defaultSeconds) }
        return Set(rests).count == 1 ? rests.first : nil
    }

    static func rest(_ set: WorkoutSetPlan, defaultSeconds: Int) -> String {
        guard let plan = set.prescription, plan.restLowerSeconds != plan.restUpperSeconds else {
            return "\(set.prescription?.restLowerSeconds ?? defaultSeconds)秒"
        }
        return "\(plan.restLowerSeconds)–\(plan.restUpperSeconds)秒"
    }

    static func rir(_ prescription: WorkoutSetPrescription) -> String? {
        guard let lower = prescription.rirLower, let upper = prescription.rirUpper else { return nil }
        return lower == upper ? "RIR \(lower)" : "RIR \(lower)–\(upper)"
    }

    static func target(_ set: WorkoutSetPlan, unit: ExerciseVolumeUnit) -> String {
        switch unit {
        case .kilogram:
            if set.weight == 0, set.actualDefaultPolicy == .blank || set.weightSide == .unknown {
                return "重量待校准 · \(set.reps) 次（\(set.repsSide.title)）"
            }
            return "\(TrainingFormatters.weight(set.weight)) kg（\(set.weightSide.title)） · \(set.reps) 次（\(set.repsSide.title)）"
        case .bodyweight: return "自重 · \(set.reps) 次（\(set.repsSide.title)）"
        case .meter: return "\(TrainingFormatters.weight(set.weight)) 米 × \(set.reps) 趟"
        case .second: return "\(set.reps) 秒"
        case .count: return "\(set.reps) \(unit.symbol)（\(set.repsSide.title)）"
        }
    }
}

