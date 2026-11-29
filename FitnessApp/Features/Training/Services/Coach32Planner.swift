import Foundation

@MainActor
enum Coach32Planner {
    static let methodVersion = "METHOD-20261117-16"
    private static let compound = Set(["水平推", "垂直推", "水平拉", "垂直拉", "髋铰链", "髋伸", "膝主导"])
    private static let dropInstruction = "第4工作组后在安全且能迅速换档时立即降重继续同一动作；降重幅度和次数按器械及动作质量现场确认；无保护或状态不佳则省略，不计第五个工作组。"
    private static let prefix = "32组核验："

    private enum Focus {
        case chest, chestShoulder, back, backCore, upper, shoulder, anterior, posterior, lower

        var isLowerBody: Bool { self == .anterior || self == .posterior || self == .lower }

        init?(_ value: String) {
            switch value {
            case "胸": self = .chest
            case "胸肩", "胸+肩膀", "胸+肩": self = .chestShoulder
            case "背": self = .back
            case "背腹", "背+腹": self = .backCore
            case "胸背肩综合", "胸背肩膀综合": self = .upper
            case "肩": self = .shoulder
            case "前链": self = .anterior
            case "后链": self = .posterior
            case "腿", "腿部综合", "综合": self = .lower
            default: return nil
            }
        }
    }

    private enum LowerBodyExercise: CaseIterable {
        case sidePlank, hackSquat, romanianDeadlift, hangingLegRaise, standingCurl, hipAbduction

        var id: UUID {
            switch self {
            case .sidePlank: return UUID(uuidString: "A5C2FC39-AF50-5B53-881D-F57155843020")!
            case .hackSquat: return UUID(uuidString: "8F3E774F-DFEB-43CA-8755-E12CBC23BEFA")!
            case .romanianDeadlift: return UUID(uuidString: "08F996C2-F996-40FD-B69C-6BDD064EA720")!
            case .hangingLegRaise: return UUID(uuidString: "56A219E5-1719-428A-B4BC-FE565C0A7B52")!
            case .standingCurl: return LowerBodyPlanningPreference.standingCurlID
            case .hipAbduction: return UUID(uuidString: "6286093F-FED4-44C2-974D-F10862BADA3C")!
            }
        }

        private var definition: (name: String, equipment: String, unit: ExerciseVolumeUnit) {
            switch self {
            case .sidePlank: return ("侧平板支撑", "自重", .second)
            case .hackSquat: return ("哈克深蹲", "哈克深蹲机", .kilogram)
            case .romanianDeadlift: return ("罗马尼亚硬拉", "杠铃", .kilogram)
            case .hangingLegRaise: return ("悬垂举腿", "自重", .count)
            case .standingCurl: return ("腿弯举", "器械", .kilogram)
            case .hipAbduction: return ("半蹲髋外展", "固定器械", .kilogram)
            }
        }

        var additionalRoles: [String]? {
            switch self {
            case .sidePlank: return ["腹部", "侧腹", "抗侧屈", "单侧"]
            case .hangingLegRaise: return ["腹部", "躯干屈曲"]
            case .standingCurl: return ["屈膝", "单侧"]
            case .hipAbduction: return ["髋外展"]
            case .hackSquat, .romanianDeadlift: return nil
            }
        }

        struct Dose {
            let amounts: [ClosedRange<Int>]
            let rest: ClosedRange<Int>
            let repetitionsSide: MeasurementSide
            let note: String
        }

        var dose: Dose? {
            switch self {
            case .sidePlank:
                return Dose(amounts: Array(repeating: 20...20, count: 4), rest: 60...75, repetitionsSide: .single,
                    note: "一般热身后开场。每侧计秒，骨盆下沉时结束该侧。")
            case .hackSquat:
                return Dose(amounts: [10...10, 8...10, 8...10, 8...10], rest: 150...180, repetitionsSide: .bilateral,
                    note: "下肢专项复合：膝主导。先用空车或轻档准备，按同机口径校准正式组。")
            case .romanianDeadlift:
                return Dose(amounts: [10...12, 10...10, 8...8, 6...8], rest: 150...150, repetitionsSide: .bilateral,
                    note: "下肢专项复合：髋铰链。先用轻杠铃准备，保持髋后移和下背控制。")
            case .hangingLegRaise:
                return Dose(amounts: Array(repeating: 12...12, count: 4), rest: 60...75, repetitionsSide: .bilateral,
                    note: "主项后完成。控制抬腿和下放，出现借摆时结束该组。")
            case .standingCurl:
                return Dose(amounts: [12...12, 12...12, 10...10, 8...10], rest: 75...100, repetitionsSide: .single,
                    note: "使用已确认的站姿腿弯举器械，左右分别完成。用现场轻档校准重量。")
            case .hipAbduction: return nil
            }
        }

        func matches(name: String, equipment: String, unit: ExerciseVolumeUnit, id: UUID) -> Bool {
            self.id == id && definition.name == name && definition.equipment == equipment && definition.unit == unit
        }

        func matches(_ item: CoachWeekCatalogItem) -> Bool {
            matches(name: item.name, equipment: item.equipment, unit: item.unit, id: item.id)
        }

        static let combinedOpening: [Self] = [.sidePlank, .hackSquat, .romanianDeadlift, .hangingLegRaise]
    }

    private static func lowerBodyPlanning(in input: CoachWeekInput, day: String, focus: Focus?) -> LowerBodyPlanningPreference? {
        guard focus?.isLowerBody == true else { return nil }
        return input.preferences.first(where: { $0.localDay == day })?.snapshot?.lowerBodyPlanning
    }

    static func roleEvidence(name: String, equipment: String, canonicalID: String?, exerciseID: UUID,
                             unit: ExerciseVolumeUnit, lowerBodyPlanning: LowerBodyPlanningPreference? = nil) -> (roles: [String], source: String) {
        let pair = name + "|" + equipment
        if exerciseID == UUID(uuidString: "C7A8C101-5D38-4D2D-8BBF-3A7995E37815") {
            guard unit == .kilogram, ["绳索直臂下压|龙门架", "站姿俯身绳索直臂下拉|龙门架", "绳索直臂下压|未记录", "站姿俯身绳索直臂下拉|未记录"].contains(pair),
                  canonicalID == nil || canonicalID == "cable_straight_arm_pulldown" else {
                return ([], "未知：本人俯身肩伸身份与来源冲突")
            }
            return (["肩伸"], "本人2026-11-16精确UUID、器械和肩伸做法；METHOD-20261117-16")
        }
        if exerciseID == UUID(uuidString: "BD28555C-EFC5-49A6-B267-5BF091C103FC") {
            guard unit == .kilogram, ["绳索下压|龙门架", "绳索三头下压|龙门架"].contains(pair),
                  canonicalID == nil || canonicalID == "cable_triceps_pushdown" else {
                return ([], "未知：直接肘伸身份与来源冲突")
            }
            return (["肘伸"], "精确UUID与器械的直接肘伸任务；METHOD-20261117-16")
        }
        if exerciseID == UUID(uuidString: "48E3C897-727D-4ACC-BE9E-FFE8F96FD5AC"),
           name == "侧屈山羊挺身", ["罗马椅/山羊挺身椅", "罗马椅", "山羊挺身椅"].contains(equipment),
           unit == .kilogram, canonicalID == nil || canonicalID == "roman_chair_side_bend" {
            return (["腹部", "侧腹", "单侧"], "本人2026-11-16精确侧腹身份；METHOD-20261117-16")
        }
        let original = CoachWeekService.roleEvidence(name: name, equipment: equipment, canonicalID: canonicalID,
            exerciseID: exerciseID, ruleMethod: CoachWeekService.targetCompoundMethodVersion)
        if original.roles.isEmpty, lowerBodyPlanning != nil,
           let item = LowerBodyExercise.allCases.first(where: { $0.matches(name: name, equipment: equipment, unit: unit, id: exerciseID) }),
           let roles = item.additionalRoles {
            return (roles, "本人确认的动作身份和器械 · " + LowerBodyPlanningPreference.ruleCode)
        }
        return original
    }

    private static func trusted(_ item: CoachWeekCatalogItem, lowerBodyPlanning: LowerBodyPlanningPreference? = nil) -> Bool {
        let evidence = roleEvidence(name: item.name, equipment: item.equipment,
            canonicalID: item.approvedCanonicalID, exerciseID: item.id, unit: item.unit, lowerBodyPlanning: lowerBodyPlanning)
        if lowerBodyPlanning != nil,
           let expectedRoles = LowerBodyExercise.allCases.first(where: { $0.matches(item) })?.additionalRoles,
           evidence.roles != expectedRoles { return false }
        let coreDose = lowerBodyPlanning != nil &&
            (LowerBodyExercise.sidePlank.matches(item) || LowerBodyExercise.hangingLegRaise.matches(item))
        return !item.archived && !["", "未知", "未记录", "其他"].contains(item.equipment)
            && !evidence.roles.isEmpty && evidence.roles == item.roles
            && (item.unit == .kilogram || (item.unit == .bodyweight && item.equipment == "自重") || coreDose)
            && !CoachWeekService.requiresAnkleAttachment(name: item.name, equipment: item.equipment)
    }

    private static func available(_ item: CoachWeekCatalogItem, lowerBodyPlanning: LowerBodyPlanningPreference?) -> Bool {
        guard lowerBodyPlanning != nil else { return true }
        let legCurl = item.name.contains("腿弯举") || item.name.localizedCaseInsensitiveContains("leg curl")
            || item.approvedCanonicalID?.contains("leg_curl") == true
        return !legCurl || LowerBodyExercise.standingCurl.matches(item)
    }

    private static func chest(_ item: CoachWeekCatalogItem) -> Bool {
        item.muscle.contains("胸") && item.roles.contains { ["水平推", "胸内收"].contains($0) }
    }
    private static func back(_ item: CoachWeekCatalogItem) -> Bool {
        item.muscle.contains("背") && item.roles.contains { ["水平拉", "垂直拉", "肩伸"].contains($0) }
    }
    private static func shoulder(_ item: CoachWeekCatalogItem) -> Bool { item.muscle.contains("肩") && !heads(item).isEmpty }
    private static func heads(_ item: CoachWeekCatalogItem) -> Set<String> {
        Set(item.roles.compactMap { ["垂直推": "前", "肩外展": "中", "肩水平外展": "后"][$0] })
    }
    private static func lower(_ item: CoachWeekCatalogItem, focus: Focus) -> Bool {
        guard !item.roles.contains("技术"), !item.roles.contains("踝跖屈"),
              item.muscle.contains("腿") || item.muscle.contains("臀") else { return false }
        switch focus {
        case .anterior: return item.roles.contains { ["膝主导", "伸膝", "单腿", "侧向单腿"].contains($0) }
        case .posterior: return item.roles.contains { ["髋铰链", "髋伸", "屈膝", "后侧控制", "髋伸控制"].contains($0) }
        default: return !item.roles.contains("腹部")
        }
    }
    private static func main(_ item: CoachWeekCatalogItem, group: String) -> Bool {
        let pair = item.name + "|" + item.equipment
        let canonical = item.approvedCanonicalID ?? ""
        switch group {
        case "胸":
            return ["史密斯卧推|史密斯机", "Smith Bench Press|史密斯机", "杠铃卧推|杠铃", "上斜哑铃卧推|哑铃", "MTS 下斜卧推|器械", "MTS 卧推|MTS 器械", "上斜卧推|杠铃", "史密斯上斜卧推|史密斯机", "器械上斜卧推|器械", "器械下斜卧推|器械"].contains(pair)
                || ["smith_machine_bench_press", "smith_machine_incline_bench_press", "barbell_bench_press", "dumbbell_bench_press", "incline_dumbbell_bench_press"].contains(canonical)
        case "背":
            return ["高位下拉|器械", "坐姿划船|器械", "杠铃划船|杠铃", "MTS 划船|MTS 器械", "胸托T-Bar划船|胸托T-Bar划船机", "胸托划船|器械或哑铃", "胸托划船|器械", "双滑轮高位下拉|双滑轮器械", "双滑轮低位划船|双滑轮器械", "中立握高位下拉|器械", "双滑轮高位下拉|器械", "上斜凳胸托哑铃划船|哑铃", "单臂哑铃划船|哑铃"].contains(pair)
                || ["machine_seated_row", "barbell_row", "lat_pulldown", "close_grip_lat_pulldown"].contains(canonical)
        default:
            return ["深蹲|杠铃", "罗马尼亚硬拉|杠铃", "哈克深蹲|哈克深蹲机", "传统硬拉|杠铃", "钟摆深蹲|器械", "颈前深蹲|杠铃"].contains(pair)
                || ["landmine_zercher_squat", "barbell_conventional_deadlift", "barbell_romanian_deadlift", "barbell_squat"].contains(canonical)
        }
    }
    private static func related(_ item: CoachWeekCatalogItem, focus: Focus) -> Bool {
        if item.roles.contains("腹部") { return true }
        if item.roles.contains("技术") { return [.posterior, .lower].contains(focus) }
        switch focus {
        case .chest, .chestShoulder: return chest(item) || shoulder(item) || item.roles.contains("肘伸")
        case .back, .backCore: return back(item) || item.roles.contains { ["肘屈", "肩水平外展"].contains($0) }
        case .upper: return chest(item) || back(item) || shoulder(item) || item.roles.contains { ["肘屈", "肘伸"].contains($0) }
        case .shoulder: return shoulder(item) || item.roles.contains { ["肘屈", "肘伸"].contains($0) }
        case .anterior, .posterior, .lower:
            return lower(item, focus: focus) || item.roles.contains("踝跖屈")
        }
    }
    private static func special(_ item: CoachWeekCatalogItem) -> Bool {
        item.unit != .kilogram || item.roles.contains("技术")
            || ["深蹲", "硬拉", "squat", "deadlift", "高翻", "power clean"].contains { item.name.localizedCaseInsensitiveContains($0) }
    }
    private static func major(_ item: CoachWeekCatalogItem) -> Bool {
        !compound.isDisjoint(with: item.roles) || item.roles.contains { ["单腿", "侧向单腿"].contains($0) }
    }
    private static func dropEligible(_ item: CoachWeekCatalogItem) -> Bool {
        !special(item) && item.unit == .kilogram && !compound.isDisjoint(with: item.roles)
            && ["器械", "MTS", "龙门架", "史密斯", "machine", "cable"].contains { item.equipment.localizedCaseInsensitiveContains($0) }
    }
    private static func sameIdentity(_ a: CoachWeekCatalogItem, _ b: CoachWeekCatalogItem) -> Bool {
        a.id == b.id || a.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == b.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            || (a.approvedCanonicalID != nil && a.approvedCanonicalID == b.approvedCanonicalID)
    }

    private static func budgetSeconds(_ input: CoachWeekInput, day: String) -> Int {
        guard let snapshot = input.preferences.first(where: { $0.localDay == day })?.snapshot, snapshot.isValid else { return 0 }
        return min(90,snapshot.sessionMinutesUpper) * 60
    }

    static func generate(_ request: Coach32Request) -> Coach32Assessment {
        let goal = request.goal
        var day = CoachWeekDay(localDay: goal.localDay, kind: .strength, title: goal.focus + "力量", focus: goal.focus,
            movements: [], cardio: nil, estimatedSeconds: nil,
            rationale: [goal.reason, "正常8动作32组；重量未知留空，热身另计。完整执行顺序、局部休息和准备缓冲按本版复核。"], blockers: [], existing: [])
        guard let focus = Focus(goal.focus) else { return assess(request, proposal: day) }
        let lowerBodyPlanning = lowerBodyPlanning(in: request.input, day: goal.localDay, focus: focus)
        let pool = request.input.catalog.filter {
            trusted($0, lowerBodyPlanning: lowerBodyPlanning) && available($0, lowerBodyPlanning: lowerBodyPlanning)
        }
        var selected: [CoachWeekCatalogItem] = []
        let priorCoreIDs = Set(request.surroundingDays.flatMap(\.movements).filter { $0.roles.contains("腹部") }.map(\.id))
        let usedCoreCanonicalIDs = Set(request.input.catalog.filter { priorCoreIDs.contains($0.id) }.compactMap(\.approvedCanonicalID))
        var usedCoreNames = Set(request.surroundingDays.flatMap(\.movements).filter { $0.roles.contains("腹部") }.map { $0.exercise.catalogName })
        usedCoreNames.formUnion(request.input.existing.filter { $0.source == "日程" && $0.status == "planned" }.flatMap { $0.frozenExercises ?? [] }.filter { $0.roles.contains("腹部") }.map(\.name))
        usedCoreNames.formUnion(request.input.history.filter { $0.localDay >= request.input.startDay && $0.classificationKnown == true && $0.actual.contains { $0.completed && !$0.warmup } }.filter { row in
            roleEvidence(name: row.name, equipment: row.equipment ?? "", canonicalID: nil, exerciseID: row.exerciseID, unit: row.unit).roles.contains("腹部")
        }.map(\.name))
        func take(_ count: Int, _ predicate: (CoachWeekCatalogItem) -> Bool, rank: (CoachWeekCatalogItem) -> Int = { _ in 0 }) {
            let ordered = pool.filter(predicate).sorted { lhs, rhs in
                if rank(lhs) != rank(rhs) { return rank(lhs) > rank(rhs) }
                let lh = request.input.history.contains { lhs.historyIdentityIDs.contains($0.exerciseID) && $0.actual.contains { $0.completed && !$0.warmup } }
                let rh = request.input.history.contains { rhs.historyIdentityIDs.contains($0.exerciseID) && $0.actual.contains { $0.completed && !$0.warmup } }
                let lu = lhs.roles.contains { ["单侧", "单腿", "侧向单腿"].contains($0) }
                let ru = rhs.roles.contains { ["单侧", "单腿", "侧向单腿"].contains($0) }
                if lu != ru { return !lu }
                if lh != rh { return lh }
                let compare = lhs.name.localizedStandardCompare(rhs.name)
                return compare == .orderedSame ? lhs.id.uuidString < rhs.id.uuidString : compare == .orderedAscending
            }
            var added = 0
            for item in ordered where added < count {
                guard !selected.contains(where: { sameIdentity($0, item) }),
                      !(item.roles.contains("胸内收") && selected.contains { $0.roles.contains("胸内收") }) else { continue }
                selected.append(item); added += 1
            }
        }
        func takeCore(_ count: Int) {
            take(count, { $0.roles.contains("腹部") }, rank: {
                (usedCoreNames.contains($0.name) || $0.approvedCanonicalID.map(usedCoreCanonicalIDs.contains) == true ? 0 : 10) + ($0.unit == .kilogram ? 2 : 0) + ($0.roles.contains("侧腹") ? 1 : 0)
            })
        }
        switch focus {
        case .upper:
            take(1, { chest($0) && main($0, group: "胸") })
            take(1, { back($0) && main($0, group: "背") })
            for head in ["前", "中", "后"] { take(1, { shoulder($0) && heads($0).contains(head) }) }
            take(1, { $0.roles.contains("肘屈") }); take(1, { $0.roles.contains("肘伸") }); takeCore(1)
        case .chest, .chestShoulder:
            take(4, chest, rank: { main($0, group: "胸") ? 2 : 0 })
            take(1, { $0.roles.contains("肘伸") })
            if focus == .chestShoulder { take(1, shoulder) }
            takeCore(2)
        case .back, .backCore:
            take(4, back, rank: { main($0, group: "背") ? 2 : 0 })
            take(1, { $0.roles.contains("肘屈") }); takeCore(2)
        case .shoulder:
            for head in ["前", "中", "后"] { take(1, { shoulder($0) && heads($0).contains(head) }) }
            take(1, shoulder); take(1, { $0.roles.contains("肘屈") }); take(1, { $0.roles.contains("肘伸") }); takeCore(2)
        case .anterior, .posterior, .lower:
            if lowerBodyPlanning != nil, focus == .lower {
                for task in LowerBodyExercise.combinedOpening + [.standingCurl] {
                    take(1, task.matches)
                }
                take(max(0, 4 - selected.filter { lower($0, focus: focus) }.count), { lower($0, focus: focus) },
                    rank: { LowerBodyExercise.hipAbduction.matches($0) ? 2 : (special($0) ? 0 : 1) })
                day.rationale.append("一般热身后从侧平板开始。哈克深蹲承担膝主导，罗马尼亚硬拉承担髋铰链。悬垂举腿放在两项主练后。")
            } else {
                take(1, { lower($0, focus: focus) && main($0, group: "腿") })
                if focus == .lower {
                    take(1, { lower($0, focus: .anterior) }); take(1, { lower($0, focus: .posterior) })
                }
                if lowerBodyPlanning != nil, focus == .posterior {
                    take(1, LowerBodyExercise.standingCurl.matches)
                }
                take(max(0, 4 - selected.count), { lower($0, focus: focus) }, rank: { special($0) ? 0 : 1 })
                takeCore(2)
            }
        }
        if focus != .upper {
            take(max(0, 8 - selected.count), { related($0, focus: focus) && !$0.roles.contains("技术") }, rank: { $0.roles.contains("腹部") ? 0 : 1 })
        }
        if lowerBodyPlanning != nil,
           let index = selected.firstIndex(where: LowerBodyExercise.sidePlank.matches), index != 0 {
            let sidePlank = selected.remove(at: index)
            selected.insert(sidePlank, at: 0)
        }
        day.movements = selected.map { makeMovement($0, request: request) }
        if let index = selected.firstIndex(where: dropEligible), let fourth = day.movements[index].exercise.plannedSets.last {
            day.movements[index].plannedDrop = CoachWeekDropSegment(fourthSetID: fourth.id, instruction: dropInstruction, estimatedSeconds: 90)
            day.movements[index].exercise.notes += " " + dropInstruction
            day.movements[index].exercise.plannedSets[3].prescription?.effortCue = dropInstruction
        }
        day.coach32 = Coach32CourseContract(localDay: day.localDay, disposition: .normal,
            execution: recommendedExecution(day, input: request.input))
        var result = assess(request, proposal: day)
        let maximum = budgetSeconds(request.input,day: day.localDay)
        if (result.day.estimatedSeconds ?? 0) > maximum {
            for _ in 0..<3 {
                var best = result.day
                for index in best.movements.indices {
                    for item in pool where !best.movements.contains(where: { $0.id == item.id }) {
                        var candidate = result.day
                        candidate.movements[index] = makeMovement(item,request: request)
                        guard contentIssues(candidate.movements, focus: focus, input: request.input,
                            localDay: goal.localDay, normal: true).isEmpty else { continue }
                        let execution = recommendedExecution(candidate,input: request.input)
                        candidate.coach32?.execution = execution
                        let checked = assess(request,proposal: candidate).day
                        if (checked.estimatedSeconds ?? Int.max) < (best.estimatedSeconds ?? Int.max) { best = checked }
                    }
                }
                if best.movements == result.day.movements { break }
                result = assess(request,proposal: best)
                if (best.estimatedSeconds ?? Int.max) <= maximum { break }
            }
        }
        return result
    }

    private static func makeMovement(_ item: CoachWeekCatalogItem, request: Coach32Request) -> CoachWeekMovement {
        let policy = lowerBodyPlanning(in: request.input, day: request.goal.localDay, focus: Focus(request.goal.focus))
        let dose = policy.flatMap { _ in LowerBodyExercise.allCases.first(where: { $0.matches(item) })?.dose }
        let isSpecial = special(item) || dose != nil, isMajor = major(item), technical = item.roles.contains("技术")
        let usesPROnlyRIR = request.input.usesPROnlyRIR
        let history = request.input.history.filter { item.historyIdentityIDs.contains($0.exerciseID) && $0.localDay < request.goal.localDay && $0.equipment == item.equipment && $0.unit == item.unit }.sorted { $0.localDay > $1.localDay }
        let specialHistory = history.first { $0.classificationKnown == true && $0.feelingRaw != WorkoutFeeling.painful.rawValue && $0.actual.filter { $0.completed && !$0.warmup && (1...8).contains($0.reps) }.count >= 4 }
        let technicalPrescription = CoachWeekService.fullBodyPrescription(id: item.id, name: item.name, equipment: item.equipment, unit: item.unit, canonicalID: item.approvedCanonicalID)
        let reps = technicalPrescription.map { Array(repeating: $0.reps, count: 4) }
            ?? (isSpecial ? specialHistory.map { Array($0.actual.filter { $0.completed && !$0.warmup && (1...8).contains($0.reps) }.prefix(4)).map(\.reps) } ?? [6,6,6,6] : [14,12,10,8])
        let amounts = dose?.amounts ?? reps.map { $0...$0 }
        let defaultRest = technical ? 120 : (isMajor ? 90 : 50)
        let rest = dose?.rest ?? defaultRest...defaultRest
        let label = technical ? "技术/速度" : (isMajor ? "重主项" : "轻负荷正式任务")
        var sets = amounts.enumerated().map { index, target in
            WorkoutSetPlan(weight: 0, reps: target.lowerBound, weightSide: .unknown,
                repsSide: dose?.repetitionsSide ?? .unknown, actualDefaultPolicy: .blank,
                prescription: WorkoutSetPrescription(label: label, repsLower: target.lowerBound, repsUpper: target.upperBound,
                    rirLower: technical || usesPROnlyRIR ? nil : (index == 0 ? 2 : 1),
                    rirUpper: technical || usesPROnlyRIR ? nil : (index == 0 ? 3 : 2),
                    restLowerSeconds: rest.lowerBound, restUpperSeconds: rest.upperBound,
                    effortCue: technicalPrescription?.cue ?? "热身校准；疼痛、功能受限、动作失稳或恢复不足时停止受影响动作。"))
        }
        var evidence: [String] = []
        var guidance = item.unit == .bodyweight || (dose != nil && item.equipment == "自重")
            ? "自重；按动作质量校准。" : "未有可比公斤与独立侧别证据；重量留空待热身、实机和记重口径核对，不自动换算或加重。"
        if !technical, item.unit == .kilogram,
           let candidate = comparable(item, request: request), candidate.sets.count == 4 {
            for index in sets.indices {
                let actual = candidate.sets[index]
                if let dose, dose.repetitionsSide != actual.repsSide { continue }
                sets[index].weightSide = actual.weightSide
                sets[index].repsSide = actual.repsSide
                let lastRIR = index == 3 ? candidate.lastRIR : nil
                if actual.reps >= sets[index].reps, let weight = actual.weight,
                   effortAllowsSameLoad(actual, supplementaryRIR: lastRIR, usesPROnlyRIR: usesPROnlyRIR) {
                    sets[index].weight = weight
                    let performed = "\(candidate.day)第\(index + 1)工作组\(weight)kg×\(actual.reps)"
                    if usesPROnlyRIR {
                        evidence.append(performed + "；沿用该组实绩作起点，热身校准。")
                    } else if let effort = actual.rir ?? lastRIR {
                        evidence.append(performed + "，RIR\(effort)；仅校准对应组，不由末组覆盖全课。")
                    }
                }
            }
            guidance = candidate.convention + (usesPROnlyRIR
                ? "；逐组比对同动作、器械和计量；仅沿用完成次数达标的对应组重量。"
                : "；同动作、器械、公斤和侧别逐组核对；未知或余力不足的组仍留空。")
        }
        let exercise = ConfirmedDailyPlanExercise(catalogExerciseID: item.id, catalogName: item.name, equipment: item.equipment,
            volumeUnit: item.unit, displayName: item.name, loadGuidance: guidance,
            notes: dose?.note ?? (isSpecial ? "特殊动作逐组核对，热身另计；技术失稳即停止，不以次数或容量要求强行完成。" : "四工作组14/12/10/8；热身另计，重量由各组可比证据或现场核实。"),
            plannedSets: sets, planPattern: isSpecial ? .fixed : .pyramidUp)
        return CoachWeekMovement(exercise: exercise, roles: item.roles, roleSource: item.roleSource,
            reason: "按\(request.goal.focus)与精确角色选择；不得把间接协同当直接手臂或主肌动作。", evidence: evidence,
            unknowns: ["当前器械可用性与恢复须本人核实；候选估时不等于实测。"],
            unilateral: item.roles.contains { ["单侧", "单腿", "侧向单腿"].contains($0) }, loadRole: label,
            specialPrescriptionReviewed: isSpecial ? (dose != nil || technicalPrescription != nil || specialHistory != nil) : nil)
    }

    static func replacement(_ original: CoachWeekMovement, with item: CoachWeekCatalogItem, request: Coach32Request) -> CoachWeekMovement {
        makeMovement(item, request: request)
    }

    private static func effortAllowsSameLoad(_ actual: CoachActualSet, supplementaryRIR: Int?, usesPROnlyRIR: Bool) -> Bool {
        if usesPROnlyRIR { return actual.prTestRIR.map { $0 >= 2 } ?? true }
        return (actual.rir ?? supplementaryRIR ?? -1) >= 2
    }

    private struct Comparable {
        var sets: [CoachActualSet]
        var lastRIR: Int?
        var day: String
        var convention: String
    }
    private static func comparable(_ item: CoachWeekCatalogItem, request: Coach32Request) -> Comparable? {
        if request.input.usesPROnlyRIR && ["", "器械", "机器", "其他", "未知", "未记录"].contains(item.equipment) { return nil }
        guard let zone = TimeZone(identifier: request.input.timeZone), let target = TrainingLocalDate.date(request.goal.localDay, timeZone: zone) else { return nil }
        func validDay(_ key: String) -> Bool {
            guard let date = TrainingLocalDate.date(key, timeZone: zone) else { return false }
            return date < target && target.timeIntervalSince(date) <= 42 * 86400
        }
        func validConvention(_ value: String) -> Bool {
            !value.isEmpty && !["unknown", "未知", "待核", "现场核对"].contains(where: value.contains)
        }
        func validSets(_ sets: [CoachActualSet]) -> Bool {
            sets.count == 4 && sets.allSatisfy {
                $0.weight?.isFinite == true && ($0.weight ?? -1) >= 0
                    && $0.weightSide != .unknown && $0.repsSide != .unknown
                    && (!request.input.usesPROnlyRIR || ($0.completed && !$0.warmup && $0.reps > 0))
            }
        }
        if let review = request.observation, validDay(review.localDay),
           let observed = review.observations.first(where: { item.historyIdentityIDs.contains($0.exerciseID) && $0.name == item.name && $0.equipment == item.equipment && $0.unit == .kilogram && $0.historicalClassificationUnknown != true && $0.feelingRaw != WorkoutFeeling.painful.rawValue }) {
            let convention = review.after.loadConventions[observed.id.uuidString] ?? observed.loadGuidance
            if validConvention(convention), validSets(observed.working) {
                return Comparable(sets: observed.working, lastRIR: review.after.lastRIR[observed.id.uuidString], day: review.localDay, convention: convention)
            }
        }
        for history in request.input.history.sorted(by: { $0.localDay > $1.localDay }) where item.historyIdentityIDs.contains(history.exerciseID) && history.name == item.name && history.equipment == item.equipment && history.unit == .kilogram && history.classificationKnown == true && history.feelingRaw != WorkoutFeeling.painful.rawValue && validDay(history.localDay) {
            let sets = history.actual.filter { $0.completed && !$0.warmup }
            let convention = history.loadConvention ?? ""
            if validConvention(convention), validSets(sets) {
                let supplement = history.supplementaryLastSetID == sets.last?.id ? history.supplementaryLastRIR : nil
                return Comparable(sets: sets, lastRIR: supplement, day: history.localDay, convention: convention)
            }
        }
        return nil
    }

    static func assess(_ request: Coach32Request, proposal: CoachWeekDay) -> Coach32Assessment {
        var day = proposal
        var issues: [String] = []
        guard let contract = day.coach32 else {
            day.blockers = [prefix + "缺少本方法的单课合同。"]
            return Coach32Assessment(day: day, issues: day.blockers)
        }
        if request.input.methodVersion != methodVersion || day.kind != .strength || day.localDay != request.goal.localDay || day.focus != request.goal.focus || contract.localDay != day.localDay || day.localDay < "2026-11-17" || request.input.preferences.first(where: { $0.localDay == day.localDay })?.snapshot?.strengthSessionPolicy != .normalEightWithTargetCompound {
            issues.append("目标日期、课型、方法或当日8动作偏好与来源不一致。")
        }
        if request.input.preferences.contains(where: { $0.snapshot?.isValid == false }) { issues.append("冻结偏好数值无效，不能计算或确认。") }
        guard let focus = Focus(day.focus) else {
            day.blockers = [prefix + "课型无法识别。"]
            return Coach32Assessment(day: day, issues: day.blockers)
        }
        switch contract.disposition {
        case .normal:
            issues += contentIssues(day.movements, focus: focus, input: request.input, localDay: day.localDay, normal: true)
        case .adjusted(let adjustment):
            issues += contentIssues(adjustment.baseline, focus: focus, input: request.input,
                localDay: day.localDay, normal: true).map { "正常基线：" + $0 }
            if adjustment.localDay != day.localDay || adjustment.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || adjustment.reason.count > 4000 || adjustment.changes.isEmpty {
                issues.append("异常须为本日、填写非空原因并明确有限变化。")
            }
            if (try? baselineDigest(adjustment.baseline)) != adjustment.baselineDigest { issues.append("正常基线摘要不一致。") }
            do {
                let policy = lowerBodyPlanning(in: request.input, day: day.localDay, focus: focus)
                let expected = try apply(adjustment.changes, baseline: adjustment.baseline, input: request.input, lowerBodyPlanning: policy)
                if expected != day.movements { issues.append("实际处方与声明的减量或替换不一致，含未声明修改。") }
            } catch { issues.append(error.localizedDescription) }
            issues += contentIssues(day.movements, focus: focus, input: request.input, localDay: day.localDay, normal: false)
            for change in adjustment.changes {
                if case .substitute(_, let replacement) = change {
                    issues += replacementLoadIssues(replacement,request: request)
                }
            }
        }
        if let review = request.observation {
            if !review.morning.supportsNormalDose { issues.append("次晨恢复未补足或需要核实，不能确认。") }
            if review.after.pain == "yes" || review.after.function == "limited" || review.morning.pain == "yes" || review.morning.function == "limited" || review.morning.recovery == "poor" { issues.append("疼痛、功能受限或恢复差仍需处理，异常理由不能豁免。") }
            if day.localDay <= review.localDay { issues.append("目标日期必须晚于本次实际训练。") }
            for movement in day.movements where movement.roles.contains("技术") {
                if let observed = review.observations.first(where: { $0.exerciseID == movement.id }), review.after.quality[observed.id.uuidString] != "stable" {
                    issues.append("技术动作质量尚未确认稳定：" + movement.exercise.displayName)
                }
            }
        }
        let time = timeline(day, input: request.input)
        issues += time.issues
        let maximum = budgetSeconds(request.input,day: day.localDay)
        if time.totalSeconds > maximum { issues.append("完整估时\(time.totalSeconds)秒超过\(maximum)秒，须明确减量后重验。") }
        day.estimatedSeconds = time.totalSeconds
        day.blockers = Array(Set(issues.map { prefix + $0 })).sorted()
        return Coach32Assessment(day: day, issues: day.blockers)
    }

    private static func contentIssues(_ movements: [CoachWeekMovement], focus: Focus, input: CoachWeekInput,
                                      localDay: String, normal: Bool) -> [String] {
        let policy = lowerBodyPlanning(in: input, day: localDay, focus: focus)
        var issues: [String] = [], items: [CoachWeekCatalogItem] = [], setIDs = Set<UUID>()
        if movements.isEmpty { issues.append("课程须保留至少一个有效动作。") }
        if normal && movements.count != 8 { issues.append("正常课须恰好8个不同正式动作。") }
        for movement in movements {
            guard let item = input.catalog.first(where: { $0.id == movement.id }), trusted(item, lowerBodyPlanning: policy),
                  item.name == movement.exercise.catalogName, item.equipment == movement.exercise.equipment,
                  item.unit == movement.exercise.volumeUnit, item.roles == movement.roles, item.roleSource == movement.roleSource else {
                issues.append("动作身份、角色、器械、单位或来源不一致。"); continue
            }
            if !available(item, lowerBodyPlanning: policy) { issues.append("本人场地使用个人库的站姿腿弯举。") }
            if items.contains(where: { sameIdentity($0, item) }) { issues.append("同UUID、同名或已确认同一身份不能重复。") }
            items.append(item)
            if !related(item, focus: focus) { issues.append("动作未强化或补充当天重点及关联任务。") }
            let sets = movement.exercise.plannedSets
            let dose = policy.flatMap { _ in LowerBodyExercise.allCases.first(where: { $0.matches(item) })?.dose }
            if sets.isEmpty || (normal && sets.count != 4) { issues.append(item.name + "须保留有效工作组；正常每项4组。") }
            for set in sets {
                if !setIDs.insert(set.id).inserted || !set.weight.isFinite || !(0...10000).contains(set.weight) || (!item.unit.recordsNumericLoad && set.weight != 0) || set.reps <= 0 || set.actualDefaultPolicy != .blank || set.prescription?.isValid != true || set.prescription?.repsLower != set.reps {
                    issues.append(item.name + "工作组身份或处方无效，实际须留空。")
                }
                let minimum = dose?.rest.lowerBound ?? (item.roles.contains("技术") ? 120 : (major(item) ? 80 : 50))
                if !item.roles.contains("技术") && !["重主项", "中等辅助", "轻负荷正式任务", "工作组"].contains(set.prescription?.label ?? "") { issues.append(item.name + "须为正式工作组，热身或技术标签不凑容量。") }
                if input.usesPROnlyRIR {
                    if set.prescription?.rirLower != nil || set.prescription?.rirUpper != nil {
                        issues.append(item.name + "日常处方只设次数、休息和动作质量。")
                    }
                } else if !item.roles.contains("技术") && (set.prescription?.rirLower == nil || set.prescription?.rirUpper == nil) {
                    issues.append(item.name + "非技术工作组须保留目标余力范围。")
                }
                if (set.prescription?.restLowerSeconds ?? 0) < minimum { issues.append(item.name + "休息不足，不能通过压缩休息凑时间。") }
            }
            if let dose {
                if movement.exercise.planPattern != .fixed || movement.specialPrescriptionReviewed != true || movement.plannedDrop != nil
                    || sets.contains(where: { $0.repsSide != dose.repetitionsSide }) {
                    issues.append(item.displayName + "须保留已核对的固定组型和执行口径。")
                }
                let amounts = sets.compactMap(\.prescription).map { [$0.repsLower, $0.repsUpper] }
                if normal && amounts != dose.amounts.map({ [$0.lowerBound, $0.upperBound] }) {
                    issues.append(item.displayName + "的逐组目标与本次下肢处方不一致。")
                }
            } else if special(item) {
                if movement.specialPrescriptionReviewed != true { issues.append(item.name + "特殊处方尚未逐组核对。") }
                if movement.exercise.planPattern != .fixed { issues.append(item.name + "特殊处方须保留独立固定模式。") }
                if let expected = CoachWeekService.fullBodyPrescription(id: item.id,name: item.name,equipment: item.equipment,unit: item.unit,canonicalID: item.approvedCanonicalID) {
                    if movement.plannedDrop != nil || sets.contains(where: {
                        $0.reps != expected.reps || $0.prescription?.repsLower != expected.reps || $0.prescription?.repsUpper != expected.reps
                            || $0.prescription?.label != "技术/速度" || $0.prescription?.rirLower != nil || $0.prescription?.rirUpper != nil
                            || ($0.prescription?.restLowerSeconds ?? 0) < 120 || ($0.prescription?.restUpperSeconds ?? 0) < 120
                            || $0.prescription?.effortCue != expected.cue
                    }) { issues.append(item.name + "须保留专用技术次数、质量停止条件、无力竭余力目标、充分休息且不得递减。") }
                } else if item.roles.contains("技术") { issues.append(item.name + "缺少可核验的专用技术处方。") }
            } else if normal && (sets.map(\.reps) != [14,12,10,8] || movement.exercise.planPattern != .pyramidUp) {
                issues.append(item.name + "常规正常处方须14/12/10/8递增四组。")
            }
            if let drop = movement.plannedDrop {
                if sets.count != 4 || sets.last?.id != drop.fourthSetID || drop.estimatedSeconds != 90 || drop.instruction != dropInstruction || !movement.exercise.notes.contains(drop.instruction) || sets.last?.prescription?.effortCue != drop.instruction || !dropEligible(item) {
                    issues.append(item.name + "递减段须绑定原第四组、完整90秒及准确说明。")
                }
            } else if movement.exercise.notes.contains(dropInstruction) || sets.contains(where: { $0.prescription?.effortCue == dropInstruction }) { issues.append(item.name + "递减说明缺少时间绑定。") }
        }
        if movements.filter({ $0.plannedDrop != nil }).count > 1 { issues.append("每课最多一个重点递减段。") }
        guard normal else { return issues }
        if policy != nil {
            if focus == .lower && movements.prefix(LowerBodyExercise.combinedOpening.count).map(\.id) != LowerBodyExercise.combinedOpening.map(\.id) {
                issues.append("下肢综合课开场顺序为侧平板、哈克深蹲、罗马尼亚硬拉、悬垂举腿。缺项时先补齐准确动作。")
            }
            if (focus == .lower || focus == .posterior) && !items.contains(where: LowerBodyExercise.standingCurl.matches) {
                issues.append("缺少本人确认的站姿腿弯举器械动作。")
            }
            if let firstCore = movements.firstIndex(where: { $0.id == LowerBodyExercise.sidePlank.id }), firstCore != 0 {
                issues.append("侧平板支撑须放在一般热身后第一项。")
            }
        }
        let chestItems = items.filter(chest), backItems = items.filter(back), shoulderItems = items.filter(shoulder)
        let cores = items.filter { $0.roles.contains("腹部") }
        if chestItems.filter({ $0.roles.contains("胸内收") }).count > 1 { issues.append("胸部夹胸类每课至多一个。") }
        if !items.contains(where: { major($0) && related($0, focus: focus) && !$0.roles.contains("技术") }) { issues.append("缺少当天主练肌群承担主动任务的目标复合动作。") }
        switch focus {
        case .chest, .chestShoulder:
            if chestItems.count < 4 || !items.contains(where: { $0.roles.contains("肘伸") }) { issues.append("胸专项须胸部至少4动作及直接三头肘伸。") }
            if focus == .chestShoulder && shoulderItems.isEmpty { issues.append("胸肩课缺少肩部辅助。") }
        case .back, .backCore:
            if backItems.count < 4 || !items.contains(where: { $0.roles.contains("肘屈") }) { issues.append("背专项须背部至少4动作及直接二头肘屈。") }
            if focus == .backCore && cores.count < 2 { issues.append("背腹课缺少两种腹部任务。") }
        case .upper:
            let counts = [chestItems.count, backItems.count, shoulderItems.count, items.filter { $0.roles.contains("肘屈") }.count, items.filter { $0.roles.contains("肘伸") }.count, cores.count]
            if counts != [1,1,3,1,1,1] || counts.reduce(0,+) != items.count { issues.append("综合须胸主项1、背主项1、肩前中后3、二头1、三头1、腹1，八个独立席位。") }
        case .shoulder:
            if shoulderItems.count < 4 { issues.append("肩专项至少4个肩部动作。") }
        case .anterior, .posterior, .lower:
            if items.filter({ lower($0, focus: focus) }).count < 4 { issues.append("下肢专项主肌任务至少4个不同动作。") }
        }
        if [.chest, .chestShoulder, .upper].contains(focus) && !chestItems.contains(where: { main($0, group: "胸") }) { issues.append("胸部缺少指定四组卧推主项。") }
        if [.back, .backCore, .upper].contains(focus) && !backItems.contains(where: { main($0, group: "背") }) { issues.append("背部缺少指定四组划船或下拉主项。") }
        if [.anterior, .posterior, .lower].contains(focus) && !items.contains(where: { lower($0, focus: focus) && main($0, group: "腿") }) { issues.append("下肢缺少指定四组深蹲或硬拉。") }
        if [.upper, .shoulder].contains(focus), shoulderItems.reduce(into: Set<String>(), { $0.formUnion(heads($1)) }) != Set(["前","中","后"]) { issues.append("肩部前中后三束未完整覆盖。") }
        return issues
    }

    private static func replacementLoadIssues(_ movement: CoachWeekMovement, request: Coach32Request) -> [String] {
        guard let item = request.input.catalog.first(where: { $0.id == movement.id }), item.unit == .kilogram else { return [] }
        let policy = lowerBodyPlanning(in: request.input, day: request.goal.localDay, focus: Focus(request.goal.focus))
        let plannedSide = policy.flatMap { _ in LowerBodyExercise.allCases.first(where: { $0.matches(item) })?.dose?.repetitionsSide } ?? .unknown
        guard let source = comparable(item,request: request), source.sets.count >= movement.exercise.plannedSets.count else {
            return movement.exercise.plannedSets.contains(where: { $0.weight != 0 || $0.weightSide != .unknown || $0.repsSide != plannedSide })
                ? ["替换动作缺少该准确身份、器械、公斤与侧别证据；不得继承原动作负重或侧别。"] : []
        }
        for (index,set) in movement.exercise.plannedSets.enumerated() where set.weight > 0 {
            let actual = source.sets[index]
            let lastRIR = index == source.sets.count - 1 ? source.lastRIR : nil
            if set.weight != actual.weight || set.weightSide != actual.weightSide || set.repsSide != actual.repsSide
                || actual.reps < set.reps || !effortAllowsSameLoad(actual, supplementaryRIR: lastRIR, usesPROnlyRIR: request.input.usesPROnlyRIR) {
                return [request.input.usesPROnlyRIR ? "替换动作负重须来自该动作同口径的对应完成组。"
                    : "替换动作负重缺少独立逐组可比证据，不能借用原动作公斤或末组余力。"]
            }
        }
        return []
    }

    static func baselineDigest(_ baseline: [CoachWeekMovement]) throws -> String { try ConfirmedTrainingPlanService.digest(baseline) }

    private static func apply(_ changes: [Coach32DoseChange], baseline: [CoachWeekMovement], input: CoachWeekInput,
                              lowerBodyPlanning: LowerBodyPlanningPreference?) throws -> [CoachWeekMovement] {
        guard Set(changes.map(\.exerciseID)).count == changes.count, changes.count <= baseline.count,
              changes.allSatisfy({ change in baseline.contains { $0.id == change.exerciseID } }) else { throw TrainingCoachError.invalid("异常变化重复、越界或引用不存在动作。") }
        return try baseline.compactMap { movement in
            guard let change = changes.first(where: { $0.exerciseID == movement.id }) else { return movement }
            switch change {
            case .omit: return nil
            case .retainSets(_, let ids):
                guard !ids.isEmpty, ids.count < movement.exercise.plannedSets.count,
                      Set(ids).count == ids.count,
                      ids == movement.exercise.plannedSets.filter({ ids.contains($0.id) }).map(\.id) else { throw TrainingCoachError.invalid("保留组须为非空、原顺序的严格原组子集。") }
                var retained = movement
                retained.exercise.plannedSets.removeAll { !ids.contains($0.id) }
                if let drop = retained.plannedDrop, !ids.contains(drop.fourthSetID) {
                    retained.plannedDrop = nil
                    retained.exercise.notes = retained.exercise.notes.replacingOccurrences(of: " " + dropInstruction, with: "")
                }
                return retained
            case .substitute(_, let replacement):
                guard let old = input.catalog.first(where: { $0.id == movement.id }), let new = input.catalog.first(where: { $0.id == replacement.id }),
                      trusted(new, lowerBodyPlanning: lowerBodyPlanning), available(new, lowerBodyPlanning: lowerBodyPlanning), !sameIdentity(old,new),
                      !replacement.exercise.plannedSets.isEmpty, replacement.exercise.plannedSets.count <= movement.exercise.plannedSets.count,
                      !Set(old.roles).isDisjoint(with: new.roles), !new.roles.contains("技术") || old.roles.contains("技术") else { throw TrainingCoachError.invalid("替换须为来源可核对的同任务不同身份，保留非空且不增加组数。") }
                return replacement
            }
        }
    }

    static func adjusted(_ baselineDay: CoachWeekDay, changes: [Coach32DoseChange], reason: String, input: CoachWeekInput) throws -> CoachWeekDay {
        let baseline: [CoachWeekMovement]
        if case .adjusted(let existing) = baselineDay.coach32?.disposition { baseline = existing.baseline }
        else { baseline = baselineDay.movements }
        var day = baselineDay
        let policy = lowerBodyPlanning(in: input, day: day.localDay, focus: Focus(day.focus))
        day.movements = try apply(changes, baseline: baseline, input: input, lowerBodyPlanning: policy)
        day.coach32 = Coach32CourseContract(localDay: day.localDay,
            disposition: .adjusted(Coach32Adjustment(localDay: day.localDay, reason: reason, baseline: baseline,
                baselineDigest: try baselineDigest(baseline), changes: changes)),
            execution: recommendedExecution(day, input: input))
        return day
    }

    private static func auxiliary(_ movement: CoachWeekMovement, input: CoachWeekInput,
                                  lowerBodyPlanning: LowerBodyPlanningPreference?) -> Bool {
        guard let item = input.catalog.first(where: { $0.id == movement.id }), trusted(item, lowerBodyPlanning: lowerBodyPlanning),
              lowerBodyPlanning == nil || !LowerBodyExercise.sidePlank.matches(item) else { return false }
        return !major(item) && !item.roles.contains("技术") && movement.plannedDrop == nil
            && !["胸", "背", "腿"].contains(where: { main(item, group: $0) })
    }
    private static func compatible(_ a: CoachWeekMovement, _ b: CoachWeekMovement, input: CoachWeekInput,
                                   lowerBodyPlanning: LowerBodyPlanningPreference?) -> Bool {
        guard auxiliary(a, input: input, lowerBodyPlanning: lowerBodyPlanning),
              auxiliary(b, input: input, lowerBodyPlanning: lowerBodyPlanning),
              let ai = input.catalog.first(where: { $0.id == a.id }), let bi = input.catalog.first(where: { $0.id == b.id }) else { return false }
        return ai.muscle != bi.muscle || (Set(a.roles) == ["肘屈"] && Set(b.roles) == ["肘伸"]) || (Set(a.roles) == ["肘伸"] && Set(b.roles) == ["肘屈"])
    }

    static func recommendedExecution(_ day: CoachWeekDay, input: CoachWeekInput) -> Coach32Execution {
        let policy = lowerBodyPlanning(in: input, day: day.localDay, focus: Focus(day.focus))
        var serial = Coach32Execution(blocks: day.movements.map { .serial(exerciseID: $0.id) })
        var candidate = day
        candidate.coach32 = Coach32CourseContract(localDay: day.localDay, disposition: .normal, execution: serial)
        let maximum = budgetSeconds(input,day: day.localDay)
        if timeline(candidate,input: input).totalSeconds <= maximum { return serial }
        var index = 0, blocks: [Coach32ExecutionBlock] = []
        while index < day.movements.count {
            if index+1 < day.movements.count,
               compatible(day.movements[index], day.movements[index+1], input: input, lowerBodyPlanning: policy) {
                blocks.append(.auxiliaryAlternation(firstID: day.movements[index].id, secondID: day.movements[index+1].id)); index += 2
            } else { blocks.append(.serial(exerciseID: day.movements[index].id)); index += 1 }
        }
        let alternating = Coach32Execution(blocks: blocks)
        candidate.coach32?.execution = alternating
        let alternatingTime = timeline(candidate,input: input).totalSeconds
        candidate.coach32?.execution = serial
        if alternatingTime < timeline(candidate,input: input).totalSeconds { serial = alternating }
        return serial
    }

    static func timeline(_ day: CoachWeekDay, input: CoachWeekInput) -> Coach32TimeBreakdown {
        var time = Coach32TimeBreakdown()
        let policy = lowerBodyPlanning(in: input, day: day.localDay, focus: Focus(day.focus))
        guard let execution = day.coach32?.execution else { time.issues = ["缺少执行顺序。"]; return time }
        guard execution.preparationSeconds >= 660, execution.bufferSeconds >= 300,
              execution.preparationSeconds <= 5400, execution.bufferSeconds <= 5400 else {
            time.issues.append("总体准备至少660秒、正缓冲至少300秒，不得删减原960秒预算。"); return time
        }
        time.preparation = execution.preparationSeconds; time.buffer = execution.bufferSeconds
        let ids = execution.blocks.flatMap(\.exerciseIDs)
        guard ids == day.movements.map(\.id), Set(ids).count == ids.count else {
            time.issues.append("执行顺序必须逐一覆盖实际动作，不能重复、遗漏或与审阅顺序不同。"); return time
        }
        guard day.movements.allSatisfy({ movement in
            !movement.exercise.plannedSets.isEmpty && movement.exercise.plannedSets.allSatisfy { set in
                set.prescription?.isValid == true && set.reps > 0 && set.reps <= 86400
            }
        }) else { time.issues.append("无效组次或休息范围，无法安全展开时间线。"); return time }
        var clock = time.preparation, endByID: [UUID:Int] = [:], restByID: [UUID:Int] = [:]
        var previous: UUID?
        func perform(_ movement: CoachWeekMovement, _ set: WorkoutSetPlan, alternating: Bool) {
            if alternating, let previous, previous != movement.id { clock += 30; time.auxiliarySwitch += 30 }
            let wait = max(0,(endByID[movement.id] ?? clock) + (restByID[movement.id] ?? 0) - clock)
            clock += wait; time.rest += wait
            let both = movement.unilateral || movement.roles.contains { ["单侧", "单腿", "侧向单腿"].contains($0) } || set.repsSide == .single
            let amount = set.prescription?.repsUpper ?? set.reps
            let isTimedCore = policy != nil && movement.id == LowerBodyExercise.sidePlank.id && movement.exercise.volumeUnit == .second
            let work = (isTimedCore ? amount : max(40, amount * 3)) * (both ? 2 : 1)
            let switchTime = both ? 30 : 0
            let start = clock
            clock += work + switchTime; time.execution += work; time.sideSwitch += switchTime
            let rest = set.prescription?.restUpperSeconds ?? 0
            time.intervals.append(Coach32WorkInterval(exerciseID: movement.id,setID: set.id,startSeconds: start,endSeconds: clock,requiredRestAfterSeconds: rest))
            endByID[movement.id] = clock; restByID[movement.id] = rest; previous = movement.id
            if let drop = movement.plannedDrop, drop.fourthSetID == set.id { clock += 90; time.drop += 90; endByID[movement.id] = clock }
        }
        for block in execution.blocks {
            let movements = block.exerciseIDs.compactMap { id in day.movements.first { $0.id == id } }
            for _ in movements { clock += 60; time.exercisePreparation += 60 }
            switch block {
            case .serial:
                if let movement = movements.first { for set in movement.exercise.plannedSets { perform(movement,set,alternating: false) } }
            case .auxiliaryAlternation:
                guard movements.count == 2, compatible(movements[0], movements[1], input: input, lowerBodyPlanning: policy) else {
                    time.issues.append("交替仅允许互不竞争的可信辅助；主项、复合、单腿、技术和递减动作不能配对。"); continue
                }
                let count = movements.map { $0.exercise.plannedSets.count }.max() ?? 0
                for round in 0..<count {
                    for movement in movements where round < movement.exercise.plannedSets.count { perform(movement,movement.exercise.plannedSets[round],alternating: true) }
                }
            }
            for _ in movements { clock += 60; time.transition += 60 }
            previous = nil
        }
        let expected = day.movements.flatMap { $0.exercise.plannedSets.map(\.id) }
        if Set(expected).count != expected.count || Set(time.intervals.map(\.setID)) != Set(expected) || time.intervals.count != expected.count { time.issues.append("执行顺序必须将全部工作组恰好执行一次。") }
        return time
    }
}
