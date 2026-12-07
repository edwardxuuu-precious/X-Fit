import Foundation
import SwiftData
import UIKit
import XCTest
@testable import FitnessApp

@MainActor
final class RegressionFixTests: XCTestCase {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            Exercise.self,
            WorkoutTemplate.self,
            TemplateExercise.self,
            ScheduledWorkout.self,
            WorkoutSession.self,
            SessionExercise.self,
            SetLog.self,
            TrainingCoachRecord.self,
            NutritionTarget.self,
            MealEntry.self,
            DailyBodyCheckIn.self,
            BodyMeasurement.self,
            HydrationEntry.self,
            JumpRopeEntry.self,
            SedentarySession.self,
            TrainingPreferenceRevision.self,
            TrainingProgramRevision.self,
            FatLossProgram.self,
            ProgramTargetRevision.self,
            RecipeVersion.self,
            PlannedMeal.self,
            ProgramDailyLog.self,
            ProgramHealthRecord.self,
            ProgramWeeklyReview.self,
            ProgramWorkoutLink.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }

    func testHealthBodySnapshotSplitsCrossDayEntriesAndMergesSameDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 8, minute: 0))!
        let day1Later = calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 21, minute: 0))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 7, minute: 30))!

        let crossDay = HealthBodySnapshot(
            weightKg: 79.4,
            weightDate: day2,
            bodyFatPercent: 18.2,
            bodyFatDate: day1,
            date: day2
        )
        let split = crossDay.datedEntries(calendar: calendar)
        XCTAssertEqual(split.count, 2)
        XCTAssertEqual(split[0].date, day1)
        XCTAssertNil(split[0].weightKg)
        XCTAssertEqual(split[0].bodyFatPercent, 18.2)
        XCTAssertEqual(split[1].date, day2)
        XCTAssertEqual(split[1].weightKg, 79.4)
        XCTAssertNil(split[1].bodyFatPercent)

        let sameDay = HealthBodySnapshot(
            weightKg: 79.2,
            weightDate: day1,
            bodyFatPercent: 18.0,
            bodyFatDate: day1Later,
            date: day1Later
        )
        let merged = sameDay.datedEntries(calendar: calendar)
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].date, day1Later)
        XCTAssertEqual(merged[0].weightKg, 79.2)
        XCTAssertEqual(merged[0].bodyFatPercent, 18.0)
    }

    func testBodyMeasurementQuickSaveCreatesIndependentSameDayRecordsWithoutOverwritingEarlierNotes() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let day = FatLossCalendar.date(2026, 11, 28)

        let initial = BodyMeasurement(
            date: day,
            weightKg: 80.5,
            bodyFatPercent: 19.0,
            waistCm: 88.0,
            notes: "晨起空腹，睡眠一般",
            source: .manual
        )
        context.insert(initial)
        try context.save()

        let second = try BodyMeasurementService.saveQuickEntry(
            BodyMeasurementQuickEntry(
                date: day.addingTimeInterval(3600),
                weightKg: 80.1,
                notes: "",
                includesExtendedFields: false
            ),
            in: context
        )
        XCTAssertNotEqual(second.id, initial.id)
        XCTAssertEqual(second.weightKg, 80.1)
        XCTAssertEqual(initial.weightKg, 80.5)
        XCTAssertEqual(initial.waistCm, 88.0)
        XCTAssertEqual(initial.bodyFatPercent, 19.0)
        XCTAssertEqual(initial.notes, "晨起空腹，睡眠一般", "同日新增记录不得覆盖既有记录备注")

        let third = try BodyMeasurementService.saveQuickEntry(
            BodyMeasurementQuickEntry(
                date: day.addingTimeInterval(7200),
                weightKg: 80.0,
                bodyFatPercent: 18.8,
                waistCm: 87.5,
                notes: "晚间复测",
                includesExtendedFields: true
            ),
            in: context
        )
        XCTAssertNotEqual(third.id, initial.id)
        XCTAssertNotEqual(third.id, second.id)
        XCTAssertEqual(third.notes, "晚间复测")
        XCTAssertEqual(third.waistCm, 87.5)
        XCTAssertEqual(third.bodyFatPercent, 18.8)
        XCTAssertEqual(initial.notes, "晨起空腹，睡眠一般")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<BodyMeasurement>()), 3)
    }

    func testMealNutritionInputPreservesEstimationMethodWhenValuesUnchanged() throws {
        let meal = MealEntry(
            date: FatLossCalendar.date(2026, 11, 29),
            mealType: .lunch,
            name: "鸡胸肉沙拉",
            calories: 520,
            proteinGrams: 46,
            carbsGrams: 38,
            fatGrams: 18
        )
        meal.nutritionKnown = true
        meal.knownNutritionFieldsRaw = MealNutritionInput.keys.joined(separator: ",")
        meal.estimationMethod = "ai_photo_estimate"

        let sameInput = try MealNutritionInput(calories: "520", protein: "46", carbs: "38", fat: "18")
        sameInput.apply(to: meal)
        XCTAssertEqual(meal.estimationMethod, "ai_photo_estimate", "未修改营养值不应把估算来源改写为手填")

        let changedInput = try MealNutritionInput(calories: "550", protein: "46", carbs: "38", fat: "18")
        changedInput.apply(to: meal)
        XCTAssertEqual(meal.estimationMethod, "本人手动核算")
        XCTAssertEqual(meal.calories, 550)
    }

    func testDailyPlanCreateAndAppendSetLocalDayAndPreserveStandaloneConfirmedImport() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let exercise = Exercise(name: "回归测试推胸", muscleGroup: "胸部", equipment: "哑铃")
        context.insert(exercise)

        let targetDate = FatLossCalendar.date(2026, 12, 1)
        let localDay = TrainingLocalDate.key(targetDate)
        let protectedTemplate = WorkoutTemplate(name: "确认日模板", weekday: targetDate.weekdayNumber, isActive: false, isOneOff: true, plannedForDate: targetDate)
        let protectedSchedule = ScheduledWorkout(
            templateID: protectedTemplate.id,
            templateName: "确认日计划",
            plannedDate: targetDate,
            isManuallyScheduled: true
        )
        protectedSchedule.plannedLocalDay = localDay
        protectedSchedule.plannedTimeZoneIdentifier = TimeZone.current.identifier
        protectedSchedule.confirmedDailyImportJSON = "{\"version\":1,\"kind\":\"standalone\"}"
        context.insert(protectedTemplate)
        context.insert(protectedSchedule)
        try context.save()

        let appended = try DailyPlanService.append(
            on: targetDate,
            muscleGroups: ["胸部"],
            exercises: [
                DailyPlanExerciseInput(
                    exerciseID: exercise.id,
                    plannedSets: [WorkoutSetPlan(weight: 18, reps: 12)],
                    planPattern: .fixed,
                    restSeconds: 90
                )
            ],
            in: context
        )
        XCTAssertEqual(appended.plannedLocalDay, localDay)
        XCTAssertEqual(appended.plannedTimeZoneIdentifier, TimeZone.current.identifier)
        XCTAssertEqual(protectedSchedule.status, .planned, "append 模式不应修改当天已有确认日计划")

        let created = try DailyPlanService.create(
            on: targetDate,
            muscleGroups: ["胸部"],
            exercises: [
                DailyPlanExerciseInput(
                    exerciseID: exercise.id,
                    plannedSets: [WorkoutSetPlan(weight: 20, reps: 10)],
                    planPattern: .fixed,
                    restSeconds: 90
                )
            ],
            replaceExistingPlans: true,
            in: context
        )
        XCTAssertEqual(created.plannedLocalDay, localDay)
        XCTAssertEqual(created.plannedTimeZoneIdentifier, TimeZone.current.identifier)
        let remaining = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        XCTAssertTrue(remaining.contains(where: { $0.id == protectedSchedule.id }), "replaceExistingPlans 不得硬删除独立已确认日计划")
        XCTAssertEqual(protectedSchedule.status, .skipped)
        XCTAssertFalse(remaining.contains(where: { $0.id == appended.id }), "普通自选单日计划可被替代清理")
    }

    func testSupersededScheduleIDsCacheReturnsExactResults() throws {
        let replacedID = UUID()
        let keptID = UUID()
        let packet = ConfirmedDailyTrainingPlanPacket(
            version: 1,
            id: keptID,
            localDay: "2026-12-01",
            timeZoneIdentifier: "Asia/Shanghai",
            title: "新计划",
            preferenceRevisionCode: "PREF-1",
            confirmedAt: FatLossCalendar.date(2026, 12, 1),
            confirmationReference: "TEST-REF",
            sourceMarkdown: "# test",
            sourceSHA256: "abc",
            guidance: "",
            exercises: [],
            replacement: ConfirmedDailyTrainingPlanReplacement(scheduleID: replacedID, packetSHA256: "prev-sha")
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let packetString = String(decoding: try encoder.encode(packet), as: UTF8.self)
        let replacementJSON = """
        {"packet":\(packetString),"packetSHA256":"new-sha","scheduleIntegritySHA256":"seal-sha"}
        """
        let ordinaryJSON = """
        {"packet":{"id":"\(UUID().uuidString)"},"packetSHA256":"x","scheduleIntegritySHA256":"y"}
        """
        let s1 = ScheduledWorkout(id: replacedID, templateID: UUID(), templateName: "旧计划", plannedDate: .now)
        let s2 = ScheduledWorkout(id: keptID, templateID: UUID(), templateName: "新计划", plannedDate: .now)
        s2.confirmedDailyImportJSON = replacementJSON
        let s3 = ScheduledWorkout(templateID: UUID(), templateName: "独立计划", plannedDate: .now)
        s3.confirmedDailyImportJSON = ordinaryJSON

        let first = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: [s1, s2, s3])
        let second = ConfirmedDailyTrainingPlanService.supersededScheduleIDs(in: [s1, s2, s3])
        XCTAssertEqual(first, [replacedID])
        XCTAssertEqual(second, [replacedID])
        XCTAssertFalse(first.contains(keptID))
    }

    func testExerciseSelectionCatalogKeepsArchivedLastAndCachesPinyinSort() {
        let activeB = Exercise(name: "坐姿划船动作", muscleGroup: "背部", equipment: "器械", isArchived: false)
        let activeA = Exercise(name: "阿诺德推举动作", muscleGroup: "肩部", equipment: "哑铃", isArchived: false)
        let archivedA = Exercise(name: "A归档动作", muscleGroup: "胸部", equipment: "哑铃", isArchived: true)

        let emptyOptions = ExerciseSelectionCatalog.options(in: [archivedA, activeB, activeA], query: "")
        XCTAssertEqual(emptyOptions.map(\.id), [activeA.id, activeB.id], "空查询默认排除已归档并按拼音排序")

        let queryOptions = ExerciseSelectionCatalog.options(in: [archivedA, activeB, activeA], query: "动作")
        XCTAssertEqual(queryOptions.map(\.id), [activeA.id, activeB.id, archivedA.id], "带关键词搜索命中归档动作时归档动作必须排在启用动作之后")
        XCTAssertEqual(
            ExerciseCatalogService.pinyinSortKey(for: "阿诺德推举"),
            ExerciseCatalogService.pinyinSortKey(for: "阿诺德推举")
        )
    }

    func testExerciseArtworkRestoresApprovedCableReverseFlyIllustration() {
        let rearFlyID = UUID(uuidString: "67518BD0-1C2E-464C-8753-EB48E62581DB")!
        XCTAssertFalse(ExerciseTechniqueCatalog.bundledHidesArtwork(id: rearFlyID, rawName: "绳索反向飞鸟"))
        XCTAssertNotNil(ExerciseArtworkView.resolvedImage(exerciseID: rearFlyID, name: "绳索反向飞鸟"))
        XCTAssertNotNil(ExerciseArtworkView.resolvedImage(exerciseID: rearFlyID, name: "站姿双臂交叉反向飞鸟"))
    }

    func testHistoricalWorkoutRecordPreservesEquipmentFeelingSideAndWarmup() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let exercise = Exercise(name: "单臂哑铃划船", muscleGroup: "背部", equipment: "哑铃")
        context.insert(exercise)
        try context.save()

        let started = FatLossCalendar.date(2026, 11, 20).addingTimeInterval(36_000)
        let session = try HistoricalWorkoutService.record(
            HistoricalWorkoutInput(
                name: "背部补录",
                startedAt: started,
                durationMinutes: 45,
                notes: "测试补录",
                exercises: [
                    HistoricalExerciseInput(
                        exerciseID: exercise.id,
                        sets: [
                            HistoricalSetInput(
                                weight: 22.5,
                                reps: 10,
                                rir: 2,
                                weightSide: .single,
                                repsSide: .single
                            )
                        ],
                        performanceNotes: "肩胛稳定",
                        feeling: .strong,
                        isWarmup: true
                    )
                ]
            ),
            in: context
        )

        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>())
        let logs = try context.fetch(FetchDescriptor<SetLog>())
        let snapshot = try XCTUnwrap(snapshots.first { $0.sessionID == session.id })
        let log = try XCTUnwrap(logs.first { $0.sessionID == session.id })
        XCTAssertEqual(snapshot.equipmentSnapshot, "哑铃")
        XCTAssertEqual(snapshot.feeling, WorkoutFeeling.strong)
        XCTAssertEqual(log.isWarmup, true)
        XCTAssertEqual(log.actualWeightSide, MeasurementSide.single)
        XCTAssertEqual(log.actualRepsSide, MeasurementSide.single)
    }

    func testHistoricalCSVImportHandlesBOMAndRejectsNonFiniteWeightAtomically() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let bomCSV = "\u{FEFF}session_id,date,workout,exercise,set,weight_kg,reps\ns1,2026-11-18 19:30,推胸,史密斯卧推,1,40,10\n"
        let validResult = try HistoricalWorkoutCSVService.importCSV(Data(bomCSV.utf8), into: context)
        XCTAssertEqual(validResult.importedSessions, 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 1)

        let nanCSV = "session_id,date,workout,exercise,set,weight_kg,reps\ns2,2026-11-19,拉背,高位下拉,1,nan,10\n"
        XCTAssertThrowsError(try HistoricalWorkoutCSVService.importCSV(Data(nanCSV.utf8), into: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 1, "非法重量 CSV 失败后不得残留半成品记录")
    }

    func testMuscleCoverageExcludesReducedSets() {
        let day = FatLossCalendar.date(2026, 11, 25)
        let session = WorkoutSession(templateName: "胸部", plannedDate: day, startedAt: day, completedAt: day.addingTimeInterval(1800), status: .completed)
        let snapshot = SessionExercise(sessionID: session.id, exerciseID: UUID(), exerciseName: "卧推", order: 0, targetSets: 2, minReps: 8, maxReps: 10, targetWeight: 60, restSeconds: 90, muscleGroup: "胸部")
        let normal = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID, setNumber: 1, targetWeight: 60, targetReps: 10, actualWeight: 60, actualReps: 10, isCompleted: true, completedAt: day.addingTimeInterval(600))
        let reduced = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID, setNumber: 2, targetWeight: 60, targetReps: 10, actualWeight: 60, actualReps: 10, isCompleted: true, completedAt: day.addingTimeInterval(900))
        reduced.reductionOrder = 1

        let values = MuscleCoverageService.coverage(
            from: day.addingTimeInterval(-60),
            through: day.addingTimeInterval(3600),
            sessions: [session],
            snapshots: [snapshot],
            logs: [normal, reduced]
        )
        let chest = values.first { $0.group == "胸部" }
        XCTAssertEqual(chest?.completedSets, 1, "已减去的组不应计入肌群工作组覆盖")
    }

    func testTrainingMetricsFormatsFractionalPercentageAndDedupesSnapshots() {
        let snapshotID = UUID()
        let sessionID = UUID()
        let exerciseID = UUID()
        let snap1 = SessionExercise(id: snapshotID, sessionID: sessionID, exerciseID: exerciseID, exerciseName: "深蹲", order: 0, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 100, restSeconds: 120)
        let snap2 = SessionExercise(id: snapshotID, sessionID: sessionID, exerciseID: exerciseID, exerciseName: "深蹲", order: 0, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 100, restSeconds: 120)
        let log = SetLog(sessionID: sessionID, sessionExerciseID: snapshotID, exerciseID: exerciseID, setNumber: 1, targetWeight: 100, targetReps: 8, actualWeight: 100, actualReps: 8, rir: 3, isCompleted: true)

        let summary = TrainingMetrics.volumeSummary(sessionExercises: [snap1, snap2], setLogs: [log])
        XCTAssertEqual(summary[.kilogram], 800)

        let assessment = TrainingMetrics.progressionAssessment(
            weights: [100, 100],
            completedReps: [10, 10],
            minimumReps: 8,
            maximumReps: 10,
            rirValues: [3, 3],
            previousVolume: 2000,
            goalMode: .cuttingVolume
        )
        XCTAssertTrue(assessment.detail.contains("2.5%"), "微加重百分比应保留小数 2.5% 而非截断为 2%")
    }

    func testDataExportRejectsInvalidHydrationBeforeWritingPhotos() throws {
        let source = try makeContainer()
        let srcCtx = source.mainContext

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("xfit-photo-guard-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let photoService = MealPhotoService(rootURL: tempDir)
        let jpegData = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).jpegData(withCompressionQuality: 0.8) { ctx in
            UIColor.blue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        let mealDate = FatLossCalendar.date(2026, 11, 20).addingTimeInterval(43_200)
        _ = try photoService.createMeal(
            photoData: [jpegData],
            date: mealDate,
            timeZone: TimeZone(identifier: "Asia/Shanghai")!,
            mealType: .lunch,
            note: "测试餐食",
            capturedAt: mealDate,
            context: srcCtx
        )
        let backupURL = try DataExportService.createBackup(in: srcCtx, photoService: photoService)
        let backupData = try Data(contentsOf: backupURL)

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: backupData) as? [String: Any])
        json["hydrationEntries"] = [
            [
                "id": UUID().uuidString,
                "date": "2026-11-20T04:00:00Z",
                "amountMl": -500,
                "note": "非法负值"
            ]
        ]
        let corruptedData = try JSONSerialization.data(withJSONObject: json)

        let dest = try makeContainer()
        let destPhotoDir = FileManager.default.temporaryDirectory.appendingPathComponent("xfit-photo-dest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destPhotoDir) }
        let destPhotoService = MealPhotoService(rootURL: destPhotoDir)

        XCTAssertThrowsError(try DataExportService.importBackup(corruptedData, into: dest.mainContext, photoService: destPhotoService))
        let writtenFiles = (try? FileManager.default.contentsOfDirectory(atPath: destPhotoDir.path)) ?? []
        XCTAssertTrue(writtenFiles.isEmpty, "无效备份被拒绝时不得提前写入任何餐食照片文件")
    }

    func testMealPhotoLoadDisplayImageDownsamplesAndCaches() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("xfit-thumb-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let container = try makeContainer()
        let context = container.mainContext
        let capturedAt = FatLossCalendar.date(2026, 11, 28).addingTimeInterval(43_200)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let largeJPEG = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 900), format: format).jpegData(withCompressionQuality: 0.7) { ctx in
            UIColor.systemGreen.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        }
        let service = MealPhotoService(rootURL: tempDir)
        let meal = try service.createMeal(
            photoData: [largeJPEG],
            date: capturedAt,
            timeZone: TimeZone(identifier: "Asia/Shanghai")!,
            mealType: .lunch,
            note: "大图测试",
            capturedAt: capturedAt,
            context: context
        )
        let attachment = try XCTUnwrap(try service.photos(for: meal).first)
        let url = try service.photoURL(for: attachment)

        XCTAssertNil(MealPhotoService.cachedDisplayImage(for: attachment, maxPixelSize: 200))
        let thumb = try MealPhotoService.loadDisplayImage(url: url, attachment: attachment, maxPixelSize: 200)
        XCTAssertLessThanOrEqual(max(thumb.size.width * thumb.scale, thumb.size.height * thumb.scale), 200)
        XCTAssertNotNil(MealPhotoService.cachedDisplayImage(for: attachment, maxPixelSize: 200))
    }

    func testTrainingLocalDateKeyAcrossTimeZones() {
        let utcMidnight = ISO8601DateFormatter().date(from: "2026-11-30T02:00:00Z")!
        XCTAssertEqual(TrainingLocalDate.key(utcMidnight, timeZone: TimeZone(identifier: "UTC")!), "2026-11-30")
        XCTAssertEqual(TrainingLocalDate.key(utcMidnight, timeZone: TimeZone(identifier: "Asia/Shanghai")!), "2026-11-30")
        XCTAssertEqual(TrainingLocalDate.key(utcMidnight, timeZone: TimeZone(identifier: "America/Los_Angeles")!), "2026-11-29")
    }

    // MARK: - Post-Slimming Core Bug Regression Tests (REQ-20261130-160655)

    func testBUG017EarlyFinishKeepsTemplatePlannedSetsAndPreservesPrescription() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let bench = Exercise(name: "杠铃卧推测试", muscleGroup: "胸部", equipment: "杠铃")
        let row = Exercise(name: "杠铃划船测试", muscleGroup: "背部", equipment: "杠铃")
        let template = WorkoutTemplate(name: "上肢常驻模板", weekday: 2, isOneOff: false)
        let prescription = WorkoutSetPrescription(
            label: "顶组",
            repsLower: 6,
            repsUpper: 8,
            rirLower: 1,
            rirUpper: 2,
            restLowerSeconds: 120,
            restUpperSeconds: 180,
            effortCue: "保留 1–2 次余力"
        )
        let benchItem = TemplateExercise(
            templateID: template.id,
            exerciseID: bench.id,
            order: 0,
            targetSets: 2,
            minReps: 6,
            maxReps: 8,
            targetWeight: 80,
            restSeconds: 120,
            plannedSets: [
                WorkoutSetPlan(weight: 80, reps: 8, actualDefaultPolicy: .blank, prescription: prescription),
                WorkoutSetPlan(weight: 80, reps: 6, actualDefaultPolicy: .plan, prescription: prescription)
            ]
        )
        let rowItem = TemplateExercise(
            templateID: template.id,
            exerciseID: row.id,
            order: 1,
            targetSets: 3,
            minReps: 10,
            maxReps: 10,
            targetWeight: 60,
            restSeconds: 90,
            plannedSets: Array(repeating: WorkoutSetPlan(weight: 60, reps: 10), count: 3)
        )
        let schedule = ScheduledWorkout(templateID: template.id, templateName: template.name, plannedDate: .now)
        context.insert(bench); context.insert(row); context.insert(template)
        context.insert(benchItem); context.insert(rowItem); context.insert(schedule)
        try context.save()

        let sessionID = try WorkoutService.start(schedule: schedule, in: context)
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == sessionID })
        let logs = try context.fetch(FetchDescriptor<SetLog>()).filter { $0.sessionID == session.id }
        for log in logs where log.exerciseID == bench.id {
            log.actualWeight = 82.5
            log.actualReps = 8
            log.isCompleted = true
        }
        let rowLogs = logs.filter { $0.exerciseID == row.id }.sorted { $0.setNumber < $1.setNumber }
        if let firstRowLog = rowLogs.first {
            firstRowLog.actualWeight = 62.5
            firstRowLog.actualReps = 10
            firstRowLog.isCompleted = true
        }
        try WorkoutService.finish(session: session, schedules: [schedule], in: context)

        XCTAssertEqual(benchItem.plannedSets.count, 2)
        XCTAssertEqual(benchItem.plannedSets.map(\.weight), [82.5, 82.5])
        XCTAssertEqual(benchItem.plannedSets[0].actualDefaultPolicy, .blank, "更新常驻模板时不得丢失 actualDefaultPolicy")
        XCTAssertEqual(benchItem.plannedSets[0].prescription, prescription, "更新常驻模板时不得丢失 prescription")
        XCTAssertEqual(rowItem.plannedSets.count, 3, "提前结束训练只完成 1/3 组时不得缩减常驻模板组数")
        XCTAssertEqual(rowItem.plannedSets.map(\.weight), [60, 60, 60])
    }

    func testBUG020BodyWeightLookupIncludesMorningWeighInOnSameDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let midnight = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 0, minute: 0))!
        let morningWeighIn = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 7, minute: 30))!
        let eveningStart = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 19, minute: 0))!
        let schedule = ScheduledWorkout(templateID: UUID(), templateName: "晚间训练", plannedDate: midnight)
        schedule.plannedLocalDay = "2026-11-30"
        schedule.plannedTimeZoneIdentifier = "Asia/Shanghai"
        let lookup = WorkoutService.bodyWeightLookupDate(for: schedule, now: eveningStart, calendar: calendar)
        XCTAssertEqual(lookup, eveningStart)
        let measurement = BodyMeasurement(date: morningWeighIn, weightKg: 76.4, source: .manual)
        let resolved = BodyWeightSnapshotResolver.resolveSnapshot(for: lookup, measurements: [measurement], currentHealthWeightKg: nil)
        XCTAssertEqual(resolved?.weightKg, 76.4)
    }

    func testBUG057And058And094WorkoutReorderBodyweightAddSetAndRestoreDefaults() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let pullup = Exercise(name: "自重引体测试", muscleGroup: "背部", equipment: "自重", volumeUnit: .bodyweight)
        let bench = Exercise(name: "哑铃卧推测试", muscleGroup: "胸部", equipment: "哑铃")
        let template = WorkoutTemplate(name: "测试模板", weekday: 1, isOneOff: true)
        let item1 = TemplateExercise(templateID: template.id, exerciseID: pullup.id, order: 0,
            targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 0, restSeconds: 90,
            plannedSets: [WorkoutSetPlan(weight: 0, reps: 8)])
        let item2 = TemplateExercise(templateID: template.id, exerciseID: bench.id, order: 1,
            targetSets: 1, minReps: 10, maxReps: 10, targetWeight: 20, restSeconds: 90,
            plannedSets: [WorkoutSetPlan(weight: 20, reps: 10)])
        let schedule = ScheduledWorkout(templateID: template.id, templateName: template.name, plannedDate: .now)
        context.insert(pullup); context.insert(bench); context.insert(template)
        context.insert(item1); context.insert(item2); context.insert(schedule)
        try context.save()

        let sessionID = try WorkoutService.start(schedule: schedule, currentHealthWeightKg: 78.5, in: context)
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == sessionID })
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>()).filter { $0.sessionID == session.id }
            .sorted { $0.order < $1.order }
        let pullupSnap = snapshots[0]
        let benchSnap = snapshots[1]

        // BUG-058: deleting the only set and re-adding a bodyweight set should inherit bodyWeightKgSnapshot
        let pullupLogs = try context.fetch(FetchDescriptor<SetLog>()).filter { $0.sessionExerciseID == pullupSnap.id }
        for row in pullupLogs { context.delete(row) }
        try context.save()
        let added = try WorkoutService.addSet(to: pullupSnap, in: context)
        XCTAssertEqual(added.actualWeight, 78.5)
        XCTAssertEqual(added.actualEntrySource, WorkoutActualEntrySource.plan)
        XCTAssertNil(added.sourceHistorySetID)

        // BUG-057: reduce and restore a set on benchSnap -> canReorder returns true again
        let benchLogs = try context.fetch(FetchDescriptor<SetLog>()).filter { $0.sessionExerciseID == benchSnap.id }
        try WorkoutService.reduceSet(from: benchSnap, candidateID: benchLogs[0].id, confirmingEnteredData: true, in: context)
        try WorkoutService.restoreReducedSet(for: benchSnap, in: context)
        let plan = try WorkoutService.reviewRemainingPlan(sessionID: session.id, in: context)
        XCTAssertTrue(plan.movements.first(where: { $0.id == benchSnap.id })?.canReorder == true)

        // BUG-094: restorePlanDefaults clears actualBandResistance and rir
        benchLogs[0].actualBandResistance = "红色弹力带"
        benchLogs[0].rir = 2
        benchLogs[0].actualWeight = 25
        try WorkoutService.restorePlanDefaults(for: benchSnap, in: context)
        XCTAssertNil(benchLogs[0].actualBandResistance)
        XCTAssertNil(benchLogs[0].rir)
        XCTAssertEqual(benchLogs[0].actualWeight, 20)
    }

    func testBUG061InitialExpandedIDHandlesAllReducedAndFallbackFalse() {
        let sessionID = UUID()
        let first = SessionExercise(sessionID: sessionID, exerciseID: UUID(), exerciseName: "动作一", order: 0,
            targetSets: 1, minReps: 10, maxReps: 10, targetWeight: 20, restSeconds: 60)
        first.hasManuallyReducedSets = true
        let second = SessionExercise(sessionID: sessionID, exerciseID: UUID(), exerciseName: "动作二", order: 1,
            targetSets: 1, minReps: 10, maxReps: 10, targetWeight: 20, restSeconds: 60)
        let reducedLog = SetLog(sessionID: sessionID, sessionExerciseID: first.id, exerciseID: first.exerciseID,
            setNumber: 1, targetWeight: 20, targetReps: 10, actualWeight: 20, actualReps: 10, isCompleted: false)
        reducedLog.reductionOrder = 1
        let doneLog = SetLog(sessionID: sessionID, sessionExerciseID: second.id, exerciseID: second.exerciseID,
            setNumber: 1, targetWeight: 20, targetReps: 10, actualWeight: 20, actualReps: 10, isCompleted: true)
        XCTAssertNil(MuscleCoverageService.initialExpandedID([first, second], logs: [reducedLog, doneLog], fallbackToFirst: false))
        XCTAssertEqual(MuscleCoverageService.initialExpandedID([first, second], logs: [reducedLog, doneLog], fallbackToFirst: true), first.id)
    }

    func testBUG030And031And097MetricsBodyweightSnapshotAndSingleRep1RM() {
        XCTAssertEqual(TrainingMetrics.estimatedOneRepMax(weight: 100, reps: 1), 100, "1 次最大重量应直接等于重量本身")
        XCTAssertGreaterThan(TrainingMetrics.estimatedOneRepMax(weight: 100, reps: 5), 100)

        let sessionID = UUID()
        let exID = UUID()
        let snapshot = SessionExercise(sessionID: sessionID, exerciseID: exID, exerciseName: "引体向上", order: 0,
            targetSets: 1, minReps: 10, maxReps: 10, targetWeight: 0, restSeconds: 90,
            muscleGroup: "背部", volumeUnit: .bodyweight, bodyWeightKgSnapshot: 75)
        let log = SetLog(sessionID: sessionID, sessionExerciseID: snapshot.id, exerciseID: exID,
            setNumber: 1, targetWeight: 0, targetReps: 10, actualWeight: 0, actualReps: 10, isCompleted: true)
        XCTAssertEqual(TrainingMetrics.volume(for: [log], sessionExercises: [snapshot], unit: .bodyweight), 750)
        XCTAssertEqual(TrainingMetrics.volumeTotals(for: [log], sessionExercises: [snapshot])[.bodyweight], 750)
    }

    func testBUG075ScheduleAddManualAndRestoreIgnoreSkippedAndDetectDuplicates() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let template = WorkoutTemplate(name: "推日", weekday: 2, isOneOff: false)
        context.insert(template)
        let day = FatLossCalendar.date(2026, 12, 1)
        let skipped = ScheduledWorkout(templateID: template.id, templateName: template.name, plannedDate: day, status: .skipped, isManuallyScheduled: true)
        context.insert(skipped)
        try context.save()

        let active = try ScheduleService.addManual(template: template, on: day, in: context)
        XCTAssertEqual(active.status, .planned)
        XCTAssertThrowsError(try ScheduleService.restore(skipped, in: context), "已有同日同模板计划时不得再恢复已跳过副本")
    }

    func testBUG077ConfirmedNotesImportRollsBackAtomicallyOnMidPackageError() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let exercise = Exercise(name: "原子导入深蹲", muscleGroup: "腿部", equipment: "杠铃")
        context.insert(exercise)
        try context.save()

        let json = """
        {
          "version": 3,
          "packageID": "atomic-rollback-test",
          "timeZoneIdentifier": "Asia/Shanghai",
          "workouts": [
            {
              "id": "w1",
              "date": "2026-11-28",
              "name": "腿部",
              "notes": "",
              "exercises": [
                {
                  "name": "原子导入深蹲",
                  "muscleGroup": "腿部",
                  "equipment": "杠铃",
                  "notes": "",
                  "volumeUnit": "kilogram",
                  "sets": [{ "weight": 80, "reps": 8, "weightSide": "bilateral", "repsSide": "bilateral" }]
                }
              ]
            }
          ],
          "bodyMeasurements": [
            { "id": "\(UUID().uuidString)", "recordedAt": "INVALID-DATE", "weightJin": 150, "notes": "" }
          ],
          "meals": []
        }
        """
        XCTAssertThrowsError(try ConfirmedNotesImportService.importPackage(Data(json.utf8), into: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 0, "导入中途失败时先前写入的训练必须全部回滚")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<BodyMeasurement>()), 0)
    }

    func testBUG078ProgressProjectionBodyweightLabelCrossDayWarmupAndRetiredAliases() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let asOf = ISO8601DateFormatter().date(from: "2026-11-19T12:00:00Z")!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: asOf)!

        let retiredEntry = ArchivedExerciseCleanup.entries[0]
        let retiredID = retiredEntry.source.id
        let primary = Exercise(
            id: retiredEntry.primary.id,
            name: retiredEntry.primary.name,
            muscleGroup: retiredEntry.primary.muscleGroup,
            equipment: retiredEntry.primary.equipment,
            volumeUnit: .bodyweight
        )
        primary.retiredExerciseIDsJSON = try ExerciseIdentityIndex.encoded([retiredID])

        // Cross-day completed schedule (planned yesterday, completed today)
        let plan = ScheduledWorkout(templateID: UUID(), templateName: "背部", plannedDate: yesterday, status: .completed)
        plan.plannedLocalDay = "2026-11-18"

        let session1 = WorkoutSession(templateName: "背部", plannedDate: yesterday, startedAt: yesterday, completedAt: yesterday.addingTimeInterval(2400), status: .completed)
        session1.trainingLocalDay = "2026-11-18"
        let snap1 = SessionExercise(sessionID: session1.id, exerciseID: retiredID, exerciseName: retiredEntry.source.name, order: 0,
            targetSets: 1, minReps: 8, maxReps: 10, targetWeight: 0, restSeconds: 90, muscleGroup: primary.muscleGroup, volumeUnit: .bodyweight)
        snap1.equipmentSnapshot = primary.equipment
        let log1 = SetLog(sessionID: session1.id, sessionExerciseID: snap1.id, exerciseID: retiredID,
            setNumber: 1, targetWeight: 0, targetReps: 8, actualWeight: 70, actualReps: 8, isCompleted: true)

        let session2 = WorkoutSession(scheduledWorkoutID: plan.id, templateName: "背部", plannedDate: asOf, startedAt: asOf, completedAt: asOf.addingTimeInterval(2400), status: .completed)
        session2.trainingLocalDay = "2026-11-19"
        let snap2 = SessionExercise(sessionID: session2.id, exerciseID: primary.id, exerciseName: primary.name, order: 0,
            targetSets: 1, minReps: 8, maxReps: 10, targetWeight: 0, restSeconds: 90, muscleGroup: primary.muscleGroup, volumeUnit: .bodyweight)
        snap2.equipmentSnapshot = primary.equipment
        let log2 = SetLog(sessionID: session2.id, sessionExerciseID: snap2.id, exerciseID: primary.id,
            setNumber: 1, targetWeight: 0, targetReps: 8, actualWeight: 70, actualReps: 10, isCompleted: true)

        // Warmup-only cardio snapshot in session2 should NOT reclassify session2 as mixed
        let warmupCardioSnap = SessionExercise(sessionID: session2.id, exerciseID: UUID(), exerciseName: "固定单车", order: 1,
            targetSets: 1, minReps: 1, maxReps: 1, targetWeight: 0, restSeconds: 0, muscleGroup: "心肺", volumeUnit: .second)
        warmupCardioSnap.equipmentSnapshot = "单车"
        let warmupCardioLog = SetLog(sessionID: session2.id, sessionExerciseID: warmupCardioSnap.id, exerciseID: warmupCardioSnap.exerciseID,
            setNumber: 1, targetWeight: 0, targetReps: 300, actualWeight: 0, actualReps: 300, isWarmup: true, isCompleted: true)

        let projection = ProgressProjection.read(
            sessions: [session1, session2],
            snapshots: [snap1, snap2, warmupCardioSnap],
            sets: [log1, log2, warmupCardioLog],
            schedules: [plan],
            rope: [],
            measurements: [],
            exercises: [primary],
            asOf: asOf,
            calendar: calendar
        )

        // Retired alias unified into single performance group with 2 points & clean bodyweight label
        XCTAssertEqual(projection.performances.count, 1)
        XCTAssertEqual(projection.performances[0].points.map(\.value), [8, 10])
        XCTAssertFalse(projection.performances[0].basis.contains("kg·次"))
        XCTAssertTrue(projection.performances[0].basis.contains("自重 70 kg"))
        XCTAssertFalse(projection.performances[0].evidence[0].detail.contains("kg·次"))
        // Cross-day completed plan does NOT show missing record error
        let day18 = projection.days.first { calendar.component(.day, from: $0.date) == 18 }
        XCTAssertFalse(day18?.entries.contains(where: { $0.detail.contains("实际记录缺失") }) ?? true)
        // Warmup-only cardio does NOT classify session2 as mixed
        XCTAssertNil(projection.durations.first(where: { $0.id == "混合场次用时 · 含休息" })?.seconds)
        XCTAssertEqual(projection.durations[0].seconds, 4800)
    }

    func testBUG037BodyMeasurementValidationRejectsOutOfRangeValues() throws {
        let container = try makeContainer()
        let context = container.mainContext
        XCTAssertThrowsError(try BodyMeasurementService.saveQuickEntry(
            BodyMeasurementQuickEntry(date: .now, weightKg: 500),
            in: context
        ))
        XCTAssertThrowsError(try BodyMeasurementService.saveQuickEntry(
            BodyMeasurementQuickEntry(date: .now, weightKg: 10),
            in: context
        ))
        XCTAssertThrowsError(try BodyMeasurementService.saveQuickEntry(
            BodyMeasurementQuickEntry(date: .now, weightKg: 75, bodyFatPercent: 95, includesExtendedFields: true),
            in: context
        ))
        XCTAssertThrowsError(try BodyMeasurementService.saveQuickEntry(
            BodyMeasurementQuickEntry(date: .now, weightKg: 75, waistCm: 500, includesExtendedFields: true),
            in: context
        ))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<BodyMeasurement>()), 0)
    }

    func testBUG079And100SparseSevenDayTrendJumpRopeParserAndBodyAliases() throws {
        // Sparse 7-day trend: 3 records spread across months must not average across months
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let d0 = calendar.date(from: DateComponents(year: 2026, month: 8, day: 1))!
        let d1 = calendar.date(byAdding: .day, value: 30, to: d0)!
        let d2 = calendar.date(byAdding: .day, value: 60, to: d0)!
        let sparse = [
            BodyWeightDailyValue(date: d0, weightKg: 90, source: .manual, measurementID: UUID()),
            BodyWeightDailyValue(date: d1, weightKg: 85, source: .manual, measurementID: UUID()),
            BodyWeightDailyValue(date: d2, weightKg: 80, source: .manual, measurementID: UUID())
        ]
        let sparsePoints = BodyMeasurementService.trendPoints(from: sparse, calendar: calendar)
        XCTAssertTrue(sparsePoints.allSatisfy { $0.movingAverageKg == nil }, "跨月孤立记录不应计算为 7 日均线")

        // Jump rope parser: duration before count
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(
            LocalWellnessAgent.interpret("跳绳 10 分钟 800 个", now: now),
            .pending(.recordJumpRope(count: 800, durationMinutes: 10, at: now))
        )
        if case .pending = LocalWellnessAgent.interpret("跳绳 10 分钟", now: now) {
            XCTFail("仅提供时长时不得把 10 分钟误解析为 10 个")
        }

        // BUG-100: groin must not trigger abdomen; front shin must not trigger rear calf
        let groin = BodyRegionCatalog.inferMarkers(in: "左腹股沟紧", kind: .area)
        XCTAssertFalse(groin.markers.contains { $0.regionID == "front-abdomen" })
        XCTAssertTrue(groin.markers.contains { $0.regionID == "front-left-hip" })

        let shin = BodyRegionCatalog.inferMarkers(in: "左小腿前酸", kind: .area)
        XCTAssertFalse(shin.markers.contains { $0.regionID.contains("calf") })
        XCTAssertTrue(shin.markers.contains { $0.regionID == "front-left-shin" })
        let bilateralShin = BodyRegionCatalog.inferMarkers(in: "小腿前酸", kind: .area)
        XCTAssertEqual(bilateralShin.unresolvedTerms, ["小腿前侧"])
    }

    func testBUG040DeviceHistoryMergePreservesNonNilCompletedAtLocalEditsAndSides() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let exercise = Exercise(name: "单臂哑铃划船合并测试", muscleGroup: "背部", equipment: "哑铃")
        context.insert(exercise)
        try context.save()

        let sessionID = UUID()
        let snapshotID = UUID()
        let logID = UUID()
        let start = Date(timeIntervalSince1970: 1_800_100_000)
        let end = start.addingTimeInterval(1800)

        let firstPackage = DeviceHistoryMergePackage(
            schemaVersion: 1,
            source: "phone-a",
            sessions: [
                DeviceHistoryMergeSession(
                    id: sessionID,
                    templateName: "背部",
                    plannedDate: start,
                    startedAt: start,
                    completedAt: end,
                    statusRaw: "completed",
                    notes: "",
                    restEndDate: nil,
                    importIdentifier: "",
                    exercises: [
                        DeviceHistoryMergeExercise(
                            id: snapshotID,
                            sourceExerciseID: exercise.id,
                            exerciseName: exercise.name,
                            order: 0,
                            targetSets: 1,
                            minReps: 10,
                            maxReps: 10,
                            targetWeight: 20,
                            restSeconds: 90,
                            muscleGroup: "背部",
                            equipment: "哑铃",
                            exerciseNotes: "",
                            volumeUnitRaw: "kilogram",
                            performanceNotes: "",
                            feelingRaw: WorkoutFeeling.good.rawValue,
                            bodyWeightKgSnapshot: 76.0,
                            sets: [
                                DeviceHistoryMergeSet(
                                    id: logID,
                                    setNumber: 1,
                                    targetWeight: 20,
                                    targetReps: 10,
                                    actualWeight: 20,
                                    actualReps: 10,
                                    rir: 2,
                                    isWarmup: false,
                                    isCompleted: true,
                                    completedAt: end,
                                    targetWeightSideRaw: MeasurementSide.single.rawValue,
                                    targetRepsSideRaw: MeasurementSide.single.rawValue,
                                    actualWeightSideRaw: MeasurementSide.single.rawValue,
                                    actualRepsSideRaw: MeasurementSide.single.rawValue
                                )
                            ]
                        )
                    ]
                )
            ]
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        _ = try DeviceHistoryMergeService.importPackage(encoder.encode(firstPackage), into: context)

        let importedLog = try XCTUnwrap(context.fetch(FetchDescriptor<SetLog>()).first { $0.id == logID })
        XCTAssertEqual(importedLog.actualWeightSide, .single)
        XCTAssertEqual(importedLog.actualRepsSide, .single)

        // User edits local feeling on phone; re-importing a nil-completedAt / different-feeling package must not wipe local edits
        let importedSnapshot = try XCTUnwrap(context.fetch(FetchDescriptor<SessionExercise>()).first { $0.id == snapshotID })
        importedSnapshot.feeling = .exhausted
        try context.save()

        let secondPackage = DeviceHistoryMergePackage(
            schemaVersion: 1,
            source: "phone-a",
            sessions: [
                DeviceHistoryMergeSession(
                    id: sessionID,
                    templateName: "背部",
                    plannedDate: start,
                    startedAt: start,
                    completedAt: nil,
                    statusRaw: "completed",
                    notes: "",
                    restEndDate: nil,
                    importIdentifier: "",
                    exercises: [
                        DeviceHistoryMergeExercise(
                            id: snapshotID,
                            sourceExerciseID: exercise.id,
                            exerciseName: exercise.name,
                            order: 0,
                            targetSets: 1,
                            minReps: 10,
                            maxReps: 10,
                            targetWeight: 20,
                            restSeconds: 90,
                            muscleGroup: "背部",
                            equipment: "哑铃",
                            exerciseNotes: "",
                            volumeUnitRaw: "kilogram",
                            performanceNotes: "",
                            feelingRaw: WorkoutFeeling.good.rawValue,
                            bodyWeightKgSnapshot: 90.0,
                            sets: [
                                DeviceHistoryMergeSet(
                                    id: logID,
                                    setNumber: 1,
                                    targetWeight: 20,
                                    targetReps: 10,
                                    actualWeight: 20,
                                    actualReps: 10,
                                    rir: 2,
                                    isWarmup: false,
                                    isCompleted: true,
                                    completedAt: nil
                                )
                            ]
                        )
                    ]
                )
            ]
        )
        _ = try DeviceHistoryMergeService.importPackage(encoder.encode(secondPackage), into: context)
        let sessionAfter = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == sessionID })
        XCTAssertEqual(sessionAfter.completedAt, end, "重放合并不得将已有 completedAt 覆盖为 nil")
        XCTAssertEqual(importedLog.completedAt, end, "重放合并不得将组 completedAt 覆盖为 nil")
        XCTAssertEqual(importedSnapshot.feeling, .exhausted, "重放合并不得覆盖本机已修改的动作感受")
        XCTAssertEqual(importedSnapshot.bodyWeightKgSnapshot, 76.0, "重放合并不得覆盖本机已有体重快照")
    }

    func testBUG044And045And082And084CatalogFixes() throws {
        // BUG-044: dual-arm 67518BD0 and single-arm AC3D466D stay separate; 335CAF55 UUID; 1B7909D0 technique guide
        let singleArm = Exercise(id: UUID(uuidString: "AC3D466D-64FC-49B3-B311-CABBD4F2A6DA")!,
            name: "Cable shoulder reverse pull", muscleGroup: "肩部", equipment: "龙门架")
        let dualArm = Exercise(id: UUID(uuidString: "67518BD0-1C2E-464C-8753-EB48E62581DB")!,
            name: "绳索反向飞鸟", muscleGroup: "肩部", equipment: "龙门架")
        let options = ExerciseSelectionCatalog.options(in: [singleArm, dualArm], query: "")
        XCTAssertEqual(Set(options.map(\.id)), [singleArm.id, dualArm.id], "双臂交叉反向飞鸟不得被并入单臂反向飞鸟")

        XCTAssertEqual(
            ExerciseCatalogService.notesSupplementEntries.first(where: { $0.name == "杠铃片胸前转体" })?.id,
            UUID(uuidString: "335CAF55-9728-409F-8ED8-C274969E04DD")!
        )
        XCTAssertNotNil(ExerciseTechniqueCatalog.bundledPersonalEntry(
            id: UUID(uuidString: "1B7909D0-369F-4971-BC98-23CF51D83835")!,
            rawName: "插销配重式臀推",
            equipment: "插销配重臀推机"
        ))

        // BUG-045: exactNameMatch catches duplicate seated dip when editing primary; editing accepted clears canonicalID
        let container = try makeContainer()
        let context = container.mainContext
        let primaryDip = Exercise(name: "坐姿器械臂屈伸", muscleGroup: "手臂", equipment: "器械",
            terminologyCanonicalID: "machine_triceps_press", terminologyDecision: .accepted)
        let aliasDip = Exercise(name: "seated dip", muscleGroup: "手臂", equipment: "器械", isArchived: true,
            terminologyCanonicalID: "machine_triceps_press", terminologyDecision: .accepted)
        context.insert(primaryDip); context.insert(aliasDip)
        try context.save()
        XCTAssertEqual(
            ExerciseCatalogService.exactNameMatch(named: "seated dip", in: [primaryDip, aliasDip], excludingID: primaryDip.id)?.id,
            aliasDip.id
        )
        _ = try ExerciseCatalogService.save(
            exercise: primaryDip,
            name: "我的自命名臂屈伸",
            muscleGroup: "手臂",
            equipment: "器械",
            defaultRestSeconds: 90,
            notes: "",
            referenceURL: "",
            allExercises: [primaryDip, aliasDip],
            in: context
        )
        XCTAssertNil(primaryDip.terminologyCanonicalID, "用户改名已确认动作后应解除旧 canonicalID，防止下次启动被覆回")

        // BUG-084(2): squat consolidation skips in-progress session
        let squat = Exercise(name: "深蹲", muscleGroup: "腿部", equipment: "杠铃")
        let strict = Exercise(name: "严格深蹲", muscleGroup: "腿部", equipment: "杠铃")
        let liveSession = WorkoutSession(templateName: "腿部", plannedDate: .now, status: .inProgress)
        let liveSnap = SessionExercise(sessionID: liveSession.id, exerciseID: strict.id, exerciseName: strict.name, order: 0,
            targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 60, restSeconds: 120)
        let liveLog = SetLog(sessionID: liveSession.id, sessionExerciseID: liveSnap.id, exerciseID: strict.id,
            setNumber: 1, targetWeight: 60, targetReps: 8, actualWeight: 60, actualReps: 8)
        context.insert(squat); context.insert(strict); context.insert(liveSession); context.insert(liveSnap); context.insert(liveLog)
        try context.save()

        try ExerciseCatalogService.consolidateConfirmedSquatDuplicate(in: context)
        XCTAssertEqual(liveSnap.exerciseID, strict.id, "进行中训练不得被后台动作合并改写")
        XCTAssertEqual(liveLog.exerciseID, strict.id)
        XCTAssertFalse(strict.isArchived)
    }

    func testBUG085And086MealDraftTimingResetAndWatchCyclingMatching() {
        // BUG-085(1)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var timing = MealDraftTiming(date: now, now: now)
        timing.acceptPhoto(source: .camera, takenAt: now)
        XCTAssertTrue(timing.canSave)
        timing.resetIfEmpty()
        XCTAssertFalse(timing.canSave)
        XCTAssertEqual(timing.origin, .awaitingPhoto)
        timing.acceptPhoto(source: .library, takenAt: nil)
        XCTAssertEqual(timing.origin, .library)
        XCTAssertFalse(timing.canSave)

        // BUG-086: stale/incompatible link must not lock manual record, and plan/backfilled cycling counts as candidate
        let ride1 = AppleWatchRide(sample: AppleWatchCyclingSample(
            id: UUID(), startDate: now.addingTimeInterval(-1800), endDate: now,
            duration: 1800, distanceMeters: 8000, averageHeartRate: 138, timeZoneIdentifier: "Asia/Shanghai", kind: .outdoor
        ), fallbackTimeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let ride2 = AppleWatchRide(sample: AppleWatchCyclingSample(
            id: UUID(), startDate: now.addingTimeInterval(-3600), endDate: now.addingTimeInterval(-1800),
            duration: 1800, distanceMeters: nil, averageHeartRate: 132, timeZoneIdentifier: "Asia/Shanghai", kind: .indoor
        ), fallbackTimeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let session = WorkoutSession(templateName: "户外骑行", plannedDate: now, startedAt: now, isStartTimeKnown: false, status: .completed)
        let snap = SessionExercise(sessionID: session.id, exerciseID: UUID(), exerciseName: "户外骑行", order: 0,
            targetSets: 1, minReps: 1, maxReps: 1, targetWeight: 0, restSeconds: 0, muscleGroup: "心肺", volumeUnit: .second)
        let planLog = SetLog(sessionID: session.id, sessionExerciseID: snap.id, exerciseID: snap.exerciseID,
            setNumber: 1, targetWeight: 0, targetReps: 1800, actualWeight: 0, actualReps: 1800,
            isCompleted: true, actualEntrySource: .plan)
        let entry = TrainingScheduleMonthContent.Entry.session(session, linkedSchedule: nil)

        // Even if indoor ride2 has a stale/incompatible choice pointing to outdoor session.id, outdoor ride1 must still see session as candidate
        let projection = HomeAppleWatchCycling(
            rides: [ride1, ride2],
            choices: [ride2.id: .linked(session.id)],
            localDay: ride1.localDay,
            entries: [entry],
            localExercises: [snap],
            logs: [planLog]
        )
        let outdoorEntry = projection.entries.first { $0.id == ride1.id }
        XCTAssertEqual(outdoorEntry?.candidates.map(\.id), [session.id])
    }

    func testIndependentReviewFollowUpFixes() throws {
        // P1-3: Cross-day HealthKit re-import must not duplicate Day 1 bodyFat
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let day1WeightDate = calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 8, minute: 0))!
        let day1FatDate = calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 8, minute: 5))!
        let day2WeightDate = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 8, minute: 0))!
        let existingDay1 = BodyMeasurement(date: day1FatDate, weightKg: 75.0, bodyFatPercent: 18.0, source: .healthKit)
        let day2Snapshot = HealthBodySnapshot(
            weightKg: 74.8,
            weightDate: day2WeightDate,
            bodyFatPercent: 18.0,
            bodyFatDate: day1FatDate,
            date: day2WeightDate
        )
        let entries = day2Snapshot.datedEntries(calendar: calendar)
        let newEntries = HealthBodySnapshot.deduplicatedEntries(from: entries, existing: [existingDay1], calendar: calendar)
        XCTAssertEqual(newEntries.count, 1)
        XCTAssertEqual(newEntries.first?.weightKg, 74.8)
        XCTAssertNil(newEntries.first?.bodyFatPercent)
        _ = day1WeightDate

        // P2-4: 335CAF55 technique guide matches "杠铃片"
        XCTAssertNotNil(ExerciseTechniqueCatalog.bundledPersonalEntry(
            id: UUID(uuidString: "335CAF55-9728-409F-8ED8-C274969E04DD")!,
            rawName: "杠铃片胸前转体",
            equipment: "杠铃片"
        ))

        // P2-5: Editing accepted exercise clears stale terminologyStandardNameEN/ZH
        let container = try makeContainer()
        let context = container.mainContext
        let dip = Exercise(name: "坐姿器械臂屈伸", muscleGroup: "手臂", equipment: "器械",
            terminologyCanonicalID: "machine_triceps_press", terminologyStandardNameZH: "坐姿器械臂屈伸",
            terminologyStandardNameEN: "Seated Dip", terminologyDecision: .accepted)
        context.insert(dip)
        try context.save()
        _ = try ExerciseCatalogService.save(
            exercise: dip, name: "自命名下压", muscleGroup: "手臂", equipment: "器械",
            defaultRestSeconds: 90, notes: "", referenceURL: "", allExercises: [dip], in: context
        )
        XCTAssertNil(dip.terminologyStandardNameEN)
        XCTAssertNil(dip.terminologyStandardNameZH)

        // P2-6: deleteTemplate preserves .planned schedule still linked to a discarded WorkoutSession
        let template = WorkoutTemplate(name: "待删模板", weekday: 3, isOneOff: false)
        let linkedSchedule = ScheduledWorkout(templateID: template.id, templateName: template.name, plannedDate: day2WeightDate, status: .planned)
        let discardedSession = WorkoutSession(scheduledWorkoutID: linkedSchedule.id, templateID: template.id,
            templateName: template.name, plannedDate: day2WeightDate, status: .discarded)
        context.insert(template); context.insert(linkedSchedule); context.insert(discardedSession)
        try context.save()
        try ScheduleService.deleteTemplate(template, in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), 1, "仍被已放弃训练引用的计划日程不得在删除模板时成为孤儿")

        // P2-8: TrainingMetrics.volumeSummary uses bodyweight actualWeight fallback when snapshot weight is nil
        let sessionID = UUID()
        let bwSnap = SessionExercise(sessionID: sessionID, exerciseID: UUID(), exerciseName: "引体向上", order: 0,
            targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 0, restSeconds: 90,
            muscleGroup: "背部", volumeUnit: .bodyweight, bodyWeightKgSnapshot: nil)
        let bwLog = SetLog(sessionID: sessionID, sessionExerciseID: bwSnap.id, exerciseID: bwSnap.exerciseID,
            setNumber: 1, targetWeight: 0, targetReps: 8, actualWeight: 72, actualReps: 10, isCompleted: true)
        XCTAssertEqual(TrainingMetrics.volumeSummary(sessionExercises: [bwSnap], setLogs: [bwLog])[.bodyweight], 720)
    }

    func testApprovedBatch2ArtworksAndTechniqueGuidesResolveExactIdentities() throws {
        let cases: [(id: String, name: String, equipment: String, asset: String)] = [
            ("67518BD0-1C2E-464C-8753-EB48E62581DB", "绳索反向飞鸟", "龙门架", "ExerciseArtwork-standing-dual-arm-crossed-cable-reverse-fly"),
            ("2C6DC18B-4666-4DED-AEC1-A9F21C4CFA68", "地雷杆三关节伸展", "地雷杆", "ExerciseArtwork-landmine-triple-extension"),
            ("7D8FA24F-DF82-48E9-B0C6-8C76E16F811D", "保加利亚横向踮脚跳", "自重", "ExerciseArtwork-bulgarian-lateral-calf-hop"),
            ("3189EDE7-FD3A-4414-94B1-71E1793A1986", "杠铃片侧边挤压", "杠铃片", "ExerciseArtwork-standing-plate-side-bend"),
            ("63EA5A3E-8085-49AE-8E6F-3DAF191A0130", "臀桥壶铃侧旋", "壶铃", "ExerciseArtwork-glute-bridge-kettlebell-rotation"),
            ("DD3BB82E-7B27-42E3-BC51-47164C30B3A7", "蜘蛛跳", "自重", "ExerciseArtwork-spider-jump"),
            ("D3ECDF2D-9BEF-4573-AA4C-350B906DD845", "哑铃上摇", "哑铃", "ExerciseArtwork-dumbbell-upward-swing"),
            ("D8CAD651-CDFF-409D-BE24-B6083B82F0D5", "弓步提膝推举", "哑铃", "ExerciseArtwork-lunge-knee-drive-press"),
            ("CE264CE5-4550-4CD8-BF89-9FB59B2A9FB8", "转体火箭推", "哑铃", "ExerciseArtwork-rotational-dumbbell-thruster"),
            ("5C52DA81-1416-5684-A5A0-0D45AE4E6980", "杠铃片交替曲髋绕颈（单边）", "杠铃片", "ExerciseArtwork-single-leg-plate-halo"),
            ("6E4B410E-45A2-5FC3-BDC8-0FD0717846A8", "杠铃片铰链曲髋转体（单边）", "杠铃片", "ExerciseArtwork-single-leg-hinge-plate-rotation"),
            (ExerciseCatalogService.indoorBikeExerciseID.uuidString, "室内单车骑行", "固定单车", "ExerciseArtwork-stationary-bicycle"),
            (ExerciseCatalogService.ellipticalExerciseID.uuidString, "椭圆机", "椭圆机", "ExerciseArtwork-elliptical")
        ]

        for item in cases {
            let uuid = try XCTUnwrap(UUID(uuidString: item.id))
            XCTAssertNotNil(UIImage(named: item.asset), "Missing bundled asset \(item.asset)")
            XCTAssertNotNil(ExerciseArtworkView.resolvedImage(exerciseID: uuid, name: item.name),
                "Expected artwork for \(item.name)")
            XCTAssertNil(ExerciseArtworkView.resolvedImage(exerciseID: UUID(), name: item.name),
                "Wrong UUID must not resolve artwork for \(item.name)")
            XCTAssertNil(ExerciseArtworkView.resolvedImage(exerciseID: uuid, name: item.name + "改名"),
                "Wrong name must not resolve artwork for \(item.name)")
            XCTAssertNotNil(ExerciseTechniqueCatalog.bundledPersonalEntry(
                id: uuid, rawName: item.name, equipment: item.equipment
            ), "Missing technique guide for \(item.name)")
        }
    }

    func testConfirmedDuplicateAndCardioSplitMigrationIsIdempotentAndPreservesHistory() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let primaryPullUp = Exercise(id: ExerciseCatalogService.primaryPullUpID, name: "引体向上",
            muscleGroup: "背部", equipment: "自重", volumeUnit: .bodyweight)
        let dupPullUp = Exercise(id: ExerciseCatalogService.duplicatePullUpID, name: "引体向上",
            muscleGroup: "背部", equipment: "自重", volumeUnit: .bodyweight)
        let countRope = Exercise(id: ExerciseCatalogService.countJumpRopeID, name: "跳绳",
            muscleGroup: "其他", equipment: "跳绳", volumeUnit: .count)
        let secondRope = Exercise(id: ExerciseCatalogService.secondJumpRopeID, name: "跳绳",
            muscleGroup: "心肺", equipment: "跳绳", volumeUnit: .second)
        let combinedCardio = Exercise(id: ExerciseCatalogService.legacyCombinedCardioID, name: "轻松单车／椭圆机",
            muscleGroup: "心肺", equipment: "单车或椭圆机", volumeUnit: .second)
        let dbSwing = Exercise(id: UUID(uuidString: "D3ECDF2D-9BEF-4573-AA4C-350B906DD845")!,
            name: "哑铃上摇", muscleGroup: "其他", equipment: "未记录", volumeUnit: .kilogram)
        let lungePress = Exercise(id: UUID(uuidString: "D8CAD651-CDFF-409D-BE24-B6083B82F0D5")!,
            name: "弓步提膝推举", muscleGroup: "其他", equipment: "", volumeUnit: .kilogram)
        let thruster = Exercise(id: UUID(uuidString: "CE264CE5-4550-4CD8-BF89-9FB59B2A9FB8")!,
            name: "转体火箭推", muscleGroup: "其他", equipment: "未记录", volumeUnit: .kilogram)

        [primaryPullUp, dupPullUp, countRope, secondRope, combinedCardio, dbSwing, lungePress, thruster]
            .forEach(context.insert)

        let backTemplate = WorkoutTemplate(name: "背部＋二头 · 高集中容量", weekday: 2, isActive: false, isOneOff: true)
        let backRow = TemplateExercise(templateID: backTemplate.id, exerciseID: dupPullUp.id, order: 0,
            targetSets: 4, minReps: 6, maxReps: 8, targetWeight: 0, restSeconds: 90)
        let oldRopeTemplate = WorkoutTemplate(name: "跳绳① · 10轮60/45", weekday: 3, isActive: false, isOneOff: true)
        let oldRopeRow = TemplateExercise(templateID: oldRopeTemplate.id, exerciseID: secondRope.id, order: 0,
            targetSets: 10, minReps: 60, maxReps: 60, targetWeight: 0, restSeconds: 45)
        let plannedCardioTemplate = WorkoutTemplate(name: "单车有氧 · 30分钟", weekday: 3, isActive: false, isOneOff: true)
        let plannedCardioSnap = ScheduledWorkoutExerciseSnapshot(
            id: UUID(), exerciseID: combinedCardio.id, exerciseName: "单车有氧", muscleGroup: "心肺",
            equipment: "单车或椭圆机", exerciseNotes: "稳定有氧", referenceURL: "", volumeUnit: .second,
            order: 0, targetSets: 1, minReps: 1800, maxReps: 1800, targetWeight: 0, restSeconds: 0,
            plannedSets: [WorkoutSetPlan(weight: 0, reps: 1800, actualDefaultPolicy: .blank)],
            planPattern: .fixed, patternSource: .exerciseOverride)
        let plannedDay = FatLossCalendar.date(2026, 12, 1)
        let plannedCardioSchedule = ScheduledWorkout(templateID: plannedCardioTemplate.id,
            templateName: plannedCardioTemplate.name, plannedDate: plannedDay,
            isManuallyScheduled: true, planSnapshot: [plannedCardioSnap])
        plannedCardioSchedule.plannedLocalDay = "2026-12-01"

        // First confirm an active in-progress workout defers migration completely
        let activeWorkout = WorkoutSession(templateName: "训练中", plannedDate: plannedDay, startedAt: plannedDay, status: .inProgress)
        [backTemplate, oldRopeTemplate, plannedCardioTemplate].forEach(context.insert)
        [backRow, oldRopeRow].forEach(context.insert)
        context.insert(plannedCardioSchedule)
        context.insert(activeWorkout)
        try context.save()

        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        XCTAssertFalse(dupPullUp.isArchived, "进行中训练应延后收敛迁移")
        XCTAssertFalse(secondRope.isArchived)
        XCTAssertFalse(combinedCardio.isArchived)

        // Complete workout, then run migration twice to assert idempotency
        activeWorkout.status = .completed
        try context.save()

        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        try context.save()
        let countAfterFirst = try context.fetchCount(FetchDescriptor<Exercise>())
        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), countAfterFirst, "重复运行不得新增重复动作")

        // B1: duplicate pull-up rewired & archived
        XCTAssertFalse(primaryPullUp.isArchived)
        XCTAssertTrue(dupPullUp.isArchived)
        XCTAssertEqual(backRow.exerciseID, primaryPullUp.id)

        // B2: second-based jump rope archived without mutating old template; count-based promoted to 心肺
        XCTAssertFalse(countRope.isArchived)
        XCTAssertEqual(countRope.muscleGroup, "心肺")
        XCTAssertEqual(countRope.volumeUnit, .count)
        XCTAssertTrue(secondRope.isArchived)
        XCTAssertEqual(oldRopeRow.exerciseID, secondRope.id, "历史按秒一次性模板不得改绑为次数")
        XCTAssertEqual(oldRopeRow.minReps, 60)

        // A2: combined bike/elliptical archived and split into two standalone active exercises
        XCTAssertTrue(combinedCardio.isArchived)
        let allExercises = try context.fetch(FetchDescriptor<Exercise>())
        let activeBike = try XCTUnwrap(allExercises.first { $0.id == ExerciseCatalogService.indoorBikeExerciseID })
        let activeElliptical = try XCTUnwrap(allExercises.first { $0.id == ExerciseCatalogService.ellipticalExerciseID })
        XCTAssertFalse(activeBike.isArchived)
        XCTAssertEqual(activeBike.name, "室内单车骑行")
        XCTAssertEqual(activeBike.equipment, "固定单车")
        XCTAssertFalse(activeElliptical.isArchived)
        XCTAssertEqual(activeElliptical.name, "椭圆机")
        XCTAssertEqual(activeElliptical.equipment, "椭圆机")

        // Editing an existing planned schedule whose snapshot still carries archived B14AEC6E succeeds seamlessly
        let baseline = try ScheduledPlanEditService.begin(scheduleID: plannedCardioSchedule.id, in: context)
        if case .cardio(var cardioDraft)? = baseline.draft {
            XCTAssertEqual(cardioDraft.exerciseID, activeBike.id)
            cardioDraft.targetSeconds = 2100
            let updated = try ScheduledPlanEditService.save(.cardio(cardioDraft), expected: baseline, in: context)
            XCTAssertEqual(updated.planSnapshot.first?.exerciseID, activeBike.id)
            XCTAssertEqual(updated.planSnapshot.first?.minReps, 2100)
        } else {
            XCTFail("Expected cardio draft for planned cardio schedule")
        }

        // C6/C7/C8: equipment backfilled to 哑铃
        XCTAssertEqual(dbSwing.equipment, "哑铃")
        XCTAssertEqual(lungePress.equipment, "哑铃")
        XCTAssertEqual(thruster.equipment, "哑铃")
    }

    func testConfirmedIndoorBikeRenameMigrationUpdatesAllowlistIdempotentlyAndPreservesOthers() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let activeBike = Exercise(id: ExerciseCatalogService.indoorBikeExerciseID, name: "单车有氧",
            muscleGroup: "心肺", equipment: "固定单车", volumeUnit: .second)
        let archivedCombined = Exercise(id: ExerciseCatalogService.legacyCombinedCardioID, name: "轻松单车／椭圆机",
            muscleGroup: "心肺", equipment: "单车或椭圆机", volumeUnit: .second)
        archivedCombined.isArchived = true
        let outdoorBike = Exercise(id: CardioWorkoutService.outdoorCyclingID, name: "户外骑行",
            muscleGroup: "心肺", equipment: "自行车", volumeUnit: .second)
        [activeBike, archivedCombined, outdoorBike].forEach(context.insert)

        let nov27 = FatLossCalendar.date(2026, 11, 27)
        let oct20 = FatLossCalendar.date(2026, 10, 20)
        let dec01 = FatLossCalendar.date(2026, 12, 1)

        func snapshot(_ name: String) -> [ScheduledWorkoutExerciseSnapshot] {
            [.init(id: UUID(), exerciseID: ExerciseCatalogService.legacyCombinedCardioID, exerciseName: name,
                   muscleGroup: "心肺", equipment: "单车或椭圆机", exerciseNotes: "", referenceURL: "",
                   volumeUnit: .second, order: 0, targetSets: 1, minReps: 1800, maxReps: 1800,
                   targetWeight: 0, restSeconds: 0,
                   plannedSets: [WorkoutSetPlan(weight: 0, reps: 1800, actualDefaultPolicy: .blank)],
                   planPattern: .fixed, patternSource: .exerciseOverride)]
        }

        let nov27Template = WorkoutTemplate(id: UUID(uuidString: "E496FD8A-5B61-41C8-AFCF-B4608EC5AFE2")!,
            name: "固定单车连续骑行 · 30分钟", weekday: 5, isActive: false, isOneOff: true)
        let dec01Template = WorkoutTemplate(id: UUID(uuidString: "0CE4AD73-7536-47E6-8BEF-7B233596932E")!,
            name: "单车有氧 · 30分钟", weekday: 2, isActive: false, isOneOff: true)
        let nov27Schedule = ScheduledWorkout(id: UUID(uuidString: "A576E59B-C71E-4159-963B-A03381CD1EFE")!,
            templateID: nov27Template.id, templateName: "固定单车连续骑行 · 30分钟", plannedDate: nov27,
            status: .completed, isManuallyScheduled: true, planSnapshot: snapshot("轻松单车／椭圆机"))
        nov27Schedule.plannedLocalDay = "2026-11-27"
        let dec01Schedule = ScheduledWorkout(id: UUID(uuidString: "AE8A04C4-7897-5F86-B8DE-C33F27AA0B53")!,
            templateID: dec01Template.id, templateName: "单车有氧 · 30分钟", plannedDate: dec01,
            status: .planned, isManuallyScheduled: true, planSnapshot: snapshot("单车有氧"))
        dec01Schedule.plannedLocalDay = "2026-12-01"
        let syntheticSchedule = ScheduledWorkout(id: UUID(uuidString: "E0120100-2026-4121-8000-000000000001")!,
            templateID: UUID(), templateName: "单车有氧 · 30分钟", plannedDate: dec01,
            status: .planned, isManuallyScheduled: true, planSnapshot: snapshot("单车有氧"))

        let nov27Session = WorkoutSession(id: UUID(uuidString: "2F285FCD-8306-4EEB-A16E-ECDC337C7357")!,
            scheduledWorkoutID: nov27Schedule.id, templateID: nov27Template.id,
            templateName: "固定单车连续骑行 · 30分钟", plannedDate: nov27, startedAt: nov27, status: .completed)
        nov27Session.cardioResistanceLevel = 12
        let nov27Item = SessionExercise(id: UUID(uuidString: "48E8DFD6-3DE9-4A78-BB9B-5AF5F1D4F37A")!,
            sessionID: nov27Session.id, exerciseID: ExerciseCatalogService.legacyCombinedCardioID,
            exerciseName: "轻松单车／椭圆机", order: 0, targetSets: 1, minReps: 1800, maxReps: 1800,
            targetWeight: 0, restSeconds: 0, muscleGroup: "心肺", volumeUnit: .second, equipmentSnapshot: "单车或椭圆机")

        let oct20Session = WorkoutSession(id: UUID(uuidString: "2FFB2917-9D3A-4234-9CE7-ED5DC1593BAB")!,
            templateName: "固定单车 · 稳定有氧35分钟 · R1", plannedDate: oct20, startedAt: oct20, status: .completed)
        oct20Session.cardioResistanceLevel = 10
        let oct20Item = SessionExercise(id: UUID(uuidString: "E20089F2-B1A4-4696-A289-98F619490FE9")!,
            sessionID: oct20Session.id, exerciseID: ExerciseCatalogService.legacyCombinedCardioID,
            exerciseName: "固定单车 · 稳定有氧35分钟", order: 0, targetSets: 1, minReps: 2100, maxReps: 2100,
            targetWeight: 0, restSeconds: 0, muscleGroup: "心肺", volumeUnit: .second, equipmentSnapshot: "单车或椭圆机")

        let ambiguousSession = WorkoutSession(id: UUID(uuidString: "07BE2A45-2E8B-4E24-8325-29FB034E4AE9")!,
            templateName: "单车／椭圆机 · Zone 2", plannedDate: oct20, startedAt: oct20, status: .completed)
        let outdoorSession = WorkoutSession(id: UUID(uuidString: "21C639D6-4FEA-4EEE-A94F-A1DC18ADC6EE")!,
            templateName: "户外骑行", plannedDate: nov27, startedAt: nov27, status: .completed)
        let inProgress = WorkoutSession(templateName: "进行中", plannedDate: dec01, startedAt: dec01, status: .inProgress)

        [nov27Template, dec01Template].forEach(context.insert)
        [nov27Schedule, dec01Schedule, syntheticSchedule].forEach(context.insert)
        [nov27Session, oct20Session, ambiguousSession, outdoorSession, inProgress].forEach(context.insert)
        [nov27Item, oct20Item].forEach(context.insert)
        try context.save()

        // Deferred while a workout is in progress
        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        XCTAssertEqual(activeBike.name, "单车有氧")
        XCTAssertEqual(nov27Session.templateName, "固定单车连续骑行 · 30分钟")

        // Complete active workout and run twice for idempotency
        inProgress.status = .completed
        try context.save()
        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        try context.save()
        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        try context.save()

        XCTAssertEqual(activeBike.name, "室内单车骑行")
        XCTAssertEqual(nov27Template.name, "室内单车骑行 · 30分钟")
        XCTAssertEqual(dec01Template.name, "室内单车骑行 · 30分钟")
        XCTAssertEqual(nov27Schedule.templateName, "室内单车骑行 · 30分钟")
        XCTAssertEqual(nov27Schedule.planSnapshot.first?.exerciseName, "室内单车骑行")
        XCTAssertEqual(dec01Schedule.templateName, "室内单车骑行 · 30分钟")
        XCTAssertEqual(dec01Schedule.planSnapshot.first?.exerciseName, "室内单车骑行")
        XCTAssertEqual(nov27Session.templateName, "室内单车骑行 · 30分钟")
        XCTAssertEqual(nov27Session.cardioResistanceLevel, 12)
        XCTAssertEqual(nov27Item.exerciseName, "室内单车骑行")
        XCTAssertEqual(nov27Item.exerciseID, ExerciseCatalogService.legacyCombinedCardioID)
        XCTAssertEqual(oct20Session.templateName, "室内单车骑行 · 稳定有氧35分钟 · R1")
        XCTAssertEqual(oct20Session.cardioResistanceLevel, 10)
        XCTAssertEqual(oct20Item.exerciseName, "室内单车骑行 · 稳定有氧35分钟")

        // Non-allowlisted and ambiguous records stay untouched
        XCTAssertEqual(archivedCombined.name, "轻松单车／椭圆机")
        XCTAssertTrue(archivedCombined.isArchived)
        XCTAssertEqual(outdoorBike.name, "户外骑行")
        XCTAssertEqual(ambiguousSession.templateName, "单车／椭圆机 · Zone 2")
        XCTAssertEqual(outdoorSession.templateName, "户外骑行")
        XCTAssertEqual(syntheticSchedule.templateName, "单车有氧 · 30分钟")

        // Future user edits are never reverted by startup migration (compare-and-swap guard)
        dec01Schedule.templateName = "椭圆机 · 30分钟"
        try context.save()
        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        XCTAssertEqual(dec01Schedule.templateName, "椭圆机 · 30分钟")
    }

    // MARK: - REQ-20261201-165355 Early Future Workout Execution & Interval Shift

    private enum ForcedCommitError: Error { case simulatedFailure }

    private func applyConfirmedDailyTestSchedule(
        id: UUID,
        localDay: String,
        title: String,
        exercise: Exercise,
        reps: Int,
        weight: Double,
        preferenceCode: String,
        in context: ModelContext
    ) throws -> ScheduledWorkout {
        let source = "# 隔离单日确认 \(localDay) \(title)"
        let set = WorkoutSetPlan(
            weight: weight,
            reps: reps,
            weightSide: exercise.volumeUnit.recordsNumericLoad ? .bilateral : .unknown,
            repsSide: .bilateral,
            actualDefaultPolicy: .blank,
            prescription: WorkoutSetPrescription(
                label: exercise.volumeUnit == .second ? "稳定有氧" : "常规组",
                repsLower: reps,
                repsUpper: reps,
                rirLower: nil,
                rirUpper: nil,
                restLowerSeconds: 60,
                restUpperSeconds: 90,
                effortCue: "控制动作"
            )
        )
        let packet = ConfirmedDailyTrainingPlanPacket(
            version: 1,
            id: id,
            localDay: localDay,
            timeZoneIdentifier: "Asia/Shanghai",
            title: title,
            preferenceRevisionCode: preferenceCode,
            confirmedAt: try XCTUnwrap(MealLocalDay.date("2026-11-30", timeZone: TimeZone(identifier: "Asia/Shanghai")!)),
            confirmationReference: "TEST-EARLY-SHIFT-\(localDay)",
            sourceMarkdown: source,
            sourceSHA256: ConfirmedTrainingPlanService.digest(Data(source.utf8)),
            guidance: "测试指导",
            exercises: [
                ConfirmedDailyPlanExercise(
                    catalogExerciseID: exercise.id,
                    catalogName: exercise.name,
                    equipment: exercise.equipment,
                    volumeUnit: exercise.volumeUnit,
                    displayName: exercise.name,
                    loadGuidance: "常规口径",
                    notes: "测试备注",
                    plannedSets: [set]
                )
            ]
        )
        let preview = try ConfirmedDailyTrainingPlanService.preview(packet, in: context)
        XCTAssertEqual(preview.conflicts, [], "确认包不应有冲突：\(preview.conflicts)")
        _ = try ConfirmedDailyTrainingPlanService.apply(expectedPreview: preview, in: context)
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        return try XCTUnwrap(schedules.first { $0.id == id })
    }

    func testEarlyStrengthCompletionMovesToTodayShiftsIntervalAndUpdatesProgress() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let dec1 = try XCTUnwrap(MealLocalDay.date("2026-12-01", timeZone: shanghai))

        try TrainingPreferenceService.ensureStartupPreferences(
            in: context,
            includeAlternating: true,
            includeFullBody: true,
            includeStandardTail: true
        )
        try context.save()
        let prefCode = try XCTUnwrap(try TrainingPreferenceService.current(in: context, on: dec1)?.revisionCode)

        let bikeEx = Exercise(name: "单车有氧", muscleGroup: "心肺", equipment: "固定单车", volumeUnit: .second)
        let backEx = Exercise(name: "高位下拉", muscleGroup: "背部", equipment: "器械", volumeUnit: .kilogram)
        let ellipEx = Exercise(name: "椭圆机", muscleGroup: "心肺", equipment: "椭圆机", volumeUnit: .second)
        let upperEx = Exercise(name: "杠铃卧推", muscleGroup: "胸部", equipment: "杠铃", volumeUnit: .kilogram)
        [bikeEx, backEx, ellipEx, upperEx].forEach(context.insert)
        try context.save()

        let bike = try applyConfirmedDailyTestSchedule(id: UUID(), localDay: "2026-12-01", title: "单车有氧 · 30分钟",
            exercise: bikeEx, reps: 1800, weight: 0, preferenceCode: prefCode, in: context)
        let back = try applyConfirmedDailyTestSchedule(id: UUID(), localDay: "2026-12-02", title: "背部专项＋二头＋核心",
            exercise: backEx, reps: 10, weight: 40, preferenceCode: prefCode, in: context)
        let ellip = try applyConfirmedDailyTestSchedule(id: UUID(), localDay: "2026-12-03", title: "椭圆机 · 30分钟",
            exercise: ellipEx, reps: 1800, weight: 0, preferenceCode: prefCode, in: context)
        let upper = try applyConfirmedDailyTestSchedule(id: UUID(), localDay: "2026-12-04", title: "上肢综合",
            exercise: upperEx, reps: 8, weight: 60, preferenceCode: prefCode, in: context)

        // Preview shows back moving Dec 2 -> Dec 1 and bike shifting Dec 1 -> Dec 2; Dec 3 & Dec 4 untouched.
        let preview = try XCTUnwrap(ScheduleService.previewEarlyExecutionShift(for: back, toToday: dec1, timeZone: shanghai, in: context))
        XCTAssertEqual(preview.originalLocalDay, "2026-12-02")
        XCTAssertEqual(preview.targetLocalDay, "2026-12-01")
        XCTAssertEqual(preview.shiftedItems.map(\.scheduleID), [bike.id])
        XCTAssertEqual(preview.shiftedItems.first?.fromLocalDay, "2026-12-01")
        XCTAssertEqual(preview.shiftedItems.first?.toLocalDay, "2026-12-02")

        // Starting tomorrow's strength workout must not move any schedule yet; discarding leaves everything untouched.
        let firstSessionID = try WorkoutService.start(schedule: back, in: context)
        XCTAssertEqual(TrainingScheduleDate.localDay(back, timeZone: shanghai), "2026-12-02")
        XCTAssertEqual(TrainingScheduleDate.localDay(bike, timeZone: shanghai), "2026-12-01")
        let firstSession = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == firstSessionID })
        try WorkoutService.discard(session: firstSession, schedules: [bike, back, ellip, upper], in: context)
        XCTAssertEqual(back.status, .planned)
        XCTAssertEqual(TrainingScheduleDate.localDay(back, timeZone: shanghai), "2026-12-02")
        XCTAssertEqual(TrainingScheduleDate.localDay(bike, timeZone: shanghai), "2026-12-01")

        // Start again, complete its working set, then finish on Dec 1.
        let sessionID = try WorkoutService.start(schedule: back, in: context)
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == sessionID })
        let logs = try context.fetch(FetchDescriptor<SetLog>()).filter { $0.sessionID == sessionID }
        for log in logs {
            log.actualWeight = 45
            log.actualReps = 10
            log.actualWeightIsBlank = false
            log.isCompleted = true
        }
        try context.save()

        let shiftPlan = try WorkoutService.finish(
            session: session,
            schedules: [bike, back, ellip, upper],
            at: dec1,
            timeZone: shanghai,
            in: context
        )
        XCTAssertEqual(shiftPlan?.targetLocalDay, "2026-12-01")
        XCTAssertEqual(shiftPlan?.shiftedItems.map(\.scheduleID), [bike.id])

        XCTAssertEqual(back.status, .completed)
        XCTAssertEqual(TrainingScheduleDate.localDay(back, timeZone: shanghai), "2026-12-01")
        XCTAssertNotNil(back.originalPlannedDate)
        XCTAssertEqual(session.status, .completed)
        XCTAssertEqual(TrainingHistoryDate.localDay(session, schedule: back, timeZone: shanghai), "2026-12-01")

        XCTAssertEqual(bike.status, .planned)
        XCTAssertEqual(TrainingScheduleDate.localDay(bike, timeZone: shanghai), "2026-12-02")
        XCTAssertNotNil(bike.originalPlannedDate)
        XCTAssertEqual(TrainingScheduleDate.localDay(ellip, timeZone: shanghai), "2026-12-03")
        XCTAssertEqual(TrainingScheduleDate.localDay(upper, timeZone: shanghai), "2026-12-04")

        // Confirmed daily plan audit chains must still pass full readback integrity verification.
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: back.id, in: context)?.schedule.localDay, "2026-12-01")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: bike.id, in: context)?.schedule.localDay, "2026-12-02")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: ellip.id, in: context)?.schedule.localDay, "2026-12-03")

        // Progress projection on Dec 1 immediately counts the early-completed workout.
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = shanghai
        let allSessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let allSnapshots = try context.fetch(FetchDescriptor<SessionExercise>())
        let allLogs = try context.fetch(FetchDescriptor<SetLog>())
        let allSchedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let progress = ProgressProjection.read(
            sessions: allSessions, snapshots: allSnapshots, sets: allLogs,
            schedules: allSchedules, rope: [], measurements: [],
            exercises: [bikeEx, backEx, ellipEx, upperEx], asOf: dec1, calendar: cal
        )
        XCTAssertEqual(progress.completedCount, 1)
        XCTAssertEqual(progress.workSets.count, 1)

        // Home summary on Dec 1 shows green completed with zero pending schedules remaining on Dec 1.
        let dec1Summary = TrainingDaySummary(
            localDay: "2026-12-01",
            schedules: allSchedules,
            sessions: allSessions,
            progress: [session.id: TrainingWorkSetProgress(completed: 1, total: 1)],
            timeZone: shanghai
        )
        XCTAssertEqual(dec1Summary.feedback.tone, .green)
        XCTAssertEqual(dec1Summary.pendingScheduleCount, 0)
    }

    func testEarlyStrengthMultiDayIntervalShiftAndAtomicRollbackOnCommitFailure() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let dec1 = try XCTUnwrap(MealLocalDay.date("2026-12-01", timeZone: shanghai))

        let exercise = Exercise(name: "哑铃卧推", muscleGroup: "胸部", equipment: "哑铃", volumeUnit: .kilogram)
        context.insert(exercise)
        let template = WorkoutTemplate(name: "目标力量", weekday: 5, isActive: false, isOneOff: true)
        context.insert(template)
        let item = TemplateExercise(templateID: template.id, exerciseID: exercise.id, order: 0,
            targetSets: 1, minReps: 8, maxReps: 10, targetWeight: 20, restSeconds: 90,
            plannedSets: [WorkoutSetPlan(weight: 20, reps: 10)])
        context.insert(item)

        func makeSchedule(_ day: String, name: String, templateID: UUID = UUID(), status: ScheduleStatus = .planned) throws -> ScheduledWorkout {
            let anchor = try XCTUnwrap(MealLocalDay.date(day, timeZone: shanghai))
            let s = ScheduledWorkout(templateID: templateID, templateName: name, plannedDate: anchor, isManuallyScheduled: true)
            s.plannedLocalDay = day
            s.plannedTimeZoneIdentifier = shanghai.identifier
            s.status = status
            context.insert(s)
            return s
        }

        let day1Pending = try makeSchedule("2026-12-01", name: "周一待练")
        let day2Pending = try makeSchedule("2026-12-02", name: "周二待练")
        let day2Skipped = try makeSchedule("2026-12-02", name: "周二已跳过", status: .skipped)
        let day2Done = try makeSchedule("2026-12-02", name: "周二已完成", status: .completed)
        let day4Target = try makeSchedule("2026-12-04", name: "周四目标", templateID: template.id)
        let day5Untouched = try makeSchedule("2026-12-05", name: "周五不顺延")
        try context.save()

        let sessionID = try WorkoutService.start(schedule: day4Target, in: context)
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == sessionID })
        let allSchedules = [day1Pending, day2Pending, day2Skipped, day2Done, day4Target, day5Untouched]

        // Simulated commit failure must roll back EVERY schedule and session field cleanly.
        XCTAssertThrowsError(try WorkoutService.finish(
            session: session,
            schedules: allSchedules,
            at: dec1,
            timeZone: shanghai,
            in: context,
            commit: { _ in throw ForcedCommitError.simulatedFailure }
        ))
        XCTAssertEqual(session.status, .inProgress)
        XCTAssertEqual(TrainingHistoryDate.localDay(session, schedule: day4Target, timeZone: shanghai), "2026-12-04")
        XCTAssertEqual(day4Target.status, .inProgress)
        XCTAssertEqual(TrainingScheduleDate.localDay(day4Target, timeZone: shanghai), "2026-12-04")
        XCTAssertEqual(TrainingScheduleDate.localDay(day1Pending, timeZone: shanghai), "2026-12-01")
        XCTAssertEqual(TrainingScheduleDate.localDay(day2Pending, timeZone: shanghai), "2026-12-02")

        // Real commit succeeds: [Dec 1, Dec 4) pending plans shift +1; skipped/completed/Dec 5 stay fixed.
        let plan = try WorkoutService.finish(
            session: session,
            schedules: allSchedules,
            at: dec1,
            timeZone: shanghai,
            in: context
        )
        XCTAssertEqual(plan?.shiftedItems.map(\.scheduleID), [day1Pending.id, day2Pending.id])
        XCTAssertEqual(TrainingScheduleDate.localDay(day4Target, timeZone: shanghai), "2026-12-01")
        XCTAssertEqual(TrainingScheduleDate.localDay(day1Pending, timeZone: shanghai), "2026-12-02")
        XCTAssertEqual(TrainingScheduleDate.localDay(day2Pending, timeZone: shanghai), "2026-12-03")
        XCTAssertEqual(TrainingScheduleDate.localDay(day2Skipped, timeZone: shanghai), "2026-12-02")
        XCTAssertEqual(TrainingScheduleDate.localDay(day2Done, timeZone: shanghai), "2026-12-02")
        XCTAssertEqual(TrainingScheduleDate.localDay(day5Untouched, timeZone: shanghai), "2026-12-05")
    }

    func testEarlyCardioAndJumpRopeCompletionShiftIntervalAndRejectFutureTimestamps() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let dec1 = try XCTUnwrap(MealLocalDay.date("2026-12-01", timeZone: shanghai))
        let dec2 = try XCTUnwrap(MealLocalDay.date("2026-12-02", timeZone: shanghai))

        let ellip = Exercise(name: "椭圆机", muscleGroup: "心肺", equipment: "椭圆机", volumeUnit: .second)
        context.insert(ellip)
        let dec1Pending = ScheduledWorkout(templateID: UUID(), templateName: "今日力量", plannedDate: dec1, isManuallyScheduled: true)
        dec1Pending.plannedLocalDay = "2026-12-01"
        dec1Pending.plannedTimeZoneIdentifier = shanghai.identifier
        let futureCardio = ScheduledWorkout(
            templateID: UUID(),
            templateName: "椭圆机 · 30分钟",
            plannedDate: dec2,
            isManuallyScheduled: true,
            planSnapshot: [
                ScheduledWorkoutExerciseSnapshot(
                    exerciseID: ellip.id, exerciseName: ellip.name, muscleGroup: "心肺",
                    equipment: "椭圆机", exerciseNotes: "", referenceURL: "", volumeUnit: .second,
                    order: 0, targetSets: 1, minReps: 1800, maxReps: 1800, targetWeight: 0, restSeconds: 0,
                    plannedSets: [WorkoutSetPlan(weight: 0, reps: 1800, actualDefaultPolicy: .blank)],
                    planPattern: .fixed, patternSource: .exerciseOverride
                )
            ]
        )
        futureCardio.plannedLocalDay = "2026-12-02"
        futureCardio.plannedTimeZoneIdentifier = shanghai.identifier
        context.insert(dec1Pending)
        context.insert(futureCardio)
        try context.save()

        // Default opt-out rejects future cardio.
        XCTAssertThrowsError(try CardioWorkoutService.record(
            schedule: futureCardio, seconds: 1800, level: 5, now: dec1, timeZone: shanghai, in: context
        ))
        // Commit failure rolls back completely.
        XCTAssertThrowsError(try CardioWorkoutService.record(
            schedule: futureCardio, seconds: 1800, level: 5,
            allowEarlyCompletionToToday: true, now: dec1, timeZone: shanghai, in: context,
            commit: { _ in throw ForcedCommitError.simulatedFailure }
        ))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 0)
        XCTAssertEqual(TrainingScheduleDate.localDay(futureCardio, timeZone: shanghai), "2026-12-02")
        XCTAssertEqual(TrainingScheduleDate.localDay(dec1Pending, timeZone: shanghai), "2026-12-01")

        // Opt-in commits atomically and shifts dec1Pending to Dec 2.
        let cardioSessionID = try CardioWorkoutService.record(
            schedule: futureCardio, seconds: 1800, level: 5,
            allowEarlyCompletionToToday: true, now: dec1, timeZone: shanghai, in: context
        )
        let cardioSession = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == cardioSessionID })
        XCTAssertEqual(TrainingScheduleDate.localDay(futureCardio, timeZone: shanghai), "2026-12-01")
        XCTAssertEqual(TrainingHistoryDate.localDay(cardioSession, schedule: futureCardio, timeZone: shanghai), "2026-12-01")
        XCTAssertEqual(futureCardio.status, .completed)
        XCTAssertEqual(TrainingScheduleDate.localDay(dec1Pending, timeZone: shanghai), "2026-12-02")

        // Jump rope early completion on Dec 3 -> Dec 1 shifts dec1Pending (now on Dec 2) to Dec 3;
        // future timestamps (> now) remain rejected even with allowEarlyCompletionToToday = true.
        let dec3 = try XCTUnwrap(MealLocalDay.date("2026-12-03", timeZone: shanghai))
        let futureRope = ScheduledWorkout(templateID: UUID(), templateName: "跳绳", plannedDate: dec3, isManuallyScheduled: true)
        futureRope.plannedLocalDay = "2026-12-03"
        futureRope.plannedTimeZoneIdentifier = shanghai.identifier
        futureRope.jumpRopePlan = JumpRopeMenuPlan(targetCount: 1000, activeSeconds: 600, elapsedSeconds: 720, notes: "")
        context.insert(futureRope)
        try context.save()

        XCTAssertThrowsError(try TrainingDateMenuService.recordJumpRope(
            schedule: futureRope, count: 1000, active: 600, elapsed: 720, at: dec3,
            allowEarlyCompletionToToday: true, now: dec1, timeZone: shanghai, in: context
        ))
        XCTAssertThrowsError(try TrainingDateMenuService.recordJumpRope(
            schedule: futureRope, count: 1000, active: 600, elapsed: 720, at: dec1,
            allowEarlyCompletionToToday: false, now: dec1, timeZone: shanghai, in: context
        ))
        XCTAssertThrowsError(try TrainingDateMenuService.recordJumpRope(
            schedule: futureRope, count: 1000, active: 600, elapsed: 720, at: dec1,
            allowEarlyCompletionToToday: true, now: dec1, timeZone: shanghai, in: context,
            commit: { _ in throw ForcedCommitError.simulatedFailure }
        ))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<JumpRopeEntry>()), 0)
        XCTAssertEqual(TrainingScheduleDate.localDay(futureRope, timeZone: shanghai), "2026-12-03")
        XCTAssertEqual(TrainingScheduleDate.localDay(dec1Pending, timeZone: shanghai), "2026-12-02")

        let ropeID = try TrainingDateMenuService.recordJumpRope(
            schedule: futureRope, count: 1000, active: 600, elapsed: 720, at: dec1,
            allowEarlyCompletionToToday: true, now: dec1, timeZone: shanghai, in: context
        )
        let entry = try XCTUnwrap(context.fetch(FetchDescriptor<JumpRopeEntry>()).first { $0.id == ropeID })
        XCTAssertEqual(entry.trainingLocalDay, "2026-12-01")
        XCTAssertEqual(futureRope.status, .completed)
        XCTAssertEqual(TrainingScheduleDate.localDay(futureRope, timeZone: shanghai), "2026-12-01")
        XCTAssertEqual(TrainingScheduleDate.localDay(dec1Pending, timeZone: shanghai), "2026-12-03")
        XCTAssertEqual(TrainingScheduleDate.localDay(futureCardio, timeZone: shanghai), "2026-12-01", "已完成记录不得被顺延")
    }

    func testReconcileConfirmedEarlyBackSession20261201IsIdempotentPreservesAuditAndDefersActive() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let dec1 = try XCTUnwrap(MealLocalDay.date("2026-12-01", timeZone: shanghai))
        let dec2 = try XCTUnwrap(MealLocalDay.date("2026-12-02", timeZone: shanghai))

        try TrainingPreferenceService.ensureStartupPreferences(
            in: context,
            includeAlternating: true,
            includeFullBody: true,
            includeStandardTail: true
        )
        try context.save()
        let prefCode = try XCTUnwrap(try TrainingPreferenceService.current(in: context, on: dec1)?.revisionCode)

        let bikeEx = Exercise(name: "单车有氧", muscleGroup: "心肺", equipment: "固定单车", volumeUnit: .second)
        let backEx = Exercise(name: "高位下拉", muscleGroup: "背部", equipment: "器械", volumeUnit: .kilogram)
        let ellipEx = Exercise(name: "椭圆机", muscleGroup: "心肺", equipment: "椭圆机", volumeUnit: .second)
        [bikeEx, backEx, ellipEx].forEach(context.insert)
        try context.save()

        let cyclingID = UUID(uuidString: "AE8A04C4-7897-5F86-B8DE-C33F27AA0B53")!
        let backScheduleID = UUID(uuidString: "6ACCA7D9-6D3A-52B8-A2F5-E098750269CA")!
        let backSessionID = UUID(uuidString: "521ADDE4-A333-4582-9600-F07F90D065D0")!

        let bike = try applyConfirmedDailyTestSchedule(id: cyclingID, localDay: "2026-12-01", title: "单车有氧 · 30分钟",
            exercise: bikeEx, reps: 1800, weight: 0, preferenceCode: prefCode, in: context)
        let back = try applyConfirmedDailyTestSchedule(id: backScheduleID, localDay: "2026-12-02", title: "背部专项＋二头＋核心 · 32组",
            exercise: backEx, reps: 10, weight: 40, preferenceCode: prefCode, in: context)
        let ellip = try applyConfirmedDailyTestSchedule(id: UUID(uuidString: "F5CCA9BC-3EC0-54DF-84D8-D56E4AA3F916")!,
            localDay: "2026-12-03", title: "椭圆机 · 30分钟", exercise: ellipEx, reps: 1800, weight: 0,
            preferenceCode: prefCode, in: context)

        back.status = .completed
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = shanghai
        let startedAt = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 8, minute: 54, second: 30)))
        let completedAt = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 10, minute: 11, second: 30)))
        let backSession = WorkoutSession(
            id: backSessionID,
            scheduledWorkoutID: backScheduleID,
            templateID: back.templateID,
            templateName: back.templateName,
            plannedDate: dec2,
            startedAt: startedAt,
            completedAt: completedAt,
            status: .completed
        )
        backSession.trainingLocalDay = "2026-12-02"
        backSession.trainingTimeZoneIdentifier = shanghai.identifier
        let activeSession = WorkoutSession(templateName: "进行中测试", plannedDate: dec1, startedAt: dec1, status: .inProgress)
        context.insert(backSession)
        context.insert(activeSession)
        try context.save()

        // Active workout defers migration completely.
        try ScheduleService.reconcileConfirmedEarlyBackSession20261201(in: context)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(TrainingScheduleDate.localDay(back, timeZone: shanghai), "2026-12-02")
        XCTAssertEqual(TrainingScheduleDate.localDay(bike, timeZone: shanghai), "2026-12-01")

        // Finish active workout, then run migration.
        activeSession.status = .completed
        try context.save()

        try ScheduleService.reconcileConfirmedEarlyBackSession20261201(in: context)
        XCTAssertTrue(context.hasChanges)
        try context.save()

        XCTAssertEqual(TrainingScheduleDate.localDay(back, timeZone: shanghai), "2026-12-01")
        XCTAssertEqual(backSession.trainingLocalDay, "2026-12-01")
        XCTAssertEqual(backSession.plannedDate, dec1)
        XCTAssertEqual(TrainingScheduleDate.localDay(bike, timeZone: shanghai), "2026-12-02")
        XCTAssertEqual(TrainingScheduleDate.localDay(ellip, timeZone: shanghai), "2026-12-03")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: back.id, in: context)?.schedule.localDay, "2026-12-01")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: bike.id, in: context)?.schedule.localDay, "2026-12-02")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: ellip.id, in: context)?.schedule.localDay, "2026-12-03")

        // Second run is a true zero-write no-op.
        try ScheduleService.reconcileConfirmedEarlyBackSession20261201(in: context)
        XCTAssertFalse(context.hasChanges, "幂等迁移二次运行不得写脏上下文")
    }

    func testReconcileConfirmedEarlyBackSession20261201OnIsolatedRealPhoneSnapshotCopy() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let sourceDir = root.appendingPathComponent("artifacts/simulator-real-data/20261201-114203/phone-source/phone-application-support")
        let sourceStore = sourceDir.appendingPathComponent("default.store")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: sourceStore.path), "本地无 2026-12-01 手机快照，跳过实库隔离回放")

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("xfit-early-shift-snapshot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        for name in ["default.store", "default.store-wal", "default.store-shm"] {
            let src = sourceDir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: src.path) {
                try FileManager.default.copyItem(at: src, to: tempDir.appendingPathComponent(name))
            }
        }

        let schema = Schema([
            Exercise.self, WorkoutTemplate.self, TemplateExercise.self, ScheduledWorkout.self,
            WorkoutSession.self, SessionExercise.self, SetLog.self, TrainingCoachRecord.self,
            NutritionTarget.self, MealEntry.self, DailyBodyCheckIn.self, BodyMeasurement.self,
            HydrationEntry.self, JumpRopeEntry.self, SedentarySession.self,
            TrainingPreferenceRevision.self, TrainingProgramRevision.self, FatLossProgram.self,
            ProgramTargetRevision.self, RecipeVersion.self, PlannedMeal.self,
            ProgramDailyLog.self, ProgramHealthRecord.self, ProgramWeeklyReview.self, ProgramWorkoutLink.self
        ])
        let config = ModelConfiguration(schema: schema, url: tempDir.appendingPathComponent("default.store"), cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))

        let beforeSchedules = try context.fetchCount(FetchDescriptor<ScheduledWorkout>())
        let beforeSessions = try context.fetchCount(FetchDescriptor<WorkoutSession>())
        let beforeSets = try context.fetchCount(FetchDescriptor<SetLog>())
        let beforeMeals = try context.fetchCount(FetchDescriptor<MealEntry>())

        let outcome = try SeedDataService.prepareIfNeededWithOutcome(in: context, allowInitialSeed: false)
        XCTAssertEqual(outcome, .completed)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), beforeSchedules)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), beforeSessions)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SetLog>()), beforeSets)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealEntry>()), beforeMeals)

        let backScheduleID = UUID(uuidString: "6ACCA7D9-6D3A-52B8-A2F5-E098750269CA")!
        let backSessionID = UUID(uuidString: "521ADDE4-A333-4582-9600-F07F90D065D0")!
        let bikeScheduleID = UUID(uuidString: "AE8A04C4-7897-5F86-B8DE-C33F27AA0B53")!
        let ellipScheduleID = UUID(uuidString: "F5CCA9BC-3EC0-54DF-84D8-D56E4AA3F916")!
        let upperScheduleID = UUID(uuidString: "F5CCA7E6-E946-52C6-959F-41004A78E0E5")!

        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let backSchedule = try XCTUnwrap(schedules.first { $0.id == backScheduleID })
        let backSession = try XCTUnwrap(sessions.first { $0.id == backSessionID })
        let bikeSchedule = try XCTUnwrap(schedules.first { $0.id == bikeScheduleID })
        let ellipSchedule = try XCTUnwrap(schedules.first { $0.id == ellipScheduleID })
        let upperSchedule = try XCTUnwrap(schedules.first { $0.id == upperScheduleID })

        XCTAssertEqual(TrainingScheduleDate.localDay(backSchedule, timeZone: shanghai), "2026-12-01")
        XCTAssertEqual(TrainingHistoryDate.localDay(backSession, schedule: backSchedule, timeZone: shanghai), "2026-12-01")
        XCTAssertEqual(TrainingScheduleDate.localDay(bikeSchedule, timeZone: shanghai), "2026-12-02")
        XCTAssertEqual(TrainingScheduleDate.localDay(ellipSchedule, timeZone: shanghai), "2026-12-03")
        XCTAssertEqual(TrainingScheduleDate.localDay(upperSchedule, timeZone: shanghai), "2026-12-04")

        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: backScheduleID, in: context)?.schedule.localDay, "2026-12-01")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: bikeScheduleID, in: context)?.schedule.localDay, "2026-12-02")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: ellipScheduleID, in: context)?.schedule.localDay, "2026-12-03")
        XCTAssertEqual(try ConfirmedDailyTrainingPlanService.readback(id: upperScheduleID, in: context)?.schedule.localDay, "2026-12-04")

        // Second run is strictly zero-write idempotent.
        try ScheduleService.reconcileConfirmedEarlyBackSession20261201(in: context)
        XCTAssertFalse(context.hasChanges)
    }

    func testEarlyShiftEdgeCasesCrossYearDiscardedDraftInProgressDirectFutureRopeAndCompletedBike() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let dec31 = try XCTUnwrap(MealLocalDay.date("2026-12-31", timeZone: shanghai))
        let jan1 = try XCTUnwrap(MealLocalDay.date("2027-01-01", timeZone: shanghai))
        let jan2 = try XCTUnwrap(MealLocalDay.date("2027-01-02", timeZone: shanghai))

        let ex = Exercise(name: "划船", muscleGroup: "背部", equipment: "器械", volumeUnit: .kilogram)
        context.insert(ex)
        let template = WorkoutTemplate(name: "跨年力量", weekday: 7, isActive: false, isOneOff: true)
        context.insert(template)
        context.insert(TemplateExercise(templateID: template.id, exerciseID: ex.id, order: 0,
            targetSets: 1, minReps: 10, maxReps: 10, targetWeight: 30, restSeconds: 90,
            plannedSets: [WorkoutSetPlan(weight: 30, reps: 10)]))

        // Dec 31: planned with a discarded draft -> MUST shift to Jan 1.
        let dec31WithDiscarded = ScheduledWorkout(templateID: UUID(), templateName: "跨年前待练", plannedDate: dec31, isManuallyScheduled: true)
        dec31WithDiscarded.plannedLocalDay = "2026-12-31"
        dec31WithDiscarded.plannedTimeZoneIdentifier = shanghai.identifier
        let discarded = WorkoutSession(scheduledWorkoutID: dec31WithDiscarded.id, templateName: "已放弃草稿",
            plannedDate: dec31, startedAt: dec31, status: .discarded)

        // Jan 1: in-progress schedule -> MUST NOT shift.
        let jan1InProgress = ScheduledWorkout(templateID: UUID(), templateName: "进行中不顺延", plannedDate: jan1, isManuallyScheduled: true)
        jan1InProgress.plannedLocalDay = "2027-01-01"
        jan1InProgress.plannedTimeZoneIdentifier = shanghai.identifier
        jan1InProgress.status = .inProgress

        // Jan 2: target strength executed early on Dec 31.
        let jan2Target = ScheduledWorkout(templateID: template.id, templateName: template.name, plannedDate: jan2, isManuallyScheduled: true)
        jan2Target.plannedLocalDay = "2027-01-02"
        jan2Target.plannedTimeZoneIdentifier = shanghai.identifier

        // Future jump rope on Jan 2: direct WellnessToolService call with matching future date MUST throw.
        let jan2Rope = ScheduledWorkout(templateID: UUID(), templateName: "跳绳", plannedDate: jan2, isManuallyScheduled: true)
        jan2Rope.plannedLocalDay = "2027-01-02"
        jan2Rope.plannedTimeZoneIdentifier = shanghai.identifier
        jan2Rope.jumpRopePlan = JumpRopeMenuPlan(targetCount: 500, activeSeconds: 300, elapsedSeconds: 360, notes: "")

        [dec31WithDiscarded, jan1InProgress, jan2Target, jan2Rope].forEach(context.insert)
        context.insert(discarded)
        try context.save()

        XCTAssertThrowsError(try WellnessToolService.recordJumpRope(
            count: 500, activeDurationSeconds: 300, elapsedDurationSeconds: 360,
            at: jan2, scheduledWorkoutID: jan2Rope.id,
            allowEarlyCompletionToToday: false, now: dec31, timeZone: shanghai, in: context
        ))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<JumpRopeEntry>()), 0)

        let sessionID = try WorkoutService.start(schedule: jan2Target, in: context)
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == sessionID })
        _ = try WorkoutService.finish(
            session: session,
            schedules: [dec31WithDiscarded, jan1InProgress, jan2Target, jan2Rope],
            at: dec31,
            timeZone: shanghai,
            in: context
        )
        XCTAssertEqual(TrainingScheduleDate.localDay(jan2Target, timeZone: shanghai), "2026-12-31")
        XCTAssertEqual(TrainingScheduleDate.localDay(dec31WithDiscarded, timeZone: shanghai), "2027-01-01", "仅含已放弃草稿的待练计划应跨年顺延")
        XCTAssertEqual(TrainingScheduleDate.localDay(jan1InProgress, timeZone: shanghai), "2027-01-01", "进行中计划不得被顺延")
        XCTAssertEqual(TrainingScheduleDate.localDay(jan2Rope, timeZone: shanghai), "2027-01-02", "目标原日期同日其他计划保持原日期")

        // Reconcile migration when AE8A04C4 (cycling) was already completed on 2026-12-01:
        // back workout still moves to 2026-12-01 while completed cycling stays on 2026-12-01 untouched.
        let dec1 = try XCTUnwrap(MealLocalDay.date("2026-12-01", timeZone: shanghai))
        let dec2 = try XCTUnwrap(MealLocalDay.date("2026-12-02", timeZone: shanghai))
        let bikeAlreadyDone = ScheduledWorkout(
            id: UUID(uuidString: "AE8A04C4-7897-5F86-B8DE-C33F27AA0B53")!,
            templateID: UUID(), templateName: "单车有氧 · 30分钟", plannedDate: dec1, isManuallyScheduled: true
        )
        bikeAlreadyDone.plannedLocalDay = "2026-12-01"
        bikeAlreadyDone.plannedTimeZoneIdentifier = shanghai.identifier
        bikeAlreadyDone.status = .completed

        let backSchedule = ScheduledWorkout(
            id: UUID(uuidString: "6ACCA7D9-6D3A-52B8-A2F5-E098750269CA")!,
            templateID: UUID(), templateName: "背部专项＋二头＋核心 · 32组", plannedDate: dec2, isManuallyScheduled: true
        )
        backSchedule.plannedLocalDay = "2026-12-02"
        backSchedule.plannedTimeZoneIdentifier = shanghai.identifier
        backSchedule.status = .completed

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = shanghai
        let started = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 8, minute: 54)))
        let backSession = WorkoutSession(
            id: UUID(uuidString: "521ADDE4-A333-4582-9600-F07F90D065D0")!,
            scheduledWorkoutID: backSchedule.id, templateID: backSchedule.templateID,
            templateName: backSchedule.templateName, plannedDate: dec2, startedAt: started,
            completedAt: started.addingTimeInterval(3600), status: .completed
        )
        backSession.trainingLocalDay = "2026-12-02"
        backSession.trainingTimeZoneIdentifier = shanghai.identifier
        context.insert(bikeAlreadyDone)
        context.insert(backSchedule)
        context.insert(backSession)
        try context.save()

        try ScheduleService.reconcileConfirmedEarlyBackSession20261201(in: context)
        try context.save()
        XCTAssertEqual(TrainingScheduleDate.localDay(backSchedule, timeZone: shanghai), "2026-12-01")
        XCTAssertEqual(backSession.trainingLocalDay, "2026-12-01")
        XCTAssertEqual(TrainingScheduleDate.localDay(bikeAlreadyDone, timeZone: shanghai), "2026-12-01", "已完成的单车不应被迁移顺延")
    }
}

final class ProfileArchivePresentationTests: XCTestCase {
    @MainActor
    func testEmptyArchiveShowsHonestPlaceholdersAndZeroHeatmap() throws {
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = shanghai
        let asOf = try XCTUnwrap(TrainingLocalDate.date("2026-12-07", timeZone: shanghai))

        let model = ProfileArchivePresentation.make(
            sessions: [],
            sets: [],
            schedules: [],
            rope: [],
            measurements: [],
            exercises: [],
            templates: [],
            preference: nil,
            appVersion: "0.5.0",
            asOf: asOf,
            calendar: cal
        )

        XCTAssertEqual(model.splitTitle, "尚待确认")
        XCTAssertNil(model.frequencyBadge)
        XCTAssertEqual(model.sinceLabel, "尚未开练")
        XCTAssertEqual(model.completedSessionCount, 0)
        XCTAssertEqual(model.completedWorkingSetCount, 0)
        XCTAssertEqual(model.activeWeekCount, 0)
        XCTAssertEqual(model.heatmapWeeks.count, 16)
        XCTAssertTrue(model.heatmapWeeks.allSatisfy { $0.count == 7 && $0.allSatisfy { $0 == 0 } })
        XCTAssertEqual(model.heatmapSessionCount, 0)
        XCTAssertEqual(model.heatmapDoubleDayCount, 0)
        XCTAssertEqual(model.latestCompletedValue, "暂无")
        XCTAssertEqual(model.historySubtitle, "尚无训练记录")
        XCTAssertFalse(model.hasCompletedHistory)
        XCTAssertEqual(model.latestWeightValue, "暂无")
        XCTAssertEqual(model.bodySubtitle, "尚无测量记录")
        XCTAssertEqual(model.nextScheduleSubtitle, "暂无待练安排")
        XCTAssertEqual(model.upcomingScheduleTrailing, "查看")
        XCTAssertEqual(model.catalogTrailing, "0 动作")
        XCTAssertEqual(model.preferenceTrailing, "查看")
    }

    @MainActor
    func testArchiveCountsDeduplicatesFiltersAndDetectsDoubleSessionDay() throws {
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = shanghai
        let asOf = try XCTUnwrap(TrainingLocalDate.date("2026-12-06", timeZone: shanghai))

        func session(day: String, status: WorkoutSessionStatus = .completed, id: UUID = UUID()) throws -> WorkoutSession {
            let d = try XCTUnwrap(TrainingLocalDate.date(day, timeZone: shanghai))
            let s = WorkoutSession(id: id, templateName: "测试课", plannedDate: d, startedAt: d, completedAt: d, status: status)
            s.trainingLocalDay = day
            s.trainingTimeZoneIdentifier = shanghai.identifier
            return s
        }

        let oldJuly = try session(day: "2026-07-01")
        let nov16A = try session(day: "2026-11-16")
        let nov16B = try session(day: "2026-11-16")
        let dec04ID = UUID()
        let dec04 = try session(day: "2026-12-04", id: dec04ID)
        let dec04Dup = try session(day: "2026-12-04", id: dec04ID)
        let discarded = try session(day: "2026-12-05", status: .discarded)
        let future = try session(day: "2026-12-08", status: .completed)

        let exID = UUID()
        let seID = UUID()
        let validSet = SetLog(sessionID: dec04.id, sessionExerciseID: seID, exerciseID: exID, setNumber: 1, targetWeight: 60, targetReps: 10, actualWeight: 60, actualReps: 10, isWarmup: false, isCompleted: true)
        let warmupSet = SetLog(sessionID: dec04.id, sessionExerciseID: seID, exerciseID: exID, setNumber: 0, targetWeight: 20, targetReps: 12, actualWeight: 20, actualReps: 12, isWarmup: true, isCompleted: true)
        let incompleteSet = SetLog(sessionID: dec04.id, sessionExerciseID: seID, exerciseID: exID, setNumber: 2, targetWeight: 60, targetReps: 10, actualWeight: 60, actualReps: 10, isWarmup: false, isCompleted: false)
        let discardedSet = SetLog(sessionID: discarded.id, sessionExerciseID: seID, exerciseID: exID, setNumber: 1, targetWeight: 60, targetReps: 10, actualWeight: 60, actualReps: 10, isWarmup: false, isCompleted: true)

        let pastPlan = ScheduledWorkout(templateID: UUID(), templateName: "过期未练", plannedDate: try XCTUnwrap(TrainingLocalDate.date("2026-11-20", timeZone: shanghai)), status: .planned)
        pastPlan.plannedLocalDay = "2026-11-20"
        let nextPlan = ScheduledWorkout(templateID: UUID(), templateName: "下肢前链＋小腿＋核心 · 32组", plannedDate: try XCTUnwrap(TrainingLocalDate.date("2026-12-07", timeZone: shanghai)), status: .planned)
        nextPlan.plannedLocalDay = "2026-12-07"
        let laterPlan = ScheduledWorkout(templateID: UUID(), templateName: "室内单车骑行 · 30分钟", plannedDate: try XCTUnwrap(TrainingLocalDate.date("2026-12-08", timeZone: shanghai)), status: .planned)
        laterPlan.plannedLocalDay = "2026-12-08"

        let activeEx = Exercise(name: "深蹲", muscleGroup: "腿部", equipment: "杠铃", isArchived: false)
        let archivedEx = Exercise(name: "旧动作", muscleGroup: "腿部", equipment: "杠铃", isArchived: true)
        let tpl = WorkoutTemplate(name: "下肢 A", weekday: 1)

        let olderWeight = BodyMeasurement(date: try XCTUnwrap(TrainingLocalDate.date("2026-09-23", timeZone: shanghai)), weightKg: 87.4)
        let newerWaistOnly = BodyMeasurement(date: try XCTUnwrap(TrainingLocalDate.date("2026-10-01", timeZone: shanghai)), weightKg: nil, waistCm: 84.0)

        let model = ProfileArchivePresentation.make(
            sessions: [oldJuly, nov16A, nov16B, dec04, dec04Dup, discarded, future],
            sets: [validSet, validSet, warmupSet, incompleteSet, discardedSet],
            schedules: [pastPlan, laterPlan, nextPlan],
            rope: [],
            measurements: [olderWeight, newerWaistOnly],
            exercises: [activeEx, archivedEx],
            templates: [tpl],
            preference: nil,
            appVersion: "0.5.0",
            asOf: asOf,
            calendar: cal
        )

        XCTAssertEqual(model.sinceLabel, "2026年7月至今")
        XCTAssertEqual(model.completedSessionCount, 4)
        XCTAssertEqual(model.completedWorkingSetCount, 1)
        XCTAssertEqual(model.activeWeekCount, 3)
        XCTAssertEqual(model.heatmapSessionCount, 3, "7 月记录在 16 周窗口之外，不应计入热力图总数")
        XCTAssertEqual(model.heatmapDoubleDayCount, 1, "2026-11-16 两场训练应记为 1 个双场日")
        XCTAssertEqual(model.latestCompletedValue, "12/4")
        XCTAssertEqual(model.latestWeightValue, "87.4")
        XCTAssertEqual(model.bodySubtitle, "2026/9/23 · 2 条")
        XCTAssertEqual(model.upcomingScheduleTrailing, "2 场待练")
        XCTAssertEqual(model.nextScheduleSubtitle, "下次 12/7 · 下肢前链＋小腿＋核心")
        XCTAssertEqual(model.catalogTrailing, "1 动作")
        XCTAssertEqual(model.catalogSubtitle, "1 个模板 · 个人动作库")
    }

    func testPreferenceTopicCountsSortDescendingAndOmitEmptyTopics() {
        let rules = [
            "常规动作四个有效工作组",
            "主要复合动作每组增加重量 5 kg",
            "小肌群重量递增 2.5 kg",
            "肩部不适时暂停推举并观察恢复",
            "未知自定义约束原文",
            "未知自定义约束原文"
        ]
        let counts = TrainingPreferenceTopic.orderedTopicCounts(for: rules)
        XCTAssertEqual(counts.map(\.topic), [.strength, .other, .recovery])
        XCTAssertEqual(counts.map(\.count), [3, 2, 1])
    }
}
