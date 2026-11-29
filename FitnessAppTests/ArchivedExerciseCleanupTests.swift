import Foundation
import SwiftData
import XCTest
@testable import FitnessApp

@MainActor
final class ArchivedExerciseCleanupTests: XCTestCase {
    private func schema() -> Schema {
        Schema([Exercise.self, WorkoutTemplate.self, TemplateExercise.self, ScheduledWorkout.self,
            WorkoutSession.self, SessionExercise.self, SetLog.self, TrainingCoachRecord.self,
            NutritionTarget.self, MealEntry.self, DailyBodyCheckIn.self, BodyMeasurement.self,
            HydrationEntry.self, JumpRopeEntry.self, SedentarySession.self, TrainingPreferenceRevision.self,
            TrainingProgramRevision.self, FatLossProgram.self, ProgramTargetRevision.self, RecipeVersion.self,
            PlannedMeal.self, ProgramDailyLog.self, ProgramHealthRecord.self, ProgramWeeklyReview.self,
            ProgramWorkoutLink.self])
    }
    private func container(url: URL? = nil) throws -> ModelContainer {
        let schema = schema()
        let configuration = url.map { ModelConfiguration(schema: schema, url: $0, cloudKitDatabase: .none) }
            ?? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let result = try ModelContainer(for: schema, configurations: [configuration])
        result.mainContext.autosaveEnabled = false
        return result
    }
    private func exercise(_ definition: ArchivedExerciseCleanup.Definition) -> Exercise {
        let value = Exercise(id: definition.id, name: definition.name, muscleGroup: definition.muscleGroup,
            equipment: definition.equipment, isBuiltIn: definition.builtIn, isArchived: definition.archived)
        value.volumeUnitRaw = definition.unitRaw
        value.terminologyCanonicalID = definition.canonicalID
        value.terminologyDecisionRaw = definition.decisionRaw
        if let content = definition.sourceContent {
            value.defaultRestSeconds = content.defaultRestSeconds
            value.notes = content.notes
            value.referenceURL = content.referenceURL
            value.terminologyStandardNameZH = content.terminologyStandardNameZH
            value.terminologyStandardNameEN = content.terminologyStandardNameEN
            value.terminologyReviewStatusRaw = content.terminologyReviewStatusRaw
            value.terminologyConfidenceRaw = content.terminologyConfidenceRaw
            value.terminologyMergeGroup = content.terminologyMergeGroup
            value.terminologyReviewNote = content.terminologyReviewNote
            value.terminologyCatalogVersion = content.terminologyCatalogVersion
            value.createdAt = Date(timeIntervalSinceReferenceDate: content.createdAt)
            value.updatedAt = Date(timeIntervalSinceReferenceDate: content.updatedAt)
            value.terminologyReviewedAt = content.reviewedAt.map { Date(timeIntervalSinceReferenceDate: $0) }
        }
        return value
    }
    private func seed(_ context: ModelContext, total: Int = 224) throws {
        var ids: Set<UUID> = []
        for entry in ArchivedExerciseCleanup.entries {
            for definition in [entry.source, entry.primary] where ids.insert(definition.id).inserted {
                context.insert(exercise(definition))
            }
        }
        for i in ids.count..<total { context.insert(Exercise(name: "untouched-\(i)", muscleGroup: "其他", equipment: "其他")) }
        try context.save()
    }
    private func backup(_ context: ModelContext, photos: MealPhotoService? = nil) throws -> Data {
        try Data(contentsOf: DataExportService.createBackup(in: context, photoService: photos))
    }
    private func json(_ data: Data) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]) }
    private func oldBackup(_ data: Data) throws -> Data {
        var value = try json(data); value = BackupTestWire.legacy(value, version: 19)
        value["exercises"] = (value["exercises"] as! [[String: Any]]).map { row in
            var row = row; row.removeValue(forKey: "retiredExerciseIDsJSON"); return row
        }
        return try JSONSerialization.data(withJSONObject: value)
    }
    private func family(_ context: ModelContext) throws -> ExerciseIdentityIndex {
        try ExerciseIdentityIndex(context.fetch(FetchDescriptor<Exercise>()))
    }
    func testExactCleanupKeepsRawHistoryAndIsIdempotent() throws {
        let store = try container(), context = store.mainContext
        try seed(context)
        let entry = ArchivedExerciseCleanup.entries[0]
        let session = WorkoutSession(templateName: "raw", plannedDate: .now, startedAt: .now, status: .completed)
        let snapshot = SessionExercise(sessionID: session.id, exerciseID: entry.source.id, exerciseName: entry.source.name,
            order: 0, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 12.5, restSeconds: 90)
        let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: entry.source.id,
            setNumber: 1, targetWeight: 12.5, targetReps: 8, actualWeight: 13.75, actualReps: 9, rir: 3, isCompleted: true)
        let frozen = TrainingCoachRecord(sessionID: session.id, kind: "test-frozen", payloadJSON: "{\"rawID\":\"\(entry.source.id)\"}")
        context.insert(session); context.insert(snapshot); context.insert(log); context.insert(frozen); try context.save()
        let dates = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.id, $0.updatedAt) })
        XCTAssertEqual(try ArchivedExerciseCleanup.apply(in: context), .removed(22))
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(exercises.count, 202); XCTAssertEqual(exercises.filter(\.isArchived).count, 0)
        XCTAssertTrue(Set(exercises.map(\.id)).isDisjoint(with: ArchivedExerciseCleanup.entries.map { $0.source.id }))
        for row in exercises { XCTAssertEqual(row.updatedAt, dates[row.id]) }
        XCTAssertEqual(snapshot.exerciseID, entry.source.id); XCTAssertEqual(snapshot.exerciseName, entry.source.name)
        XCTAssertEqual(log.exerciseID, entry.source.id); XCTAssertEqual(log.actualWeight, 13.75); XCTAssertEqual(log.actualReps, 9)
        XCTAssertEqual(frozen.payloadJSON, "{\"rawID\":\"\(entry.source.id)\"}")
        XCTAssertEqual(try family(context).byID[entry.source.id]?.id, entry.primary.id)
        XCTAssertEqual(try ArchivedExerciseCleanup.apply(in: context), .unchanged)
    }
    func testEverySourceAndTargetPreconditionFailsBeforeAnyMutation() throws {
        for mutate in 0..<7 {
            let store = try container(), context = store.mainContext; try seed(context)
            let entry = ArchivedExerciseCleanup.entries.last!
            let rows = try context.fetch(FetchDescriptor<Exercise>())
            let source = try XCTUnwrap(rows.first { $0.id == entry.source.id })
            let target = try XCTUnwrap(rows.first { $0.id == entry.primary.id })
            switch mutate {
            case 0: source.isArchived = false
            case 1: source.name += " drift"
            case 2: source.volumeUnit = .count
            case 3: target.equipment += " other"
            case 4: target.terminologyDecisionRaw = "pending"
            case 5: context.delete(target)
            default: context.insert(TemplateExercise(templateID: UUID(), exerciseID: source.id, order: 0, targetSets: 3, minReps: 8, maxReps: 10, targetWeight: 10, restSeconds: 90))
            }
            try context.save()
            XCTAssertThrowsError(try ArchivedExerciseCleanup.apply(in: context))
            XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).filter { ArchivedExerciseCleanup.entries.map { $0.source.id }.contains($0.id) }.count, 22)
            XCTAssertTrue(try context.fetch(FetchDescriptor<Exercise>()).allSatisfy { $0.retiredExerciseIDsJSON == nil })
        }
    }
    func testCapturedSourceContentDriftRejectsEntireBatchAndOldBackup() throws {
        let mutations: [(Exercise) -> Void] = [
            { $0.notes += " user note" }, { $0.referenceURL = "https://example.com/user" },
            { $0.defaultRestSeconds += 1 }, { $0.terminologyReviewStatusRaw = "user status" },
            { $0.terminologyStandardNameZH = "user zh" }, { $0.terminologyStandardNameEN = "user en" },
            { $0.terminologyConfidenceRaw = "user confidence" }, { $0.terminologyMergeGroup = "user group" },
            { $0.terminologyReviewNote = "user review" }, { $0.terminologyCatalogVersion = "user version" },
            { $0.createdAt += 2 }, { $0.updatedAt += 2 }, { $0.terminologyReviewedAt = .now }
        ]
        for mutation in mutations {
            let store = try container(), context = store.mainContext
            try seed(context)
            let source = try XCTUnwrap(context.fetch(FetchDescriptor<Exercise>()).first {
                $0.id == ArchivedExerciseCleanup.entries[0].source.id
            })
            mutation(source); try context.save()
            let before = try backup(context)
            XCTAssertThrowsError(try ArchivedExerciseCleanup.apply(in: context))
            XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).count, 224)
            XCTAssertTrue(try context.fetch(FetchDescriptor<Exercise>()).allSatisfy { $0.retiredExerciseIDsJSON == nil })
            let destination = try container()
            XCTAssertThrowsError(try DataExportService.importBackup(oldBackup(before), into: destination.mainContext))
            XCTAssertEqual(try destination.mainContext.fetch(FetchDescriptor<Exercise>()).count, 0)
        }
    }

    func testRetiredMTSAndHipCSVFailBeforeAnyInsertWhenRawEquipmentCannotBePreserved() throws {
        for (name, muscle, equipment, unit) in [
            ("MTS 下斜卧推", "胸部", "MTS 器械", "kilogram"),
            ("mts 下斜卧推", "胸部", "MTS 器械", "kilogram"),
            ("  mTs   下斜卧推  ", "胸部", "MTS 器械", "kilogram"),
            ("MTS 下斜卧推", "胸部", "MTS 器械", "count"),
            ("MTS 下斜卧推", "胸部", "另一器械", "kilogram"),
            ("臀推", "臀部", "杠铃或器械", "kilogram")
        ] {
            let store = try container(), context = store.mainContext
            try seed(context); _ = try ArchivedExerciseCleanup.apply(in: context)
            let csv = "session_id,date,workout,exercise,muscle_group,equipment,set,weight_kg,reps,volume_unit\nfirst,2026-11-11,历史,未见过的自定义动作,其他,自制器械,1,10,8,kilogram\nsecond,2026-11-12,历史,\(name),\(muscle),\(equipment),1,17.5,9,\(unit)\n"
            XCTAssertThrowsError(try HistoricalWorkoutCSVService.importCSV(Data(csv.utf8), into: context)) { error in
                XCTAssertEqual((error as NSError).domain, "XFit.ArchivedExerciseCleanup")
                XCTAssertTrue(error.localizedDescription.contains("器械或计量口径无法原样导入"))
            }
            XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).count, 202)
            XCTAssertTrue(try context.fetch(FetchDescriptor<WorkoutSession>()).isEmpty)
            XCTAssertTrue(try context.fetch(FetchDescriptor<SessionExercise>()).isEmpty)
            XCTAssertTrue(try context.fetch(FetchDescriptor<SetLog>()).isEmpty)
            XCTAssertFalse(context.hasChanges)
        }
    }

    func testRetiredAliasCompatibleCSVReusesPrimaryAndUnknownManualKeepsPriorBehavior() throws {
        let store = try container(), context = store.mainContext
        try seed(context); _ = try ArchivedExerciseCleanup.apply(in: context)
        let csv = "session_id,date,workout,exercise,muscle_group,equipment,set,weight_kg,reps,volume_unit\nknown,2026-11-11,历史,坐姿推举,肩部,哑铃,1,17.5,9,kilogram\nmanual,2026-11-12,历史,未见过的自定义动作,其他,自制器械,1,10,8,kilogram\n"
        let result = try HistoricalWorkoutCSVService.importCSV(Data(csv.utf8), into: context)
        XCTAssertEqual(result.createdExercises, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).count, 203)
        let snapshot = try XCTUnwrap(context.fetch(FetchDescriptor<SessionExercise>()).first { $0.exerciseName == "坐姿推举" })
        XCTAssertEqual(snapshot.exerciseID, ArchivedExerciseCleanup.entries[0].primary.id)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).first { $0.sessionExerciseID == snapshot.id }?.actualWeight, 17.5)
    }

    func testActualProgramHipDraftFailsAtomicallyAfterCleanup() throws {
        let store = try container(), context = store.mainContext
        try seed(context); _ = try ArchivedExerciseCleanup.apply(in: context)
        let program = try FatLossService.createProgram(in: context)
        let revision = try XCTUnwrap(context.fetch(FetchDescriptor<TrainingProgramRevision>()).first)
        XCTAssertTrue(try XCTUnwrap(revision.snapshot).isValid)
        let drafts = try XCTUnwrap(revision.snapshot).strengthWorkouts.flatMap(\.exercises)
        XCTAssertTrue(drafts.contains { $0.name == "臀推" && $0.muscleGroup == "臀部" && $0.equipment == "杠铃或器械" })
        XCTAssertEqual(ArchivedExerciseCleanup.entries.filter {
            $0.source.name == "臀推" && $0.source.equipment == "杠铃或器械"
        }.count, 2)
        XCTAssertThrowsError(try FatLossService.importWorkouts(program: program, from: program.startDate, days: 7, in: context)) { error in
            XCTAssertEqual((error as NSError).domain, "XFit.ArchivedExerciseCleanup")
            XCTAssertTrue(error.localizedDescription.contains("臀推"))
            XCTAssertTrue(error.localizedDescription.contains("器械或计量口径无法原样导入"))
        }
        XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).count, 202)
        XCTAssertTrue(try context.fetch(FetchDescriptor<WorkoutTemplate>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<TemplateExercise>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<ScheduledWorkout>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<ProgramWorkoutLink>()).isEmpty)
        XCTAssertFalse(context.hasChanges)
    }

    func testOrdinaryPrimaryRenameSurvivesActualStartupTwice() throws {
        let store = try container(), context = store.mainContext
        try seed(context); _ = try ArchivedExerciseCleanup.apply(in: context)
        let primary = try XCTUnwrap(family(context).byID[ArchivedExerciseCleanup.entries[0].source.id])
        primary.name = "我的肩推"; primary.notes = "本人备注"; primary.defaultRestSeconds = 123
        try context.save()
        let updated = primary.updatedAt, ids = primary.historyIdentityIDs
        for _ in 0..<2 {
            try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
            XCTAssertEqual(primary.name, "我的肩推")
            XCTAssertEqual(primary.notes, "本人备注")
            XCTAssertEqual(primary.defaultRestSeconds, 123)
            XCTAssertEqual(primary.updatedAt, updated)
            XCTAssertEqual(primary.historyIdentityIDs, ids)
        }
    }

    func testInProgressAndPendingEditsDelayWithoutSavingAndLegacyStrictDoesNotRewire() throws {
        let store = try container(), context = store.mainContext; try seed(context)
        let session = WorkoutSession(templateName: "live", plannedDate: .now, startedAt: .now, status: .inProgress)
        let entry = ArchivedExerciseCleanup.entries.first { $0.source.id == ArchivedExerciseCleanup.strictSquatID }!
        let snapshot = SessionExercise(sessionID: session.id, exerciseID: entry.source.id, exerciseName: entry.source.name,
            order: 0, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 20, restSeconds: 90)
        context.insert(session); context.insert(snapshot); try context.save()
        XCTAssertEqual(try ArchivedExerciseCleanup.apply(in: context), .delayed)
        try ExerciseCatalogService.consolidateConfirmedSquatDuplicate(in: context)
        XCTAssertEqual(snapshot.exerciseID, entry.source.id)
        session.status = .completed; try context.save()
        session.notes = "unsaved caller edit"
        XCTAssertEqual(try ArchivedExerciseCleanup.apply(in: context), .delayed)
        XCTAssertTrue(context.hasChanges)
        let fresh = ModelContext(store)
        XCTAssertEqual(try fresh.fetch(FetchDescriptor<WorkoutSession>()).first?.notes, "")
    }
    func testIdentityRejectsMalformedUnknownSelfMultipleOwnersAndCurrentCollision() throws {
        let entry = ArchivedExerciseCleanup.entries[0]
        for raw in ["bad", "[\"\(UUID())\"]", "[\"\(entry.primary.id)\"]", "[\"\(entry.source.id)\",\"\(entry.source.id)\"]"] {
            let primary = exercise(entry.primary); primary.retiredExerciseIDsJSON = raw
            XCTAssertThrowsError(try ExerciseIdentityIndex([primary]))
        }
        let primary = exercise(entry.primary); primary.retiredExerciseIDsJSON = try ExerciseIdentityIndex.encoded([entry.source.id])
        XCTAssertThrowsError(try ExerciseIdentityIndex([primary, exercise(entry.source)]))
        let other = exercise(ArchivedExerciseCleanup.entries[1].primary)
        other.retiredExerciseIDsJSON = primary.retiredExerciseIDsJSON
        XCTAssertThrowsError(try ExerciseIdentityIndex([primary, other]))
    }
    func testHistoryReadsRetiredIdentityButRequiresRawLogPairUnitEquipmentAndCompletion() throws {
        let entry = ArchivedExerciseCleanup.entries[0], primary = exercise(ArchivedExerciseCleanup.entries[0].primary)
        primary.retiredExerciseIDsJSON = try ExerciseIdentityIndex.encoded([entry.source.id])
        let now = Date.now, day = Date.now.addingTimeInterval(-86400)
        let session = WorkoutSession(templateName: "old", plannedDate: day, startedAt: day, completedAt: day, status: .completed)
        let snapshot = SessionExercise(sessionID: session.id, exerciseID: entry.source.id, exerciseName: entry.source.name,
            order: 0, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 15, restSeconds: 90,
            volumeUnit: .kilogram, equipmentSnapshot: primary.equipment)
        let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: entry.source.id,
            setNumber: 1, targetWeight: 15, targetReps: 8, actualWeight: 17.5, actualReps: 9, rir: 3, isCompleted: true)
        func read() -> WorkoutHistoryReference? {
            WorkoutHistoryResolver.latest(exerciseID: primary.id, unit: primary.volumeUnit, equipment: primary.equipment,
                before: now, sessions: [session], snapshots: [snapshot], logs: [log], identityIDs: primary.historyIdentityIDs)
        }
        XCTAssertEqual(read()?.sets.first?.weight, 17.5)
        XCTAssertEqual(TrainingPlanHistory.resolve(exercise: primary, before: now, sessions: [session], snapshots: [snapshot], logs: [log], schedules: []).rows.first?.weight, 17.5)
        log.exerciseID = primary.id; XCTAssertNil(read()); log.exerciseID = entry.source.id
        snapshot.volumeUnit = .count; XCTAssertNil(read()); snapshot.volumeUnit = .kilogram
        snapshot.equipmentSnapshot = "other"; XCTAssertNil(read()); snapshot.equipmentSnapshot = primary.equipment
        log.isWarmup = true; XCTAssertNil(read()); log.isWarmup = false
        log.isCompleted = false; XCTAssertNil(read()); log.isCompleted = true
        session.status = .discarded; XCTAssertNil(read()); session.status = .completed
        log.actualWeightSide = .unknown
        XCTAssertTrue(TrainingPlanHistory.resolve(exercise: primary, before: now, sessions: [session], snapshots: [snapshot], logs: [log], schedules: []).eligibleSetIDs.isEmpty)
    }
    func testNewAndOldBackupRestoreNeverResurrectDefinitions() throws {
        let source = try container(); try seed(source.mainContext)
        let entry = ArchivedExerciseCleanup.entries[0]
        let day = Date.now.addingTimeInterval(-86400)
        let session = WorkoutSession(templateName: "backup raw history", plannedDate: day, startedAt: day, completedAt: day, status: .completed)
        let snapshot = SessionExercise(sessionID: session.id, exerciseID: entry.source.id, exerciseName: entry.source.name,
            order: 0, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 12.5, restSeconds: 90)
        let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: entry.source.id,
            setNumber: 1, targetWeight: 12.5, targetReps: 8, actualWeight: 13.75, actualReps: 9, rir: 3, isCompleted: true)
        source.mainContext.insert(session); source.mainContext.insert(snapshot); source.mainContext.insert(log)
        try source.mainContext.save()
        let old = try oldBackup(backup(source.mainContext))
        XCTAssertEqual(try ArchivedExerciseCleanup.apply(in: source.mainContext), .removed(22))
        let new = try backup(source.mainContext)
        XCTAssertEqual(try json(new)["schemaVersion"] as? Int, 21)
        for payload in [old, new] {
            let target = try container()
            _ = try DataExportService.importBackup(payload, into: target.mainContext)
            XCTAssertEqual(try target.mainContext.fetch(FetchDescriptor<Exercise>()).count, 202)
            XCTAssertEqual(try family(target.mainContext).byID.count, 224)
            let restoredSnapshot = try XCTUnwrap(target.mainContext.fetch(FetchDescriptor<SessionExercise>()).first)
            let restoredLog = try XCTUnwrap(target.mainContext.fetch(FetchDescriptor<SetLog>()).first)
            XCTAssertEqual(restoredSnapshot.id, snapshot.id); XCTAssertEqual(restoredSnapshot.exerciseID, entry.source.id)
            XCTAssertEqual(restoredSnapshot.exerciseName, entry.source.name)
            XCTAssertEqual(restoredLog.exerciseID, entry.source.id); XCTAssertEqual(restoredLog.actualWeight, 13.75)
            XCTAssertEqual(restoredLog.actualReps, 9); XCTAssertEqual(restoredLog.rir, 3)
            _ = try DataExportService.importBackup(old, into: target.mainContext)
            XCTAssertEqual(try target.mainContext.fetch(FetchDescriptor<Exercise>()).count, 202)
            XCTAssertEqual(try ArchivedExerciseCleanup.apply(in: target.mainContext), .unchanged)
        }
    }
    func testInvalidBackupMetadataKeepsCallerPendingEditsAndExistingFamily() throws {
        let source = try container(); try seed(source.mainContext)
        let old = try oldBackup(backup(source.mainContext))
        XCTAssertEqual(try ArchivedExerciseCleanup.apply(in: source.mainContext), .removed(22))
        let first = try XCTUnwrap(source.mainContext.fetch(FetchDescriptor<Exercise>()).first)
        let metadata = first.retiredExerciseIDsJSON
        first.notes = "pending caller"
        var value = try json(old), rows = value["exercises"] as! [[String: Any]]
        rows[0]["retiredExerciseIDsJSON"] = "bad"; value["exercises"] = rows
        XCTAssertThrowsError(try DataExportService.importBackup(JSONSerialization.data(withJSONObject: value), into: source.mainContext))
        XCTAssertEqual(first.notes, "pending caller"); XCTAssertEqual(first.retiredExerciseIDsJSON, metadata)
        XCTAssertTrue(source.mainContext.hasChanges)
        XCTAssertEqual(try source.mainContext.fetch(FetchDescriptor<Exercise>()).count, 202)
    }
    func testValidPartialFamiliesUnionOnTheSameFixedPrimary() throws {
        let entries = ArchivedExerciseCleanup.entries.filter { $0.primary.id == UUID(uuidString: "3063D520-06B1-4408-9EED-5D3297CC8A76")! }
        XCTAssertGreaterThan(entries.count, 1)
        let source = try container(), destination = try container()
        let incoming = exercise(entries[0].primary), existing = exercise(entries[0].primary)
        incoming.retiredExerciseIDsJSON = try ExerciseIdentityIndex.encoded([entries[0].source.id])
        existing.retiredExerciseIDsJSON = try ExerciseIdentityIndex.encoded([entries[1].source.id])
        source.mainContext.insert(incoming); destination.mainContext.insert(existing)
        try source.mainContext.save(); try destination.mainContext.save()
        _ = try DataExportService.importBackup(backup(source.mainContext), into: destination.mainContext)
        XCTAssertEqual(existing.historyIdentityIDs, [existing.id, entries[0].source.id, entries[1].source.id])
        XCTAssertEqual(try destination.mainContext.fetch(FetchDescriptor<Exercise>()).count, 1)
    }
    func testRenamedPrimaryPreservesEstablishedIdentityAcrossNewAndOldBackups() throws {
        let source = try container(); try seed(source.mainContext)
        let old = try oldBackup(backup(source.mainContext))
        _ = try ArchivedExerciseCleanup.apply(in: source.mainContext)
        let entry = ArchivedExerciseCleanup.entries[0]
        let primary = try XCTUnwrap(family(source.mainContext).byID[entry.source.id])
        primary.name = "用户改名"; primary.equipment = "用户更新器械"; primary.muscleGroup = "用户更新肌群"
        try source.mainContext.save()
        let new = try backup(source.mainContext)
        let destination = try container()
        _ = try DataExportService.importBackup(new, into: destination.mainContext)
        _ = try DataExportService.importBackup(old, into: destination.mainContext)
        let restored = try XCTUnwrap(family(destination.mainContext).byID[entry.source.id])
        XCTAssertEqual(restored.id, entry.primary.id); XCTAssertEqual(restored.name, "用户改名")
        XCTAssertEqual(restored.equipment, "用户更新器械")
        XCTAssertEqual(try destination.mainContext.fetch(FetchDescriptor<Exercise>()).count, 202)
    }
    func testImportFailureAfterMetadataChangesRestoresOnlyItsOwnChanges() throws {
        let source = try container(); try seed(source.mainContext)
        let payload = try oldBackup(backup(source.mainContext))
        let destination = try container(), context = destination.mainContext
        let entry = ArchivedExerciseCleanup.entries[0], primary = exercise(ArchivedExerciseCleanup.entries[0].primary)
        context.insert(primary); try context.save()
        primary.notes = "caller edit"
        let pending = Exercise(name: "caller pending", muscleGroup: "其他", equipment: "其他")
        let badExistingRecord = TrainingCoachRecord(sessionID: UUID(), kind: "week_rope_origin", payloadJSON: "invalid")
        context.insert(pending); context.insert(badExistingRecord)
        XCTAssertThrowsError(try DataExportService.importBackup(payload, into: context))
        XCTAssertNil(primary.retiredExerciseIDsJSON); XCTAssertEqual(primary.notes, "caller edit")
        XCTAssertEqual(Set(try context.fetch(FetchDescriptor<Exercise>()).map(\.id)), [primary.id, pending.id])
        XCTAssertTrue(context.hasChanges)
        XCTAssertNil(try family(context).byID[entry.source.id])
    }
    func testDeviceHistoryMergePreservesRetiredRawIdentityAndFailurePreservesCallerEdits() throws {
        let store = try container(), context = store.mainContext; try seed(context)
        _ = try ArchivedExerciseCleanup.apply(in: context)
        let entry = ArchivedExerciseCleanup.entries[0]
        let primary = try XCTUnwrap(family(context).byID[entry.source.id])
        let date = Date.now.addingTimeInterval(-86400)
        func record(name: String, sourceID: UUID) -> DeviceHistoryMergeSession {
            let item = DeviceHistoryMergeExercise(id: UUID(), sourceExerciseID: sourceID,
                exerciseName: name, order: 0, targetSets: 1, minReps: 8, maxReps: 10,
                targetWeight: 11.25, restSeconds: 90, muscleGroup: entry.source.muscleGroup,
                equipment: entry.source.equipment, exerciseNotes: "raw notes", volumeUnitRaw: entry.source.unitRaw,
                performanceNotes: "raw", sets: [DeviceHistoryMergeSet(id: UUID(), setNumber: 1,
                    targetWeight: 11.25, targetReps: 8, actualWeight: 13.75, actualReps: 9,
                    rir: 3, isWarmup: false, isCompleted: true, completedAt: date)])
            return DeviceHistoryMergeSession(id: UUID(), templateName: UUID().uuidString,
                plannedDate: date, startedAt: date, completedAt: date, statusRaw: "completed",
                notes: "source", restEndDate: nil, importIdentifier: "", exercises: [item])
        }
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let raw = record(name: entry.source.name, sourceID: entry.source.id)
        _ = try DeviceHistoryMergeService.importPackage(encoder.encode(DeviceHistoryMergePackage(schemaVersion: 1,
            source: "fixture", sessions: [raw])), into: context)
        let snapshot = try XCTUnwrap(context.fetch(FetchDescriptor<SessionExercise>()).first)
        let log = try XCTUnwrap(context.fetch(FetchDescriptor<SetLog>()).first)
        XCTAssertEqual(snapshot.exerciseID, entry.source.id); XCTAssertEqual(snapshot.exerciseName, entry.source.name)
        XCTAssertEqual(log.exerciseID, entry.source.id); XCTAssertEqual(log.actualWeight, 13.75)
        primary.notes = "pending caller"
        let good = record(name: entry.source.name, sourceID: entry.source.id)
        let bad = record(name: "missing", sourceID: UUID())
        XCTAssertThrowsError(try DeviceHistoryMergeService.importPackage(encoder.encode(DeviceHistoryMergePackage(schemaVersion: 1,
            source: "fixture", sessions: [good, bad])), into: context))
        XCTAssertEqual(primary.notes, "pending caller"); XCTAssertTrue(context.hasChanges)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).count, 1)
    }
    func testConfirmedCSVAliasRoutesToCompatiblePrimaryOnly() throws {
        let primary = exercise(ArchivedExerciseCleanup.entries[0].primary)
        XCTAssertEqual(ExerciseCatalogService.compatibleConfirmedAlias(named: "坐姿推举", muscleGroup: primary.muscleGroup,
            equipment: primary.equipment, volumeUnit: .kilogram, in: [primary])?.id, primary.id)
        XCTAssertNil(ExerciseCatalogService.compatibleConfirmedAlias(named: "坐姿推举", muscleGroup: primary.muscleGroup,
            equipment: "另一器械", volumeUnit: .kilogram, in: [primary]))
        XCTAssertNil(ExerciseCatalogService.compatibleConfirmedAlias(named: "未确认相似动作", muscleGroup: primary.muscleGroup,
            equipment: primary.equipment, volumeUnit: .kilogram, in: [primary]))
    }
    func testCSVImportAcceptedAliasDoesNotCreateAnotherDefinition() throws {
        let store = try container(), context = store.mainContext
        let primary = exercise(ArchivedExerciseCleanup.entries[0].primary)
        context.insert(primary); try context.save()
        let csv = "session_id,date,workout,exercise,muscle_group,equipment,set,weight_kg,reps,volume_unit\narchived-csv,2026-11-12,历史导入,坐姿推举,肩部,哑铃,1,17.5,9,kilogram\n"
        let result = try HistoricalWorkoutCSVService.importCSV(Data(csv.utf8), into: context)
        XCTAssertEqual(result.createdExercises, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SessionExercise>()).first?.exerciseID, primary.id)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SessionExercise>()).first?.exerciseName, "坐姿推举")
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).first?.actualWeight, 17.5)
    }
    func testMetricsAndRecommendationResolveFamilyWithoutBorrowingIncompatibleLoad() throws {
        let entry = ArchivedExerciseCleanup.entries[0], primary = exercise(ArchivedExerciseCleanup.entries[0].primary)
        primary.retiredExerciseIDsJSON = try ExerciseIdentityIndex.encoded([entry.source.id])
        let day = Date.now.addingTimeInterval(-86400)
        let session = WorkoutSession(templateName: "history", plannedDate: day, startedAt: day, completedAt: day, status: .completed)
        let snapshot = SessionExercise(sessionID: session.id, exerciseID: entry.source.id, exerciseName: entry.source.name,
            order: 0, targetSets: 1, minReps: 8, maxReps: 10, targetWeight: 20, restSeconds: 90,
            volumeUnit: .kilogram, equipmentSnapshot: "different machine")
        let log = SetLog(sessionID: session.id, sessionExerciseID: snapshot.id, exerciseID: entry.source.id,
            setNumber: 1, targetWeight: 20, targetReps: 8, actualWeight: 25, actualReps: 10, rir: 3, isCompleted: true)
        let trends = TrainingMetrics.volumeTrends(sessions: [session], sessionExercises: [snapshot], exercises: [primary], setLogs: [log])
        XCTAssertEqual(trends.exercises.first?.totalVolume, 250)
        XCTAssertTrue(trends.exercises.first?.key.contains(entry.primary.canonicalID!) == true)
        let recommendations = WorkoutRecommendationService.recommendations(selectedMuscleGroups: [primary.muscleGroup],
            exercises: [primary], sessions: [session], sessionExercises: [snapshot], setLogs: [log],
            templateExercises: [], preference: .confirmed)
        XCTAssertEqual(recommendations.first?.lastPerformance?.bestSet?.weight, 25)
        XCTAssertEqual(recommendations.first?.suggestedWeight, 0)
        let frozen = CoachWeekCatalogItem(id: primary.id, name: primary.name, muscle: primary.muscleGroup,
            equipment: primary.equipment, unit: .kilogram, approvedCanonicalID: primary.approvedCanonicalID,
            approvedName: nil, archived: false, roles: [], roleSource: "test", retiredExerciseIDs: [entry.source.id])
        XCTAssertTrue(frozen.historyIdentityIDs.contains(entry.source.id))
        let oldFrozen = CoachWeekCatalogItem(id: primary.id, name: primary.name, muscle: primary.muscleGroup,
            equipment: primary.equipment, unit: .kilogram, approvedCanonicalID: primary.approvedCanonicalID,
            approvedName: nil, archived: false, roles: [], roleSource: "test")
        let oldJSON = String(decoding: try JSONEncoder().encode(oldFrozen), as: UTF8.self)
        XCTAssertFalse(oldJSON.contains("retiredExerciseIDs"))
    }
    func testRealStoreFullStartupDoesNotRecreateRetiredDefinitions() throws {
        let parent = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = parent.appendingPathComponent("audit-fixture/source")
        guard FileManager.default.fileExists(atPath: source.appendingPathComponent("default.store").path) else {
            throw XCTSkip("Optional local real-store fixture is not available")
        }
        let output = parent.appendingPathComponent("results/data-audit")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let url = output.appendingPathComponent("startup-default.store")
        for suffix in ["", "-wal", "-shm"] {
            let destination = URL(fileURLWithPath: url.path + suffix)
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            let original = source.appendingPathComponent("default.store" + suffix)
            if FileManager.default.fileExists(atPath: original.path) { try FileManager.default.copyItem(at: original, to: destination) }
        }
        let store = try container(url: url), context = store.mainContext
        let photos = MealPhotoService(rootURL: source.appendingPathComponent("MealPhotos"))
        let before = try backup(context, photos: photos)
        try before.write(to: output.appendingPathComponent("startup-before.json"))
        let rawBefore = try json(before)
        try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
        let first = try context.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(first.count, 202)
        XCTAssertTrue(Set(first.map(\.id)).isDisjoint(with: ArchivedExerciseCleanup.entries.map { $0.source.id }))
        XCTAssertEqual(try family(context).byID.count, 224)
        let firstIDs = Set(first.map(\.id))
        let after = try backup(context, photos: photos)
        try after.write(to: output.appendingPathComponent("startup-after.json"))
        let rawAfter = try json(after)
        for key in ["sessionExercises", "setLogs", "trainingCoachRecords"] {
            XCTAssertEqual(NSArray(array: rawBefore[key] as! [Any]), NSArray(array: rawAfter[key] as! [Any]), key)
        }
        try SeedDataService.prepareIfNeeded(in: context, allowInitialSeed: false)
        XCTAssertEqual(Set(try context.fetch(FetchDescriptor<Exercise>()).map(\.id)), firstIDs)
        let repeated = try backup(context, photos: photos)
        try repeated.write(to: output.appendingPathComponent("startup-repeated.json"))
        let rawRepeated = try json(repeated)
        for key in ["sessionExercises", "setLogs", "trainingCoachRecords"] {
            XCTAssertEqual(NSArray(array: rawBefore[key] as! [Any]), NSArray(array: rawRepeated[key] as! [Any]), key)
        }
        var changedKeys: [String] = []
        for key in rawBefore.keys where !["exercises", "exportedAt"].contains(key) {
            if !NSDictionary(dictionary: [key: rawBefore[key]!]).isEqual(to: [key: rawRepeated[key]!]) { changedKeys.append(key) }
        }
        try JSONSerialization.data(withJSONObject: ["status": "PASS", "exerciseCount": firstIDs.count,
            "otherStartupChangedBackupKeys": changedKeys.sorted()], options: [.prettyPrinted, .sortedKeys])
            .write(to: output.appendingPathComponent("startup-audit.json"))
    }
    func testRealStoreCopyMigrationConservesAllBusinessRows() throws {
        let parent = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = parent.appendingPathComponent("audit-fixture/source")
        guard FileManager.default.fileExists(atPath: source.appendingPathComponent("default.store").path) else {
            throw XCTSkip("Optional local real-store fixture is not available")
        }
        let output = parent.appendingPathComponent("results/data-audit")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let url = output.appendingPathComponent("after-default.store")
        for suffix in ["", "-wal", "-shm"] {
            let destination = URL(fileURLWithPath: url.path + suffix)
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            let original = source.appendingPathComponent("default.store" + suffix)
            if FileManager.default.fileExists(atPath: original.path) { try FileManager.default.copyItem(at: original, to: destination) }
        }
        let store = try container(url: url), context = store.mainContext
        let photos = MealPhotoService(rootURL: source.appendingPathComponent("MealPhotos"))
        XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).count, 224)
        let original = try backup(context, photos: photos)
        let old = try oldBackup(original)
        try old.write(to: output.appendingPathComponent("before-v19.json"))
        XCTAssertEqual(try ArchivedExerciseCleanup.apply(in: context), .removed(22))
        XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).count, 202)
        let new = try backup(context, photos: photos)
        try new.write(to: output.appendingPathComponent("after-v21.json"))
        var before = try json(original), after = try json(new)
        for key in ["schemaVersion", "exportedAt", "exercises"] { before.removeValue(forKey: key); after.removeValue(forKey: key) }
        XCTAssertTrue(NSDictionary(dictionary: before).isEqual(to: after), "All exported non-Exercise business records and frozen JSON remain identical")
        XCTAssertEqual(try ArchivedExerciseCleanup.apply(in: context), .unchanged)
        var audit: [[String: Any]] = []
        let value = try json(old)
        let scheduleIDs = Set((value["schedules"] as! [[String: Any]]).map { $0["id"] as! String })
        let links = (value["fatLoss"] as! [String: Any])["workoutLinks"] as! [[String: Any]]
        let orphanLinks = links.filter { !scheduleIDs.contains($0["scheduledWorkoutID"] as! String) }
        for (name, payload) in [("old-restore", old), ("new-restore", new)] {
            let restoreURL = output.appendingPathComponent(name + ".store")
            for suffix in ["", "-wal", "-shm"] {
                let file = URL(fileURLWithPath: restoreURL.path + suffix)
                if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
            }
            let restored = try container(url: restoreURL)
            let destinationPhotos = MealPhotoService(rootURL: output.appendingPathComponent(name + "-photos"))
            do {
                _ = try DataExportService.importBackup(payload, into: restored.mainContext, photoService: destinationPhotos)
                XCTAssertEqual(try restored.mainContext.fetch(FetchDescriptor<Exercise>()).count, 202)
                XCTAssertEqual(try family(restored.mainContext).byID.count, 224)
                try backup(restored.mainContext, photos: destinationPhotos).write(to: output.appendingPathComponent(name + ".json"))
                _ = try DataExportService.importBackup(old, into: restored.mainContext, photoService: destinationPhotos)
                XCTAssertEqual(try restored.mainContext.fetch(FetchDescriptor<Exercise>()).count, 202)
                audit.append(["attempt": name, "status": "PASS"])
            } catch {
                guard !orphanLinks.isEmpty, (error as NSError).domain == NSCocoaErrorDomain,
                      error.localizedDescription == "减脂训练引用的日程不存在。" else { throw error }
                XCTAssertEqual(try restored.mainContext.fetch(FetchDescriptor<Exercise>()).count, 0)
                audit.append(["attempt": name, "status": "BLOCKED_DATA", "error": error.localizedDescription,
                    "orphanProgramWorkoutLinks": orphanLinks,
                    "validator": "DataExportService.validateProgramReferences"])
            }
        }
        try JSONSerialization.data(withJSONObject: audit, options: [.prettyPrinted, .sortedKeys])
            .write(to: output.appendingPathComponent("full-backup-restore-audit.json"))
    }
}
