import XCTest
import SwiftData
import UIKit
@testable import FitnessApp

@MainActor
final class ExerciseDisplayNamesTests: XCTestCase {
    private let curlID = UUID(uuidString: "62B46047-BCE1-45F0-B53E-73A58771C9F9")!
    private let pendingCurlID = UUID(uuidString: "F4BEA1AD-7CE9-490F-B333-6928F25C417D")!
    private let adductionID = UUID(uuidString: "FC230B90-0405-492D-BF30-4C391C803578")!
    private let abductionID = UUID(uuidString: "03BA7E43-5637-4598-967C-BA680EECF1B5")!

    func testReviewedResourceCoversExactPairsAndNeverAppliesToEditedOrIdentityFreeNames() throws {
        let entries = try ExerciseDisplayNames.entries.get()
        XCTAssertEqual(entries.count, 82)
        XCTAssertEqual(entries.reduce(0) { $0 + $1.rawNames.count }, 103)
        XCTAssertEqual(Set(entries.map(\.exerciseID)).count, 82)
        for entry in entries {
            for raw in entry.rawNames {
                let actual = ExerciseDisplayNames.resolve(id: entry.exerciseID, rawName: raw)
                XCTAssertEqual(actual.title, entry.displayName)
                XCTAssertEqual(actual.detail, entry.detail.isEmpty ? nil : entry.detail)
                XCTAssertFalse(actual.evidence.isEmpty)
                XCTAssertTrue(actual.searchTerms.contains(raw))
                XCTAssertTrue(actual.searchTerms.contains(entry.displayName))
                for id in [nil, UUID()] {
                    let fallback = ExerciseDisplayNames.resolve(id: id, rawName: raw)
                    XCTAssertEqual(fallback.title, raw)
                    XCTAssertNil(fallback.detail)
                    XCTAssertEqual(fallback.searchTerms, [raw])
                }
            }
            let edited = entry.rawNames[0] + " 自定义新名字"
            let fallback = ExerciseDisplayNames.resolve(id: entry.exerciseID, rawName: edited)
            XCTAssertEqual(fallback.title, edited)
            XCTAssertNil(fallback.detail)
            XCTAssertFalse(fallback.isReviewed)
        }
        XCTAssertEqual(ExerciseDisplayNames.resolve(id: curlID, rawName: " Leg Curl").title, " Leg Curl")
        XCTAssertEqual(ExerciseDisplayNames.resolve(id: curlID, rawName: "leg curl").title, "leg curl")
    }

    func testOwnerFactsKeepStandingCurlAndOppositeHipDirectionsDistinct() {
        XCTAssertEqual(ExerciseDisplayNames.resolve(id: curlID, rawName: "Leg Curl").title, "站姿腿弯举")
        XCTAssertEqual(ExerciseDisplayNames.resolve(id: pendingCurlID, rawName: "Leg Curl（本次变式待确认）").title, "站姿腿弯举")
        XCTAssertEqual(ExerciseDisplayNames.resolve(id: UUID(uuidString: "C1BB8E6C-AF6C-421A-8001-51F2CA873587"), rawName: "腿弯举").title, "站姿腿弯举")
        let outward = ExerciseDisplayNames.resolve(id: abductionID, rawName: "Abductor")
        let inward = ExerciseDisplayNames.resolve(id: adductionID, rawName: "Abductor machine")
        XCTAssertEqual(outward.title, "坐姿挂片髋外展")
        XCTAssertEqual(inward.title, "坐姿髋内收")
        XCTAssertTrue(outward.detail?.contains("向外") == true)
        XCTAssertTrue(inward.detail?.contains("向内") == true)
        XCTAssertTrue(inward.detail?.contains("未确认") == true)
        XCTAssertEqual(ExerciseDisplayNames.resolve(id: adductionID, rawName: "器械向内夹／髋内收（原Notes名Abductor）").title, inward.title)
    }

    func testOldAndNewSearchReturnOriginalDistinctIdentitiesWithoutChangingExactNameMatching() {
        let first = Exercise(id: curlID, name: "Leg Curl", muscleGroup: "腿部", equipment: "器械")
        let second = Exercise(id: pendingCurlID, name: "Leg Curl（本次变式待确认）", muscleGroup: "腿部", equipment: "器械")
        let third = Exercise(id: adductionID, name: "器械向内夹／髋内收（原Notes名Abductor）", muscleGroup: "腿部", equipment: "器械")
        let catalog = [first, second, third]
        XCTAssertEqual(Set(ExerciseCatalogService.search(catalog, query: "站姿腿弯举").map(\.id)), [curlID, pendingCurlID])
        XCTAssertEqual(Set(ExerciseCatalogService.search(catalog, query: "Leg Curl").map(\.id)), [curlID, pendingCurlID])
        XCTAssertEqual(ExerciseCatalogService.search(catalog, query: "Abductor machine").map(\.id), [adductionID])
        XCTAssertEqual(ExerciseCatalogService.search(catalog, query: "坐姿髋内收").map(\.id), [adductionID])
        XCTAssertNil(ExerciseCatalogService.exactNameMatch(named: "站姿腿弯举", in: catalog))
        XCTAssertTrue(ExerciseCatalogService.exactNameMatch(named: "Leg Curl", in: catalog) === first)
        first.name = "我的新腿弯举"
        XCTAssertEqual(first.displayName, "我的新腿弯举")
        XCTAssertEqual(ExerciseCatalogService.search(catalog, query: "站姿腿弯举").map(\.id), [pendingCurlID])
        XCTAssertEqual(ExerciseCatalogService.search(catalog, query: "我的新腿弯举").map(\.id), [curlID])
    }

    func testBentOverPulldownDisplayAndSearchStaySeparateFromTricepsAndPreserveRawHistory() throws {
        let pulldownID = UUID(uuidString: "C7A8C101-5D38-4D2D-8BBF-3A7995E37815")!
        let tricepsID = UUID(uuidString: "BD28555C-EFC5-49A6-B267-5BF091C103FC")!
        let pulldown = Exercise(id: pulldownID, name: "绳索直臂下压", muscleGroup: "背部", equipment: "未记录")
        let triceps = Exercise(id: tricepsID, name: "绳索下压", muscleGroup: "手臂", equipment: "龙门架")
        let snapshot = makeSnapshot(pulldown, sessionID: UUID())
        let resolved = ExerciseDisplayNames.resolve(id: pulldownID, rawName: pulldown.name)
        XCTAssertEqual(resolved.title, "站姿俯身绳索直臂下拉")
        XCTAssertEqual(resolved.basis, .ownerConfirmed)
        XCTAssertTrue(resolved.detail?.contains("45°") == true)
        XCTAssertTrue(resolved.detail?.contains("肩伸") == true)
        XCTAssertTrue(resolved.detail?.contains("肘自然微屈并基本固定") == true)
        XCTAssertEqual(triceps.displayName, "绳索三头下压")
        let catalog = [pulldown, triceps]
        for query in ["绳索直臂下压", "绳索直臂下压，背部孤立", "站姿俯身绳索直臂下拉"] {
            XCTAssertEqual(ExerciseCatalogService.search(catalog, query: query).map(\.id), [pulldownID])
            XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: query).map(\.id), [pulldownID])
        }
        XCTAssertEqual(ExerciseCatalogService.search(catalog, query: "绳索三头下压").map(\.id), [tricepsID])
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "").count, 2)
        XCTAssertEqual(snapshot.displayName, resolved.title)
        XCTAssertEqual(snapshot.exerciseName, "绳索直臂下压")
        XCTAssertEqual(snapshot.exerciseID, pulldownID)
        XCTAssertEqual(snapshot.targetWeight, 12.5)
        XCTAssertEqual(snapshot.targetSets, 2)
        XCTAssertEqual(pulldown.name, "绳索直臂下压")
        XCTAssertEqual(pulldown.equipment, "未记录")
        XCTAssertEqual(pulldown.terminologyDecision, .pending)
        XCTAssertNil(pulldown.approvedCanonicalID)

        let artwork = try XCTUnwrap(ExerciseArtwork.image(exerciseID: pulldownID, name: pulldown.name))
        for name in ["绳索直臂下压，背部孤立", resolved.title] {
            let aliasArtwork = try XCTUnwrap(ExerciseArtwork.image(exerciseID: pulldownID, name: name))
            XCTAssertEqual(artwork.pngData(), aliasArtwork.pngData())
        }
        let otherPulldownID = UUID(uuidString: "2BA64B34-714E-4CFA-BD37-990E75696B4E")!
        let otherArtwork = try XCTUnwrap(ExerciseArtwork.image(exerciseID: otherPulldownID, name: "绳索直臂下压"))
        XCTAssertNotEqual(artwork.pngData(), otherArtwork.pngData())
        XCTAssertNil(ExerciseArtwork.image(exerciseID: otherPulldownID, name: resolved.title))
        XCTAssertNil(ExerciseArtwork.image(exerciseID: tricepsID, name: resolved.title))
    }

    func testPresentationLeavesRawCatalogSnapshotPrescriptionAndReviewFieldsUntouched() throws {
        let exercise = Exercise(id: pendingCurlID, name: "Leg Curl（本次变式待确认）", muscleGroup: "腿部", equipment: "原器械",
            notes: "原始备注", terminologyCanonicalID: "unreviewed-curl", terminologyStandardNameZH: "坐姿腿弯举待核对",
            terminologyDecision: .pending)
        let snapshot = makeSnapshot(exercise, sessionID: UUID())
        let plan = ScheduledWorkoutExerciseSnapshot(exerciseID: exercise.id, exerciseName: exercise.name,
            muscleGroup: exercise.muscleGroup, equipment: exercise.equipment, exerciseNotes: exercise.notes,
            referenceURL: "原链接", volumeUnit: .kilogram, order: 0, targetSets: 2, minReps: 8, maxReps: 10,
            targetWeight: 12.5, restSeconds: 90, plannedSets: [.init(weight: 12.5, reps: 8, weightSide: .single, repsSide: .unknown)],
            planPattern: .fixed, patternSource: .exerciseOverride)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let encoded = try encoder.encode(plan)
        XCTAssertEqual(exercise.displayName, "站姿腿弯举")
        XCTAssertEqual(snapshot.displayName, "站姿腿弯举")
        XCTAssertEqual(plan.displayName, "站姿腿弯举")
        XCTAssertEqual(try encoder.encode(plan), encoded)
        XCTAssertEqual(exercise.name, "Leg Curl（本次变式待确认）")
        XCTAssertEqual(snapshot.exerciseName, exercise.name)
        XCTAssertEqual(snapshot.targetWeight, 12.5)
        XCTAssertEqual(exercise.terminologyStandardNameZH, "坐姿腿弯举待核对")
        XCTAssertEqual(exercise.terminologyDecision, .pending)
        XCTAssertNil(exercise.approvedCanonicalID)
        let image = ExerciseArtwork.image(exerciseID: exercise.id, name: exercise.name)
        XCTAssertNotNil(image)
        _ = exercise.displayName
        XCTAssertEqual(ExerciseArtwork.image(exerciseID: exercise.id, name: exercise.name)?.pngData(), image?.pngData())
    }

    func testProgramDraftTitlesUseOnlyTheirExactIdentityAndPreserveSourceAndImportKeys() throws {
        var draft = ProgramExerciseDraft(name: "Leg Curl", muscleGroup: "腿部", equipment: "原器械",
            repsLower: 8, repsUpper: 12, catalogExerciseID: curlID, catalogName: "Leg Curl")
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let source = try encoder.encode(draft)
        XCTAssertEqual(draft.displayName, "站姿腿弯举")
        XCTAssertEqual(try encoder.encode(draft), source)
        XCTAssertEqual(draft.name, "Leg Curl")
        XCTAssertEqual(draft.id, "Leg Curl")
        XCTAssertEqual(draft.catalogName, "Leg Curl")
        draft.name = "我的课程名称"
        XCTAssertEqual(draft.displayName, "我的课程名称", "目录查找名不能吞掉用户给课程取的新名字")
        draft.name = "Leg Curl"
        draft.catalogExerciseID = nil
        XCTAssertEqual(draft.displayName, "Leg Curl", "没有目录身份的来源正文保留原文")
    }

    func testTrendKeysUnitsEveryPointAndTotalsRemainStableWhenTitlesChange() throws {
        let first = Exercise(id: curlID, name: "Leg Curl", muscleGroup: "腿部", equipment: "器械")
        let second = Exercise(id: pendingCurlID, name: "Leg Curl（本次变式待确认）", muscleGroup: "腿部", equipment: "器械")
        let session = WorkoutSession(templateName: "原训练", plannedDate: Date(timeIntervalSince1970: 1_790_000_000), status: .completed)
        let snapshots = [makeSnapshot(first, sessionID: session.id), makeSnapshot(second, sessionID: session.id)]
        let logs = snapshots.enumerated().map { index, snapshot in
            SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID, setNumber: 1,
                targetWeight: 12.5, targetReps: 8, actualWeight: index == 0 ? 12.5 : 20, actualReps: index == 0 ? 8 : 6,
                rir: nil, isCompleted: true)
        }
        let actual = TrainingMetrics.volumeTrends(sessions: [session], sessionExercises: snapshots, exercises: [first, second], setLogs: logs)
        XCTAssertEqual(actual.exercises.count, 2, "同展示名不能合并原有统计桶")
        XCTAssertEqual(Set(actual.exercises.map(\.name)), ["站姿腿弯举"])
        let volumes = ["leg curl|kilogram": 100.0, "leg curl(本次变式待确认)|kilogram": 120.0]
        XCTAssertEqual(Set(actual.exercises.map(\.key)), Set(volumes.keys))
        for trend in actual.exercises {
            XCTAssertEqual(trend.unit, .kilogram)
            XCTAssertEqual(trend.totalVolume, volumes[trend.key])
            XCTAssertEqual(trend.completedSets, 1)
            XCTAssertEqual(trend.sessionCount, 1)
            XCTAssertEqual(trend.points.count, 1)
            XCTAssertEqual(trend.points.first?.volume, volumes[trend.key])
            XCTAssertEqual(trend.points.first?.date, Calendar.current.startOfDay(for: session.startedAt))
            XCTAssertEqual(trend.points.first?.completedSets, 1)
            XCTAssertEqual(trend.points.first?.sessionCount, 1)
        }
        XCTAssertEqual(actual.overall.first?.volume, 220)
        XCTAssertEqual(actual.overall.first?.completedSets, 2)
        XCTAssertTrue(logs.allSatisfy { $0.rir == nil })
        first.terminologyCanonicalID = "curl"
        second.terminologyCanonicalID = "curl"
        first.terminologyStandardNameZH = "腿弯举通用组"
        second.terminologyStandardNameZH = "腿弯举通用组"
        first.terminologyDecision = .accepted
        second.terminologyDecision = .accepted
        let grouped = TrainingMetrics.volumeTrends(sessions: [session], sessionExercises: snapshots, exercises: [first, second], setLogs: logs)
        let bucket = try XCTUnwrap(grouped.exercises.first)
        XCTAssertEqual(grouped.exercises.count, 1)
        XCTAssertEqual(bucket.key, "canonical:curl|kilogram")
        XCTAssertEqual(bucket.name, "腿弯举通用组")
        XCTAssertEqual(bucket.totalVolume, 220)
        XCTAssertEqual(bucket.points.first?.volume, 220)
        XCTAssertEqual(bucket.completedSets, 2)
        XCTAssertEqual(grouped.overall, actual.overall)
    }

    private func makeSnapshot(_ exercise: Exercise, sessionID: UUID) -> SessionExercise {
        SessionExercise(sessionID: sessionID, exerciseID: exercise.id, exerciseName: exercise.name, order: 0,
            targetSets: 2, minReps: 8, maxReps: 10, targetWeight: 12.5, restSeconds: 90,
            muscleGroup: exercise.muscleGroup, exerciseNotes: exercise.notes, volumeUnit: .kilogram)
    }

    func testUpperWeekPlanSnapshotAliasesMatchCatalogDisplayNameArtworkAndTechnique() throws {
        let cases: [(id: String, catalogName: String, planName: String, expectedDisplay: String, equipment: String)] = [
            ("8C2B39A3-8F47-413E-BC5F-93EC3CB313DA", "Smith Bench Press", "史密斯平卧推", "史密斯卧推", "史密斯机"),
            ("D500EAB2-975C-490E-8D9E-748ACC80005A", "Dual Pulley Pulldown", "双滑轮高位下拉", "双滑轮高位下拉", "未记录"),
            ("4C85BA54-D137-4C8E-9141-A4FD10CD8779", "Pulley Low Row", "低位滑轮划船", "滑轮低位划船", "滑轮器械"),
            ("C49D988B-D665-4CD8-B7A2-7F317577A59C", "Barbell Row", "杠铃划船", "杠铃划船", "杠铃"),
            ("7E0AA555-3DC7-4B85-AC39-658B8C8785FB", "Cable arm curl", "绳索弯举", "站姿双手绳索弯举", "未记录"),
            ("7D5EC7DC-2959-4119-938A-15891521FDAF", "哑铃锤式弯举", "锤式弯举", "哑铃锤式弯举", "哑铃"),
            ("C79CFAC1-F36F-48B4-9414-CFD5DDBA36F5", "Dual Pulley Low Row", "双滑轮低位划船", "双滑轮低位划船", "未记录"),
            ("F4EDE59A-9061-48B9-97E1-C7F3677615F5", "Dumbbell Side Pull", "站姿双臂哑铃侧平举", "站姿哑铃侧平举", "哑铃")
        ]

        for item in cases {
            let id = try XCTUnwrap(UUID(uuidString: item.id))
            let catalogDisplay = ExerciseDisplayNames.resolve(id: id, rawName: item.catalogName)
            let planDisplay = ExerciseDisplayNames.resolve(id: id, rawName: item.planName)
            XCTAssertEqual(catalogDisplay.title, item.expectedDisplay, item.planName)
            XCTAssertEqual(planDisplay.title, item.expectedDisplay, item.planName)
            XCTAssertTrue(planDisplay.isReviewed, item.planName)

            let catalogArt = try XCTUnwrap(ExerciseArtwork.image(exerciseID: id, name: item.catalogName), item.catalogName)
            let planArt = try XCTUnwrap(ExerciseArtwork.image(exerciseID: id, name: item.planName), item.planName)
            let displayArt = try XCTUnwrap(ExerciseArtwork.image(exerciseID: id, name: item.expectedDisplay), item.expectedDisplay)
            XCTAssertEqual(planArt.pngData(), catalogArt.pngData(), item.planName)
            XCTAssertEqual(displayArt.pngData(), catalogArt.pngData(), item.expectedDisplay)

            let catalogTech = try XCTUnwrap(
                ExerciseTechniqueCatalog.bundled.personalEntry(id: id, rawName: item.catalogName, equipment: item.equipment),
                item.catalogName)
            let planTech = try XCTUnwrap(
                ExerciseTechniqueCatalog.bundled.personalEntry(id: id, rawName: item.planName, equipment: item.equipment),
                item.planName)
            XCTAssertEqual(planTech.guide, catalogTech.guide, item.planName)

            XCTAssertNil(ExerciseArtwork.image(exerciseID: UUID(), name: item.planName), "wrong UUID rejected: \(item.planName)")
            XCTAssertNil(ExerciseArtwork.image(exerciseID: id, name: item.planName + "改名"), "edited name rejected: \(item.planName)")
            XCTAssertNil(ExerciseTechniqueCatalog.bundled.personalEntry(id: UUID(), rawName: item.planName, equipment: item.equipment))
            XCTAssertFalse(ExerciseDisplayNames.resolve(id: UUID(), rawName: item.planName).isReviewed)
            XCTAssertFalse(ExerciseDisplayNames.resolve(id: id, rawName: item.planName + "改名").isReviewed)
        }
    }
}


@MainActor
final class ExerciseSelectionCatalogTests: XCTestCase {
    private let raiseID = UUID(uuidString: "96CEEEA6-01FF-49CF-8B5C-4DB411207B19")!
    private let aliasID = UUID(uuidString: "F4EDE59A-9061-48B9-97E1-C7F3677615F5")!

    func testNewAndOldNamesFindOneStableSelectionWhileRawCatalogKeepsBothIdentities() {
        let catalog = raises()
        for input in [catalog, Array(catalog.reversed())] {
            for query in ["", "侧平举", "站姿侧平举", "站姿哑铃侧平举", "哑铃侧平举", "Dumbbell Side Pull"] {
                XCTAssertEqual(ExerciseSelectionCatalog.options(in: input, query: query).map(\.id), [raiseID])
            }
        }
        XCTAssertEqual(Set(ExerciseCatalogService.search(catalog, query: "侧平举").map(\.id)), [raiseID, aliasID])
        XCTAssertEqual(ExerciseSelectionCatalog.project([catalog[1]], in: catalog).map(\.id), [raiseID])
        XCTAssertEqual(ExerciseSelectionCatalog.selection(for: catalog[1], in: catalog)?.id, raiseID)
    }

    func testExcludingAnyMemberClosesDefaultAliasAndCandidateSelectionPaths() {
        let catalog = raises()
        for selectedID in [raiseID, aliasID] {
            XCTAssertEqual(ExerciseSelectionCatalog.expandedExclusions([selectedID], in: catalog), [raiseID, aliasID])
            XCTAssertTrue(ExerciseSelectionCatalog.options(in: catalog, query: "", excluding: [selectedID]).isEmpty)
            XCTAssertTrue(ExerciseSelectionCatalog.options(in: catalog, query: "Dumbbell Side Pull", excluding: [selectedID]).isEmpty)
            XCTAssertTrue(ExerciseSelectionCatalog.project([catalog[1]], in: catalog, excluding: [selectedID]).isEmpty)
            XCTAssertNil(ExerciseSelectionCatalog.selection(for: catalog[0], in: catalog, excluding: [selectedID]))
        }
    }

    func testUnreviewedIdentityAndEditedMemberDefinitionsNeverGainSelectionEquivalence() {
        let edits: [(Exercise) -> Void] = [
            { $0.name = "我的单臂侧平举" },
            { $0.equipment = "弹力带" },
            { $0.muscleGroup = "背部" },
            { $0.volumeUnit = .count },
            { $0.volumeUnitRaw = "unsupported-unit" }
        ]
        for edit in edits {
            let catalog = raises()
            edit(catalog[1])
            XCTAssertEqual(Set(ExerciseSelectionCatalog.options(in: catalog, query: "").map(\.id)), [raiseID, aliasID])
            XCTAssertEqual(ExerciseSelectionCatalog.selection(for: catalog[1], in: catalog)?.id, aliasID)
            XCTAssertEqual(ExerciseSelectionCatalog.expandedExclusions([raiseID], in: catalog), [raiseID])
        }
        let unrelated = Exercise(name: "Dumbbell Side Pull", muscleGroup: "肩部", equipment: "哑铃")
        let catalog = raises() + [unrelated]
        XCTAssertEqual(Set(ExerciseSelectionCatalog.options(in: catalog, query: "侧平举").map(\.id)), [raiseID, unrelated.id])
        let legacyCatalog = raises()
        legacyCatalog[0].volumeUnitRaw = nil
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: legacyCatalog, query: "").map(\.id), [raiseID])
    }

    func testConfirmedThirdRaiseJoinsSelectionAndDifferentJumpRopeMeasuresStayDistinct() {
        let third = Exercise(id: UUID(uuidString: "5D749DD6-3353-4E6A-BCD8-2D071DC3BB23")!,
            name: "哑铃站姿侧平举", muscleGroup: "肩部", equipment: "哑铃")
        let count = Exercise(name: "跳绳", muscleGroup: "心肺", equipment: "跳绳", volumeUnit: .count)
        let time = Exercise(name: "跳绳", muscleGroup: "心肺", equipment: "跳绳", volumeUnit: .second)
        let catalog = raises() + [third, count, time]
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "站姿侧平举").map(\.id), [raiseID])
        XCTAssertEqual(ExerciseSelectionCatalog.selection(for: third, in: catalog)?.id, raiseID)
        XCTAssertTrue(ExerciseSelectionCatalog.expandedExclusions([raiseID], in: catalog).contains(third.id))
        third.equipment = "绳索"
        XCTAssertEqual(ExerciseSelectionCatalog.selection(for: third, in: catalog)?.id, third.id)
        XCTAssertEqual(Set(ExerciseSelectionCatalog.options(in: catalog, query: "跳绳").map(\.id)), [count.id, time.id])
        XCTAssertTrue(ExerciseSelectionCatalog.distinction(for: count, in: catalog)?.contains("按次数") == true)
        XCTAssertTrue(ExerciseSelectionCatalog.distinction(for: time, in: catalog)?.contains("按时长") == true)
    }

    func testLandmineRotationNamesShareAnEntryAndHipThrustsRemainIndependent() throws {
        let landmine = Exercise(id: UUID(uuidString: "8D516441-940A-4D6E-B340-13618516DA34")!,
            name: "地雷杆转体", muscleGroup: "核心", equipment: "地雷杆")
        let alias = Exercise(id: UUID(uuidString: "6DFF1F37-7A3D-4BC6-9E71-59E5D4A514E1")!,
            name: "地雷管转体", muscleGroup: "核心", equipment: "杠铃")
        let machine = Exercise(id: UUID(uuidString: "E00C9518-FC57-4543-B390-10B577B034A5")!,
            name: "器械臀推", muscleGroup: "臀部", equipment: "器械臀推机")
        let selectorized = Exercise(id: UUID(uuidString: "1B7909D0-369F-4971-BC98-23CF51D83835")!,
            name: "插销配重式臀推", muscleGroup: "臀部", equipment: "插销配重臀推机")
        let standing = Exercise(id: UUID(uuidString: "A9E991CD-E820-43AC-8B74-797073B06FA4")!,
            name: "站姿髋推", muscleGroup: "腿部", equipment: "器械")
        let catalog = [landmine, alias, machine, selectorized, standing]
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "地雷管转体").map(\.id), [landmine.id])
        XCTAssertEqual(
            Set(ExerciseSelectionCatalog.options(in: catalog, query: "").map(\.id)),
            [landmine.id, machine.id, selectorized.id, standing.id]
        )
        XCTAssertEqual(machine.displayName, "挂片式臀推")
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "挂片式臀推").map(\.id), [machine.id])
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "插销配重式臀推").map(\.id), [selectorized.id])
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "臀推", excluding: [machine.id]).map(\.id),
            [selectorized.id])
        let plateArtwork = try XCTUnwrap(ExerciseArtwork.image(exerciseID: machine.id, name: machine.name))
        let stackArtwork = try XCTUnwrap(ExerciseArtwork.image(exerciseID: selectorized.id, name: selectorized.name))
        XCTAssertNotEqual(plateArtwork.pngData(), stackArtwork.pngData())
        XCTAssertNil(ExerciseArtwork.image(exerciseID: selectorized.id, name: machine.name))
    }

    func testMissingOrArchivedPrimaryNeverRestoresOrHidesAnIndependentActiveMember() {
        let missing = [raises()[1]]
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: missing, query: "").map(\.id), [aliasID])
        let catalog = raises()
        catalog[1].isArchived = true
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "Dumbbell Side Pull").map(\.id), [raiseID])
        XCTAssertTrue(catalog[1].isArchived)
        catalog[0].isArchived = true
        XCTAssertTrue(ExerciseSelectionCatalog.options(in: catalog, query: "").isEmpty)
        XCTAssertEqual(Set(ExerciseSelectionCatalog.options(in: catalog, query: "侧平举").map(\.id)), [raiseID, aliasID])
        XCTAssertTrue(catalog.allSatisfy(\.isArchived))
        catalog[1].isArchived = false
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "").map(\.id), [aliasID])
        XCTAssertTrue(catalog[0].isArchived)
    }

    func testReverseFlyAndBodyweightPullupHaveOneEntryAndKeepOtherPosturesSeparate() {
        let fly = Exercise(id: UUID(uuidString: "6E5744EC-D08F-4316-B3B9-DC4B36E179C9")!, name: "哑铃反向飞鸟", muscleGroup: "肩部", equipment: "哑铃")
        let flyAlias = Exercise(id: UUID(uuidString: "68C24268-080D-47D4-9AE6-6516400EC387")!, name: "Dumbbell Reverse Fly", muscleGroup: "肩部", equipment: "哑铃")
        let pullup = Exercise(id: UUID(uuidString: "4FD39257-55EB-4EB4-BA00-0A1244776784")!, name: "引体向上", muscleGroup: "背部", equipment: "自重", volumeUnit: .bodyweight)
        let pullupAlias = Exercise(id: UUID(uuidString: "C633E59A-ACD5-457E-A043-F04D44B3589F")!, name: "引体向上", muscleGroup: "背部", equipment: "自重", volumeUnit: .bodyweight)
        let seated = Exercise(name: "坐姿哑铃反向飞鸟", muscleGroup: "肩部", equipment: "哑铃")
        let catalog = [flyAlias, pullupAlias, fly, pullup, seated]
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "Dumbbell Reverse Fly").map(\.id), [fly.id])
        XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: "引体向上").map(\.id), [pullup.id])
        XCTAssertEqual(Set(ExerciseSelectionCatalog.options(in: catalog, query: "反向飞鸟").map(\.id)), [fly.id, seated.id])
    }

    func testSelectionProjectionLeavesPersistedFieldsAndHistoryBucketsUnchanged() throws {
        let container = try ModelContainer(for: Exercise.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let catalog = raises()
        catalog.forEach(context.insert)
        try context.save()
        let beforeFields = catalog.map { [$0.id.uuidString, $0.name, $0.equipment, $0.muscleGroup,
            $0.volumeUnitRaw ?? "nil", $0.terminologyDecisionRaw ?? "nil", $0.retiredExerciseIDsJSON ?? "nil"] }
        let date = Date.now.addingTimeInterval(-86400)
        let session = WorkoutSession(templateName: "原始历史", plannedDate: date, startedAt: date,
            completedAt: date.addingTimeInterval(600), status: .completed)
        let snapshots = catalog.enumerated().map { index, exercise in
            SessionExercise(sessionID: session.id, exerciseID: exercise.id, exerciseName: exercise.name,
                order: index, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: Double(index + 1) * 10,
                restSeconds: 90, muscleGroup: exercise.muscleGroup, volumeUnit: .kilogram,
                equipmentSnapshot: exercise.equipment)
        }
        let logs = snapshots.enumerated().map { index, snapshot in
            SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID,
                setNumber: 1, targetWeight: snapshot.targetWeight, targetReps: 8,
                actualWeight: snapshot.targetWeight, actualReps: 8, rir: nil, isCompleted: true,
                completedAt: date.addingTimeInterval(600))
        }
        let before = TrainingMetrics.volumeTrends(sessions: [session], sessionExercises: snapshots, exercises: catalog, setLogs: logs)
        _ = ExerciseSelectionCatalog.options(in: catalog, query: "侧平举")
        _ = ExerciseSelectionCatalog.options(in: catalog, query: "Dumbbell Side Pull", excluding: [aliasID])
        _ = ExerciseSelectionCatalog.distinction(for: catalog[0], in: catalog)
        let after = TrainingMetrics.volumeTrends(sessions: [session], sessionExercises: snapshots, exercises: catalog, setLogs: logs)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(catalog.map { [$0.id.uuidString, $0.name, $0.equipment, $0.muscleGroup,
            $0.volumeUnitRaw ?? "nil", $0.terminologyDecisionRaw ?? "nil", $0.retiredExerciseIDsJSON ?? "nil"] }, beforeFields)
        XCTAssertEqual(Set(before.exercises.map(\.key)), Set(after.exercises.map(\.key)))
        XCTAssertEqual(before.exercises.count, 2)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: before.exercises.map { ($0.key, $0.totalVolume) }),
            Dictionary(uniqueKeysWithValues: after.exercises.map { ($0.key, $0.totalVolume) }))
        XCTAssertEqual(before.overall, after.overall)
        XCTAssertEqual(logs.map(\.actualWeight), [10, 20])
        XCTAssertEqual(logs.map(\.actualReps), [8, 8])
        XCTAssertEqual(snapshots.map(\.exerciseID), [raiseID, aliasID])
    }


    func testExistingCanonicalArchivedAliasStillHonorsPrimaryExclusion() {
        let primary = Exercise(name: "坐姿器械臂屈伸", muscleGroup: "手臂", equipment: "器械",
            terminologyCanonicalID: "machine_triceps_press", terminologyDecision: .accepted)
        let alias = Exercise(name: "seated dip", muscleGroup: "手臂", equipment: "器械", isArchived: true,
            terminologyCanonicalID: "machine_triceps_press", terminologyDecision: .accepted)
        let catalog = [primary, alias]
        XCTAssertFalse(ExerciseCatalogService.search(catalog, query: "seated dip").isEmpty)
        XCTAssertTrue(ExerciseSelectionCatalog.options(in: catalog, query: "seated dip", excluding: [primary.id]).isEmpty)
        XCTAssertTrue(alias.isArchived)
    }

    func testSelectingAnAliasBuildsASetupFromTheRepresentativeHistoryOnly() throws {
        let catalog = raises()
        let date = Date.now.addingTimeInterval(-7200)
        let session = WorkoutSession(templateName: "旧口径互不混用", plannedDate: date, startedAt: date,
            completedAt: date.addingTimeInterval(600), status: .completed)
        let snapshots = catalog.enumerated().map { index, exercise in
            SessionExercise(sessionID: session.id, exerciseID: exercise.id, exerciseName: exercise.name,
                order: index, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: index == 0 ? 4 : 99,
                restSeconds: 90, muscleGroup: exercise.muscleGroup, volumeUnit: .kilogram,
                equipmentSnapshot: exercise.equipment)
        }
        let logs = snapshots.map { snapshot in
            SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID,
                setNumber: 1, targetWeight: snapshot.targetWeight, targetReps: 8,
                actualWeight: snapshot.targetWeight, actualReps: 8, rir: nil, isCompleted: true,
                completedAt: date.addingTimeInterval(600), targetWeightSide: .single,
                targetRepsSide: .bilateral, actualEntrySource: .manual)
        }
        let selection = try XCTUnwrap(ExerciseSelectionCatalog.selection(for: catalog[1], in: catalog))
        let draft = ExerciseSetupDraft.suggested(for: selection, sessions: [session],
            sessionExercises: snapshots, setLogs: logs, preferredSetCount: 1)
        XCTAssertEqual(selection.id, raiseID)
        XCTAssertEqual(draft.plannedSets.first?.weight, 4)
        XCTAssertEqual(logs.map(\.actualWeight), [4, 99])
        XCTAssertEqual(snapshots.map(\.exerciseID), [raiseID, aliasID])
    }

    func testAllNewlyConfirmedMovementsUseOneEntryForEveryReviewedName() {
        let groups = newlyConfirmedGroups()
        let all = groups.flatMap { $0.members }
        XCTAssertEqual(Set(ExerciseSelectionCatalog.options(in: all, query: "").map(\.id)),
            Set(groups.map { $0.members[0].id }))
        for group in groups {
            let representative = group.members[0]
            for catalog in [group.members, Array(group.members.reversed())] {
                for query in [""] + group.queries {
                    XCTAssertEqual(ExerciseSelectionCatalog.options(in: catalog, query: query).map(\.id),
                        [representative.id], query)
                }
                for member in catalog {
                    XCTAssertEqual(ExerciseSelectionCatalog.selection(for: member, in: catalog)?.id,
                        representative.id, member.name)
                    XCTAssertTrue(ExerciseCatalogService.search(catalog, query: member.name).contains { $0.id == member.id })
                    XCTAssertEqual(ExerciseCatalogService.exactNameMatch(named: member.name, in: catalog)?.id, member.id)
                }
            }
        }
    }

    func testAnyNewlyConfirmedMemberExcludesItsWholeMovementWithoutHidingOtherGroups() {
        let groups = newlyConfirmedGroups()
        let all = groups.flatMap { $0.members }
        let representatives = Set(groups.map { $0.members[0].id })
        for group in groups {
            for member in group.members {
                let selected: Set<UUID> = [member.id]
                XCTAssertEqual(ExerciseSelectionCatalog.expandedExclusions(selected, in: all),
                    Set(group.members.map(\.id)), member.name)
                XCTAssertEqual(Set(ExerciseSelectionCatalog.options(in: all, query: "", excluding: selected).map(\.id)),
                    representatives.subtracting([group.members[0].id]), member.name)
                for query in group.queries {
                    XCTAssertTrue(ExerciseSelectionCatalog.options(in: group.members, query: query, excluding: selected).isEmpty)
                }
                XCTAssertTrue(ExerciseSelectionCatalog.project(group.members, in: all, excluding: selected).isEmpty)
                XCTAssertNil(ExerciseSelectionCatalog.selection(for: member, in: all, excluding: selected))
            }
        }
    }

    func testNewlyConfirmedGroupsStopProjectingWhenAnyMemberDefinitionDrifts() {
        let edits: [(Exercise) -> Void] = [
            { $0.name += " 自定义变式" },
            { $0.equipment += " 另一器械" },
            { $0.muscleGroup += " 自定义肌群" },
            { $0.volumeUnit = .count },
            { $0.volumeUnitRaw = "unsupported-unit" }
        ]
        for groupIndex in newlyConfirmedGroups().indices {
            for memberIndex in newlyConfirmedGroups()[groupIndex].members.indices {
                for edit in edits {
                    let members = newlyConfirmedGroups()[groupIndex].members
                    edit(members[memberIndex])
                    XCTAssertEqual(Set(ExerciseSelectionCatalog.options(in: members, query: "").map(\.id)),
                        Set(members.map(\.id)), members[memberIndex].name)
                    XCTAssertEqual(ExerciseSelectionCatalog.expandedExclusions([members[0].id], in: members),
                        [members[0].id])
                    XCTAssertEqual(ExerciseSelectionCatalog.selection(for: members[1], in: members)?.id, members[1].id)
                }
            }
        }
    }

    func testNewlyConfirmedMovementsPreserveDefinitionsAndUseOnlyRepresentativeHistory() throws {
        let groups = newlyConfirmedGroups()
        let all = groups.flatMap { $0.members }
        let container = try ModelContainer(for: Exercise.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        all.forEach(context.insert)
        try context.save()
        let fieldsBefore = all.map { [$0.id.uuidString, $0.name, $0.equipment, $0.muscleGroup,
            $0.volumeUnitRaw ?? "nil", $0.terminologyCanonicalID ?? "nil",
            $0.terminologyDecisionRaw ?? "nil", $0.retiredExerciseIDsJSON ?? "nil"] }
        let identitiesBefore = all.map(\.historyIdentityIDs)
        let date = Date.now.addingTimeInterval(-7200)
        for group in groups {
            let historyMembers = [group.members[0], group.members[1]]
            let session = WorkoutSession(templateName: "原始独立历史", plannedDate: date, startedAt: date,
                completedAt: date.addingTimeInterval(600), status: .completed)
            let snapshots = historyMembers.enumerated().map { index, exercise in
                SessionExercise(sessionID: session.id, exerciseID: exercise.id, exerciseName: exercise.name,
                    order: index, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: index == 0 ? 4 : 99,
                    restSeconds: 90, muscleGroup: exercise.muscleGroup, volumeUnit: .kilogram,
                    equipmentSnapshot: exercise.equipment)
            }
            let logs = snapshots.map { snapshot in
                SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID,
                    setNumber: 1, targetWeight: snapshot.targetWeight, targetReps: 8,
                    actualWeight: snapshot.targetWeight, actualReps: 8, rir: nil, isCompleted: true,
                    completedAt: date.addingTimeInterval(600), targetWeightSide: .bilateral,
                    targetRepsSide: .bilateral, actualEntrySource: .manual)
            }
            let selection = try XCTUnwrap(ExerciseSelectionCatalog.selection(for: group.members[1], in: all))
            let draft = ExerciseSetupDraft.suggested(for: selection, sessions: [session],
                sessionExercises: snapshots, setLogs: logs, preferredSetCount: 1)
            XCTAssertEqual(selection.id, group.members[0].id)
            XCTAssertEqual(draft.plannedSets.first?.weight, 4, selection.name)
            XCTAssertEqual(logs.map(\.actualWeight), [4, 99])
            XCTAssertEqual(snapshots.map(\.exerciseID), historyMembers.map(\.id))
        }
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(all.map { [$0.id.uuidString, $0.name, $0.equipment, $0.muscleGroup,
            $0.volumeUnitRaw ?? "nil", $0.terminologyCanonicalID ?? "nil",
            $0.terminologyDecisionRaw ?? "nil", $0.retiredExerciseIDsJSON ?? "nil"] }, fieldsBefore)
        XCTAssertEqual(all.map(\.historyIdentityIDs), identitiesBefore)
        for exercise in all {
            XCTAssertEqual(exercise.historyIdentityIDs, [exercise.id])
        }
    }

    func testConfirmedLongBarPulldownCombinesOnlyMatchingHistoricalSets() throws {
        let members = longBarPulldowns()
        let firstDay = Date(timeIntervalSince1970: 1_790_000_000)
        let secondDay = firstDay.addingTimeInterval(86_400)
        let first = WorkoutSession(templateName: "背部", plannedDate: firstDay, startedAt: firstDay, status: .completed)
        let second = WorkoutSession(templateName: "背部", plannedDate: secondDay, startedAt: secondDay, status: .completed)
        let discarded = WorkoutSession(templateName: "背部", plannedDate: secondDay, startedAt: secondDay, status: .discarded)
        var snapshots: [SessionExercise] = []
        var logs: [SetLog] = []

        func record(in session: WorkoutSession, id: UUID, name: String, weight: Double, reps: Int,
                    unit: ExerciseVolumeUnit = .kilogram, side: MeasurementSide = .unknown,
                    completed: Bool = true, warmup: Bool = false) {
            let snapshot = SessionExercise(sessionID: session.id, exerciseID: id, exerciseName: name,
                order: snapshots.count, targetSets: 1, minReps: reps, maxReps: reps, targetWeight: weight,
                restSeconds: 90, muscleGroup: "背部", volumeUnit: unit)
            snapshots.append(snapshot)
            logs.append(SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: id,
                setNumber: 1, targetWeight: weight, targetReps: reps, actualWeight: weight, actualReps: reps,
                isWarmup: warmup, isCompleted: completed, actualWeightSide: side))
        }

        let english = members[0]
        let chinese = members[1]
        record(in: first, id: chinese.id, name: chinese.name, weight: 25, reps: 10, side: .single)
        record(in: first, id: english.id, name: "双滑轮高位下拉，背阔肌", weight: 30, reps: 8)
        record(in: second, id: english.id, name: english.name, weight: 35, reps: 10)
        record(in: second, id: UUID(), name: chinese.name, weight: 20, reps: 6)
        record(in: second, id: english.id, name: "自定义宽握变式", weight: 22, reps: 5)
        record(in: second, id: chinese.id, name: chinese.name, weight: 0, reps: 7, unit: .count)
        record(in: second, id: chinese.id, name: chinese.name, weight: 15, reps: 10, warmup: true)
        record(in: second, id: english.id, name: english.name, weight: 40, reps: 10, completed: false)
        record(in: discarded, id: english.id, name: english.name, weight: 42, reps: 10)

        let trends = TrainingMetrics.volumeTrends(sessions: [first, second, discarded],
            sessionExercises: snapshots, exercises: [], setLogs: logs)
        let merged = try XCTUnwrap(trends.exercises.first { $0.sessionCount == 2 })
        XCTAssertEqual(merged.name, "双滑轮高位下拉")
        XCTAssertEqual(merged.unit, .kilogram)
        XCTAssertEqual(merged.points.map(\.volume), [490, 350])
        XCTAssertEqual(merged.points.map(\.sessionCount), [1, 1])
        XCTAssertEqual(merged.completedSets, 3)
        XCTAssertEqual(merged.totalVolume, 840)
        XCTAssertEqual(trends.exercises.filter { $0.key != merged.key }.map(\.totalVolume).sorted(), [7, 110, 120])
        XCTAssertEqual(trends.overall.reduce(0) { $0 + $1.volume }, 1070)
        XCTAssertEqual(logs.map(\.actualWeight), [25, 30, 35, 20, 22, 0, 15, 40, 42])
        XCTAssertEqual(logs.map(\.actualReps), [10, 8, 10, 6, 5, 7, 10, 10, 10])
        XCTAssertEqual(logs.first?.actualWeightSide, .single)
    }

    func testBothLongBarPulldownDefinitionsUseTheSameBundledImage() throws {
        let members = longBarPulldowns()
        let english = try XCTUnwrap(ExerciseArtwork.image(exerciseID: members[0].id, name: members[0].name))
        let chinese = try XCTUnwrap(ExerciseArtwork.image(exerciseID: members[1].id, name: members[1].name))
        XCTAssertEqual(english.pngData(), chinese.pngData())
        XCTAssertNil(ExerciseArtwork.image(exerciseID: UUID(), name: members[1].name))
    }

    func testFrozenUpperWeekPlanSnapshotAliasesResolveArtworkAndTechniqueGuides() throws {
        let cases: [(id: String, snapshotName: String, rawName: String)] = [
            ("D500EAB2-975C-490E-8D9E-748ACC80005A", "双滑轮高位下拉", "Dual Pulley Pulldown"),
            ("4C85BA54-D137-4C8E-9141-A4FD10CD8779", "低位滑轮划船", "Pulley Low Row"),
            ("C49D988B-D665-4CD8-B7A2-7F317577A59C", "杠铃划船", "Barbell Row"),
            ("7E0AA555-3DC7-4B85-AC39-658B8C8785FB", "绳索弯举", "Cable arm curl"),
            ("8C2B39A3-8F47-413E-BC5F-93EC3CB313DA", "史密斯平卧推", "Smith Bench Press"),
            ("C79CFAC1-F36F-48B4-9414-CFD5DDBA36F5", "双滑轮低位划船", "Dual Pulley Low Row"),
            ("F4EDE59A-9061-48B9-97E1-C7F3677615F5", "站姿双臂哑铃侧平举", "Dumbbell Side Pull")
        ]
        for item in cases {
            let id = try XCTUnwrap(UUID(uuidString: item.id))
            let expectedArtwork = try XCTUnwrap(ExerciseArtworkView.resolvedImage(exerciseID: id, name: item.rawName),
                "缺少基线图示：\(item.id)／\(item.rawName)")
            let snapshotArtwork = try XCTUnwrap(ExerciseArtworkView.resolvedImage(exerciseID: id, name: item.snapshotName),
                "计划快照名缺少图示：\(item.id)／\(item.snapshotName)")
            XCTAssertEqual(snapshotArtwork.pngData(), expectedArtwork.pngData(),
                "计划快照名应与库原名显示同一张图示：\(item.snapshotName)")
            XCTAssertNil(ExerciseArtworkView.resolvedImage(exerciseID: UUID(), name: item.snapshotName),
                "计划快照名不得脱离UUID命中图示")
            XCTAssertNil(ExerciseArtworkView.resolvedImage(exerciseID: id, name: item.snapshotName + "改名"),
                "改名后不得隐式沿用原图")

            let expectedGuide = try XCTUnwrap(
                ExerciseTechniqueCatalog.bundledPersonalEntry(id: id, rawName: item.rawName, equipment: "")?.guide,
                "缺少基线动作说明：\(item.id)／\(item.rawName)"
            )
            let snapshotGuide = try XCTUnwrap(
                ExerciseTechniqueCatalog.bundledPersonalEntry(id: id, rawName: item.snapshotName, equipment: "")?.guide,
                "计划快照名缺少动作说明：\(item.id)／\(item.snapshotName)"
            )
            XCTAssertEqual(snapshotGuide, expectedGuide, "计划快照名应与库原名命中同一份动作说明：\(item.snapshotName)")
        }
    }

    private func newlyConfirmedGroups() -> [(members: [Exercise], queries: [String])] {
        [
            (members: [
                phoneDefinition("C1BB8E6C-AF6C-421A-8001-51F2CA873587", "腿弯举", equipment: "器械", muscleGroup: "腿部", rawUnit: nil, canonicalID: "machine_leg_curl", decisionRaw: nil),
                phoneDefinition("62B46047-BCE1-45F0-B53E-73A58771C9F9", "Leg Curl", equipment: "未记录", muscleGroup: "其他"),
                phoneDefinition("F4BEA1AD-7CE9-490F-B333-6928F25C417D", "Leg Curl（本次变式待确认）", equipment: "未记录", muscleGroup: "腿部")
            ], queries: ["Leg Curl", "Leg Curl（本次变式待确认）", "站姿腿弯举", "腿弯举"]),
            (members: [
                phoneDefinition("08F996C2-F996-40FD-B69C-6BDD064EA720", "罗马尼亚硬拉", equipment: "杠铃", muscleGroup: "腿部", rawUnit: nil, canonicalID: "barbell_romanian_deadlift", decisionRaw: nil),
                phoneDefinition("DE549771-E9BB-40C6-B975-C2C32D62BFBF", "RDL / 硬拉", equipment: "未记录", muscleGroup: "其他")
            ], queries: ["RDL / 硬拉", "杠铃罗马尼亚硬拉", "罗马尼亚硬拉"]),
            (members: [
                phoneDefinition("7ECFB763-BEDB-4D13-B6F5-0572098CF874", "绳索卷腹", equipment: "龙门架", muscleGroup: "核心", rawUnit: nil, canonicalID: "cable_crunch", decisionRaw: nil),
                phoneDefinition("87270BEA-2C8B-5B64-B02E-C1C01759A0A9", "绳索跪姿卷腹", equipment: "龙门架", muscleGroup: "核心")
            ], queries: ["绳索卷腹", "绳索跪姿卷腹", "跪姿绳索卷腹"]),
            (members: [
                phoneDefinition("FB7C64D1-B80D-44DF-834D-FBCB7B5F9F30", "绳索侧平举", equipment: "龙门架", muscleGroup: "肩部", rawUnit: nil, canonicalID: "cable_lateral_raise", decisionRaw: nil),
                phoneDefinition("C896A8F9-8EDE-4351-AD7B-BF83EA8FF7B1", "Cable shoulder Side pull", equipment: "龙门架", muscleGroup: "肩部"),
                phoneDefinition("2CAEEDE2-C25B-453B-9565-F89E59224B96", "Cable 中束平举", equipment: "绳索", muscleGroup: "肩部")
            ], queries: ["Cable shoulder Side pull", "Cable 中束平举", "站姿单臂绳索侧平举", "绳索侧平举"]),
            (members: [
                phoneDefinition("10184913-892F-4544-96AD-E400AC2FE5BE", "cable 前束平举", equipment: "绳索", muscleGroup: "肩部"),
                phoneDefinition("BA327B41-55AD-49F7-BFB2-B948135635B2", "Cable shoulder Front pull", equipment: "龙门架", muscleGroup: "肩部")
            ], queries: ["Cable shoulder Front pull", "cable 前束平举", "站姿单臂绳索前平举"]),
            (members: [
                phoneDefinition("2C163375-94CB-44DB-9341-668F3AE7430F", "绳索躯干旋转", equipment: "龙门架", muscleGroup: "核心", rawUnit: nil, canonicalID: "cable_trunk_rotation", decisionRaw: nil),
                phoneDefinition("CC35AC20-95A0-4F3C-AFF8-2092AF0775A8", "绳索伸展转体", equipment: "龙门架", muscleGroup: "核心")
            ], queries: ["站姿水平绳索转体", "绳索伸展转体", "绳索躯干旋转"]),
            (members: [
                phoneDefinition("BD5C2D02-F0F5-4D42-B109-879EE8A5A6AD", "上斜凳胸托哑铃划船", equipment: "哑铃", muscleGroup: "背部"),
                phoneDefinition("2A537663-8911-4EE7-A6DB-FA65878C9DAC", "胸托划船", equipment: "器械或哑铃", muscleGroup: "背部")
            ], queries: ["上斜凳胸托哑铃划船", "胸托划船"]),
            (members: [
                phoneDefinition("270D5AE7-50F8-41ED-8A7E-8AE62576A607", "杠铃卧推", equipment: "杠铃", muscleGroup: "胸部", rawUnit: nil, canonicalID: "barbell_bench_press", decisionRaw: nil),
                phoneDefinition("C3416BB2-3263-4530-84A0-5B186CB34D62", "Bench press", equipment: "未记录", muscleGroup: "胸部")
            ], queries: ["Bench press", "杠铃卧推"]),
            (members: [
                phoneDefinition("A9C027F7-35D5-42A3-A5F8-B5CBE7EECF80", "上斜卧推", equipment: "杠铃", muscleGroup: "胸部", rawUnit: nil, canonicalID: "incline_barbell_bench_press", decisionRaw: nil),
                phoneDefinition("87C20684-F42E-4B45-A593-EB6938A83970", "Inclined Bench Press", equipment: "未记录", muscleGroup: "胸部")
            ], queries: ["Inclined Bench Press", "上斜卧推", "上斜杠铃卧推"]),
            (members: longBarPulldowns(), queries: ["Dual Pulley Pulldown", "双滑轮高位下拉"])
        ]
    }

    private func longBarPulldowns() -> [Exercise] {
        [phoneDefinition("D500EAB2-975C-490E-8D9E-748ACC80005A", "Dual Pulley Pulldown", equipment: "未记录", muscleGroup: "背部"),
         phoneDefinition("634F2176-1479-4058-B436-3EFE90DFED0A", "双滑轮高位下拉", equipment: "双滑轮器械", muscleGroup: "背部")]
    }

    private func phoneDefinition(_ id: String, _ name: String, equipment: String, muscleGroup: String,
                                 rawUnit: String? = "kilogram", canonicalID: String? = nil,
                                 decisionRaw: String? = "pending") -> Exercise {
        let exercise = Exercise(id: UUID(uuidString: id)!, name: name, muscleGroup: muscleGroup, equipment: equipment)
        exercise.volumeUnitRaw = rawUnit
        exercise.terminologyCanonicalID = canonicalID
        exercise.terminologyDecisionRaw = decisionRaw
        return exercise
    }

    private func raises() -> [Exercise] {
        [Exercise(id: raiseID, name: "哑铃侧平举", muscleGroup: "肩部", equipment: "哑铃"),
         Exercise(id: aliasID, name: "Dumbbell Side Pull", muscleGroup: "肩部", equipment: "哑铃")]
    }
}
