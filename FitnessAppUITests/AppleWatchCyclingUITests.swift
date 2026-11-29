import XCTest

final class AppleWatchCyclingUITests: XCTestCase {
    private let outdoor = "5757453A-DB25-4F09-A464-AC9CA9323292"
    private let indoor = "C23F2CEA-C974-4BC9-A6DA-EA048A37EA31"
    private let manual = "48ED0C82-BAF4-43C4-87B2-A53C1C2CEB08"

    func testSettingsOptInDisplaysStrengthAndWatchRidesAndRefreshesOnReturn() {
        let app = launch()
        XCTAssertFalse(watchCard(outdoor, in: app).exists)
        enableCycling(in: app)

        let outdoorRecord = app.buttons["训练-查看 Apple Watch 骑行-" + outdoor]
        reveal(outdoorRecord, in: app)
        XCTAssertTrue(app.staticTexts["已完成的力量训练"].exists)
        XCTAssertTrue(watchCard(outdoor, in: app).exists)
        outdoorRecord.tap()
        let details = app.navigationBars["骑行记录"]
        XCTAssertTrue(details.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Apple Watch"].exists)
        XCTAssertTrue(field("开始时间", in: app).label.contains("17:00"))
        XCTAssertTrue(field("运动时长", in: app).label.contains("45"))
        XCTAssertEqual(field("距离", in: app).label, "12.5 公里")
        XCTAssertEqual(field("平均心率", in: app).label, "142 次/分")
        details.buttons.firstMatch.tap()

        XCUIDevice.shared.press(.home)
        app.activate()
        let indoorRecord = app.buttons["训练-查看 Apple Watch 骑行-" + indoor]
        reveal(indoorRecord, in: app)
        XCTAssertTrue(indoorRecord.isHittable)
        XCTAssertEqual(app.buttons.matching(identifier: "训练-查看 Apple Watch 骑行-" + outdoor).count, 1)
        indoorRecord.tap()
        XCTAssertTrue(app.navigationBars["骑行记录"].waitForExistence(timeout: 6))
        XCTAssertEqual(field("距离", in: app).label, "暂无数据")
        XCTAssertEqual(field("平均心率", in: app).label, "暂无数据")
    }

    func testWatchRideIsReachableOnItsOwn() {
        let app = launch("--ui-testing-watch-cycling-alone")
        enableCycling(in: app)
        XCTAssertTrue(watchCard(outdoor, in: app).waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts["准备开练"].exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "已记录骑行")).firstMatch.exists)
    }

    func testManualConflictWaitsAndLinksToOriginalRecord() {
        let app = launch("--ui-testing-watch-cycling-manual")
        enableCycling(in: app)

        let review = app.buttons["训练-查看 Apple Watch 骑行-" + outdoor]
        reveal(review, in: app)
        XCTAssertTrue(watchCard(outdoor, in: app).staticTexts["待确认是否为同一趟"].exists)
        XCTAssertTrue(app.buttons["训练-查看记录-" + manual].exists)
        XCTAssertTrue(app.staticTexts["2 项"].exists)
        review.tap()
        let link = app.buttons["骑行-关联手填记录-" + manual]
        reveal(link, in: app)
        XCTAssertTrue(app.buttons["骑行-作为另一趟"].exists)
        link.tap()

        let original = app.buttons["骑行-查看原手填记录"]
        reveal(original, in: app)
        XCTAssertTrue(original.isHittable)
        original.tap()
        XCTAssertTrue(app.staticTexts["44"].waitForExistence(timeout: 6))
    }

    private func launch(_ option: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-watch-cycling"] + (option.map { [$0] } ?? [])
        app.launch()
        XCTAssertTrue(app.buttons["主导航-训练"].waitForExistence(timeout: 15))
        return app
    }

    private func enableCycling(in app: XCUIApplication) {
        app.buttons["主导航-我的"].tap()
        app.buttons["打开设置"].tap()
        let setting = app.switches["设置-同步 Apple Watch 骑行"]
        reveal(setting, in: app)
        XCTAssertEqual(setting.value as? String, "0")
        setting.tap()
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: setting)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 6), .completed)
        app.buttons["主导航-训练"].tap()
    }

    private func watchCard(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["训练-Apple Watch 骑行-" + id].firstMatch
    }

    private func field(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts["Apple Watch 骑行-" + name].firstMatch
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<5 {
            if element.isHittable { return }
            scroll.swipeUp()
        }
        XCTAssertTrue(element.isHittable, "Missing or unreachable: \(element)")
    }
}
