import XCTest
@testable import FitnessApp

@MainActor
final class ExerciseDetailPresentationTests: XCTestCase {
    func testKnownLoadPrefixDoesNotDropAdditionalTrainingRestrictions() {
        let note = "每侧加片kg，不含杆或机器未知空载，数字不乘二写入每侧字段。器械更换时需重新校准。"
        let guidance = ExerciseDetailGuidance(unit: .kilogram, plans: [], notes: note)
        XCTAssertEqual(guidance.loadGuidance, note)
    }

    func testEveryUnitProducesItsOwnColumnsWithoutInferringMissingLoad() {
        let expected: [ExerciseVolumeUnit: [ExerciseDetailValue]] = [
            .count: [.init(title: "次数", value: "14")],
            .second: [.init(title: "时长", value: "14", unit: "秒")],
            .meter: [.init(title: "距离", value: "20", unit: "米"), .init(title: "趟数", value: "14")],
            .kilogram: [.init(title: "重量", value: "20", unit: "kg"), .init(title: "次数", value: "14")],
            .bodyweight: [.init(title: "负重", value: "自重"), .init(title: "次数", value: "14")]
        ]
        for unit in ExerciseVolumeUnit.allCases {
            XCTAssertEqual(ExerciseDetailValue.fields(unit: unit, weight: 20, reps: 14), expected[unit])
        }
        XCTAssertEqual(ExerciseDetailValue.fields(unit: .kilogram, weight: 0, reps: 8, weightIsBlank: true).first?.value, "未记录")
        XCTAssertEqual(ExerciseDetailValue.fields(unit: .meter, weight: 0, reps: 2, weightIsBlank: true).first?.value, "未记录")
        XCTAssertEqual(ExerciseDetailValue.fields(unit: .kilogram, weight: 0, reps: 8).first?.value, "0")
        XCTAssertEqual(ExerciseDetailValue.fields(unit: .kilogram, weight: 12.5, reps: 8).first?.value, "12.5")
    }

    func testPlanGuidanceDoesNotPromoteUnknownActualSidesOrMutateSource() throws {
        let plans = [WorkoutSetPlan(weight: 20, reps: 14, weightSide: .unknown, repsSide: .single)]
        let notes = "旧侧别仍unknown。本周前瞻性定义每侧次数，左右完成算1组。\n专项准备：轻一档每侧5–6次，含换边。\n原始自由备注。"
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let encoded = try encoder.encode(plans)
        let actual = SetLog(sessionID: UUID(), sessionExerciseID: UUID(), exerciseID: UUID(), setNumber: 1,
            targetWeight: 20, targetReps: 14, actualWeight: 20, actualReps: 14, rir: nil)
        actual.actualWeightSide = .unknown; actual.actualRepsSide = .unknown
        let guidance = ExerciseDetailGuidance(unit: .kilogram, plans: plans, notes: notes)
        XCTAssertEqual(guidance.facts, [.init(title: "次数", value: "每侧计次"), .init(title: "一组", value: "左右都完成")])
        XCTAssertEqual(guidance.preparation, "轻一档每侧5–6次，含换边。")
        XCTAssertEqual(try encoder.encode(plans), encoded)
        XCTAssertTrue(notes.hasSuffix("原始自由备注。"))
        XCTAssertEqual(actual.actualWeightSide, .unknown)
        XCTAssertEqual(actual.actualRepsSide, .unknown)
        XCTAssertNil(actual.rir)
    }

    func testMixedAndUnknownPlanSidesDoNotBecomeOneWholeExerciseSide() {
        let mixed = [WorkoutSetPlan(weight: 10, reps: 8, weightSide: .single, repsSide: .single),
                     WorkoutSetPlan(weight: 20, reps: 8, weightSide: .bilateral, repsSide: .bilateral)]
        for plans in [[], mixed, [.init(weight: 10, reps: 8, weightSide: .unknown, repsSide: .unknown)]] {
            let value = ExerciseDetailGuidance(unit: .kilogram, plans: plans, notes: "")
            XCTAssertEqual(value.facts, [.init(title: "记录单位", value: "kg × 次数")])
            XCTAssertNil(value.preparation)
        }
    }

    func testUnconfirmedOrNegatedNotesDoNotBecomeInstructions() {
        let notes = ["不需要左右完成算1组。", "不要求左右完成算1组。", "左右完成算1组，仍待确认。", "尚未确认左右完成算1组。", "不要按左右完成算一组记录。", "左右完成计1组仍未知。",
                     "旧规则，左右完成算1组。", "如果左右无痛，左右完成算1组。", "历史记录：本周前瞻性定义每侧次数，左右完成算1组。",
                     "本周前瞻性定义每侧次数，左右完成算1组，如果无痛。",
                     "专项准备：未确认轻一档。", "专项准备：unknown", "普通备注提到专项准备：每侧5次。"]
        for note in notes {
            let value = ExerciseDetailGuidance(unit: .kilogram, plans: [], notes: note)
            XCTAssertFalse(value.facts.contains { $0.title == "一组" }, note)
            XCTAssertNil(value.preparation, note)
        }
    }

    func testHistoryAndPlanLastRowsKeepDifferentNumbersAndFullTargetRange() {
        let plan = WorkoutSetPlan(weight: 30, reps: 8, weightSide: .unknown, repsSide: .single,
            prescription: .init(label: "工作组4", repsLower: 8, repsUpper: 8,
                rirLower: 1, rirUpper: 2, restLowerSeconds: 60, restUpperSeconds: 90))
        let history = WorkoutHistorySet(id: UUID(), weight: 35, reps: 6, weightSide: .unknown, repsSide: .unknown)
        let previous = ExerciseDetailValue.fields(unit: .kilogram, weight: history.weight, reps: history.reps)
        let target = ExerciseDetailValue.fields(unit: .kilogram, weight: plan.weight, reps: plan.reps)
        XCTAssertEqual(previous.map(\.value), ["35", "6"])
        XCTAssertEqual(target.map(\.value), ["30", "8"])
        XCTAssertTrue(plan.prescription!.summary.contains("RIR 1–2"))
        XCTAssertEqual(history.weightSide, .unknown)
        XCTAssertEqual(history.repsSide, .unknown)
    }

    func testOnlyCompleteCurrentSetRuleBecomesCurrentGuidance() {
        for notes in ["本周前瞻性定义每侧次数，左右完成算1组。",
                      "站姿原机原kg数值，不迁移坐姿机重量；旧两种侧别仍unknown。本周前瞻性定义每侧次数，左右完成算1组，不将原机数字换算为左右总和。"] {
            let value = ExerciseDetailGuidance(unit: .kilogram, plans: [], notes: notes)
            XCTAssertTrue(value.facts.contains(.init(title: "一组", value: "左右都完成")))
        }
    }

    func testLoadGuidanceKeepsActualRecordingRulesWithoutAuditParagraphs() {
        let examples = [
            ("每侧加片kg，不含杆或机器未知空载，数字不乘二写入每侧字段。本轮计量确认只绑定10/28本身份。",
             "每侧加片 kg，不含杆重或未知的器械空载；不将两侧相加。"),
            ("器械臀推；每侧加片kg，不含杆或机器未知空载，数字不乘二写入每侧字段。本轮计量明确覆盖10/28及10/30。",
             "每侧加片 kg，不含杆重或未知的器械空载；不将两侧相加。"),
            ("坐姿双腿向外打开；数字为每侧加片kg，不含器械空载。本人2026-11-07确认10/28本动作原记重口径；本周候选沿用，不迁移其他内收/外展身份。",
             "每侧加片 kg，不含器械空载。"),
            ("站姿原机原kg数值，不迁移坐姿机重量；旧两种侧别仍unknown。本周前瞻性定义每侧次数，左右完成算1组，不将原机数字换算为左右总和。",
             "按原器械 kg 读数记录，不套用坐姿器械重量。"),
            ("每只哑铃的公斤数", "记录每只哑铃的重量。"),
            ("每只哑铃重量 kg，动作过程中如不适则停止。", "每只哑铃重量 kg，动作过程中如不适则停止。"),
            ("重量口径：双侧合计，不含器械空载。", "重量口径：双侧合计，不含器械空载。")
        ]
        for (notes, expected) in examples {
            let value = ExerciseDetailGuidance(unit: .kilogram, plans: [], notes: notes)
            XCTAssertEqual(value.loadGuidance, expected)
        }
        for notes in ["普通自由备注。", "", "每只哑铃的公斤数尚未确认。", "来源审核记录，unknown。"] {
            XCTAssertNil(ExerciseDetailGuidance(unit: .kilogram, plans: [], notes: notes).loadGuidance)
        }
    }

    func testPlanColumnsKeepUnitsAndEachPlansOwnSideForSpeech() {
        let plan = WorkoutSetPlan(weight: 30, reps: 8, weightSide: .unknown, repsSide: .single)
        let fields = ExerciseDetailValue.fields(unit: .kilogram, weight: plan.weight, reps: plan.reps)
        XCTAssertEqual(fields.map(\.heading), ["重量 kg", "次数"])
        XCTAssertEqual(ExerciseDetailValue.spokenValue(fields), "重量 30 kg，次数 8")
        XCTAssertEqual(ExerciseDetailValue.planBasis(plan, unit: .kilogram), "计划重量未注明 · 计划次数单边")
        let second = WorkoutSetPlan(weight: 20, reps: 6, weightSide: .bilateral, repsSide: .unknown)
        XCTAssertEqual(ExerciseDetailValue.planBasis(second, unit: .kilogram), "计划重量双边 · 计划次数未注明")
        XCTAssertNil(ExerciseDetailValue.planBasis(plan, unit: .count))
        XCTAssertEqual(ExerciseDetailValue.spokenValue(ExerciseDetailValue.fields(unit: .meter, weight: 20, reps: 2)), "距离 20 米，趟数 2")
        XCTAssertEqual(ExerciseDetailValue.spokenValue(ExerciseDetailValue.fields(unit: .second, weight: 0, reps: 30)), "时长 30 秒")
        XCTAssertEqual(ExerciseDetailValue.spokenValue(ExerciseDetailValue.fields(unit: .bodyweight, weight: 0, reps: 12)), "负重 自重，次数 12")
    }
}
