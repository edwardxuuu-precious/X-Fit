import Foundation
import SwiftData

struct ConfirmedDailyPlanExercise: Codable, Equatable {
    var catalogExerciseID: UUID
    var catalogName: String
    var equipment: String
    var volumeUnit: ExerciseVolumeUnit
    var displayName: String
    /// Preserves plates per side, one dumbbell, or an unconfirmed machine display convention.
    var loadGuidance: String
    var notes: String
    var plannedSets: [WorkoutSetPlan]
    /// Optional and omitted when nil, preserving the canonical digest of existing packets.
    var planPattern: SetPlanPattern? = nil
}

struct ConfirmedDailyTrainingPlanPacket: Codable, Equatable {
    var version: Int
    /// Stable source identity, also used as the new schedule identity. Never regenerated on retry.
    var id: UUID
    var localDay: String
    var timeZoneIdentifier: String
    var title: String
    var preferenceRevisionCode: String
    var confirmedAt: Date
    var confirmationReference: String
    var sourceMarkdown: String
    var sourceSHA256: String
    var guidance: String
    var exercises: [ConfirmedDailyPlanExercise]
    /// Opt-in owner confirmation. Omitted for legacy packets so their canonical digest stays unchanged.
    var actualPrefillConfirmationReference: String? = nil
    var replacement: ConfirmedDailyTrainingPlanReplacement? = nil
}

struct ConfirmedDailyTrainingPlanReplacement: Codable, Equatable {
    var scheduleID: UUID
    var packetSHA256: String
}

struct ConfirmedDailyTrainingPlanPreview: Codable, Equatable {
    var packet: ConfirmedDailyTrainingPlanPacket
    var packetSHA256: String
    var destinationFingerprint: String
    var conflicts: [String]
    var newScheduleCount: Int
    var discardedDraftReview: ConfirmedDiscardedDraftReview? = nil
    var discardedDraftConfirmationReference: String? = nil
}

struct ConfirmedDiscardedDraftReview: Codable, Equatable {
    var scheduleID: UUID
    var sessionIDs: [UUID]
    var snapshotCount: Int
    var setCount: Int
    var contentSHA256: String
}

struct ConfirmedDiscardedDraftApproval: Codable, Equatable {
    var review: ConfirmedDiscardedDraftReview
    var confirmationReference: String
}

struct ConfirmedDailyTrainingPlanReadback: Codable, Equatable {
    var packet: ConfirmedDailyTrainingPlanPacket
    var packetSHA256: String
    var schedule: ConfirmedTrainingScheduleReadback
    var discardedDraftApproval: ConfirmedDiscardedDraftApproval? = nil
}

struct ConfirmedDailyTrainingPlanApplyResult: Codable, Equatable {
    var newScheduleCount: Int
    var readback: ConfirmedDailyTrainingPlanReadback
}

private struct ConfirmedDailyTrainingPlanSource: Codable {
    var packet: ConfirmedDailyTrainingPlanPacket
    var packetSHA256: String
    var scheduleIntegritySHA256: String
    var scheduleAdjustmentsJSON: String? = nil
    var discardedDraftApproval: ConfirmedDiscardedDraftApproval? = nil
}

/// A single civil day. Revisions append a plan and retire only the explicitly bound, unstarted predecessor.
@MainActor
enum ConfirmedDailyTrainingPlanService {
    static func preview(_ packet: ConfirmedDailyTrainingPlanPacket, in context: ModelContext) throws -> ConfirmedDailyTrainingPlanPreview {
        try previewInternal(packet, in: context, excludingStagedSiblingIDs: [])
    }

    private static func previewInternal(_ packet: ConfirmedDailyTrainingPlanPacket, in context: ModelContext,
                                        excludingStagedSiblingIDs: Set<UUID>) throws -> ConfirmedDailyTrainingPlanPreview {
        let date = try validate(packet)
        let digest = try ConfirmedTrainingPlanService.digest(packet)
        let preference = try TrainingPreferenceService.current(in: context, on: date)
        var conflicts: [String] = []
        if preference?.revisionCode != packet.preferenceRevisionCode {
            conflicts.append("目标日生效偏好与确认版本不同")
        }
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        for draft in packet.exercises {
            guard let row = catalog.first(where: { $0.id == draft.catalogExerciseID }), !row.isArchived,
                  row.name == draft.catalogName, row.equipment == draft.equipment, row.volumeUnit == draft.volumeUnit else {
                conflicts.append("动作身份、器械或单位已变化：\(draft.catalogName)")
                continue
            }
        }
        let existing = try readback(id: packet.id, in: context)
        if let existing, existing.packetSHA256 != digest {
            conflicts.append("同一来源ID已有不同内容，不能覆盖")
        }
        let packetTimeZone = TimeZone(identifier: packet.timeZoneIdentifier) ?? .current
        let schedules = try context.fetch(FetchDescriptor<ScheduledWorkout>()).filter {
            TrainingScheduleDate.localDay($0, timeZone: packetTimeZone) == packet.localDay
                && !excludingStagedSiblingIDs.contains($0.id)
        }
        let allSessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let ancestors = try replacementAncestors(packet, alreadyApplied: existing != nil,
            schedules: schedules, sessions: allSessions, existingApproval: existing?.discardedDraftApproval, in: context)
        conflicts += ancestors.conflicts
        if let existing, existing.packetSHA256 == digest {
            // A repeat of an already verified import never creates the old date again,
            // even if the owner later moved/edited it or added another plan on that date.
            // The stored seal, complete adjustment chain and replacement ancestry still pass above.
            return ConfirmedDailyTrainingPlanPreview(packet: packet, packetSHA256: digest,
                destinationFingerprint: try ConfirmedTrainingPlanService.digest(existing), conflicts: ancestors.conflicts,
                newScheduleCount: 0, discardedDraftReview: ancestors.review,
                discardedDraftConfirmationReference: existing.discardedDraftApproval?.confirmationReference)
        }
        if schedules.contains(where: { $0.id != existing?.schedule.id && !ancestors.ids.contains($0.id) }) {
            conflicts.append("目标日已有其他日程，不自动覆盖或取消")
        }
        let sessions = allSessions.filter {
            TrainingHistoryDate.localDay($0, timeZone: packetTimeZone) == packet.localDay && $0.status != .discarded
        }
        if sessions.contains(where: { $0.scheduledWorkoutID != existing?.schedule.id || existing == nil }) {
            conflicts.append("目标日已有其他实际训练，不自动覆盖")
        }
        let referencedIDs = Set(packet.exercises.map(\.catalogExerciseID))
        var destination: [[String]] = []
        if let preference {
            destination.append(["preference", preference.id.uuidString, preference.snapshotJSON,
                                String(preference.effectiveAt.timeIntervalSinceReferenceDate)])
        }
        destination += catalog.filter { referencedIDs.contains($0.id) }.map {
            ["exercise", $0.id.uuidString, $0.name, $0.equipment, $0.volumeUnit.rawValue,
             $0.muscleGroup, $0.referenceURL, String($0.isArchived)]
        }.sorted { $0[1] < $1[1] }
        destination += schedules.map {
            ["schedule", $0.id.uuidString, $0.templateID.uuidString, $0.templateName, $0.statusRaw,
             String($0.plannedDate.timeIntervalSinceReferenceDate), $0.plannedLocalDay ?? "",
             $0.plannedTimeZoneIdentifier ?? "", $0.planSnapshotJSON ?? "", $0.confirmedDailyImportJSON ?? "",
             $0.skipReason, $0.reminderDate.map { String($0.timeIntervalSinceReferenceDate) } ?? "",
             String($0.updatedAt.timeIntervalSinceReferenceDate)]
        }.sorted { $0[1] < $1[1] }
        destination += sessions.map {
            ["session", $0.id.uuidString, $0.statusRaw, $0.scheduledWorkoutID?.uuidString ?? "",
             String($0.plannedDate.timeIntervalSinceReferenceDate)]
        }.sorted { $0[1] < $1[1] }
        return ConfirmedDailyTrainingPlanPreview(packet: packet, packetSHA256: digest,
            destinationFingerprint: try ConfirmedTrainingPlanService.digest(destination), conflicts: conflicts,
            newScheduleCount: existing == nil ? 1 : 0, discardedDraftReview: ancestors.review)
    }

    static func apply(expectedPreview: ConfirmedDailyTrainingPlanPreview, in context: ModelContext,
                      commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> ConfirmedDailyTrainingPlanApplyResult {
        try applyInternal(expectedPreview: expectedPreview, in: context, allowStagedChanges: false, commit: commit)
    }

    private static func applyInternal(expectedPreview: ConfirmedDailyTrainingPlanPreview, in context: ModelContext,
                                      allowStagedChanges: Bool, excludingStagedSiblingIDs: Set<UUID> = [],
                                      commit: (ModelContext) throws -> Void) throws -> ConfirmedDailyTrainingPlanApplyResult {
        guard allowStagedChanges || !context.hasChanges else { throw ConfirmedTrainingPlanError.unsavedChanges }
        guard try ConfirmedTrainingPlanService.digest(expectedPreview.packet) == expectedPreview.packetSHA256 else {
            throw ConfirmedTrainingPlanError.changedPreview
        }
        let fresh = try previewInternal(expectedPreview.packet, in: context, excludingStagedSiblingIDs: excludingStagedSiblingIDs)
        if let existing = try readback(id: fresh.packet.id, in: context) {
            guard fresh.conflicts.isEmpty,
                  expectedPreview.discardedDraftReview == existing.discardedDraftApproval?.review,
                  expectedPreview.discardedDraftConfirmationReference == existing.discardedDraftApproval?.confirmationReference else {
                throw ConfirmedTrainingPlanError.changedPreview
            }
            return ConfirmedDailyTrainingPlanApplyResult(newScheduleCount: 0, readback: existing)
        }
        var comparable = expectedPreview
        comparable.discardedDraftConfirmationReference = nil
        guard fresh == comparable else { throw ConfirmedTrainingPlanError.changedPreview }
        var approval: ConfirmedDiscardedDraftApproval?
        if let review = fresh.discardedDraftReview,
           let reference = expectedPreview.discardedDraftConfirmationReference,
           !reference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, reference.count <= 2_000,
           fresh.conflicts == [discardedDraftConflict] {
            approval = ConfirmedDiscardedDraftApproval(review: review, confirmationReference: reference)
        } else {
            guard fresh.conflicts.isEmpty, expectedPreview.discardedDraftConfirmationReference == nil else {
                throw ConfirmedTrainingPlanError.conflict(fresh.conflicts.joined(separator: "；"))
            }
        }
        let packet = fresh.packet
        let date = try validate(packet)
        guard let preference = try TrainingPreferenceService.current(in: context, on: date) else {
            throw ConfirmedTrainingPlanError.conflict("生效偏好缺失")
        }
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: packet.timeZoneIdentifier)!
        let predecessor = try context.fetch(FetchDescriptor<ScheduledWorkout>()).first {
            $0.id == packet.replacement?.scheduleID
        }
        let predecessorState = predecessor.map { ($0.statusRaw, $0.skipReason, $0.reminderDate, $0.updatedAt) }
        let previousAutosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = previousAutosave }
        do {
            if packet.replacement != nil {
                guard let predecessor, predecessor.status == .planned else { throw ConfirmedTrainingPlanError.changedPreview }
                predecessor.status = .skipped
                predecessor.skipReason = replacementReason(successorID: packet.id)
                predecessor.reminderDate = nil
                predecessor.updatedAt = .now
            }
            let template = WorkoutTemplate(name: packet.title, weekday: calendar.component(.weekday, from: date),
                isActive: false, isOneOff: true, plannedForDate: date,
                focusMuscleGroups: Array(Set(catalog.filter { row in packet.exercises.contains { $0.catalogExerciseID == row.id } }.map(\.muscleGroup))).sorted(),
                trainingPreferenceSnapshotJSON: preference.snapshotJSON)
            template.plannedForDate = date
            context.insert(template)
            var frozen: [ScheduledWorkoutExerciseSnapshot] = []
            for (order, draft) in packet.exercises.enumerated() {
                guard let exercise = catalog.first(where: { $0.id == draft.catalogExerciseID }),
                      let first = draft.plannedSets.first else { throw ConfirmedTrainingPlanError.changedPreview }
                let lower = draft.plannedSets.compactMap { $0.prescription?.repsLower }.min()!
                let upper = draft.plannedSets.compactMap { $0.prescription?.repsUpper }.max()!
                let rest = draft.plannedSets.compactMap { $0.prescription?.restUpperSeconds }.max()!
                let item = TemplateExercise(templateID: template.id, exerciseID: exercise.id, order: order,
                    targetSets: draft.plannedSets.count, minReps: lower, maxReps: upper,
                    targetWeight: first.weight, restSeconds: rest, plannedSets: draft.plannedSets,
                    planPattern: draft.planPattern ?? .fixed, patternSource: .exerciseOverride)
                context.insert(item)
                frozen.append(ScheduledWorkoutExerciseSnapshot(id: item.id, exerciseID: exercise.id,
                    exerciseName: draft.displayName, muscleGroup: exercise.muscleGroup, equipment: exercise.equipment,
                    exerciseNotes: draft.loadGuidance + "\n" + draft.notes + "\n" + packet.guidance,
                    referenceURL: exercise.referenceURL, volumeUnit: draft.volumeUnit, order: order,
                    targetSets: draft.plannedSets.count, minReps: lower, maxReps: upper,
                    targetWeight: first.weight, restSeconds: rest, plannedSets: draft.plannedSets,
                    planPattern: draft.planPattern ?? .fixed, patternSource: .exerciseOverride))
            }
            let schedule = ScheduledWorkout(id: packet.id, templateID: template.id, templateName: packet.title,
                plannedDate: date, isManuallyScheduled: true, planSnapshot: frozen)
            schedule.plannedDate = date
            schedule.plannedLocalDay = packet.localDay
            schedule.plannedTimeZoneIdentifier = packet.timeZoneIdentifier
            let record = scheduleRecord(schedule, code: packet.id.uuidString)
            let source = ConfirmedDailyTrainingPlanSource(packet: packet, packetSHA256: fresh.packetSHA256,
                scheduleIntegritySHA256: try ConfirmedTrainingPlanService.digest(record), discardedDraftApproval: approval)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            schedule.confirmedDailyImportJSON = String(decoding: try encoder.encode(source), as: UTF8.self)
            context.insert(schedule)
            guard let staged = try readback(id: packet.id, in: context), staged.schedule == record else {
                throw ConfirmedTrainingPlanError.conflict("保存前完整回读失败")
            }
            try commit(context)
        } catch {
            // SwiftData rollback alone can leave a retained model's property cache mutated.
            // Restore the four owned fields before dropping every staged insertion.
            if let predecessor, let state = predecessorState {
                predecessor.statusRaw = state.0
                predecessor.skipReason = state.1
                predecessor.reminderDate = state.2
                predecessor.updatedAt = state.3
            }
            context.rollback()
            throw error
        }
        guard let stored = try readback(id: packet.id, in: context) else {
            throw ConfirmedTrainingPlanError.conflict("保存后回读缺失，请保留原请求并检查，不重新造ID")
        }
        return ConfirmedDailyTrainingPlanApplyResult(newScheduleCount: 1, readback: stored)
    }

    /// All destinations are preflighted before staging. Replacement is deliberately excluded:
    /// this operation never retires an existing plan or its retained model state.
    static func applyWeek(expectedPreviews: [ConfirmedDailyTrainingPlanPreview], in context: ModelContext,
                          commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> [ConfirmedDailyTrainingPlanReadback] {
        try applyWeekInternal(expectedPreviews: expectedPreviews, in: context, allowSameDayMembers: false, commit: commit)
    }

    private static func applyWeekInternal(expectedPreviews: [ConfirmedDailyTrainingPlanPreview], in context: ModelContext,
                          allowSameDayMembers: Bool, commit: (ModelContext) throws -> Void) throws -> [ConfirmedDailyTrainingPlanReadback] {
        guard !context.hasChanges else { throw ConfirmedTrainingPlanError.unsavedChanges }
        guard !expectedPreviews.isEmpty,
              Set(expectedPreviews.map { $0.packet.id }).count == expectedPreviews.count,
              (allowSameDayMembers || Set(expectedPreviews.map { $0.packet.localDay }).count == expectedPreviews.count),
              expectedPreviews.allSatisfy({ $0.packet.replacement == nil }) else {
            throw ConfirmedTrainingPlanError.invalidPacket("整周请求日期或来源重复，或包含替换日程")
        }
        let verification = ModelContext(context.container)
        let existing = try expectedPreviews.map { try readback(id: $0.packet.id, in: verification) }
        if existing.allSatisfy({ $0 != nil }) {
            return try zip(expectedPreviews, existing).map { preview, stored in
                guard let stored, stored.packetSHA256 == preview.packetSHA256,
                      try ConfirmedTrainingPlanService.digest(preview.packet) == preview.packetSHA256 else {
                    throw ConfirmedTrainingPlanError.changedPreview
                }
                try verifyTemplate(stored, in: verification)
                return stored
            }
        }
        guard existing.allSatisfy({ $0 == nil }) else {
            throw ConfirmedTrainingPlanError.conflict("整周请求只有部分日程存在，请停止并核对原请求")
        }
        for expected in expectedPreviews {
            guard try ConfirmedTrainingPlanService.digest(expected.packet) == expected.packetSHA256,
                  try preview(expected.packet, in: context) == expected, expected.conflicts.isEmpty else {
                throw ConfirmedTrainingPlanError.changedPreview
            }
        }
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            var stagedIDs = Set<UUID>()
            for expected in expectedPreviews {
                _ = try applyInternal(expectedPreview: expected, in: context, allowStagedChanges: true,
                                      excludingStagedSiblingIDs: allowSameDayMembers ? stagedIDs : [], commit: { _ in })
                stagedIDs.insert(expected.packet.id)
            }
            for expected in expectedPreviews {
                guard let staged = try readback(id: expected.packet.id, in: context),
                      staged.packetSHA256 == expected.packetSHA256 else {
                    throw ConfirmedTrainingPlanError.conflict("整周暂存来源不完整")
                }
                try verifyTemplate(staged, in: context)
            }
            try commit(context)
            guard !context.hasChanges else {
                throw ConfirmedTrainingPlanError.conflict("提交未完成，暂存已回滚；请保留原请求")
            }
        } catch {
            context.rollback()
            throw error
        }
        let storedContext = ModelContext(context.container)
        return try expectedPreviews.map { expected in
            guard let stored = try readback(id: expected.packet.id, in: storedContext),
                  stored.packetSHA256 == expected.packetSHA256 else {
                throw ConfirmedTrainingPlanError.conflict("整周保存后回读不完整，请保留原请求并核对")
            }
            try verifyTemplate(stored, in: storedContext)
            return stored
        }
    }

    private static func verifyTemplate(_ stored: ConfirmedDailyTrainingPlanReadback, in context: ModelContext) throws {
        guard let schedule = try context.fetch(FetchDescriptor<ScheduledWorkout>()).first(where: { $0.id == stored.schedule.id }),
              let json = schedule.confirmedDailyImportJSON else {
            throw ConfirmedTrainingPlanError.conflict("日程原确认记录缺失，请核对原请求")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let source = try decoder.decode(ConfirmedDailyTrainingPlanSource.self, from: Data(json.utf8))
        let original = try ConfirmedTrainingPlanService.originalSchedules([stored.schedule],
            adjustmentsJSON: source.scheduleAdjustmentsJSON)[0]
        let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>())
        let items = try context.fetch(FetchDescriptor<TemplateExercise>())
        try verifyTemplateRows(for: stored.schedule, templates: templates, items: items)
        if original.templateID != stored.schedule.templateID {
            try verifyTemplateRows(for: original, templates: templates, items: items)
        }
        guard original.exercises.count == stored.packet.exercises.count else {
            throw ConfirmedTrainingPlanError.conflict("模板动作图缺失或重复，请核对原请求")
        }
        for (order, draft) in stored.packet.exercises.enumerated() {
            guard let frozen = original.exercises.first(where: { $0.order == order }),
                  frozen.exerciseID == draft.catalogExerciseID, frozen.equipment == draft.equipment,
                  frozen.volumeUnit == draft.volumeUnit, frozen.plannedSets == draft.plannedSets,
                  frozen.planPattern == (draft.planPattern ?? .fixed) else {
                throw ConfirmedTrainingPlanError.conflict("模板与逐组处方不一致：\(draft.catalogName)")
            }
        }
    }

    private static func verifyTemplateRows(for record: ConfirmedTrainingScheduleReadback,
                                           templates: [WorkoutTemplate], items: [TemplateExercise]) throws {
        let matchingTemplates = templates.filter { $0.id == record.templateID }
        let rows = items.filter { $0.templateID == record.templateID }
        guard matchingTemplates.count == 1, matchingTemplates.first?.name == record.title,
              rows.count == record.exercises.count, Set(rows.map(\.order)).count == rows.count else {
            throw ConfirmedTrainingPlanError.conflict("模板动作图缺失或重复，请核对原请求")
        }
        for frozen in record.exercises {
            guard let item = rows.first(where: { $0.order == frozen.order }),
                  item.id == frozen.id, item.exerciseID == frozen.exerciseID,
                  item.plannedSets == frozen.plannedSets, item.planPattern == frozen.planPattern,
                  item.targetSets == frozen.targetSets, item.minReps == frozen.minReps, item.maxReps == frozen.maxReps,
                  item.targetWeight == frozen.targetWeight, item.restSeconds == frozen.restSeconds,
                  item.patternSource == frozen.patternSource else {
                throw ConfirmedTrainingPlanError.conflict("模板与逐组处方不一致：\(frozen.exerciseName)")
            }
        }
    }

    static func readback(id: UUID, in context: ModelContext) throws -> ConfirmedDailyTrainingPlanReadback? {
        let matches = try context.fetch(FetchDescriptor<ScheduledWorkout>()).filter { $0.id == id }
        guard !matches.isEmpty else { return nil }
        guard matches.count == 1, let schedule = matches.first, let json = schedule.confirmedDailyImportJSON else {
            throw ConfirmedTrainingPlanError.conflict("来源ID已被其他日程占用")
        }
        return try validateFrozenSource(sourceJSON: json, schedule: scheduleRecord(schedule, code: id.uuidString))
    }

    static func validateFrozenSource(sourceJSON: String, schedule record: ConfirmedTrainingScheduleReadback) throws -> ConfirmedDailyTrainingPlanReadback {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let source: ConfirmedDailyTrainingPlanSource
        do { source = try decoder.decode(ConfirmedDailyTrainingPlanSource.self, from: Data(sourceJSON.utf8)) }
        catch { throw ConfirmedTrainingPlanError.conflict("单日确认来源损坏") }
        let date = try validate(source.packet)
        let original = try ConfirmedTrainingPlanService.originalSchedules([record],
            adjustmentsJSON: source.scheduleAdjustmentsJSON)[0]
        guard source.packet.id == record.id, try ConfirmedTrainingPlanService.digest(source.packet) == source.packetSHA256,
              try ConfirmedTrainingPlanService.digest(original) == source.scheduleIntegritySHA256,
              original.localDay == source.packet.localDay,
              original.timeZoneIdentifier == source.packet.timeZoneIdentifier,
              original.plannedDate == date, original.title == source.packet.title,
              original.exercises.count == source.packet.exercises.count else {
            throw ConfirmedTrainingPlanError.conflict("单日日程日期、处方或来源已变化")
        }
        if let approval = source.discardedDraftApproval {
            guard approval.review.scheduleID == source.packet.replacement?.scheduleID,
                  !approval.confirmationReference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !approval.review.sessionIDs.isEmpty,
                  Set(approval.review.sessionIDs).count == approval.review.sessionIDs.count,
                  approval.review.contentSHA256.count == 64 else {
                throw ConfirmedTrainingPlanError.conflict("空白已丢弃草稿的确认来源已变化")
            }
        }
        return ConfirmedDailyTrainingPlanReadback(packet: source.packet, packetSHA256: source.packetSHA256, schedule: record,
            discardedDraftApproval: source.discardedDraftApproval)
    }

    static func appendScheduleAdjustment(_ schedule: ScheduledWorkout, before: ConfirmedTrainingScheduleReadback,
                                         kind: String) throws {
        guard let json = schedule.confirmedDailyImportJSON else { return }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        var source = try decoder.decode(ConfirmedDailyTrainingPlanSource.self, from: Data(json.utf8))
        source.scheduleAdjustmentsJSON = try ConfirmedTrainingPlanService.addingAdjustment(kind: kind, before: before,
            after: scheduleRecord(schedule, code: before.code), to: source.scheduleAdjustmentsJSON)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        schedule.confirmedDailyImportJSON = String(decoding: try encoder.encode(source), as: UTF8.self)
    }

    static func recordedScheduleAdjustments(for schedule: ScheduledWorkout) throws -> [ConfirmedScheduleAdjustment] {
        guard let json = schedule.confirmedDailyImportJSON else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let source = try decoder.decode(ConfirmedDailyTrainingPlanSource.self, from: Data(json.utf8))
        guard let adjustmentsJSON = source.scheduleAdjustmentsJSON else { return [] }
        return try decoder.decode([ConfirmedScheduleAdjustment].self, from: Data(adjustmentsJSON.utf8))
    }

    private final class ReplacementEdgeCacheBox: NSObject, @unchecked Sendable {
        let predecessorID: UUID?
        init(_ predecessorID: UUID?) { self.predecessorID = predecessorID }
    }

    private nonisolated(unsafe) static let importedReplacementCache: NSCache<NSString, ReplacementEdgeCacheBox> = {
        let cache = NSCache<NSString, ReplacementEdgeCacheBox>()
        cache.countLimit = 512
        return cache
    }()

    private nonisolated(unsafe) static let ownerReplacementCache: NSCache<NSString, ReplacementEdgeCacheBox> = {
        let cache = NSCache<NSString, ReplacementEdgeCacheBox>()
        cache.countLimit = 512
        return cache
    }()

    private nonisolated static func importedPredecessorID(for json: String) -> UUID? {
        let key = json as NSString
        if let cached = importedReplacementCache.object(forKey: key) {
            return cached.predecessorID
        }
        guard json.range(of: "\"replacement\"", options: .literal) != nil else {
            importedReplacementCache.setObject(ReplacementEdgeCacheBox(nil), forKey: key)
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let predecessor = (try? decoder.decode(ConfirmedDailyTrainingPlanSource.self, from: Data(json.utf8)))?
            .packet.replacement?.scheduleID
        importedReplacementCache.setObject(ReplacementEdgeCacheBox(predecessor), forKey: key)
        return predecessor
    }

    private nonisolated static func importedReplacementEdges(in schedules: [ScheduledWorkout]) -> [(successor: UUID, predecessor: UUID)] {
        schedules.compactMap { row in
            guard let json = row.confirmedDailyImportJSON,
                  let predecessor = importedPredecessorID(for: json) else { return nil }
            return (row.id, predecessor)
        }
    }

    private nonisolated static func ownerReplacementEdges(in schedules: [ScheduledWorkout]) -> [(successor: UUID, predecessor: UUID)] {
        schedules.compactMap { row in
            guard let json = row.ownerPlanReplacementJSON else { return nil }
            let key = json as NSString
            if let cached = ownerReplacementCache.object(forKey: key) {
                return cached.predecessorID.map { (row.id, $0) }
            }
            let predecessor = (try? OwnerScheduleReplacement.decode(json))?.predecessorID
            ownerReplacementCache.setObject(ReplacementEdgeCacheBox(predecessor), forKey: key)
            return predecessor.map { (row.id, $0) }
        }
    }

    nonisolated static func supersededScheduleIDs(in schedules: [ScheduledWorkout]) -> Set<UUID> {
        Set((importedReplacementEdges(in: schedules) + ownerReplacementEdges(in: schedules)).map(\.predecessor))
    }

    nonisolated static func protectedReplacementScheduleIDs(in schedules: [ScheduledWorkout]) -> Set<UUID> {
        Set((importedReplacementEdges(in: schedules) + ownerReplacementEdges(in: schedules))
            .flatMap { [$0.predecessor, $0.successor] })
    }

    static func validatedOwnerReplacements(in schedules: [ScheduledWorkout]) throws -> [UUID: UUID] {
        let revisions = schedules.filter { $0.ownerPlanReplacementJSON != nil }
        guard !revisions.isEmpty else { return [:] }
        let byID = Dictionary(grouping: schedules, by: \.id)
        let imported = importedReplacementEdges(in: schedules)
        let importedAncestors = Set(imported.map(\.predecessor))
        var owners: [UUID: UUID] = [:]
        var retired = Set<UUID>()
        for successor in revisions {
            guard let json = successor.ownerPlanReplacementJSON,
                  let edge = try? OwnerScheduleReplacement.decode(json),
                  edge.predecessorID != successor.id,
                  byID[successor.id]?.count == 1, let matches = byID[edge.predecessorID], matches.count == 1,
                  let predecessor = matches.first, predecessor.statusRaw == ScheduleStatus.skipped.rawValue,
                  predecessor.skipReason == OwnerScheduleReplacement.archiveReason(successorID: successor.id),
                  predecessor.plannedLocalDay.map({ $0 == edge.localDay }) ?? true,
                  TrainingLocalDate.date(edge.localDay) != nil,
                  successor.confirmedDailyImportJSON == nil,
                  try OwnerScheduleReplacement.digest(predecessor) == edge.predecessorDigest,
                  !importedAncestors.contains(edge.predecessorID), retired.insert(edge.predecessorID).inserted else {
                throw ConfirmedTrainingPlanError.conflict("训练计划修订链不完整")
            }
            owners[successor.id] = edge.predecessorID
        }
        let combined = owners.merging(Dictionary(imported.map { ($0.successor, $0.predecessor) },
            uniquingKeysWith: { first, _ in first })) { owner, _ in owner }
        for child in owners.keys {
            var seen: Set<UUID> = [child]
            var cursor: UUID? = child
            while let current = cursor, let parent = combined[current] {
                guard seen.insert(parent).inserted else {
                    throw ConfirmedTrainingPlanError.conflict("训练计划修订链存在循环")
                }
                cursor = parent
            }
        }
        return owners
    }

    static func allowingOwnerReplacementDescendants(of original: Set<UUID>,
                                                     in schedules: [ScheduledWorkout]) throws -> Set<UUID> {
        let owners = try validatedOwnerReplacements(in: schedules)
        return original.union(owners.keys.filter { child in
            var cursor = owners[child]
            while let ancestor = cursor {
                if original.contains(ancestor) { return true }
                cursor = owners[ancestor]
            }
            return false
        })
    }

    static func isSuperseded(_ id: UUID, in context: ModelContext) throws -> Bool {
        supersededScheduleIDs(in: try context.fetch(FetchDescriptor<ScheduledWorkout>())).contains(id)
    }

    private static func scheduleRecord(_ schedule: ScheduledWorkout, code: String) -> ConfirmedTrainingScheduleReadback {
        ConfirmedTrainingScheduleReadback(id: schedule.id, code: code, templateID: schedule.templateID,
            title: schedule.templateName, localDay: schedule.plannedLocalDay ?? "",
            timeZoneIdentifier: schedule.plannedTimeZoneIdentifier ?? "", plannedDate: schedule.plannedDate,
            exercises: schedule.planSnapshot)
    }

    private static func replacementReason(successorID: UUID) -> String {
        "已由确认修订 \(successorID.uuidString) 替代；原处方保留"
    }

    private static let discardedDraftConflict = "待修订日程已有实际训练或草稿，不能替换"

    private static func replacementAncestors(_ packet: ConfirmedDailyTrainingPlanPacket, alreadyApplied: Bool,
        schedules: [ScheduledWorkout], sessions: [WorkoutSession], existingApproval: ConfirmedDiscardedDraftApproval?,
        in context: ModelContext
    ) throws -> (ids: Set<UUID>, conflicts: [String], review: ConfirmedDiscardedDraftReview?) {
        var ids: Set<UUID> = [packet.id]
        var link = packet.replacement
        var successorID = packet.id
        var isImmediate = true
        var conflicts: [String] = []
        var edgeApproval = existingApproval
        var immediateReview: ConfirmedDiscardedDraftReview?
        while let previous = link {
            guard ids.insert(previous.scheduleID).inserted,
                  let row = schedules.first(where: { $0.id == previous.scheduleID }),
                  let source = try readback(id: previous.scheduleID, in: context),
                  source.packetSHA256 == previous.packetSHA256,
                  source.packet.localDay == packet.localDay,
                  source.packet.timeZoneIdentifier == packet.timeZoneIdentifier else {
                conflicts.append("待修订日程的来源、日期或绑定摘要已变化")
                break
            }
            let mayRetire = isImmediate && !alreadyApplied
            if mayRetire ? row.status != .planned :
                (row.status != .skipped || row.skipReason != replacementReason(successorID: successorID)) {
                conflicts.append("仅可修订未开始的指定日程，旧修订链须完整保留")
            }
            let linked = sessions.filter { $0.scheduledWorkoutID == row.id }
            if !linked.isEmpty || edgeApproval != nil {
                let review = try discardedDraftReview(row, source: source, sessions: linked, in: context)
                if let approved = edgeApproval, approved.review == review,
                   !approved.confirmationReference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if isImmediate { immediateReview = review }
                } else {
                    conflicts.append(discardedDraftConflict)
                    if isImmediate && !alreadyApplied { immediateReview = review }
                }
            }
            successorID = row.id
            link = source.packet.replacement
            edgeApproval = source.discardedDraftApproval
            isImmediate = false
        }
        return (ids, conflicts, immediateReview)
    }

    private static func discardedDraftReview(_ schedule: ScheduledWorkout, source: ConfirmedDailyTrainingPlanReadback,
                                             sessions: [WorkoutSession],
                                             in context: ModelContext) throws -> ConfirmedDiscardedDraftReview? {
        let plans = schedule.planSnapshot
        guard !sessions.isEmpty, !plans.isEmpty,
              Set(sessions.map(\.id)).count == sessions.count,
              Set(plans.map(\.order)).count == plans.count,
              try !context.fetch(FetchDescriptor<JumpRopeEntry>()).contains(where: { $0.scheduledWorkoutID == schedule.id }) else { return nil }
        let sessionIDs = Set(sessions.map(\.id))
        let snapshots = try context.fetch(FetchDescriptor<SessionExercise>()).filter { sessionIDs.contains($0.sessionID) }
        let snapshotIDs = Set(snapshots.map(\.id))
        let logs = try context.fetch(FetchDescriptor<SetLog>()).filter {
            sessionIDs.contains($0.sessionID) || snapshotIDs.contains($0.sessionExerciseID)
        }
        guard snapshotIDs.count == snapshots.count, Set(logs.map(\.id)).count == logs.count else { return nil }
        let sides = Set(MeasurementSide.allCases.map(\.rawValue))
        for session in sessions {
            guard session.statusRaw == WorkoutSessionStatus.discarded.rawValue,
                  session.templateID == schedule.templateID, session.templateName == schedule.templateName,
                  session.trainingLocalDay == TrainingScheduleDate.localDay(schedule),
                  session.trainingTimeZoneIdentifier == schedule.plannedTimeZoneIdentifier,
                  session.notes.isEmpty, session.restEndDate == nil, session.cardioResistanceLevel == nil,
                  let discardedAt = session.completedAt, discardedAt >= session.startedAt else { return nil }
            let items = snapshots.filter { $0.sessionID == session.id }
            guard items.count == plans.count, Set(items.map(\.order)) == Set(plans.map(\.order)) else { return nil }
            for item in items {
                guard let plan = plans.first(where: { $0.order == item.order }),
                      let identity = source.packet.exercises.first(where: { $0.catalogExerciseID == plan.exerciseID }),
                      item.exerciseID == plan.exerciseID, item.exerciseName == identity.catalogName,
                      item.targetSets == plan.targetSets, item.minReps == plan.minReps, item.maxReps == plan.maxReps,
                      item.targetWeight == plan.targetWeight, item.restSeconds == plan.restSeconds,
                      item.muscleGroup == plan.muscleGroup, item.exerciseNotes == plan.exerciseNotes,
                      item.referenceURL == plan.referenceURL, item.volumeUnitRaw == plan.volumeUnit.rawValue,
                      item.equipmentSnapshot == plan.equipment, item.plannedSets == plan.plannedSets,
                      item.hasManuallyReducedSets != true, item.performanceNotes.isEmpty, item.feelingRaw == nil, item.exerciseCompletedAt == nil,
                      item.exerciseStartedAt == nil || (item.order == plans.map(\.order).min() && item.exerciseStartedAt == session.startedAt) else { return nil }
                let sets = logs.filter { $0.sessionExerciseID == item.id }
                guard !plan.plannedSets.isEmpty, sets.count == plan.plannedSets.count,
                      Set(sets.map(\.setNumber)) == Set(1...plan.plannedSets.count) else { return nil }
                for set in sets {
                    let target = plan.plannedSets[set.setNumber - 1]
                    guard set.reductionOrder == nil, set.sessionID == session.id, set.exerciseID == item.exerciseID,
                          set.targetWeight == target.weight, set.targetReps == target.reps,
                          set.targetWeightSideRaw == target.weightSide.rawValue, set.targetRepsSideRaw == target.repsSide.rawValue,
                          sides.contains(set.targetWeightSideRaw ?? ""), sides.contains(set.targetRepsSideRaw ?? ""),
                          set.actualWeightSideRaw == set.targetWeightSideRaw, set.actualRepsSideRaw == set.targetRepsSideRaw,
                          !set.isCompleted, !set.isWarmup, set.actualWeightIsBlank == true,
                          set.actualEntrySourceRaw == WorkoutActualEntrySource.blank.rawValue,
                          set.actualWeight == 0, set.actualReps == 0, set.rir == nil,
                          set.startedAt == nil, set.completedAt == nil, set.restStartedAt == nil,
                          set.restEndedAt == nil, set.restDurationSeconds == nil, set.sourceHistorySetID == nil else { return nil }
                }
            }
        }
        guard logs.allSatisfy({ snapshotIDs.contains($0.sessionExerciseID) }) else { return nil }
        let graph = [
            "sessions": sessions.sorted { $0.id.uuidString < $1.id.uuidString }.map(sessionFields),
            "snapshots": snapshots.sorted { $0.id.uuidString < $1.id.uuidString }.map(snapshotFields),
            "sets": logs.sorted { $0.id.uuidString < $1.id.uuidString }.map(setFields)
        ]
        return ConfirmedDiscardedDraftReview(scheduleID: schedule.id,
            sessionIDs: sessions.map(\.id).sorted { $0.uuidString < $1.uuidString },
            snapshotCount: snapshots.count, setCount: logs.count,
            contentSHA256: try ConfirmedTrainingPlanService.digest(graph))
    }

    private static func timestamp(_ value: Date?) -> String? {
        value.map { String($0.timeIntervalSinceReferenceDate.bitPattern) }
    }

    private static func sessionFields(_ s: WorkoutSession) -> [String: String?] {
        ["id": s.id.uuidString, "scheduledWorkoutID": s.scheduledWorkoutID?.uuidString, "templateID": s.templateID?.uuidString,
         "templateName": s.templateName, "plannedDate": timestamp(s.plannedDate), "trainingLocalDay": s.trainingLocalDay,
         "trainingTimeZoneIdentifier": s.trainingTimeZoneIdentifier, "startedAt": timestamp(s.startedAt),
         "startTimeKnownRaw": s.startTimeKnownRaw.map(String.init), "completedAt": timestamp(s.completedAt),
         "statusRaw": s.statusRaw, "notes": s.notes, "restEndDate": timestamp(s.restEndDate), "restModeRaw": s.restModeRaw,
         "importIdentifier": s.importIdentifier, "defaultPlanPatternRaw": s.defaultPlanPatternRaw,
         "cardioResistanceLevel": s.cardioResistanceLevel.map { String($0.bitPattern) }]
    }

    private static func snapshotFields(_ s: SessionExercise) -> [String: String?] {
        ["id": s.id.uuidString, "sessionID": s.sessionID.uuidString, "exerciseID": s.exerciseID.uuidString,
         "exerciseName": s.exerciseName, "order": String(s.order), "targetSets": String(s.targetSets),
         "minReps": String(s.minReps), "maxReps": String(s.maxReps), "targetWeight": String(s.targetWeight.bitPattern),
         "restSeconds": String(s.restSeconds), "muscleGroup": s.muscleGroup, "exerciseNotes": s.exerciseNotes,
         "referenceURL": s.referenceURL, "volumeUnitRaw": s.volumeUnitRaw, "performanceNotes": s.performanceNotes,
         "plannedSetsJSON": s.plannedSetsJSON, "planPatternRaw": s.planPatternRaw, "patternSourceRaw": s.patternSourceRaw,
         "feelingRaw": s.feelingRaw, "exerciseStartedAt": timestamp(s.exerciseStartedAt), "exerciseCompletedAt": timestamp(s.exerciseCompletedAt),
         "bodyWeightKgSnapshot": s.bodyWeightKgSnapshot.map { String($0.bitPattern) },
         "bodyWeightSnapshotSourceDate": timestamp(s.bodyWeightSnapshotSourceDate), "equipmentSnapshot": s.equipmentSnapshot]
    }

    private static func setFields(_ s: SetLog) -> [String: String?] {
        ["id": s.id.uuidString, "sessionID": s.sessionID.uuidString, "sessionExerciseID": s.sessionExerciseID.uuidString,
         "exerciseID": s.exerciseID.uuidString, "setNumber": String(s.setNumber), "targetWeight": String(s.targetWeight.bitPattern),
         "targetReps": String(s.targetReps), "actualWeight": String(s.actualWeight.bitPattern), "actualReps": String(s.actualReps),
         "rir": s.rir.map(String.init), "isWarmup": String(s.isWarmup), "isCompleted": String(s.isCompleted),
         "startedAt": timestamp(s.startedAt), "completedAt": timestamp(s.completedAt), "restStartedAt": timestamp(s.restStartedAt),
         "restEndedAt": timestamp(s.restEndedAt), "restDurationSeconds": s.restDurationSeconds.map(String.init),
         "targetWeightSideRaw": s.targetWeightSideRaw, "targetRepsSideRaw": s.targetRepsSideRaw,
         "actualWeightSideRaw": s.actualWeightSideRaw, "actualRepsSideRaw": s.actualRepsSideRaw,
         "actualEntrySourceRaw": s.actualEntrySourceRaw, "sourceHistorySetID": s.sourceHistorySetID?.uuidString,
         "actualWeightIsBlank": s.actualWeightIsBlank.map(String.init)]
    }

    private static func validate(_ packet: ConfirmedDailyTrainingPlanPacket) throws -> Date {
        let prefill = packet.actualPrefillConfirmationReference != nil
        if let reference = packet.actualPrefillConfirmationReference {
            guard !reference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  reference.utf8.count <= 4096 else {
                throw ConfirmedTrainingPlanError.invalidPacket("建议预填需要本人明确确认")
            }
        }
        if let replacement = packet.replacement {
            guard replacement.scheduleID != packet.id,
                  replacement.packetSHA256.count == 64,
                  replacement.packetSHA256.allSatisfy({ $0.isHexDigit }) else {
                throw ConfirmedTrainingPlanError.invalidPacket("修订必须绑定不同的原日程与完整来源摘要")
            }
        }
        guard packet.version == 1, let zone = TimeZone(identifier: packet.timeZoneIdentifier),
              let date = MealLocalDay.date(packet.localDay, timeZone: zone),
              !packet.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, packet.title.utf8.count <= 512,
              !packet.preferenceRevisionCode.isEmpty, !packet.confirmationReference.isEmpty,
              packet.confirmationReference.utf8.count <= 4096, packet.confirmedAt <= .now,
              !packet.sourceMarkdown.isEmpty, packet.sourceMarkdown.utf8.count <= 1_048_576,
              packet.sourceSHA256 == ConfirmedTrainingPlanService.digest(Data(packet.sourceMarkdown.utf8)),
              !packet.guidance.isEmpty, packet.guidance.utf8.count <= 16_384,
              (1...24).contains(packet.exercises.count),
              Set(packet.exercises.map(\.catalogExerciseID)).count == packet.exercises.count,
              packet.exercises.reduce(0, { $0 + $1.plannedSets.count }) <= 120 else {
            throw ConfirmedTrainingPlanError.invalidPacket("单日日期、来源确认或动作数量无效")
        }
        var setIDs = Set<UUID>()
        for draft in packet.exercises {
            if prefill {
                let instructions = draft.loadGuidance + draft.notes + packet.guidance
                guard draft.volumeUnit == .kilogram,
                      !instructions.contains("重量待当天热身确定"), !instructions.contains("重量留空") else {
                    throw ConfirmedTrainingPlanError.invalidPacket("建议预填仅用于口径明确的抗阻计划，不能含留空指令")
                }
            }
            guard !draft.catalogName.isEmpty, !draft.equipment.isEmpty, !draft.displayName.isEmpty,
                  draft.displayName.utf8.count <= 512, !draft.loadGuidance.isEmpty,
                  draft.loadGuidance.utf8.count <= 4096, draft.notes.utf8.count <= 16_384,
                  (1...20).contains(draft.plannedSets.count), draft.plannedSets.allSatisfy({ plan in
                      guard let target = plan.prescription else { return false }
                      return target.isValid && !target.label.isEmpty && target.label.utf8.count <= 1024 &&
                          (target.effortCue?.utf8.count ?? 0) <= 4096 && plan.weight.isFinite && (0...10_000).contains(plan.weight) &&
                          (draft.volumeUnit.recordsNumericLoad || plan.weight == 0) &&
                          (prefill ? (target.repsLower...target.repsUpper).contains(plan.reps)
                                   : plan.reps == target.repsLower) &&
                          (prefill ? (plan.actualDefaultPolicy == .plan && plan.weight > 0 &&
                                      plan.weightSide != .unknown && plan.repsSide != .unknown) : plan.actualDefaultPolicy == .blank) &&
                          setIDs.insert(plan.id).inserted
                  }) else {
                throw ConfirmedTrainingPlanError.invalidPacket("\(draft.displayName)需完整的逐组目标、负重口径及实际留空策略")
            }
        }
        return date
    }
}
