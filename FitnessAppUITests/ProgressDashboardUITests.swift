import XCTest

final class ProgressDashboardUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(empty: Bool = false, large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-progress-native"]
        if empty { app.launchArguments.append("--ui-testing-progress-native-empty") }
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["主导航-进展"].waitForExistence(timeout: 20))
        app.buttons["主导航-进展"].tap()
        XCTAssertTrue(app.buttons["进展-身体"].waitForExistence(timeout: 8))
        return app
    }
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 {
            if element.isHittable { return }
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }
    private func capture(_ title: String, _ app: XCUIApplication) {
        Thread.sleep(forTimeInterval: 0.7)
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }
    private func assertTouchTarget(_ element: XCUIElement) {
        XCTAssertTrue(element.isHittable)
        XCTAssertGreaterThanOrEqual(element.frame.width, 44)
        XCTAssertGreaterThanOrEqual(element.frame.height, 44)
    }
    private func verifyOriginalRecordRoutes(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-coach-ready"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["主导航-进展"].waitForExistence(timeout: 20))
        app.buttons["主导航-进展"].tap()
        for id in ["进展-训练", "进展-身体"] { assertTouchTarget(app.buttons[id]) }
        app.buttons["进展-身体"].tap()
        XCTAssertTrue(app.buttons["进展-7日均重"].waitForExistence(timeout: 5))
        app.buttons["进展-训练"].tap()
        let more = app.buttons["进展-更多"]
        assertTouchTarget(more); more.tap()
        XCTAssertTrue(app.buttons["训练历史"].waitForExistence(timeout: 5))
        app.buttons["训练历史"].tap()
        XCTAssertTrue(app.navigationBars["训练历史"].waitForExistence(timeout: 5))
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "训练历史-记录-", "下肢综合 · 隔离测试"))
        XCTAssertEqual(rows.count, 1, "隔离 fixture 只有这一场力量训练")
        let rowID = rows.firstMatch.identifier
        XCTAssertNotNil(UUID(uuidString: String(rowID.dropFirst("训练历史-记录-".count))))
        reveal(rows.firstMatch, in: app); rows.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["训练总结"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["复盘-次晨恢复"].exists)
        XCTAssertTrue(app.buttons["复盘-下一次计划"].exists)
        XCTAssertFalse(app.buttons["反馈-下一步或保存"].exists)
        let raw = app.buttons["原始记录"]
        reveal(raw, in: app); raw.tap()
        let edit = app.buttons["编辑历史"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["测试腿举"].exists)
        app.buttons["主导航-我的"].tap()
        let history = app.buttons["训练历史"]
        XCTAssertTrue(history.waitForExistence(timeout: 5)); reveal(history, in: app); history.tap()
        XCTAssertTrue(app.navigationBars["训练历史"].waitForExistence(timeout: 5))
        let sameRow = app.buttons[rowID]
        XCTAssertTrue(sameRow.exists); reveal(sameRow, in: app); sameRow.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["复盘-下一次计划"].exists)
        edit.tap()
        XCTAssertTrue(app.navigationBars["编辑历史训练"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["历史训练名称"].exists)
        app.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
    }
    func testProgressSummaryAndProfileOriginalRecordKeepSameSession() {
        verifyOriginalRecordRoutes(large: false)
    }
    func testLargestTypeSummaryOriginalRecordAndSegmentsRemainReachable() {
        verifyOriginalRecordRoutes(large: true)
    }
    func testTrainingBodyAndMuscleEvidence() {
        let app = launch()
        XCTAssertTrue(app.buttons["进展-工作组"].exists)
        capture("progress-training", app)
        if app.frame.height >= 800 {
            let figure = app.descendants(matching: .any)["进展-人体肌群图"].firstMatch
            XCTAssertTrue(figure.exists)
            XCTAssertLessThan(figure.frame.maxY, app.buttons["主导航-进展"].frame.minY)
        }
        app.buttons["进展-身体"].tap()
        XCTAssertTrue(app.buttons["进展-7日均重"].waitForExistence(timeout: 5))
        capture("progress-body", app)
        if app.frame.height >= 800 { XCTAssertTrue(app.buttons["进展-体脂"].isHittable) }
        app.buttons["进展-7日均重"].tap()
        XCTAssertTrue(app.navigationBars["自然日均重与记录日期"].waitForExistence(timeout: 5))
        capture("progress-body-source", app); app.buttons["进展-来源关闭"].tap()
        app.buttons["进展-训练"].tap()
        app.buttons["进展-工作组"].tap()
        XCTAssertTrue(app.navigationBars["实际工作组"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "组 ID")).firstMatch.exists)
        app.buttons["进展-来源关闭"].tap()
        let muscle = app.buttons["进展-肌群-胸部"]
        reveal(muscle, in: app); capture("progress-muscles", app); muscle.tap()
        XCTAssertTrue(app.navigationBars["胸部 · 工作组来源"].waitForExistence(timeout: 5))
        capture("progress-muscle-source", app)
    }
    func testOriginalMoreDestinations() {
        let destinations = [("训练历史", "训练历史"), ("原统计与趋势", "训练趋势"), ("目标与周期", "目标与周期"), ("肌群统计", "实际训练分布"), ("身体记录与录入", "身体数据")]
        for (entry, title) in destinations {
            let app = launch()
            app.buttons["进展-更多"].tap()
            XCTAssertTrue(app.buttons[entry].waitForExistence(timeout: 5)); app.buttons[entry].tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 8))
            app.terminate()
        }
    }
    func testEmptyTrainingAndBodyKeepUnknownAndEntry() {
        let app = launch(empty: true)
        XCTAssertTrue(app.staticTexts["完成力量训练后查看动作表现"].exists)
        capture("progress-empty-training", app)
        app.buttons["进展-身体"].tap()
        XCTAssertTrue(app.staticTexts["尚无实测记录"].waitForExistence(timeout: 5))
        capture("progress-empty-body", app)
        let entry = app.buttons["记录与查看身体数据"]
        reveal(entry, in: app); XCTAssertTrue(entry.isHittable)
        entry.tap(); XCTAssertTrue(app.navigationBars["身体数据"].waitForExistence(timeout: 5))
        let all = app.buttons["身体历史-查看全部"]
        reveal(all, in: app)
        all.tap()
        XCTAssertTrue(app.navigationBars["全部身体记录"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["暂无身体记录"].exists)
        capture("body-history-empty", app)
    }
    func testAccessibilitySizeBodyAndOriginalEntries() {
        let app = launch(large: true)
        capture("progress-large-training", app)
        app.buttons["进展-身体"].tap()
        let waist = app.buttons["进展-腰围"]
        reveal(waist, in: app); capture("progress-large-body", app); waist.tap()
        XCTAssertTrue(app.navigationBars["腰围实测"].waitForExistence(timeout: 5))
        app.buttons["进展-来源关闭"].tap()
        app.scrollViews.firstMatch.swipeDown(); app.scrollViews.firstMatch.swipeDown(); app.scrollViews.firstMatch.swipeDown(); app.scrollViews.firstMatch.swipeDown()
        let more = app.buttons["进展-更多"]
        if !more.isHittable { app.scrollViews.firstMatch.swipeDown() }
        assertTouchTarget(more)
        more.tap(); XCTAssertTrue(app.buttons["目标与周期"].waitForExistence(timeout: 5))
        capture("progress-large-original-entries", app)
        app.buttons["目标与周期"].tap()
        XCTAssertTrue(app.navigationBars["目标与周期"].waitForExistence(timeout: 5))
    }
    func testRealPersistentCopyTrainingBodyAndSourcesWithoutFixture() throws {
        guard ProcessInfo.processInfo.environment["XFIT_PROGRESS_REAL_COPY"] == "1" else {
            throw XCTSkip("Requires a separately prepared persistent phone-data copy.")
        }
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["主导航-进展"].waitForExistence(timeout: 20))
        app.buttons["主导航-进展"].tap()
        XCTAssertTrue(app.buttons["进展-本周执行"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["进展-工作组"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["进展-人体肌群图"].firstMatch.exists)
        capture("progress-real-copy-training", app)
        app.buttons["进展-身体"].tap()
        XCTAssertTrue(app.buttons["进展-身体趋势图"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "最新记录 ·")).firstMatch.exists)
        if ProcessInfo.processInfo.environment["XFIT_PROGRESS_EXPECT_EMPTY_WEIGHT_WINDOW"] == "1" {
            XCTAssertTrue(app.staticTexts["近 4 周暂无体重记录"].exists)
        }
        XCTAssertTrue(app.buttons["进展-7日均重"].exists)
        XCTAssertTrue(app.buttons["进展-身体录入"].exists)
        let bodyFat = app.buttons["进展-体脂"]
        reveal(bodyFat, in: app)
        XCTAssertTrue(bodyFat.exists)
        capture("progress-real-copy-body", app)
        let mean = app.buttons["进展-7日均重"]
        mean.tap()
        XCTAssertTrue(app.navigationBars["自然日均重与记录日期"].waitForExistence(timeout: 5))
        capture("progress-real-copy-body-source", app)
        app.buttons["进展-来源关闭"].tap()
        XCTAssertTrue(app.buttons["进展-7日均重"].waitForExistence(timeout: 5))
        app.terminate()
    }
}
