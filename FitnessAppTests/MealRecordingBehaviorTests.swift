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
}
