import Foundation
import SwiftData

@MainActor
enum ConfirmedProgramPlanRecovery {
    enum Outcome: Equatable {
        case unchanged
        case deferredPendingChanges
        case deferredActiveWorkout
        case restored(Int)
    }

    private struct Evidence: Decodable {
        let schedules: [Schedule]
        let templates: [Template]
        let templateExercises: [Item]
        let links: [LinkEvidence]
    }

    private struct LinkEvidence: Decodable {
        let link: Link
        let replacementScheduleID: UUID
        let actualSessionID: UUID
    }

    private static var cachedEvidence: Evidence?

    private static func loadBundledEvidence() throws -> Evidence {
        if let cachedEvidence { return cachedEvidence }
        guard let url = Bundle.main.url(forResource: "ConfirmedProgramPlanRecovery", withExtension: "json") else {
            throw invalid("缺少已确认历史计划资料。")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = BackupDateCoding.decoding
        let source = try decoder.decode(Evidence.self, from: Data(contentsOf: url))
        cachedEvidence = source
        return source
    }

    static func apply(in context: ModelContext) throws -> Outcome {
        let requiredModels = ["ProgramWorkoutLink", "FatLossProgram", "TrainingProgramRevision", "ScheduledWorkout",
            "WorkoutTemplate", "TemplateExercise", "Exercise", "WorkoutSession", "JumpRopeEntry"]
        let registered = Set(context.container.schema.entities.map(\.name))
        guard requiredModels.allSatisfy(registered.contains) else { return .unchanged }
        let knownLinkID1 = UUID(uuidString: "DA761B3B-910A-41D5-97B6-896971BD1F5B")!
        let knownLinkID2 = UUID(uuidString: "88C786BD-94F7-4F55-B985-99786D5D2291")!
        let knownLinkIDs: Set<UUID> = [knownLinkID1, knownLinkID2]
        let matchingLinks = try context.fetch(FetchDescriptor<ProgramWorkoutLink>(predicate: #Predicate {
            $0.id == knownLinkID1 || $0.id == knownLinkID2
        }))
        guard !matchingLinks.isEmpty else { return .unchanged }
        let source = try loadBundledEvidence()
        guard source.schedules.count == 2, source.templates.count == 2, source.templateExercises.count == 17,
              Set(source.links.map { $0.link.id }) == knownLinkIDs else {
            throw invalid("已确认历史计划资料不完整。")
        }
        let presentLinkIDs = Set(matchingLinks.map(\.id))
        let applicableLinks = source.links.filter { presentLinkIDs.contains($0.link.id) }
        let applicableScheduleIDs = Set(applicableLinks.map { $0.link.scheduledWorkoutID })
        let applicableSchedules = source.schedules.filter { applicableScheduleIDs.contains($0.id) }
        let applicableTemplateIDs = Set(applicableSchedules.map(\.templateID))
        let evidence = Evidence(schedules: applicableSchedules,
            templates: source.templates.filter { applicableTemplateIDs.contains($0.id) },
            templateExercises: source.templateExercises.filter { applicableTemplateIDs.contains($0.templateID) },
            links: applicableLinks)
        let targetScheduleIDs = Array(applicableScheduleIDs)
        let targetTemplateIDs = Array(applicableTemplateIDs)
        let targetItemIDs = evidence.templateExercises.map(\.id)
        let presentScheduleCount = try context.fetchCount(FetchDescriptor<ScheduledWorkout>(predicate: #Predicate {
            targetScheduleIDs.contains($0.id)
        }))
        let presentTemplateCount = try context.fetchCount(FetchDescriptor<WorkoutTemplate>(predicate: #Predicate {
            targetTemplateIDs.contains($0.id)
        }))
        let presentItemCount = try context.fetchCount(FetchDescriptor<TemplateExercise>(predicate: #Predicate {
            targetItemIDs.contains($0.id)
        }))
        if presentScheduleCount == evidence.schedules.count,
           presentTemplateCount == evidence.templates.count,
           presentItemCount == evidence.templateExercises.count {
            return .unchanged
        }
        let links = try context.fetch(FetchDescriptor<ProgramWorkoutLink>())
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>())
        let items = try context.fetch(FetchDescriptor<TemplateExercise>())
        let missingSchedules = evidence.schedules.filter { expected in !schedules.contains { $0.id == expected.id } }
        let missingTemplates = evidence.templates.filter { expected in !templates.contains { $0.id == expected.id } }
        let missingItems = evidence.templateExercises.filter { expected in !items.contains { $0.id == expected.id } }
        let count = missingSchedules.count + missingTemplates.count + missingItems.count
        guard count > 0 else { return .unchanged }
        guard !context.hasChanges else { return .deferredPendingChanges }
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let ropes = try context.fetch(FetchDescriptor<JumpRopeEntry>())
        let programs = try context.fetch(FetchDescriptor<FatLossProgram>())
        let revisions = try context.fetch(FetchDescriptor<TrainingProgramRevision>())
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        let targetIDs = Set(evidence.schedules.map(\.id))
        let templateIDs = Set(evidence.templates.map(\.id))
        let itemIDs = Set(evidence.templateExercises.map(\.id))
        guard !sessions.contains(where: { ($0.scheduledWorkoutID.map(targetIDs.contains) ?? false) || ($0.templateID.map(templateIDs.contains) ?? false) }) else {
            throw invalid("历史计划的引用或动作资料与确认范围不同。")
        }
        guard !sessions.contains(where: { $0.status == .inProgress }) else { return .deferredActiveWorkout }
        let availableIDs = Set(schedules.map(\.id)).union(targetIDs)
        guard links.allSatisfy({ availableIDs.contains($0.scheduledWorkoutID) }),
              links.filter({ targetIDs.contains($0.scheduledWorkoutID) }).count == evidence.links.count,
              !ropes.contains(where: { $0.scheduledWorkoutID.map(targetIDs.contains) ?? false }),
              !schedules.contains(where: { templateIDs.contains($0.templateID) && !targetIDs.contains($0.id) }),
              !items.contains(where: { templateIDs.contains($0.templateID) && !itemIDs.contains($0.id) }),
              Set(evidence.templateExercises.map(\.exerciseID)).isSubset(of: Set(exercises.map(\.id))) else {
            throw invalid("历史计划的引用或动作资料与确认范围不同。")
        }
        for expected in evidence.links {
            let matching = links.filter { $0.id == expected.link.id }
            guard matching.count == 1, Link(matching[0]) == expected.link,
                  programs.filter({ $0.id == expected.link.programID }).count == 1,
                  revisions.filter({ $0.id == expected.link.trainingProgramRevisionID && $0.programID == expected.link.programID }).count == 1,
                  let replacement = schedules.first(where: { $0.id == expected.replacementScheduleID }),
                  replacement.statusRaw == ScheduleStatus.completed.rawValue,
                  replacement.plannedDate == expected.link.originalDate,
                  let actual = sessions.first(where: { $0.id == expected.actualSessionID }),
                  actual.scheduledWorkoutID == replacement.id, actual.templateID == replacement.templateID,
                  actual.plannedDate == expected.link.originalDate, actual.statusRaw == WorkoutSessionStatus.completed.rawValue else {
                throw invalid("原计划关联或当天实际训练与确认资料不同。")
            }
        }
        for expected in evidence.schedules {
            let matches = schedules.filter { $0.id == expected.id }
            guard matches.count <= 1, matches.allSatisfy({ Schedule($0) == expected }) else { throw invalid("原日程ID已有不同内容。") }
        }
        for expected in evidence.templates {
            let matches = templates.filter { $0.id == expected.id }
            guard matches.count <= 1, matches.allSatisfy({ Template($0) == expected }) else { throw invalid("原模板ID已有不同内容。") }
        }
        for expected in evidence.templateExercises {
            let matches = items.filter { $0.id == expected.id }
            guard matches.count <= 1, matches.allSatisfy({ Item($0) == expected }) else { throw invalid("原模板动作ID已有不同内容。") }
        }
        let previousAutosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = previousAutosave }
        do {
            missingTemplates.forEach { context.insert($0.makeModel()) }
            missingItems.forEach { context.insert($0.makeModel()) }
            missingSchedules.forEach { context.insert($0.makeModel()) }
            try context.save()
            return .restored(count)
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func invalid(_ message: String) -> NSError {
        NSError(domain: "XFit.ConfirmedProgramPlanRecovery", code: 1,
            userInfo: [NSLocalizedDescriptionKey: message])
    }
    private struct Schedule: Decodable, Equatable {
        let id: UUID
        let templateID: UUID
        let templateName: String
        let plannedDate: Date
        let statusRaw: String
        let createdAt: Date
        let originalPlannedDate: Date?
        let isManuallyScheduled: Bool
        let skipReason: String
        let reminderDate: Date?
        let updatedAt: Date
        let planSnapshotJSON: String?
        let plannedLocalDay: String?
        let plannedTimeZoneIdentifier: String?
        let confirmedDailyImportJSON: String?
        let jumpRopePlanJSON: String?
        init(_ model: ScheduledWorkout) {
            id = model.id
            templateID = model.templateID
            templateName = model.templateName
            plannedDate = model.plannedDate
            statusRaw = model.statusRaw
            createdAt = model.createdAt
            originalPlannedDate = model.originalPlannedDate
            isManuallyScheduled = model.isManuallyScheduled
            skipReason = model.skipReason
            reminderDate = model.reminderDate
            updatedAt = model.updatedAt
            planSnapshotJSON = model.planSnapshotJSON
            plannedLocalDay = model.plannedLocalDay
            plannedTimeZoneIdentifier = model.plannedTimeZoneIdentifier
            confirmedDailyImportJSON = model.confirmedDailyImportJSON
            jumpRopePlanJSON = model.jumpRopePlanJSON
        }
        func makeModel() -> ScheduledWorkout {
            let model = ScheduledWorkout(id: id, templateID: templateID, templateName: templateName, plannedDate: plannedDate)
            model.id = id
            model.templateID = templateID
            model.templateName = templateName
            model.plannedDate = plannedDate
            model.statusRaw = statusRaw
            model.createdAt = createdAt
            model.originalPlannedDate = originalPlannedDate
            model.isManuallyScheduled = isManuallyScheduled
            model.skipReason = skipReason
            model.reminderDate = reminderDate
            model.updatedAt = updatedAt
            model.planSnapshotJSON = planSnapshotJSON
            model.plannedLocalDay = plannedLocalDay
            model.plannedTimeZoneIdentifier = plannedTimeZoneIdentifier
            model.confirmedDailyImportJSON = confirmedDailyImportJSON
            model.jumpRopePlanJSON = jumpRopePlanJSON
            return model
        }
    }
    private struct Template: Decodable, Equatable {
        let id: UUID
        let name: String
        let weekday: Int
        let isActive: Bool
        let createdAt: Date
        let isOneOff: Bool
        let plannedForDate: Date?
        let focusMuscleGroupsRaw: String
        let defaultPlanPatternRaw: String?
        let trainingPreferenceSnapshotJSON: String?
        init(_ model: WorkoutTemplate) {
            id = model.id
            name = model.name
            weekday = model.weekday
            isActive = model.isActive
            createdAt = model.createdAt
            isOneOff = model.isOneOff
            plannedForDate = model.plannedForDate
            focusMuscleGroupsRaw = model.focusMuscleGroupsRaw
            defaultPlanPatternRaw = model.defaultPlanPatternRaw
            trainingPreferenceSnapshotJSON = model.trainingPreferenceSnapshotJSON
        }
        func makeModel() -> WorkoutTemplate {
            let model = WorkoutTemplate(id: id, name: name, weekday: weekday)
            model.id = id
            model.name = name
            model.weekday = weekday
            model.isActive = isActive
            model.createdAt = createdAt
            model.isOneOff = isOneOff
            model.plannedForDate = plannedForDate
            model.focusMuscleGroupsRaw = focusMuscleGroupsRaw
            model.defaultPlanPatternRaw = defaultPlanPatternRaw
            model.trainingPreferenceSnapshotJSON = trainingPreferenceSnapshotJSON
            return model
        }
    }
    private struct Item: Decodable, Equatable {
        let id: UUID
        let templateID: UUID
        let exerciseID: UUID
        let order: Int
        let targetSets: Int
        let minReps: Int
        let maxReps: Int
        let targetWeight: Double
        let restSeconds: Int
        let plannedSetsJSON: String?
        let planPatternRaw: String?
        let patternSourceRaw: String?
        init(_ model: TemplateExercise) {
            id = model.id
            templateID = model.templateID
            exerciseID = model.exerciseID
            order = model.order
            targetSets = model.targetSets
            minReps = model.minReps
            maxReps = model.maxReps
            targetWeight = model.targetWeight
            restSeconds = model.restSeconds
            plannedSetsJSON = model.plannedSetsJSON
            planPatternRaw = model.planPatternRaw
            patternSourceRaw = model.patternSourceRaw
        }
        func makeModel() -> TemplateExercise {
            let model = TemplateExercise(id: id, templateID: templateID, exerciseID: exerciseID, order: order, targetSets: targetSets, minReps: minReps, maxReps: maxReps, targetWeight: targetWeight, restSeconds: restSeconds)
            model.id = id
            model.templateID = templateID
            model.exerciseID = exerciseID
            model.order = order
            model.targetSets = targetSets
            model.minReps = minReps
            model.maxReps = maxReps
            model.targetWeight = targetWeight
            model.restSeconds = restSeconds
            model.plannedSetsJSON = plannedSetsJSON
            model.planPatternRaw = planPatternRaw
            model.patternSourceRaw = patternSourceRaw
            return model
        }
    }
    private struct Link: Decodable, Equatable {
        let id: UUID
        let programID: UUID
        let scheduledWorkoutID: UUID
        let trainingProgramRevisionID: UUID?
        let templateCode: String
        let originalDate: Date
        let createdAt: Date
        init(_ model: ProgramWorkoutLink) {
            id = model.id
            programID = model.programID
            scheduledWorkoutID = model.scheduledWorkoutID
            trainingProgramRevisionID = model.trainingProgramRevisionID
            templateCode = model.templateCode
            originalDate = model.originalDate
            createdAt = model.createdAt
        }
    }
}
