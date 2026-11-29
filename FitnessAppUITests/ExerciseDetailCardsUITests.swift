import XCTest

final class ExerciseDetailCardsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testCardsSeparateActualHistoryPlanAndOriginalSource() {
        verifyCards(largestType: false)
    }

    func testCardsAndCompleteSourceRemainReachableAtLargestType() {
        verifyCards(largestType: true)
    }

    func testTrainingOpensPersonalTechniqueWithoutAnExternalLinkAndKeepsInputs() {
        let app = launch(technique: true)
        let raw = "绳索反向飞鸟"
        let toggle = app.buttons["切换动作-" + raw]
        reveal(toggle, in: app); toggle.tap()
        let weight = app.textFields["actual-weight-" + raw + "-1"]
        reveal(weight, in: app)
        let before = weight.value as? String
        let detail = app.buttons["active-exercise-details-" + raw]
        reveal(detail, in: app); detail.tap()
        let link = app.buttons["动作说明与演示"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertTrue(link.isHittable)
        link.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["个人动作显示名"].firstMatch.label, "站姿双臂交叉反向飞鸟")
        for section in ["怎么做", "动作细节", "注意事项"] {
            let heading = app.descendants(matching: .any)[section].firstMatch
            for _ in 0..<6 where !heading.isHittable { app.swipeUp() }
            XCTAssertTrue(heading.isHittable, section)
        }
        XCTAssertFalse(app.staticTexts["尚未关联动作说明"].exists)
        capture("exercise-technique-rear-fly", in: app)
        app.buttons["完成"].firstMatch.tap()
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertEqual(weight.value as? String, before)
    }

    func testSavedPlanOpensTheSamePersonalTechnique() {
        let app = launch(technique: true, startWorkout: false)
        let plan = app.buttons["训练-查看计划"]
        XCTAssertTrue(plan.waitForExistence(timeout: 10)); plan.tap()
        let explanation = app.buttons["计划-动作说明-绳索反向飞鸟"]
        for _ in 0..<6 where !explanation.isHittable { app.swipeUp() }
        XCTAssertTrue(explanation.isHittable); explanation.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["个人动作显示名"].firstMatch.label, "站姿双臂交叉反向飞鸟")
        app.buttons["完成"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
    }

    func testReadsTechniqueInPersonalCatalogWithoutSelectingTheExercise() {
        let app = launch(technique: true)
        let more = app.buttons["训练更多操作"]
        XCTAssertTrue(more.waitForExistence(timeout: 5)); more.tap()
        let add = app.buttons["临时加动作"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5)); add.tap()
        XCTAssertTrue(app.navigationBars["添加临时动作"].waitForExistence(timeout: 5))
        let menu = app.buttons["exercise-definition-menu-Abductor"]
        for _ in 0..<8 where !menu.isHittable { app.swipeUp() }
        XCTAssertTrue(menu.isHittable); menu.tap()
        let showTechnique = app.buttons["怎么做和注意事项"].firstMatch
        XCTAssertTrue(showTechnique.waitForExistence(timeout: 5)); showTechnique.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["怎么做"].firstMatch.exists)
        app.navigationBars["动作说明"].buttons["完成"].tap()
        XCTAssertTrue(app.navigationBars["添加临时动作"].waitForExistence(timeout: 5))
    }

    func testMissingHistoryAndUnlinkedExplanationRemainHonest() {
        let app = launch()
        let raw = "Leg Curl（本次变式待确认）"
        let toggle = app.buttons["切换动作-" + raw]
        reveal(toggle, in: app); toggle.tap()
        let detail = app.buttons["active-exercise-details-" + raw]
        reveal(detail, in: app); detail.tap()
        let missing = app.descendants(matching: .any)["上次实际为空-" + raw].firstMatch
        reveal(missing, in: app); XCTAssertTrue(missing.exists)
        let link = app.buttons["动作说明与演示"]
        reveal(link, in: app); link.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["尚未关联动作说明"].exists)
        XCTAssertEqual(app.staticTexts["个人动作显示名"].firstMatch.label, "站姿腿弯举")
        app.buttons["完成"].firstMatch.tap()
        XCTAssertTrue(app.textFields["actual-weight-" + raw + "-1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["rir-" + raw + "-1"].exists)
    }

    private func verifyCards(largestType: Bool) {
        let app = launch(largestType: largestType)
        let raw = "Leg Curl"
        let weight = app.textFields["actual-weight-" + raw + "-1"]
        XCTAssertEqual(weight.value as? String, "20")
        let detail = app.buttons["active-exercise-details-" + raw]
        reveal(detail, in: app); detail.tap()
        XCTAssertTrue(app.staticTexts["个人动作显示名"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["个人动作显示名"].label, "站姿腿弯举")
        let guidance = app.descendants(matching: .any)["详情记录提示-" + raw + "-次数"].firstMatch
        XCTAssertTrue(guidance.waitForExistence(timeout: 5))
        reveal(guidance, in: app); XCTAssertTrue(guidance.label.contains("每侧计次"))
        XCTAssertFalse(app.staticTexts["训练说明全文-" + raw].exists)
        capture(largestType ? "detail-cards-largest" : "detail-cards-normal", in: app)
        let lastHistory = app.descendants(matching: .any)["详情历史组-" + raw + "-4"].firstMatch
        reveal(lastHistory, in: app)
        XCTAssertTrue(lastHistory.label.contains("35 kg × 6"))
        let plan = app.buttons["详情本次计划-" + raw]
        reveal(plan, in: app); plan.tap()
        let lastPlan = app.descendants(matching: .any)["详情计划组-" + raw + "-4"].firstMatch
        reveal(lastPlan, in: app)
        XCTAssertTrue(lastPlan.label.contains("重量 30 kg，次数 8"))
        XCTAssertTrue(lastPlan.label.contains("计划重量未注明 · 计划次数单边"))
        let lastTarget = app.staticTexts["完整训练目标-" + raw + "-4"]
        reveal(lastTarget, in: app)
        XCTAssertTrue(lastTarget.label.contains("30 × 8"))
        XCTAssertTrue(lastTarget.label.contains("休息"))
        XCTAssertFalse(lastTarget.label.contains("RIR"))
        let source = app.buttons["动作原始记录-" + raw]
        reveal(source, in: app); source.tap()
        let original = app.staticTexts["训练说明全文-" + raw]
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        reveal(original, in: app)
        XCTAssertTrue(original.label.contains("旧两种侧别仍unknown"))
        XCTAssertTrue(original.label.hasSuffix("最后一条：真实余力不从目标复制。"))
        XCTAssertEqual(app.staticTexts["个人动作原始名称"].label, raw)
        capture(largestType ? "detail-source-largest" : "detail-source-normal", in: app)
        let settings = app.buttons["详情记录设置-" + raw]
        reveal(settings, in: app); settings.tap()
        let side = app.descendants(matching: .any)["active-measurement-side-" + raw]
        reveal(side, in: app)
        XCTAssertTrue(side.buttons["未注明"].isSelected)
        XCTAssertFalse(app.buttons["了解 RIR"].exists)
        app.buttons["关闭动作详情"].tap()
        reveal(weight, scrollingUp: false, in: app)
        XCTAssertEqual(weight.value as? String, "20")
        for (index, expected) in [("20", "14"), ("25", "12"), ("30", "10"), ("35", "6")].enumerated() {
            let row = app.textFields["actual-weight-" + raw + "-\(index + 1)"]
            reveal(row, in: app)
            XCTAssertEqual(row.value as? String, expected.0)
            XCTAssertEqual(app.textFields["actual-reps-" + raw + "-\(index + 1)"].value as? String, expected.1)
            XCTAssertFalse(app.buttons["rir-" + raw + "-\(index + 1)"].exists)
        }
    }

    private func launch(largestType: Bool = false, technique: Bool = false, startWorkout: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview", "--ui-testing-exercise-detail-cards"]
        if largestType {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        if technique { app.launchArguments.append("--ui-testing-exercise-technique") }
        app.launch()
        guard startWorkout else { return app }
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        XCTAssertTrue(app.textFields["actual-weight-Leg Curl-1"].waitForExistence(timeout: 8))
        return app
    }

    private func reveal(_ element: XCUIElement, scrollingUp: Bool = true, in app: XCUIApplication) {
        let inDetails = app.scrollViews["workout-exercise-details-scroll"].firstMatch.exists
        for _ in 0..<50 {
            let details = app.scrollViews["workout-exercise-details-scroll"].firstMatch
            if inDetails && !details.exists {
                XCTFail("滚动时离开了动作详情")
                return
            }
            let scroll = inDetails ? details : app.scrollViews["active-workout-scroll"].firstMatch
            XCTAssertTrue(scroll.exists)
            let top = max(scroll.frame.minY, app.navigationBars.firstMatch.frame.maxY) + 8
            let navigation = app.otherElements["主导航"]
            let bottom = min(scroll.frame.maxY, !details.exists && navigation.exists ? navigation.frame.minY : app.frame.maxY) - 8
            var upward = scrollingUp
            var distance: CGFloat = 160
            if element.exists {
                let frame = element.frame
                if frame.height > bottom - top {
                    if frame.maxY <= bottom && frame.maxY >= top + 44 { return }
                    upward = frame.maxY > bottom
                    distance = abs(frame.maxY - bottom) + 8
                } else {
                    let readable = element.elementType == .staticText || element.elementType == .other || element.isHittable
                    if readable && frame.minY >= top && frame.maxY <= bottom { return }
                    upward = frame.minY >= top
                    distance = upward ? frame.maxY - bottom + 8 : top - frame.minY + 8
                }
            }
            distance = max(24, min(160, distance))
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let startY = (top + bottom) / 2
            let start = origin.withOffset(CGVector(dx: scroll.frame.minX + 8, dy: startY))
            let end = origin.withOffset(CGVector(dx: scroll.frame.minX + 8, dy: startY + (upward ? -distance : distance)))
            start.press(forDuration: 0.01, thenDragTo: end,
                withVelocity: 200, thenHoldForDuration: 0.2)
        }
        XCTFail("详情内容未进入可读区域：\(element)")
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
}
