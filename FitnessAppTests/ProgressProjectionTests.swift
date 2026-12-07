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

    func testMuscleHeatTierMapsRelativeIntensityAndEmptySafely() {
        XCTAssertEqual(ProgressMuscleHeatTier.tier(for: 0, maxCount: 43), .unworked)
        XCTAssertEqual(ProgressMuscleHeatTier.tier(for: 10, maxCount: 0), .unworked)
        XCTAssertEqual(ProgressMuscleHeatTier.tier(for: 12, maxCount: 12), .peak)
        // Upper-body week distribution: 43 (shoulder), 26 (back), 25 (chest), 24 (core/arms), 0 (legs)
        XCTAssertEqual(ProgressMuscleHeatTier.tier(for: 43, maxCount: 43), .peak)
        XCTAssertEqual(ProgressMuscleHeatTier.tier(for: 37, maxCount: 43), .peak)
        XCTAssertEqual(ProgressMuscleHeatTier.tier(for: 26, maxCount: 43), .medium)
        XCTAssertEqual(ProgressMuscleHeatTier.tier(for: 25, maxCount: 43), .medium)
        XCTAssertEqual(ProgressMuscleHeatTier.tier(for: 24, maxCount: 43), .low)
    }

    func testWeekRibbonCrossMonthStreakAndMultiSessionDots() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let start = cal.date(from: DateComponents(year: 2026, month: 11, day: 30))!
        let specs: [(Int, Int, Int)] = [
            (1, 0, 0), // 11/30 done
            (1, 0, 0), // 12/01 done
            (1, 0, 0), // 12/02 done
            (2, 0, 0), // 12/03 double session done
            (0, 1, 0), // 12/04 planned
            (0, 0, 0), // 12/05 rest
            (0, 0, 0), // 12/06 today
        ]
        let days = specs.enumerated().map { offset, spec in
            ProgressProjection.Day(
                date: cal.date(byAdding: .day, value: offset, to: start)!,
                entries: [],
                completed: spec.0,
                planned: spec.1,
                inProgress: spec.2
            )
        }
        let today = days[6].date
        let items = ProgressDashboardPresentation.weekRibbonItems(days: days, asOf: today, calendar: cal)
        XCTAssertEqual(items.count, 7)
        XCTAssertEqual(items[0].dayNumber, 30)
        XCTAssertEqual(items[3].dots, [.completed, .completed])
        XCTAssertEqual(items[4].dots, [.planned])
        XCTAssertTrue(items[6].isToday)
        XCTAssertFalse(items[0].isToday)

        let runs = PeakCalendarStreakRun.runs(in: items)
        XCTAssertEqual(runs, [PeakCalendarStreakRun(startColumn: 0, endColumn: 3)])
        XCTAssertEqual(ProgressDashboardPresentation.conciseWeekRange(days: days, calendar: cal), "11/30–12/6")
        XCTAssertEqual(
            ProgressDashboardPresentation.weekStatusText(days: days, completedCount: 5, plannedCount: 5, completedPlans: 4),
            "已练 4 天 · 共 5 场"
        )
        XCTAssertTrue(ProgressDashboardPresentation.isWeekPlanCompleted(plannedCount: 5, completedPlans: 5))
    }

    func testChartScrubNearestPointDeltaAndPaddedDomain() {
        let base = Date(timeIntervalSince1970: 1_795_000_000)
        let ev = ProgressEvidence(id: "e", title: "t", detail: "手工记录 · x")
        let p1 = ProgressProjection.Point(id: UUID(), date: base, value: 10, evidence: ev)
        let p2 = ProgressProjection.Point(id: UUID(), date: base.addingTimeInterval(11 * 86400), value: 12, evidence: ev)
        let p3 = ProgressProjection.Point(id: UUID(), date: base.addingTimeInterval(13 * 86400), value: 12, evidence: ev)

        XCTAssertEqual(
            ProgressDashboardPresentation.nearestPoint(to: base.addingTimeInterval(9 * 86400), in: [p1, p2, p3])?.id,
            p2.id
        )
        XCTAssertEqual(ProgressDashboardPresentation.deltaValue(points: [p1, p2, p3]), 2)
        XCTAssertTrue(ProgressDashboardPresentation.isBreakthrough(points: [p1, p2, p3]))
        XCTAssertFalse(ProgressDashboardPresentation.isBreakthrough(points: [p2, p3]))
        XCTAssertEqual(ProgressDashboardPresentation.bodySourceLabel(for: p1), "手工记录")

        let flatDomain = ProgressDashboardPresentation.paddedDomain(values: [14, 14, 14], minimumPadding: 1.0)
        XCTAssertEqual(flatDomain, 13.0...15.0)
    }

    func testCompactDurationRoundsAtTenMinutes() {
        let nilResult = ProgressDashboardPresentation.compactDuration(nil)
        XCTAssertEqual(nilResult.value, "—")
        XCTAssertEqual(nilResult.unit, "分")

        let underMinute = ProgressDashboardPresentation.compactDuration(45)
        XCTAssertEqual(underMinute.value, "45")
        XCTAssertEqual(underMinute.unit, "秒")

        let exactUnderTen = ProgressDashboardPresentation.compactDuration(240)
        XCTAssertEqual(exactUnderTen.value, "4")
        XCTAssertEqual(exactUnderTen.unit, "分")

        let mixedUnderTen = ProgressDashboardPresentation.compactDuration(270)
        XCTAssertEqual(mixedUnderTen.value, "4:30")
        XCTAssertEqual(mixedUnderTen.unit, "分:秒")

        let boundaryTen = ProgressDashboardPresentation.compactDuration(600)
        XCTAssertEqual(boundaryTen.value, "10")
        XCTAssertEqual(boundaryTen.unit, "分")

        let roundedUp = ProgressDashboardPresentation.compactDuration(635)
        XCTAssertEqual(roundedUp.value, "11")
        XCTAssertEqual(roundedUp.unit, "分")

        let weeklyReal = ProgressDashboardPresentation.compactDuration(14_123.5)
        XCTAssertEqual(weeklyReal.value, "235")
        XCTAssertEqual(weeklyReal.unit, "分")
    }

    func testUnavailablePerformancePopulatesRawSessionsAndMetadataWithoutRelaxingRule() {
        let inclineID = UUID()
        let catalog = Exercise(
            id: inclineID,
            name: "上斜杠铃卧推（原名）",
            muscleGroup: "胸部 / 三头",
            equipment: "杠铃"
        )
        let olderSession = session(-72)
        let snap = snapshot(olderSession, exerciseID: inclineID, group: "未知")
        snap.equipmentSnapshot = nil
        let sets = [
            log(snap, number: 1, weight: 20, reps: 10),
            log(snap, number: 2, weight: 25, reps: 10),
            log(snap, number: 3, weight: 25, reps: 10),
            log(snap, number: 4, weight: 20, reps: 10),
        ]

        let blankID = UUID()
        let blankSession = session(-3)
        let blankSnap = snapshot(blankSession, exerciseID: blankID, group: "未分类")
        let blankLog = log(blankSnap, number: 1, weight: 0, reps: 12)
        blankLog.actualWeightIsBlank = true
        blankLog.actualWeightSideRaw = nil

        let projection = ProgressProjection.read(
            sessions: [olderSession, blankSession],
            snapshots: [snap, blankSnap],
            sets: sets + [blankLog],
            schedules: [],
            rope: [],
            measurements: [],
            exercises: [catalog],
            asOf: now,
            calendar: calendar
        )

        let incline = try? XCTUnwrap(projection.performances.first(where: { $0.id == inclineID }))
        XCTAssertNotNil(incline?.unavailable)
        XCTAssertEqual(incline?.points.count, 0)
        XCTAssertEqual(incline?.name, catalog.displayName)
        XCTAssertEqual(incline?.rawName, "上斜杠铃卧推（原名）")
        XCTAssertEqual(incline?.artworkExerciseID, inclineID)
        XCTAssertEqual(incline?.primaryMuscle, "胸部")
        XCTAssertEqual(incline?.muscleGroups, ["胸部", "手臂"])
        XCTAssertEqual(incline?.recentSessions.count, 1)
        XCTAssertEqual(incline?.recentSessions.first?.setCount, 4)
        XCTAssertEqual(incline?.recentSessions.first?.topSetLabel, "25 kg × 10")
        XCTAssertEqual(incline?.recentSessions.first?.compactSetsLine, "20×10 · 25×10 · 25×10 · 20×10")

        let blank = try? XCTUnwrap(projection.performances.first(where: { $0.id == blankID }))
        XCTAssertNotNil(blank?.unavailable)
        XCTAssertEqual(blank?.primaryMuscle, "其他")
        XCTAssertEqual(blank?.recentSessions.first?.topSetLabel, "负重未知 × 12")
        XCTAssertEqual(blank?.recentSessions.first?.compactSetsLine, "未知×12")
    }

    func testTimeWindowFilteringAndShortDateFormatting() {
        let ref = calendar.startOfDay(for: now)
        let bodyDays = (-27...0).map { calendar.date(byAdding: .day, value: $0, to: ref)! }
        let ev = ProgressEvidence(id: "e", title: "t", detail: "d")
        let d5 = calendar.date(byAdding: .day, value: -5, to: ref)!
        let d45 = calendar.date(byAdding: .day, value: -45, to: ref)!
        let d120 = calendar.date(byAdding: .day, value: -120, to: ref)!
        let pts = [
            ProgressProjection.Point(id: UUID(), date: d120, value: 8, evidence: ev),
            ProgressProjection.Point(id: UUID(), date: d45, value: 10, evidence: ev),
            ProgressProjection.Point(id: UUID(), date: d5, value: 12, evidence: ev),
        ]
        let sess = [d120, d45, d5].map {
            ProgressProjection.SessionSummary(sessionID: UUID(), date: $0, setCount: 3, topSetLabel: "60 kg × 8", compactSetsLine: "60×8")
        }

        XCTAssertEqual(ProgressDashboardPresentation.filterPoints(pts, window: .fourWeeks, reference: ref, bodyDays: bodyDays, calendar: calendar).count, 1)
        XCTAssertEqual(ProgressDashboardPresentation.filterPoints(pts, window: .threeMonths, reference: ref, bodyDays: bodyDays, calendar: calendar).count, 2)
        XCTAssertEqual(ProgressDashboardPresentation.filterPoints(pts, window: .all, reference: ref, bodyDays: bodyDays, calendar: calendar).count, 3)

        XCTAssertEqual(ProgressDashboardPresentation.filterSessions(sess, window: .fourWeeks, reference: ref, bodyDays: bodyDays, calendar: calendar).count, 1)
        XCTAssertEqual(ProgressDashboardPresentation.filterSessions(sess, window: .threeMonths, reference: ref, bodyDays: bodyDays, calendar: calendar).count, 2)
        XCTAssertEqual(ProgressDashboardPresentation.filterSessions(sess, window: .all, reference: ref, bodyDays: bodyDays, calendar: calendar).count, 3)

        XCTAssertEqual(ProgressDashboardPresentation.shortDateWithYearIfNeeded(d5, reference: ref, calendar: calendar), "11/14")
        XCTAssertEqual(ProgressDashboardPresentation.shortDateWithYearIfNeeded(d120, reference: ref, calendar: calendar), "2026/7/22")
    }

    func testPerformanceSortingAndMuscleCategorySections() {
        let ref = calendar.startOfDay(for: now)
        let cutoff = calendar.date(byAdding: .day, value: -27, to: ref)!
        let ev = ProgressEvidence(id: "e", title: "t", detail: "d")
        func pt(_ offset: Int) -> ProgressProjection.Point {
            ProgressProjection.Point(id: UUID(), date: calendar.date(byAdding: .day, value: offset, to: ref)!, value: 10, evidence: ev)
        }
        let multiRecent = ProgressProjection.Performance(
            id: UUID(), name: "平板卧推", basis: "b", points: [pt(-10), pt(-2)],
            unavailable: nil, evidence: [], primaryMuscle: "胸部", muscleGroups: ["胸部"],
            latestDate: calendar.date(byAdding: .day, value: -2, to: ref)
        )
        let singleRecent = ProgressProjection.Performance(
            id: UUID(), name: "哑铃飞鸟", basis: "b", points: [pt(-1)],
            unavailable: nil, evidence: [], primaryMuscle: "胸部", muscleGroups: ["胸部"],
            latestDate: calendar.date(byAdding: .day, value: -1, to: ref)
        )
        let olderComparable = ProgressProjection.Performance(
            id: UUID(), name: "双杠臂屈伸", basis: "b", points: [pt(-40), pt(-35)],
            unavailable: nil, evidence: [], primaryMuscle: "胸部", muscleGroups: ["胸部"],
            latestDate: calendar.date(byAdding: .day, value: -35, to: ref)
        )
        let rawRecent = ProgressProjection.Performance(
            id: UUID(), name: "史密斯上斜卧推", basis: "b", points: [],
            unavailable: "侧别未知", evidence: [], primaryMuscle: "胸部", muscleGroups: ["胸部"],
            latestDate: calendar.date(byAdding: .day, value: -1, to: ref)
        )
        let uncategorized = ProgressProjection.Performance(
            id: UUID(), name: "农夫行走", basis: "b", points: [],
            unavailable: "器械未知", evidence: [], primaryMuscle: "其他", muscleGroups: ["其他"],
            latestDate: calendar.date(byAdding: .day, value: -5, to: ref)
        )
        let back = ProgressProjection.Performance(
            id: UUID(), name: "高位下拉", basis: "b", points: [pt(-6)],
            unavailable: nil, evidence: [], primaryMuscle: "背部", muscleGroups: ["背部"],
            latestDate: calendar.date(byAdding: .day, value: -6, to: ref)
        )

        let sorted = ProgressDashboardPresentation.sortedPerformances(
            [rawRecent, olderComparable, singleRecent, multiRecent],
            recentCutoff: cutoff
        )
        XCTAssertEqual(sorted.map(\.name), ["平板卧推", "哑铃飞鸟", "双杠臂屈伸", "史密斯上斜卧推"])

        let sections = ProgressDashboardPresentation.muscleCategorySections(
            [uncategorized, back, rawRecent, multiRecent],
            recentCutoff: cutoff
        )
        XCTAssertEqual(sections.map(\.muscle), ["胸部", "背部", "其他"])
        XCTAssertEqual(sections[0].totalCount, 2)
        XCTAssertEqual(sections[0].comparableCount, 1)
        XCTAssertEqual(sections[0].latestExerciseName, "史密斯上斜卧推")
    }
}
