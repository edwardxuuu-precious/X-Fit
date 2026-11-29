import XCTest

final class CoachWeekUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func openCoach(additionalArguments: [String] = [], expandAdjustments: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-week", "--ui-testing-coach-week-flow-future"] + additionalArguments
        app.launch()
        let profile = app.buttons["主导航-我的"]
        XCTAssertTrue(profile.waitForExistence(timeout: 15))
        profile.tap()
        let link = app.buttons["我的-整周训练教练"]
        reveal(link, app)
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        XCTAssertTrue(app.navigationBars["周计划"].waitForExistence(timeout: 5))
        if expandAdjustments {
            let adjustments = app.buttons["本周调整（可选）"]
            reveal(adjustments, app); adjustments.tap()
        }
        return app
    }

    func testDefaultFlowShowsPreviewAndActionableMissingItems() {
        let app = openCoach(expandAdjustments: false)
        let generate = app.buttons["整周教练-生成"]
        XCTAssertTrue(generate.isHittable)
        XCTAssertFalse(app.switches["本周自定七日目标例外"].exists)
        capture("week-setup", app)
        generate.tap()
        XCTAssertTrue(app.otherElements["周计划-预览"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["周计划-处理问题"].isHittable)
        XCTAssertFalse(app.buttons["整周教练-确认"].exists)
        capture("week-preview", app)
        openIssues(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "跳绳候选缺1次")).firstMatch.exists)
        XCTAssertTrue(app.buttons["核对本周目标与腹部例外"].firstMatch.exists)
        capture("week-actionable-issues", app)
        let dates = app.buttons["查看相关日期并调整"].firstMatch
        XCTAssertTrue(dates.waitForExistence(timeout: 5))
        dates.tap()
        XCTAssertTrue(app.navigationBars["选择要调整的一天"].waitForExistence(timeout: 5))
        capture("week-select-adjustment-day", app)
    }

    func testScheduledOverviewOpensOnlySelectedWeekAndAdjustsWithFourIssues() throws {
        let app = openCoach(additionalArguments: ["--ui-testing-coach-week-scheduled-overview", "--ui-testing-coach-week-alternating"],
            expandAdjustments: false)
        let retained = app.staticTexts["周计划-已保留课次"]
        let viewSchedule = app.buttons["周计划-查看本周日程"]
        XCTAssertTrue(retained.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(retained.label, "5 节课已保留")
        XCTAssertFalse(app.buttons["整周教练-生成"].exists)
        XCTAssertFalse(app.buttons["周计划-处理问题"].exists)
        capture("week-scheduled-overview", app)

        viewSchedule.tap()
        XCTAssertTrue(app.navigationBars["训练日程"].waitForExistence(timeout: 5))
        let range = app.staticTexts["日程-本周范围"]
        XCTAssertTrue(range.exists)
        let endpoints = range.label.components(separatedBy: " 至 ")
        XCTAssertEqual(endpoints.count, 2)
        let monday = try XCTUnwrap(endpoints.first)
        let sunday = try XCTUnwrap(endpoints.last)
        XCTAssertNotEqual(monday.prefix(7), sunday.prefix(7))
        XCTAssertTrue(app.buttons["日程-日期菜单-\(monday)"].exists)
        let actual = app.buttons["实际训练-E055C760-7770-429B-98BC-93A8F2774E24"]
        XCTAssertTrue(actual.exists, app.debugDescription)
        XCTAssertEqual(app.buttons.matching(identifier: actual.identifier).count, 1)
        let label = actual.label
        XCTAssertTrue(label.contains("已完成力量 A"))
        capture("week-scheduled-dates", app)
        reveal(app.buttons["日程-日期菜单-\(sunday)"], app)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "下周力量安排")).firstMatch.exists)
        XCTAssertFalse(app.buttons["日程-回到今天"].exists)

        backToWeek(app)
        XCTAssertEqual(retained.label, "5 节课已保留")
        app.buttons["周计划-历史"].tap()
        XCTAssertTrue(app.staticTexts["还没有本地草案。"].waitForExistence(timeout: 5))
        backToWeek(app)

        app.buttons["周计划-补排或调整"].tap()
        let generate = app.buttons["整周教练-生成"]
        XCTAssertTrue(generate.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["周计划-处理问题"].exists)
        generate.tap()
        let issues = app.buttons["周计划-处理问题"]
        XCTAssertTrue(issues.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertEqual(issues.label, "处理 4 项问题")
        openIssues(app)
        let abdominal = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "腹部每周至少4个不同动作")).firstMatch
        XCTAssertTrue(abdominal.exists, app.debugDescription)
        XCTAssertTrue(app.buttons["周计划-问题日期-\(monday)"].exists)
        let issueRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "周计划-问题日期-"))
        reveal(issueRows.element(boundBy: 2), app)
        XCTAssertEqual(issueRows.count, 3)
        for index in 0..<3 {
            XCTAssertTrue(issueRows.element(boundBy: index).label.contains("实际课型和目标覆盖待核对"))
        }
        capture("week-scheduled-adjustment-issues", app)

        backToWeek(app)
        app.buttons["重新选择本周"].tap()
        XCTAssertEqual(retained.label, "5 节课已保留")
        viewSchedule.tap()
        XCTAssertTrue(actual.waitForExistence(timeout: 5))
        XCTAssertEqual(actual.label, label)
    }

    func testCoach32WeekUsesUpdatedPolicyAndPreservesExistingPlans() {
        let app = openCoach(additionalArguments: ["--ui-testing-coach32", "--ui-testing-coach-week-alternating"], expandAdjustments: false)
        app.buttons["整周教练-生成"].tap()
        let preserved = app.buttons["整周教练-日期-\(day(0))"]
        reveal(preserved, app)
        XCTAssertTrue(preserved.label.contains("保留"), app.debugDescription)
        let friday = app.buttons["整周教练-日期-\(day(4))"]
        revealDayForTap(friday, app)
        XCTAssertTrue(friday.label.contains("8 动作 · 32 工作组"), friday.label)
        friday.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "正常目标")).firstMatch.exists)
        capture("week-coach32-course", app)
        backToWeek(app)
        let review = app.buttons["周计划-前往确认"]
        XCTAssertTrue(review.exists, app.debugDescription); review.tap()
        let consent = app.switches["整周教练-完整审阅"]
        enable(consent, in: app)
        let save = app.buttons["整周教练-确认"]
        XCTAssertTrue(save.isEnabled, app.debugDescription); save.tap()
        XCTAssertTrue(app.staticTexts["周计划-保存成功"].waitForExistence(timeout: 10), app.debugDescription)
        capture("week-coach32-saved", app)
    }

    func testFailedDaySaveRetainsInputAndSuccessfulRetryReturnsNewPreview() {
        let app = openCoach(additionalArguments: ["--ui-testing-coach-week-edit-failure"])
        app.buttons["整周教练-生成"].tap()
        let first = app.buttons["整周教练-日期-\(day(0))"]
        revealDayForTap(first, app); first.tap()
        expandFirstMovement(app)
        let weight = app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH %@", "重量")).firstMatch
        reveal(weight, app); weight.tap()
        let old = weight.value as? String ?? ""
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + "30")
        let reason = app.textFields["整周教练-逐组修改原因"]
        reveal(reason, app); reason.tap(); reason.typeText("本人校准并验证保存恢复")
        let save = app.buttons["保存逐组新版本"]
        reveal(save, app); save.tap()
        XCTAssertTrue(app.navigationBars[day(0)].exists)
        XCTAssertTrue(app.staticTexts["周计划-编辑错误"].exists)
        XCTAssertEqual(weight.value as? String, "30")
        capture("week-save-failed-input-kept", app)
        reveal(save, app); save.tap()
        XCTAssertTrue(app.navigationBars["周计划"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["当前草案版本：第2版"].exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
        capture("week-edit-new-version", app)
    }

    func testLargestTypeKeepsPrimaryActionVisibleAcrossPreview() {
        let app = openCoach(additionalArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], expandAdjustments: false)
        let generate = app.buttons["整周教练-生成"]
        XCTAssertTrue(generate.isHittable)
        XCTAssertGreaterThanOrEqual(generate.frame.minY, app.navigationBars.firstMatch.frame.maxY)
        capture("week-largest-setup", app)
        generate.tap()
        let action = app.buttons["周计划-处理问题"]
        XCTAssertTrue(action.waitForExistence(timeout: 8))
        XCTAssertTrue(action.isHittable)
        XCTAssertLessThanOrEqual(action.frame.maxY, app.frame.maxY)
        capture("week-largest-preview", app)
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }


    private func day(_ offset: Int) -> String {
        var calendar = Calendar(identifier: .iso8601); calendar.timeZone = .current
        var start = calendar.date(byAdding: .day, value: 7, to: calendar.dateInterval(of: .weekOfYear, for: .now)!.start)!
        let formatter = DateFormatter(); formatter.calendar = calendar; formatter.timeZone = .current
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        let anchor = formatter.date(from: "2026-11-16")!
        if !(calendar.dateComponents([.day], from: anchor, to: start).day! / 7).isMultiple(of: 2) {
            start = calendar.date(byAdding: .day, value: 7, to: start)!
        }
        return formatter.string(from: calendar.date(byAdding: .day, value: offset, to: start)!)
    }

    private func input(_ label: String, _ app: XCUIApplication) -> XCUIElement {
        let text = app.textViews[label]
        return text.exists ? text : app.textFields[label]
    }

    private func backToWeek(_ app: XCUIApplication) {
        for _ in 0..<4 where !app.navigationBars["周计划"].exists {
            app.navigationBars.firstMatch.buttons.firstMatch.tap()
        }
        XCTAssertTrue(app.navigationBars["周计划"].exists)
    }

    private func openIssues(_ app: XCUIApplication) {
        if app.navigationBars["处理本周问题"].exists { return }
        backToWeek(app)
        let issues = app.buttons["周计划-处理问题"]
        XCTAssertTrue(issues.exists); issues.tap()
        XCTAssertTrue(app.navigationBars["处理本周问题"].waitForExistence(timeout: 5))
    }

    private func openExceptions(_ app: XCUIApplication) {
        backToWeek(app)
        let entry = app.buttons["周计划-例外入口"]
        reveal(entry, app); entry.tap()
        XCTAssertTrue(app.navigationBars["本周目标调整"].waitForExistence(timeout: 5))
    }

    private func openDetails(_ app: XCUIApplication) {
        backToWeek(app)
        let entry = app.buttons["周计划-详情"]
        reveal(entry, app); entry.tap()
    }

    private func rootLabel(_ app: XCUIApplication) -> String {
        openDetails(app)
        let label = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "草案根 ")).firstMatch
        reveal(label, app); XCTAssertTrue(label.exists)
        let value = String(label.label.prefix { $0 != "；" })
        backToWeek(app)
        return value
    }

    private func expandFirstMovement(_ app: XCUIApplication) {
        let movement = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "展开逐组目标与完整编辑")).firstMatch
        reveal(movement, app); XCTAssertTrue(movement.exists); movement.tap()
    }

    private func assertBlocked(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["周计划-处理问题"].exists)
        XCTAssertFalse(app.buttons["整周教练-确认"].exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }

    private func reveal(_ element: XCUIElement, _ app: XCUIApplication) {
        for id in ["整周教练-编辑收起键盘", "整周教练-收起键盘"] {
            let done = app.buttons[id]
            if done.exists && done.isHittable { done.tap(); break }
        }
        let primaryIDs = Set(["整周教练-生成", "周计划-前往确认", "整周教练-确认", "周计划-处理问题", "周计划-恢复原请求"])
        for _ in 0..<18 {
            let exists = element.exists
            let identifier = exists ? element.identifier : ""
            let navigation = app.navigationBars.firstMatch
            let top = navigation.exists ? navigation.frame.maxY + 8 : app.frame.minY + 8
            var bottom = app.frame.maxY - 100
            let isDayFooter = identifier == "整周教练-逐组修改原因" || (exists && element.label == "保存逐组新版本")
            let footer = app.otherElements["周计划-底部操作"]
            if footer.exists && !primaryIDs.contains(identifier) && !isDayFooter { bottom = min(bottom, footer.frame.minY - 8) }
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists { bottom = min(bottom, keyboard.frame.minY - 8) }
            let save = app.buttons["保存逐组新版本"]
            let reason = app.textFields["整周教练-逐组修改原因"]
            if save.exists && !isDayFooter {
                bottom = min(bottom, (reason.exists ? reason.frame.minY : save.frame.minY) - 8)
            }
            if element.exists && element.isHittable && element.frame.midY > top && element.frame.midY < bottom { return }
            let height = bottom - top
            guard height > 44 else { return XCTFail("Content viewport must remain usable") }
            let delta = element.exists ? (top + bottom) / 2 - element.frame.midY : -height
            let distance = min(max(abs(delta), 40), height * 0.7)
            let startY = delta < 0 ? bottom - 12 : top + 12
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: app.frame.width / 2, dy: startY))
            let end = origin.withOffset(CGVector(dx: app.frame.width / 2, dy: startY + (delta < 0 ? -distance : distance)))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("Target cannot be reached safely\n\(app.debugDescription)")
    }

    private func revealDayForTap(_ element: XCUIElement, _ app: XCUIApplication) {
        func visible() -> Bool {
            guard element.exists && element.isHittable else { return false }
            return element.frame.minY >= app.navigationBars.firstMatch.frame.maxY &&
                element.frame.maxY <= app.frame.maxY - 100
        }
        func scroll(_ down: Bool) {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.35 : 0.70))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.70 : 0.35))
            start.press(forDuration: 0.2, thenDragTo: end)
        }
        for _ in 0..<14 { if visible() { return }; scroll(true) }
        for _ in 0..<14 { if visible() { return }; scroll(false) }
        XCTAssertTrue(visible(), "日期必须位于导航栏与底栏之间才能点击")
    }

    private func enable(_ control: XCUIElement, in app: XCUIApplication) {
        reveal(control, app)
        XCTAssertTrue(control.exists)
        XCTAssertTrue(control.isEnabled, app.debugDescription)
        // XCTest may report a lazy Form row as hittable while the switch is below the tab bar.
        for _ in 0..<3 {
            if control.frame.maxY > app.frame.maxY - 100 { app.swipeUp() }
            else if control.frame.minY < app.navigationBars.firstMatch.frame.maxY { app.swipeDown() }
            else { break }
        }
        if (control.value as? String) != "1" {
            let child = control.switches.firstMatch
            let target = child.exists ? child : control
            XCTAssertTrue(target.isEnabled)
            XCTAssertTrue(target.isHittable)
            target.tap()
        }
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: control)
        let result = XCTWaiter.wait(for: [changed], timeout: 3)
        if result != .completed { capture("week-switch-state-failure", app) }
        XCTAssertEqual(result, .completed, app.debugDescription)
        XCTAssertEqual(control.value as? String, "1", app.debugDescription)
    }

    private func generateExplicitCardioException(_ app: XCUIApplication, withWeekendCardio: Bool = false) {
        enable(app.switches["本周自定七日目标例外"], in: app)
        let reason = input("本周例外原因", app)
        reveal(reason, app); XCTAssertTrue(reason.exists)
        reason.tap(); reason.typeText("仅本周本人确认有氧缺额与休息安排")
        if withWeekendCardio {
            let weekend = app.buttons["仅本周加入周六跳绳和周日Zone 2"]
            reveal(weekend, app); weekend.tap()
        }
        let generate = app.buttons["整周教练-生成"]
        reveal(generate, app); generate.tap()
    }

    func testAlternatingWeekDisplaysPyramidAndDropBeforeConfirmation() {
        let app = openCoach(additionalArguments: ["--ui-testing-coach-week-alternating"])
        let generate = app.buttons["整周教练-生成"]
        reveal(generate, app); generate.tap()
        let first = app.buttons["整周教练-日期-\(day(0))"]
        revealDayForTap(first, app)
        XCTAssertTrue(first.label.contains("胸肩力量"))
        first.tap()
        XCTAssertTrue(app.navigationBars["\(day(0))"].waitForExistence(timeout: 5))
        let drop = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "第4工作组后")).firstMatch
        reveal(drop, app); XCTAssertTrue(drop.exists)
        expandFirstMovement(app)
        let startingLoad = app.textFields.matching(NSPredicate(format: "value CONTAINS %@", "首组重量 W")).firstMatch
        reveal(startingLoad, app); XCTAssertTrue(startingLoad.exists)
        XCTAssertTrue((startingLoad.value as? String)?.contains("首组重量 W") == true)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }

    func testSevenDayDraftAndEditsRemainSeparateUntilExplicitReview() {
        let app = openCoach()
        let generate = app.buttons["整周教练-生成"]
        reveal(generate, app); generate.tap()

        let dates = (0..<7).map(day)
        for day in dates {
            let row = app.buttons["整周教练-日期-\(day)"]
            reveal(row, app)
            XCTAssertTrue(row.exists, "七日草案缺少 \(day)")
        }
        let firstVersion = app.staticTexts["当前草案版本：第1版"]
        reveal(firstVersion, app)
        XCTAssertTrue(firstVersion.exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)

        let first = app.buttons["整周教练-日期-\(day(0))"]
        revealDayForTap(first, app); first.tap()
        XCTAssertTrue(app.navigationBars["\(day(0))"].waitForExistence(timeout: 5))
        expandFirstMovement(app)
        let weight = app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH %@", "重量")).firstMatch
        reveal(weight, app); XCTAssertTrue(weight.exists)
        weight.tap(); weight.typeText("30")
        let reason = app.textFields["整周教练-逐组修改原因"]
        reveal(reason, app); reason.tap(); reason.typeText("本人校准首组")
        let save = app.buttons["保存逐组新版本"]
        reveal(save, app); XCTAssertTrue(save.isEnabled); save.tap()
        let secondVersion = app.staticTexts["当前草案版本：第2版"]
        reveal(secondVersion, app)
        XCTAssertTrue(secondVersion.waitForExistence(timeout: 5))

        let second = app.buttons["整周教练-日期-\(day(1))"]
        revealDayForTap(second, app); second.tap()
        expandFirstMovement(app)
        let secondWeight = app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH %@", "重量")).firstMatch
        reveal(secondWeight, app); XCTAssertTrue(secondWeight.exists)
        secondWeight.tap(); secondWeight.typeText("25")
        let secondReason = app.textFields["整周教练-逐组修改原因"]
        reveal(secondReason, app); secondReason.tap(); secondReason.typeText("本人调整另一日")
        let saveSecond = app.buttons["保存逐组新版本"]
        reveal(saveSecond, app); XCTAssertTrue(saveSecond.isEnabled); saveSecond.tap()
        let thirdVersion = app.staticTexts["当前草案版本：第3版"]
        reveal(thirdVersion, app)
        XCTAssertTrue(thirdVersion.waitForExistence(timeout: 5))
        openDetails(app)
        let firstEdit = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "本人校准首组")).firstMatch
        reveal(firstEdit, app); XCTAssertTrue(firstEdit.exists)
        let secondEdit = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "本人调整另一日")).firstMatch
        reveal(secondEdit, app); XCTAssertTrue(secondEdit.exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }

    func testConfirmationRequiresCompleteReviewAndPreservesOriginalRequest() {
        let app = openCoach()
        generateExplicitCardioException(app)
        app.buttons["周计划-前往确认"].tap()
        let confirm = app.buttons["整周教练-确认"]
        reveal(confirm, app)
        XCTAssertTrue(confirm.exists)
        XCTAssertFalse(confirm.isEnabled, "七日审阅前不得写正式安排")
        let review = app.switches["整周教练-完整审阅"]
        enable(review, in: app)
        XCTAssertTrue(confirm.isEnabled, "隔离 fixture 应产生无阻断的完整七日候选")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["周计划-保存成功"].waitForExistence(timeout: 8))
        let originalRequest = app.buttons["周计划-重新核对保存"]
        reveal(originalRequest, app); XCTAssertTrue(originalRequest.exists)
        originalRequest.tap()
        XCTAssertTrue(app.staticTexts["周计划-保存结果核对"].waitForExistence(timeout: 5))
        let reviewLink = app.buttons["查看本周计划与训练回顾"]
        reveal(reviewLink, app); reviewLink.tap()
        XCTAssertTrue(app.navigationBars["整周训练回顾"].waitForExistence(timeout: 5))
        let unknown = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "是否训练未知")).firstMatch
        reveal(unknown, app); XCTAssertTrue(unknown.exists)
    }

    func testDatedLowerChainExceptionDoesNotBecomeOngoingDefault() {
        let app = openCoach()
        let toggle = app.switches["本周前链／后链／综合专项"]
        enable(toggle, in: app)
        let reason = input("本周例外原因", app)
        reveal(reason, app); reason.tap(); reason.typeText("本周本人选择下肢专项")
        let generate = app.buttons["整周教练-生成"]
        reveal(generate, app); generate.tap()
        let exception = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "\(day(0)) 至 \(day(6))")).firstMatch
        reveal(exception, app); XCTAssertTrue(exception.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "到期不续排")).firstMatch.exists)
        let firstDay = app.buttons["整周教练-日期-\(day(0))"]
        let lastDay = app.buttons["整周教练-日期-\(day(6))"]
        reveal(firstDay, app); XCTAssertTrue(firstDay.exists)
        reveal(lastDay, app); XCTAssertTrue(lastDay.exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }

    func testRopeAndZone2HaveSeparateTypedDetails() {
        let app = openCoach()
        generateExplicitCardioException(app, withWeekendCardio: true)
        let rope = app.buttons["整周教练-日期-\(day(2))"]
        reveal(rope, app); rope.tap()
        let ropeTitle = app.staticTexts["跳绳 · 独立有氧"]
        reveal(ropeTitle, app); XCTAssertTrue(ropeTitle.exists)
        let ropeDetails = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "实际跳绳由当天跳绳菜单记录")).firstMatch
        reveal(ropeDetails, app); XCTAssertTrue(ropeDetails.exists)
        app.navigationBars["\(day(2))"].buttons.firstMatch.tap()
        let bike = app.buttons["整周教练-日期-\(day(6))"]
        reveal(bike, app); bike.tap()
        let zoneTitle = app.staticTexts["Zone 2 · 独立有氧"]
        reveal(zoneTitle, app); XCTAssertTrue(zoneTitle.exists)
        let zoneDetails = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "实际时长")).firstMatch
        reveal(zoneDetails, app); XCTAssertTrue(zoneDetails.exists)
    }

    func testMissingCardioIdentityBlocksFormalWrite() {
        let app = openCoach(additionalArguments: ["--ui-testing-coach-week-missing-cardio"])
        generateExplicitCardioException(app, withWeekendCardio: true)
        let zoneDay = app.buttons["整周教练-日期-\(day(6))"]
        reveal(zoneDay, app); zoneDay.tap()
        let missing = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "记录动作身份待确认")).firstMatch
        reveal(missing, app); XCTAssertTrue(missing.exists)
        app.navigationBars["\(day(6))"].buttons.firstMatch.tap()
        assertBlocked(app)
        openIssues(app)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }

    func testDefaultWeekendRestKeepsCardioGapOpen() {
        let app = openCoach()
        let generate = app.buttons["整周教练-生成"]
        reveal(generate, app); generate.tap()
        let saturday = app.buttons["整周教练-日期-\(day(5))"]
        let sunday = app.buttons["整周教练-日期-\(day(6))"]
        reveal(saturday, app); XCTAssertTrue(saturday.label.contains("休息"))
        reveal(sunday, app); XCTAssertTrue(sunday.label.contains("休息"))
        openIssues(app)
        let ropeGap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "跳绳候选缺1次")).firstMatch
        let zoneGap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Zone 2候选缺1次")).firstMatch
        reveal(ropeGap, app); XCTAssertTrue(ropeGap.exists)
        reveal(zoneGap, app); XCTAssertTrue(zoneGap.exists)
        backToWeek(app)
        assertBlocked(app)
        openExceptions(app)
        let exception = app.buttons["将当前七日目标确认为仅本周例外"]
        reveal(exception, app); XCTAssertTrue(exception.exists)
    }

    func testCoreGapNeedsExplicitReasonAndSingleWeekConsent() {
        let app = openCoach(additionalArguments: ["--ui-testing-coach-week-no-core"])
        let generate = app.buttons["整周教练-生成"]
        reveal(generate, app); generate.tap()
        openIssues(app)
        let gap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "腹部每周至少4个不同动作")).firstMatch
        reveal(gap, app); XCTAssertTrue(gap.exists)
        backToWeek(app)
        assertBlocked(app)
        openExceptions(app)
        let coreException = app.switches["整周教练-确认本周腹部例外"]
        reveal(coreException, app); XCTAssertEqual(coreException.value as? String, "0")
        enable(coreException, in: app)
        let reason = input("本周腹部例外原因", app)
        reveal(reason, app); reason.tap(); reason.typeText("恢复周本人选择本周腹部例外")
        let exception = app.buttons["仅确认本周腹部例外"]
        reveal(exception, app); XCTAssertTrue(exception.isEnabled); exception.tap()
        let note = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "本周腹部例外")).firstMatch
        reveal(note, app); XCTAssertTrue(note.waitForExistence(timeout: 5))
        openExceptions(app)
        let resetConsent = app.switches["整周教练-确认本周腹部例外"]
        reveal(resetConsent, app); XCTAssertEqual(resetConsent.value as? String, "0")
        backToWeek(app)
        openIssues(app)
        openIssues(app)
        let ropeGap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "跳绳候选缺1次")).firstMatch
        let zoneGap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Zone 2候选缺1次")).firstMatch
        reveal(ropeGap, app); XCTAssertTrue(ropeGap.exists)
        reveal(zoneGap, app); XCTAssertTrue(zoneGap.exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }

    func testPastUnrecordedRestCanBeReviewedWithoutCreatingWorkout() {
        var calendar = Calendar(identifier: .iso8601); calendar.timeZone = .current
        let currentWeek = calendar.dateInterval(of: .weekOfYear, for: .now)!.start
        let pastWeekStart = calendar.isDateInToday(currentWeek) ? calendar.date(byAdding: .day, value: -7, to: currentWeek)! : currentWeek
        let formatter = DateFormatter(); formatter.calendar = calendar; formatter.timeZone = .current; formatter.dateFormat = "yyyy-MM-dd"
        let date = formatter.string(from: pastWeekStart)
        let app = openCoach(additionalArguments: ["--ui-testing-coach-week-past-rest"])
        let generate = app.buttons["整周教练-生成"]
        reveal(generate, app); generate.tap()
        let day = app.buttons["整周教练-日期-\(date)"]
        reveal(day, app); XCTAssertTrue(day.exists); day.tap()
        XCTAssertTrue(app.navigationBars[date].waitForExistence(timeout: 5))
        let reason = app.textFields["过去日期核对原因"]
        reveal(reason, app); XCTAssertTrue(reason.exists)
        let confirmRest = app.buttons["本人确认当天休息"]
        reveal(confirmRest, app); XCTAssertFalse(confirmRest.isEnabled)
        reveal(reason, app); reason.tap(); reason.typeText("本人核对当天休息")
        reveal(confirmRest, app); XCTAssertTrue(confirmRest.isEnabled); confirmRest.tap()
        let reviewed = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "本人核对休息")).firstMatch
        reveal(reviewed, app); XCTAssertTrue(reviewed.exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }

    func testGenerateCoreOnlyExceptionLeavesCardioUndecided() {
        let app = openCoach(additionalArguments: ["--ui-testing-coach-week-no-core"])
        enable(app.switches["整周教练-生成时腹部例外"], in: app)
        let reason = input("生成时腹部例外原因", app)
        reveal(reason, app); reason.tap(); reason.typeText("本人本周恢复需要腹部例外")
        let generate = app.buttons["整周教练-生成"]
        reveal(generate, app); generate.tap()
        let note = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "本周腹部例外")).firstMatch
        reveal(note, app); XCTAssertTrue(note.exists)
        openIssues(app)
        let ropeGap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "跳绳候选缺1次")).firstMatch
        let zoneGap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Zone 2候选缺1次")).firstMatch
        reveal(ropeGap, app); XCTAssertTrue(ropeGap.exists)
        reveal(zoneGap, app); XCTAssertTrue(zoneGap.exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }

    func testUnknownPreservedArrangementCanBeReviewedWithoutInventingHistory() {
        let app = openCoach(additionalArguments: ["--ui-testing-coach-week-preserved-unknown"])
        let generate = app.buttons["整周教练-生成"]
        reveal(generate, app); generate.tap()
        let originalRootLabel = rootLabel(app)

        let monday = app.buttons["整周教练-日期-\(day(0))"]
        reveal(monday, app); monday.tap()
        let sourceID = "7F942CE4-1372-445E-AC38-87EBE06D8604"
        let originalDetails = app.buttons["原安排详情与逐组快照"]
        reveal(originalDetails, app); originalDetails.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", sourceID)).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "原安排没有可核验的逐组快照")).firstMatch.exists)
        let reason = app.textFields["核对原因"]
        reveal(reason, app); reason.tap(); reason.typeText("本人核对该原日程本周属于胸部力量，原逐组记录仍未知")
        let save = app.buttons["保存保留安排注记并重验整周"]
        reveal(save, app); XCTAssertTrue(save.isEnabled); save.tap()

        XCTAssertNotEqual(rootLabel(app), originalRootLabel, "本人核对须产生新 root 并保留原草案")
        openDetails(app)
        let reviewNote = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "本人核对该原日程本周属于胸部力量")).firstMatch
        reveal(reviewNote, app); XCTAssertTrue(reviewNote.exists)
        let retainedID = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", sourceID)).firstMatch
        reveal(retainedID, app); XCTAssertTrue(retainedID.exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }

    func testEditedExistingWeekExceptionRequiresExplicitReconfirmation() {
        let app = openCoach()
        generateExplicitCardioException(app)
        let originalRootLabel = rootLabel(app)

        let friday = app.buttons["整周教练-日期-\(day(4))"]
        reveal(friday, app)
        if friday.exists && friday.frame.midY > app.frame.maxY - 100 { app.swipeUp() }
        friday.tap()
        XCTAssertTrue(app.navigationBars["\(day(4))"].waitForExistence(timeout: 5))
        let target = app.buttons["调整当日目标"]
        reveal(target, app); target.tap()
        let focus = app.textFields["整周教练-当日目标"]
        reveal(focus, app); XCTAssertTrue(focus.exists)
        focus.tap()
        let oldFocus = (focus.value as? String) ?? ""
        focus.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: oldFocus.count) + "胸")
        let reason = app.textFields["整周教练-目标修改原因"]
        reveal(reason, app); reason.tap(); reason.typeText("本人把周五目标改为胸部")
        let save = app.buttons["保存新版本"]
        let done = app.buttons["整周教练-编辑收起键盘"]
        if done.exists && done.isHittable { done.tap() }
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        XCTAssertGreaterThanOrEqual(save.frame.height, 44)
        XCTAssertGreaterThanOrEqual(save.frame.minY, app.navigationBars.firstMatch.frame.maxY)
        XCTAssertLessThanOrEqual(save.frame.maxY, app.otherElements["周计划-底部操作"].frame.minY)
        capture("week-goal-before-native-save", app)
        let saveFrame = save.frame
        let appFrame = app.frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: saveFrame.midX - appFrame.minX, dy: saveFrame.midY - appFrame.minY
        )).tap()
        XCTAssertTrue(app.navigationBars["周计划"].waitForExistence(timeout: 5))

        openIssues(app)
        let staleGoal = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "本周例外目标已更改")).firstMatch
        reveal(staleGoal, app); XCTAssertTrue(staleGoal.exists)
        backToWeek(app)
        openExceptions(app)
        let reconfirm = app.buttons["重新确认当前七日为仅本周新例外"]
        reveal(reconfirm, app); XCTAssertTrue(reconfirm.exists)
        XCTAssertFalse(reconfirm.isEnabled, "已有例外的人工修改须填写新的明确原因")
        let newReason = input("重新确认本周目标原因", app)
        reveal(newReason, app); newReason.tap(); newReason.typeText("本人重新确认改后七日目标仅适用于这周")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists)
        let completion = app.buttons.matching(NSPredicate(format: "label == %@", "完成")).firstMatch
        XCTAssertTrue(completion.isHittable)
        completion.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "点完成后应收起本周目标调整页的键盘")
        reveal(reconfirm, app)
        XCTAssertTrue(reconfirm.isEnabled)
        reconfirm.tap()
        XCTAssertTrue(app.otherElements["周计划-预览"].waitForExistence(timeout: 5))

        XCTAssertNotEqual(rootLabel(app), originalRootLabel)
        let newException = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "本人重新确认改后七日目标仅适用于这周")).firstMatch
        reveal(newException, app); XCTAssertTrue(newException.exists)
        XCTAssertFalse(app.staticTexts["周计划-保存成功"].exists)
    }
}
