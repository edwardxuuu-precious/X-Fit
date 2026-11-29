import Foundation
import XCTest
@testable import FitnessApp

@MainActor
final class CoachWeekFlowTests: XCTestCase {
    private func draft(revision: Int = 1) -> CoachWeekDraft {
        let input = CoachWeekInput(startDay: "2026-11-30", timeZone: "Asia/Shanghai",
            methodVersion: Coach32Planner.methodVersion, personalRuleVersion: CoachWeekService.personalRuleVersion,
            preferences: [], exception: nil, catalog: [], history: [], existing: [], recovery: [], unknowns: [])
        return CoachWeekDraft(id: UUID(), rootID: UUID(), revision: revision, createdAt: Date(timeIntervalSince1970: 1_795_000_000),
            sourceFingerprint: "isolated-flow-test", input: input, days: [], edits: [], ruleCandidates: [])
    }

    private func request() -> CoachWeekConfirmation {
        CoachWeekConfirmation(id: UUID(), draft: draft(), confirmedAt: Date(timeIntervalSince1970: 1_795_000_001),
            members: [], ropes: [], dayDigests: [:], requestDigest: "isolated-request-storage-test")
    }

    func testEditingCreatesPreviewAndInvalidatesPriorConsent() {
        let original = draft()
        let reviewed = CoachWeekReview(draft: original, reviewedAllDays: true, reviewedBodyReports: true)
        XCTAssertTrue(reviewed.permitsSubmission(of: original.id, needsBodyReview: true))
        let revision = draft(revision: 2)
        XCTAssertFalse(reviewed.permitsSubmission(of: revision.id, needsBodyReview: false))
        var flow = CoachWeekFlow.finalReview(reviewed)
        flow.showRevision(revision)
        guard case .preview(let displayed) = flow else { return XCTFail("New versions require preview and review again") }
        XCTAssertEqual(displayed.id, revision.id)
        XCTAssertTrue(flow.allowsEditing)
        XCTAssertFalse(CoachWeekFlow.saved(request()).allowsEditing)
        XCTAssertFalse(CoachWeekFlow.checkingOriginalRequest(.unreadable("corrupt")).allowsEditing)
    }

    func testPartialEmptyPrescriptionRemainsUnknownInSummary() {
        let working = WorkoutSetPlan(weight: 0, reps: 8,
            prescription: WorkoutSetPrescription(label: "工作组", repsLower: 8, repsUpper: 8,
                rirLower: 1, rirUpper: 2, restLowerSeconds: 60, restUpperSeconds: 90, effortCue: "fixture"))
        let summary = CoachWeekDayPresentation.dose(sets: [Array(repeating: working, count: 4), []], movementCount: 2)
        XCTAssertEqual(summary, "2 动作 · 已知4工作组 · 1动作组数待核")
        XCTAssertEqual(CoachWeekDayPresentation.dose(sets: [Array(repeating: working, count: 4)], movementCount: 1), "1 动作 · 4 工作组")
    }

    func testOverviewCountsUniqueActiveSchedulesAndRequiresKnownFrequency() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let start = try XCTUnwrap(TrainingLocalDate.date("2026-11-30", timeZone: zone))
        let days = CoachWeekService.dateKeys(start: start, zone: zone)
        var preference = TrainingPreferenceSnapshot.weekdayFocused
        preference.strengthDaysPerWeek = 3
        preference.totalCardioSessionsPerWeek = 2
        let preferences = Array(repeating: preference, count: days.count)

        func schedule(_ day: String, status: ScheduleStatus = .planned,
                      snapshot: [ScheduledWorkoutExerciseSnapshot] = []) throws -> ScheduledWorkout {
            let row = ScheduledWorkout(templateID: UUID(), templateName: "已安排课程",
                plannedDate: try XCTUnwrap(TrainingLocalDate.date(day, timeZone: zone)),
                status: status, planSnapshot: snapshot)
            row.plannedLocalDay = day
            row.plannedTimeZoneIdentifier = zone.identifier
            return row
        }
        let lift = ScheduledWorkoutExerciseSnapshot(exerciseID: UUID(), exerciseName: "器械坐姿推胸",
            muscleGroup: "胸部", equipment: "器械", exerciseNotes: "", referenceURL: "",
            volumeUnit: .kilogram, order: 0, targetSets: 1, minReps: 8, maxReps: 8, targetWeight: 20,
            restSeconds: 60, plannedSets: [WorkoutSetPlan(weight: 20, reps: 8)], planPattern: .fixed, patternSource: .exerciseOverride)
        let first = try schedule(days[0], status: .completed, snapshot: [lift])
        let second = try schedule(days[2], status: .inProgress, snapshot: [lift])
        let third = try schedule(days[4], snapshot: [lift])
        let rope = try schedule(days[1])
        rope.jumpRopePlan = JumpRopeMenuPlan(targetCount: nil, activeSeconds: 450, elapsedSeconds: 900, notes: "")
        let otherRope = try schedule(days[3])
        otherRope.jumpRopePlan = rope.jumpRopePlan
        let skipped = try schedule(days[5], status: .skipped, snapshot: [lift])
        let unknown = try schedule(days[6])
        let malformedStatus = try schedule(days[6], snapshot: [lift])
        malformedStatus.statusRaw = "invalid"
        let nextWeek = try schedule("2026-12-07", snapshot: [lift])
        let schedules = [first, first, second, third, rope, otherRope, skipped, unknown, malformedStatus, nextWeek]

        func overview(_ rows: [ScheduledWorkout], _ settings: [TrainingPreferenceSnapshot] = preferences) -> CoachWeekScheduledOverview? {
            CoachWeekScheduledOverview(days: days, preferences: settings, schedules: rows, timeZone: zone)
        }

        XCTAssertEqual(overview(schedules)?.days, days)
        XCTAssertEqual(overview(schedules)?.retainedCount, 6)
        XCTAssertNil(overview(schedules.filter { $0.id != third.id }))
        var legacy = preference
        legacy.totalCardioSessionsPerWeek = nil
        XCTAssertNil(overview(schedules, Array(repeating: legacy, count: 7)))
        XCTAssertNil(overview(schedules, Array(preferences.dropLast()) + [legacy]))

        let edge = OwnerScheduleReplacement(predecessorID: third.id, localDay: days[4],
            predecessorDigest: try OwnerScheduleReplacement.digest(third))
        nextWeek.ownerPlanReplacementJSON = try XCTUnwrap(String(data: JSONEncoder().encode(edge), encoding: .utf8))
        XCTAssertNil(overview(schedules))
        XCTAssertEqual(first.statusRaw, ScheduleStatus.completed.rawValue)
        XCTAssertEqual(first.planSnapshot, [lift])
    }

    func testIssueProjectionMergesOnlyAnUnknownSavedCourseOnItsDefaultGoalDay() throws {
        let original = draft()
        let zone = try XCTUnwrap(TimeZone(identifier: original.input.timeZone))
        let start = try XCTUnwrap(TrainingLocalDate.date(original.input.startDay, timeZone: zone))
        let goals = CoachWeekService.defaultGoals(start: start, zone: zone, ruleMethod: original.input.methodVersion)
        let strengths = goals.filter { $0.kind == .strength }
        let matched = strengths[0]
        let ambiguous = strengths[1]
        let missing = strengths[2]
        func savedCourse(on day: String) -> CoachWeekExisting {
            CoachWeekExisting(id: UUID(), localDay: day, title: "已安排", status: "planned", source: "日程",
                frozenExercises: [CoachWeekFrozenExercise(exerciseID: UUID(), name: "推胸", muscle: "胸部",
                    equipment: "器械", roles: ["水平推"], plannedSets: [])])
        }
        let blockers = [CoachWeekService.unknownPreservedFocusIssue, "恢复待处理", "恢复待处理"]
        let days = goals.map { goal in
            var day = CoachWeekDay(localDay: goal.localDay, kind: .rest, title: "保留安排", focus: "",
                movements: [], cardio: nil, estimatedSeconds: 0, rationale: [], blockers: [], existing: [])
            if goal == matched || goal == ambiguous {
                day.kind = .preserved
                day.blockers = blockers
                day.existing = [savedCourse(on: day.localDay)]
                if goal == ambiguous { day.existing.append(savedCourse(on: day.localDay)) }
            } else if goal == missing {
                day.kind = .missing
            }
            return day
        }
        let weekly = strengths.map { CoachWeekService.defaultFocusShortfall($0.focus, ruleMethod: original.input.methodVersion) }
            + ["力量目标3次，当前可核对2次。", "腹部覆盖待处理"]
        let preview = CoachWeekDraft(id: original.id, rootID: original.rootID, revision: 1, createdAt: original.createdAt,
            sourceFingerprint: original.sourceFingerprint, input: original.input, days: days,
            edits: [], ruleCandidates: [], weeklyShortfall: weekly)

        XCTAssertEqual(CoachWeekIssue.presented(in: preview), [
            .week(weekly[1]), .week(weekly[2]), .week(weekly[3]), .week(weekly[4]),
            .day(localDay: matched.localDay, title: "保留安排", message: "默认目标为\(matched.focus)。这节课已保留，实际课型和目标覆盖待核对。；恢复待处理"),
            .day(localDay: ambiguous.localDay, title: "保留安排", message: CoachWeekService.unknownPreservedFocusIssue + "；恢复待处理"),
            .day(localDay: missing.localDay, title: "保留安排", message: "当天安排待补")
        ])
        XCTAssertEqual(preview.weeklyShortfall, weekly)
        XCTAssertEqual(preview.days[0].blockers, blockers)
    }

    func testOriginalRequestSurvivesRetryAndRejectsReplacement() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = CoachWeekPendingRequestStore(directory: directory)
        let original = request()
        try store.saveBeforeApplying(original)
        let firstBytes = try Data(contentsOf: store.fileURL)
        try store.saveBeforeApplying(original)
        XCTAssertEqual(try Data(contentsOf: store.fileURL), firstBytes)
        XCTAssertThrowsError(try store.saveBeforeApplying(request()))
        XCTAssertEqual(try store.load(), original)
        XCTAssertThrowsError(try store.remove(original, after: .safelyAbsent, cloudDisabled: true))
        XCTAssertEqual(try store.load(), original)
        try store.remove(original, after: .committed, cloudDisabled: true)
        XCTAssertNil(try store.load())
    }

    func testCorruptRequestCannotBeTreatedAsAbsentOrOverwritten() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = CoachWeekPendingRequestStore(directory: directory)
        let corrupt = Data("{broken-original-request".utf8)
        try corrupt.write(to: store.fileURL)
        XCTAssertThrowsError(try store.load())
        XCTAssertThrowsError(try store.saveBeforeApplying(request()))
        XCTAssertEqual(try Data(contentsOf: store.fileURL), corrupt)
    }
}
