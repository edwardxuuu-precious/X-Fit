import Foundation

struct EquipmentDefinition: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let nameZH: String
    let nameEN: String
    let aliases: [String]
    let exerciseNamesZH: [String]
    let primaryMuscles: [String]
    let secondaryMuscles: [String]
}

enum EquipmentCatalogService {
    static let version = "2026.08.22"

    static let commonChoices = [
        "自重", "哑铃", "杠铃", "壶铃", "史密斯机", "龙门架", "固定器械", "弹力带"
    ]

    static let definitions: [EquipmentDefinition] = [
        .init(id: "smith_machine", nameZH: "史密斯机", nameEN: "Smith Machine", aliases: ["史密斯", "smith", "smith rack"], exerciseNamesZH: ["史密斯机平板卧推", "史密斯机上斜卧推", "史密斯机肩上推举", "杠铃深蹲"], primaryMuscles: ["胸部", "肩部", "腿部"], secondaryMuscles: ["手臂", "臀部", "核心"]),
        .init(id: "cable_machine", nameZH: "龙门架", nameEN: "Cable Machine", aliases: ["绳索", "拉力器", "cable", "functional trainer"], exerciseNamesZH: ["站姿绳索夹胸", "绳索下压", "绳索侧平举", "绳索面拉", "绳索卷腹"], primaryMuscles: ["胸部", "背部", "肩部", "手臂"], secondaryMuscles: ["核心"]),
        .init(id: "lat_pulldown_machine", nameZH: "高位下拉机", nameEN: "Lat Pulldown Machine", aliases: ["高位下拉", "下拉器", "lat pulldown"], exerciseNamesZH: ["高位下拉", "窄握高位下拉", "颈后高位下拉"], primaryMuscles: ["背部"], secondaryMuscles: ["手臂", "肩部"]),
        .init(id: "seated_row_machine", nameZH: "坐姿划船机", nameEN: "Seated Row Machine", aliases: ["划船机", "坐姿划船", "seated row", "row machine"], exerciseNamesZH: ["坐姿器械划船"], primaryMuscles: ["背部"], secondaryMuscles: ["手臂", "肩部"]),
        .init(id: "chest_press_machine", nameZH: "坐姿推胸机", nameEN: "Chest Press Machine", aliases: ["推胸机", "chest press", "incline press", "decline press"], exerciseNamesZH: ["坐姿推胸机", "坐姿上斜推胸机", "坐姿下斜推胸机"], primaryMuscles: ["胸部"], secondaryMuscles: ["肩部", "手臂"]),
        .init(id: "shoulder_press_machine", nameZH: "器械肩推机", nameEN: "Shoulder Press Machine", aliases: ["肩推机", "shoulder press", "overhead press machine"], exerciseNamesZH: ["器械肩上推举"], primaryMuscles: ["肩部"], secondaryMuscles: ["手臂", "胸部"]),
        .init(id: "leg_press_machine", nameZH: "腿举机", nameEN: "Leg Press Machine", aliases: ["腿推", "leg press", "plate loaded leg press"], exerciseNamesZH: ["器械腿举", "单腿器械腿举"], primaryMuscles: ["腿部", "臀部"], secondaryMuscles: ["小腿"]),
        .init(id: "hack_squat_machine", nameZH: "哈克深蹲机", nameEN: "Hack Squat Machine", aliases: ["哈克", "hack squat"], exerciseNamesZH: ["哈克深蹲"], primaryMuscles: ["腿部", "臀部"], secondaryMuscles: ["小腿", "核心"]),
        .init(id: "pendulum_squat_machine", nameZH: "钟摆深蹲机", nameEN: "Pendulum Squat Machine", aliases: ["钟摆", "pendulum squat", "pendulum press"], exerciseNamesZH: ["钟摆深蹲机", "单腿钟摆式腿推/深蹲"], primaryMuscles: ["腿部", "臀部"], secondaryMuscles: ["小腿", "核心"]),
        .init(id: "leg_extension_machine", nameZH: "腿屈伸机", nameEN: "Leg Extension Machine", aliases: ["腿伸展", "leg extension"], exerciseNamesZH: ["器械腿屈伸"], primaryMuscles: ["腿部"], secondaryMuscles: []),
        .init(id: "leg_curl_machine", nameZH: "腿弯举机", nameEN: "Leg Curl Machine", aliases: ["腿弯举", "leg curl", "hamstring curl"], exerciseNamesZH: ["器械腿弯举"], primaryMuscles: ["腿部"], secondaryMuscles: ["小腿"]),
        .init(id: "pec_deck_machine", nameZH: "蝴蝶机", nameEN: "Pec Deck Machine", aliases: ["飞鸟机", "夹胸机", "pec deck", "chest fly", "rear delt fly"], exerciseNamesZH: ["坐姿器械夹胸（蝴蝶机飞鸟）", "器械反向飞鸟"], primaryMuscles: ["胸部", "肩部"], secondaryMuscles: ["手臂"]),
        .init(id: "hip_thrust_machine", nameZH: "臀推机", nameEN: "Hip Thrust Machine", aliases: ["臀桥机", "hip thrust", "glute drive"], exerciseNamesZH: ["器械臀推"], primaryMuscles: ["臀部"], secondaryMuscles: ["腿部", "核心"]),
        .init(id: "standing_calf_raise_machine", nameZH: "站姿提踵机", nameEN: "Standing Calf Raise Machine", aliases: ["提踵机", "calf raise"], exerciseNamesZH: ["器械站姿提踵"], primaryMuscles: ["小腿"], secondaryMuscles: []),
        .init(id: "power_rack", nameZH: "力量架", nameEN: "Power Rack", aliases: ["深蹲架", "squat rack", "power rack"], exerciseNamesZH: ["杠铃深蹲", "杠铃平板卧推", "杠铃肩上推举"], primaryMuscles: ["腿部", "胸部", "肩部"], secondaryMuscles: ["臀部", "手臂", "核心"]),
        .init(id: "dumbbell", nameZH: "哑铃", nameEN: "Dumbbell", aliases: ["dumbbell", "db"], exerciseNamesZH: ["哑铃二头肌弯举", "哑铃侧平举", "坐姿哑铃肩上推举"], primaryMuscles: ["肩部", "手臂"], secondaryMuscles: ["胸部", "背部"]),
        .init(id: "barbell", nameZH: "杠铃", nameEN: "Barbell", aliases: ["barbell", "bb"], exerciseNamesZH: ["杠铃平板卧推", "杠铃深蹲", "杠铃罗马尼亚硬拉", "杠铃俯身划船"], primaryMuscles: ["胸部", "背部", "腿部"], secondaryMuscles: ["肩部", "手臂", "臀部", "核心"]),
        .init(id: "kettlebell", nameZH: "壶铃", nameEN: "Kettlebell", aliases: ["kettlebell", "kb"], exerciseNamesZH: ["壶铃摆动", "壶铃高脚杯深蹲", "壶铃推举"], primaryMuscles: ["臀部", "腿部", "肩部"], secondaryMuscles: ["核心", "背部", "手臂"])
    ]

    private static let definitionsByNormalizedKey: [String: EquipmentDefinition] = {
        var map: [String: EquipmentDefinition] = [:]
        for item in definitions {
            for candidate in [item.id, item.nameZH, item.nameEN] + item.aliases {
                let key = normalized(candidate)
                if !key.isEmpty, map[key] == nil {
                    map[key] = item
                }
            }
        }
        return map
    }()

    static func definition(for text: String) -> EquipmentDefinition? {
        let target = normalized(text)
        guard !target.isEmpty else { return nil }
        return definitionsByNormalizedKey[target]
    }

    static func searchTerms(for equipment: String) -> [String] {
        guard let item = definition(for: equipment) else { return [] }
        return [item.nameZH, item.nameEN, item.id] + item.aliases
    }

    static func englishName(for equipment: String) -> String? {
        definition(for: equipment)?.nameEN
    }

    static func normalized(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "zh_Hans_CN"))
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(whereSeparator: \Character.isWhitespace)
            .joined(separator: " ")
    }
}
