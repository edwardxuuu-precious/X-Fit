import Foundation
import SwiftData

enum ExerciseCatalogSaveKind: Equatable {
    case created
    case updated
    case reused
    case restored
}

/// Native search input keeps marked text local; only settled queries reach the
/// catalog. A monotonic timestamp makes the 300 ms policy independently testable.
struct ExerciseSearchInputState {
    private var text: String
    private var publishedQuery: String
    private var isComposing = false
    private var changedAt: TimeInterval = 0

    init(initialQuery: String) {
        text = initialQuery
        publishedQuery = initialQuery
    }

    mutating func receive(_ value: String, isComposing: Bool, at time: TimeInterval) {
        text = value
        self.isComposing = isComposing
        changedAt = time
    }

    mutating func publishIfReady(at time: TimeInterval, force: Bool = false) -> String? {
        guard !isComposing, text != publishedQuery,
              force || time - changedAt >= 0.3 else { return nil }
        publishedQuery = text
        return text
    }
}

struct ExerciseCatalogSaveResult {
    let exercise: Exercise
    let kind: ExerciseCatalogSaveKind
}

enum ExerciseCatalogError: LocalizedError, Equatable {
    case missingName
    case missingMuscleGroup
    case missingEquipment
    case invalidReferenceURL
    case notesTooLong
    case duplicateName
    case conflictingIdentity

    var errorDescription: String? {
        switch self {
        case .missingName:
            return "请输入动作名称。"
        case .missingMuscleGroup:
            return "请输入目标肌群。"
        case .missingEquipment:
            return "请输入所需器械。"
        case .invalidReferenceURL:
            return "参考链接需要是有效的 http 或 https 地址。"
        case .notesTooLong:
            return "动作注意事项最多 40 个字，请只保留最重要的一到两点。"
        case .duplicateName:
            return "动作库中已经存在同名动作。"
        case .conflictingIdentity:
            return "动作库中存在同名但肌群、器械或计量单位不同的动作，请先改名或审核动作身份。"
        }
    }
}

enum ExerciseCatalogService {
    struct NotesCatalogSupplementEntry {
        let id: UUID
        let name: String
        let muscleGroup: String
        let equipment: String
        let unit: ExerciseVolumeUnit
    }

    struct NotesCatalogSupplementResult {
        let createdIDs: [UUID]
        let conflictingNames: [String]
    }

    /// Owner-confirmed catalog-only supplement, REQ-20261021-103533.
    /// Stable identities make retries safe even after the owner renames/archives an item.
    /// No completed session, planned workout, set log or existing catalog field is changed.
    static let notesSupplementEntries: [NotesCatalogSupplementEntry] = [
        .init(id: UUID(uuidString: "335CAF55-9728-409F-8ED8-C274969E04DD")!, name: "杠铃片胸前转体", muscleGroup: "核心", equipment: "杠铃片", unit: .kilogram),
        .init(id: UUID(uuidString: "127E006F-F93E-5BD0-AD26-BE083009E305")!, name: "杠铃片过头提膝行进", muscleGroup: "核心", equipment: "杠铃片", unit: .kilogram),
        .init(id: UUID(uuidString: "22A76B09-D7F7-59E4-B23A-406B7F0ECC4D")!, name: "垫高绳索站姿侧屈", muscleGroup: "核心", equipment: "龙门架", unit: .kilogram),
        .init(id: UUID(uuidString: "5C52DA81-1416-5684-A5A0-0D45AE4E6980")!, name: "杠铃片交替曲髋绕颈（单边）", muscleGroup: "核心", equipment: "杠铃片", unit: .kilogram),
        .init(id: UUID(uuidString: "6E4B410E-45A2-5FC3-BDC8-0FD0717846A8")!, name: "杠铃片铰链曲髋转体（单边）", muscleGroup: "核心", equipment: "杠铃片", unit: .kilogram),
        .init(id: UUID(uuidString: "E2E25B0E-FF79-5645-A14B-C2786E494305")!, name: "杠铃片过头侧屈（单边）", muscleGroup: "核心", equipment: "杠铃片", unit: .kilogram),
        .init(id: UUID(uuidString: "7A1D53AE-AB5E-5575-95F2-68272D574DDB")!, name: "站姿绳索划船", muscleGroup: "背部", equipment: "龙门架", unit: .kilogram),
        .init(id: UUID(uuidString: "46EE66C4-50FA-5DD0-9020-CF6FFD9F2EDA")!, name: "站姿绳索下拉", muscleGroup: "背部", equipment: "龙门架", unit: .kilogram),
        .init(id: UUID(uuidString: "87270BEA-2C8B-5B64-B02E-C1C01759A0A9")!, name: "绳索跪姿卷腹", muscleGroup: "核心", equipment: "龙门架", unit: .kilogram),
        .init(id: UUID(uuidString: "747E76E2-2ABC-532A-A68F-9DA6448CC547")!, name: "平板支撑", muscleGroup: "核心", equipment: "自重", unit: .second),
        .init(id: UUID(uuidString: "A5C2FC39-AF50-5B53-881D-F57155843020")!, name: "侧平板支撑", muscleGroup: "核心", equipment: "自重", unit: .second),
        .init(id: UUID(uuidString: "BBEDB20F-F74D-5F69-BD79-34B1E49EB1CE")!, name: "开合跳", muscleGroup: "全身", equipment: "自重", unit: .count),
        .init(id: UUID(uuidString: "F16408B6-8C53-581D-AA5E-D461E5381A42")!, name: "跑步机坡度走", muscleGroup: "心肺", equipment: "跑步机", unit: .second),
        .init(id: UUID(uuidString: "7BF38382-DB2C-5564-BD4C-843F642AF0A8")!, name: "最伟大拉伸", muscleGroup: "全身", equipment: "自重", unit: .count)
    ]

    @discardableResult
    static func ensureNotesCatalogSupplement(in context: ModelContext) throws -> NotesCatalogSupplementResult {
        var catalog = try context.fetch(FetchDescriptor<Exercise>())
        var inserted: [Exercise] = []
        var conflicts: [String] = []
        for entry in notesSupplementEntries {
            // A renamed or manually archived identity belongs to the owner. Never reset it.
            if catalog.contains(where: { $0.id == entry.id }) { continue }
            if let existing = exactNameMatch(named: entry.name, in: catalog) {
                if !semanticallyCompatible(existing, muscleGroup: entry.muscleGroup,
                                           equipment: entry.equipment, volumeUnit: entry.unit) {
                    conflicts.append(entry.name)
                }
                continue
            }
            let item = Exercise(id: entry.id, name: entry.name, muscleGroup: entry.muscleGroup,
                                equipment: entry.equipment, defaultRestSeconds: 90,
                                isBuiltIn: false, notes: "Notes动作目录补齐；计重和次数口径以本次确认为准。",
                                volumeUnit: entry.unit)
            context.insert(item)
            inserted.append(item)
            catalog.append(item)
        }
        if !inserted.isEmpty {
            do { try context.save() }
            catch {
                // Discard only this batch's inserts; do not roll back unrelated pending edits.
                for item in inserted { context.delete(item) }
                throw error
            }
        }
        return NotesCatalogSupplementResult(createdIDs: inserted.map(\.id), conflictingNames: conflicts)
    }

    /// Lexical search hints from the source Notes. These are not equivalence approvals:
    /// they never affect exactNameMatch, canonical IDs, PRs or historical ownership.
    static let notesSearchHints: [String: [String]] = [
        "杠铃片胸前转体": ["腹部杠铃片胸前转体", "杠铃片胸前转体(单边）", "杠铃片胸前转体（单边）"],
        "站姿绳索划船": ["Standing Cable Row"],
        "平板支撑": ["Plank hold"],
        "侧平板支撑": ["Side plank hold"],
        "跑步机坡度走": ["Treadmill Incline Walk", "inclined walking"],
        "双滑轮高位下拉": ["Dual Pulley Pulldown", "Dual Pulley Lat Pull down", "Dual Pulley pull down", "Dual Pulley Lat Pull"],
        "双滑轮低位划船": ["Dual Pulley Low Row", "Dual Pulley Seated Row"],
        "史密斯卧推": ["Smith Bench Press", "Bench press smith machine", "bench press smith"],
        "杠铃卧推": ["Barbell Bench Press", "bench press", "bench"],
        "史密斯上斜卧推": ["Smith Inclined Bench Press", "Inclined bench press smith machine"],
        "上斜卧推": ["Incline Barbell Bench Press", "incline bench press"],
        "高位下拉": ["Lat Pulldown", "pulldown"],
        "MTS器械下斜推胸": ["MTS Declined Bench Press", "MTS Machine Declined Bench Press"],
        "绳索弯举": ["Cable arm curl", "Cable bicep curl"],
        "绳索下压": ["三头绳索下压", "Cable Triceps Pushdown"],
        "直臂下压": ["绳索直臂下压"],
        "杠铃划船": ["Barbell Row"],
        "站姿杠铃肩推": ["standing barbell shoulder press"],
        "哑铃侧平举": ["dumbbell side raise", "Dumbbell Side Pull", "Dumbbell Lateral Raise", "站姿侧平举", "站姿哑铃侧平举"],
        "哑铃反向飞鸟": ["dumbbell reverse fly"],
        "绳索侧平举": ["Cable Side Pull", "Cable Side Fly"],
        "绳索反向飞鸟": ["Cable Rear Pull", "Cable Rear Delt Pull", "Rear Delts Cable Pull", "Cable Reverse Fly", "Cable Reverse Pull"],
        "仰卧起坐": ["sit up"],
        "举腿": ["leg raise"],
        "引体向上": ["pullup"],
        "深蹲": ["杠铃深蹲", "Barbell Squat", "squat", "strict form squat"],
        "罗马尼亚硬拉": ["RDL"],
        "腿举": ["Leg Press"],
        "腿弯举": ["Hamstring Curl", "Leg Curl"],
        "腿屈伸": ["器械腿屈伸"],
        "坐姿比目鱼肌等长": ["坐姿负重比目鱼肌等长保持"],
        "跳绳": ["jump rope"]
    ]

    private static let pinyinCache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 1024
        return cache
    }()

    static func search(
        _ exercises: [Exercise],
        query: String,
        excludedExerciseIDs: Set<UUID> = []
    ) -> [Exercise] {
        let normalizedQuery = normalizedSearchToken(query)
        let primaryByExerciseID: [UUID: UUID]
        if excludedExerciseIDs.isEmpty {
            primaryByExerciseID = [:]
        } else {
            var map: [UUID: UUID] = [:]
            for exercise in exercises {
                if let primary = mergedPrimary(for: exercise, among: exercises) {
                    map[exercise.id] = primary.id
                }
            }
            primaryByExerciseID = map
        }

        let matched = exercises.filter { exercise in
            guard !excludedExerciseIDs.contains(exercise.id) else { return false }
            if let primaryID = primaryByExerciseID[exercise.id],
               excludedExerciseIDs.contains(primaryID) { return false }

            // Archived exercises stay out of the default list, but remain discoverable
            // by search so the picker can restore the original catalog item.
            guard !normalizedQuery.isEmpty else { return !exercise.isArchived }

            let searchableText = ([
                exercise.name,
                searchAliases(for: exercise.name).joined(separator: " "),
                exercise.terminologyStandardNameZH ?? "",
                exercise.terminologyStandardNameEN ?? "",
                exercise.terminologyCanonicalID ?? "",
                exercise.muscleGroup,
                muscleSummary(for: exercise) ?? "",
                exercise.equipment,
                exercise.notes,
                exercise.referenceURL
            ] + ExerciseDisplayNames.resolve(id: exercise.id, rawName: exercise.name).searchTerms
              + EquipmentCatalogService.searchTerms(for: exercise.equipment))
                .map(normalizedSearchToken)
                .joined(separator: " ")

            return searchableText.contains(normalizedQuery)
        }

        return matched
            .map { exercise in
                (
                    exercise: exercise,
                    isArchived: exercise.isArchived,
                    pinyin: pinyinSortKey(for: exercise.name),
                    normalizedName: normalizedSearchText(exercise.name),
                    idString: exercise.id.uuidString
                )
            }
            .sorted { lhs, rhs in
                if lhs.isArchived != rhs.isArchived { return !lhs.isArchived }
                if lhs.pinyin != rhs.pinyin { return lhs.pinyin < rhs.pinyin }
                if lhs.normalizedName != rhs.normalizedName { return lhs.normalizedName < rhs.normalizedName }
                return lhs.idString < rhs.idString
            }
            .map(\.exercise)
    }

    static func pinyinSortKey(for value: String) -> String {
        let key = value as NSString
        if let cached = pinyinCache.object(forKey: key) {
            return cached as String
        }
        let latin = value.applyingTransform(.toLatin, reverse: false) ?? value
        let withoutTones = latin.applyingTransform(.stripDiacritics, reverse: false) ?? latin
        let result = normalizedSearchToken(withoutTones)
        pinyinCache.setObject(result as NSString, forKey: key)
        return result
    }

    static func exactNameMatch(
        named name: String,
        in exercises: [Exercise],
        excludingID: UUID? = nil
    ) -> Exercise? {
        let normalizedTarget = canonicalName(name)
        guard !normalizedTarget.isEmpty else { return nil }

        let matches = exercises.filter { canonicalName($0.name) == normalizedTarget }
        let otherMatches = matches.filter { $0.id != excludingID }

        // A confirmed historical alias must never become a new catalog identity,
        // including when the user has manually archived the entire group.
        if let group = seatedDipGroup(named: name), let primary = preferredPrimary(in: otherMatches, group: group) {
            return primary
        }

        return otherMatches.first(where: { !$0.isArchived }) ?? otherMatches.first
    }

    static func save(
        exercise: Exercise?,
        name: String,
        muscleGroup: String,
        equipment: String,
        volumeUnit: ExerciseVolumeUnit = .kilogram,
        defaultRestSeconds: Int,
        notes: String,
        referenceURL: String,
        techniqueGuide: ExerciseTechniqueGuide? = nil,
        allExercises: [Exercise],
        in modelContext: ModelContext
    ) throws -> ExerciseCatalogSaveResult {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMuscleGroup = muscleGroup.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEquipment = equipment.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanName.isEmpty else { throw ExerciseCatalogError.missingName }
        guard !cleanMuscleGroup.isEmpty else { throw ExerciseCatalogError.missingMuscleGroup }
        guard !cleanEquipment.isEmpty else { throw ExerciseCatalogError.missingEquipment }
        guard cleanNotes.count <= 40 || cleanNotes == exercise?.notes else {
            throw ExerciseCatalogError.notesTooLong
        }
        guard let cleanReferenceURL = normalizedReferenceURL(from: referenceURL) else {
            throw ExerciseCatalogError.invalidReferenceURL
        }

        if let exercise {
            if let duplicate = exactNameMatch(named: cleanName, in: allExercises, excludingID: exercise.id) {
                if !semanticallyCompatible(
                    duplicate,
                    muscleGroup: cleanMuscleGroup,
                    equipment: cleanEquipment,
                    volumeUnit: volumeUnit
                ) {
                    throw ExerciseCatalogError.conflictingIdentity
                }
                throw ExerciseCatalogError.duplicateName
            }

            apply(
                name: cleanName,
                muscleGroup: cleanMuscleGroup,
                equipment: cleanEquipment,
                volumeUnit: volumeUnit,
                defaultRestSeconds: defaultRestSeconds,
                notes: cleanNotes,
                referenceURL: cleanReferenceURL,
                to: exercise
            )
            if let techniqueGuide { exercise.techniqueGuideJSON = techniqueGuide.encoded }
            try modelContext.save()
            return ExerciseCatalogSaveResult(exercise: exercise, kind: .updated)
        }

        if let matchingExercise = exactNameMatch(named: cleanName, in: allExercises) {
            guard semanticallyCompatible(
                matchingExercise,
                muscleGroup: cleanMuscleGroup,
                equipment: cleanEquipment,
                volumeUnit: volumeUnit
            ) else {
                throw ExerciseCatalogError.conflictingIdentity
            }
            if matchingExercise.isArchived {
                if let aliasGroup = seatedDipGroup(named: cleanName) {
                    // Creating an old alias is an explicit restore of the known
                    // identity, not permission to apply a new form's defaults.
                    updateConfirmedIdentity(matchingExercise, group: aliasGroup, isPrimary: true, isArchived: false)
                    try modelContext.save()
                    return ExerciseCatalogSaveResult(exercise: matchingExercise, kind: .restored)
                }
                apply(
                    name: cleanName,
                    muscleGroup: cleanMuscleGroup,
                    equipment: cleanEquipment,
                    volumeUnit: volumeUnit,
                    defaultRestSeconds: defaultRestSeconds,
                    notes: cleanNotes,
                    referenceURL: cleanReferenceURL,
                    to: matchingExercise
                )
                if let techniqueGuide { matchingExercise.techniqueGuideJSON = techniqueGuide.encoded }
                matchingExercise.isArchived = false
                matchingExercise.updatedAt = .now
                try modelContext.save()
                return ExerciseCatalogSaveResult(exercise: matchingExercise, kind: .restored)
            }

            var enriched = false
            if matchingExercise.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !cleanNotes.isEmpty {
                matchingExercise.notes = cleanNotes
                enriched = true
            }
            if matchingExercise.referenceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !cleanReferenceURL.isEmpty {
                matchingExercise.referenceURL = cleanReferenceURL
                enriched = true
            }
            if matchingExercise.techniqueGuideJSON == nil, let encoded = techniqueGuide?.encoded {
                matchingExercise.techniqueGuideJSON = encoded
                enriched = true
            }
            if enriched {
                matchingExercise.updatedAt = .now
                try modelContext.save()
            }

            return ExerciseCatalogSaveResult(exercise: matchingExercise, kind: .reused)
        }

        let newExercise = Exercise(
            name: cleanName,
            muscleGroup: cleanMuscleGroup,
            equipment: cleanEquipment,
            defaultRestSeconds: max(0, defaultRestSeconds),
            isBuiltIn: false,
            notes: cleanNotes,
            referenceURL: cleanReferenceURL,
            volumeUnit: volumeUnit
        )
        newExercise.techniqueGuideJSON = techniqueGuide?.encoded
        modelContext.insert(newExercise)
        try modelContext.save()
        return ExerciseCatalogSaveResult(exercise: newExercise, kind: .created)
    }

    @discardableResult
    static func restore(_ exercise: Exercise, in modelContext: ModelContext) throws -> Exercise {
        guard exercise.isArchived else { return exercise }
        let exercises = try modelContext.fetch(FetchDescriptor<Exercise>())
        let target = mergedPrimary(for: exercise, among: exercises) ?? exercise
        guard target.isArchived else { return target }
        target.isArchived = false
        target.updatedAt = .now
        try modelContext.save()
        return target
    }

    /// A merged historical alias is a route to the main identity, not a second
    /// exercise to restore. Ordinary manually archived exercises still restore.
    static func mergedPrimary(for exercise: Exercise, among exercises: [Exercise]) -> Exercise? {
        guard exercise.isArchived, let canonical = exercise.approvedCanonicalID,
              let group = confirmedAliasGroups.first(where: { $0.canonicalID == canonical }) else { return nil }
        let matches = exercises.filter { $0.approvedCanonicalID == canonical }
        guard let primary = preferredPrimary(in: matches, group: group), primary.id != exercise.id else { return nil }
        return primary
    }

    /// Informational anatomy is deliberately separate from muscleGroup, which
    /// remains the primary workload/recommendation bucket in existing records.
    static func muscleSummary(for exercise: Exercise) -> String? {
        guard exercise.approvedCanonicalID == "machine_triceps_press" || seatedDipGroup(named: exercise.name) != nil else {
            return nil
        }
        return "主要：肱三头肌 · 辅助：胸部（不重复计组）"
    }

    /// The user explicitly confirmed this one equivalence. Current plans and metrics
    /// are unified while completed session names remain untouched as historical snapshots.
    static func consolidateConfirmedSquatDuplicate(in modelContext: ModelContext) throws {
        let exercises = try modelContext.fetch(FetchDescriptor<Exercise>())
        let strictSquats = exercises.filter { $0.id != ArchivedExerciseCleanup.strictSquatID && normalizedName($0.name) == normalizedName("严格深蹲") }
        guard !strictSquats.isEmpty else { return }

        let standardSquat = exercises.first {
            normalizedName($0.name) == normalizedName("深蹲") && !$0.isArchived
        } ?? exercises.first { normalizedName($0.name) == normalizedName("深蹲") }

        guard let primary = standardSquat ?? strictSquats.first else { return }
        if normalizedName(primary.name) == normalizedName("严格深蹲") {
            primary.name = "深蹲"
            primary.isArchived = false
            primary.updatedAt = .now
        }

        let duplicates = strictSquats.filter { $0.id != primary.id }
        guard !duplicates.isEmpty else { return }
        let duplicateIDs = Set(duplicates.map(\.id))

        let inProgressSessionIDs: Set<UUID>
        if modelContext.container.schema.entities.contains(where: { $0.name == String(describing: WorkoutSession.self) }) {
            inProgressSessionIDs = Set(
                try modelContext.fetch(FetchDescriptor<WorkoutSession>())
                    .filter { $0.status == .inProgress }
                    .map(\.id)
            )
        } else {
            inProgressSessionIDs = []
        }

        let templateItems = try modelContext.fetch(FetchDescriptor<TemplateExercise>())
        for item in templateItems where duplicateIDs.contains(item.exerciseID) {
            let alreadyHasPrimary = templateItems.contains {
                $0.id != item.id && $0.templateID == item.templateID && $0.exerciseID == primary.id
            }
            if alreadyHasPrimary {
                modelContext.delete(item)
            } else {
                item.exerciseID = primary.id
            }
        }

        let snapshots = try modelContext.fetch(FetchDescriptor<SessionExercise>())
        var activeDuplicateIDs = Set<UUID>()
        for snapshot in snapshots where duplicateIDs.contains(snapshot.exerciseID) {
            if inProgressSessionIDs.contains(snapshot.sessionID) {
                activeDuplicateIDs.insert(snapshot.exerciseID)
                continue
            }
            snapshot.exerciseID = primary.id
        }
        let logs = try modelContext.fetch(FetchDescriptor<SetLog>())
        for log in logs where duplicateIDs.contains(log.exerciseID) {
            if inProgressSessionIDs.contains(log.sessionID) {
                activeDuplicateIDs.insert(log.exerciseID)
                continue
            }
            log.exerciseID = primary.id
        }

        for duplicate in duplicates where !duplicate.isArchived && !activeDuplicateIDs.contains(duplicate.id) {
            duplicate.isArchived = true
            duplicate.updatedAt = .now
        }
    }

    struct ConfirmedAliasGroup {
        let canonicalID: String
        let primaryName: String
        let aliases: [String]
    }

    static let confirmedAliasGroups: [ConfirmedAliasGroup] = [
        .init(canonicalID: "cable_triceps_pushdown", primaryName: "绳索下压", aliases: ["绳索下压", "三头下压"]),
        .init(canonicalID: "machine_incline_chest_press", primaryName: "器械上斜卧推", aliases: ["器械上斜卧推", "坐姿上斜推胸机"]),
        .init(
            canonicalID: "machine_decline_chest_press",
            primaryName: "器械下斜卧推",
            aliases: ["器械下斜卧推", "坐姿下斜推胸机", "declined bench press", "MTS 下斜卧推"]
        ),
        .init(canonicalID: "seated_dumbbell_shoulder_press", primaryName: "坐姿哑铃肩推", aliases: ["坐姿哑铃肩推", "坐姿推举", "坐姿肩推"]),
        .init(canonicalID: "standing_cable_chest_fly", primaryName: "站姿绳索夹胸", aliases: ["站姿绳索夹胸", "绳索夹胸"]),
        .init(canonicalID: "landmine_zercher_squat", primaryName: "地雷杆泽奇蹲", aliases: ["地雷杆泽奇蹲", "地雷杠泽奇蹲"]),
        .init(canonicalID: "landmine_rotation", primaryName: "地雷杆转体", aliases: ["地雷杆转体", "地雷杆转向"]),
        .init(canonicalID: "barbell_conventional_deadlift", primaryName: "传统硬拉", aliases: ["传统硬拉", "硬拉"]),
        .init(
            canonicalID: "machine_shoulder_press",
            primaryName: "器械肩推",
            aliases: ["器械肩推", "shoulder press", "side press", "三角肌训练机"]
        ),
        .init(canonicalID: "machine_pec_deck_fly", primaryName: "坐姿飞鸟", aliases: ["坐姿飞鸟", "fly"]),
        .init(canonicalID: "machine_reverse_fly", primaryName: "器械反向飞鸟", aliases: ["器械反向飞鸟", "Reverse Fly", "rear dealt"]),
        .init(canonicalID: "barbell_hip_thrust", primaryName: "杠铃臀推", aliases: ["杠铃臀推", "臀推", "顶髋"]),
        .init(canonicalID: "barbell_thruster", primaryName: "杠铃火箭推", aliases: ["杠铃火箭推", "火箭推", "半蹲上推"]),
        .init(canonicalID: "machine_triceps_press", primaryName: "坐姿器械臂屈伸", aliases: ["坐姿器械臂屈伸", "三头下压机", "seated dip"]),
        .init(canonicalID: "dumbbell_side_lunge", primaryName: "哑铃侧弓步", aliases: ["哑铃侧弓步", "哑铃侧边蹲"])
    ]

    private static let confirmedRenames: [(from: String, to: String)] = [
        (from: "地雷杠侧边蹲", to: "地雷杆侧边蹲"),
        (from: "壶铃饶颈侧拉", to: "壶铃绕颈侧拉")
    ]

    private static let confirmedArchiveNames: Set<String> = [
        "真机分享动作 20260823",
        "真机菜单动作 20260823",
        "真机训练中动作 20260823"
    ]

    /// Rewires future plan references only. Completed session snapshots keep their original
    /// names and exercise identifiers as immutable history.
    static func consolidateConfirmedAliases(in modelContext: ModelContext) throws {
        let activeSessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>())
            .contains { $0.status == .inProgress }
        let exercises = try modelContext.fetch(FetchDescriptor<Exercise>())
        _ = try ExerciseIdentityIndex(exercises)
        if activeSessions {
            // An unfinished workout blocks reference rewiring and new identity
            // decisions, not labels for an identity the user already confirmed.
            // Keep every archive state, plan, snapshot and actual set unchanged.
            if let group = confirmedAliasGroups.first(where: { $0.canonicalID == "machine_triceps_press" }) {
                let approved = exercises.filter { $0.approvedCanonicalID == group.canonicalID }
                if let primary = preferredPrimary(in: approved, group: group) {
                    let aliasKeys = Set(group.aliases.map(normalizedName))
                    for exercise in approved {
                        updateConfirmedIdentity(exercise, group: group,
                            isPrimary: exercise.id == primary.id && aliasKeys.contains(normalizedName(exercise.name)),
                            isArchived: exercise.isArchived)
                    }
                }
            }
            return
        }

        let templateItems = try modelContext.fetch(FetchDescriptor<TemplateExercise>())

        for group in confirmedAliasGroups {
            let aliasKeys = Set(group.aliases.map(normalizedName))
            let candidates = exercises.filter {
                $0.terminologyCanonicalID == group.canonicalID
                    || aliasKeys.contains(normalizedName($0.name))
            }
            guard let primary = preferredPrimary(in: candidates, group: group) else { continue }
            // An established identity is stronger evidence than an unreviewed
            // name collision. Leave incompatible manual records entirely alone.
            let matches = candidates.filter { candidate in
                guard primary.approvedCanonicalID == group.canonicalID,
                      candidate.approvedCanonicalID != group.canonicalID else { return true }
                return semanticallyCompatible(candidate, muscleGroup: primary.muscleGroup,
                    equipment: primary.equipment, volumeUnit: primary.volumeUnit)
            }
            let keepGroupArchived = matches.allSatisfy(\.isArchived)
            updateConfirmedIdentity(primary, group: group, isPrimary: true, isArchived: keepGroupArchived)

            let duplicateIDs = Set(matches.filter { $0.id != primary.id }.map(\.id))
            for item in templateItems where duplicateIDs.contains(item.exerciseID) {
                let alreadyHasPrimary = templateItems.contains {
                    $0.id != item.id && $0.templateID == item.templateID && $0.exerciseID == primary.id
                }
                if alreadyHasPrimary {
                    modelContext.delete(item)
                } else {
                    item.exerciseID = primary.id
                }
            }
            for duplicate in matches where duplicate.id != primary.id {
                updateConfirmedIdentity(duplicate, group: group, isPrimary: false, isArchived: true)
            }
        }

        for rename in confirmedRenames {
            let sourceKey = normalizedName(rename.from)
            for exercise in exercises where normalizedName(exercise.name) == sourceKey {
                exercise.name = rename.to
                exercise.updatedAt = .now
            }
        }

        let archiveKeys = Set(confirmedArchiveNames.map(normalizedName))
        for exercise in exercises where archiveKeys.contains(normalizedName(exercise.name)) && !exercise.isArchived {
            exercise.isArchived = true
            exercise.updatedAt = .now
        }
    }

    static let primaryPullUpID = UUID(uuidString: "4FD39257-55EB-4EB4-BA00-0A1244776784")!
    static let duplicatePullUpID = UUID(uuidString: "C633E59A-ACD5-457E-A043-F04D44B3589F")!
    static let countJumpRopeID = UUID(uuidString: "7833AE55-45B9-445C-8234-F780E5C82D3C")!
    static let secondJumpRopeID = UUID(uuidString: "0CF14BFA-29C7-4154-9BC4-74FB4AD3F1EB")!
    static let legacyCombinedCardioID = UUID(uuidString: "B14AEC6E-5425-444A-A00E-82DFE44C54EA")!
    static let indoorBikeExerciseID = UUID(uuidString: "A91B4C2E-7D6F-4E81-9A30-5C1E2B4F8D11")!
    static let indoorBikeCanonicalName = "室内单车骑行"
    static let ellipticalExerciseID = UUID(uuidString: "E42C8A9F-3B51-4D72-8E19-6A4F9C2D7B22")!
    static let assistedDipExerciseID = MachineAssistance.assistedDipExerciseID
    static let confirmedAssistedDipSessionID20261203 = UUID(uuidString: "9E828096-433E-4DDD-AC61-F4296A333B29")!
    static let confirmedAssistedDipSnapshotID20261203 = UUID(uuidString: "C8096E05-2984-4348-81E4-0617B59C11EB")!

    private static let confirmedIndoorBikeSessionRenames: [UUID: (from: String, to: String)] = [
        UUID(uuidString: "2F285FCD-8306-4EEB-A16E-ECDC337C7357")!: ("固定单车连续骑行 · 30分钟", "室内单车骑行 · 30分钟"),
        UUID(uuidString: "2FFB2917-9D3A-4234-9CE7-ED5DC1593BAB")!: ("固定单车 · 稳定有氧35分钟 · R1", "室内单车骑行 · 稳定有氧35分钟 · R1")
    ]

    private static let confirmedIndoorBikeSessionExerciseRenames: [UUID: (from: String, to: String)] = [
        UUID(uuidString: "48E8DFD6-3DE9-4A78-BB9B-5AF5F1D4F37A")!: ("轻松单车／椭圆机", "室内单车骑行"),
        UUID(uuidString: "E20089F2-B1A4-4696-A289-98F619490FE9")!: ("固定单车 · 稳定有氧35分钟", "室内单车骑行 · 稳定有氧35分钟")
    ]

    private static let confirmedIndoorBikeScheduleRenames: [UUID: (fromTitle: String, toTitle: String, fromExercise: String, toExercise: String)] = [
        UUID(uuidString: "AE8A04C4-7897-5F86-B8DE-C33F27AA0B53")!: ("单车有氧 · 30分钟", "室内单车骑行 · 30分钟", "单车有氧", "室内单车骑行"),
        UUID(uuidString: "A576E59B-C71E-4159-963B-A03381CD1EFE")!: ("固定单车连续骑行 · 30分钟", "室内单车骑行 · 30分钟", "轻松单车／椭圆机", "室内单车骑行"),
        UUID(uuidString: "772C5937-8448-503C-A762-3D2B8D3F904C")!: ("固定单车 · 稳定有氧35分钟 · R1", "室内单车骑行 · 稳定有氧35分钟 · R1", "固定单车 · 稳定有氧35分钟", "室内单车骑行 · 稳定有氧35分钟"),
        UUID(uuidString: "311D5B5E-0B26-5BEB-8A24-710AE4C0B0AF")!: ("固定单车连续骑行 · 30分钟", "室内单车骑行 · 30分钟", "固定单车连续骑行", "室内单车骑行"),
        UUID(uuidString: "84EACD86-2CC7-5D53-BE1E-CBD87AD6B931")!: ("固定单车连续骑行 · 40分钟", "室内单车骑行 · 40分钟", "固定单车连续骑行", "室内单车骑行")
    ]

    private static let confirmedIndoorBikeTemplateRenames: [UUID: (from: String, to: String)] = [
        UUID(uuidString: "0CE4AD73-7536-47E6-8BEF-7B233596932E")!: ("单车有氧 · 30分钟", "室内单车骑行 · 30分钟"),
        UUID(uuidString: "E496FD8A-5B61-41C8-AFCF-B4608EC5AFE2")!: ("固定单车连续骑行 · 30分钟", "室内单车骑行 · 30分钟"),
        UUID(uuidString: "ACED3921-1CCE-42F2-854F-707E36CB0E3F")!: ("固定单车连续骑行 · 30分钟", "室内单车骑行 · 30分钟"),
        UUID(uuidString: "E0868209-A890-4F4B-A492-5C82127ED1D0")!: ("固定单车连续骑行 · 40分钟", "室内单车骑行 · 40分钟"),
        UUID(uuidString: "FD9D94A8-1A14-4D0B-9ECD-784447652F84")!: ("固定单车 · 稳定有氧35分钟 · R1", "室内单车骑行 · 稳定有氧35分钟 · R1")
    ]

    private static let confirmedDumbbellEquipmentBackfillIDs: Set<UUID> = [
        UUID(uuidString: "D3ECDF2D-9BEF-4573-AA4C-350B906DD845")!, // 哑铃上摇
        UUID(uuidString: "D8CAD651-CDFF-409D-BE24-B6083B82F0D5")!, // 弓步提膝推举
        UUID(uuidString: "CE264CE5-4550-4CD8-BF89-9FB59B2A9FB8")!  // 转体火箭推
    ]

    /// Idempotent startup cleanup confirmed under REQ-20261201-131338 & REQ-20261201-214621:
    /// 1) Rewires duplicate pull-up templates (`C633E59A`) to primary `4FD39257` and archives `C633E59A`.
    /// 2) Unifies active jump rope to count-based `7833AE55` (muscleGroup -> "心肺") and archives second-based `0CF14BFA`
    ///    without mutating historical second-based one-off templates.
    /// 3) Splits combined `B14AEC6E` ("轻松单车／椭圆机") into standalone `室内单车骑行` and `椭圆机`, archiving `B14AEC6E`.
    /// 4) Backfills missing `"哑铃"` equipment on the three confirmed dumbbell functional exercises.
    /// 5) Renames confirmed explicit indoor-bike active exercise (`A91B4C2E`) and allowlisted historical/current records
    ///    to `室内单车骑行` via exact compare-and-swap (leaving outdoor cycling, combined bike/elliptical, and metrics untouched).
    @MainActor
    static func consolidateConfirmedCatalogAndCardioSplit(in modelContext: ModelContext) throws {
        let entityNames = Set(modelContext.container.schema.entities.map(\.name))
        if entityNames.contains(String(describing: WorkoutSession.self)) {
            let hasInProgress = try modelContext.fetch(FetchDescriptor<WorkoutSession>())
                .contains { $0.status == .inProgress }
            if hasInProgress { return }
        }

        let exercises = try modelContext.fetch(FetchDescriptor<Exercise>())
        guard !exercises.isEmpty else { return }
        let byID = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })

        // 1. 引体向上 duplicate consolidation (C633E59A -> 4FD39257)
        if let primaryPullUp = byID[primaryPullUpID], let duplicatePullUp = byID[duplicatePullUpID] {
            if entityNames.contains(String(describing: TemplateExercise.self)) {
                let templateItems = try modelContext.fetch(FetchDescriptor<TemplateExercise>())
                for item in templateItems where item.exerciseID == duplicatePullUp.id {
                    let alreadyHasPrimary = templateItems.contains {
                        $0.id != item.id && $0.templateID == item.templateID && $0.exerciseID == primaryPullUp.id
                    }
                    if alreadyHasPrimary {
                        modelContext.delete(item)
                    } else {
                        item.exerciseID = primaryPullUp.id
                    }
                }
            }
            if !duplicatePullUp.isArchived {
                duplicatePullUp.isArchived = true
                duplicatePullUp.updatedAt = .now
            }
        }

        // 2. 跳绳 unified to count (7833AE55 active as 心肺; 0CF14BFA archived, preserving historical second templates)
        if let countRope = byID[countJumpRopeID], let secondRope = byID[secondJumpRopeID] {
            if !secondRope.isArchived {
                secondRope.isArchived = true
                secondRope.updatedAt = .now
            }
            if countRope.muscleGroup == "其他" {
                countRope.muscleGroup = "心肺"
                countRope.updatedAt = .now
            }
        }

        // 3. Split legacy combined "轻松单车／椭圆机" (B14AEC6E) into standalone 室内单车骑行 & 椭圆机
        if let combinedCardio = byID[legacyCombinedCardioID] {
            let bikeNameKey = normalizedName(indoorBikeCanonicalName)
            let legacyBikeNameKey = normalizedName("单车有氧")
            if !exercises.contains(where: {
                $0.id == indoorBikeExerciseID
                    || normalizedName($0.name) == bikeNameKey
                    || normalizedName($0.name) == legacyBikeNameKey
            }) {
                modelContext.insert(Exercise(
                    id: indoorBikeExerciseID,
                    name: indoorBikeCanonicalName,
                    muscleGroup: "心肺",
                    equipment: "固定单车",
                    isBuiltIn: false,
                    volumeUnit: .second
                ))
            }
            let ellipticalNameKey = normalizedName("椭圆机")
            if !exercises.contains(where: { $0.id == ellipticalExerciseID || normalizedName($0.name) == ellipticalNameKey }) {
                modelContext.insert(Exercise(
                    id: ellipticalExerciseID,
                    name: "椭圆机",
                    muscleGroup: "心肺",
                    equipment: "椭圆机",
                    isBuiltIn: false,
                    volumeUnit: .second
                ))
            }
            if !combinedCardio.isArchived {
                combinedCardio.isArchived = true
                combinedCardio.updatedAt = .now
            }
        }

        // 4. Backfill confirmed "哑铃" equipment on three previously unrecorded exercises
        for exercise in exercises where confirmedDumbbellEquipmentBackfillIDs.contains(exercise.id) {
            let trimmed = exercise.equipment.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed == "未记录" {
                exercise.equipment = "哑铃"
                exercise.updatedAt = .now
            }
        }

        // 5. Rename confirmed indoor-bike exercise and allowlisted records to 室内单车骑行 (REQ-20261201-214621)
        if let existingBike = byID[indoorBikeExerciseID], existingBike.name == "单车有氧" {
            existingBike.name = indoorBikeCanonicalName
            existingBike.updatedAt = .now
        }
        // 6. Reconcile confirmed assisted dip (辅助下压, 927E7B38) to count + 辅助引体机 + 胸部 (REQ-20261203-210531)
        if let assistedDip = byID[assistedDipExerciseID],
           assistedDip.name == MachineAssistance.assistedDipRawName {
            var changed = false
            if assistedDip.volumeUnit == .kilogram {
                assistedDip.volumeUnit = .count
                changed = true
            }
            let trimmedEquipment = assistedDip.equipment.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedEquipment.isEmpty || trimmedEquipment == "自重" || trimmedEquipment == "未记录" {
                assistedDip.equipment = "辅助引体机"
                changed = true
            }
            let trimmedMuscle = assistedDip.muscleGroup.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedMuscle.isEmpty || trimmedMuscle == "其他" {
                assistedDip.muscleGroup = "胸部"
                changed = true
            }
            if changed {
                assistedDip.updatedAt = .now
            }
        }
        var completedSessionIDs: Set<UUID>?
        if entityNames.contains(String(describing: WorkoutSession.self)) {
            let sessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>())
            completedSessionIDs = Set(sessions.filter { $0.status == .completed }.map(\.id))
            for session in sessions {
                if let rule = confirmedIndoorBikeSessionRenames[session.id], session.templateName == rule.from {
                    session.templateName = rule.to
                }
            }
        }
        if entityNames.contains(String(describing: SessionExercise.self)) {
            let sessionExercises = try modelContext.fetch(FetchDescriptor<SessionExercise>())
            for item in sessionExercises {
                if let rule = confirmedIndoorBikeSessionExerciseRenames[item.id], item.exerciseName == rule.from {
                    item.exerciseName = rule.to
                }
                if item.id == confirmedAssistedDipSnapshotID20261203,
                   item.sessionID == confirmedAssistedDipSessionID20261203,
                   item.exerciseID == assistedDipExerciseID,
                   item.exerciseName == MachineAssistance.assistedDipRawName,
                   completedSessionIDs?.contains(item.sessionID) ?? true {
                    if item.volumeUnit == .kilogram {
                        item.volumeUnit = .count
                    }
                    let trimmedEquipment = item.equipmentSnapshot?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if trimmedEquipment.isEmpty || trimmedEquipment == "自重" || trimmedEquipment == "未记录" {
                        item.equipmentSnapshot = "辅助引体机"
                    }
                    let trimmedMuscle = item.muscleGroup.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmedMuscle.isEmpty || trimmedMuscle == "其他" {
                        item.muscleGroup = "胸部"
                    }
                }
            }
        }
        if entityNames.contains(String(describing: ScheduledWorkout.self)) {
            let schedules = try modelContext.fetch(FetchDescriptor<ScheduledWorkout>())
            for schedule in schedules {
                guard let rule = confirmedIndoorBikeScheduleRenames[schedule.id] else { continue }
                let willRenameTitle = schedule.templateName == rule.fromTitle
                var snapshot = schedule.planSnapshot
                let willRenameSnapshot = snapshot.count == 1 && snapshot[0].exerciseName == rule.fromExercise
                guard willRenameTitle || willRenameSnapshot else { continue }
                let capture = try ConfirmedTrainingPlanService.captureScheduleAdjustment(schedule, in: modelContext)
                if willRenameTitle {
                    schedule.templateName = rule.toTitle
                }
                if willRenameSnapshot {
                    snapshot[0].exerciseName = rule.toExercise
                    schedule.planSnapshot = snapshot
                }
                try ConfirmedTrainingPlanService.appendScheduleAdjustment(schedule, capture: capture, kind: "rename", in: modelContext)
                schedule.updatedAt = .now
            }
        }
        if entityNames.contains(String(describing: WorkoutTemplate.self)) {
            let templates = try modelContext.fetch(FetchDescriptor<WorkoutTemplate>())
            for template in templates {
                if let rule = confirmedIndoorBikeTemplateRenames[template.id], template.name == rule.from {
                    template.name = rule.to
                }
            }
        }
    }

    private static func preferredPrimary(in matches: [Exercise], group: ConfirmedAliasGroup) -> Exercise? {
        let approved = matches.filter { $0.approvedCanonicalID == group.canonicalID }
        let identityCandidates = approved.isEmpty ? matches : approved
        let ordered = identityCandidates.sorted {
            if $0.isArchived != $1.isArchived { return !$0.isArchived }
            return $0.id.uuidString < $1.id.uuidString
        }
        return ordered.first { normalizedName($0.name) == normalizedName(group.primaryName) }
            ?? ordered.first { group.canonicalID == "machine_triceps_press" && normalizedName($0.name) == normalizedName("三头下压机") }
            ?? ordered.first
    }

    private static func seatedDipGroup(named name: String) -> ConfirmedAliasGroup? {
        let key = normalizedName(name)
        return confirmedAliasGroups.first {
            $0.canonicalID == "machine_triceps_press" && $0.aliases.contains { normalizedName($0) == key }
        }
    }

    private static func updateConfirmedIdentity(_ exercise: Exercise, group: ConfirmedAliasGroup, isPrimary: Bool, isArchived: Bool) {
        guard !isPrimary || exercise.historyIdentityIDs.count <= 1 else { return }
        var changed = false
        if isPrimary && exercise.name != group.primaryName { exercise.name = group.primaryName; changed = true }
        if exercise.isArchived != isArchived { exercise.isArchived = isArchived; changed = true }
        if exercise.terminologyCanonicalID != group.canonicalID { exercise.terminologyCanonicalID = group.canonicalID; changed = true }
        if exercise.terminologyDecision != .accepted { exercise.terminologyDecision = .accepted; changed = true }
        if group.canonicalID == "machine_triceps_press" {
            if exercise.terminologyStandardNameZH != "坐姿器械臂屈伸" { exercise.terminologyStandardNameZH = "坐姿器械臂屈伸"; changed = true }
            if exercise.terminologyStandardNameEN != "Seated Dip" { exercise.terminologyStandardNameEN = "Seated Dip"; changed = true }
        }
        if changed { exercise.updatedAt = .now }
    }

    private static func apply(
        name: String,
        muscleGroup: String,
        equipment: String,
        volumeUnit: ExerciseVolumeUnit,
        defaultRestSeconds: Int,
        notes: String,
        referenceURL: String,
        to exercise: Exercise
    ) {
        let identityChanged = exercise.name != name
            || exercise.muscleGroup != muscleGroup
            || exercise.equipment != equipment
            || exercise.volumeUnit != volumeUnit
        if identityChanged, exercise.terminologyDecision == .accepted, exercise.terminologyCanonicalID != nil {
            exercise.terminologyCanonicalID = nil
            exercise.terminologyStandardNameZH = nil
            exercise.terminologyStandardNameEN = nil
            exercise.terminologyReviewStatusRaw = nil
            exercise.terminologyConfidenceRaw = nil
            exercise.terminologyDecision = .pending
        }
        exercise.name = name
        exercise.muscleGroup = muscleGroup
        exercise.equipment = equipment
        exercise.volumeUnit = volumeUnit
        exercise.defaultRestSeconds = max(0, defaultRestSeconds)
        exercise.notes = notes
        exercise.referenceURL = referenceURL
        exercise.updatedAt = .now
    }

    static func normalizedName(_ value: String) -> String {
        normalizedSearchText(value)
            .split(whereSeparator: \Character.isWhitespace)
            .joined(separator: " ")
    }

    private static func canonicalName(_ value: String) -> String {
        let normalized = normalizedName(value)
        if let group = seatedDipGroup(named: value) { return normalizedName(group.primaryName) }
        if normalized == normalizedName("严格深蹲") {
            return normalizedName("深蹲")
        }
        return normalized
    }

    private static func searchAliases(for name: String) -> [String] {
        let normalized = canonicalName(name)
        let confirmed = normalized == normalizedName("深蹲")
            ? ["深蹲", "严格深蹲"] : (confirmedAliasesByNormalizedName[normalized] ?? [])
        let hints = searchHintTermsByNormalizedName[normalized] ?? []
        return confirmed + hints
    }

    private static let searchHintTermsByNormalizedName: [String: [String]] = {
        var index: [String: [String]] = [:]
        for (primary, aliases) in notesSearchHints {
            let group = [primary] + aliases
            for term in group {
                let key = normalizedName(term)
                index[key, default: []].append(contentsOf: group)
            }
        }
        return index
    }()

    private static let confirmedAliasesByNormalizedName: [String: [String]] = {
        var index: [String: [String]] = [:]
        for group in confirmedAliasGroups {
            for alias in group.aliases {
                index[normalizedName(alias)] = group.aliases
            }
        }
        return index
    }()

    private static func normalizedSearchText(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: .current
            )
    }

    private static func normalizedSearchToken(_ value: String) -> String {
        normalizedSearchText(value).filter { character in
            !character.isWhitespace && character != "-" && character != "_"
        }
    }

    private static func isValidReferenceURL(_ value: String) -> Bool {
        guard !value.isEmpty else { return true }
        guard let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = components.host,
              !host.isEmpty else {
            return false
        }
        return true
    }

    private static func normalizedReferenceURL(from value: String) -> String? {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedValue.isEmpty else { return "" }
        if isValidReferenceURL(trimmedValue) {
            return trimmedValue
        }

        guard let detector = try? NSDataDetector(
            types: NSTextCheckingResult.CheckingType.link.rawValue
        ) else {
            return nil
        }
        let fullRange = NSRange(trimmedValue.startIndex..., in: trimmedValue)
        for match in detector.matches(in: trimmedValue, options: [], range: fullRange) {
            guard let range = Range(match.range, in: trimmedValue) else { continue }
            let candidate = String(trimmedValue[range])
            if isValidReferenceURL(candidate) {
                return candidate
            }
        }
        return nil
    }

    static func compatibleConfirmedAlias(named name: String, muscleGroup: String, equipment: String,
                                         volumeUnit: ExerciseVolumeUnit, in exercises: [Exercise]) -> Exercise? {
        let groups = confirmedAliasGroups.filter { group in
            group.aliases.contains { normalizedName($0) == normalizedName(name) }
        }
        let matches = exercises.filter { exercise in
            !exercise.isArchived && groups.contains { $0.canonicalID == exercise.approvedCanonicalID }
                && semanticallyCompatible(exercise, muscleGroup: muscleGroup, equipment: equipment, volumeUnit: volumeUnit)
        }
        return matches.count == 1 ? matches.first : nil
    }

    static func semanticallyCompatible(
        _ exercise: Exercise,
        muscleGroup: String,
        equipment: String,
        volumeUnit: ExerciseVolumeUnit
    ) -> Bool {
        normalizedName(exercise.muscleGroup) == normalizedName(muscleGroup)
            && normalizedName(exercise.equipment) == normalizedName(equipment)
            && exercise.volumeUnit == volumeUnit
    }
}
