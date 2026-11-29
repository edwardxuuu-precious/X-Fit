import XCTest

final class MealPhotoUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(cameraFixture: Bool = false, large: Bool = false, weekFixture: Bool = false, missingTime: Bool = false, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview", "--ui-testing-meal-camera-unavailable"]
        if cameraFixture { app.launchArguments.append("--ui-testing-meal-camera-fixture") }
        if weekFixture { app.launchArguments.append("--ui-testing-meal-week-fixture") }
        if missingTime { app.launchArguments.append("--ui-testing-meal-camera-missing-time") }
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launchArguments += extra
        app.launch()
        XCTAssertTrue(app.xfitTabButtons["饮食"].waitForExistence(timeout: 15))
        app.xfitTabButtons["饮食"].tap()
        return app
    }
    private func captureFixture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "meal-fixture-\(name)"; attachment.lifetime = .keepAlways; add(attachment)
    }
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<10 { if element.isHittable { return }; app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
    private func openCamera(in app: XCUIApplication) {
        let camera = app.buttons["饮食-拍照记餐"]
        XCTAssertTrue(camera.waitForExistence(timeout: 5)); camera.tap()
    }
    private func rows(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "饮食-餐食-"))
    }

    func testDirectEntriesAndUnavailableCameraLeaveRecordingUntouched() {
        let app = launch()
        openCamera(in: app)
        XCTAssertTrue(app.navigationBars["拍照记录"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["餐食照片-相册"].exists)
        XCTAssertFalse(app.buttons["餐食照片-保存"].isEnabled)
        captureFixture("camera-unavailable", in: app)
        app.buttons["餐食照片-取消"].tap()
        XCTAssertTrue(app.buttons["饮食-手动记录"].waitForExistence(timeout: 5))
        XCTAssertEqual(rows(in: app).count, 0)
        app.buttons["饮食-手动记录"].tap()
        XCTAssertFalse(app.navigationBars["拍照记录"].exists)
        XCTAssertTrue(app.navigationBars.element.waitForExistence(timeout: 5))
        captureFixture("direct-manual", in: app)
    }

    func testManualNutritionFieldAtLargestTypeAcceptsInputAndCanCancel() {
        let app = launch(large: true)
        let manual = app.buttons["饮食-手动记录"]
        reveal(manual, in: app)
        manual.tap()
        XCTAssertTrue(app.navigationBars["记录餐食"].waitForExistence(timeout: 5))
        let calories = app.textFields["餐食-营养-热量"]
        reveal(calories, in: app)
        XCTAssertGreaterThanOrEqual(calories.frame.height, 44)
        captureFixture("manual-nutrition-large", in: app)
        calories.tap()
        calories.typeText("101")
        XCTAssertEqual(calories.value as? String, "101")
        app.navigationBars["记录餐食"].buttons["取消"].tap()
        XCTAssertTrue(manual.waitForExistence(timeout: 5))
        XCTAssertEqual(rows(in: app).count, 0)
    }

    func testThreePhotosCreateOneMealAndAppendKeepsOneMeal() {
        let app = launch(cameraFixture: true)
        openCamera(in: app)
        let save = app.buttons["餐食照片-保存"], more = app.buttons["餐食照片-继续拍摄"]
        XCTAssertTrue(save.waitForExistence(timeout: 5)); XCTAssertTrue(save.isEnabled)
        more.tap(); more.tap()
        XCTAssertEqual(app.staticTexts["餐食照片-待保存数"].label, "3 张照片 · 保存为一餐")
        app.buttons["查看第 1 张照片"].tap()
        XCTAssertTrue(app.images["餐食照片-大图"].exists)
        captureFixture("three-photo-confirmation", in: app)
        save.doubleTap()
        let card = rows(in: app).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5)); reveal(card, in: app)
        XCTAssertEqual(rows(in: app).count, 1)
        card.tap()
        XCTAssertTrue(app.navigationBars["餐食详情"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["餐食详情-照片数"].label, "3 张原照片")
        XCTAssertTrue(app.staticTexts["营养未知 · 尚未评估"].exists)
        app.buttons["查看第 2 张原照片"].tap()
        app.buttons["餐食详情-追加照片"].tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5)); save.tap()
        XCTAssertTrue(app.staticTexts["餐食详情-照片数"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["餐食详情-照片数"].label, "4 张原照片")
        app.buttons["餐食详情-关闭"].tap()
        XCTAssertEqual(rows(in: app).count, 1)
    }

    func testMissingCaptureTimeRequiresExplicitConfirmationAndDraftSurvivesCancel() {
        let app = launch(cameraFixture: true, missingTime: true)
        openCamera(in: app)
        let save = app.buttons["餐食照片-保存"]
        XCTAssertTrue(save.waitForExistence(timeout: 5)); XCTAssertFalse(save.isEnabled)
        let confirm = app.buttons["餐食照片-确认时间"]
        reveal(confirm, in: app); confirm.tap(); XCTAssertTrue(save.isEnabled)
        app.buttons["餐食照片-取消"].tap()
        XCTAssertTrue(app.buttons["继续编辑"].waitForExistence(timeout: 5)); app.buttons["继续编辑"].tap()
        XCTAssertTrue(save.isEnabled)
        XCTAssertEqual(app.staticTexts["餐食照片-待保存数"].label, "1 张照片 · 保存为一餐")
    }

    func testCancelledSupplementAndFailedSaveKeepDraft() {
        let app = launch(cameraFixture: true, extra: ["--ui-testing-meal-camera-cancel-after-first", "--ui-testing-meal-save-failure"])
        openCamera(in: app)
        let save = app.buttons["餐食照片-保存"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        app.buttons["餐食照片-继续拍摄"].tap()
        XCTAssertEqual(app.staticTexts["餐食照片-待保存数"].label, "1 张照片 · 保存为一餐")
        save.tap()
        XCTAssertTrue(app.alerts["无法保存照片"].waitForExistence(timeout: 5))
        app.alerts.buttons["知道了"].tap()
        XCTAssertTrue(save.isEnabled)
        XCTAssertEqual(app.staticTexts["餐食照片-待保存数"].label, "1 张照片 · 保存为一餐")
    }

    func testWeekDayScopeKeepsSameTypeMealsSnackAndUnknownTime() {
        let app = launch(weekFixture: true)
        let dates = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "饮食-周日期-"))
        XCTAssertEqual(dates.count, 7)
        let today = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label ENDSWITH %@", "饮食-周日期-", "3条餐食")).firstMatch
        XCTAssertTrue(today.exists); today.tap()
        XCTAssertEqual(rows(in: app).count, 3)
        let first = rows(in: app).firstMatch; reveal(first, in: app); first.tap()
        XCTAssertTrue(app.navigationBars["餐食详情"].waitForExistence(timeout: 5))
        app.buttons["餐食详情-关闭"].tap()
        XCTAssertEqual(rows(in: app).count, 3)
        let back = app.buttons["饮食-回本周"]
        for _ in 0..<6 { if back.isHittable { break }; app.swipeDown() }
        back.tap()
        XCTAssertGreaterThanOrEqual(rows(in: app).count, 3)
        captureFixture("week-same-type-and-snack", in: app)
    }

    func testAccessibilityBottomButtonsRemainEqualAndReachable() {
        let app = launch(cameraFixture: true, large: true)
        openCamera(in: app)
        let save = app.buttons["餐食照片-保存"], more = app.buttons["餐食照片-继续拍摄"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isHittable); XCTAssertTrue(more.isHittable)
        XCTAssertEqual(save.frame.width, more.frame.width, accuracy: 1)
        XCTAssertEqual(save.frame.height, more.frame.height, accuracy: 1)
        XCTAssertGreaterThanOrEqual(save.frame.height, 56)
        captureFixture("accessibility-bottom-actions", in: app)
        for element in [save, more, app.images["餐食照片-大图"], app.buttons["移除当前照片"]] {
            XCTAssertGreaterThanOrEqual(element.frame.minX, app.frame.minX, element.identifier)
            XCTAssertLessThanOrEqual(element.frame.maxX, app.frame.maxX, element.identifier)
        }
        let date = app.descendants(matching: .any)["餐食照片-记录日期"].firstMatch
        reveal(date, in: app)
        XCTAssertGreaterThanOrEqual(date.frame.minX, app.frame.minX)
        XCTAssertLessThanOrEqual(date.frame.maxX, app.frame.maxX)
        XCTAssertTrue(save.isHittable); XCTAssertTrue(more.isHittable)
        captureFixture("accessibility-date-controls", in: app)
    }

    func testMissingPhotoNeverReusesPreviousLargeImage() {
        let app = launch(weekFixture: true, extra: ["--ui-testing-meal-corrupt-photo"])
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "饮食-餐食-", "照片损坏测试")).firstMatch
        reveal(row, in: app); row.tap()
        XCTAssertTrue(app.navigationBars["餐食详情"].waitForExistence(timeout: 5))
        let large = app.descendants(matching: .any)["餐食详情-大图"].firstMatch
        let unavailable = large.staticTexts["餐食照片暂不可用，原记录仍保留"]
        XCTAssertFalse(unavailable.exists)
        app.buttons["查看第 2 张原照片"].tap()
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        captureFixture("missing-photo-is-not-previous-image", in: app)
        app.buttons["查看第 1 张原照片"].tap()
        XCTAssertTrue(unavailable.waitForNonExistence(timeout: 5))
    }

    func testWeekReviewEntryShowsRecordingCoverageWithoutInventingCalories() {
        let app = launch(large: true)
        let review = app.buttons["饮食-餐食周回顾"]
        reveal(review, in: app); review.tap()
        XCTAssertTrue(app.navigationBars["餐食周回顾"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["餐食周回顾-覆盖说明"].exists)
        let export = app.buttons["餐食周回顾-导出"]
        reveal(export, in: app); XCTAssertFalse(export.isEnabled)
        XCTAssertFalse(app.staticTexts["0 kcal"].exists)
    }
}
