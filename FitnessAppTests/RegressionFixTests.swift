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
            (ExerciseCatalogService.indoorBikeExerciseID.uuidString, "单车有氧", "固定单车", "ExerciseArtwork-stationary-bicycle"),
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
        XCTAssertEqual(activeBike.name, "单车有氧")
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
}
