import Foundation
import SwiftData

struct ExerciseIdentityIndex {
    let byID: [UUID: Exercise]

    init(_ exercises: [Exercise]) throws {
        var result: [UUID: Exercise] = [:]
        for exercise in exercises {
            guard result.updateValue(exercise, forKey: exercise.id) == nil else {
                throw ArchivedExerciseCleanup.invalid("动作ID重复")
            }
        }
        let currentIDs = Set(result.keys)
        for exercise in exercises {
            for retired in try Self.retiredIDs(exercise.retiredExerciseIDsJSON) {
                guard retired != exercise.id, !currentIDs.contains(retired), result[retired] == nil,
                      ArchivedExerciseCleanup.entries.contains(where: { $0.source.id == retired && $0.primary.id == exercise.id }) else {
                    throw ArchivedExerciseCleanup.invalid("历史身份重复、冲突或不在确认清单内")
                }
                result[retired] = exercise
            }
        }
        byID = result
    }

    func family(for id: UUID) -> Set<UUID> { byID[id]?.historyIdentityIDs ?? [id] }

    static func retiredIDs(_ json: String?) throws -> [UUID] {
        guard let json else { return [] }
        guard let data = json.data(using: .utf8), let ids = try? JSONDecoder().decode([UUID].self, from: data),
              ids.count == Set(ids).count, ids.count <= ArchivedExerciseCleanup.entries.count else {
            throw ArchivedExerciseCleanup.invalid("历史身份元数据无效")
        }
        return ids
    }

    static func encoded(_ ids: Set<UUID>) throws -> String? {
        guard !ids.isEmpty else { return nil }
        return String(decoding: try JSONEncoder().encode(ids.sorted { $0.uuidString < $1.uuidString }), as: UTF8.self)
    }

    static func resolvedCatalog(_ exercises: [Exercise]) -> [UUID: Exercise] {
        (try? Self(exercises).byID) ?? Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

extension Exercise {
    var historyIdentityIDs: Set<UUID> {
        let retired = (try? ExerciseIdentityIndex.retiredIDs(retiredExerciseIDsJSON)) ?? []
        guard retired.allSatisfy({ id in
            ArchivedExerciseCleanup.entries.contains { $0.source.id == id && $0.primary.id == self.id }
        }) else { return [id] }
        return Set(retired).union([id])
    }
}

enum ArchivedExerciseCleanup {
    struct SourceContent {
        let defaultRestSeconds: Int
        let notes: String
        let referenceURL: String
        let terminologyStandardNameZH: String?
        let terminologyStandardNameEN: String?
        let terminologyReviewStatusRaw: String?
        let terminologyConfidenceRaw: String?
        let terminologyMergeGroup: String?
        let terminologyReviewNote: String?
        let terminologyCatalogVersion: String?
        let createdAt: TimeInterval
        let updatedAt: TimeInterval
        let reviewedAt: TimeInterval?

        // v19 JSON dates omit subseconds; compare the captured dates at that legacy precision.
        func matches(_ exercise: Exercise) -> Bool {
            exercise.defaultRestSeconds == defaultRestSeconds
                && exercise.notes == notes
                && exercise.referenceURL == referenceURL
                && exercise.terminologyStandardNameZH == terminologyStandardNameZH
                && exercise.terminologyStandardNameEN == terminologyStandardNameEN
                && exercise.terminologyReviewStatusRaw == terminologyReviewStatusRaw
                && exercise.terminologyConfidenceRaw == terminologyConfidenceRaw
                && exercise.terminologyMergeGroup == terminologyMergeGroup
                && exercise.terminologyReviewNote == terminologyReviewNote
                && exercise.terminologyCatalogVersion == terminologyCatalogVersion
                && floor(exercise.createdAt.timeIntervalSinceReferenceDate) == floor(createdAt)
                && floor(exercise.updatedAt.timeIntervalSinceReferenceDate) == floor(updatedAt)
                && exercise.terminologyReviewedAt.map { floor($0.timeIntervalSinceReferenceDate) } == reviewedAt.map { floor($0) }
        }
    }
    struct Definition {
        let id: UUID
        let name: String
        let muscleGroup: String
        let equipment: String
        let unitRaw: String?
        let canonicalID: String?
        let decisionRaw: String?
        let archived: Bool
        let builtIn: Bool
        var sourceContent: SourceContent? = nil

        func matches(_ exercise: Exercise) -> Bool {
            exercise.id == id && exercise.name == name && exercise.muscleGroup == muscleGroup
                && exercise.equipment == equipment && exercise.volumeUnitRaw == unitRaw
                && exercise.terminologyCanonicalID == canonicalID && exercise.terminologyDecisionRaw == decisionRaw
                && exercise.isArchived == archived && exercise.isBuiltIn == builtIn
                && (sourceContent?.matches(exercise) ?? true)
        }
    }
    struct Entry { let source: Definition; let primary: Definition }
    enum Result: Equatable { case unchanged, delayed, removed(Int) }
    static let strictSquatID = UUID(uuidString: "08D277E0-AC9D-4B72-96FF-31B90EBA38AA")!
    static let entries: [Entry] = [
        .init(source: .init(id: UUID(uuidString: "10D84391-E881-4190-BF55-A837FDF54853")!, name: "坐姿推举", muscleGroup: "肩部", equipment: "哑铃", unitRaw: nil, canonicalID: "seated_dumbbell_shoulder_press", decisionRaw: "accepted", archived: true, builtIn: true, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "坐姿哑铃肩上推举", terminologyStandardNameEN: "Seated Dumbbell Shoulder Press", terminologyReviewStatusRaw: "mergeReview", terminologyConfidenceRaw: "high", terminologyMergeGroup: "merge_seated_dumbbell_shoulder_press", terminologyReviewNote: "需确认动作方式与哑铃重量口径一致。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 807178176.355062, updatedAt: 811815927.435678, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "7BA6E768-A39E-4320-9940-D3F0C9D16A42")!, name: "坐姿哑铃肩推", muscleGroup: "肩部", equipment: "哑铃", unitRaw: nil, canonicalID: "seated_dumbbell_shoulder_press", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "90B84A9D-9432-42DD-B9A2-235C41E08EE3")!, name: "绳索夹胸", muscleGroup: "胸部", equipment: "龙门架", unitRaw: nil, canonicalID: "standing_cable_chest_fly", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "站姿绳索夹胸", terminologyStandardNameEN: "Standing Cable Chest Fly", terminologyReviewStatusRaw: "mergeReview", terminologyConfidenceRaw: "high", terminologyMergeGroup: "merge_standing_cable_chest_fly", terminologyReviewNote: "需确认姿势、滑轮高度与重量口径一致。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 807178181.492403, updatedAt: 811815927.436075, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "8DE3EE03-A5A3-4767-954B-333D4BD17332")!, name: "站姿绳索夹胸", muscleGroup: "胸部", equipment: "龙门架", unitRaw: nil, canonicalID: "standing_cable_chest_fly", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "B97E40E5-A135-4A5F-A4B4-088EC05F8829")!, name: "MTS 下斜卧推", muscleGroup: "胸部", equipment: "MTS 器械", unitRaw: nil, canonicalID: "machine_decline_chest_press", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "Hammer Strength MTS Iso-Lateral 下斜推胸", terminologyStandardNameEN: "Hammer Strength MTS Iso-Lateral Decline Press", terminologyReviewStatusRaw: "approvalReady", terminologyConfidenceRaw: "high", terminologyMergeGroup: nil, terminologyReviewNote: "品牌和系列不可丢失。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 807178181.492189, updatedAt: 811815927.435276, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "902E0160-CB02-4D16-867E-EC9DEF995EAE")!, name: "器械下斜卧推", muscleGroup: "胸部", equipment: "器械", unitRaw: nil, canonicalID: "machine_decline_chest_press", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "16BF0855-8FD6-42AB-9218-068DEAA3AE00")!, name: "三角肌训练机", muscleGroup: "肩部", equipment: "器械", unitRaw: nil, canonicalID: "machine_shoulder_press", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "三角肌训练机（待确认）", terminologyStandardNameEN: "Deltoid Machine (Unverified)", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "可能是侧平举机、反向蝴蝶机或肩推机。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 807178181.500934, updatedAt: 811815927.437707, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "3063D520-06B1-4408-9EED-5D3297CC8A76")!, name: "器械肩推", muscleGroup: "肩部", equipment: "器械", unitRaw: nil, canonicalID: "machine_shoulder_press", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "C2EF18BD-7647-40AE-BD03-A8750E88CEC2")!, name: "臀推", muscleGroup: "腿部", equipment: "杠铃", unitRaw: nil, canonicalID: "barbell_hip_thrust", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "杠铃臀推", terminologyStandardNameEN: "Barbell Hip Thrust", terminologyReviewStatusRaw: "approvalReady", terminologyConfidenceRaw: "high", terminologyMergeGroup: nil, terminologyReviewNote: "候选名称仍需用户批准；不会自动改写历史快照。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 807178181.507587, updatedAt: 811815927.438915, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "7F2F1FDB-51E3-4EBB-B3FE-8000FE476F96")!, name: "杠铃臀推", muscleGroup: "臀部", equipment: "杠铃", unitRaw: "kilogram", canonicalID: "barbell_hip_thrust", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "DCDACE72-55BF-4E5C-A701-319FC7D057F4")!, name: "三头下压", muscleGroup: "手臂", equipment: "龙门架", unitRaw: nil, canonicalID: "cable_triceps_pushdown", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "绳索三头肌下压", terminologyStandardNameEN: "Cable Triceps Pushdown", terminologyReviewStatusRaw: "mergeReview", terminologyConfidenceRaw: "high", terminologyMergeGroup: "merge_cable_triceps_pushdown", terminologyReviewNote: "需确认把手附件与重量口径一致；确认前不共享 PR。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 807178181.51071, updatedAt: 811815927.434446, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "BD28555C-EFC5-49A6-B267-5BF091C103FC")!, name: "绳索下压", muscleGroup: "手臂", equipment: "龙门架", unitRaw: nil, canonicalID: "cable_triceps_pushdown", decisionRaw: "accepted", archived: false, builtIn: true)),
        .init(source: .init(id: UUID(uuidString: "20815E67-A76D-42D9-9BC4-5E0CC9759C01")!, name: "坐姿上斜推胸机", muscleGroup: "胸部", equipment: "器械", unitRaw: nil, canonicalID: "machine_incline_chest_press", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "坐姿上斜推胸机", terminologyStandardNameEN: "Incline Chest Press Machine", terminologyReviewStatusRaw: "mergeReview", terminologyConfidenceRaw: "high", terminologyMergeGroup: "merge_machine_incline_chest_press", terminologyReviewNote: "需确认是同一器械与负重口径；片载式和配重片式不能直接比较。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 807178181.516071, updatedAt: 811815927.434862, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "62B7E172-C76F-4502-8643-87249F7199E3")!, name: "器械上斜卧推", muscleGroup: "胸部", equipment: "器械", unitRaw: nil, canonicalID: "machine_incline_chest_press", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "08D277E0-AC9D-4B72-96FF-31B90EBA38AA")!, name: "严格深蹲", muscleGroup: "腿部", equipment: "杠铃", unitRaw: nil, canonicalID: "barbell_back_squat", decisionRaw: nil, archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "杠铃深蹲", terminologyStandardNameEN: "Barbell Squat", terminologyReviewStatusRaw: "variantReview", terminologyConfidenceRaw: "medium", terminologyMergeGroup: nil, terminologyReviewNote: "已确认与“深蹲”是同一动作；仍需补充前/后蹲及高杠/低杠变式。", terminologyCatalogVersion: "xfit-terminology-2026-09-27-v2", createdAt: 807178181.524637, updatedAt: 813415914.678969, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "F9C538A3-5740-4740-99EB-87BBB50DDA97")!, name: "深蹲", muscleGroup: "腿部", equipment: "杠铃", unitRaw: nil, canonicalID: "barbell_back_squat", decisionRaw: nil, archived: false, builtIn: true)),
        .init(source: .init(id: UUID(uuidString: "9C6BB826-7A76-4395-B60F-7AD561EF05EB")!, name: "坐姿下斜推胸机", muscleGroup: "胸部", equipment: "器械", unitRaw: nil, canonicalID: "machine_decline_chest_press", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "坐姿下斜推胸机", terminologyStandardNameEN: "Decline Chest Press Machine", terminologyReviewStatusRaw: "mergeReview", terminologyConfidenceRaw: "high", terminologyMergeGroup: "merge_machine_decline_chest_press", terminologyReviewNote: "需确认是同一器械与负重口径。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 807178181.535809, updatedAt: 811815927.435275, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "902E0160-CB02-4D16-867E-EC9DEF995EAE")!, name: "器械下斜卧推", muscleGroup: "胸部", equipment: "器械", unitRaw: nil, canonicalID: "machine_decline_chest_press", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "3648E1B5-4BFF-4D87-940C-0E0B87EDC1BC")!, name: "哑铃侧边蹲", muscleGroup: "腿部", equipment: "哑铃", unitRaw: "kilogram", canonicalID: "dumbbell_side_lunge", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 60, notes: "", referenceURL: "", terminologyStandardNameZH: "哑铃侧边蹲", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 809056044.114567, updatedAt: 811815927.440136, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "F4C94F20-989D-4249-A62B-2BCA09F1127E")!, name: "哑铃侧弓步", muscleGroup: "腿部", equipment: "哑铃", unitRaw: "kilogram", canonicalID: "dumbbell_side_lunge", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "4E62F4D9-56F5-4103-89FF-7BF150686533")!, name: "地雷杠泽奇蹲", muscleGroup: "腿部", equipment: "地雷杆", unitRaw: "kilogram", canonicalID: "landmine_zercher_squat", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "地雷杠泽奇蹲", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 809881905.990651, updatedAt: 811815927.436476, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "EB2F5316-9514-4D9B-A434-518AC9409099")!, name: "地雷杆泽奇蹲", muscleGroup: "腿部", equipment: "地雷杆", unitRaw: "kilogram", canonicalID: "landmine_zercher_squat", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "924A8CA5-75A0-4A58-9137-2F38C9E478AA")!, name: "硬拉", muscleGroup: "腿部", equipment: "杠铃", unitRaw: "kilogram", canonicalID: "barbell_conventional_deadlift", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "硬拉", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 809881905.999429, updatedAt: 811815927.4373, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "747A5A8A-E424-4BF3-9A75-6CCAC6AB5912")!, name: "传统硬拉", muscleGroup: "腿部", equipment: "杠铃", unitRaw: "kilogram", canonicalID: "barbell_conventional_deadlift", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "16E43212-DD0F-4881-B769-457688FA6BA9")!, name: "declined bench press", muscleGroup: "胸部", equipment: "待审核", unitRaw: "kilogram", canonicalID: "machine_decline_chest_press", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "declined bench press", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 809881906.014873, updatedAt: 811815927.435272, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "902E0160-CB02-4D16-867E-EC9DEF995EAE")!, name: "器械下斜卧推", muscleGroup: "胸部", equipment: "器械", unitRaw: nil, canonicalID: "machine_decline_chest_press", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "F049DC2F-0CDC-4777-8FFC-BF2316C65EAC")!, name: "side press", muscleGroup: "肩部", equipment: "器械", unitRaw: "kilogram", canonicalID: "machine_shoulder_press", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "side press", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 809881906.016015, updatedAt: 811815927.437709, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "3063D520-06B1-4408-9EED-5D3297CC8A76")!, name: "器械肩推", muscleGroup: "肩部", equipment: "器械", unitRaw: nil, canonicalID: "machine_shoulder_press", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "29B59AAE-D9FF-4304-B54A-033C17CFE408")!, name: "shoulder press", muscleGroup: "肩部", equipment: "器械", unitRaw: "kilogram", canonicalID: "machine_shoulder_press", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "shoulder press", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 809881906.015792, updatedAt: 811815927.437704, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "3063D520-06B1-4408-9EED-5D3297CC8A76")!, name: "器械肩推", muscleGroup: "肩部", equipment: "器械", unitRaw: nil, canonicalID: "machine_shoulder_press", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "8554260F-9766-4375-A3D4-993C5AA5EF83")!, name: "fly", muscleGroup: "胸部", equipment: "器械", unitRaw: "kilogram", canonicalID: "machine_pec_deck_fly", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "fly", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 809881906.015106, updatedAt: 811815927.438105, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "2FFA02FD-85F0-4938-A9C9-59A3561C241E")!, name: "坐姿飞鸟", muscleGroup: "胸部", equipment: "器械", unitRaw: nil, canonicalID: "machine_pec_deck_fly", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "92E3CD02-1BA5-485B-97B2-7B72062BAD49")!, name: "seated dip", muscleGroup: "手臂", equipment: "器械", unitRaw: "kilogram", canonicalID: "machine_triceps_press", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "坐姿器械臂屈伸", terminologyStandardNameEN: "Seated Dip", terminologyReviewStatusRaw: "approvalReady", terminologyConfidenceRaw: "high", terminologyMergeGroup: nil, terminologyReviewNote: "用户确认的坐姿器械臂屈伸；旧名称保留为别名，与绳索三头下压分开。", terminologyCatalogVersion: "xfit-terminology-2026-09-27-v2", createdAt: 809881906.015564, updatedAt: 813242520.017056, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "5EF86DF6-9F82-45D8-8592-2DD4FB9BB8A1")!, name: "坐姿器械臂屈伸", muscleGroup: "手臂", equipment: "器械", unitRaw: nil, canonicalID: "machine_triceps_press", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "4533EB5C-8ADF-4DA3-A04F-37856A49D903")!, name: "rear dealt", muscleGroup: "肩部", equipment: "器械", unitRaw: "kilogram", canonicalID: "machine_reverse_fly", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "rear dealt", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 809881906.015337, updatedAt: 811815927.438509, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "AE10AB14-3CF0-4356-924B-2C29D3F5EAD4")!, name: "器械反向飞鸟", muscleGroup: "其他", equipment: "machine", unitRaw: "kilogram", canonicalID: "machine_reverse_fly", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "0D4E4D3A-5FFE-4CB3-9935-756D9D737AC8")!, name: "地雷杆转向", muscleGroup: "核心", equipment: "地雷杆", unitRaw: "kilogram", canonicalID: "landmine_rotation", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "地雷杆转向", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 809881906.022375, updatedAt: 811815927.436897, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "8D516441-940A-4D6E-B340-13618516DA34")!, name: "地雷杆转体", muscleGroup: "核心", equipment: "地雷杆", unitRaw: "kilogram", canonicalID: "landmine_rotation", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "41AF5BAD-C418-4D76-A5D7-B3CECC9D8363")!, name: "半蹲上推", muscleGroup: "其他", equipment: "杠铃", unitRaw: "count", canonicalID: "barbell_thruster", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 90, notes: "", referenceURL: "", terminologyStandardNameZH: "半蹲上推", terminologyStandardNameEN: "", terminologyReviewStatusRaw: "unresolved", terminologyConfidenceRaw: "low", terminologyMergeGroup: nil, terminologyReviewNote: "本地候选库没有匹配项；可通过受控 AI 代理生成候选后再人工审核。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 810004492.310223, updatedAt: 811815927.439316, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "2C26FC30-2765-45A5-B9D0-38BC6C3780B8")!, name: "杠铃火箭推", muscleGroup: "肩部", equipment: "杠铃", unitRaw: nil, canonicalID: "barbell_thruster", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "4BF17F67-AF34-47C0-AD8B-4EE8AEF3A4DD")!, name: "臀推", muscleGroup: "臀部", equipment: "杠铃或器械", unitRaw: "kilogram", canonicalID: "barbell_hip_thrust", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 120, notes: "保留约 3 次余力；工作重量按当天状态选择", referenceURL: "", terminologyStandardNameZH: "杠铃臀推", terminologyStandardNameEN: "Barbell Hip Thrust", terminologyReviewStatusRaw: "approvalReady", terminologyConfidenceRaw: "high", terminologyMergeGroup: nil, terminologyReviewNote: "候选名称仍需用户批准；不会自动改写历史快照。", terminologyCatalogVersion: "xfit-terminology-2026-08-03-v1", createdAt: 810645700.318196, updatedAt: 811815927.438913, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "7F2F1FDB-51E3-4EBB-B3FE-8000FE476F96")!, name: "杠铃臀推", muscleGroup: "臀部", equipment: "杠铃", unitRaw: "kilogram", canonicalID: "barbell_hip_thrust", decisionRaw: "accepted", archived: false, builtIn: false)),
        .init(source: .init(id: UUID(uuidString: "5075F284-4392-4060-AABE-463A5AF68BDE")!, name: "臀推", muscleGroup: "臀部", equipment: "杠铃或器械", unitRaw: "kilogram", canonicalID: "barbell_hip_thrust", decisionRaw: "accepted", archived: true, builtIn: false, sourceContent: .init(defaultRestSeconds: 120, notes: "保留约 3 次余力；工作重量按当天状态选择", referenceURL: "", terminologyStandardNameZH: nil, terminologyStandardNameEN: nil, terminologyReviewStatusRaw: nil, terminologyConfidenceRaw: nil, terminologyMergeGroup: nil, terminologyReviewNote: nil, terminologyCatalogVersion: nil, createdAt: 811051897.207753, updatedAt: 811815927.438911, reviewedAt: nil)),
              primary: .init(id: UUID(uuidString: "7F2F1FDB-51E3-4EBB-B3FE-8000FE476F96")!, name: "杠铃臀推", muscleGroup: "臀部", equipment: "杠铃", unitRaw: "kilogram", canonicalID: "barbell_hip_thrust", decisionRaw: "accepted", archived: false, builtIn: false)),
    ]

    static func compatibleRetiredAlias(named name: String, muscleGroup: String, equipment: String,
                                       volumeUnit: ExerciseVolumeUnit, in exercises: [Exercise]) throws -> Exercise? {
        let index = try ExerciseIdentityIndex(exercises)
        let nameKey = ExerciseCatalogService.normalizedName(name)
        let owned = entries.filter {
            ExerciseCatalogService.normalizedName($0.source.name) == nameKey
                && index.byID[$0.source.id]?.id == $0.primary.id
        }
        guard !owned.isEmpty else { return nil }
        let exact = owned.filter {
            $0.source.muscleGroup == muscleGroup && $0.source.equipment == equipment
                && ($0.source.unitRaw ?? ExerciseVolumeUnit.kilogram.rawValue) == volumeUnit.rawValue
        }
        let primaryIDs = Set(exact.map { $0.primary.id })
        guard primaryIDs.count == 1, let id = primaryIDs.first, let primary = index.byID[id],
              !primary.isArchived, primary.equipment == equipment, primary.volumeUnit == volumeUnit else {
            throw invalid("已清理动作“\(name)”的器械或计量口径无法原样导入，请核对主动作后重新预览")
        }
        return primary
    }

    static func invalid(_ message: String) -> NSError {
        NSError(domain: "XFit.ArchivedExerciseCleanup", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "归档动作清理已停止：" + message])
    }

    struct Plan {
        let removedIDs: Set<UUID>
        let metadata: [UUID: String]
    }

    static func plan(exercises: [Exercise], templateExerciseIDs: Set<UUID>) throws -> Plan {
        let index = try ExerciseIdentityIndex(exercises)
        let current = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        var removed: Set<UUID> = []
        var families: [UUID: Set<UUID>] = [:]
        for entry in entries {
            guard let source = current[entry.source.id] else { continue }
            guard entry.source.matches(source), source.retiredExerciseIDsJSON == nil,
                  let primary = current[entry.primary.id], entry.primary.matches(primary),
                  !templateExerciseIDs.contains(source.id) else {
                throw invalid("来源、主动作或未来计划引用与确认预览不一致（\(entry.source.name)）")
            }
            removed.insert(source.id)
            families[primary.id, default: index.family(for: primary.id).subtracting([primary.id])].insert(source.id)
        }
        var metadata: [UUID: String] = [:]
        for (id, family) in families { metadata[id] = try ExerciseIdentityIndex.encoded(family) }
        return Plan(removedIDs: removed, metadata: metadata)
    }

    @MainActor @discardableResult
    static func apply(in context: ModelContext) throws -> Result {
        guard !context.hasChanges else { return .delayed }
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        _ = try ExerciseIdentityIndex(exercises)
        guard !(try context.fetch(FetchDescriptor<WorkoutSession>())).contains(where: { $0.status == .inProgress }) else { return .delayed }
        let refs = Set(try context.fetch(FetchDescriptor<TemplateExercise>()).map(\.exerciseID))
        let plan = try plan(exercises: exercises, templateExerciseIDs: refs)
        guard !plan.removedIDs.isEmpty else { return .unchanged }
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            for exercise in exercises {
                if let metadata = plan.metadata[exercise.id] { exercise.retiredExerciseIDsJSON = metadata }
                if plan.removedIDs.contains(exercise.id) { context.delete(exercise) }
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return .removed(plan.removedIDs.count)
    }

    static func importPlan(current: [Exercise], incoming: [Exercise], templateExerciseIDs: Set<UUID>) throws -> Plan {
        let established = try ExerciseIdentityIndex(current)
        var union = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        for exercise in incoming where union[exercise.id] == nil { union[exercise.id] = exercise }
        var removed: Set<UUID> = []
        var metadata: [UUID: String] = [:]
        for entry in entries {
            guard let source = incoming.first(where: { $0.id == entry.source.id }) else { continue }
            guard entry.source.matches(source), source.retiredExerciseIDsJSON == nil,
                  let target = union[entry.primary.id],
                  (entry.primary.matches(target) || established.byID[entry.source.id]?.id == target.id),
                  !templateExerciseIDs.contains(source.id), current.allSatisfy({ $0.id != source.id }) else {
                throw invalid("旧备份的归档来源、主动作或计划引用不兼容（\(entry.source.name)）")
            }
            removed.insert(source.id)
            union.removeValue(forKey: source.id)
        }
        for exercise in union.values {
            var ids = Set(try ExerciseIdentityIndex.retiredIDs(exercise.retiredExerciseIDsJSON))
            for record in incoming where record.id == exercise.id {
                ids.formUnion(try ExerciseIdentityIndex.retiredIDs(record.retiredExerciseIDsJSON))
            }
            ids.formUnion(entries.filter { removed.contains($0.source.id) && $0.primary.id == exercise.id }.map { $0.source.id })
            for id in ids {
                guard entries.contains(where: { $0.source.id == id && $0.primary.id == exercise.id }),
                      union[id] == nil else { throw invalid("备份主动作或历史身份冲突") }
            }
            if let value = try ExerciseIdentityIndex.encoded(ids) { metadata[exercise.id] = value }
        }
        var owners: Set<UUID> = []
        for json in metadata.values {
            for id in try ExerciseIdentityIndex.retiredIDs(json) {
                guard owners.insert(id).inserted else { throw invalid("备份历史身份有多个主动作") }
            }
        }
        return Plan(removedIDs: removed, metadata: metadata)
    }
}
