import Foundation
import SwiftData

enum TrainingSplitStyle: String, Codable, CaseIterable {
    case bodyPartSplit
    case upperLowerAlternating

    var title: String {
        switch self {
        case .bodyPartSplit: return "四日部位分化"
        case .upperLowerAlternating: return "上下肢周交替"
        }
    }
}

enum CompoundTask: String, Codable, Hashable {
    case targetRelevantV1
    case targetRelevant32V2
}

struct StrengthSessionPolicy: Codable, Hashable {
    let exerciseCount: Int
    let plannedSetsPerExercise: Int
    let minimumFullBodyCompoundCount: Int
    var compoundTask: CompoundTask? = nil

    static let normalSevenWithFullBody = StrengthSessionPolicy(
        exerciseCount: 7, plannedSetsPerExercise: 4, minimumFullBodyCompoundCount: 1)

    static let normalSevenWithTargetCompound = StrengthSessionPolicy(
        exerciseCount: 7, plannedSetsPerExercise: 4, minimumFullBodyCompoundCount: 0,
        compoundTask: .targetRelevantV1)

    static let normalEightWithTargetCompound = StrengthSessionPolicy(
        exerciseCount: 8, plannedSetsPerExercise: 4, minimumFullBodyCompoundCount: 0,
        compoundTask: .targetRelevant32V2)

    var isValid: Bool {
        if compoundTask == .targetRelevant32V2 {
            return exerciseCount == 8 && plannedSetsPerExercise == 4 && minimumFullBodyCompoundCount == 0
        }
        if compoundTask == .targetRelevantV1 {
            return exerciseCount == 7 && plannedSetsPerExercise == 4 && minimumFullBodyCompoundCount == 0
        }
        return (1...12).contains(exerciseCount) && (1...8).contains(plannedSetsPerExercise)
            && (1...exerciseCount).contains(minimumFullBodyCompoundCount)
    }
}

enum LowerBodyPlanningPreference: String, Codable, Hashable {
    case standingCurlAndCoreOpening

    static let revisionCode = "TP-20261126-11"
    static let ruleCode = "LOWER-BODY-PREF-20261126-01"
    static let standingCurlID = UUID(uuidString: "C1BB8E6C-AF6C-421A-8001-51F2CA873587")!
}

struct TrainingPreferenceSnapshot: Codable, Hashable {
    var revisionCode: String
    var splitStyle: TrainingSplitStyle
    var strengthDaysPerWeek: Int
    var maxFocusAreasPerSession: Int
    var sessionMinutesLower: Int
    var sessionMinutesUpper: Int
    var preferredTrainingTime: String
    var preferredLocations: [String]
    var avoidsRunning: Bool
    var jumpRopeSessionsPerWeek: Int
    var zone2SessionsPerWeek: Int
    var zone2Minutes: Int
    var foundationalMuscleGroups: [String]
    var extraVolumeMuscleGroups: [String]
    var constraints: [String]
    /// Missing in legacy snapshots; their original fixed-weight behavior remains unchanged.
    var preferredSetPlanPattern: SetPlanPattern? = nil
    /// Nil retains the historical separately counted cardio goals.
    var totalCardioSessionsPerWeek: Int? = nil
    var strengthSessionPolicy: StrengthSessionPolicy? = nil
    var lowerBodyPlanning: LowerBodyPlanningPreference? = nil

    func defaultPattern(for exercise: Exercise) -> SetPlanPattern {
        let name = exercise.name.lowercased()
        guard exercise.volumeUnit == .kilogram,
              !["高翻", "抓举", "power clean"].contains(where: name.contains) else { return .fixed }
        return preferredSetPlanPattern ?? .fixed
    }

    static let confirmed = TrainingPreferenceSnapshot(
        revisionCode: "TP-20260908-01",
        splitStyle: .bodyPartSplit,
        strengthDaysPerWeek: 4,
        maxFocusAreasPerSession: 2,
        sessionMinutesLower: 60,
        sessionMinutesUpper: 90,
        preferredTrainingTime: "早晨",
        preferredLocations: ["商业健身房", "家中"],
        avoidsRunning: true,
        jumpRopeSessionsPerWeek: 2,
        zone2SessionsPerWeek: 1,
        zone2Minutes: 30,
        foundationalMuscleGroups: ["胸部", "背部", "腿部", "臀部"],
        extraVolumeMuscleGroups: ["肩部", "手臂"],
        constraints: [
            "每次聚焦 1–2 个肌群，避免全身混合训练",
            "大肌群优先保留力量与有效训练量，肩部和手臂安排额外组数",
            "早晨只有咖啡和电解质饮料时，首个主项按上次工作重量下调 5%–10%，保留 3–4 RIR",
            "不跑步；跳绳出现足踝或膝部不适时改为低冲击有氧",
            "肌酐偏高且医生要求控制肉量；训练编排不得推导高蛋白或营养处方"
        ]
    )

    static let weekdayFocused: TrainingPreferenceSnapshot = {
        var snapshot = confirmed
        snapshot.revisionCode = "TP-20260908-02"
        snapshot.constraints = [
            "每次只聚焦 1 个主肌群与 1 个辅助肌群，不采用全身混合训练",
            "工作日完成全部核心力量训练；周末默认休息，短有氧仅在本人主动选择时安排",
            "胸部单次 14–16 个有效组、背部单次 16–18 个有效组；肩臂专门日 24–28 个有效组",
            "复合动作主组保留 1–2 RIR，随后完成 2–3 个减重组；孤立动作最后一组可到 0–1 RIR",
            "热身和递增组不计入有效容量；连续两个动作表现下降超过约 10% 或训练达到 90 分钟时停止追加孤立组",
            "早晨只有咖啡和电解质饮料时，首个主项按上次工作重量下调 5%–10%，保留 3–4 RIR",
            "不跑步；跳绳出现足踝或膝部不适时改为低冲击有氧",
            "Notes 重量口径尚未明确，不把其中数字自动换算为公斤、总重、单边、单只或一对",
            "肌酐偏高且医生要求控制肉量；训练编排不得推导高蛋白或营养处方"
        ]
        return snapshot
    }()

    static let postTravelRestoration: TrainingPreferenceSnapshot = {
        var snapshot = weekdayFocused
        snapshot.revisionCode = "TP-20260928-05"
        return snapshot
    }()

    var isValid: Bool {
        !revisionCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (1...7).contains(strengthDaysPerWeek) && (1...(splitStyle == .upperLowerAlternating ? 3 : 2)).contains(maxFocusAreasPerSession)
            && (15...180).contains(sessionMinutesLower) && (sessionMinutesLower...240).contains(sessionMinutesUpper)
            && (0...7).contains(jumpRopeSessionsPerWeek) && (0...7).contains(zone2SessionsPerWeek)
            && (totalCardioSessionsPerWeek.map { (0...7).contains($0) } ?? true)
            && (5...120).contains(zone2Minutes)
            && (strengthSessionPolicy?.isValid ?? true)
    }

    func defaultSetCount(for muscleGroup: String) -> Int {
        if let strengthSessionPolicy { return strengthSessionPolicy.plannedSetsPerExercise }
        return (foundationalMuscleGroups + extraVolumeMuscleGroups).contains(muscleGroup) ? 4 : 3
    }
}

struct ProgramCardioDraft: Codable, Hashable, Identifiable {
    var code: String
    var title: String
    var weekday: Int
    var timing: String
    var activeSeconds: Int?
    var elapsedSeconds: Int?
    var intervals: String
    var guidance: String
    var catalogExerciseID: UUID? = nil
    var activeSecondsUpper: Int? = nil
    var id: String { code }
}

struct TrainingProgramSnapshot: Codable, Hashable {
    var code: String
    var title: String
    var preferenceRevisionCode: String
    var strengthWorkouts: [ProgramWorkoutDraft]
    var cardioWorkouts: [ProgramCardioDraft]
    var progressionRule: String
    var lowEnergyRule: String
    var confirmedImport: ConfirmedTrainingPlanSource? = nil

    var isValid: Bool {
        !code.isEmpty && !title.isEmpty && !preferenceRevisionCode.isEmpty
            && (1...7).contains(strengthWorkouts.count) && cardioWorkouts.count <= 14
            && Set(strengthWorkouts.map(\.code)).count == strengthWorkouts.count
            && Set(strengthWorkouts.map(\.weekday)).count == strengthWorkouts.count
            && Set(cardioWorkouts.map(\.code)).count == cardioWorkouts.count
            && strengthWorkouts.allSatisfy { workout in
                !workout.code.isEmpty && !workout.title.isEmpty && (1...7).contains(workout.weekday)
                    && (1...30).contains(workout.exercises.count)
                    && workout.exercises.allSatisfy {
                        !$0.name.isEmpty && (1...20).contains($0.sets)
                            && (1...10000).contains($0.repsLower) && ($0.repsLower...10000).contains($0.repsUpper)
                            && (0...3600).contains($0.restSeconds)
                            && ExerciseVolumeUnit(rawValue: $0.volumeUnitRaw) != nil
                    }
            }
            && cardioWorkouts.allSatisfy { cardio in
                !cardio.code.isEmpty && !cardio.title.isEmpty && (1...7).contains(cardio.weekday)
                    && (cardio.activeSeconds.map { (1...86400).contains($0) } ?? true)
                    && (cardio.elapsedSeconds.map { (1...86400).contains($0) } ?? true)
                    && (cardio.activeSecondsUpper.map { upper in
                        guard let lower = cardio.activeSeconds else { return false }
                        return (lower...86400).contains(upper)
                    } ?? true)
                    && JumpRopeDurationValidation.isValid(active: cardio.activeSeconds, elapsed: cardio.elapsedSeconds)
            }
    }
}

@Model
final class TrainingPreferenceRevision {
    var id: UUID = UUID()
    var revisionCode: String = ""
    var revision: Int = 1
    var effectiveAt: Date = Date.now
    var createdAt: Date = Date.now
    var reason: String = ""
    var snapshotJSON: String = ""

    init(
        id: UUID = UUID(),
        snapshot: TrainingPreferenceSnapshot,
        revision: Int,
        effectiveAt: Date,
        reason: String
    ) throws {
        self.id = id
        self.revisionCode = snapshot.revisionCode
        self.revision = revision
        self.effectiveAt = effectiveAt
        self.createdAt = .now
        self.reason = reason
        self.snapshotJSON = String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self)
    }

    init(
        id: UUID,
        revisionCode: String,
        revision: Int,
        effectiveAt: Date,
        createdAt: Date,
        reason: String,
        snapshotJSON: String
    ) {
        self.id = id
        self.revisionCode = revisionCode
        self.revision = revision
        self.effectiveAt = effectiveAt
        self.createdAt = createdAt
        self.reason = reason
        self.snapshotJSON = snapshotJSON
    }

    var snapshot: TrainingPreferenceSnapshot? {
        try? JSONDecoder().decode(TrainingPreferenceSnapshot.self, from: Data(snapshotJSON.utf8))
    }
}

@Model
final class TrainingProgramRevision {
    var id: UUID = UUID()
    var programID: UUID?
    var preferenceRevisionID: UUID = UUID()
    var preferenceRevisionCode: String = ""
    var revision: Int = 1
    var effectiveDate: Date = Date.now
    var createdAt: Date = Date.now
    var reason: String = ""
    var snapshotJSON: String = ""

    init(
        id: UUID = UUID(),
        programID: UUID?,
        preferenceRevision: TrainingPreferenceRevision,
        snapshot: TrainingProgramSnapshot,
        revision: Int,
        effectiveDate: Date,
        reason: String
    ) throws {
        self.id = id
        self.programID = programID
        self.preferenceRevisionID = preferenceRevision.id
        self.preferenceRevisionCode = preferenceRevision.revisionCode
        self.revision = revision
        self.effectiveDate = FatLossCalendar.day(effectiveDate)
        self.createdAt = .now
        self.reason = reason
        self.snapshotJSON = String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self)
    }

    init(
        id: UUID,
        programID: UUID?,
        preferenceRevisionID: UUID,
        preferenceRevisionCode: String,
        revision: Int,
        effectiveDate: Date,
        createdAt: Date,
        reason: String,
        snapshotJSON: String
    ) {
        self.id = id
        self.programID = programID
        self.preferenceRevisionID = preferenceRevisionID
        self.preferenceRevisionCode = preferenceRevisionCode
        self.revision = revision
        self.effectiveDate = effectiveDate
        self.createdAt = createdAt
        self.reason = reason
        self.snapshotJSON = snapshotJSON
    }

    var snapshot: TrainingProgramSnapshot? {
        try? JSONDecoder().decode(TrainingProgramSnapshot.self, from: Data(snapshotJSON.utf8))
    }
}

enum TrainingPreferenceError: LocalizedError, Equatable {
    case invalidInput(String)
    var errorDescription: String? {
        if case .invalidInput(let message) = self { return message }
        return nil
    }
}

@MainActor
enum TrainingPreferenceService {
    /// Fast startup path: fetches revisions once and short-circuits when all required revisions already exist.
    static func ensureStartupPreferences(
        in context: ModelContext,
        includeAlternating: Bool,
        includeFullBody: Bool,
        includeStandardTail: Bool,
        on date: Date = .now
    ) throws {
        guard isRegistered(in: context) else { return }
        let existing = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        let codes = Set(existing.map(\.revisionCode))
        var requiredCodes: [String] = []
        if existing.isEmpty || codes.contains(TrainingPreferenceSnapshot.confirmed.revisionCode) {
            requiredCodes.append(TrainingPreferenceSnapshot.weekdayFocused.revisionCode)
        }
        if date >= FatLossCalendar.date(2026, 10, 21) { requiredCodes.append("TP-20261021-06") }
        if includeAlternating { requiredCodes.append("TP-20261030-07") }
        if includeFullBody { requiredCodes.append("TP-20261113-08") }
        if includeStandardTail {
            requiredCodes.append("TP-20261116-09")
            requiredCodes.append("TP-20261117-10")
            if date >= FatLossCalendar.date(2026, 11, 26) {
                requiredCodes.append(LowerBodyPlanningPreference.revisionCode)
            }
        }
        if !existing.isEmpty, requiredCodes.allSatisfy(codes.contains) {
            return
        }
        _ = try ensureConfirmedProfile(in: context)
        _ = try ensurePyramidPreference(in: context, on: date)
        if includeAlternating {
            _ = try ensureAlternatingPreference(in: context)
            if includeFullBody {
                _ = try ensureFullBodyCompoundPreference(in: context)
            }
        }
        if includeStandardTail {
            _ = try ensureTargetCompoundPreference(in: context)
            _ = try ensureCoach32Preference(in: context)
            _ = try ensureLowerBodyPlanningPreference(in: context, on: date)
        }
    }

    /// Appends the owner's confirmed defaults once, leaving every historical revision intact.
    @discardableResult
    static func ensureAlternatingPreference(in context: ModelContext) throws -> TrainingPreferenceRevision? {
        let code = "TP-20261030-07"
        let effectiveAt = FatLossCalendar.date(2026, 10, 30)
        guard isRegistered(in: context) else { return nil }
        let all = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        if let existing = all.first(where: { $0.revisionCode == code }) { return existing }
        guard let previous = effective(all, on: effectiveAt), var snapshot = previous.snapshot else { return nil }
        snapshot.revisionCode = code
        snapshot.splitStyle = .upperLowerAlternating
        snapshot.strengthDaysPerWeek = 3
        snapshot.maxFocusAreasPerSession = 3
        snapshot.jumpRopeSessionsPerWeek = 0
        snapshot.zone2SessionsPerWeek = 0
        snapshot.totalCardioSessionsPerWeek = 2
        snapshot.preferredSetPlanPattern = .pyramidUp
        let superseded = ["每次只聚焦 1 个主肌群", "工作日完成全部核心力量训练", "胸部单次 14–16", "正常胸背腿课主肌群至少4个动作"]
        let retainedConstraints = snapshot.constraints.filter { constraint in
            !superseded.contains(where: constraint.contains)
        }
        snapshot.constraints = [
            "2026-11-02 上肢周为锚点，上肢与下肢自然周交替；每周三次力量、两次有氧，工作日优先，周末休息且每天不分课。",
            "上肢周胸肩、背腹、胸背肩综合；综合课按胸2、背2、肩3、腹1的本人确认例外编排。",
            "每周至少4个不同腹部动作，优先负重和侧腹；例外须说明并确认。肩部覆盖前中后束。",
            "常规动作四个有效工作组14/12/10/8；主要复合动作每组增加5 kg，小肌群2.5 kg，设备和计量口径需现场校准。",
            "特殊动作单独设定；优先一项适合的重点动作在末组后立即降重继续，不将其作为实际已完成记录。",
            "胸背腿日保留至少4个工作组的指定卧推、划船/下拉或深蹲/硬拉；训练及完整估时不超过90分钟。",
            "不跑步；疼痛或恢复欠佳时停止受影响动作并调整。体能、设备及重量口径未知时保持未知。",
            "肌酐偏高且医生要求控制肉量；训练编排不得推导高蛋白或营养处方。"
        ] + retainedConstraints
        return try append(snapshot: snapshot, effectiveAt: effectiveAt,
            reason: "REQ-20261030-151014：本人确认上下肢周交替、三力量两有氧与工作组规则；旧版本保留。", in: context)
    }

    @discardableResult
    static func ensureFullBodyCompoundPreference(in context: ModelContext) throws -> TrainingPreferenceRevision? {
        let code = "TP-20261113-08"
        let effectiveAt = FatLossCalendar.date(2026, 11, 13)
        guard isRegistered(in: context) else { return nil }
        let all = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        if let existing = all.first(where: { $0.revisionCode == code }) { return existing }
        guard let previous = effective(all, on: effectiveAt), var snapshot = previous.snapshot,
              snapshot.splitStyle == .upperLowerAlternating, snapshot.strengthDaysPerWeek == 3,
              snapshot.totalCardioSessionsPerWeek == 2 else { return nil }
        snapshot.revisionCode = code
        snapshot.strengthSessionPolicy = .normalSevenWithFullBody
        snapshot.constraints.removeAll {
            $0.contains("胸2、背2、肩3、腹1") || $0.contains("每次只聚焦 1 个主肌群")
                || $0.contains("正常胸背腿课主肌群至少4个动作")
        }
        snapshot.constraints.append("正常力量课在原有七个动作中包含至少一个经身份核对的高消耗全身复合动作；每项四计划组，共二十八组，完整估时不超过九十分钟；有氧不追加。")
        snapshot.constraints.append("上肢周新版默认：胸肩为胸4、肩辅助1、腹1、全身1；背腹为背4、腹2、全身1；综合为胸主项1、背主项1、肩前中后各1、腹1、全身1。综合课与肩专项逐日核对肩三束，胸肩单个肩辅助不承担三束覆盖；每周核对四种不同腹部动作。")
        return try append(snapshot: snapshot, effectiveAt: effectiveAt,
            reason: "REQ-20261113-113540：本人确认七动作、各四组及至少一个全身复合动作；历史计划与完成组保留。", in: context)
    }
    @discardableResult
    static func ensureTargetCompoundPreference(in context: ModelContext) throws -> TrainingPreferenceRevision? {
        let code = "TP-20261116-09"
        let effectiveAt = FatLossCalendar.date(2026, 11, 16)
        guard isRegistered(in: context) else { return nil }
        let all = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        if let existing = all.first(where: { $0.revisionCode == code }) { return existing }
        guard let previous = effective(all, on: effectiveAt), var snapshot = previous.snapshot,
              snapshot.splitStyle == .upperLowerAlternating, snapshot.strengthDaysPerWeek == 3,
              snapshot.totalCardioSessionsPerWeek == 2 else { return nil }
        snapshot.revisionCode = code
        snapshot.strengthSessionPolicy = .normalSevenWithTargetCompound
        snapshot.constraints.removeAll { $0.contains("全身复合动作") || $0.contains("全身1") }
        snapshot.constraints.append("正常力量课七动作、每项四工作组；目标复合动作强化或补充当天主练肌群，相关主要肌群承担主动任务，合格主项可兼任，不另占独立全身动作位。")
        snapshot.constraints.append("保留指定主项、肩三束、每周四种腹部动作、恢复与九十分钟上限；剩余动作位按当天重点与关联肌群补足，本周具体手臂分配不作为永久配额。")
        return try append(snapshot: snapshot, effectiveAt: effectiveAt,
            reason: "REQ-20261116-143219：本人确认目标相关复合任务，主项可兼任；历史偏好、计划与完成组保留。", in: context)
    }

    @discardableResult
    static func ensureCoach32Preference(in context: ModelContext) throws -> TrainingPreferenceRevision? {
        let code = "TP-20261117-10"
        let date = FatLossCalendar.date(2026, 11, 17)
        guard isRegistered(in: context) else { return nil }
        let all = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        if let existing = all.first(where: { $0.revisionCode == code }) { return existing }
        guard let previous = effective(all, on: date), var snapshot = previous.snapshot,
              snapshot.splitStyle == .upperLowerAlternating, snapshot.strengthDaysPerWeek == 3,
              snapshot.totalCardioSessionsPerWeek == 2 else { return nil }
        snapshot.revisionCode = code
        snapshot.strengthSessionPolicy = .normalEightWithTargetCompound
        snapshot.constraints.removeAll { $0.contains("七动作") || $0.contains("七个动作") || $0.contains("剩余动作位") }
        snapshot.constraints += [
            "正常新力量课8个不同正式动作，每项4工作组，共32组；胸配直接三头，背配直接二头。",
            "上肢综合胸主项1、背主项1、肩前中后各1、二头1、三头1、腹1。保留专项主肌至少4动作、指定主项及每周4种腹部。",
            "单课异常须明确适用日期、非空原因、正常基线和逐项减量/替换；保留疼痛、功能、恢复硬门和完整90分钟上限；不延用到新日期。",
            "完整估时包含执行、两侧换边、局部组间休息、每项准备转场和正缓冲；仅互不竞争的辅助可按明确顺序交替，不缩短必要休息。"
        ]
        return try append(snapshot: snapshot, effectiveAt: date,
            reason: "REQ-20261117-080829：本人确认正常8动作32组、胸三头背二头及综合八位；异常单日明确确认，旧快照与实际保留。", in: context)
    }

    @discardableResult
    static func ensureLowerBodyPlanningPreference(in context: ModelContext, on date: Date = .now) throws -> TrainingPreferenceRevision? {
        let effectiveAt = FatLossCalendar.date(2026, 11, 26)
        guard date >= effectiveAt, isRegistered(in: context) else { return nil }
        let code = LowerBodyPlanningPreference.revisionCode
        let all = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        if let existing = all.first(where: { $0.revisionCode == code }) { return existing }
        let standingCurlID = LowerBodyPlanningPreference.standingCurlID
        let standingCurl = FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == standingCurlID })
        guard let previous = effective(all, on: effectiveAt), var snapshot = previous.snapshot,
              snapshot.strengthSessionPolicy == .normalEightWithTargetCompound,
              try context.fetchCount(standingCurl) == 1 else { return nil }
        snapshot.revisionCode = code
        snapshot.lowerBodyPlanning = .standingCurlAndCoreOpening
        snapshot.constraints.append("下肢使用个人库站姿腿弯举。综合课热身后做侧平板，接哈克深蹲与罗马尼亚硬拉，随后做悬垂举腿。")
        return try append(snapshot: snapshot, effectiveAt: effectiveAt,
            reason: "REQ-20261126-204318：本人确认后续下肢器械和开场顺序。", in: context)
    }

    /// Owner-confirmed default only; does not regenerate a program or touch existing plans.
    @discardableResult
    static func ensurePyramidPreference(in context: ModelContext, on date: Date = .now) throws -> TrainingPreferenceRevision? {
        let code = "TP-20261021-06"
        let effectiveAt = FatLossCalendar.date(2026, 10, 21)
        guard date >= effectiveAt, isRegistered(in: context),
              let current = try current(in: context, on: date), var snapshot = current.snapshot else { return nil }
        let all = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        guard !all.contains(where: { $0.revisionCode == code }) else { return current }
        snapshot.revisionCode = code
        snapshot.preferredSetPlanPattern = .pyramidUp
        snapshot.constraints = snapshot.constraints.map {
            $0.replacingOccurrences(of: "随后完成 2–3 个减重组", with: "新建默认递增金字塔，逐组目标单独核对")
                .replacingOccurrences(of: "热身和递增组不计入有效容量", with: "热身不计入工作容量；递增工作组计入工作容量")
        }
        snapshot.constraints += [
            "新建常规抗阻默认递增金字塔，允许逐动作调整；技术、自重及时间距离动作保留专用规则",
            "递增工作组计入工作容量，递增热身单独统计；旧Notes性质不明的记录不倒推为工作组",
            "正常胸背腿课主肌群至少4个动作；常规抗阻至少3工作组、重点复合至少4组，异常恢复按既有例外处理"
        ]
        return try append(snapshot: snapshot, effectiveAt: max(effectiveAt, current.effectiveAt),
                          reason: "REQ-20261021-103533：本人确认递增金字塔默认及历史衔接；原处方和实际保留", in: context)
    }
    static func isRegistered(in context: ModelContext) -> Bool {
        context.container.schema.entities.contains {
            $0.name == String(describing: TrainingPreferenceRevision.self)
        }
    }

    static func effective(_ revisions: [TrainingPreferenceRevision], on date: Date = .now) -> TrainingPreferenceRevision? {
        revisions.filter { $0.effectiveAt <= date }.sorted {
            if $0.effectiveAt == $1.effectiveAt { return $0.revision > $1.revision }
            return $0.effectiveAt > $1.effectiveAt
        }.first
    }

    static func current(in context: ModelContext, on date: Date = .now) throws -> TrainingPreferenceRevision? {
        guard isRegistered(in: context) else { return nil }
        let model = effective(try context.fetch(FetchDescriptor<TrainingPreferenceRevision>()), on: date)
        if let model, model.snapshot?.isValid != true {
            throw TrainingPreferenceError.invalidInput("当前训练偏好无法读取，请保留原数据并检查备份。")
        }
        return model
    }

    @discardableResult
    static func ensureConfirmedProfile(in context: ModelContext) throws -> TrainingPreferenceRevision? {
        guard isRegistered(in: context) else { return nil }
        var all = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        if all.isEmpty {
            let model = try TrainingPreferenceRevision(
                id: UUID(uuidString: "D86CFE65-98BA-5DD4-ABCD-202609080002")!,
                snapshot: .weekdayFocused, revision: 1,
                effectiveAt: FatLossCalendar.date(2026, 9, 8),
                reason: "用户确认工作日优先、上肢高集中高容量与周末家庭时间；Notes 重量口径保持未知"
            )
            context.insert(model)
            try context.save()
            return model
        }
        let hasLegacyConfirmed = all.contains { $0.revisionCode == TrainingPreferenceSnapshot.confirmed.revisionCode }
        if hasLegacyConfirmed && !all.contains(where: { $0.revisionCode == TrainingPreferenceSnapshot.weekdayFocused.revisionCode }) {
            let model = try TrainingPreferenceRevision(
                id: UUID(uuidString: "D86CFE65-98BA-5DD4-ABCD-202609080002")!,
                snapshot: .weekdayFocused,
                revision: (all.map(\.revision).max() ?? 0) + 1,
                effectiveAt: FatLossCalendar.date(2026, 9, 8),
                reason: "用户确认工作日优先、上肢高集中高容量与周末家庭时间；Notes 重量口径保持未知"
            )
            context.insert(model)
            try context.save()
            all.append(model)
        }
        return try current(in: context)
    }

    @discardableResult
    static func append(snapshot: TrainingPreferenceSnapshot, effectiveAt: Date, reason: String,
                       in context: ModelContext) throws -> TrainingPreferenceRevision {
        let all = try context.fetch(FetchDescriptor<TrainingPreferenceRevision>())
        guard snapshot.isValid, !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !all.contains(where: { $0.revisionCode == snapshot.revisionCode }) else {
            throw TrainingPreferenceError.invalidInput("训练偏好数值、版本号或修改原因无效；请使用新的版本号。")
        }
        let model = try TrainingPreferenceRevision(snapshot: snapshot,
            revision: (all.map(\.revision).max() ?? 0) + 1, effectiveAt: FatLossCalendar.day(effectiveAt), reason: reason)
        context.insert(model)
        try context.save()
        return model
    }

    static func effectiveProgram(_ revisions: [TrainingProgramRevision], programID: UUID?, on date: Date) -> TrainingProgramRevision? {
        let day = FatLossCalendar.day(date)
        return revisions.filter {
            $0.programID == programID && $0.effectiveDate <= day && day < FatLossCalendar.adding(7, to: $0.effectiveDate)
        }.sorted {
            if $0.effectiveDate == $1.effectiveDate { return $0.revision > $1.revision }
            return $0.effectiveDate > $1.effectiveDate
        }.first
    }

    @discardableResult
    static func appendProgram(snapshot: TrainingProgramSnapshot, preference: TrainingPreferenceRevision,
                              programID: UUID?, effectiveDate: Date, reason: String,
                              in context: ModelContext) throws -> TrainingProgramRevision {
        let day = FatLossCalendar.day(effectiveDate)
        guard snapshot.isValid, snapshot.preferenceRevisionCode == preference.revisionCode,
              snapshot.strengthWorkouts.count == preference.snapshot?.strengthDaysPerWeek,
              try current(in: context, on: day)?.id == preference.id,
              !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TrainingPreferenceError.invalidInput("编排内容、关联偏好、生效日期或调整原因无效。")
        }
        let revisions = try context.fetch(FetchDescriptor<TrainingProgramRevision>()).filter { $0.programID == programID }
        let model = try TrainingProgramRevision(programID: programID, preferenceRevision: preference,
            snapshot: snapshot, revision: (revisions.map(\.revision).max() ?? 0) + 1,
            effectiveDate: day, reason: reason)
        context.insert(model)
        try context.save()
        return model
    }
}
