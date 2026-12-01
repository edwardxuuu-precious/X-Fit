import Foundation

enum ExerciseDisplayNamingBasis: String, Decodable {
    case ownerConfirmed
    case nameTranslation
    case knownMovementUnknownEquipment

    var explanation: String {
        switch self {
        case .nameTranslation: return "命名依据：原动作名的中文翻译；未增加器械或姿势判断。"
        case .ownerConfirmed: return "命名依据：本人已确认的动作做法；未确认细节仍保留未知。"
        case .knownMovementUnknownEquipment: return "命名依据：已确认通用动作；具体器械型号仍未知。"
        }
    }
}

struct ExerciseDisplayName: Equatable {
    let title: String
    let detail: String?
    let searchTerms: [String]
    let evidence: [String]
    let basis: ExerciseDisplayNamingBasis?

    var isReviewed: Bool { !evidence.isEmpty }
}

enum ExerciseDisplayNames {
    struct Entry: Decodable {
        let exerciseID: UUID
        let rawNames: [String]
        let displayName: String
        let detail: String
        let evidence: [String]
        let basis: ExerciseDisplayNamingBasis
    }

    private struct Document: Decodable {
        let schemaVersion: Int
        let entries: [Entry]
    }

    enum ResourceError: Error {
        case unavailable
        case invalidEntry
    }

    static let entries: Result<[Entry], Error> = Result {
        guard let url = Bundle.main.url(forResource: "personal-exercise-display-names", withExtension: "json") else {
            throw ResourceError.unavailable
        }
        let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: url))
        guard document.schemaVersion == 1 else { throw ResourceError.invalidEntry }
        var ids = Set<UUID>()
        for entry in document.entries {
            guard ids.insert(entry.exerciseID).inserted,
                  !entry.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !entry.rawNames.isEmpty,
                  entry.rawNames.allSatisfy({ !$0.isEmpty }),
                  Set(entry.rawNames).count == entry.rawNames.count,
                  !entry.evidence.isEmpty,
                  entry.evidence.allSatisfy({ !$0.isEmpty }) else { throw ResourceError.invalidEntry }
        }
        return document.entries
    }

    private static let byID: [UUID: Entry] = {
        switch entries {
        case .success(let entries): return Dictionary(entries.map { ($0.exerciseID, $0) }, uniquingKeysWith: { first, _ in first })
        case .failure(let error):
            NSLog("ExerciseDisplayNames resource unavailable: %@", String(describing: error))
            return [:]
        }
    }()

    static func resolve(id: UUID?, rawName: String) -> ExerciseDisplayName {
        guard let id, let entry = byID[id], entry.rawNames.contains(rawName) else {
            return ExerciseDisplayName(title: rawName, detail: nil, searchTerms: [rawName], evidence: [], basis: nil)
        }
        var terms = [entry.displayName]
        for name in entry.rawNames where !terms.contains(name) { terms.append(name) }
        return ExerciseDisplayName(title: entry.displayName,
            detail: entry.detail.isEmpty ? nil : entry.detail, searchTerms: terms, evidence: entry.evidence, basis: entry.basis)
    }
}

extension Exercise {
    var displayName: String { ExerciseDisplayNames.resolve(id: id, rawName: name).title }
}

extension SessionExercise {
    var displayName: String { ExerciseDisplayNames.resolve(id: exerciseID, rawName: exerciseName).title }
}

extension ScheduledWorkoutExerciseSnapshot {
    var displayName: String { ExerciseDisplayNames.resolve(id: exerciseID, rawName: exerciseName).title }
}

extension ProgramExerciseDraft {
    var displayName: String { ExerciseDisplayNames.resolve(id: catalogExerciseID, rawName: name).title }
}

extension ConfirmedDailyPlanExercise {
    var displayTitle: String { ExerciseDisplayNames.resolve(id: catalogExerciseID, rawName: catalogName).title }
}

enum ExerciseSelectionCatalog {
    private struct Member {
        let id: UUID
        let rawName: String
        let equipment: String
        let muscleGroup: String
        let unit: ExerciseVolumeUnit
        let historyAliases: [String]

        init(_ id: String, _ rawName: String, equipment: String = "哑铃",
             muscleGroup: String = "肩部", unit: ExerciseVolumeUnit = .kilogram,
             historyAliases: [String] = []) {
            self.id = UUID(uuidString: id)!
            self.rawName = rawName
            self.equipment = equipment
            self.muscleGroup = muscleGroup
            self.unit = unit
            self.historyAliases = historyAliases
        }

        func matches(_ exercise: Exercise) -> Bool {
            exercise.id == id && exercise.name == rawName && exercise.equipment == equipment
                && exercise.muscleGroup == muscleGroup && exercise.volumeUnit == unit
                && (exercise.volumeUnitRaw == nil || exercise.volumeUnitRaw == unit.rawValue)
        }
    }

    private struct ConfirmedGroup {
        let members: [Member]
        let evidence: String
        var historyVolumeTitle: String? = nil
        var additionalMembers: [Member] = []
        var representativeID: UUID { members[0].id }
    }

    private static let reviewEvidence = "docs/requirements/2026-11-19/083927_personal-catalog-volume-phone.md"

    private static let groups: [ConfirmedGroup] = [
        .init(members: [
            .init("96CEEEA6-01FF-49CF-8B5C-4DB411207B19", "哑铃侧平举"),
            .init("F4EDE59A-9061-48B9-97E1-C7F3677615F5", "Dumbbell Side Pull")
        ], evidence: "docs/requirements/2026-11-05/081618_exercise-artwork-complete.md:68", additionalMembers: [
            .init("5D749DD6-3353-4E6A-BCD8-2D071DC3BB23", "哑铃站姿侧平举")
        ]),
        .init(members: [
            .init("6E5744EC-D08F-4316-B3B9-DC4B36E179C9", "哑铃反向飞鸟"),
            .init("68C24268-080D-47D4-9AE6-6516400EC387", "Dumbbell Reverse Fly")
        ], evidence: "outputs/exercise-artwork-confirmation/20261107-103250/answer-review/merged-answers.json:1276", additionalMembers: [
            .init("96A9EB0F-2A26-4EFF-8FCD-0241B9CC37A8", "哑铃站姿反向飞鸟")
        ]),
        .init(members: [
            .init("4FD39257-55EB-4EB4-BA00-0A1244776784", "引体向上", equipment: "自重", muscleGroup: "背部", unit: .bodyweight),
            .init("C633E59A-ACD5-457E-A043-F04D44B3589F", "引体向上", equipment: "自重", muscleGroup: "背部", unit: .bodyweight)
        ], evidence: "outputs/exercise-artwork-confirmation/20261107-103250/answer-review/merged-answers.json:574,609"),
        .init(members: [
            .init("C1BB8E6C-AF6C-421A-8001-51F2CA873587", "腿弯举", equipment: "器械", muscleGroup: "腿部"),
            .init("62B46047-BCE1-45F0-B53E-73A58771C9F9", "Leg Curl", equipment: "未记录", muscleGroup: "其他"),
            .init("F4BEA1AD-7CE9-490F-B333-6928F25C417D", "Leg Curl（本次变式待确认）", equipment: "未记录", muscleGroup: "腿部")
        ], evidence: "docs/requirements/2026-11-05/081618_exercise-artwork-complete.md:57"),
        .init(members: [
            .init("08F996C2-F996-40FD-B69C-6BDD064EA720", "罗马尼亚硬拉", equipment: "杠铃", muscleGroup: "腿部"),
            .init("DE549771-E9BB-40C6-B975-C2C32D62BFBF", "RDL / 硬拉", equipment: "未记录", muscleGroup: "其他")
        ], evidence: "docs/requirements/2026-11-05/081618_exercise-artwork-complete.md:60"),
        .init(members: [
            .init("7ECFB763-BEDB-4D13-B6F5-0572098CF874", "绳索卷腹", equipment: "龙门架", muscleGroup: "核心"),
            .init("87270BEA-2C8B-5B64-B02E-C1C01759A0A9", "绳索跪姿卷腹", equipment: "龙门架", muscleGroup: "核心")
        ], evidence: "outputs/exercise-artwork-confirmation/20261107-103250/answer-review/merged-answers.json:1573"),
        .init(members: [
            .init("FB7C64D1-B80D-44DF-834D-FBCB7B5F9F30", "绳索侧平举", equipment: "龙门架", muscleGroup: "肩部"),
            .init("C896A8F9-8EDE-4351-AD7B-BF83EA8FF7B1", "Cable shoulder Side pull", equipment: "龙门架", muscleGroup: "肩部"),
            .init("2CAEEDE2-C25B-453B-9565-F89E59224B96", "Cable 中束平举", equipment: "绳索", muscleGroup: "肩部")
        ], evidence: "outputs/exercise-artwork-confirmation/20261107-103250/answer-review/merged-answers.json:901,978,1067"),
        .init(members: [
            .init("10184913-892F-4544-96AD-E400AC2FE5BE", "cable 前束平举", equipment: "绳索", muscleGroup: "肩部"),
            .init("BA327B41-55AD-49F7-BFB2-B948135635B2", "Cable shoulder Front pull", equipment: "龙门架", muscleGroup: "肩部")
        ], evidence: "outputs/exercise-artwork-confirmation/20261107-103250/answer-review/merged-answers.json:936,1013"),
        .init(members: [
            .init("2C163375-94CB-44DB-9341-668F3AE7430F", "绳索躯干旋转", equipment: "龙门架", muscleGroup: "核心"),
            .init("CC35AC20-95A0-4F3C-AFF8-2092AF0775A8", "绳索伸展转体", equipment: "龙门架", muscleGroup: "核心")
        ], evidence: "outputs/exercise-artwork-confirmation/20261107-103250/answer-review/merged-answers.json:1519,1601", additionalMembers: [
            .init("195BA3AF-2C3E-43B2-84F5-89849FDA1009", "站姿水平伐木", equipment: "龙门架", muscleGroup: "核心")
        ]),
        .init(members: [
            .init("BD5C2D02-F0F5-4D42-B109-879EE8A5A6AD", "上斜凳胸托哑铃划船", equipment: "哑铃", muscleGroup: "背部"),
            .init("2A537663-8911-4EE7-A6DB-FA65878C9DAC", "胸托划船", equipment: "器械或哑铃", muscleGroup: "背部")
        ], evidence: "outputs/exercise-artwork-confirmation/20261107-103250/answer-review/merged-answers.json:546"),
        .init(members: [
            .init("270D5AE7-50F8-41ED-8A7E-8AE62576A607", "杠铃卧推", equipment: "杠铃", muscleGroup: "胸部"),
            .init("C3416BB2-3263-4530-84A0-5B186CB34D62", "Bench press", equipment: "未记录", muscleGroup: "胸部")
        ], evidence: "outputs/exercise-artwork-confirmation/20261107-103250/answer-review/merged-answers.json:719"),
        .init(members: [
            .init("A9C027F7-35D5-42A3-A5F8-B5CBE7EECF80", "上斜卧推", equipment: "杠铃", muscleGroup: "胸部"),
            .init("87C20684-F42E-4B45-A593-EB6938A83970", "Inclined Bench Press", equipment: "未记录", muscleGroup: "胸部")
        ], evidence: "outputs/exercise-artwork-confirmation/20261107-103250/answer-review/merged-answers.json:782"),
        .init(members: [
            .init("D500EAB2-975C-490E-8D9E-748ACC80005A", "Dual Pulley Pulldown", equipment: "未记录", muscleGroup: "背部",
                historyAliases: ["双滑轮高位下拉，背阔肌"]),
            .init("634F2176-1479-4058-B436-3EFE90DFED0A", "双滑轮高位下拉", equipment: "双滑轮器械", muscleGroup: "背部",
                historyAliases: ["双滑轮高位下拉，舒适握法", "双滑轮高位下拉，选舒适握法"])
        ], evidence: "docs/requirements/2026-11-18/203903_dual-pulley-pulldown.md", historyVolumeTitle: "双滑轮高位下拉"),
        .init(members: [
            .init("ADC52101-7055-49EC-A867-7D4BEEE94492", "蝴蝶机夹胸", equipment: "器械", muscleGroup: "胸部"),
            .init("C44D568A-491F-40F7-9724-59777773CF6B", "seated fly", equipment: "未记录", muscleGroup: "胸部"),
            .init("2FFA02FD-85F0-4938-A9C9-59A3561C241E", "坐姿飞鸟", equipment: "器械", muscleGroup: "胸部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("DCD3D3DD-E3AD-4A4F-AECF-211793F25409", "提踵中段等长", equipment: "器械", muscleGroup: "小腿", unit: .second),
            .init("6F42C91A-7FC8-4A5D-916A-411B2E6DB17D", "坐姿比目鱼肌等长", equipment: "器械", muscleGroup: "小腿", unit: .second)
        ], evidence: reviewEvidence),
        .init(members: [
            .init("642D1319-0296-4AA1-90BC-E9EF608C31A4", "椭圆机间歇", equipment: "椭圆机", muscleGroup: "全身", unit: .second),
            .init("1E914ED8-C643-4EB0-8BB8-35B674B141E4", "椭圆机长间歇", equipment: "椭圆机", muscleGroup: "全身", unit: .second)
        ], evidence: reviewEvidence),
        .init(members: [
            .init("5B956969-98D7-48F3-9AB5-A92CB46F1E04", "杠铃划船", equipment: "杠铃", muscleGroup: "背部"),
            .init("C49D988B-D665-4CD8-B7A2-7F317577A59C", "Barbell Row", equipment: "杠铃", muscleGroup: "背部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("5E1CEC70-A19C-4DA8-ABF1-75C41E489943", "史密斯卧推", equipment: "史密斯机", muscleGroup: "胸部"),
            .init("8C2B39A3-8F47-413E-BC5F-93EC3CB313DA", "Smith Bench Press", equipment: "史密斯机", muscleGroup: "胸部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("E80688B3-3640-4BAB-9042-EC439BA9D690", "双滑轮低位划船", equipment: "双滑轮器械", muscleGroup: "背部"),
            .init("C79CFAC1-F36F-48B4-9414-CFD5DDBA36F5", "Dual Pulley Low Row", equipment: "未记录", muscleGroup: "背部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("BD2601D3-A32C-4D29-8C41-CB9152E2533A", "MTS器械下斜推胸", equipment: "MTS下斜推胸机", muscleGroup: "胸部"),
            .init("A91FDC88-7A54-4BD4-B88F-CDDB75B9A97D", "MTS machine declined bench press", equipment: "器械", muscleGroup: "胸部"),
            .init("902E0160-CB02-4D16-867E-EC9DEF995EAE", "器械下斜卧推", equipment: "器械", muscleGroup: "胸部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("8C4DEA25-94F9-4880-8381-CD0EB4EB5039", "坐姿推胸机", equipment: "器械", muscleGroup: "胸部"),
            .init("7560BE2B-E477-426E-86FC-CD309B2EFC2C", "MTS 卧推", equipment: "MTS 器械", muscleGroup: "胸部"),
            .init("12A303D7-282C-45CB-B892-8B4025D6C097", "器械推胸", equipment: "器械", muscleGroup: "胸部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("E82568CD-70F2-44DE-9C55-702E30434D18", "史密斯肩推", equipment: "史密斯机"),
            .init("57E855E6-E0AB-46FB-AE88-AED4ABF9144B", "Smith shoulder press", equipment: "史密斯机")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("CE84178F-7CD1-4036-B9E0-B278AE19E71B", "MTS 坐姿肩推", equipment: "MTS 器械"),
            .init("3063D520-06B1-4408-9EED-5D3297CC8A76", "器械肩推", equipment: "器械")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("FE385368-CC8C-49A5-A4A5-C65978C5B6B8", "反向蝴蝶机", equipment: "器械"),
            .init("AE10AB14-3CF0-4356-924B-2C29D3F5EAD4", "器械反向飞鸟", equipment: "machine", muscleGroup: "其他"),
            .init("60607190-12C3-4612-A8D4-24C0CA363586", "器械坐姿反向飞鸟", equipment: "器械")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("2A16796A-2220-4D7D-9D1F-187F58CCF734", "Cable Fly", equipment: "龙门架", muscleGroup: "胸部"),
            .init("8DE3EE03-A5A3-4767-954B-333D4BD17332", "站姿绳索夹胸", equipment: "龙门架", muscleGroup: "胸部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("7E0AA555-3DC7-4B85-AC39-658B8C8785FB", "Cable arm curl", equipment: "未记录", muscleGroup: "手臂"),
            .init("5C90B598-3E9D-41DB-A698-598FFD10CFC9", "绳索弯举", equipment: "龙门架", muscleGroup: "手臂")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("C7A8C101-5D38-4D2D-8BBF-3A7995E37815", "绳索直臂下压", equipment: "未记录", muscleGroup: "背部"),
            .init("2BA64B34-714E-4CFA-BD37-990E75696B4E", "直臂下压", equipment: "龙门架", muscleGroup: "背部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("45E9FB98-22C0-42EC-A9F4-FF848B786F2C", "坐姿划船", equipment: "器械", muscleGroup: "背部"),
            .init("4C85BA54-D137-4C8E-9141-A4FD10CD8779", "Pulley Low Row", equipment: "滑轮器械", muscleGroup: "背部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("E4AF4741-65C2-4B1B-8A4A-3618D0969EA6", "单臂绳索划船至髋", equipment: "龙门架", muscleGroup: "背部"),
            .init("7A1D53AE-AB5E-5575-95F2-68272D574DDB", "站姿绳索划船", equipment: "龙门架", muscleGroup: "背部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("0150D49D-47CE-41E6-8E8F-27686C97280D", "高位下拉", equipment: "器械", muscleGroup: "背部"),
            .init("43FC80BE-3D3B-409C-A041-099FDC65EA8F", "上背下拉机", equipment: "器械", muscleGroup: "背部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("D4E29910-1279-4168-9874-D320084EA21E", "腿屈伸", equipment: "器械", muscleGroup: "腿部"),
            .init("A76C1F88-D931-4116-9D48-A5CEBCB3F678", "Seated Leg Extension/Technogym", equipment: "未记录", muscleGroup: "其他"),
            .init("66D97AC7-9F30-51F7-8437-247D67C29679", "坐姿腿屈伸（10/26 器械待确认）", equipment: "未记录", muscleGroup: "腿部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("CA4EE739-7FAB-4647-8060-713E36D261A5", "前蹲", equipment: "杠铃", muscleGroup: "腿部"),
            .init("58423F6E-00B5-4C82-AA6C-664BA58C0077", "颈前深蹲", equipment: "杠铃", muscleGroup: "腿部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("1537F70D-A56F-4D1B-87BE-5A4732B58FF6", "保加利亚深蹲", equipment: "未记录", muscleGroup: "其他"),
            .init("64236F01-C07D-4F19-8909-02EA60EBF99B", "保加利亚分腿蹲", muscleGroup: "腿部"),
            .init("4F3D5BFA-76EC-45B5-9FF3-F906AD58B945", "保加利亚单腿蹲", muscleGroup: "腿部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("E0234C19-749C-4E15-BBFC-3F0696E62BA9", "双手髋铰链壶铃摆动", equipment: "壶铃", muscleGroup: "臀部"),
            .init("CE2F1127-F67E-4149-BC2A-2FB5E3DEB600", "摇壶铃", equipment: "未记录", muscleGroup: "其他")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("705F6E53-01E6-4C3E-8081-737310668DCB", "钟摆深蹲", equipment: "器械", muscleGroup: "腿部"),
            .init("94E86C02-21FC-40A7-BD87-8F5D33B8908F", "双腿钟摆深蹲", equipment: "未记录", muscleGroup: "其他")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("D79C539A-623B-4B86-BAD6-3272C0DD1C0A", "哑铃行走弓步", muscleGroup: "腿部"),
            .init("FCCA4400-F1C0-42D7-B0CC-D6870560EE56", "行走箭步蹲", muscleGroup: "腿部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("8D516441-940A-4D6E-B340-13618516DA34", "地雷杆转体", equipment: "地雷杆", muscleGroup: "核心"),
            .init("6DFF1F37-7A3D-4BC6-9E71-59E5D4A514E1", "地雷管转体", equipment: "杠铃", muscleGroup: "核心")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("8206C980-D4B9-48E3-8A1B-A0ADFBD74571", "地雷杆侧边蹲", equipment: "地雷杆", muscleGroup: "腿部"),
            .init("70FFEDF7-AF60-481F-ABC2-0992A988F2FF", "地雷杠哥萨克蹲", equipment: "地雷杠", muscleGroup: "腿部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("9ED395EF-4E55-4542-84EF-744E0278472E", "地雷杆深蹲爆推", equipment: "地雷杆", muscleGroup: "腿部"),
            .init("2C6DC18B-4666-4DED-AEC1-A9F21C4CFA68", "地雷杆三关节伸展", equipment: "地雷杆", muscleGroup: "腿部")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("2BE81C2A-CF25-427D-80AA-C1D6639B072D", "站姿抬腿侧弯", equipment: "未记录", muscleGroup: "核心"),
            .init("E2E25B0E-FF79-5645-A14B-C2786E494305", "杠铃片过头侧屈（单边）", equipment: "杠铃片", muscleGroup: "核心")
        ], evidence: reviewEvidence),
        .init(members: [
            .init("A556E14C-502A-4867-959D-72E9369126AB", "罗马椅髋伸", equipment: "罗马椅＋可选负重片", muscleGroup: "臀部"),
            .init("1EBEFA22-ED39-450D-9CDE-4BFA81E25165", "负重罗马椅背伸", equipment: "罗马椅＋负重片", muscleGroup: "下背部")
        ], evidence: reviewEvidence)
    ]

    private static let historyVolumeGroups = groups.filter { $0.historyVolumeTitle != nil }

    static func historyVolumeGroup(for id: UUID, rawName: String, unit: ExerciseVolumeUnit)
        -> (representativeID: UUID, title: String)? {
        for group in historyVolumeGroups {
            guard let title = group.historyVolumeTitle,
                  group.members.contains(where: { member in
                      member.id == id && member.unit == unit
                          && (member.rawName == rawName || member.historyAliases.contains(rawName))
                  }) else { continue }
            return (group.representativeID, title)
        }
        return nil
    }

    static func options(in catalog: [Exercise], query: String, excluding ids: Set<UUID> = []) -> [Exercise] {
        let validGroups = validatedGroups(in: catalog)
        let excluded = expandedExclusions(ids, groups: validGroups)
        let projected = project(
            ExerciseCatalogService.search(
                catalog,
                query: query,
                excludedExerciseIDs: excluded
            ),
            in: catalog,
            excluding: ids,
            validGroups: validGroups
        )
        return projected
            .map { (exercise: $0, isArchived: $0.isArchived, pinyin: ExerciseCatalogService.pinyinSortKey(for: $0.displayName), id: $0.id.uuidString) }
            .sorted { lhs, rhs in
                if lhs.isArchived != rhs.isArchived { return !lhs.isArchived }
                if lhs.pinyin != rhs.pinyin { return lhs.pinyin < rhs.pinyin }
                return lhs.id < rhs.id
            }
            .map(\.exercise)
    }

    static func project(_ candidates: [Exercise], in catalog: [Exercise], excluding ids: Set<UUID> = []) -> [Exercise] {
        project(candidates, in: catalog, excluding: ids, validGroups: validatedGroups(in: catalog))
    }

    private static func project(
        _ candidates: [Exercise],
        in catalog: [Exercise],
        excluding ids: Set<UUID>,
        validGroups: [ConfirmedGroup]
    ) -> [Exercise] {
        let excluded = expandedExclusions(ids, groups: validGroups)
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var repByMemberID: [UUID: Exercise] = [:]
        for group in validGroups {
            if let rep = byID[group.representativeID] {
                for member in group.members {
                    repByMemberID[member.id] = rep
                }
            }
        }
        var seen: Set<UUID> = []
        return candidates.compactMap { candidate in
            let exercise = repByMemberID[candidate.id] ?? candidate
            guard !excluded.contains(exercise.id), seen.insert(exercise.id).inserted else { return nil }
            return exercise
        }
    }

    static func selection(for exercise: Exercise, in catalog: [Exercise], excluding ids: Set<UUID> = []) -> Exercise? {
        project([exercise], in: catalog, excluding: ids).first
    }

    static func expandedExclusions(_ ids: Set<UUID>, in catalog: [Exercise]) -> Set<UUID> {
        expandedExclusions(ids, groups: validatedGroups(in: catalog))
    }

    static func duplicateDisplayNames(in catalog: [Exercise]) -> Set<String> {
        var counts: [String: Int] = [:]
        for exercise in catalog where !exercise.isArchived {
            counts[exercise.displayName, default: 0] += 1
        }
        return Set(counts.compactMap { $0.value > 1 ? $0.key : nil })
    }

    static func validatedGroupMemberIDs(in catalog: [Exercise]) -> Set<UUID> {
        Set(validatedGroups(in: catalog).flatMap { $0.members.map(\.id) })
    }

    static func distinction(
        for exercise: Exercise,
        in catalog: [Exercise],
        duplicateNames: Set<String>? = nil,
        groupedMemberIDs: Set<UUID>? = nil
    ) -> String? {
        let lateralRaise = exercise.id == UUID(uuidString: "5D749DD6-3353-4E6A-BCD8-2D071DC3BB23")
            && exercise.name == "哑铃站姿侧平举"
        let reverseFly = exercise.id == UUID(uuidString: "96A9EB0F-2A26-4EFF-8FCD-0241B9CC37A8")
            && exercise.name == "哑铃站姿反向飞鸟"
        let hasDuplicateName: Bool
        if let duplicateNames {
            hasDuplicateName = !exercise.isArchived && duplicateNames.contains(exercise.displayName)
        } else {
            hasDuplicateName = catalog.contains(where: {
                !$0.isArchived && $0.id != exercise.id && $0.displayName == exercise.displayName
            })
        }
        guard lateralRaise || reverseFly || hasDuplicateName else { return nil }
        let grouped = groupedMemberIDs ?? validatedGroupMemberIDs(in: catalog)
        if grouped.contains(exercise.id) { return nil }
        if lateralRaise { return "当前定义待核对，暂时独立保留。双臂同时、交替或单臂做法需对照原记录。" }
        if reverseFly { return "当前定义待核对，暂时独立保留。俯身与胸托方式需对照原记录。" }
        if exercise.volumeUnit == .count { return "按次数记录 · 原名：\(exercise.name)" }
        if exercise.volumeUnit == .second { return "按时长记录 · 原名：\(exercise.name)" }
        return "原名：\(exercise.name) · 待核对"
    }

    private static func validatedGroups(in catalog: [Exercise]) -> [ConfirmedGroup] {
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func matches(_ member: Member) -> Bool {
            byID[member.id].map { member.matches($0) } ?? false
        }
        return groups.compactMap { group in
            guard byID[group.representativeID]?.isArchived == false,
                  group.members.allSatisfy(matches) else { return nil }
            return ConfirmedGroup(members: group.members + group.additionalMembers.filter(matches),
                                  evidence: group.evidence, historyVolumeTitle: group.historyVolumeTitle)
        }
    }

    private static func expandedExclusions(_ ids: Set<UUID>, groups: [ConfirmedGroup]) -> Set<UUID> {
        var expanded = ids
        for group in groups where group.members.contains(where: { ids.contains($0.id) }) {
            expanded.formUnion(group.members.map(\.id))
        }
        return expanded
    }

    private static func representative(for exercise: Exercise, in catalog: [Exercise], groups: [ConfirmedGroup]) -> Exercise {
        guard let group = groups.first(where: { $0.members.contains(where: { $0.id == exercise.id }) }),
              let representative = catalog.first(where: { $0.id == group.representativeID }) else { return exercise }
        return representative
    }
}
