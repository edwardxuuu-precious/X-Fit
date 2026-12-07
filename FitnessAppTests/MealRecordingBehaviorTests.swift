import XCTest
@testable import FitnessApp

@MainActor
final class MealRecordingBehaviorTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private var noon: Date { date("2026-11-13T12:00:00Z") }

    func testExplicitChangesRemainDraftEvenBeforeAnyPhoto() {
        var time = MealDraftTiming(date: noon, now: noon, calendar: calendar)
        XCTAssertFalse(time.hasUserEdits)
        time.confirmDisplayedTime()
        XCTAssertTrue(time.hasUserEdits)
        var type = MealDraftTiming(date: noon, now: noon, calendar: calendar)
        type.userSetMealType(.snack)
        XCTAssertTrue(type.hasUserEdits)
        var automatic = MealDraftTiming(date: noon, now: noon, calendar: calendar)
        automatic.acceptPhoto(source: .camera, takenAt: noon)
        XCTAssertFalse(automatic.hasUserEdits)
    }

    func testTrustedFirstShotUpdatesOnlyFieldsUserHasNotEdited() {
        let breakfast = date("2026-11-13T08:00:00Z")
        var draft = MealDraftTiming(date: noon, now: noon, calendar: calendar)
        draft.userSetMealType(.snack)
        draft.acceptPhoto(source: .camera, takenAt: breakfast)
        XCTAssertEqual(draft.date, breakfast)
        XCTAssertEqual(draft.mealType, .snack)
        XCTAssertTrue(draft.canSave)
        var other = MealDraftTiming(date: noon, now: noon, calendar: calendar)
        other.userSetDate(noon)
        other.acceptPhoto(source: .camera, takenAt: breakfast)
        XCTAssertEqual(other.date, noon)
        XCTAssertEqual(other.mealType, .lunch)
    }

    func testExplicitTimeConfirmationBeforeFirstShotProtectsTime() {
        var draft = MealDraftTiming(date: noon, now: noon, calendar: calendar)
        draft.confirmDisplayedTime()
        draft.acceptPhoto(source: .camera, takenAt: date("2026-11-13T08:00:00Z"))
        XCTAssertEqual(draft.date, noon)
        XCTAssertEqual(draft.mealType, .lunch)
        XCTAssertTrue(draft.canSave)
    }

    func testMetadataSecondPrecisionAcceptsSameSecondOpeningButNotPreviousSecond() {
        let shot = date("2026-11-13T04:00:00Z")
        let metadata: [String: Any] = ["{Exif}": ["DateTimeOriginal": "2026:11:13 12:00:00", "OffsetTimeOriginal": "+08:00"]]
        XCTAssertEqual(MealCaptureTimestamp.read(metadata: metadata, sessionZone: .gmt, openedAt: shot.addingTimeInterval(0.5), acceptedAt: shot.addingTimeInterval(1)), shot)
        XCTAssertNil(MealCaptureTimestamp.read(metadata: metadata, sessionZone: .gmt, openedAt: shot.addingTimeInterval(1), acceptedAt: shot.addingTimeInterval(2)))
    }

    func testMissingFirstTimeCannotBeReplacedByLaterShotOrDeletion() {
        var draft = MealDraftTiming(date: noon, now: noon, calendar: calendar)
        draft.acceptPhoto(source: .camera, takenAt: nil)
        XCTAssertFalse(draft.canSave)
        draft.acceptPhoto(source: .camera, takenAt: date("2026-11-13T20:00:00Z"))
        XCTAssertEqual(draft.date, noon)
        XCTAssertFalse(draft.canSave)
        draft.confirmDisplayedTime()
        XCTAssertTrue(draft.canSave)
    }

    func testLibraryFirstLocksSupplementSourceAcrossLaterCameraShots() {
        var draft = MealDraftTiming(date: noon, now: noon, calendar: calendar)
        draft.acceptPhoto(source: .library, takenAt: nil)
        draft.acceptPhoto(source: .camera, takenAt: date("2026-11-13T20:00:00Z"))
        XCTAssertEqual(draft.firstSource, .library)
        XCTAssertEqual(draft.date, noon)
        XCTAssertEqual(draft.mealType, .lunch)
        XCTAssertFalse(draft.canSave)
        draft.userSetDate(date("2026-11-12T18:00:00Z"))
        XCTAssertTrue(draft.canSave)
    }

    func testLaterShotsDoNotResetFirstTimeAndPastDateDoesNotJumpToToday() {
        let breakfast = date("2026-11-13T08:00:00Z")
        var draft = MealDraftTiming(date: noon, now: noon, calendar: calendar)
        draft.acceptPhoto(source: .camera, takenAt: breakfast)
        draft.acceptPhoto(source: .camera, takenAt: date("2026-11-13T20:00:00Z"))
        XCTAssertEqual(draft.date, breakfast)
        XCTAssertEqual(draft.mealType, .breakfast)
        let yesterday = date("2026-11-12T12:00:00Z")
        var past = MealDraftTiming(date: yesterday, now: noon, calendar: calendar)
        past.acceptPhoto(source: .camera, takenAt: breakfast)
        XCTAssertEqual(past.date, yesterday)
        XCTAssertFalse(past.canSave)
    }

    func testAppendCapacityDeductsExistingPhotos() {
        XCTAssertEqual(MealPhotoMode.new(date: noon).capacity, 12)
        XCTAssertEqual(MealPhotoMode.append(existingCount: 10).capacity, 2)
        XCTAssertEqual(MealPhotoMode.append(existingCount: 12).capacity, 0)
        XCTAssertEqual(MealPhotoMode.append(existingCount: 13).capacity, 0)
    }

    func testCameraMetadataRequiresOriginalValidTimeInsideSession() {
        let opened = date("2026-11-13T03:59:00Z"), accepted = date("2026-11-13T04:01:00Z")
        let metadata: [String: Any] = ["{Exif}": ["DateTimeOriginal": "2026:11:13 12:00:00", "OffsetTimeOriginal": "+08:00"]]
        XCTAssertEqual(MealCaptureTimestamp.read(metadata: metadata, sessionZone: .gmt, openedAt: opened, acceptedAt: accepted), date("2026-11-13T04:00:00Z"))
        XCTAssertNil(MealCaptureTimestamp.read(metadata: [:], sessionZone: .gmt, openedAt: opened, acceptedAt: accepted))
        for original in ["2026:02:30 12:00:00", "2026:11:13 24:00:00", "2026:11:12 12:00:00"] {
            XCTAssertNil(MealCaptureTimestamp.read(metadata: ["{Exif}": ["DateTimeOriginal": original, "OffsetTimeOriginal": "+08:00"]], sessionZone: .gmt, openedAt: opened, acceptedAt: accepted))
        }
    }

    func testOffsetlessMetadataUsesFrozenZoneAndRejectsDSTAmbiguity() {
        XCTAssertEqual(MealCaptureTimestamp.read(metadata: ["{Exif}": ["DateTimeOriginal": "2026:11:13 12:00:00"]],
            sessionZone: TimeZone(identifier: "Asia/Shanghai")!, openedAt: date("2026-11-13T03:59:00Z"), acceptedAt: date("2026-11-13T04:01:00Z")), date("2026-11-13T04:00:00Z"))
        XCTAssertNil(MealCaptureTimestamp.read(metadata: ["{Exif}": ["DateTimeOriginal": "2026:11:01 01:30:00"]],
            sessionZone: TimeZone(identifier: "America/New_York")!, openedAt: date("2026-11-01T05:00:00Z"), acceptedAt: date("2026-11-01T07:00:00Z")))
        XCTAssertEqual(MealCaptureTimestamp.read(metadata: ["{Exif}": ["DateTimeOriginal": "2026:11:01 01:30:00", "OffsetTimeOriginal": "-04:00"]],
            sessionZone: TimeZone(identifier: "America/New_York")!, openedAt: date("2026-11-01T05:00:00Z"), acceptedAt: date("2026-11-01T07:00:00Z")), date("2026-11-01T05:30:00Z"))
    }

    func testWeekDaysUseCalendarAcrossDST() {
        let days = MealPhotoPresentation.weekDays(containing: date("2026-11-01T15:00:00Z"), timeZone: TimeZone(identifier: "America/New_York")!)
        XCTAssertEqual(days, ["2026-10-26", "2026-10-27", "2026-10-28", "2026-10-29", "2026-10-30", "2026-10-31", "2026-11-01"])
    }

    func testSectionsKeepAllMealsStableLocalDayAndUnknownTimeOrder() {
        let day = "2026-11-13"
        let meals: [MealEntry] = (0..<4).map { index in
            let meal = MealEntry(id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index + 1))!, date: noon.addingTimeInterval(Double(4-index) * 3600), mealType: index == 3 ? .snack : .lunch, name: "记录\(index)", calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
            meal.recordedLocalDay = day
            meal.captureTimeZoneIdentifier = "Pacific/Honolulu"
            meal.recordedTimeKnown = index < 2
            return meal
        }
        let sections = MealPhotoPresentation.sections(Array(meals.reversed()), days: [day, "2026-11-12"])
        XCTAssertEqual(sections.map(\.id), [day, "2026-11-12"])
        XCTAssertEqual(sections[0].meals.map(\.id), [meals[1].id, meals[0].id, meals[2].id, meals[3].id])
        XCTAssertTrue(sections[1].meals.isEmpty)
        XCTAssertEqual(sections[0].meals.count, 4)
    }

    func testMealHomeWeekRangeChineseMonthAndDynamicScopeTitles() {
        let sameMonth = ["2026-11-23", "2026-11-24", "2026-11-25", "2026-11-26", "2026-11-27", "2026-11-28", "2026-11-29"]
        let crossMonth = ["2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04", "2026-12-05", "2026-12-06"]
        let crossYear = ["2026-12-28", "2026-12-29", "2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02", "2027-01-03"]
        let futureWeek = ["2026-12-07", "2026-12-08", "2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13"]

        XCTAssertEqual(MealHomePresentation.conciseWeekRange(days: sameMonth), "11/23–29")
        XCTAssertEqual(MealHomePresentation.conciseWeekRange(days: crossMonth), "11/30–12/6")
        XCTAssertEqual(MealHomePresentation.chineseMonthHeader(days: sameMonth), "2026年11月")
        XCTAssertEqual(MealHomePresentation.chineseMonthHeader(days: crossMonth), "2026年11–12月")
        XCTAssertEqual(MealHomePresentation.chineseMonthHeader(days: crossYear), "2026年12月–2027年1月")

        let today = "2026-12-06"
        XCTAssertEqual(MealHomePresentation.scopeTitle(scope: .week(anchor: noon), days: crossMonth, todayKey: today), "本周餐食")
        XCTAssertEqual(MealHomePresentation.scopeTitle(scope: .week(anchor: noon), days: sameMonth, todayKey: today), "当周餐食")
        XCTAssertEqual(MealHomePresentation.scopeTitle(scope: .day(today), days: crossMonth, todayKey: today), "今天的餐食")
        XCTAssertEqual(MealHomePresentation.scopeTitle(scope: .day("2026-11-23"), days: sameMonth, todayKey: today), "2026-11-23 餐食")
        XCTAssertTrue(MealHomePresentation.isEntireWeekFuture(days: futureWeek, todayKey: today))
        XCTAssertFalse(MealHomePresentation.isEntireWeekFuture(days: crossMonth, todayKey: today))

        let tz = TimeZone(identifier: "Asia/Shanghai")!
        XCTAssertEqual(MealHomePresentation.compactDateTitle("2026-12-06", todayKey: today, timeZone: tz), "今天 · 12月6日")
        XCTAssertEqual(MealHomePresentation.compactDateTitle("2026-12-05", todayKey: today, timeZone: tz), "昨天 · 12月5日")
        XCTAssertEqual(MealHomePresentation.compactDateTitle("2026-11-23", todayKey: today, timeZone: tz), "周一 · 11月23日")

        let base = MealLocalDay.date("2026-12-06", timeZone: tz)!
        let shiftedBack = MealHomePresentation.shiftedAnchor(from: base, weeks: -2, timeZone: tz)
        XCTAssertEqual(MealLocalDay.string(for: shiftedBack, timeZone: tz), "2026-11-22")
    }

    func testMealHomeWeekMetricsHonestStatusAndReviewSubtitle() throws {
        let week = ["2026-11-23", "2026-11-24", "2026-11-25", "2026-11-26", "2026-11-27", "2026-11-28", "2026-11-29"]
        let empty = MealHomePresentation.weekMetrics(meals: [], days: week)
        XCTAssertEqual(empty.statusLabel(isFutureScope: false), "尚未记录")
        XCTAssertEqual(empty.statusLabel(isFutureScope: true), "不可录入")
        XCTAssertEqual(MealHomePresentation.reviewSubtitle(metrics: empty, isCurrentWeek: true), "查看历史覆盖与导入评估")

        let m1 = MealEntry(date: noon, mealType: .breakfast, name: "蛋白粉加牛奶", calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
        m1.recordedLocalDay = "2026-11-23"
        m1.nutritionKnown = false
        m1.knownNutritionFieldsRaw = ""
        let attachments = (0..<2).map { idx in
            MealPhotoAttachment(id: UUID(), relativePath: "p\(idx).jpg", sha256: "abc\(idx)", byteCount: 123, capturedAt: noon, localDay: "2026-11-23", timeZoneIdentifier: "Asia/Shanghai")
        }
        m1.mealPhotosJSON = String(data: try JSONEncoder().encode(attachments), encoding: .utf8)

        let voided = MealEntry(date: noon, mealType: .lunch, name: "作废记录", calories: 500, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
        voided.recordedLocalDay = "2026-11-24"
        voided.isVoided = true

        let metrics = MealHomePresentation.weekMetrics(meals: [m1, voided], days: week)
        XCTAssertEqual(metrics.activeDayCount, 1)
        XCTAssertEqual(metrics.mealCount, 1)
        XCTAssertEqual(metrics.photoCount, 2)
        XCTAssertEqual(metrics.statusLabel(isFutureScope: false), "热量未估算")
        XCTAssertNil(MealHomePresentation.calorieBadgeText(for: m1))
        XCTAssertEqual(MealHomePresentation.reviewSubtitle(metrics: metrics, isCurrentWeek: false), "导出当周 2 张原图 · 导入 AI 评估")
        XCTAssertEqual(MealHomePresentation.reviewSubtitle(metrics: metrics, isCurrentWeek: true), "导出本周 2 张原图 · 导入 AI 评估")
    }

    func testMealHomeLatestRecordedDayHintAndStreakRuns() throws {
        let currentWeek: Set<String> = ["2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04", "2026-12-05", "2026-12-06"]
        let older = MealEntry(date: noon, mealType: .lunch, name: "旧记录", calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
        older.recordedLocalDay = "2026-11-13"

        let recent1 = MealEntry(date: noon, mealType: .breakfast, name: "蛋白粉", calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
        recent1.recordedLocalDay = "2026-11-23"
        let recentPhotos = [MealPhotoAttachment(id: UUID(), relativePath: "a.jpg", sha256: "h1", byteCount: 10, capturedAt: noon, localDay: "2026-11-23", timeZoneIdentifier: "Asia/Shanghai")]
        recent1.mealPhotosJSON = String(data: try JSONEncoder().encode(recentPhotos), encoding: .utf8)

        let voidedNewer = MealEntry(date: noon, mealType: .dinner, name: "已撤销", calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
        voidedNewer.recordedLocalDay = "2026-11-29"
        voidedNewer.isVoided = true

        let future = MealEntry(date: noon, mealType: .dinner, name: "未来", calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
        future.recordedLocalDay = "2026-12-08"

        let hint = MealHomePresentation.latestRecordedDayHint(
            meals: [older, recent1, voidedNewer, future],
            excludingDays: currentWeek,
            todayKey: "2026-12-06"
        )
        XCTAssertEqual(hint?.dayKey, "2026-11-23")
        XCTAssertEqual(hint?.shortDateLabel, "11/23")
        XCTAssertEqual(hint?.mealCount, 1)
        XCTAssertEqual(hint?.photoCount, 1)
        XCTAssertEqual(hint?.statusSummary, "1 餐 · 1 张照片 · 未评估")

        let days = ["2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04", "2026-12-05", "2026-12-06"]
        let runs = MealHomePresentation.streakRuns(
            days: days,
            mealCountsByDay: ["2026-11-30": 2, "2026-12-01": 1, "2026-12-02": 3, "2026-12-05": 1],
            todayKey: "2026-12-06"
        )
        XCTAssertEqual(runs, [PeakCalendarStreakRun(startColumn: 0, endColumn: 2)])
    }
}
