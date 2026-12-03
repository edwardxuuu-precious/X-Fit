import XCTest
import UIKit
@testable import FitnessApp

@MainActor
final class TrainingExperienceTests: XCTestCase {
    func testSavedPlanTargetsPreserveFiveUnitsSidesAndUnknownWeight() {
        let set = WorkoutSetPlan(weight: 25, reps: 8, weightSide: .single, repsSide: .unknown)
        XCTAssertEqual(SavedPlanDisplay.target(set, unit: .kilogram), "25 kg（单边） · 8 次（未注明）")
        XCTAssertEqual(SavedPlanDisplay.target(set, unit: .bodyweight), "自重 · 8 次（未注明）")
        XCTAssertEqual(SavedPlanDisplay.target(set, unit: .meter), "25 米 × 8 趟")
        XCTAssertEqual(SavedPlanDisplay.target(set, unit: .second), "8 秒")
        XCTAssertEqual(SavedPlanDisplay.target(set, unit: .count), "8 个（未注明）")
        let unknown = WorkoutSetPlan(weight: 0, reps: 6, weightSide: .unknown, repsSide: .unknown, actualDefaultPolicy: .blank)
        XCTAssertEqual(SavedPlanDisplay.target(unknown, unit: .kilogram), "重量待校准 · 6 次（未注明）")
    }

    func testSavedPlanSummaryUsesOnlySavedSetsAndKeepsFullPrescription() {
        let prescription = WorkoutSetPrescription(label: "条件 25kg，每侧片重，不含杆；本组后条件递减", repsLower: 6, repsUpper: 10,
            rirLower: 1, rirUpper: 2, restLowerSeconds: 60, restUpperSeconds: 90,
            effortCue: "不能安全换片时跳过；延伸段记录在备注")
        var item = ScheduledWorkoutExerciseSnapshot(exerciseID: UUID(), exerciseName: "原动作，保存限定", muscleGroup: "胸部",
            equipment: "器械", exerciseNotes: "原始完整备注", referenceURL: "", volumeUnit: .kilogram, order: 0,
            targetSets: 4, minReps: 99, maxReps: 99, targetWeight: 999, restSeconds: 30,
            plannedSets: [.init(weight: 25, reps: 14, prescription: prescription), .init(weight: 20, reps: 8, prescription: prescription)],
            planPattern: .fixed, patternSource: .exerciseOverride)
        XCTAssertEqual(SavedPlanDisplay.repetitionSummary(item), "14→8次")
        XCTAssertEqual(SavedPlanDisplay.commonRest(item), "60–90秒")
        XCTAssertEqual(SavedPlanDisplay.rir(prescription), "RIR 1–2")
        XCTAssertEqual(item.plannedSets.first?.prescription?.summary,
            "条件 25kg，每侧片重，不含杆；本组后条件递减 · 6–10 · RIR 1–2 · 不能安全换片时跳过；延伸段记录在备注 · 休息 60–90 秒")
        item.plannedSets = []
        XCTAssertEqual(SavedPlanDisplay.repetitionSummary(item), "目标未保存")
        XCTAssertEqual(SavedPlanDisplay.missingSets(item), "已保存 4 组，逐组目标未保存")
        XCTAssertNil(SavedPlanDisplay.commonRest(item))
        XCTAssertEqual(item.exerciseNotes, "原始完整备注")
    }

    func testSavedPlanReadoutUsesConcreteRepsAndPreservesOriginalRanges() {
        let dose = WorkoutSetPrescription(label: "第 1 组", repsLower: 10, repsUpper: 12,
            rirLower: 1, rirUpper: 2, restLowerSeconds: 90, restUpperSeconds: 105, effortCue: "20 kg")
        let imported = WorkoutSetPlan(weight: 0, reps: 10, weightSide: .single, repsSide: .single,
            actualDefaultPolicy: .blank, prescription: dose)
        var item = ScheduledWorkoutExerciseSnapshot(exerciseID: UUID(), exerciseName: "保加利亚单腿蹲", muscleGroup: "腿部",
            equipment: "哑铃", exerciseNotes: "每侧分别完成", referenceURL: "", volumeUnit: .kilogram, order: 0,
            targetSets: 1, minReps: 10, maxReps: 12, targetWeight: 0, restSeconds: 90,
            plannedSets: [imported], planPattern: .fixed, patternSource: .exerciseOverride)
        let targets = SavedPlanSetTargets(item)
        XCTAssertEqual(targets.loadTitle, "单边重量 kg")
        XCTAssertEqual(targets.amountTitle, "每侧次数")
        XCTAssertEqual(targets.rows.first?.gridAmount, "10")
        XCTAssertEqual(targets.rows.first?.fullAmount, "每侧 10–12 次")
        XCTAssertEqual(targets.rows.first?.gridLoad, "20")
        XCTAssertEqual(targets.commonRest, "90–105秒")
        XCTAssertNil(targets.rows.first?.note)
        XCTAssertEqual(item.plannedSets.first, imported)

        item.plannedSets[0].weight = 22.5
        XCTAssertEqual(SavedPlanSetTargets(item).rows.first?.load, "22.5 kg")
        XCTAssertNil(SavedPlanSetTargets(item).rows.first?.note)
        item.plannedSets[0].weight = 0
        item.plannedSets[0].prescription?.effortCue = "每侧加片 35 kg"
        XCTAssertEqual(SavedPlanSetTargets(item).loadTitle, "每侧加片 kg")
        XCTAssertEqual(SavedPlanSetTargets(item).rows.first?.gridLoad, "35")

        item.volumeUnit = .second
        item.plannedSets[0].prescription?.effortCue = "自重"
        XCTAssertNil(SavedPlanSetTargets(item).loadTitle)
        XCTAssertEqual(SavedPlanSetTargets(item).rows.first?.gridAmount, "10–12")
        XCTAssertEqual(SavedPlanSetTargets(item).rows.first?.fullAmount, "每侧 10–12 秒")
        XCTAssertEqual(SavedPlanSetTargets(item).rows.first?.load, "自重")

        item.volumeUnit = .count
        item.equipment = "弹力带"
        item.plannedSets[0].prescription?.effortCue = "轻弹力带"
        XCTAssertEqual(SavedPlanSetTargets(item).loadTitle, "阻力")
        XCTAssertEqual(SavedPlanSetTargets(item).rows.first?.gridLoad, "轻弹力带")
        XCTAssertEqual(SavedPlanSetTargets(item).rows.first?.gridAmount, "10")
    }

    func testExerciseArtworkStayWithExactIdentityThroughReorderingAndDuplicates() {
        let approved: [(String, String)] = [
            ("8C2B39A3-8F47-413E-BC5F-93EC3CB313DA", "史密斯卧推，胸部主项"),
            ("62B7E172-C76F-4502-8643-87249F7199E3", "器械上斜卧推，上胸推举"),
            ("2FFA02FD-85F0-4938-A9C9-59A3561C241E", "坐姿飞鸟，胸部夹胸"),
            ("8DE3EE03-A5A3-4767-954B-333D4BD17332", "站姿绳索夹胸，胸部夹胸"),
            ("57E855E6-E0AB-46FB-AE88-AED4ABF9144B", "史密斯肩推，肩前束"),
            ("785412EA-AC6A-4910-9942-8C3B2E380CB8", "坐姿哑铃侧平举，肩中束"),
            ("67518BD0-1C2E-464C-8753-EB48E62581DB", "绳索反向飞鸟，肩后束"),
            ("9BB12534-10A3-435D-BE9A-10A70ED0616F", "器械坐姿侧平举，肩中束")
        ]
        let reordered = [7, 0, 4, 0, 6, 1, 5, 3, 2]
        for index in reordered {
            let (id, name) = approved[index]
            let identity = UUID(uuidString: id)!
            XCTAssertNil(ExerciseArtwork.image(exerciseID: identity, name: name + "已改名"))
            XCTAssertNil(ExerciseArtwork.image(exerciseID: UUID(), name: name))
            let image = ExerciseArtwork.image(exerciseID: identity, name: name)
            XCTAssertNotNil(image, "图示必须随包离线可用")
            if id == "67518BD0-1C2E-464C-8753-EB48E62581DB" {
                let expected = UIImage(named: "ExerciseArtwork-standing-dual-arm-crossed-cable-reverse-fly")?.cgImage
                XCTAssertEqual(artworkPixels(image?.cgImage), artworkPixels(expected), "绳索反向飞鸟已替换为审核通过的站姿双臂交叉反向飞鸟图示")
            } else {
                XCTAssertEqual(image?.cgImage?.width, index % 4 % 2 == 0 ? 443 : 444)
                XCTAssertEqual(image?.cgImage?.height, index < 4 ? 443 : 444)
                XCTAssertEqual(image?.imageOrientation, .up)
                XCTAssertEqual(image?.scale, 1)
                XCTAssertEqual(artworkPixels(image?.cgImage), artworkPixels(legacyArtworkCrop(index)), "原图示不得改色或改变裁片")
            }
        }
    }

    func testArtworkMatchesVerifiedSessionAliasesWithoutMergingIdentities() {
        let aliases: [(String, String)] = [
            ("8C2B39A3-8F47-413E-BC5F-93EC3CB313DA", "Smith Bench Press"),
            ("62B7E172-C76F-4502-8643-87249F7199E3", "器械上斜卧推"),
            ("2FFA02FD-85F0-4938-A9C9-59A3561C241E", "坐姿飞鸟"),
            ("8DE3EE03-A5A3-4767-954B-333D4BD17332", "站姿绳索夹胸"),
            ("57E855E6-E0AB-46FB-AE88-AED4ABF9144B", "Smith shoulder press"),
            ("785412EA-AC6A-4910-9942-8C3B2E380CB8", "坐姿哑铃侧平举"),
            ("67518BD0-1C2E-464C-8753-EB48E62581DB", "绳索反向飞鸟"),
            ("9BB12534-10A3-435D-BE9A-10A70ED0616F", "器械坐姿侧平举"),
        ]
        for (tile, alias) in aliases.enumerated() {
            let identity = UUID(uuidString: alias.0)!
            let image = ExerciseArtwork.image(exerciseID: identity, name: alias.1)
            XCTAssertNotNil(image)
            if alias.0 == "67518BD0-1C2E-464C-8753-EB48E62581DB" {
                let expected = UIImage(named: "ExerciseArtwork-standing-dual-arm-crossed-cable-reverse-fly")?.cgImage
                XCTAssertEqual(artworkPixels(image?.cgImage), artworkPixels(expected))
            } else {
                XCTAssertEqual(artworkPixels(image?.cgImage), artworkPixels(legacyArtworkCrop(tile)))
            }
            XCTAssertNil(ExerciseArtwork.image(exerciseID: identity, name: alias.1 + "其他动作"))
            XCTAssertNil(ExerciseArtwork.image(exerciseID: UUID(), name: alias.1))
            let otherIdentity = UUID(uuidString: aliases[(tile + 1) % aliases.count].0)!
            XCTAssertNil(ExerciseArtwork.image(exerciseID: otherIdentity, name: alias.1))
        }
    }

    func testArtworkCatalogLoadsEveryImageFromAppBundle() throws {
        struct Document: Decodable {
            struct Entry: Decodable {
                let exerciseID: UUID
                let names: [String]
            }
            let schemaVersion: Int
            let entries: [Entry]
        }
        let url = try XCTUnwrap(Bundle.main.url(forResource: "ExerciseArtworkCatalog", withExtension: "json"))
        let data = try Data(contentsOf: url)
        XCTAssertNoThrow(try ExerciseArtwork.Catalog(data: data))
        let document = try JSONDecoder().decode(Document.self, from: data)
        XCTAssertEqual(document.schemaVersion, 1)
        XCTAssertFalse(document.entries.isEmpty)
        var namesByExercise: [UUID: Set<String>] = [:]
        for entry in document.entries {
            for name in entry.names {
                XCTAssertTrue(namesByExercise[entry.exerciseID, default: []].insert(name).inserted,
                    "UUID与完整名称的配对不得重复")
                let image = try XCTUnwrap(ExerciseArtwork.image(exerciseID: entry.exerciseID, name: name),
                    "缺少真实随包图片：\(entry.exerciseID)／\(name)")
                let pixels = try XCTUnwrap(image.cgImage)
                XCTAssertGreaterThan(pixels.width, 0)
                XCTAssertGreaterThan(pixels.height, 0)
                XCTAssertNil(ExerciseArtwork.image(exerciseID: entry.exerciseID, name: name + " "), "名称不做隐式修正")
                XCTAssertNil(ExerciseArtwork.image(exerciseID: UUID(), name: name), "名称不能单独决定图片")
            }
        }
    }

    func testArtworkCatalogKeepsDuplicateNamesBoundToTheirIdentity() throws {
        let first = UUID(), second = UUID()
        let document: [String: Any] = [
            "schemaVersion": 1,
            "artworks": ["first": ["kind": "legacyTile", "tile": 0], "second": ["kind": "legacyTile", "tile": 1]],
            "entries": [
                ["exerciseID": first.uuidString, "names": ["相同快照名称", "已确认别名"], "artworkID": "first"],
                ["exerciseID": second.uuidString, "names": ["相同快照名称"], "artworkID": "second"]
            ]
        ]
        let catalog = try ExerciseArtwork.Catalog(data: JSONSerialization.data(withJSONObject: document))
        for (id, tile) in [(second, 1), (first, 0), (second, 1), (first, 0)] {
            let image = try XCTUnwrap(catalog.image(exerciseID: id, name: "相同快照名称"))
            XCTAssertEqual(artworkPixels(image.cgImage), artworkPixels(legacyArtworkCrop(tile)))
        }
        XCTAssertNotNil(catalog.image(exerciseID: first, name: "已确认别名"))
        XCTAssertNil(catalog.image(exerciseID: second, name: "已确认别名"))
        XCTAssertNil(catalog.image(exerciseID: first, name: "相同快照名称已改名"))
        XCTAssertNil(catalog.image(exerciseID: UUID(), name: "相同快照名称"))
    }

    func testArtworkCatalogKeepsDistinctNamesForSameUUIDBoundToTheirSources() throws {
        let id = try XCTUnwrap(UUID(uuidString: "B14AEC6E-5425-444A-A00E-82DFE44C54EA"))
        let firstName = "固定单车 · 稳定有氧35分钟"
        let secondName = "椭圆机 · 稳定有氧40分钟"
        let entries: [[String: Any]] = [
            ["exerciseID": id.uuidString, "names": [firstName], "artworkID": "first"],
            ["exerciseID": id.uuidString, "names": [secondName], "artworkID": "second"]
        ]
        let document: [String: Any] = [
            "schemaVersion": 1,
            "artworks": ["first": ["kind": "legacyTile", "tile": 0], "second": ["kind": "legacyTile", "tile": 1]],
            "entries": entries
        ]
        let catalog = try ExerciseArtwork.Catalog(data: JSONSerialization.data(withJSONObject: document))
        for (name, tile) in [(secondName, 1), (firstName, 0), (secondName, 1), (firstName, 0)] {
            let image = try XCTUnwrap(catalog.image(exerciseID: id, name: name))
            let actual = try XCTUnwrap(artworkPixels(image.cgImage))
            let expected = try XCTUnwrap(artworkPixels(legacyArtworkCrop(tile)))
            XCTAssertEqual(actual, expected, "同UUID的不同精确名称必须各自返回指定来源")
        }
        let firstPixels = try XCTUnwrap(artworkPixels(catalog.image(exerciseID: id, name: firstName)?.cgImage))
        let secondPixels = try XCTUnwrap(artworkPixels(catalog.image(exerciseID: id, name: secondName)?.cgImage))
        XCTAssertNotEqual(firstPixels, secondPixels)
        XCTAssertNil(catalog.image(exerciseID: id, name: "稳定有氧 · 椭圆机或单车40分钟"))
        XCTAssertNil(catalog.image(exerciseID: id, name: "轻松单车／椭圆机"))
        for artworkID in ["first", "second"] {
            var duplicate = document
            duplicate["entries"] = entries + [["exerciseID": id.uuidString, "names": [firstName], "artworkID": artworkID]]
            XCTAssertThrowsError(try ExerciseArtwork.Catalog(data: JSONSerialization.data(withJSONObject: duplicate)),
                "重复UUID与完整名称的配对必须拒绝，包括引用不同图片时")
        }
    }

    func testNewLowerAndCoreArtworkUsesExactPhoneExerciseIdentities() throws {
        let reviewed = [
            ("48E3C897-727D-4ACC-BE9E-FFE8F96FD5AC", "侧屈山羊挺身", "roman-chair-side-bend"),
            ("6286093F-FED4-44C2-974D-F10862BADA3C", "半蹲髋外展", "standing-half-squat-hip-abduction")
        ]
        for (identity, name, artwork) in reviewed {
            let id = try XCTUnwrap(UUID(uuidString: identity))
            let expected = try XCTUnwrap(UIImage(named: "ExerciseArtwork-" + artwork)?.cgImage)
            let actual = try XCTUnwrap(ExerciseArtwork.image(exerciseID: id, name: name)?.cgImage)
            XCTAssertEqual(artworkPixels(actual), artworkPixels(expected))
            for (otherIdentity, otherName, _) in reviewed where otherIdentity != identity {
                XCTAssertNil(ExerciseArtwork.image(exerciseID: id, name: otherName))
            }
        }
    }

    func testBackCoreArtworkLoadsReviewedSourcesForCurrentAndSavedAliases() throws {
        let reviewed: [(id: String, name: String, alias: String, artwork: String)] = [
            ("C79CFAC1-F36F-48B4-9414-CFD5DDBA36F5", "Dual Pulley Low Row", "双滑轮低位划船，背部主项", "dual-pulley-low-row"),
            ("D500EAB2-975C-490E-8D9E-748ACC80005A", "Dual Pulley Pulldown", "双滑轮高位下拉，背阔肌", "dual-pulley-pulldown"),
            ("C49D988B-D665-4CD8-B7A2-7F317577A59C", "Barbell Row", "杠铃划船，背部辅助复合", "barbell-row"),
            ("C7A8C101-5D38-4D2D-8BBF-3A7995E37815", "绳索直臂下压", "绳索直臂下压，背部孤立", "cable-bent-over-straight-arm-pulldown"),
            ("1EBEFA22-ED39-450D-9CDE-4BFA81E25165", "负重罗马椅背伸", "负重罗马椅背伸", "weighted-roman-chair-back-extension"),
            ("22A76B09-D7F7-59E4-B23A-406B7F0ECC4D", "垫高绳索站姿侧屈", "垫高绳索站姿侧屈，侧腹", "elevated-cable-side-bend"),
            ("195BA3AF-2C3E-43B2-84F5-89849FDA1009", "站姿水平伐木", "站姿水平伐木，侧腹与旋转", "standing-horizontal-cable-chop"),
            ("20681EA9-73A6-4EE3-8DC8-4E157ACEB1D7", "举腿", "举腿", "supported-leg-raise")
        ]
        for row in reviewed {
            let id = try XCTUnwrap(UUID(uuidString: row.id))
            let expected = try XCTUnwrap(UIImage(named: "ExerciseArtwork-" + row.artwork)?.cgImage, row.artwork)
            for name in Set([row.name, row.alias]) {
                let image = try XCTUnwrap(ExerciseArtwork.image(exerciseID: id, name: name), "\(row.id)／\(name)")
                XCTAssertEqual(image.cgImage?.width, expected.width)
                XCTAssertEqual(image.cgImage?.height, expected.height)
                XCTAssertEqual(artworkPixels(image.cgImage), artworkPixels(expected), "当前名称与已确认快照别名必须显示同一已审图片")
                XCTAssertNil(ExerciseArtwork.image(exerciseID: id, name: name + "其他动作"))
            }
        }
    }

    func testArtworkCatalogRejectsAmbiguousAndMalformedMappings() throws {
        let entry: [String: Any] = ["exerciseID": UUID().uuidString, "names": ["精确名称"], "artworkID": "art"]
        let valid: [String: Any] = ["schemaVersion": 1, "artworks": ["art": ["kind": "legacyTile", "tile": 0]], "entries": [entry]]
        func reject(_ document: [String: Any], _ reason: String) throws {
            let data = try JSONSerialization.data(withJSONObject: document)
            XCTAssertThrowsError(try ExerciseArtwork.Catalog(data: data), reason)
        }
        let invalidSources: [[String: Any]] = [
            ["kind": "legacyTile", "tile": -1], ["kind": "legacyTile", "tile": 8],
            ["kind": "legacyTile", "tile": 0, "asset": "other"], ["kind": "namedImage", "asset": " "],
            ["kind": "namedImage", "asset": "other", "tile": 0], ["kind": "unknown", "asset": "other"]
        ]
        for source in invalidSources {
            var document = valid
            document["artworks"] = ["art": source]
            try reject(document, "无效图片来源必须整体拒绝")
        }
        let invalidDocuments: [[String: Any]] = [
            ["schemaVersion": 2], ["artworks": [:]], ["entries": []], ["entries": [entry, entry]],
            ["entries": [["exerciseID": UUID().uuidString, "names": ["同名", "同名"], "artworkID": "art"]]],
            ["entries": [["exerciseID": UUID().uuidString, "names": [" "], "artworkID": "art"]]],
            ["entries": [["exerciseID": UUID().uuidString, "names": [], "artworkID": "art"]]],
            ["entries": [["exerciseID": UUID().uuidString, "names": ["有效"], "artworkID": "missing"]]],
            ["entries": [["exerciseID": "invalid-uuid", "names": ["有效"], "artworkID": "art"]]]
        ]
        for replacement in invalidDocuments {
            try reject(valid.merging(replacement) { _, new in new }, "重复键、空引用与无效身份不得部分加载")
        }
        var missingImage = valid
        missingImage["artworks"] = ["art": ["kind": "namedImage", "asset": "ExerciseArtwork-NotInTheBundle"]]
        let catalog = try ExerciseArtwork.Catalog(data: JSONSerialization.data(withJSONObject: missingImage))
        let id = try XCTUnwrap(UUID(uuidString: try XCTUnwrap(entry["exerciseID"] as? String)))
        XCTAssertNil(catalog.image(exerciseID: id, name: "精确名称"), "缺少资源时不能以其他动作图冒充覆盖")
    }

    func testArtworkCatalogCoversReviewedDisplayNamesAndTechniqueNames() throws {
        struct Document: Decodable {
            struct Entry: Decodable {
                let exerciseID: UUID
                let names: [String]
            }
            let entries: [Entry]
        }
        let url = try XCTUnwrap(Bundle.main.url(forResource: "ExerciseArtworkCatalog", withExtension: "json"))
        let document = try JSONDecoder().decode(Document.self, from: try Data(contentsOf: url))
        let grouped = Dictionary(grouping: document.entries, by: \.exerciseID)
        let singleEntryByID = grouped.compactMapValues { $0.count == 1 ? $0[0] : nil }
        let expectedByID: [UUID: (image: UIImage, pixels: Data)] = try singleEntryByID.reduce(into: [:]) { result, pair in
            let canonical = try XCTUnwrap(pair.value.names.first)
            let image = try XCTUnwrap(ExerciseArtworkView.resolvedImage(exerciseID: pair.key, name: canonical),
                "缺少基线图示：\(pair.key)／\(canonical)")
            result[pair.key] = (image, try XCTUnwrap(artworkPixels(image.cgImage)))
        }

        var missingDisplayNames: [String] = []
        for entry in try ExerciseDisplayNames.entries.get() {
            guard let expected = expectedByID[entry.exerciseID] else { continue }
            for candidate in [entry.displayName] + entry.rawNames {
                guard let image = ExerciseArtworkView.resolvedImage(exerciseID: entry.exerciseID, name: candidate),
                      image === expected.image || artworkPixels(image.cgImage) == expected.pixels else {
                    missingDisplayNames.append("\(entry.exerciseID.uuidString):\(candidate)")
                    continue
                }
            }
            XCTAssertNil(ExerciseArtworkView.resolvedImage(exerciseID: UUID(), name: entry.displayName),
                "显示名不能脱离UUID匹配图示")
            XCTAssertNil(ExerciseArtworkView.resolvedImage(exerciseID: entry.exerciseID, name: entry.displayName + "未授权改名"),
                "改名后的显示名不得隐式沿用旧图")
        }
        XCTAssertEqual(missingDisplayNames, [], "personal-exercise-display-names.json 中有 \(missingDisplayNames.count) 项未命中图示")

        var missingTechniqueNames: [String] = []
        for (rawID, entry) in ExerciseTechniqueCatalog.bundled.personal.sorted(by: { $0.key < $1.key }) {
            guard let id = UUID(uuidString: rawID), let expected = expectedByID[id] else { continue }
            var candidates = entry.names
            if !entry.title.isEmpty, !candidates.contains(entry.title) {
                candidates.append(entry.title)
            }
            for candidate in candidates {
                guard let image = ExerciseArtworkView.resolvedImage(exerciseID: id, name: candidate),
                      image === expected.image || artworkPixels(image.cgImage) == expected.pixels else {
                    missingTechniqueNames.append("\(id.uuidString):\(candidate)")
                    continue
                }
            }
        }
        XCTAssertEqual(missingTechniqueNames, [], "ExerciseTechniqueCatalog.json 中有 \(missingTechniqueNames.count) 项已审名未命中图示")
    }

    private func legacyArtworkCrop(_ tile: Int) -> CGImage? {
        guard let atlas = UIImage(named: "SavedPlanExerciseAtlas")?.cgImage else {
            XCTFail("旧图集必须真实存在于App包中")
            return nil
        }
        let left = tile % 4 * atlas.width / 4, right = (tile % 4 + 1) * atlas.width / 4
        let top = tile / 4 * atlas.height / 2, bottom = (tile / 4 + 1) * atlas.height / 2
        return atlas.cropping(to: CGRect(x: left, y: top, width: right - left, height: bottom - top))
    }

    private func artworkPixels(_ image: CGImage?) -> Data? {
        guard let image else { return nil }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let rendered = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        XCTAssertTrue(rendered)
        return rendered ? Data(pixels) : nil
    }

    func testWeekShiftPreservesLocalWeekdayAcrossYearAndDST() {
        let zone = TimeZone(identifier: "America/New_York")!
        let state = TrainingDateSelection(now: TrainingLocalDate.date("2026-12-30", timeZone: zone)!, timeZone: zone)
        state.shiftWeek(by: 1)
        XCTAssertEqual(state.selectedLocalDay, "2027-01-06")
        state.shiftWeek(by: -1)
        XCTAssertEqual(state.selectedLocalDay, "2026-12-30")
        state.select(localDay: "2026-03-04")
        state.shiftWeek(by: 1)
        XCTAssertEqual(state.selectedLocalDay, "2026-03-11")
        state.refresh(now: state.today, timeZone: zone, reason: .returnFromDetail)
        XCTAssertEqual(state.selectedLocalDay, "2026-03-11")
    }

    func testWeekSwipeRequiresPredominantlyHorizontalDistance() {
        XCTAssertEqual(TrainingDateSelection.weekSwipeDirection(horizontal: -70, vertical: 10), 1)
        XCTAssertEqual(TrainingDateSelection.weekSwipeDirection(horizontal: 70, vertical: 10), -1)
        XCTAssertNil(TrainingDateSelection.weekSwipeDirection(horizontal: 30, vertical: 0))
        XCTAssertNil(TrainingDateSelection.weekSwipeDirection(horizontal: 70, vertical: 80))
    }

    func testLocalTodayRefreshKeepsHistoricalReturnAndProtectedInputButResetsOnForeground() {
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        let sydney = TimeZone(identifier: "Australia/Sydney")!
        let beforeMidnight = ISO8601DateFormatter().date(from: "2026-09-26T13:55:00Z")!
        let afterMidnight = ISO8601DateFormatter().date(from: "2026-09-26T14:05:00Z")!
        let state = TrainingDateSelection(now: beforeMidnight, timeZone: sydney)
        XCTAssertEqual(state.selectedLocalDay, "2026-09-26")
        state.select(localDay: "2026-09-21")
        let originalScroll = state.scrollRevision
        state.refresh(now: beforeMidnight, timeZone: sydney, reason: .returnFromDetail)
        XCTAssertEqual(state.selectedLocalDay, "2026-09-21")
        XCTAssertEqual(state.scrollRevision, originalScroll)
        state.refresh(now: afterMidnight, timeZone: sydney, reason: .dayOrTimeZoneChanged, isEditing: true)
        XCTAssertEqual(state.todayLocalDay, "2026-09-27")
        XCTAssertEqual(state.selectedLocalDay, "2026-09-21")
        state.refresh(now: afterMidnight, timeZone: sydney, reason: .foreground, hasActiveSession: true)
        XCTAssertEqual(state.selectedLocalDay, "2026-09-21")
        state.refresh(now: afterMidnight, timeZone: sydney, reason: .foreground)
        XCTAssertEqual(state.selectedLocalDay, "2026-09-27")
        XCTAssertGreaterThan(state.scrollRevision, originalScroll)
        state.refresh(now: afterMidnight, timeZone: shanghai, reason: .dayOrTimeZoneChanged)
        XCTAssertEqual(state.selectedLocalDay, "2026-09-26")
    }
}

final class TrainingMetricsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "zh_Hans_CN")
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    private func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 12,
        minute: Int = 0
    ) -> Date {
        calendar.date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        ))!
    }

    func testVolumeCountsOnlyCompletedWorkingSetsAndClampsInvalidValues() {
        let completed = SetLog(
            sessionID: UUID(),
            sessionExerciseID: UUID(),
            exerciseID: UUID(),
            setNumber: 1,
            targetWeight: 40,
            targetReps: 10,
            actualWeight: 40,
            actualReps: 10,
            isCompleted: true
        )
        let incomplete = SetLog(
            sessionID: completed.sessionID,
            sessionExerciseID: completed.sessionExerciseID,
            exerciseID: completed.exerciseID,
            setNumber: 2,
            targetWeight: 40,
            targetReps: 10,
            actualWeight: 40,
            actualReps: 10,
            isCompleted: false
        )
        let warmup = SetLog(
            sessionID: completed.sessionID,
            sessionExerciseID: completed.sessionExerciseID,
            exerciseID: completed.exerciseID,
            setNumber: 3,
            targetWeight: 20,
            targetReps: 10,
            actualWeight: 20,
            actualReps: 10,
            isWarmup: true,
            isCompleted: true
        )
        let invalid = SetLog(
            sessionID: completed.sessionID,
            sessionExerciseID: completed.sessionExerciseID,
            exerciseID: completed.exerciseID,
            setNumber: 4,
            targetWeight: 0,
            targetReps: 10,
            actualWeight: -20,
            actualReps: 10,
            isCompleted: true
        )

        XCTAssertEqual(TrainingMetrics.volume(for: [completed, incomplete, warmup, invalid]), 400)
    }

    func testLandmineReadsReviewedPerSideSetsAndTotalLastSetWithoutChangingLogs() {
        let exerciseID = UUID(uuidString: "8D516441-940A-4D6E-B340-13618516DA34")!
        let snapshotID = UUID(uuidString: "0378A70B-5A05-45C3-9984-20770FABBDAA")!
        let sessionID = UUID()
        let rows = [
            ("6920E5E7-3ED0-495F-9A5D-44708981BB0D", 8),
            ("611A381E-915C-4F82-88A6-C88EBA784CEA", 10),
            ("EE878DC3-46EE-4DB0-9BFF-2A4ADEB41D90", 10),
            ("FE56ABBF-4792-495F-8CDE-5A026EBBA5B0", 40)
        ]
        let logs = rows.enumerated().map { index, row in
            SetLog(id: UUID(uuidString: row.0)!, sessionID: sessionID, sessionExerciseID: snapshotID,
                exerciseID: exerciseID, setNumber: index + 1, targetWeight: 20, targetReps: row.1,
                actualWeight: 20, actualReps: row.1, isCompleted: true,
                actualWeightSide: .single, actualRepsSide: .single)
        }
        XCTAssertEqual(TrainingMetrics.volumeReading(for: logs), .init(amount: 1_920, needsReview: true))
        XCTAssertEqual(logs.map { TrainingMetrics.setVolume(for: $0, unit: .kilogram).amount }, [320, 400, 400, 800])
        XCTAssertNil(TrainingMetrics.confirmedRepetitionSide(for: logs[0]))
        XCTAssertEqual(TrainingMetrics.confirmedRepetitionSide(for: logs[3]), .bilateral)
        XCTAssertEqual(logs.map(\.actualReps), [8, 10, 10, 40])
        XCTAssertTrue(logs.allSatisfy { $0.actualWeight == 20 && $0.actualRepsSideRaw == "single" })

        logs[0].id = UUID()
        logs[3].isCompleted = false
        XCTAssertEqual(TrainingMetrics.volumeReading(for: logs), .init(amount: 960, needsReview: true))
        XCTAssertNil(TrainingMetrics.confirmedRepetitionSide(for: logs[3]))
    }

    func testUnknownHistoricalSidesKeepRawVolumeAndFlagOnlyUncertainSets() {
        let log = SetLog(sessionID: UUID(), sessionExerciseID: UUID(), exerciseID: UUID(), setNumber: 1,
            targetWeight: 20, targetReps: 8, actualWeight: 20, actualReps: 8, isCompleted: true)
        XCTAssertEqual(TrainingMetrics.volumeReading(for: [log]), .init(amount: 160))
        log.actualRepsSideRaw = nil
        XCTAssertEqual(log.actualRepsSide, .bilateral)
        XCTAssertEqual(TrainingMetrics.volumeReading(for: [log]), .init(amount: 160, needsReview: true))
        XCTAssertEqual(TrainingMetrics.volumeReading(for: [log], unit: .count), .init(amount: 8))
    }

    func testVolumeUnitsUseTheirOwnMeasurementRules() {
        XCTAssertEqual(ExerciseVolumeUnit.count.volume(weight: 99, reps: 40), 40)
        XCTAssertEqual(ExerciseVolumeUnit.meter.volume(weight: 500, reps: 2), 1_000)
        XCTAssertEqual(ExerciseVolumeUnit.kilogram.volume(weight: 20, reps: 5), 100)

        XCTAssertEqual(ExerciseVolumeUnit.count.volume(weight: -99, reps: -40), 0)
        XCTAssertEqual(ExerciseVolumeUnit.meter.volume(weight: -500, reps: 2), 0)
        XCTAssertEqual(ExerciseVolumeUnit.kilogram.volume(weight: 20, reps: -5), 0)
    }

    func testSecondVolumeUnitUsesRecordedSecondsWithoutMultiplyingLoad() {
        XCTAssertEqual(ExerciseVolumeUnit.second.volume(weight: 99, reps: 45), 45)
    }

    func testSecondVolumeUnitDescribesOneDurationInput() {
        XCTAssertEqual(ExerciseVolumeUnit.second.rawValue, "second")
        XCTAssertEqual(ExerciseVolumeUnit.second.title, "秒（时长）")
        XCTAssertEqual(ExerciseVolumeUnit.second.symbol, "秒")
        XCTAssertEqual(ExerciseVolumeUnit.second.inputTitle, "秒数")
        XCTAssertTrue(ExerciseVolumeUnit.second.recordsSingleAmount)
        XCTAssertFalse(ExerciseVolumeUnit.second.recordsNumericLoad)
        XCTAssertFalse(ExerciseVolumeUnit.second.usesMeasurementSide)
    }

    func testSecondVolumeSummaryCountsOnlyCompletedWorkingSeconds() {
        let sessionID = UUID()
        let snapshot = SessionExercise(
            sessionID: sessionID,
            exerciseID: UUID(),
            exerciseName: "平板支撑",
            order: 0,
            targetSets: 3,
            minReps: 45,
            maxReps: 45,
            targetWeight: 0,
            restSeconds: 60,
            volumeUnit: .second
        )
        let completed = SetLog(
            sessionID: sessionID,
            sessionExerciseID: snapshot.id,
            exerciseID: snapshot.exerciseID,
            setNumber: 1,
            targetWeight: 0,
            targetReps: 45,
            actualWeight: 99,
            actualReps: 45,
            isCompleted: true
        )
        let incomplete = SetLog(
            sessionID: sessionID,
            sessionExerciseID: snapshot.id,
            exerciseID: snapshot.exerciseID,
            setNumber: 2,
            targetWeight: 0,
            targetReps: 30,
            actualWeight: 0,
            actualReps: 30
        )
        let warmup = SetLog(
            sessionID: sessionID,
            sessionExerciseID: snapshot.id,
            exerciseID: snapshot.exerciseID,
            setNumber: 3,
            targetWeight: 0,
            targetReps: 15,
            actualWeight: 0,
            actualReps: 15,
            isWarmup: true,
            isCompleted: true
        )

        let summary = TrainingMetrics.volumeSummary(
            sessionExercises: [snapshot],
            setLogs: [completed, incomplete, warmup]
        )

        XCTAssertEqual(summary[.second], 45)
        XCTAssertNil(summary[.kilogram])
    }

    func testInvalidOrMissingStoredVolumeUnitFallsBackToKilogram() {
        let exercise = Exercise(name: "旧动作", muscleGroup: "背部", equipment: "器械")
        exercise.volumeUnitRaw = nil
        XCTAssertEqual(exercise.volumeUnit, .kilogram)

        exercise.volumeUnitRaw = "unsupported-unit"
        XCTAssertEqual(exercise.volumeUnit, .kilogram)

        let snapshot = SessionExercise(
            sessionID: UUID(),
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            order: 0,
            targetSets: 1,
            minReps: 8,
            maxReps: 8,
            targetWeight: 20,
            restSeconds: 60
        )
        snapshot.volumeUnitRaw = nil
        XCTAssertEqual(snapshot.volumeUnit, .kilogram)
    }

    func testMixedUnitTrendsKeepUnitsSeparateAndOverallIncludesOnlyKilograms() {
        let strength = Exercise(
            name: "深蹲",
            muscleGroup: "腿部",
            equipment: "杠铃",
            volumeUnit: .kilogram
        )
        let run = Exercise(
            name: "折返跑",
            muscleGroup: "有氧",
            equipment: "无",
            volumeUnit: .meter
        )
        let jump = Exercise(
            name: "开合跳",
            muscleGroup: "有氧",
            equipment: "无",
            volumeUnit: .count
        )
        let session = WorkoutSession(
            templateName: "混合训练",
            plannedDate: date(2026, 8, 5),
            startedAt: date(2026, 8, 5),
            completedAt: date(2026, 8, 5, hour: 13),
            status: .completed
        )
        let strengthSnapshot = SessionExercise(
            sessionID: session.id,
            exerciseID: strength.id,
            exerciseName: strength.name,
            order: 0,
            targetSets: 1,
            minReps: 5,
            maxReps: 5,
            targetWeight: 20,
            restSeconds: 90,
            volumeUnit: .kilogram
        )
        let runSnapshot = SessionExercise(
            sessionID: session.id,
            exerciseID: run.id,
            exerciseName: run.name,
            order: 1,
            targetSets: 1,
            minReps: 2,
            maxReps: 2,
            targetWeight: 500,
            restSeconds: 60,
            volumeUnit: .meter
        )
        let jumpSnapshot = SessionExercise(
            sessionID: session.id,
            exerciseID: jump.id,
            exerciseName: jump.name,
            order: 2,
            targetSets: 1,
            minReps: 40,
            maxReps: 40,
            targetWeight: 0,
            restSeconds: 30,
            volumeUnit: .count
        )
        let logs = [
            SetLog(
                sessionID: session.id,
                sessionExerciseID: strengthSnapshot.id,
                exerciseID: strength.id,
                setNumber: 1,
                targetWeight: 20,
                targetReps: 5,
                actualWeight: 20,
                actualReps: 5,
                isCompleted: true
            ),
            SetLog(
                sessionID: session.id,
                sessionExerciseID: runSnapshot.id,
                exerciseID: run.id,
                setNumber: 1,
                targetWeight: 500,
                targetReps: 2,
                actualWeight: 500,
                actualReps: 2,
                isCompleted: true
            ),
            SetLog(
                sessionID: session.id,
                sessionExerciseID: jumpSnapshot.id,
                exerciseID: jump.id,
                setNumber: 1,
                targetWeight: 0,
                targetReps: 40,
                actualWeight: 0,
                actualReps: 40,
                isCompleted: true
            )
        ]

        let trends = TrainingMetrics.volumeTrends(
            calendar: calendar,
            sessions: [session],
            sessionExercises: [strengthSnapshot, runSnapshot, jumpSnapshot],
            exercises: [strength, run, jump],
            setLogs: logs
        )

        XCTAssertEqual(trends.overall.map(\.volume), [100])
        XCTAssertEqual(trends.exercises.first(where: { $0.unit == .kilogram })?.totalVolume, 100)
        XCTAssertEqual(trends.exercises.first(where: { $0.unit == .meter })?.totalVolume, 1_000)
        XCTAssertEqual(trends.exercises.first(where: { $0.unit == .count })?.totalVolume, 40)
    }

    func testVolumeTotalsUseSnapshotUnitsAndIgnoreWarmupIncompleteAndOrphanLogs() {
        let session = WorkoutSession(
            templateName: "混合训练",
            plannedDate: date(2026, 8, 8),
            startedAt: date(2026, 8, 8),
            completedAt: date(2026, 8, 8, hour: 13),
            status: .completed
        )
        let strength = SessionExercise(
            sessionID: session.id,
            exerciseID: UUID(),
            exerciseName: "深蹲",
            order: 0,
            targetSets: 1,
            minReps: 5,
            maxReps: 5,
            targetWeight: 20,
            restSeconds: 90,
            volumeUnit: .kilogram
        )
        let run = SessionExercise(
            sessionID: session.id,
            exerciseID: UUID(),
            exerciseName: "跑步",
            order: 1,
            targetSets: 1,
            minReps: 2,
            maxReps: 2,
            targetWeight: 500,
            restSeconds: 60,
            volumeUnit: .meter
        )
        let jump = SessionExercise(
            sessionID: session.id,
            exerciseID: UUID(),
            exerciseName: "开合跳",
            order: 2,
            targetSets: 1,
            minReps: 40,
            maxReps: 40,
            targetWeight: 0,
            restSeconds: 30,
            volumeUnit: .count
        )
        let logs = [
            SetLog(
                sessionID: session.id, sessionExerciseID: strength.id, exerciseID: strength.exerciseID,
                setNumber: 1, targetWeight: 20, targetReps: 5, actualWeight: 20, actualReps: 5,
                isCompleted: true
            ),
            SetLog(
                sessionID: session.id, sessionExerciseID: run.id, exerciseID: run.exerciseID,
                setNumber: 1, targetWeight: 500, targetReps: 2, actualWeight: 500, actualReps: 2,
                isCompleted: true
            ),
            SetLog(
                sessionID: session.id, sessionExerciseID: jump.id, exerciseID: jump.exerciseID,
                setNumber: 1, targetWeight: 0, targetReps: 40, actualWeight: 0, actualReps: 40,
                isCompleted: true
            ),
            SetLog(
                sessionID: session.id, sessionExerciseID: run.id, exerciseID: run.exerciseID,
                setNumber: 2, targetWeight: 500, targetReps: 2, actualWeight: 500, actualReps: 2,
                isWarmup: true, isCompleted: true
            ),
            SetLog(
                sessionID: session.id, sessionExerciseID: jump.id, exerciseID: jump.exerciseID,
                setNumber: 2, targetWeight: 0, targetReps: 30, actualWeight: 0, actualReps: 30,
                isCompleted: false
            ),
            SetLog(
                sessionID: session.id, sessionExerciseID: UUID(), exerciseID: UUID(),
                setNumber: 1, targetWeight: 999, targetReps: 999, actualWeight: 999, actualReps: 999,
                isCompleted: true
            )
        ]

        let totals = TrainingMetrics.volumeTotals(
            for: logs,
            sessionExercises: [strength, run, jump]
        )

        XCTAssertEqual(totals[.kilogram], 100)
        XCTAssertEqual(totals[.meter], 1_000)
        XCTAssertEqual(totals[.count], 40)
    }

    func testTrendKeepsHistoricalSnapshotUnitAfterCatalogUnitChanges() {
        let exercise = Exercise(
            name: "折返跑",
            muscleGroup: "有氧",
            equipment: "无",
            volumeUnit: .count
        )
        let session = WorkoutSession(
            templateName: "有氧",
            plannedDate: date(2026, 8, 9),
            startedAt: date(2026, 8, 9),
            completedAt: date(2026, 8, 9, hour: 13),
            status: .completed
        )
        let snapshot = SessionExercise(
            sessionID: session.id,
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            order: 0,
            targetSets: 1,
            minReps: 2,
            maxReps: 2,
            targetWeight: 500,
            restSeconds: 60,
            volumeUnit: .meter
        )
        let log = SetLog(
            sessionID: session.id,
            sessionExerciseID: snapshot.id,
            exerciseID: exercise.id,
            setNumber: 1,
            targetWeight: 500,
            targetReps: 2,
            actualWeight: 500,
            actualReps: 2,
            isCompleted: true
        )

        let trends = TrainingMetrics.volumeTrends(
            calendar: calendar,
            sessions: [session],
            sessionExercises: [snapshot],
            exercises: [exercise],
            setLogs: [log]
        )

        XCTAssertTrue(trends.overall.isEmpty)
        XCTAssertEqual(trends.exercises.count, 1)
        XCTAssertEqual(trends.exercises.first?.unit, .meter)
        XCTAssertEqual(trends.exercises.first?.totalVolume, 1_000)
    }

    func testEstimatedOneRepMaxUsesEpleyFormula() {
        XCTAssertEqual(
            TrainingMetrics.estimatedOneRepMax(weight: 100, reps: 6),
            120,
            accuracy: 0.001
        )
    }

    func testVolumeTrendsUseExerciseSnapshotWhenSyncedExerciseIdentifierChanged() {
        let sourceExerciseID = UUID()
        let currentExercise = Exercise(
            name: "MTS 下斜卧推",
            muscleGroup: "胸部",
            equipment: "MTS 器械"
        )
        let session = WorkoutSession(
            templateName: "胸部训练",
            plannedDate: date(2026, 7, 1),
            startedAt: date(2026, 7, 1),
            completedAt: date(2026, 7, 1, hour: 13),
            status: .completed
        )
        let snapshot = SessionExercise(
            sessionID: session.id,
            exerciseID: sourceExerciseID,
            exerciseName: "MTS 下斜卧推",
            order: 0,
            targetSets: 2,
            minReps: 10,
            maxReps: 15,
            targetWeight: 25,
            restSeconds: 90,
            muscleGroup: "胸部"
        )
        let logs = [
            SetLog(
                sessionID: session.id,
                sessionExerciseID: snapshot.id,
                exerciseID: sourceExerciseID,
                setNumber: 1,
                targetWeight: 25,
                targetReps: 15,
                actualWeight: 25,
                actualReps: 15,
                isCompleted: true
            ),
            SetLog(
                sessionID: session.id,
                sessionExerciseID: snapshot.id,
                exerciseID: sourceExerciseID,
                setNumber: 2,
                targetWeight: 20,
                targetReps: 15,
                actualWeight: 20,
                actualReps: 15,
                isCompleted: true
            )
        ]

        let trends = TrainingMetrics.volumeTrends(
            calendar: calendar,
            sessions: [session],
            sessionExercises: [snapshot],
            exercises: [currentExercise],
            setLogs: logs
        )

        XCTAssertEqual(trends.overall.count, 1)
        XCTAssertEqual(trends.overall.first?.volume, 675)
        XCTAssertEqual(trends.overall.first?.completedSets, 2)
        XCTAssertEqual(trends.exercises.count, 1)
        XCTAssertEqual(trends.exercises.first?.name, "MTS 下斜卧推")
        XCTAssertEqual(trends.exercises.first?.points.count, 1)
        XCTAssertEqual(trends.exercises.first?.totalVolume, 675)
        XCTAssertEqual(trends.exercises.first?.sessionCount, 1)
    }

    func testVolumeTrendsExcludeIncompleteSessionsAndSets() {
        let exercise = Exercise(name: "杠铃卧推", muscleGroup: "胸部", equipment: "杠铃")
        let completedSession = WorkoutSession(
            templateName: "完成训练",
            plannedDate: date(2026, 7, 2),
            startedAt: date(2026, 7, 2),
            completedAt: date(2026, 7, 2, hour: 13),
            status: .completed
        )
        let activeSession = WorkoutSession(
            templateName: "进行中训练",
            plannedDate: date(2026, 7, 3),
            startedAt: date(2026, 7, 3),
            status: .inProgress
        )
        let snapshot = SessionExercise(
            sessionID: completedSession.id,
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            order: 0,
            targetSets: 2,
            minReps: 8,
            maxReps: 12,
            targetWeight: 50,
            restSeconds: 90,
            muscleGroup: exercise.muscleGroup
        )
        let completed = SetLog(
            sessionID: completedSession.id,
            sessionExerciseID: snapshot.id,
            exerciseID: exercise.id,
            setNumber: 1,
            targetWeight: 50,
            targetReps: 10,
            actualWeight: 50,
            actualReps: 10,
            isCompleted: true
        )
        let unchecked = SetLog(
            sessionID: completedSession.id,
            sessionExerciseID: snapshot.id,
            exerciseID: exercise.id,
            setNumber: 2,
            targetWeight: 50,
            targetReps: 10,
            actualWeight: 50,
            actualReps: 10,
            isCompleted: false
        )
        let activeLog = SetLog(
            sessionID: activeSession.id,
            sessionExerciseID: snapshot.id,
            exerciseID: exercise.id,
            setNumber: 1,
            targetWeight: 100,
            targetReps: 10,
            actualWeight: 100,
            actualReps: 10,
            isCompleted: true
        )
        let warmupLog = SetLog(
            sessionID: completedSession.id,
            sessionExerciseID: snapshot.id,
            exerciseID: exercise.id,
            setNumber: 3,
            targetWeight: 25,
            targetReps: 10,
            actualWeight: 25,
            actualReps: 10,
            isWarmup: true,
            isCompleted: true
        )

        let trends = TrainingMetrics.volumeTrends(
            calendar: calendar,
            sessions: [completedSession, activeSession],
            sessionExercises: [snapshot],
            exercises: [exercise],
            setLogs: [completed, unchecked, activeLog, warmupLog]
        )

        XCTAssertEqual(trends.overall.map(\.volume), [500])
        XCTAssertEqual(trends.overall.map(\.completedSets), [1])
        XCTAssertEqual(trends.exercises.first?.totalVolume, 500)
    }

    func testVolumeRejectsNonFiniteAndOverflowingInputs() {
        XCTAssertEqual(ExerciseVolumeUnit.kilogram.volume(weight: .infinity, reps: 10), 0)
        XCTAssertEqual(ExerciseVolumeUnit.meter.volume(weight: .nan, reps: 10), 0)
        XCTAssertEqual(
            ExerciseVolumeUnit.kilogram.volume(
                weight: Double.greatestFiniteMagnitude,
                reps: 2
            ),
            0
        )

        let invalidLog = SetLog(
            sessionID: UUID(),
            sessionExerciseID: UUID(),
            exerciseID: UUID(),
            setNumber: 1,
            targetWeight: 0,
            targetReps: 10,
            actualWeight: .infinity,
            actualReps: 10,
            isCompleted: true
        )
        XCTAssertEqual(TrainingMetrics.volume(for: [invalidLog]), 0)

        let largeFiniteLog = SetLog(
            sessionID: UUID(),
            sessionExerciseID: UUID(),
            exerciseID: UUID(),
            setNumber: 2,
            targetWeight: 0,
            targetReps: 1,
            actualWeight: Double.greatestFiniteMagnitude * 0.75,
            actualReps: 1,
            isCompleted: true
        )
        let saturatedTotal = TrainingMetrics.volume(for: [largeFiniteLog, largeFiniteLog])
        XCTAssertTrue(saturatedTotal.isFinite)
        XCTAssertEqual(saturatedTotal, largeFiniteLog.actualWeight)
    }

    func testVolumeTrendsAggregateMultipleSessionsOnTheSameCalendarDay() {
        let exercise = Exercise(name: "杠铃深蹲", muscleGroup: "腿部", equipment: "杠铃")
        let firstSession = WorkoutSession(
            templateName: "上午腿部",
            plannedDate: date(2026, 8, 6, hour: 9),
            startedAt: date(2026, 8, 6, hour: 9),
            completedAt: date(2026, 8, 6, hour: 10),
            status: .completed
        )
        let secondSession = WorkoutSession(
            templateName: "晚上腿部",
            plannedDate: date(2026, 8, 6, hour: 20),
            startedAt: date(2026, 8, 6, hour: 20),
            completedAt: date(2026, 8, 6, hour: 21),
            status: .completed
        )
        let firstSnapshot = SessionExercise(
            sessionID: firstSession.id,
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            order: 0,
            targetSets: 1,
            minReps: 5,
            maxReps: 5,
            targetWeight: 20,
            restSeconds: 90
        )
        let secondSnapshot = SessionExercise(
            sessionID: secondSession.id,
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            order: 0,
            targetSets: 1,
            minReps: 4,
            maxReps: 4,
            targetWeight: 30,
            restSeconds: 90
        )
        let logs = [
            SetLog(
                sessionID: firstSession.id,
                sessionExerciseID: firstSnapshot.id,
                exerciseID: exercise.id,
                setNumber: 1,
                targetWeight: 20,
                targetReps: 5,
                actualWeight: 20,
                actualReps: 5,
                isCompleted: true
            ),
            SetLog(
                sessionID: secondSession.id,
                sessionExerciseID: secondSnapshot.id,
                exerciseID: exercise.id,
                setNumber: 1,
                targetWeight: 30,
                targetReps: 4,
                actualWeight: 30,
                actualReps: 4,
                isCompleted: true
            )
        ]

        let trends = TrainingMetrics.volumeTrends(
            calendar: calendar,
            sessions: [firstSession, secondSession],
            sessionExercises: [firstSnapshot, secondSnapshot],
            exercises: [exercise],
            setLogs: logs
        )

        XCTAssertEqual(trends.overall.count, 1)
        XCTAssertEqual(trends.overall.first?.date, date(2026, 8, 6, hour: 0))
        XCTAssertEqual(trends.overall.first?.volume, 220)
        XCTAssertEqual(trends.overall.first?.completedSets, 2)
        XCTAssertEqual(trends.overall.first?.sessionCount, 2)
    }

    func testRecentOverallVolumeUsesLatestSixActualDaysAndExcludesFuture() {
        let exercise = Exercise(name: "测试深蹲", muscleGroup: "腿部", equipment: "杠铃")
        var sessions: [WorkoutSession] = []
        var snapshots: [SessionExercise] = []
        var logs: [SetLog] = []

        for day in 1...9 {
            let session = WorkoutSession(
                templateName: "第 \(day) 日",
                plannedDate: date(2026, 8, day),
                startedAt: date(2026, 8, day),
                completedAt: date(2026, 8, day, hour: 13),
                status: .completed
            )
            let snapshot = SessionExercise(
                sessionID: session.id,
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                order: 0,
                targetSets: 1,
                minReps: 10,
                maxReps: 10,
                targetWeight: Double(day * 10),
                restSeconds: 90
            )
            let log = SetLog(
                sessionID: session.id,
                sessionExerciseID: snapshot.id,
                exerciseID: exercise.id,
                setNumber: 1,
                targetWeight: Double(day * 10),
                targetReps: 10,
                actualWeight: Double(day * 10),
                actualReps: 10,
                isCompleted: true
            )
            sessions.append(session)
            snapshots.append(snapshot)
            logs.append(log)
        }

        let points = TrainingMetrics.recentOverallVolumePoints(
            through: date(2026, 8, 8, hour: 23),
            limit: 6,
            calendar: calendar,
            sessions: sessions,
            sessionExercises: snapshots,
            exercises: [exercise],
            setLogs: logs
        )

        XCTAssertEqual(points.map(\.date), (3...8).map { date(2026, 8, $0, hour: 0) })
        XCTAssertEqual(points.map(\.volume), [300, 400, 500, 600, 700, 800])
        XCTAssertTrue(
            TrainingMetrics.recentOverallVolumePoints(
                through: date(2026, 8, 8),
                limit: 0,
                calendar: calendar,
                sessions: sessions,
                sessionExercises: snapshots,
                exercises: [exercise],
                setLogs: logs
            ).isEmpty
        )
    }

    func testVolumeTrendDayBucketsRespectInjectedDSTCalendar() throws {
        var losAngeles = Calendar(identifier: .gregorian)
        losAngeles.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let formatter = ISO8601DateFormatter()
        let beforeMidnight = try XCTUnwrap(formatter.date(from: "2026-03-08T07:30:00Z"))
        let afterMidnight = try XCTUnwrap(formatter.date(from: "2026-03-08T08:30:00Z"))
        let exercise = Exercise(name: "深蹲", muscleGroup: "腿部", equipment: "杠铃")
        let sessions = [beforeMidnight, afterMidnight].enumerated().map { index, startedAt in
            WorkoutSession(
                templateName: "跨日 \(index)",
                plannedDate: startedAt,
                startedAt: startedAt,
                completedAt: startedAt.addingTimeInterval(1_800),
                status: .completed
            )
        }
        let snapshots = sessions.map { session in
            SessionExercise(
                sessionID: session.id,
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                order: 0,
                targetSets: 1,
                minReps: 10,
                maxReps: 10,
                targetWeight: 10,
                restSeconds: 90
            )
        }
        let logs = zip(sessions, snapshots).map { pair in
            let (session, snapshot) = pair
            return SetLog(
                sessionID: session.id,
                sessionExerciseID: snapshot.id,
                exerciseID: exercise.id,
                setNumber: 1,
                targetWeight: 10,
                targetReps: 10,
                actualWeight: 10,
                actualReps: 10,
                isCompleted: true
            )
        }

        let points = TrainingMetrics.volumeTrends(
            calendar: losAngeles,
            sessions: sessions,
            sessionExercises: snapshots,
            exercises: [exercise],
            setLogs: logs
        ).overall

        XCTAssertEqual(points.count, 2)
        XCTAssertEqual(points[0].date, losAngeles.startOfDay(for: beforeMidnight))
        XCTAssertEqual(points[1].date, losAngeles.startOfDay(for: afterMidnight))
    }

    func testCompactDayMonthLabelUsesDayThenEnglishMonth() {
        XCTAssertEqual(date(2026, 8, 2).compactDayMonthLabel, "2/Aug")
        XCTAssertEqual(date(2026, 12, 31).compactDayMonthLabel, "31/Dec")
    }

    func testProgressionIncreasesWhenAllSetsReachTopWithReserve() {
        let result = TrainingMetrics.progression(
            completedReps: [12, 12, 12],
            minimumReps: 8,
            maximumReps: 12,
            rirValues: [2, 2, 3]
        )

        XCTAssertEqual(result, .increase(percent: 0.025))
    }

    func testProgressionReducesWhenMinimumIsMissed() {
        let result = TrainingMetrics.progression(
            completedReps: [8, 7, 6],
            minimumReps: 8,
            maximumReps: 12,
            rirValues: [1, 1, 0]
        )

        XCTAssertEqual(result, .reduce)
    }

    func testProgressionDoesNotIncreaseWhenRIRIsMissing() {
        let result = TrainingMetrics.progression(
            completedReps: [12, 12, 12, 12],
            minimumReps: 10,
            maximumReps: 12,
            rirValues: []
        )

        XCTAssertEqual(result, .maintain)
    }

    func testCuttingAssessmentMaintainsVolumeWithoutCompleteRIR() {
        let assessment = TrainingMetrics.progressionAssessment(
            weights: [40, 45, 50, 55],
            completedReps: [12, 12, 12, 12],
            minimumReps: 10,
            maximumReps: 15,
            rirValues: [nil, nil, nil, nil],
            previousVolume: 2_200,
            goalMode: .cuttingVolume
        )

        XCTAssertEqual(assessment.recommendation, .maintain)
        XCTAssertFalse(assessment.hasCompleteRIR)
        XCTAssertTrue(assessment.detail.contains("沿用工作重量与组数"))
        XCTAssertFalse(assessment.detail.contains("RIR"))
        XCTAssertEqual(assessment.currentVolume, 2_280)
    }

    func testCuttingAssessmentOnlyAllowsMicroLoadAfterVolumeAndReserveAreConfirmed() {
        let assessment = TrainingMetrics.progressionAssessment(
            weights: [40, 40, 40, 40],
            completedReps: [15, 15, 15, 15],
            minimumReps: 10,
            maximumReps: 15,
            rirValues: [3, 3, 4, 3],
            previousVolume: 2_350,
            goalMode: .cuttingVolume
        )

        XCTAssertEqual(assessment.recommendation, .increase(percent: 0.025))
        XCTAssertTrue(assessment.title.contains("组数不减"))
    }

    func testWorkingWeightUsesRepWeightedAverageInsteadOfHeaviestSet() {
        let result = TrainingMetrics.workingWeight(
            weights: [40, 45, 50, 55],
            reps: [12, 12, 12, 12]
        )

        XCTAssertEqual(result, 47.5)
    }

    func testWeeklyProgressUsesCalendarWeekAndCompletedWorkingSets() {
        let first = WorkoutSession(
            templateName: "胸部",
            plannedDate: date(2026, 7, 14),
            startedAt: date(2026, 7, 14, hour: 9),
            completedAt: date(2026, 7, 14, hour: 9, minute: 45),
            status: .completed
        )
        let second = WorkoutSession(
            templateName: "背部",
            plannedDate: date(2026, 7, 15),
            startedAt: date(2026, 7, 15, hour: 10),
            completedAt: date(2026, 7, 15, hour: 10, minute: 30),
            status: .completed
        )
        let previous = WorkoutSession(
            templateName: "上周训练",
            plannedDate: date(2026, 7, 7),
            startedAt: date(2026, 7, 7, hour: 9),
            completedAt: date(2026, 7, 7, hour: 10),
            status: .completed
        )
        let workingSet = SetLog(
            sessionID: first.id,
            sessionExerciseID: UUID(),
            exerciseID: UUID(),
            setNumber: 1,
            targetWeight: 50,
            targetReps: 10,
            actualWeight: 50,
            actualReps: 10,
            isCompleted: true
        )
        let secondWorkingSet = SetLog(
            sessionID: second.id,
            sessionExerciseID: UUID(),
            exerciseID: UUID(),
            setNumber: 1,
            targetWeight: 40,
            targetReps: 10,
            actualWeight: 40,
            actualReps: 10,
            isCompleted: true
        )
        let warmup = SetLog(
            sessionID: first.id,
            sessionExerciseID: UUID(),
            exerciseID: UUID(),
            setNumber: 0,
            targetWeight: 20,
            targetReps: 10,
            actualWeight: 20,
            actualReps: 10,
            isWarmup: true,
            isCompleted: true
        )
        let previousSet = SetLog(
            sessionID: previous.id,
            sessionExerciseID: UUID(),
            exerciseID: UUID(),
            setNumber: 1,
            targetWeight: 100,
            targetReps: 10,
            actualWeight: 100,
            actualReps: 10,
            isCompleted: true
        )
        let schedules = [
            ScheduledWorkout(
                templateID: UUID(),
                templateName: "胸部",
                plannedDate: date(2026, 7, 14),
                status: .completed
            ),
            ScheduledWorkout(
                templateID: UUID(),
                templateName: "腿部",
                plannedDate: date(2026, 7, 17),
                status: .planned
            ),
            ScheduledWorkout(
                templateID: UUID(),
                templateName: "休息",
                plannedDate: date(2026, 7, 16),
                status: .skipped
            )
        ]

        let summary = TrainingMetrics.progressSummary(
            period: .week,
            now: date(2026, 7, 15, hour: 18),
            calendar: calendar,
            schedules: schedules,
            sessions: [first, second, previous],
            setLogs: [workingSet, secondWorkingSet, warmup, previousSet]
        )

        XCTAssertEqual(summary.interval.start, date(2026, 7, 13, hour: 0))
        XCTAssertEqual(summary.completedSessions, 2)
        XCTAssertEqual(summary.plannedWorkouts, 2)
        XCTAssertEqual(summary.targetWorkouts, 2)
        XCTAssertEqual(summary.completionProgress, 1)
        XCTAssertEqual(summary.workingSets, 2)
        XCTAssertEqual(summary.volume, 900)
        XCTAssertEqual(summary.activeMinutes, 75)
        XCTAssertEqual(summary.previousVolume, 1_000)
        XCTAssertEqual(summary.volumeChangePercent ?? 0, -10, accuracy: 0.001)
        XCTAssertEqual(summary.buckets.map(\.label), ["一", "二", "三", "四", "五", "六", "日"])
        XCTAssertEqual(summary.buckets[1].volume, 500)
        XCTAssertEqual(summary.buckets[2].volume, 400)
    }

    func testMonthlyProgressUsesNaturalWeekBucketsAndExcludesAdjacentMonths() {
        let julyFirst = WorkoutSession(
            templateName: "月初",
            plannedDate: date(2026, 7, 1),
            startedAt: date(2026, 7, 1),
            completedAt: date(2026, 7, 1, hour: 13),
            status: .completed
        )
        let julyLast = WorkoutSession(
            templateName: "月末",
            plannedDate: date(2026, 7, 30),
            startedAt: date(2026, 7, 30),
            completedAt: date(2026, 7, 30, hour: 13),
            status: .completed
        )
        let june = WorkoutSession(
            templateName: "六月",
            plannedDate: date(2026, 6, 30),
            startedAt: date(2026, 6, 30),
            completedAt: date(2026, 6, 30, hour: 13),
            status: .completed
        )
        let august = WorkoutSession(
            templateName: "八月",
            plannedDate: date(2026, 8, 1),
            startedAt: date(2026, 8, 1),
            completedAt: date(2026, 8, 1, hour: 13),
            status: .completed
        )
        let logs = [
            completedSet(for: julyFirst, weight: 50),
            completedSet(for: julyLast, weight: 60),
            completedSet(for: june, weight: 100),
            completedSet(for: august, weight: 200)
        ]

        let summary = TrainingMetrics.progressSummary(
            period: .month,
            now: date(2026, 7, 31, hour: 18),
            calendar: calendar,
            schedules: [],
            sessions: [julyFirst, julyLast, june, august],
            setLogs: logs
        )

        XCTAssertEqual(summary.completedSessions, 2)
        XCTAssertEqual(summary.targetWorkouts, 0)
        XCTAssertEqual(summary.completionProgress, 0)
        XCTAssertEqual(summary.volume, 1_100)
        XCTAssertEqual(summary.previousVolume, 1_000)
        XCTAssertEqual(summary.volumeChangePercent ?? 0, 10, accuracy: 0.001)
        XCTAssertEqual(summary.buckets.map(\.label), ["6/29", "7/6", "7/13", "7/20", "7/27"])
        XCTAssertEqual(summary.buckets.first?.volume, 500)
        XCTAssertEqual(summary.buckets.last?.volume, 600)
    }


    func testExerciseGlyphsCoverCurrentLibraryAndUseSpecificMovementFamilies() {
        let library: [(name: String, group: String, equipment: String)] = [
            ("站姿提踵", "小腿", "器械"),
            ("三头下压", "手臂", "龙门架"),
            ("三头下压机", "手臂", "器械"),
            ("哑铃弯举", "手臂", "哑铃"),
            ("绳索下压", "手臂", "龙门架"),
            ("举腿", "核心", "自重"),
            ("绳索卷腹", "核心", "龙门架"),
            ("绳索躯干旋转", "核心", "龙门架"),
            ("三角肌训练机", "肩部", "器械"),
            ("史密斯肩推", "肩部", "史密斯机"),
            ("哑铃侧平举", "肩部", "哑铃"),
            ("器械肩推", "肩部", "器械"),
            ("坐姿哑铃侧平举", "肩部", "哑铃"),
            ("坐姿推举", "肩部", "哑铃"),
            ("坐姿肩推", "肩部", "哑铃"),
            ("火箭推", "肩部", "杠铃"),
            ("站姿哑铃肩推", "肩部", "哑铃"),
            ("绳索侧平举", "肩部", "龙门架"),
            ("绳索反向飞鸟", "肩部", "龙门架"),
            ("面拉", "肩部", "龙门架"),
            ("MTS 划船", "背部", "MTS 器械"),
            ("上背下拉机", "背部", "器械"),
            ("上背划船机", "背部", "器械"),
            ("坐姿划船", "背部", "器械"),
            ("引体向上", "背部", "自重"),
            ("杠铃划船", "背部", "杠铃"),
            ("窄握下拉", "背部", "器械"),
            ("颈后下拉", "背部", "器械"),
            ("高位下拉", "背部", "器械"),
            ("MTS 下斜卧推", "胸部", "MTS 器械"),
            ("上斜卧推", "胸部", "杠铃"),
            ("上斜哑铃卧推", "胸部", "哑铃"),
            ("史密斯上斜卧推", "胸部", "史密斯机"),
            ("史密斯卧推", "胸部", "史密斯机"),
            ("器械上斜卧推", "胸部", "器械"),
            ("器械下斜卧推", "胸部", "器械"),
            ("坐姿上斜推胸机", "胸部", "器械"),
            ("坐姿下斜推胸机", "胸部", "器械"),
            ("坐姿推胸机", "胸部", "器械"),
            ("坐姿飞鸟", "胸部", "器械"),
            ("杠铃卧推", "胸部", "杠铃"),
            ("站姿绳索夹胸", "胸部", "龙门架"),
            ("绳索夹胸", "胸部", "龙门架"),
            ("V 型深蹲", "腿部", "器械"),
            ("严格深蹲", "腿部", "杠铃"),
            ("单腿钟摆推举", "腿部", "器械"),
            ("哑铃行走弓步", "腿部", "哑铃"),
            ("深蹲", "腿部", "杠铃"),
            ("站姿髋推", "腿部", "器械"),
            ("罗马尼亚硬拉", "腿部", "杠铃"),
            ("腿举", "腿部", "器械"),
            ("腿弯举", "腿部", "器械"),
            ("臀推", "腿部", "杠铃"),
            ("钟摆深蹲", "腿部", "器械"),
            ("高翻", "腿部", "杠铃")
        ]

        let resolved = library.map {
            ExerciseGlyphKind.resolve(name: $0.name, muscleGroup: $0.group, equipment: $0.equipment)
        }
        XCTAssertEqual(resolved.count, 55)
        XCTAssertFalse(resolved.contains(.general))

        let categories = library.map {
            ExerciseMuscleTaxonomy.category(name: $0.name, muscleGroup: $0.group)
        }
        let majorCounts = Dictionary(grouping: categories, by: \.majorGroup).mapValues(\.count)
        XCTAssertEqual(majorCounts["胸部"], 14)
        XCTAssertEqual(majorCounts["背部"], 9)
        XCTAssertEqual(majorCounts["肩部"], 12)
        XCTAssertEqual(majorCounts["手臂"], 4)
        XCTAssertEqual(majorCounts["腿部"], 13)
        XCTAssertEqual(majorCounts["核心"], 3)

        let backMinorCounts = Dictionary(
            grouping: categories.filter { $0.majorGroup == "背部" },
            by: \.minorGroup
        ).mapValues(\.count)
        XCTAssertEqual(backMinorCounts["上背"], 2)
        XCTAssertEqual(backMinorCounts["中背"], 3)
        XCTAssertEqual(backMinorCounts["背阔肌"], 4)

        let chestMinorCounts = Dictionary(
            grouping: categories.filter { $0.majorGroup == "胸部" },
            by: \.minorGroup
        ).mapValues(\.count)
        XCTAssertEqual(chestMinorCounts["上胸"], 5)
        XCTAssertEqual(chestMinorCounts["中胸"], 6)
        XCTAssertEqual(chestMinorCounts["下胸"], 3)

        XCTAssertEqual(
            ExerciseGlyphKind.resolve(name: "杠铃卧推", muscleGroup: "胸部", equipment: "杠铃"),
            .chestPress
        )
        XCTAssertEqual(
            ExerciseGlyphKind.resolve(name: "坐姿飞鸟", muscleGroup: "胸部", equipment: "器械"),
            .chestFly
        )
        XCTAssertEqual(
            ExerciseGlyphKind.resolve(name: "高位下拉", muscleGroup: "背部", equipment: "器械"),
            .verticalPull
        )
        XCTAssertEqual(
            ExerciseGlyphKind.resolve(name: "坐姿划船", muscleGroup: "背部", equipment: "器械"),
            .row
        )
        XCTAssertEqual(
            ExerciseGlyphKind.resolve(name: "罗马尼亚硬拉", muscleGroup: "腿部", equipment: "杠铃"),
            .hinge
        )
        XCTAssertEqual(
            ExerciseGlyphKind.resolve(name: "腿弯举", muscleGroup: "腿部", equipment: "器械"),
            .legCurl
        )
        XCTAssertEqual(
            ExerciseGlyphKind.resolve(name: "高翻", muscleGroup: "腿部", equipment: "杠铃"),
            .olympicLift
        )
        XCTAssertEqual(
            ExerciseGlyphKind.resolve(name: "绳索躯干旋转", muscleGroup: "核心", equipment: "龙门架"),
            .rotation
        )
    }

    func testExerciseMuscleTaxonomyBuildsLinkedMajorAndMinorGroups() {
        let samples: [(String, String, ExerciseMuscleCategory)] = [
            ("上斜哑铃卧推", "胸部", .init(majorGroup: "胸部", minorGroup: "上胸")),
            ("杠铃卧推", "胸部", .init(majorGroup: "胸部", minorGroup: "中胸")),
            ("MTS 下斜卧推", "胸部", .init(majorGroup: "胸部", minorGroup: "下胸")),
            ("上背划船机", "背部", .init(majorGroup: "背部", minorGroup: "上背")),
            ("坐姿划船", "背部", .init(majorGroup: "背部", minorGroup: "中背")),
            ("高位下拉", "背部", .init(majorGroup: "背部", minorGroup: "背阔肌")),
            ("引体向上", "背部", .init(majorGroup: "背部", minorGroup: "背阔肌")),
            ("史密斯肩推", "肩部", .init(majorGroup: "肩部", minorGroup: "前束")),
            ("哑铃侧平举", "肩部", .init(majorGroup: "肩部", minorGroup: "中束")),
            ("面拉", "肩部", .init(majorGroup: "肩部", minorGroup: "后束")),
            ("哑铃弯举", "手臂", .init(majorGroup: "手臂", minorGroup: "肱二头肌")),
            ("三头下压", "手臂", .init(majorGroup: "手臂", minorGroup: "肱三头肌")),
            ("深蹲", "腿部", .init(majorGroup: "腿部", minorGroup: "股四头肌")),
            ("罗马尼亚硬拉", "腿部", .init(majorGroup: "腿部", minorGroup: "腘绳肌")),
            ("臀推", "腿部", .init(majorGroup: "腿部", minorGroup: "臀肌")),
            ("站姿提踵", "小腿", .init(majorGroup: "腿部", minorGroup: "小腿")),
            ("绳索卷腹", "核心", .init(majorGroup: "核心", minorGroup: "腹直肌")),
            ("绳索躯干旋转", "核心", .init(majorGroup: "核心", minorGroup: "腹斜肌"))
        ]

        for (name, group, expected) in samples {
            XCTAssertEqual(
                ExerciseMuscleTaxonomy.category(name: name, muscleGroup: group),
                expected,
                name
            )
        }

        let categories = samples.map {
            ExerciseMuscleTaxonomy.category(name: $0.0, muscleGroup: $0.1)
        }
        XCTAssertEqual(
            ExerciseMuscleTaxonomy.orderedMajorGroups(in: categories),
            ["胸部", "背部", "肩部", "手臂", "腿部", "核心"]
        )
        XCTAssertEqual(
            ExerciseMuscleTaxonomy.orderedMinorGroups(for: "胸部", in: categories),
            ["上胸", "中胸", "下胸"]
        )
        XCTAssertEqual(
            ExerciseMuscleTaxonomy.orderedMinorGroups(for: "腿部", in: categories),
            ["股四头肌", "腘绳肌", "臀肌", "小腿"]
        )
    }

    private func completedSet(for session: WorkoutSession, weight: Double) -> SetLog {
        SetLog(
            sessionID: session.id,
            sessionExerciseID: UUID(),
            exerciseID: UUID(),
            setNumber: 1,
            targetWeight: weight,
            targetReps: 10,
            actualWeight: weight,
            actualReps: 10,
            isCompleted: true
        )
    }

    func testActiveWorkoutSetColumnsReflectsPerSideBilateralAndMixedSets() {
        let singleFour = (1...4).map { ActiveWorkoutSetColumns.RowSide(setNumber: $0, repsSide: .single) }
        let bilateralTwo = (1...2).map { ActiveWorkoutSetColumns.RowSide(setNumber: $0, repsSide: .bilateral) }
        let mixedFour = [
            ActiveWorkoutSetColumns.RowSide(setNumber: 1, repsSide: .bilateral),
            ActiveWorkoutSetColumns.RowSide(setNumber: 2, repsSide: .bilateral),
            ActiveWorkoutSetColumns.RowSide(setNumber: 3, repsSide: .single),
            ActiveWorkoutSetColumns.RowSide(setNumber: 4, repsSide: .single)
        ]

        // .count unilateral (e.g. 死虫式) vs bilateral
        let deadBug = ActiveWorkoutSetColumns(unit: .count, rows: singleFour)
        XCTAssertNil(deadBug.loadTitle)
        XCTAssertEqual(deadBug.amountTitle, "每侧数量 个")
        XCTAssertNil(deadBug.mixedRepetitionSide)

        let bilateralCount = ActiveWorkoutSetColumns(unit: .count, rows: bilateralTwo)
        XCTAssertNil(bilateralCount.loadTitle)
        XCTAssertEqual(bilateralCount.amountTitle, "数量 个")
        XCTAssertNil(bilateralCount.mixedRepetitionSide)

        // .kilogram unilateral (e.g. 侧屈山羊挺身) vs bilateral vs mixed
        let sideBend = ActiveWorkoutSetColumns(unit: .kilogram, rows: singleFour)
        XCTAssertEqual(sideBend.loadTitle, "重量 kg")
        XCTAssertEqual(sideBend.amountTitle, "每侧次数")
        XCTAssertNil(sideBend.mixedRepetitionSide)

        let bench = ActiveWorkoutSetColumns(unit: .kilogram, rows: bilateralTwo)
        XCTAssertEqual(bench.loadTitle, "重量 kg")
        XCTAssertEqual(bench.amountTitle, "次数")
        XCTAssertNil(bench.mixedRepetitionSide)

        let mixedKg = ActiveWorkoutSetColumns(unit: .kilogram, rows: mixedFour)
        XCTAssertEqual(mixedKg.loadTitle, "重量 kg")
        XCTAssertEqual(mixedKg.amountTitle, "次数")
        XCTAssertEqual(mixedKg.mixedRepetitionSide, "第 3、4 组按每侧计次")

        // .meter unilateral vs bilateral vs mixed
        let singleMeter = ActiveWorkoutSetColumns(unit: .meter, rows: singleFour)
        XCTAssertEqual(singleMeter.loadTitle, "距离 米")
        XCTAssertEqual(singleMeter.amountTitle, "每侧趟数")
        XCTAssertNil(singleMeter.mixedRepetitionSide)

        let bilateralMeter = ActiveWorkoutSetColumns(unit: .meter, rows: bilateralTwo)
        XCTAssertEqual(bilateralMeter.loadTitle, "距离 米")
        XCTAssertEqual(bilateralMeter.amountTitle, "趟数")
        XCTAssertNil(bilateralMeter.mixedRepetitionSide)

        let mixedMeter = ActiveWorkoutSetColumns(unit: .meter, rows: mixedFour)
        XCTAssertEqual(mixedMeter.loadTitle, "距离 米")
        XCTAssertEqual(mixedMeter.amountTitle, "趟数")
        XCTAssertEqual(mixedMeter.mixedRepetitionSide, "第 3、4 组按每侧计次")

        // .second bilateral keeps "秒数 秒", unilateral shows "每侧秒数 秒", mixed shows 计时 hint
        let plank = ActiveWorkoutSetColumns(unit: .second, rows: bilateralTwo)
        XCTAssertNil(plank.loadTitle)
        XCTAssertEqual(plank.amountTitle, "秒数 秒")
        XCTAssertNil(plank.mixedRepetitionSide)

        let sidePlank = ActiveWorkoutSetColumns(unit: .second, rows: singleFour)
        XCTAssertNil(sidePlank.loadTitle)
        XCTAssertEqual(sidePlank.amountTitle, "每侧秒数 秒")
        XCTAssertNil(sidePlank.mixedRepetitionSide)

        let mixedSeconds = ActiveWorkoutSetColumns(unit: .second, rows: [
            .init(setNumber: 1, repsSide: .bilateral),
            .init(setNumber: 2, repsSide: .single)
        ])
        XCTAssertEqual(mixedSeconds.amountTitle, "秒数 秒")
        XCTAssertEqual(mixedSeconds.mixedRepetitionSide, "第 2 组按每侧计时")

        // Band resistance, machine assistance, bodyweight, and empty rows
        let singleBand = ActiveWorkoutSetColumns(unit: .count, recordsBandResistance: true, rows: singleFour)
        XCTAssertEqual(singleBand.loadTitle, "阻力")
        XCTAssertEqual(singleBand.amountTitle, "每侧数量 个")

        let assistance = ActiveWorkoutSetColumns(unit: .count, recordsMachineAssistance: true, rows: bilateralTwo)
        XCTAssertEqual(assistance.loadTitle, "辅助重量 kg")
        XCTAssertEqual(assistance.amountTitle, "次数")

        let singleBodyweight = ActiveWorkoutSetColumns(unit: .bodyweight, rows: singleFour)
        XCTAssertNil(singleBodyweight.loadTitle)
        XCTAssertEqual(singleBodyweight.amountTitle, "每侧次数")

        let empty = ActiveWorkoutSetColumns(unit: .count, rows: [])
        XCTAssertEqual(empty.amountTitle, "数量 个")
        XCTAssertNil(empty.mixedRepetitionSide)

        // SessionExercise + SetLog initializer falls back to targetRepsSide when actualRepsSideRaw is nil
        let sessionID = UUID(), exerciseID = UUID()
        let snapshot = SessionExercise(sessionID: sessionID, exerciseID: exerciseID, exerciseName: "死虫式",
            order: 0, targetSets: 2, minReps: 10, maxReps: 10, targetWeight: 0, restSeconds: 60, volumeUnit: .count)
        let log1 = SetLog(sessionID: sessionID, sessionExerciseID: snapshot.id, exerciseID: exerciseID,
            setNumber: 1, targetWeight: 0, targetReps: 10, actualWeight: 0, actualReps: 10, targetRepsSide: .single)
        log1.actualRepsSideRaw = nil
        let log2 = SetLog(sessionID: sessionID, sessionExerciseID: snapshot.id, exerciseID: exerciseID,
            setNumber: 2, targetWeight: 0, targetReps: 10, actualWeight: 0, actualReps: 10, targetRepsSide: .bilateral,
            actualRepsSide: .single)
        let fromLogs = ActiveWorkoutSetColumns(exercise: snapshot, logs: [log1, log2])
        XCTAssertEqual(fromLogs.amountTitle, "每侧数量 个")
        XCTAssertNil(fromLogs.mixedRepetitionSide)
    }
}
