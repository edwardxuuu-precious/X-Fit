import Foundation
import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class ConfirmedProgramPlanRecoveryTests: XCTestCase {
    private let oldIDs = Set([UUID(uuidString: "532BAAB7-E180-4587-A3F8-CAB4FB29674A")!, UUID(uuidString: "654B5A2E-0564-4624-A0D5-A1EA375751EC")!])
    private let templateIDs = Set([UUID(uuidString: "60704D46-F832-4B74-99D0-DBE030B68019")!, UUID(uuidString: "7E6068E1-350A-4364-91EE-5FC791870410")!])
    private var parent: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    private var fixture: URL { parent.appendingPathComponent("recovery-fixture/source") }
    private var output: URL { parent.appendingPathComponent("results/data-audit") }
    private func schema() -> Schema {
        Schema([Exercise.self, WorkoutTemplate.self, TemplateExercise.self, ScheduledWorkout.self,
            WorkoutSession.self, SessionExercise.self, SetLog.self, TrainingCoachRecord.self,
            NutritionTarget.self, MealEntry.self, DailyBodyCheckIn.self, BodyMeasurement.self,
            HydrationEntry.self, JumpRopeEntry.self, SedentarySession.self, TrainingPreferenceRevision.self,
            TrainingProgramRevision.self, FatLossProgram.self, ProgramTargetRevision.self, RecipeVersion.self,
            PlannedMeal.self, ProgramDailyLog.self, ProgramHealthRecord.self, ProgramWeeklyReview.self,
            ProgramWorkoutLink.self])
    }
    private func container(_ url: URL? = nil) throws -> ModelContainer {
        let schema = schema()
        let config = url.map { ModelConfiguration(schema: schema, url: $0, cloudKitDatabase: .none) }
            ?? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let store = try ModelContainer(for: schema, configurations: [config])
        store.mainContext.autosaveEnabled = false
        return store
    }
    private func copyStore(from source: URL, to target: URL) throws {
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        for suffix in ["", "-wal", "-shm"] {
            let destination = URL(fileURLWithPath: target.path + suffix)
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            let original = URL(fileURLWithPath: source.path + suffix)
            if FileManager.default.fileExists(atPath: original.path) { try FileManager.default.copyItem(at: original, to: destination) }
        }
    }
    private func fixtureCopy(_ name: String = UUID().uuidString) throws -> ModelContainer {
        let original = fixture.appendingPathComponent("default.store")
        guard FileManager.default.fileExists(atPath: original.path) else { throw XCTSkip("Local current-store fixture unavailable") }
        let destination = output.appendingPathComponent("guards/\(name).store")
        try copyStore(from: original, to: destination)
        return try container(destination)
    }
    private func backup(_ context: ModelContext, photos: MealPhotoService? = nil) throws -> Data {
        try Data(contentsOf: DataExportService.createBackup(in: context,
            photoService: photos ?? MealPhotoService(rootURL: fixture.appendingPathComponent("MealPhotos"))))
    }
    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
    private func stable(_ data: Data) throws -> NSDictionary {
        func sorted(_ value: Any) -> Any {
            if let dictionary = value as? [String: Any] { return dictionary.mapValues(sorted) }
            if let array = value as? [[String: Any]], array.allSatisfy({ $0["id"] is String }) {
                return array.sorted { ($0["id"] as! String) < ($1["id"] as! String) }.map { $0.mapValues(sorted) }
            }
            return value
        }
        var json = try object(data); json.removeValue(forKey: "exportedAt")
        return sorted(json) as! NSDictionary
    }
    private func countRows(_ context: ModelContext) throws -> [String: Int] {
        var result: [String: Int] = [:]
        func count<T: PersistentModel>(_ type: T.Type) throws { result[String(describing: type)] = try context.fetchCount(FetchDescriptor<T>()) }
        try count(Exercise.self); try count(WorkoutTemplate.self); try count(TemplateExercise.self)
        try count(ScheduledWorkout.self); try count(WorkoutSession.self); try count(SessionExercise.self); try count(SetLog.self)
        try count(TrainingCoachRecord.self); try count(NutritionTarget.self); try count(MealEntry.self)
        try count(DailyBodyCheckIn.self); try count(BodyMeasurement.self); try count(HydrationEntry.self)
        try count(JumpRopeEntry.self); try count(SedentarySession.self); try count(TrainingPreferenceRevision.self)
        try count(TrainingProgramRevision.self); try count(FatLossProgram.self); try count(ProgramTargetRevision.self)
        try count(RecipeVersion.self); try count(PlannedMeal.self); try count(ProgramDailyLog.self)
        try count(ProgramHealthRecord.self); try count(ProgramWeeklyReview.self); try count(ProgramWorkoutLink.self)
        return result
    }

    func testRepairAddsExactly21MetadataRowsAndIsIdempotent() throws {
        let store = try fixtureCopy(), context = store.mainContext
        let before = try countRows(context)
        let links = try XCTUnwrap(object(backup(context))["fatLoss"] as? [String: Any])["workoutLinks"] as! [[String: Any]]
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .restored(21))
        var expected = before
        expected["ScheduledWorkout", default: 0] += 2
        expected["WorkoutTemplate", default: 0] += 2
        expected["TemplateExercise", default: 0] += 17
        XCTAssertEqual(try countRows(context), expected)
        for row in try context.fetch(FetchDescriptor<ScheduledWorkout>()) where oldIDs.contains(row.id) {
            XCTAssertEqual(row.status, .skipped); XCTAssertEqual(row.skipReason, "已被当天菜单替代")
            XCTAssertNil(row.reminderDate); XCTAssertNil(row.planSnapshotJSON); XCTAssertNil(row.plannedLocalDay)
            XCTAssertNil(row.plannedTimeZoneIdentifier); XCTAssertNil(row.confirmedDailyImportJSON); XCTAssertNil(row.jumpRopePlanJSON)
        }
        let after = try backup(context)
        let restoredLinks = try XCTUnwrap(object(after)["fatLoss"] as? [String: Any])["workoutLinks"] as! [[String: Any]]
        XCTAssertEqual(NSArray(array: links), NSArray(array: restoredLinks))
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .unchanged)
        XCTAssertEqual(try stable(backup(context)), try stable(after))
        let restoredItem = try XCTUnwrap(context.fetch(FetchDescriptor<TemplateExercise>()).first { templateIDs.contains($0.templateID) })
        context.delete(restoredItem); try context.save()
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .restored(1))
        XCTAssertEqual(try stable(backup(context)), try stable(after))
    }

    func testDeletingRecoveredManualScheduleDoesNotRecreateItOnStartup() throws {
        for deletedID in oldIDs {
            let store = try fixtureCopy(), context = store.mainContext
            try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
            let schedule = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { $0.id == deletedID })
            let templateID = schedule.templateID
            try ScheduleService.deleteManual(schedule, in: context)
            let before = try stable(backup(context))
            XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .unchanged)
            try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
            XCTAssertEqual(try stable(backup(context)), before)
            XCTAssertFalse(try context.fetch(FetchDescriptor<ScheduledWorkout>()).contains { $0.id == deletedID })
            XCTAssertFalse(try context.fetch(FetchDescriptor<ProgramWorkoutLink>()).contains { $0.scheduledWorkoutID == deletedID })
            XCTAssertFalse(try context.fetch(FetchDescriptor<WorkoutTemplate>()).contains { $0.id == templateID })
            XCTAssertFalse(try context.fetch(FetchDescriptor<TemplateExercise>()).contains { $0.templateID == templateID })
        }
    }

    func testCompletedRecoveryDoesNotPinLaterUserEdits() throws {
        let store = try fixtureCopy(), context = store.mainContext
        try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
        let schedule = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { oldIDs.contains($0.id) })
        schedule.skipReason = "用户更新的跳过原因"
        let actual = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first {
            $0.id == UUID(uuidString: "CB11F239-B7F4-46FB-80C7-F842CE99CD4A")!
        })
        actual.plannedDate += 3600
        try context.save()
        let before = try stable(backup(context))
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .unchanged)
        try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
        XCTAssertEqual(try stable(backup(context)), before)
        XCTAssertFalse(context.hasChanges)
    }

    func testOnlySurvivingKnownOrphanGroupIsRecovered() throws {
        for absentID in oldIDs {
            let store = try fixtureCopy(), context = store.mainContext
            let links = try context.fetch(FetchDescriptor<ProgramWorkoutLink>())
            context.delete(try XCTUnwrap(links.first { $0.scheduledWorkoutID == absentID }))
            try context.save()
            let before = try countRows(context)
            let expectedItems = absentID == UUID(uuidString: "532BAAB7-E180-4587-A3F8-CAB4FB29674A")! ? 9 : 8
            XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .restored(expectedItems + 2))
            var expected = before
            expected["ScheduledWorkout", default: 0] += 1
            expected["WorkoutTemplate", default: 0] += 1
            expected["TemplateExercise", default: 0] += expectedItems
            XCTAssertEqual(try countRows(context), expected)
            XCTAssertFalse(try context.fetch(FetchDescriptor<ScheduledWorkout>()).contains { $0.id == absentID })
            XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .unchanged)
        }
    }

    func testUnknownOrphanStillRejectsFullBackupImportAfterRecovery() throws {
        let source = try fixtureCopy(), context = source.mainContext
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .restored(21))
        let link = try XCTUnwrap(context.fetch(FetchDescriptor<ProgramWorkoutLink>()).first)
        context.insert(ProgramWorkoutLink(programID: link.programID, scheduledWorkoutID: UUID(),
            templateCode: "unknown orphan", originalDate: link.originalDate))
        try context.save()
        let target = try container()
        XCTAssertThrowsError(try DataExportService.importBackup(backup(context), into: target.mainContext))
        XCTAssertTrue(try countRows(target.mainContext).values.allSatisfy { $0 == 0 })
        XCTAssertFalse(target.mainContext.hasChanges)
    }

    func testAllBackupVersionsSynchronizeSavedRemindersWithoutChangingImportedV21Data() async throws {
        let source = try container(), context = source.mainContext
        let date = Date.now.addingTimeInterval(86400)
        let template = WorkoutTemplate(name: "reminder import", weekday: 1, isActive: false)
        let schedule = ScheduledWorkout(templateID: template.id, templateName: template.name, plannedDate: date, isManuallyScheduled: true)
        schedule.reminderDate = date.addingTimeInterval(123.125)
        context.insert(template); context.insert(schedule); try context.save()
        let json = try object(backup(context))
        for version in [19, 20, 21] {
            let wire = version == 21 ? json : BackupTestWire.legacy(json, version: version)
            let data = try JSONSerialization.data(withJSONObject: wire)
            let target = try container(), targetContext = target.mainContext
            let synced = expectation(description: "v\(version) reminder synchronization")
            var receivedIDs: [UUID] = []
            _ = try DataExportService.importBackup(data, into: targetContext, syncWorkoutReminders: { schedules in
                receivedIDs = schedules.map(\.id)
                XCTAssertTrue(schedules.contains { $0.id == schedule.id && $0.reminderDate != nil })
                await NotificationService.syncWorkoutReminders(schedules)
                synced.fulfill()
            })
            let saved = try stable(backup(targetContext))
            await fulfillment(of: [synced], timeout: 10)
            XCTAssertTrue(receivedIDs.contains(schedule.id))
            XCTAssertEqual(try stable(backup(targetContext)), saved)
            XCTAssertFalse(targetContext.hasChanges)
            if version == 21 { XCTAssertEqual(saved, try stable(data)) }
        }
    }

    func testRecoveryRejectsEveryConflictingDependencyWithoutAnyInsert() throws {
        for scenario in 0..<10 {
            let store = try fixtureCopy(), context = store.mainContext
            let links = try context.fetch(FetchDescriptor<ProgramWorkoutLink>())
            let link = try XCTUnwrap(links.first { oldIDs.contains($0.scheduledWorkoutID) })
            switch scenario {
            case 0: link.templateCode += " changed"
            case 1: link.createdAt += 0.25
            case 2: link.scheduledWorkoutID = UUID()
            case 3: link.trainingProgramRevisionID = UUID()
            case 4:
                context.insert(ProgramWorkoutLink(programID: link.programID, scheduledWorkoutID: UUID(), templateCode: "unknown", originalDate: link.originalDate))
            case 5:
                let id = UUID(uuidString: "02778BDE-2607-422E-90C0-74E5B01B40A6")!
                context.delete(try XCTUnwrap(context.fetch(FetchDescriptor<Exercise>()).first { $0.id == id }))
            case 6:
                context.insert(WorkoutSession(scheduledWorkoutID: link.scheduledWorkoutID, templateName: "unexpected actual", plannedDate: link.originalDate))
            case 7:
                let rope = JumpRopeEntry(count: 100, durationSeconds: 60, date: link.originalDate)
                rope.scheduledWorkoutID = link.scheduledWorkoutID; context.insert(rope)
            case 8:
                context.insert(TemplateExercise(templateID: templateIDs.first!, exerciseID: UUID(), order: 99, targetSets: 1, minReps: 1, maxReps: 1, targetWeight: 0, restSeconds: 60))
            default:
                let actual = try XCTUnwrap(context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == UUID(uuidString: "CB11F239-B7F4-46FB-80C7-F842CE99CD4A")! })
                actual.scheduledWorkoutID = UUID()
            }
            try context.save()
            let before = try backup(context), counts = try countRows(context)
            XCTAssertThrowsError(try ConfirmedProgramPlanRecovery.apply(in: context), "scenario \(scenario)")
            XCTAssertEqual(try countRows(context), counts)
            XCTAssertEqual(try stable(backup(context)), try stable(before))
            XCTAssertFalse(context.hasChanges)
        }
    }

    func testPartialRecoveryCollisionRejectsWholeBatchAndPendingChangesRemainCallerOwned() throws {
        let store = try fixtureCopy(), context = store.mainContext
        let originalCount = try context.fetchCount(FetchDescriptor<ScheduledWorkout>())
        let pending = Exercise(name: "caller pending", muscleGroup: "其他", equipment: "其他")
        context.insert(pending)
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .deferredPendingChanges)
        try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
        XCTAssertTrue(context.hasChanges)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), originalCount)
        context.rollback()
        let active = WorkoutSession(templateName: "active unrelated workout", plannedDate: .now)
        context.insert(active); try context.save()
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .deferredActiveWorkout)
        try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScheduledWorkout>()), originalCount)
        XCTAssertFalse(context.hasChanges)
        active.status = .completed; try context.save()
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .restored(21))
        let restored = try XCTUnwrap(context.fetch(FetchDescriptor<ScheduledWorkout>()).first { oldIDs.contains($0.id) })
        restored.createdAt += 0.0001
        let removed = try XCTUnwrap(context.fetch(FetchDescriptor<TemplateExercise>()).first { templateIDs.contains($0.templateID) && $0.templateID != restored.templateID })
        context.delete(removed); try context.save()
        let before = try backup(context)
        XCTAssertThrowsError(try ConfirmedProgramPlanRecovery.apply(in: context))
        XCTAssertEqual(try stable(backup(context)), try stable(before))
        restored.status = .inProgress; try context.save()
        XCTAssertThrowsError(try ConfirmedProgramPlanRecovery.apply(in: context))
    }

    func testNewUsersUnknownLinksAndUnregisteredSchemasReceiveNoHistory() throws {
        let empty = try container(), context = empty.mainContext
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .unchanged)
        context.insert(ProgramWorkoutLink(programID: UUID(), scheduledWorkoutID: UUID(), templateCode: "unrelated", originalDate: .now))
        try context.save()
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: context), .unchanged)
        XCTAssertTrue(try context.fetch(FetchDescriptor<ScheduledWorkout>()).isEmpty)
        let minimalSchema = Schema([Exercise.self])
        let minimal = try ModelContainer(for: minimalSchema, configurations: [ModelConfiguration(schema: minimalSchema, isStoredInMemoryOnly: true)])
        XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: minimal.mainContext), .unchanged)
    }

    func testCurrentStoreFullBackupRestoresIntoEmptyStoreAndReopens() throws {
        let original = fixture.appendingPathComponent("default.store")
        guard FileManager.default.fileExists(atPath: original.path) else { throw XCTSkip("Local current-store fixture unavailable") }
        let repair = output.appendingPathComponent("repair-only.store")
        let ready = output.appendingPathComponent("ready-source.store")
        let restored = output.appendingPathComponent("restored.store")
        let photoRoot = output.appendingPathComponent("restored-photos")
        try copyStore(from: original, to: repair)
        try autoreleasepool {
            let store = try container(repair)
            XCTAssertEqual(try ConfirmedProgramPlanRecovery.apply(in: store.mainContext), .restored(21))
        }
        try copyStore(from: repair, to: ready)
        var data = Data(), expected: [String: Int] = [:]
        try autoreleasepool {
            let store = try container(ready), context = store.mainContext
            try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
            let first = try backup(context)
            try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
            XCTAssertEqual(try stable(backup(context)), try stable(first))
            data = try backup(context); expected = try countRows(context)
            XCTAssertEqual(expected["Exercise"], 202); XCTAssertEqual(expected["WorkoutSession"], 71)
            XCTAssertEqual(expected["SessionExercise"], 442); XCTAssertEqual(expected["SetLog"], 1754)
            XCTAssertEqual(expected.count, 25)
            for row in try context.fetch(FetchDescriptor<ScheduledWorkout>()) where oldIDs.contains(row.id) {
                XCTAssertEqual(row.status, .skipped); XCTAssertNil(row.reminderDate)
            }
            try data.write(to: output.appendingPathComponent("full-v21-backup.json"))
        }
        for suffix in ["", "-wal", "-shm"] {
            let file = URL(fileURLWithPath: restored.path + suffix)
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        }
        if FileManager.default.fileExists(atPath: photoRoot.path) { try FileManager.default.removeItem(at: photoRoot) }
        try autoreleasepool {
            let target = try container(restored)
            let summary = try DataExportService.importBackup(data, into: target.mainContext, photoService: MealPhotoService(rootURL: photoRoot))
            XCTAssertGreaterThan(summary.imported, 0); XCTAssertNil(summary.warning)
            XCTAssertEqual(try countRows(target.mainContext), expected)
        }
        try autoreleasepool {
            let reopened = try container(restored)
            XCTAssertEqual(try countRows(reopened.mainContext), expected)
            let before = try backup(reopened.mainContext, photos: MealPhotoService(rootURL: photoRoot))
            let repeatSummary = try DataExportService.importBackup(data, into: reopened.mainContext, photoService: MealPhotoService(rootURL: photoRoot))
            XCTAssertEqual(repeatSummary.imported, 0); XCTAssertNil(repeatSummary.warning)
            XCTAssertEqual(try countRows(reopened.mainContext), expected)
            XCTAssertEqual(try stable(backup(reopened.mainContext, photos: MealPhotoService(rootURL: photoRoot))), try stable(before))
        }
        try JSONSerialization.data(withJSONObject: ["status": "PASS", "schemaVersion": 21, "tableCounts": expected,
            "repairInsertedRows": 21, "reimportInsertedRows": 0], options: [.prettyPrinted, .sortedKeys])
            .write(to: output.appendingPathComponent("full-restoration-test.json"))
    }

    func testLegacyCapturedWiresDecodeButKeepTheirBrokenReferenceRejection() throws {
        for file in ["before-v19.json", "after-v20.json"] {
            let url = parent.appendingPathComponent("recovery-fixture/\(file)")
            guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("Legacy captured fixture unavailable") }
            let data = try Data(contentsOf: url)
            XCTAssertEqual(try DataExportService.preview(data).sessions, 71)
            let store = try container()
            XCTAssertThrowsError(try DataExportService.importBackup(data, into: store.mainContext)) { error in
                XCTAssertTrue(error.localizedDescription.contains("日程"), error.localizedDescription)
            }
            XCTAssertTrue(try countRows(store.mainContext).values.allSatisfy { $0 == 0 })
        }
    }

    func testV21PreservesRawNilsUnknownLabelsFractionsAndEverySessionStatus() throws {
        let source = try container(), context = source.mainContext
        let date = Date(timeIntervalSinceReferenceDate: Double(bitPattern: 4740086804799718691))
        let exercise = Exercise(name: "raw", muscleGroup: "其他", equipment: "raw", createdAt: date)
        exercise.updatedAt = date; exercise.volumeUnitRaw = nil; exercise.terminologyDecisionRaw = "unknown-decision"
        let template = WorkoutTemplate(name: "raw", weekday: 1, isActive: true, createdAt: date)
        template.focusMuscleGroupsRaw = " 腿部,,全身 "; template.defaultPlanPatternRaw = nil
        let item = TemplateExercise(templateID: template.id, exerciseID: exercise.id, order: 0, targetSets: 1, minReps: 1, maxReps: 1, targetWeight: 12.345678901234567, restSeconds: 60)
        item.plannedSetsJSON = nil; item.planPatternRaw = nil; item.patternSourceRaw = "unknown-source"
        let schedule = ScheduledWorkout(templateID: template.id, templateName: "raw", plannedDate: date, createdAt: date)
        schedule.plannedDate = date; schedule.statusRaw = "unknown-status"; schedule.updatedAt = date
        context.insert(exercise); context.insert(template); context.insert(item); context.insert(schedule)
        for (index, status) in [WorkoutSessionStatus.completed, .inProgress, .discarded].enumerated() {
            let session = WorkoutSession(templateName: "raw \(index)", plannedDate: date, startedAt: date, status: status)
            session.plannedDate = date; session.startTimeKnownRaw = nil; session.restModeRaw = "unknown-mode"; session.defaultPlanPatternRaw = nil
            let snapshot = SessionExercise(sessionID: session.id, exerciseID: exercise.id, exerciseName: "raw", order: 0, targetSets: 1, minReps: 1, maxReps: 1, targetWeight: 1, restSeconds: 60,
                exerciseStartedAt: date, exerciseCompletedAt: date, bodyWeightKgSnapshot: 81.12345678912345, bodyWeightSnapshotSourceDate: date)
            snapshot.volumeUnitRaw = nil; snapshot.feelingRaw = "unknown-feeling"; snapshot.planPatternRaw = nil; snapshot.plannedSetsJSON = nil
            let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: exercise.id, setNumber: 1, targetWeight: 12.345678901234567, targetReps: 8, actualWeight: 0.12345678912345678, actualReps: 7, startedAt: date, completedAt: date)
            log.targetWeightSideRaw = nil; log.targetRepsSideRaw = "unknown-side"; log.actualWeightSideRaw = nil
            log.actualRepsSideRaw = "unknown-side"; log.actualEntrySourceRaw = nil; log.actualWeightIsBlank = nil
            context.insert(session); context.insert(snapshot); context.insert(log)
        }
        let meal = MealEntry(date: date, mealType: .snack, name: "raw", calories: 1, proteinGrams: 1, carbsGrams: 1, fatGrams: 1, createdAt: date)
        meal.mealTypeRaw = "unknown-meal"; meal.updatedAt = date
        let body = BodyMeasurement(date: date, weightKg: 81.12345678912345, createdAt: date)
        body.sourceRaw = "unknown-source"; body.updatedAt = date
        context.insert(meal); context.insert(body)
        for _ in 0..<2 {
            context.insert(NutritionTarget(updatedAt: date))
            let check = DailyBodyCheckIn(date: date, conditionScore: 3, discomfortNotes: "raw", createdAt: date)
            check.date = date; check.updatedAt = date; context.insert(check)
        }
        try context.save()
        let data = try backup(context)
        XCTAssertEqual(try object(data)["schemaVersion"] as? Int, 21)
        var currentWire = try object(data)
        var rows = currentWire["sessions"] as! [[String: Any]]
        rows[0]["preciseDates"] = ["startedAt": String(date.addingTimeInterval(0.5).timeIntervalSinceReferenceDate.bitPattern)]
        currentWire["sessions"] = rows
        let target = try container()
        _ = try DataExportService.importBackup(JSONSerialization.data(withJSONObject: currentWire), into: target.mainContext)
        XCTAssertEqual(try countRows(target.mainContext), try countRows(context))
        XCTAssertEqual(try stable(backup(target.mainContext)), try stable(data))
        XCTAssertEqual(try target.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first?.startedAt.timeIntervalSinceReferenceDate.bitPattern, date.timeIntervalSinceReferenceDate.bitPattern)
        XCTAssertEqual(try target.mainContext.fetch(FetchDescriptor<WorkoutTemplate>()).first?.isActive, true)
        XCTAssertEqual(try target.mainContext.fetch(FetchDescriptor<DailyBodyCheckIn>()).count, 2)
        XCTAssertEqual(try target.mainContext.fetch(FetchDescriptor<NutritionTarget>()).count, 2)
    }

    func testVersionAndMalformedDateRejectionPreservesCallerChanges() throws {
        let source = try container()
        source.mainContext.insert(Exercise(name: "source", muscleGroup: "其他", equipment: "其他")); try source.mainContext.save()
        let json = try object(backup(source.mainContext))
        for value in ["18446744073709551616", "9221120237041090560", "4607182418800017408.0", "+4607182418800017408", "2026-11-13T00:00:00Z"] {
            var malformed = json; malformed["exportedAt"] = value
            let data = try JSONSerialization.data(withJSONObject: malformed)
            let target = try container(), context = target.mainContext
            let pending = Exercise(name: "pending", muscleGroup: "其他", equipment: "其他"); context.insert(pending)
            XCTAssertThrowsError(try DataExportService.preview(data))
            XCTAssertThrowsError(try DataExportService.importBackup(data, into: context))
            XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).map(\.id), [pending.id]); XCTAssertTrue(context.hasChanges)
        }
        let future = Data("{\"schemaVersion\":23,\"exportedAt\":\"invalid\"}".utf8)
        XCTAssertThrowsError(try DataExportService.preview(future)) { XCTAssertTrue($0.localizedDescription.contains("更高版本")) }
        let target = try container()
        XCTAssertThrowsError(try DataExportService.importBackup(future, into: target.mainContext))
        XCTAssertTrue(try countRows(target.mainContext).values.allSatisfy { $0 == 0 })
    }

    func testTrueLegacyISOAndV20PreciseDatesRemainReadable() throws {
        let source = try container(), context = source.mainContext
        let date = Date(timeIntervalSinceReferenceDate: Double(bitPattern: 4740086804799718691))
        let session = WorkoutSession(templateName: "legacy", plannedDate: date, startedAt: date, status: .discarded)
        context.insert(session); try context.save()
        let json = try object(backup(context))
        for version in [19, 20] {
            var old = BackupTestWire.legacy(json, version: version)
            if version == 20 {
                var rows = old["sessions"] as! [[String: Any]]
                rows[0]["preciseDates"] = ["startedAt": String(date.timeIntervalSinceReferenceDate.bitPattern)]
                old["sessions"] = rows
            }
            let data = try JSONSerialization.data(withJSONObject: old)
            XCTAssertEqual(try DataExportService.preview(data).sessions, 1)
            let target = try container()
            _ = try DataExportService.importBackup(data, into: target.mainContext)
            let restored = try XCTUnwrap(target.mainContext.fetch(FetchDescriptor<WorkoutSession>()).first)
            if version == 20 { XCTAssertEqual(restored.startedAt, date) }
            else { XCTAssertEqual(floor(restored.startedAt.timeIntervalSinceReferenceDate), floor(date.timeIntervalSinceReferenceDate)) }
        }
    }
}
