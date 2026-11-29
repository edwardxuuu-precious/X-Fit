import XCTest
@testable import FitnessApp

@MainActor final class ProgressProjectionTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return value
    }
    private var now: Date { ISO8601DateFormatter().date(from: "2026-11-19T12:00:00Z")! }
    private func date(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now)! }
    private func session(_ offset: Int = 0, status: WorkoutSessionStatus = .completed) -> WorkoutSession {
        WorkoutSession(templateName: "实际训练", plannedDate: date(offset), startedAt: date(offset),
            isStartTimeKnown: false, completedAt: date(offset).addingTimeInterval(2400), status: status)
    }
    private func snapshot(_ session: WorkoutSession, exerciseID: UUID = UUID(), group: String = "胸部 / 三头", unit: ExerciseVolumeUnit = .kilogram) -> SessionExercise {
        let row = SessionExercise(sessionID: session.id, exerciseID: exerciseID, exerciseName: "动作", order: 0,
            targetSets: 2, minReps: 8, maxReps: 12, targetWeight: 99, restSeconds: 90, muscleGroup: group, volumeUnit: unit)
        row.equipmentSnapshot = "固定杠铃"
        return row
    }
    private func log(_ snapshot: SessionExercise, number: Int = 1, weight: Double = 50, reps: Int = 8) -> SetLog {
        SetLog(sessionID: snapshot.sessionID, sessionExerciseID: snapshot.id, exerciseID: snapshot.exerciseID,
            setNumber: number, targetWeight: 99, targetReps: 12, actualWeight: weight, actualReps: reps,
            isCompleted: true)
    }
    private func read(_ sessions: [WorkoutSession] = [], snapshots: [SessionExercise] = [], logs: [SetLog] = [],
                      schedules: [ScheduledWorkout] = [], rope: [JumpRopeEntry] = [], body: [BodyMeasurement] = []) -> ProgressProjection {
        .read(sessions: sessions, snapshots: snapshots, sets: logs, schedules: schedules, rope: rope, measurements: body, asOf: now, calendar: calendar)
    }
    func testUniqueCompletedWorkSetsShareMuscleSourcesAndKeepUnknown() {
        let completed = session(), active = session(status: .inProgress)
        let chest = snapshot(completed), unknown = snapshot(completed, group: "未分类稳定肌"), unfinished = snapshot(active)
        let first = log(chest), warmup = log(chest), drop = log(chest, number: 2), orphan = log(chest)
        warmup.isWarmup = true; drop.reductionOrder = 1; orphan.exerciseID = UUID()
        let value = read([completed, completed, active], snapshots: [chest, unknown, unfinished],
            logs: [first, first, warmup, drop, orphan, log(unknown), log(unfinished)])
        XCTAssertEqual(value.completedCount, 1)
        XCTAssertEqual(value.workSets.count, 3)
        XCTAssertEqual(value.workSets.filter { $0.groups.contains("胸部") }.count, 2)
        XCTAssertEqual(value.workSets.filter { $0.groups.contains("手臂") }.count, 2)
        XCTAssertTrue(value.muscleGroups.contains("未分类稳定肌"))
        XCTAssertEqual(value.durations[0].seconds, 2400)
    }
    func testLocalDayAndExplicitPlanIdentityPreserveSameDaySessions() {
        let plan = ScheduledWorkout(templateID: UUID(), templateName: "同名", plannedDate: date(0))
        plan.plannedLocalDay = "2026-11-18"
        let actual = session(), independent = session()
        actual.scheduledWorkoutID = plan.id; actual.trainingLocalDay = "2026-11-18"
        independent.trainingLocalDay = "2026-11-18"
        let unrepresented = ScheduledWorkout(templateID: UUID(), templateName: "同名", plannedDate: date(1))
        let value = read([actual, independent], schedules: [plan, plan, unrepresented])
        let day = value.days.first { calendar.component(.day, from: $0.date) == 18 }
        XCTAssertEqual(day?.completed, 2)
        XCTAssertEqual(day?.entries.count, 2)
        XCTAssertEqual(value.plannedCount, 2)
        XCTAssertEqual(value.completedPlans, 1)
        XCTAssertEqual(value.unplannedCount, 1)
        XCTAssertTrue(value.days.flatMap(\.entries).contains { $0.detail.contains("未来安排") })
    }
    func testLatestUnknownRawSideDoesNotFallbackToOlderQualifiedRecord() {
        let exerciseID = UUID(), earlier = session(-2), latest = session()
        let a = snapshot(earlier, exerciseID: exerciseID), b = snapshot(latest, exerciseID: exerciseID)
        let old = log(a), recent = log(b)
        recent.actualWeightSideRaw = nil
        let value = read([earlier, latest], snapshots: [a, b], logs: [old, recent]).performances[0]
        XCTAssertTrue(value.points.isEmpty)
        XCTAssertEqual(value.unavailable, "最新记录的实际侧别未知")
        XCTAssertEqual(value.evidence.first?.id, recent.id.uuidString)
        XCTAssertNil(recent.actualWeightSideRaw)
        XCTAssertEqual(recent.targetWeight, 99)
    }
    func testComparisonRequiresExactFrozenEquipmentLoadBothSidesAndFirstRegularSet() {
        let exerciseID = UUID()
        let sessions = (-5...0).map { session($0) }
        let snapshots = sessions.map { snapshot($0, exerciseID: exerciseID) }
        let logs = snapshots.enumerated().map { index, row in log(row, reps: 6 + index) }
        logs[0].actualWeight = 51
        snapshots[1].equipmentSnapshot = "另一器械"
        logs[2].actualRepsSide = .single
        snapshots[3].volumeUnit = .bodyweight
        let drop = log(snapshots.last!, number: 0, reps: 99); drop.reductionOrder = 1
        let second = log(snapshots.last!, number: 2, reps: 40)
        let value = read(sessions, snapshots: snapshots, logs: logs + [drop, second]).performances[0]
        XCTAssertEqual(value.points.map(\.value), [10, 11])
        XCTAssertEqual(value.change, 1)
    }
    func testSinglePointHasNoDeltaAndDropOnlyLatestStaysUnavailable() {
        let first = session(-1), latest = session(), exerciseID = UUID()
        let a = snapshot(first, exerciseID: exerciseID), b = snapshot(latest, exerciseID: exerciseID)
        let one = log(a), drop = log(b); drop.reductionOrder = 1
        XCTAssertNil(read([first], snapshots: [a], logs: [one]).performances[0].change)
        let value = read([first, latest], snapshots: [a, b], logs: [one, drop]).performances[0]
        XCTAssertEqual(value.unavailable, "最新训练没有常规工作组")
        XCTAssertTrue(value.points.isEmpty)
    }
    func testSameDaySessionsKeepChronologicalComparisonOrder() {
        let exerciseID = UUID(), earlier = session(), latest = session()
        earlier.startedAt = date(0).addingTimeInterval(-3600)
        let a = snapshot(earlier, exerciseID: exerciseID), b = snapshot(latest, exerciseID: exerciseID)
        let old = log(a, reps: 8), recent = log(b, reps: 10)
        let value = read([latest, earlier], snapshots: [b, a], logs: [recent, old]).performances[0]
        XCTAssertEqual(value.points.map(\.value), [8, 10])
        XCTAssertEqual(value.points[0].date, value.points[1].date)
        XCTAssertEqual(value.change, 2)
    }
    func testLatestCompletedSnapshotWithoutActualDoesNotFallBack() {
        let exerciseID = UUID(), earlier = session(-2), latest = session()
        let a = snapshot(earlier, exerciseID: exerciseID), b = snapshot(latest, exerciseID: exerciseID)
        let value = read([earlier, latest], snapshots: [a, b], logs: [log(a)]).performances[0]
        XCTAssertTrue(value.points.isEmpty)
        XCTAssertEqual(value.unavailable, "最新训练没有常规工作组")
        XCTAssertEqual(value.evidence.first?.sessionID, latest.id)
    }
    func testUnknownBodyWeightAndFrozenEquipmentAreNotComparable() {
        let workout = session(), item = snapshot(session())
        item.sessionID = workout.id; item.volumeUnit = .bodyweight
        let actual = log(item, weight: 0)
        let value = read([workout], snapshots: [item], logs: [actual]).performances[0]
        XCTAssertEqual(value.unavailable, "最新自重记录缺少明确实际体重")
        item.equipmentSnapshot = nil
        XCTAssertEqual(read([workout], snapshots: [item], logs: [actual]).performances[0].unavailable, "最新记录的器械未知")
    }
    func testSevenNaturalDayMeansUseDailyRepresentativeAndSparseCoverage() {
        let health = BodyMeasurement(date: date(-1), weightKg: 99, source: .healthKit)
        let manual = BodyMeasurement(date: date(-1).addingTimeInterval(-100), weightKg: 70)
        let today = BodyMeasurement(date: now.addingTimeInterval(-1), weightKg: 72)
        let previous = BodyMeasurement(date: date(-10), weightKg: 75)
        let old = BodyMeasurement(date: date(-50), weightKg: 80)
        let value = read(body: [health, manual, today, previous, old])
        XCTAssertEqual(value.currentWeight.points.count, 2)
        XCTAssertEqual(value.currentWeight.mean, 71)
        XCTAssertEqual(value.previousWeight.points.count, 1)
        XCTAssertEqual(value.meanDifference, -4)
        XCTAssertEqual(value.weights.count, 3)
        XCTAssertEqual(value.latestWeight?.id, today.id)
        XCTAssertNil(value.bodyFat)
    }
    func testOldLatestWeightIsPreservedOutsideEmptyPlotAndZeroMeanIsUnknown() {
        let old = BodyMeasurement(date: date(-50), weightKg: 80, waistCm: 85)
        let value = read(body: [old])
        XCTAssertTrue(value.weights.isEmpty)
        XCTAssertEqual(value.latestWeight?.id, old.id)
        XCTAssertNil(value.currentWeight.mean)
        XCTAssertNil(value.previousWeight.mean)
        XCTAssertNil(value.meanDifference)
        XCTAssertEqual(value.waist.count, 1)
    }
    func testMixedSnapshotsKeepCardioActualsSeparateFromStrengthAndElapsedTime() {
        let mixed = session()
        let cycling = snapshot(mixed, group: "心肺", unit: .second)
        cycling.exerciseName = "固定单车"; cycling.equipmentSnapshot = "单车"
        let chest = snapshot(mixed), core = snapshot(mixed, group: "核心", unit: .second)
        let cardio = log(cycling, reps: 300), extra = log(cycling, number: 2, reps: 120)
        let warmup = log(cycling, reps: 999); warmup.isWarmup = true
        let unfinished = log(cycling, reps: 999); unfinished.isCompleted = false
        let mismatch = log(cycling, reps: 999); mismatch.exerciseID = UUID()
        let strength = log(chest), plank = log(core, reps: 45)
        let value = read([mixed], snapshots: [cycling, chest, core],
            logs: [cardio, cardio, extra, warmup, unfinished, mismatch, strength, plank])
        XCTAssertEqual(Set(value.workSets.map(\.id)), Set([strength.id, plank.id]))
        XCTAssertEqual(Set(value.performances.map(\.id)), Set([chest.exerciseID, core.exerciseID]))
        XCTAssertNil(value.durations[0].seconds)
        XCTAssertEqual(value.durations[1].seconds, 420)
        XCTAssertEqual(value.durations.first { $0.id == "混合场次用时 · 含休息" }?.seconds, 2400)
        XCTAssertEqual(value.durations[1].rows.first?.sessionID, mixed.id)
    }
    func testMultipleCardioSnapshotsUseOnlyRecordedActualSecondsAndNeverElapsedFallback() {
        let cardio = session(), missing = session()
        let cycling = snapshot(cardio, group: "心肺", unit: .second)
        cycling.exerciseName = "固定单车"
        let walking = snapshot(cardio, group: "心肺", unit: .second)
        walking.exerciseName = "步行"
        let absent = snapshot(missing, group: "心肺", unit: .second)
        absent.exerciseName = "固定单车"
        let value = read([cardio, missing], snapshots: [cycling, walking, absent],
            logs: [log(cycling, reps: 300), log(walking, reps: 120)])
        XCTAssertTrue(value.workSets.isEmpty)
        XCTAssertTrue(value.performances.isEmpty)
        XCTAssertNil(value.durations[0].seconds)
        XCTAssertEqual(value.durations[1].seconds, 420)
        XCTAssertEqual(value.durations[1].missing, 1)
        XCTAssertEqual(value.durations[1].rows.count, 2)
        XCTAssertTrue(value.durations[1].rows.contains { $0.sessionID == missing.id && $0.detail.contains("时长未记录") })
    }
    func testActiveRepresentedPlanKeepsCalendarActivityWithoutCompletedActuals() {
        let plan = ScheduledWorkout(templateID: UUID(), templateName: "进行中的安排", plannedDate: now)
        let active = session(status: .inProgress)
        active.scheduledWorkoutID = plan.id
        let item = snapshot(active)
        let value = read([active, active], snapshots: [item], logs: [log(item)], schedules: [plan])
        let day = value.days.first { calendar.isDate($0.date, inSameDayAs: now) }
        XCTAssertEqual(day?.inProgress, 1)
        XCTAssertEqual(day?.completed, 0)
        XCTAssertEqual(day?.planned, 0)
        XCTAssertEqual(day?.entries.count, 1)
        XCTAssertTrue(day?.entries.first?.detail.contains("进行中") == true)
        XCTAssertEqual(day?.entries.first?.sessionID, active.id)
        XCTAssertEqual(value.completedCount, 0)
        XCTAssertEqual(value.completedPlans, 0)
        XCTAssertEqual(value.plannedCount, 1)
        XCTAssertTrue(value.workSets.isEmpty)
        XCTAssertTrue(value.performances.isEmpty)
    }
    func testCardioAndRopeDurationBasesRemainSeparateAndSecondsCoreCountsAsStrength() {
        let cardio = session(), core = session()
        let cycling = snapshot(cardio, group: "心肺", unit: .second)
        cycling.exerciseName = "固定单车"; cycling.equipmentSnapshot = "单车"
        let plank = snapshot(core, group: "核心", unit: .second)
        let rope = JumpRopeEntry(count: nil, activeDurationSeconds: 60, elapsedDurationSeconds: 90, date: now)
        let value = read([cardio, core], snapshots: [cycling, plank], logs: [log(cycling, reps: 300), log(plank, reps: 45)], rope: [rope])
        XCTAssertEqual(value.workSets.count, 1)
        XCTAssertEqual(value.workSets.first?.name, plank.displayName)
        XCTAssertEqual(value.durations.map(\.seconds), [2400, 300, 60, 90, nil, nil])
        XCTAssertEqual(value.durations[4].missing, 1)
    }
}
