#if DEBUG
import Foundation
import SwiftData

@MainActor
enum Coach32UITestFixture {
    static func prepare(in context: ModelContext) throws {
        guard CloudSyncRuntime.isUITesting, !CloudSyncRuntime.usesPersistentUITestStore,
              CommandLine.arguments.contains("--ui-testing-coach32"),
              try context.fetchCount(FetchDescriptor<TrainingCoachRecord>()) == 0 else { return }
        let now = Date.now
        var calendar = Calendar(identifier: .iso8601);calendar.timeZone = .current
        var start = calendar.dateInterval(of: .weekOfYear,for: now)!.start.addingTimeInterval(7*86400)
        let anchor = calendar.startOfDay(for: TrainingLocalDate.date("2026-11-02",timeZone: .current)!)
        while !((calendar.dateComponents([.day],from: anchor,to: start).day ?? 0)/7).isMultiple(of: 2) { start = calendar.date(byAdding: .day,value: 7,to: start)! }
        let target = calendar.date(byAdding: .day,value: 4,to: start)!
        let sourceDate = calendar.date(byAdding: .day,value: -2,to: now.startOfDay)!
        var preference = TrainingPreferenceSnapshot.weekdayFocused
        preference.revisionCode = "TP-UI32-OLD";preference.splitStyle = .upperLowerAlternating
        preference.strengthDaysPerWeek = 3;preference.totalCardioSessionsPerWeek = 2;preference.maxFocusAreasPerSession = 3
        preference.strengthSessionPolicy = .normalSevenWithTargetCompound
        _ = try TrainingPreferenceService.append(snapshot: preference,effectiveAt: FatLossCalendar.date(2026,11,16),reason: "独立UI旧来源",in: context)
        _ = try TrainingPreferenceService.ensureCoach32Preference(in: context)
        let definitions = [("史密斯卧推","胸部","史密斯机"),("上斜哑铃卧推","胸部","哑铃"),
            ("MTS器械下斜推胸","胸部","MTS下斜推胸机"),("站姿绳索夹胸","胸部","龙门架"),
            ("器械肩推","肩部","器械"),("哑铃侧平举","肩部","哑铃"),("器械反向飞鸟","肩部","器械"),
            ("双滑轮高位下拉","背部","双滑轮器械"),("双滑轮低位划船","背部","双滑轮器械"),
            ("胸托T-Bar划船","背部","胸托T-Bar划船机"),("直臂下压","背部","龙门架"),
            ("哑铃弯举","手臂","哑铃"),("绳索下压","手臂","龙门架"),
            ("绳索跪姿卷腹","核心","龙门架"),("垫高绳索站姿侧屈","核心","龙门架"),
            ("站姿水平伐木","核心","龙门架"),("负重仰卧起坐","核心","负重片")]
        let existing = try context.fetch(FetchDescriptor<Exercise>())
        for row in definitions where !existing.contains(where: { $0.name == row.0 && $0.equipment == row.2 }) {
            context.insert(Exercise(name: row.0,muscleGroup: row.1,equipment: row.2))
        }
        try context.save()
        func generate(_ date: Date,_ focus: String) throws -> CoachWeekDay {
            let input = try CoachWeekService.capture(start: start,exception: nil,now: now,ruleMethod: Coach32Planner.methodVersion,in: context)
            return Coach32Planner.generate(Coach32Request(input: input,goal: CoachWeekGoal(localDay: TrainingLocalDate.key(date),kind: .strength,focus: focus,reason: "隔离UI完整候选"))).day
        }
        func savePacket(_ day: CoachWeekDay,_ title: String,_ preferenceCode: String) throws -> UUID {
            let text = "隔离UI本人确认完整来源，不代表真实训练。"
            let packet = ConfirmedDailyTrainingPlanPacket(version: 1,id: UUID(),localDay: day.localDay,timeZoneIdentifier: TimeZone.current.identifier,
                title: title,preferenceRevisionCode: preferenceCode,confirmedAt: now,confirmationReference: "隔离完整确认",sourceMarkdown: text,
                sourceSHA256: ConfirmedTrainingPlanService.digest(Data(text.utf8)),guidance: "实际保持",exercises: day.movements.map(\.exercise))
            _ = try ConfirmedDailyTrainingPlanService.apply(expectedPreview: ConfirmedDailyTrainingPlanService.preview(packet,in: context),in: context)
            return packet.id
        }
        var source = try generate(target,"胸背肩综合");source.localDay = TrainingLocalDate.key(sourceDate)
        let oldCode = try TrainingPreferenceService.current(in: context,on: sourceDate)!.revisionCode
        let sourceSchedule = try savePacket(source,"肩部综合＋胸三头＋背部维持＋腹部 · R4 · 32组",oldCode)
        let session = WorkoutSession(scheduledWorkoutID: sourceSchedule,templateName: "自动32组 · 隔离测试",plannedDate: sourceDate,
            startedAt: sourceDate.addingTimeInterval(8*3600),completedAt: sourceDate.addingTimeInterval(9*3600),status: .completed,importIdentifier: "coach32-ui-fixture")
        context.insert(session)
        for (index,movement) in source.movements.prefix(7).enumerated() {
            let snapshot = SessionExercise(sessionID: session.id,exerciseID: movement.id,exerciseName: movement.exercise.catalogName,order: index,
                targetSets: 4,minReps: 8,maxReps: 14,targetWeight: 0,restSeconds: 90,muscleGroup: "隔离快照",plannedSets: movement.exercise.plannedSets,equipmentSnapshot: movement.exercise.equipment)
            context.insert(snapshot)
            for number in 1...(index < 2 ? 5 : 4) {
                context.insert(SetLog(sessionID: session.id,sessionExerciseID: snapshot.id,exerciseID: movement.id,setNumber: number,
                    targetWeight: 0,targetReps: 10,actualWeight: 10,actualReps: 10,isCompleted: true,completedAt: sourceDate.addingTimeInterval(8*3600+Double(index*500+number*60)),actualEntrySource: .manual))
            }
        }
        try context.save()
        try TrainingCoachService.saveFeedback(CoachFeedback(stage: "after",pain: "none"),sessionID: session.id,in: context)
        try TrainingCoachService.saveFeedback(CoachFeedback(stage: "morning",pain: "none",function: "normal",recovery: "good"),sessionID: session.id,in: context)
        _ = try savePacket(generate(start,"胸肩"),"胸肩＋腹 · UI32", "TP-20261117-10")
        _ = try savePacket(generate(calendar.date(byAdding: .day,value: 2,to: start)!,"背腹"),"背部＋二头/肘屈＋腹部 · R4 · UI32","TP-20261117-10")
        for offset in [1,3] {
            let schedule = ScheduledWorkout(templateID: UUID(),templateName: "独立跳绳",plannedDate: calendar.date(byAdding: .day,value: offset,to: start)!)
            schedule.jumpRopePlan = JumpRopeMenuPlan(targetCount: nil,activeSeconds: 600,elapsedSeconds: 1200,notes: "隔离测试")
            context.insert(schedule)
        }
        try context.save()
        var draft = try TrainingCoachService.makeDraft(sessionID: session.id,date: target,in: context)
        for index in draft.items.indices { draft.items[index].unitVerified = true }
        _ = try TrainingCoachService.revise(draft,in: context)
    }
}
#endif
