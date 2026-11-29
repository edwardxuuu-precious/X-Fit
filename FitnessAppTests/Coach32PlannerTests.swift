import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class Coach32PlannerTests: XCTestCase {
    let zone = TimeZone.current
    private func catalog() -> [CoachWeekCatalogItem] {
        let rows = [("史密斯卧推","胸部","史密斯机"), ("上斜哑铃卧推","胸部","哑铃"),
            ("MTS器械下斜推胸","胸部","MTS下斜推胸机"), ("站姿绳索夹胸","胸部","龙门架"),
            ("器械肩推","肩部","器械"), ("哑铃侧平举","肩部","哑铃"), ("器械反向飞鸟","肩部","器械"),
            ("坐姿哑铃侧平举","肩部","哑铃"), ("双滑轮高位下拉","背部","双滑轮器械"),
            ("双滑轮低位划船","背部","双滑轮器械"), ("胸托T-Bar划船","背部","胸托T-Bar划船机"),
            ("直臂下压","背部","龙门架"), ("哑铃弯举","手臂","哑铃"), ("锤式弯举","手臂","哑铃"),
            ("绳索下压","手臂","龙门架"), ("绳索过顶臂屈伸","手臂","龙门架"),
            ("绳索跪姿卷腹","核心","龙门架"), ("负重仰卧起坐","核心","负重片"),
            ("垫高绳索站姿侧屈","核心","龙门架"), ("站姿水平伐木","核心","龙门架"),
            ("腿举","腿部","器械"), ("腿屈伸","腿部","器械"), ("哈克深蹲","腿部","哈克深蹲机"),
            ("深蹲","腿部","杠铃"), ("罗马尼亚硬拉","腿部","杠铃"), ("器械臀推","臀部","臀推机"),
            ("坐姿腿弯举","腿部","坐姿腿弯举机"), ("罗马椅髋伸","臀部","罗马椅＋可选负重片")]
        return rows.enumerated().map { index,row in
            let id = UUID(uuidString: String(format: "20261117-0032-4000-8000-%012d",index))!
            let evidence = Coach32Planner.roleEvidence(name: row.0,equipment: row.2,canonicalID: nil,exerciseID: id,unit: .kilogram)
            return CoachWeekCatalogItem(id: id,name: row.0,muscle: row.1,equipment: row.2,unit: .kilogram,approvedCanonicalID: nil,approvedName: nil,archived: false,roles: evidence.roles,roleSource: evidence.source)
        }
    }
    private func input(_ rows: [CoachWeekCatalogItem]? = nil, start: String = "2026-11-30", history: [CoachWeekActual] = [],
                       lowerBodyPlanning: LowerBodyPlanningPreference? = nil, lowerBodyFrom: String? = nil) -> CoachWeekInput {
        var snapshot = TrainingPreferenceSnapshot.weekdayFocused
        snapshot.revisionCode = "TP-20261117-10";snapshot.splitStyle = .upperLowerAlternating
        snapshot.strengthDaysPerWeek = 3;snapshot.totalCardioSessionsPerWeek = 2
        snapshot.strengthSessionPolicy = .normalEightWithTargetCompound
        snapshot.lowerBodyPlanning = lowerBodyPlanning
        let keys = CoachWeekService.dateKeys(start: TrainingLocalDate.date(start,timeZone: zone)!,zone: zone)
        let preferences = keys.map { day in
            var effective = snapshot
            if let lowerBodyFrom, day < lowerBodyFrom { effective.lowerBodyPlanning = nil }
            if effective.lowerBodyPlanning != nil { effective.revisionCode = LowerBodyPlanningPreference.revisionCode }
            return CoachWeekPreference(localDay: day, revisionID: nil, code: effective.revisionCode, snapshot: effective)
        }
        return CoachWeekInput(startDay: start,timeZone: zone.identifier,methodVersion: Coach32Planner.methodVersion,
            personalRuleVersion: CoachWeekService.personalRuleVersion,preferences: preferences,exception: nil,catalog: rows ?? catalog(),history: history,existing: [],recovery: [],unknowns: [],capturedLocalDay: start)
    }
    private func request(_ focus: String = "胸背肩综合", input value: CoachWeekInput? = nil) -> Coach32Request {
        let value = value ?? input()
        return Coach32Request(input: value,goal: CoachWeekGoal(localDay: value.startDay,kind: .strength,focus: focus,reason: "合成规则验证"))
    }

    func testConfirmedLowerBodyPlanUsesStandingCurlAndOrdersCoreAndCompoundWork() throws {
        let rows: [(String, String, String, String, ExerciseVolumeUnit)] = [
            ("A5C2FC39-AF50-5B53-881D-F57155843020", "侧平板支撑", "核心", "自重", .second),
            ("8F3E774F-DFEB-43CA-8755-E12CBC23BEFA", "哈克深蹲", "腿部", "哈克深蹲机", .kilogram),
            ("08F996C2-F996-40FD-B69C-6BDD064EA720", "罗马尼亚硬拉", "腿部", "杠铃", .kilogram),
            ("56A219E5-1719-428A-B4BC-FE565C0A7B52", "悬垂举腿", "核心", "自重", .count),
            ("C1BB8E6C-AF6C-421A-8001-51F2CA873587", "腿弯举", "腿部", "器械", .kilogram),
            ("6286093F-FED4-44C2-974D-F10862BADA3C", "半蹲髋外展", "臀部", "固定器械", .kilogram),
            ("FC230B90-0405-492D-BF30-4C391C803578", "Abductor machine", "腿部", "髋内收器械", .kilogram),
            ("11111111-0000-4000-8000-000000000001", "站姿提踵", "腿部", "器械", .kilogram)
        ]
        let additionalCatalog = rows.map { rawID, name, muscle, equipment, unit in
            let id = UUID(uuidString: rawID)!
            let evidence = Coach32Planner.roleEvidence(name: name, equipment: equipment, canonicalID: nil,
                exerciseID: id, unit: unit, lowerBodyPlanning: .standingCurlAndCoreOpening)
            return CoachWeekCatalogItem(id: id, name: name, muscle: muscle, equipment: equipment, unit: unit,
                approvedCanonicalID: nil, approvedName: nil, archived: false, roles: evidence.roles, roleSource: evidence.source)
        }
        let baseCatalog = catalog().filter { !["哈克深蹲", "罗马尼亚硬拉"].contains($0.name) }
        var snapshot = input(baseCatalog + additionalCatalog, lowerBodyPlanning: .standingCurlAndCoreOpening)
        snapshot.sourceRuleVersions = [CoachWeekInput.prOnlyRIRRule, LowerBodyPlanningPreference.ruleCode]
        let req = request("腿部综合", input: snapshot)
        let result = CoachWeekService.makeAlternatingStrength(day: req.goal.localDay, goal: req.goal, input: req.input, priorDays: [])
        XCTAssertEqual(result.blockers, [])
        XCTAssertEqual(result.movements.prefix(4).map { $0.exercise.catalogName }, ["侧平板支撑", "哈克深蹲", "罗马尼亚硬拉", "悬垂举腿"])
        XCTAssertEqual(result.movements.count, 8)
        XCTAssertEqual(result.movements.reduce(0) { $0 + $1.exercise.plannedSets.count }, 32)
        XCTAssertEqual(result.movements[1].roles, ["膝主导"])
        XCTAssertEqual(result.movements[2].roles, ["髋铰链"])
        let curl = try XCTUnwrap(result.movements.first { $0.id == LowerBodyPlanningPreference.standingCurlID })
        XCTAssertEqual(curl.exercise.displayTitle, "站姿腿弯举")
        XCTAssertNotNil(ExerciseArtwork.image(exerciseID: curl.id, name: curl.exercise.catalogName))
        XCTAssertTrue(curl.exercise.plannedSets.allSatisfy { $0.weight == 0 && $0.repsSide == .single })
        XCTAssertFalse(result.movements.contains { $0.exercise.catalogName == "坐姿腿弯举" || $0.exercise.catalogName == "高翻" })
        let time = Coach32Planner.timeline(result, input: snapshot)
        let firstGroup = try XCTUnwrap(time.intervals.first)
        XCTAssertEqual(firstGroup.exerciseID, result.movements[0].id)
        XCTAssertEqual(firstGroup.endSeconds - firstGroup.startSeconds, 20 + 20 + 30)
        XCTAssertEqual(CoachWeekService.revalidateStrength(result, input: snapshot), result)

        let schema = Schema([Exercise.self, TrainingPreferenceRevision.self, WorkoutTemplate.self,
            TemplateExercise.self, ScheduledWorkout.self, WorkoutSession.self, SessionExercise.self, SetLog.self])
        let container = try ModelContainer(for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext
        for movement in result.movements {
            let draft = movement.exercise
            context.insert(Exercise(id: draft.catalogExerciseID, name: draft.catalogName,
                muscleGroup: "腿部", equipment: draft.equipment, volumeUnit: draft.volumeUnit))
        }
        let activation = FatLossCalendar.date(2026, 11, 26)
        let old = try XCTUnwrap(input().preferences.first?.snapshot)
        let oldRevision = try TrainingPreferenceService.append(snapshot: old, effectiveAt: activation.addingDays(-1),
            reason: "旧口径测试", in: context)
        let oldSnapshot = oldRevision.snapshotJSON
        XCTAssertNil(try TrainingPreferenceService.ensureLowerBodyPlanningPreference(in: context, on: activation.addingDays(-1)))
        let preference = try XCTUnwrap(TrainingPreferenceService.ensureLowerBodyPlanningPreference(in: context, on: activation))
        XCTAssertEqual(preference.revisionCode, LowerBodyPlanningPreference.revisionCode)
        XCTAssertEqual(try TrainingPreferenceService.ensureLowerBodyPlanningPreference(in: context, on: activation)?.id, preference.id)
        XCTAssertEqual(oldRevision.snapshotJSON, oldSnapshot)
        let source = "下肢综合排程回读 · 隔离测试"
        let packet = ConfirmedDailyTrainingPlanPacket(version: 1, id: UUID(), localDay: result.localDay,
            timeZoneIdentifier: zone.identifier, title: "下肢综合＋核心", preferenceRevisionCode: preference.revisionCode,
            confirmedAt: .now, confirmationReference: "下肢编排回读测试", sourceMarkdown: source,
            sourceSHA256: ConfirmedTrainingPlanService.digest(Data(source.utf8)),
            guidance: result.rationale.joined(separator: " "), exercises: result.movements.map(\.exercise))
        let preview = try ConfirmedDailyTrainingPlanService.preview(packet, in: context)
        XCTAssertEqual(preview.conflicts, [])
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.apply(expectedPreview: preview, in: context).newScheduleCount, 1)
        let readback = try XCTUnwrap(ConfirmedDailyTrainingPlanService.readback(id: packet.id, in: ModelContext(container)))
        XCTAssertEqual(readback.packet.exercises, packet.exercises)
        XCTAssertEqual(readback.schedule.exercises.map(\.exerciseID), result.movements.map(\.id))
        XCTAssertEqual(readback.schedule.exercises.first?.plannedSets.first?.repsSide, .single)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 0)

        let missing = input(baseCatalog + additionalCatalog.filter { $0.id != curl.id },
            lowerBodyPlanning: .standingCurlAndCoreOpening)
        let blocked = Coach32Planner.generate(request("腿部综合", input: missing))
        XCTAssertTrue(blocked.issues.contains { $0.contains("缺少本人确认的站姿腿弯举") })
        XCTAssertFalse(blocked.day.movements.contains { $0.exercise.catalogName == "坐姿腿弯举" })
        let legacy = Coach32Planner.generate(request("腿部综合", input: input(baseCatalog + additionalCatalog)))
        XCTAssertFalse(legacy.day.movements.contains { $0.id == curl.id })
        XCTAssertFalse(legacy.issues.contains { $0.contains("缺少本人确认的站姿腿弯举") })

        let boundary = input(baseCatalog + additionalCatalog, start: "2026-11-23",
            lowerBodyPlanning: .standingCurlAndCoreOpening, lowerBodyFrom: "2026-11-26")
        let former = Coach32Planner.generate(request("腿部综合", input: boundary))
        XCTAssertEqual(former.day.movements.map(\.id), legacy.day.movements.map(\.id))
        let firstNewDay = CoachWeekGoal(localDay: "2026-11-26", kind: .strength, focus: "腿部综合", reason: "生效日复核")
        let current = Coach32Planner.generate(Coach32Request(input: boundary, goal: firstNewDay))
        XCTAssertEqual(current.day.movements.prefix(4).map(\.id), result.movements.prefix(4).map(\.id))
        XCTAssertTrue(current.day.movements.contains { $0.id == curl.id })
    }

    func testNormalEightByFourCompositionAndAllVersionedRoutes() throws {
        for focus in ["胸","胸肩","背","背腹","胸背肩综合","肩"] {
            let req = request(focus)
            let result = Coach32Planner.generate(req)
            XCTAssertEqual(result.day.movements.count,8,focus)
            XCTAssertEqual(result.day.movements.flatMap { $0.exercise.plannedSets }.count,32)
            XCTAssertEqual(result.issues,[],focus)
            if focus.contains("胸") && focus != "胸背肩综合" { XCTAssertTrue(result.day.movements.contains { $0.roles.contains("肘伸") }) }
            if focus.contains("背") { XCTAssertTrue(result.day.movements.contains { $0.roles.contains("肘屈") }) }
            let viaService = CoachWeekService.makeAlternatingStrength(day: req.goal.localDay,goal: req.goal,input: req.input,priorDays: [])
            XCTAssertEqual(viaService.movements.count,8)
            XCTAssertEqual(CoachWeekService.revalidateStrength(viaService,input: req.input),viaService)
            let week = try CoachWeekService.generate(input: req.input,goals: [req.goal],now: TrainingLocalDate.date(req.input.startDay,timeZone: zone)!)
            let regenerated = try CoachWeekService.regenerateDay(week,goal: req.goal)
            XCTAssertEqual(regenerated.first?.movements.count,8)
        }
        let result = Coach32Planner.generate(request()).day
        XCTAssertEqual(result.movements.filter { $0.roles.contains("肘屈") }.count,1)
        XCTAssertEqual(result.movements.filter { $0.roles.contains("肘伸") }.count,1)
        XCTAssertEqual(result.movements.filter { $0.roles.contains("腹部") }.count,1)
        XCTAssertEqual(Set(result.movements.map(\.id)).count,8)
    }

    func testPROnlyRuleUsesComparableCompletedGroupsWithoutRIRAndKeepsLegacyBehavior() throws {
        let rows = catalog()
        let bench = try XCTUnwrap(rows.first { $0.name == "史密斯卧推" })
        let actual = zip([30.0, 35.0, 40.0, 45.0], [14, 12, 10, 7]).map { weight, reps in
            CoachActualSet(id: UUID(), weight: weight, reps: reps, rir: nil,
                weightSide: .single, repsSide: .bilateral, completed: true, warmup: false)
        }
        let history = CoachWeekActual(id: UUID(), sessionID: UUID(), localDay: "2026-11-23", exerciseID: bench.id,
            name: bench.name, equipment: bench.equipment, unit: .kilogram, plannedSets: [], actual: actual, feedback: "",
            loadConvention: "每侧片重，不含杆", classificationKnown: true)
        var newInput = input(rows, history: [history])
        let oldRequest = request(input: newInput)
        let legacyDay = Coach32Planner.generate(oldRequest).day
        let legacyBench = Coach32Planner.replacement(try XCTUnwrap(legacyDay.movements.first), with: bench, request: oldRequest)
        XCTAssertEqual(legacyBench.exercise.plannedSets.map(\.weight), [0, 0, 0, 0])
        XCTAssertEqual(legacyBench.exercise.plannedSets.map { $0.prescription?.rirLower }, [2, 1, 1, 1])

        newInput.sourceRuleVersions = [CoachWeekInput.prOnlyRIRRule]
        let newRequest = request(input: newInput)
        let newDay = Coach32Planner.generate(newRequest).day
        XCTAssertEqual(Coach32Planner.assess(newRequest, proposal: newDay).issues, [])
        XCTAssertTrue(newDay.movements.flatMap { $0.exercise.plannedSets }.allSatisfy {
            $0.prescription?.rirLower == nil && $0.prescription?.rirUpper == nil
        })
        let newBench = Coach32Planner.replacement(try XCTUnwrap(newDay.movements.first), with: bench, request: newRequest)
        XCTAssertEqual(newBench.exercise.plannedSets.map(\.weight), [30, 35, 40, 0])
        XCTAssertTrue(newBench.exercise.plannedSets.allSatisfy { $0.actualDefaultPolicy == .blank })
        XCTAssertEqual(Coach32Planner.assess(oldRequest, proposal: legacyDay).day, legacyDay)
        XCTAssertNotEqual(try CoachWeekService.fingerprint(newInput), try CoachWeekService.fingerprint(oldRequest.input))
    }

    func testSeven31DuplicateCanonicalAndClearedBlockersReject() throws {
        let req = request(), normal = Coach32Planner.generate(req).day
        var bad = normal; bad.movements.removeLast(); bad.blockers = []
        XCTAssertFalse(Coach32Planner.assess(req,proposal: bad).issues.isEmpty)
        bad = normal; bad.movements[0].exercise.plannedSets.removeLast(); bad.blockers = []
        XCTAssertFalse(Coach32Planner.assess(req,proposal: bad).issues.isEmpty)
        bad = normal; bad.movements[1] = bad.movements[0]
        XCTAssertFalse(Coach32Planner.assess(req,proposal: bad).issues.isEmpty)
        bad = normal; bad.movements.firstIndex { $0.roles.contains("肘伸") }.map { bad.movements.remove(at: $0) }
        XCTAssertFalse(Coach32Planner.assess(req,proposal: bad).issues.isEmpty)
    }

    func testAdjustedCanReduceDesignatedMainAndOmitSlotButNeedsExactDeltaDateReasonBaseline() throws {
        let req = request(), normal = Coach32Planner.generate(req).day
        let main = try XCTUnwrap(normal.movements.first { $0.roles.contains("水平推") })
        let arm = try XCTUnwrap(normal.movements.first { $0.roles.contains("肘伸") })
        let changes: [Coach32DoseChange] = [.retainSets(exerciseID: main.id,setIDs: Array(main.exercise.plannedSets.prefix(2)).map(\.id)),.omit(exerciseID: arm.id)]
        let adjusted = try Coach32Planner.adjusted(normal,changes: changes,reason: "本日时间调整",input: req.input)
        XCTAssertEqual(Coach32Planner.assess(req,proposal: adjusted).issues,[])
        XCTAssertEqual(adjusted.movements.count,7)
        XCTAssertEqual(adjusted.movements.first { $0.id == main.id }?.exercise.plannedSets.count,2)
        var undeclared = adjusted; undeclared.movements[0].exercise.plannedSets[0].weight = 10
        XCTAssertTrue(Coach32Planner.assess(req,proposal: undeclared).issues.contains { $0.contains("未声明") })
        for mutation in 0..<4 {
            var bad = adjusted
            if case .adjusted(var a) = bad.coach32!.disposition {
                switch mutation {
                case 0: a.reason = " \n"
                case 1: a.localDay = "2026-12-01"
                case 2: a.baselineDigest = String(repeating: "0",count: 64)
                default: a.baseline.removeLast();a.baselineDigest = try Coach32Planner.baselineDigest(a.baseline)
                }
                bad.coach32?.disposition = .adjusted(a)
            }
            XCTAssertFalse(Coach32Planner.assess(req,proposal: bad).issues.isEmpty)
        }
        var newDate = adjusted;newDate.localDay = "2026-12-01"
        var tomorrow = req;tomorrow.goal.localDay = newDate.localDay
        XCTAssertFalse(Coach32Planner.assess(tomorrow,proposal: newDate).issues.isEmpty)
        XCTAssertEqual(Coach32Planner.generate(req).day.movements.count,8)
        XCTAssertThrowsError(try Coach32Planner.adjusted(normal,changes: [.retainSets(exerciseID: main.id,setIDs: [])],reason: "空组",input: req.input))
    }

    func testReplacementUsesNewIdentityAndCannotBorrowOldLoadOrSource() throws {
        let req = request(), normal = Coach32Planner.generate(req).day
        let arm = try XCTUnwrap(normal.movements.first { $0.roles.contains("肘伸") })
        let other = try XCTUnwrap(req.input.catalog.first { $0.id != arm.id && $0.roles.contains("肘伸") })
        var replacement = Coach32Planner.replacement(arm,with: other,request: req)
        let changed = try Coach32Planner.adjusted(normal,changes: [.substitute(exerciseID: arm.id,replacement: replacement)],reason: "本日同任务替换",input: req.input)
        XCTAssertEqual(Coach32Planner.assess(req,proposal: changed).issues,[])
        replacement.exercise.plannedSets[0].weight = 20
        replacement.exercise.plannedSets[0].weightSide = .single
        let borrowed = try Coach32Planner.adjusted(normal,changes: [.substitute(exerciseID: arm.id,replacement: replacement)],reason: "替换",input: req.input)
        XCTAssertTrue(Coach32Planner.assess(req,proposal: borrowed).issues.contains { $0.contains("替换动作缺少") })
        replacement.exercise.equipment = "伪造来源"
        let forged = try Coach32Planner.adjusted(normal,changes: [.substitute(exerciseID: arm.id,replacement: replacement)],reason: "替换",input: req.input)
        XCTAssertFalse(Coach32Planner.assess(req,proposal: forged).issues.isEmpty)
    }

    func testRecoveryHardStopsAndUnknownRemainForAdjusted() throws {
        var req = request();let normal = Coach32Planner.generate(req).day
        let arm = try XCTUnwrap(normal.movements.first { $0.roles.contains("肘伸") })
        let adjusted = try Coach32Planner.adjusted(normal,changes: [.omit(exerciseID: arm.id)],reason: "只减量",input: req.input)
        for feedback in [CoachFeedback(stage: "morning"),CoachFeedback(stage: "morning",pain: "yes",function: "normal",recovery: "good"),CoachFeedback(stage: "morning",pain: "none",function: "limited",recovery: "good"),CoachFeedback(stage: "morning",pain: "none",function: "normal",recovery: "poor")] {
            let review = CoachReview(sessionID: UUID(),name: "原实际",localDay: "2026-11-28",observations: [],records: [],after: CoachFeedback(),morning: feedback,preferenceCode: "test",sourceFingerprint: "test",coverage: [])
            req.observation = Coach32ReviewEvidence(review)
            XCTAssertFalse(Coach32Planner.assess(req,proposal: adjusted).issues.isEmpty)
        }
    }

    func testTimelineAllSetsUpperRestSidesPreparationBufferDropAnd5401Boundary() throws {
        let req = request();var day = Coach32Planner.generate(req).day
        day.coach32?.execution = Coach32Execution(blocks: day.movements.map { .serial(exerciseID: $0.id) })
        let serial = Coach32Planner.timeline(day,input: req.input)
        XCTAssertEqual(serial.issues,[])
        XCTAssertEqual(serial.intervals.count,32)
        XCTAssertEqual(Set(serial.intervals.map(\.setID)).count,32)
        XCTAssertEqual(serial.exercisePreparation,480);XCTAssertEqual(serial.transition,480)
        XCTAssertEqual(serial.preparation,660);XCTAssertEqual(serial.buffer,300)
        XCTAssertEqual(serial.drop,90)
        let biceps = try XCTUnwrap(day.movements.firstIndex { $0.roles.contains("肘屈") })
        let triceps = try XCTUnwrap(day.movements.firstIndex { $0.roles.contains("肘伸") })
        XCTAssertEqual(triceps,biceps+1)
        var blocks = day.movements.prefix(biceps).map { Coach32ExecutionBlock.serial(exerciseID: $0.id) }
        blocks.append(.auxiliaryAlternation(firstID: day.movements[biceps].id,secondID: day.movements[triceps].id))
        blocks += day.movements.dropFirst(triceps+1).map { .serial(exerciseID: $0.id) }
        day.coach32?.execution.blocks = blocks
        let alternating = Coach32Planner.timeline(day,input: req.input)
        XCTAssertEqual(alternating.issues,[]);XCTAssertEqual(alternating.intervals.count,32)
        XCTAssertEqual(alternating.auxiliarySwitch,210)
        for group in Dictionary(grouping: alternating.intervals,by: \.exerciseID).values {
            for (first,second) in zip(group,group.dropFirst()) { XCTAssertGreaterThanOrEqual(second.startSeconds-first.endSeconds,first.requiredRestAfterSeconds) }
        }
        day.movements[biceps].exercise.plannedSets[0].repsSide = .single
        let sides = Coach32Planner.timeline(day,input: req.input)
        XCTAssertEqual(sides.execution-alternating.execution,42)
        XCTAssertEqual(sides.sideSwitch-alternating.sideSwitch,30)
        day.coach32?.execution.bufferSeconds = 0
        XCTAssertFalse(Coach32Planner.timeline(day,input: req.input).issues.isEmpty)
        day = Coach32Planner.generate(req).day
        let remaining = 5401-Coach32Planner.timeline(day,input: req.input).totalSeconds
        day.coach32?.execution.bufferSeconds += remaining
        XCTAssertEqual(Coach32Planner.timeline(day,input: req.input).totalSeconds,5401)
        XCTAssertTrue(Coach32Planner.assess(req,proposal: day).issues.contains { $0.contains("5400") })
        day.coach32?.execution.blocks = [.auxiliaryAlternation(firstID: day.movements[0].id,secondID: day.movements[1].id)] + day.movements.dropFirst(2).map { .serial(exerciseID: $0.id) }
        XCTAssertTrue(Coach32Planner.timeline(day,input: req.input).issues.contains { $0.contains("交替仅允许") })
    }

    func testPreciseC7ShoulderExtensionAndBD285DirectTriceps() {
        let c7 = UUID(uuidString: "C7A8C101-5D38-4D2D-8BBF-3A7995E37815")!, bd = UUID(uuidString: "BD28555C-EFC5-49A6-B267-5BF091C103FC")!
        XCTAssertEqual(Coach32Planner.roleEvidence(name: "绳索直臂下压",equipment: "龙门架",canonicalID: nil,exerciseID: c7,unit: .kilogram).roles,["肩伸"])
        XCTAssertEqual(Coach32Planner.roleEvidence(name: "绳索下压",equipment: "龙门架",canonicalID: nil,exerciseID: bd,unit: .kilogram).roles,["肘伸"])
        XCTAssertEqual(Coach32Planner.roleEvidence(name: "绳索下压",equipment: "龙门架",canonicalID: nil,exerciseID: c7,unit: .kilogram).roles,[])
    }

    func testPreferenceAppendOnceBoundaryAndLegacyPolicyBytes() throws {
        let schema = Schema([TrainingPreferenceRevision.self])
        let store = try ModelContainer(for: schema,configurations: [ModelConfiguration(schema: schema,isStoredInMemoryOnly: true)])
        let context = store.mainContext
        var old = TrainingPreferenceSnapshot.weekdayFocused
        old.revisionCode = "TP-20261116-09";old.splitStyle = .upperLowerAlternating;old.strengthDaysPerWeek = 3;old.totalCardioSessionsPerWeek = 2;old.strengthSessionPolicy = .normalSevenWithTargetCompound
        let row = try TrainingPreferenceService.append(snapshot: old,effectiveAt: FatLossCalendar.date(2026,11,16),reason: "旧版本",in: context)
        let bytes = row.snapshotJSON
        let added = try XCTUnwrap(TrainingPreferenceService.ensureCoach32Preference(in: context))
        XCTAssertEqual(try TrainingPreferenceService.ensureCoach32Preference(in: context)?.id,added.id)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TrainingPreferenceRevision>()),2)
        XCTAssertEqual(row.snapshotJSON,bytes)
        XCTAssertEqual(try TrainingPreferenceService.current(in: context,on: FatLossCalendar.date(2026,11,16))?.id,row.id)
        XCTAssertEqual(try TrainingPreferenceService.current(in: context,on: FatLossCalendar.date(2026,11,17))?.id,added.id)
        XCTAssertEqual(try TrainingCoachService.encode(StrengthSessionPolicy.normalSevenWithTargetCompound),"{\"compoundTask\":\"targetRelevantV1\",\"exerciseCount\":7,\"minimumFullBodyCompoundCount\":0,\"plannedSetsPerExercise\":4}")
        XCTAssertFalse(StrengthSessionPolicy(exerciseCount: 8,plannedSetsPerExercise: 4,minimumFullBodyCompoundCount: 0,compoundTask: .targetRelevantV1).isValid)
        XCTAssertEqual(CoachWeekService.methodVersion,"METHOD-20261029-12")
    }
    func testLegacyMethod11Through15ExactJSONAndHashesRemainFrozen() throws {
        let goldens = [
            "METHOD-20261028-11": "2c0ed9098147c1aa645345d33561e3c26950af994e8be842f69eb4434820daa8", "METHOD-20261029-12": "4a2150f776adfc32b77ace11fef55ce7fd889743ebbacbc4356e936e3c862d17",
            "METHOD-20261030-13": "2f0f11ae6efacc4da44c18943e3bb86bd3c108b4992471bb60e0cb5a6df74323", "METHOD-20261113-14": "d3e8e693109a28c5dfc0b43f38d737bb4e06935abd9e43833ac8de8bc47cf0ab", "METHOD-20261116-15": "54cb31e0427350911c442bb0f1e8e85acc508ca5b7dcdfeec13ebdc5e7a89dd8"]
        for (method,hash) in goldens {
            let json = "{\"catalog\":[],\"existing\":[],\"history\":[],\"methodVersion\":\"" + method + "\",\"personalRuleVersion\":\"PERSONAL-20261028-01\",\"preferences\":[],\"recovery\":[],\"startDay\":\"2026-11-16\",\"timeZone\":\"UTC\",\"unknowns\":[]}"
            let decoded = try JSONDecoder().decode(CoachWeekInput.self,from: Data(json.utf8))
            XCTAssertEqual(try TrainingCoachService.encode(decoded),json)
            XCTAssertEqual(try CoachWeekService.fingerprint(decoded),hash)
        }
        let dayJSON = "{\"blockers\":[],\"estimatedSeconds\":0,\"existing\":[],\"focus\":\"\",\"kind\":\"rest\",\"localDay\":\"2026-11-16\",\"movements\":[],\"rationale\":[],\"title\":\"Rest\"}"
        let day = try JSONDecoder().decode(CoachWeekDay.self,from: Data(dayJSON.utf8))
        XCTAssertNil(day.coach32)
        XCTAssertEqual(try TrainingCoachService.encode(day),dayJSON)
    }

    func testMalformedRepsCannotTrapTimelineAndMainCannotAlternate() throws {
        let req = request();var day = Coach32Planner.generate(req).day
        day.movements[0].exercise.plannedSets[0].prescription?.repsUpper = Int.max
        XCTAssertTrue(Coach32Planner.assess(req,proposal: day).issues.contains { $0.contains("无效") })
        day = Coach32Planner.generate(req).day
        day.coach32?.execution.blocks.removeLast()
        XCTAssertTrue(Coach32Planner.timeline(day,input: req.input).issues.contains { $0.contains("覆盖") })
    }

    func testWeeklyCoverageIsIndependentFromSingleDayException() throws {
        let value = input(),req = request("胸背肩综合",input: value)
        let day = Coach32Planner.generate(req).day
        let core = try XCTUnwrap(day.movements.first { $0.roles.contains("腹部") })
        let adjusted = try Coach32Planner.adjusted(day,changes: [.omit(exerciseID: core.id)],reason: "本日明确省去腹部",input: value)
        XCTAssertEqual(Coach32Planner.assess(req,proposal: adjusted).issues,[])
        let week = CoachWeekService.singleWeekDays(target: adjusted,input: value)
        XCTAssertTrue(CoachWeekService.weeklyShortfalls(week,input: value).contains { $0.contains("腹部每周至少4") })
    }

    func testMalformedExecutionExtremesAndFrozenPreferenceRejectWithoutOverflow() throws {
        let req = request(),normal = Coach32Planner.generate(req).day
        for value in [Int.max,Int.min] {
            var prep = normal;prep.coach32?.execution.preparationSeconds = value
            XCTAssertFalse(Coach32Planner.assess(req,proposal: prep).issues.isEmpty)
            var buffer = normal;buffer.coach32?.execution.bufferSeconds = value
            XCTAssertFalse(Coach32Planner.assess(req,proposal: buffer).issues.isEmpty)
        }
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(TrainingCoachService.encode(req.input).utf8)) as? [String:Any])
        var preferences = try XCTUnwrap(object["preferences"] as? [[String:Any]])
        for index in preferences.indices {
            var snapshot = preferences[index]["snapshot"] as! [String:Any]
            snapshot["sessionMinutesUpper"] = Int.min;preferences[index]["snapshot"] = snapshot
        }
        object["preferences"] = preferences
        let input = try JSONDecoder().decode(CoachWeekInput.self,from: JSONSerialization.data(withJSONObject: object))
        var invalid = req;invalid.input = input
        XCTAssertFalse(Coach32Planner.assess(invalid,proposal: normal).issues.isEmpty)
        XCTAssertThrowsError(try CoachWeekService.generate(input: input,goals: [req.goal]))
    }

    func testOvertimeStructuralBaselineCanReduceMainAndOmitAllOtherDeclaredSlots() throws {
        let req = request();var baseline = Coach32Planner.generate(req).day
        for index in baseline.movements.indices {
            for set in baseline.movements[index].exercise.plannedSets.indices { baseline.movements[index].exercise.plannedSets[set].prescription?.restUpperSeconds = 3600 }
        }
        baseline.coach32?.execution = Coach32Execution(blocks: baseline.movements.map { .serial(exerciseID: $0.id) })
        XCTAssertTrue(Coach32Planner.assess(req,proposal: baseline).issues.contains { $0.contains("完整估时") })
        let main = baseline.movements[0]
        let changes = [Coach32DoseChange.retainSets(exerciseID: main.id,setIDs: [main.exercise.plannedSets[0].id])]
            + baseline.movements.dropFirst().map { Coach32DoseChange.omit(exerciseID: $0.id) }
        let adjusted = try Coach32Planner.adjusted(baseline,changes: changes,reason: "本日仅保留已声明主项的一组",input: req.input)
        XCTAssertEqual(adjusted.movements.count,1)
        XCTAssertEqual(adjusted.movements[0].exercise.plannedSets.count,1)
        XCTAssertEqual(Coach32Planner.assess(req,proposal: adjusted).issues,[])
    }

    func testCanonicalDuplicatesAndMixedActivationWeekDoNotReinterpretMonday() throws {
        let req = request("胸肩"),day = Coach32Planner.generate(req).day
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(TrainingCoachService.encode(req.input).utf8)) as? [String:Any])
        var catalog = object["catalog"] as! [[String:Any]]
        let chest = day.movements.filter { $0.roles.contains("水平推") }.prefix(2).map(\.id)
        for index in catalog.indices where chest.contains(where: { $0.uuidString == catalog[index]["id"] as? String }) {
            catalog[index]["approvedCanonicalID"] = "machine_incline_chest_press"
        }
        object["catalog"] = catalog
        let duplicateInput = try JSONDecoder().decode(CoachWeekInput.self,from: JSONSerialization.data(withJSONObject: object))
        var duplicated = req;duplicated.input = duplicateInput
        XCTAssertTrue(Coach32Planner.assess(duplicated,proposal: day).issues.contains { $0.contains("同一身份") })
        let mixed = input(start: "2026-11-16")
        object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(TrainingCoachService.encode(mixed).utf8)) as? [String:Any])
        var preferences = object["preferences"] as! [[String:Any]]
        var old = preferences[0]["snapshot"] as! [String:Any]
        old["revisionCode"] = "TP-20261116-09"
        old["strengthSessionPolicy"] = try JSONSerialization.jsonObject(with: Data(TrainingCoachService.encode(StrengthSessionPolicy.normalSevenWithTargetCompound).utf8))
        preferences[0]["snapshot"] = old;preferences[0]["code"] = "TP-20261116-09";object["preferences"] = preferences
        let mixedInput = try JSONDecoder().decode(CoachWeekInput.self,from: JSONSerialization.data(withJSONObject: object))
        let defaults = CoachWeekService.defaultGoals(start: TrainingLocalDate.date(mixedInput.startDay,timeZone: zone)!,zone: zone,ruleMethod: Coach32Planner.methodVersion)
        let draft = try CoachWeekService.generate(input: mixedInput,goals: defaults)
        XCTAssertEqual(draft.days[0].movements.count,7)
        XCTAssertNil(draft.days[0].coach32)
        XCTAssertEqual(draft.days[2].movements.count,8)
        XCTAssertEqual(draft.days[4].movements.count,8)
    }

}
