import XCTest

final class TrainingCoachUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testContinuousDatesBrowseWithoutChangingSelection() {
        continuousDateBrowsing(large: false)
    }

    func testContinuousDatesBrowseWithoutChangingSelectionAtLargestTextSize() {
        continuousDateBrowsing(large: true)
    }

    func testContinuousDatesStayCompleteAfterSlowReverseAndInertialScrolling() {
        dateStripIntegrity(large: false)
    }

    func testContinuousDatesStayCompleteAfterSlowReverseAndInertialScrollingAtLargestTextSize() {
        dateStripIntegrity(large: true)
    }

    private func dateStripIntegrity(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-home-plan-week"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        let strip = app.scrollViews["训练日期滚动"]
        XCTAssertTrue(strip.waitForExistence(timeout: 20))
        revealWeek(app)
        assertSimplifiedDateHeader(app)
        assertWeekControls(app)
        assertTodayHidden(app)
        let selected = app.buttons["训练-日期菜单"].label
        let title = app.staticTexts["训练-训练标题"].label
        let probe = app.staticTexts["训练-只读校验"]
        let records = probe.value as? String
        XCTAssertNotNil(records)
        let today = app.buttons["训练日期-" + dateKey(Date())]
        let phases = ["slow-forward", "slow-reverse", "inertial-forward", "inertial-reverse"]
        for (index, phase) in phases.enumerated() {
            let before = Set(visibleDates(app).map(\.identifier))
            switch index {
            case 0: dragDates(strip, towardFuture: true)
            case 1: dragDates(strip, towardFuture: false)
            case 2: strip.swipeLeft(velocity: .fast)
            default: strip.swipeRight(velocity: .fast)
            }
            assertWeekControls(app)
            XCTAssertNotEqual(Set(visibleDates(app).map(\.identifier)), before, "\(phase)必须真实移动日期")
            XCTAssertEqual(app.buttons["训练-日期菜单"].label, selected, "\(phase)不能改变所选本地日")
            XCTAssertEqual(app.staticTexts["训练-训练标题"].label, title, "\(phase)不能改变当天内容")
            XCTAssertEqual(probe.value as? String, records, "\(phase)不能改写训练记录")
            if isFullyVisible(today, in: strip) {
                assertTodayHidden(app)
            } else {
                XCTAssertTrue(app.buttons["训练-回到今天"].waitForExistence(timeout: 3))
                XCTAssertTrue(app.buttons["训练-回到今天"].isHittable)
            }
            capture("date-integrity-\(large ? "large" : "normal")-\(phase)", app: app)
        }
        if !isFullyVisible(today, in: strip) { app.buttons["训练-回到今天"].tap() }
        XCTAssertTrue(isFullyVisible(today, in: strip))
        XCTAssertTrue(today.isSelected)
        assertWeekControls(app)
        assertTodayHidden(app)
        XCTAssertEqual(app.buttons["训练-日期菜单"].label, selected)
        XCTAssertEqual(probe.value as? String, records)
    }

    func testContinuousDatesExtendPastSixMonthsWithoutLosingSelection() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-home-plan-week"]
        app.launch()
        XCTAssertTrue(app.scrollViews["训练日期滚动"].waitForExistence(timeout: 20))
        revealWeek(app)
        let strip = app.scrollViews["训练日期滚动"]
        let selected = app.buttons["训练-日期菜单"].label
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        func firstVisibleDate() throws -> Date {
            assertWeekControls(app)
            let first = visibleDates(app).first
            let key = try XCTUnwrap(first).identifier.replacingOccurrences(of: "训练日期-", with: "")
            return try XCTUnwrap(formatter.date(from: key))
        }
        var previous = try firstVisibleDate()
        var daysBack = 0
        for _ in 0..<40 {
            strip.swipeRight(velocity: .fast)
            let next = try firstVisibleDate()
            let travel = try XCTUnwrap(Calendar.current.dateComponents([.day], from: next, to: previous).day)
            XCTAssertGreaterThan(travel, 0, "连续浏览不能在初始缓冲边界停住或跳回较新的日期")
            XCTAssertLessThan(travel, 100, "扩展日期内容不能把画面整段跳走")
            previous = next
            daysBack = try XCTUnwrap(Calendar.current.dateComponents([.day], from: next, to: Date()).day)
            XCTAssertEqual(app.buttons["训练-日期菜单"].label, selected)
            if daysBack >= 200 { break }
        }
        XCTAssertGreaterThanOrEqual(daysBack, 200, "应能越过初始半年的日期缓冲范围继续浏览")
        capture("continuous-dates-past-buffer", app: app)
        app.buttons["训练-回到今天"].tap()
        let today = app.buttons["训练日期-" + dateKey(Date())]
        XCTAssertTrue(today.isHittable && today.isSelected)
        XCTAssertEqual(app.buttons["训练-日期菜单"].label, selected)
        assertTodayHidden(app)
    }

    private func continuousDateBrowsing(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-home-plan-week"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.scrollViews["训练日期滚动"].waitForExistence(timeout: 20))
        revealWeek(app)
        let strip = app.scrollViews["训练日期滚动"]
        XCTAssertTrue(strip.exists)
        let todayID = "训练日期-" + dateKey(Date())
        let today = app.buttons[todayID]
        XCTAssertTrue(today.isHittable, "首页初次显示应把当前选中的今天定位到可见位置")
        XCTAssertTrue(today.isSelected)
        let selectedDate = app.buttons["训练-日期菜单"]
        let title = app.staticTexts["训练-训练标题"]
        XCTAssertTrue(selectedDate.exists)
        XCTAssertTrue(title.exists)
        let originalDate = selectedDate.label
        let originalTitle = title.label
        let probe = app.staticTexts["训练-只读校验"]
        let originalRecords = probe.value as? String
        XCTAssertNotNil(originalRecords)
        assertSimplifiedDateHeader(app)
        assertWeekControls(app)
        assertTodayHidden(app)
        let initiallyVisible = Set(visibleDates(app).map(\.identifier))

        dragDates(strip, towardFuture: true)
        let browsedDates = visibleDates(app)
        assertWeekControls(app)
        XCTAssertFalse(browsedDates.isEmpty)
        XCTAssertNotEqual(Set(browsedDates.map(\.identifier)), initiallyVisible, "横向浏览必须实际移动日期")
        XCTAssertEqual(selectedDate.label, originalDate, "浏览日期不能改变所选本地日")
        XCTAssertEqual(title.label, originalTitle, "浏览日期不能切换当天内容")
        XCTAssertEqual(probe.value as? String, originalRecords)
        let returnToToday = app.buttons["训练-回到今天"]
        XCTAssertFalse(isFullyVisible(today, in: strip), "本次慢拖应将今天浏览出完整可见区域")
        XCTAssertTrue(returnToToday.waitForExistence(timeout: 3))
        XCTAssertTrue(returnToToday.isHittable, "已选今天时，今天离开完整可见区域后仍需返回入口")
        returnToToday.tap()
        capture("today-immediate-readback", app: app)
        XCTAssertTrue(today.isHittable)
        XCTAssertTrue(today.isSelected)
        XCTAssertEqual(selectedDate.label, originalDate)
        XCTAssertEqual(title.label, originalTitle)
        assertTodayHidden(app)

        strip.swipeLeft(velocity: .slow)
        guard let chosen = visibleDates(app).first(where: { $0.identifier != todayID }) else {
            return XCTFail("横滚后需要一个可见、可点击的其他日期")
        }
        chosen.tap()
        XCTAssertTrue(chosen.isSelected)
        XCTAssertEqual(chosen.value as? String, "已选中")
        XCTAssertNotEqual(selectedDate.label, originalDate, "点击可见日期才更新所选日")
        let chosenDate = selectedDate.label
        let chosenTitle = title.label
        strip.swipeRight(velocity: .slow)
        XCTAssertEqual(selectedDate.label, chosenDate)
        XCTAssertEqual(title.label, chosenTitle)
        XCTAssertEqual(probe.value as? String, originalRecords)

        reveal(title, app: app, fullyVisible: true)
        title.swipeLeft()
        XCTAssertEqual(selectedDate.label, chosenDate, "从训练标题横拖不能选择日期")
        returnToToday.tap()
        selectDay(7, app: app)
        XCTAssertTrue(app.staticTexts["下周保存计划"].waitForExistence(timeout: 5))
        let scrollableDate = selectedDate.label
        let scrollableTitle = title.label
        revealWeek(app)
        let stripY = strip.frame.minY
        strip.swipeUp()
        XCTAssertEqual(selectedDate.label, scrollableDate, "日期条上的纵向滚动不能误选日期")
        XCTAssertEqual(title.label, scrollableTitle)
        XCTAssertLessThan(strip.frame.minY, stripY - 5, "具有计划明细与后续安排的可滚动首页，应接受日期条上的纵向手势")
        revealWeek(app)
        returnToToday.tap()
        XCTAssertTrue(today.isHittable)
        XCTAssertTrue(today.isSelected)
        let selectedIDs = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
            .allElementsBoundByIndex.filter(\.isSelected).map(\.identifier)
        XCTAssertEqual(Set(selectedIDs), Set([todayID]), "回到今天后只能有今天处于选中状态")
        XCTAssertEqual(selectedDate.label, originalDate)
        XCTAssertEqual(probe.value as? String, originalRecords)
        capture(large ? "continuous-dates-large" : "continuous-dates-normal", app: app)
    }

    private func revealWeek(_ app: XCUIApplication) {
        let week = app.scrollViews["训练日期滚动"]
        reveal(week, app: app, fullyVisible: true)
        XCTAssertTrue(week.isHittable)
    }

    private func selectDay(_ offset: Int, app: XCUIApplication) {
        revealWeek(app)
        let targetKey = dateKey(Calendar.current.date(byAdding: .day, value: offset, to: Date())!)
        let target = app.buttons["训练日期-" + targetKey]
        let strip = app.scrollViews["训练日期滚动"]
        let selectedDate = app.buttons["训练-日期菜单"]
        let selectedLabel = selectedDate.label
        let title = app.staticTexts["训练-训练标题"]
        let titleLabel = title.label
        let probe = app.staticTexts["训练-只读校验"]
        let records = probe.exists ? probe.value as? String : nil
        for _ in 0..<18 {
            assertWeekControls(app)
            if isFullyVisible(target, in: strip) { break }
            guard let first = visibleDates(app).first else {
                return XCTFail("日期带必须有完整可见的日期，才能浏览至目标日")
            }
            let firstKey = String(first.identifier.dropFirst("训练日期-".count))
            dragDates(strip, towardFuture: targetKey > firstKey)
            XCTAssertEqual(selectedDate.label, selectedLabel, "浏览至目标日不能提前改变选择")
            XCTAssertEqual(title.label, titleLabel, "浏览至目标日不能提前改变当天内容")
            if let records { XCTAssertEqual(probe.value as? String, records) }
        }
        guard isFullyVisible(target, in: strip) else {
            return XCTFail("通过真实日期带浏览后，目标日仍未完整可点：\(targetKey)")
        }
        target.tap()
        XCTAssertTrue(target.isSelected)
        XCTAssertTrue(target.label.hasPrefix(Calendar.current.date(byAdding: .day, value: offset, to: Date())!
            .formatted(.dateTime.month().day().weekday())))
        if let records { XCTAssertEqual(probe.value as? String, records) }
    }

    private func dragDates(_ strip: XCUIElement, towardFuture: Bool) {
        let start = strip.coordinate(withNormalizedOffset: CGVector(dx: towardFuture ? 0.82 : 0.18, dy: 0.5))
        let end = strip.coordinate(withNormalizedOffset: CGVector(dx: towardFuture ? 0.18 : 0.82, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    private func isFullyVisible(_ element: XCUIElement, in strip: XCUIElement) -> Bool {
        element.exists && dateViewport(strip.frame).contains(element.frame) && element.isHittable
    }

    private func dateViewport(_ viewport: CGRect) -> CGRect {
        // AX reports the same 135⅓ pt edge with a 5.7e-14 pt conversion difference.
        // Allow floating-point rounding only; a clipped pixel remains outside.
        let rounding = max(abs(viewport.maxX), abs(viewport.maxY)).ulp * 8
        return viewport.insetBy(dx: -rounding, dy: -rounding)
    }

    private func assertTodayHidden(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
            object: app.buttons["训练-回到今天"])
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 3), .completed,
            "已选今天且今天完整可见时，应隐藏返回今天", file: file, line: line)
    }

    private func assertSimplifiedDateHeader(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.buttons["训练-日期菜单"].isHittable, file: file, line: line)
        XCTAssertTrue(app.buttons["训练-日程"].isHittable, file: file, line: line)
        XCTAssertEqual(app.buttons["训练-日程"].label, "训练日程", "日程入口保留明确的无障碍名称", file: file, line: line)
        XCTAssertFalse(app.staticTexts["训练。"].exists, file: file, line: line)
        XCTAssertFalse(app.buttons["上一周"].exists, file: file, line: line)
        XCTAssertFalse(app.buttons["下一周"].exists, file: file, line: line)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "训练日程")).count, 1,
            "顶部只保留一个日程文字入口", file: file, line: line)
    }

    private func homePlanWeek(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-home-plan-week"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        let week = app.scrollViews["训练日期滚动"]
        XCTAssertTrue(week.waitForExistence(timeout: 20))
        let probe = app.staticTexts["训练-只读校验"]
        XCTAssertTrue(probe.exists)
        let before = probe.value as? String
        XCTAssertNotNil(before)
        revealWeek(app)
        selectDay(7, app: app)
        XCTAssertTrue(app.staticTexts["下周保存计划"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["训练日期-" + dateKey(Calendar.current.date(byAdding: .day, value: 7, to: Date())!)].isSelected)
        let view = app.buttons["训练-查看计划"]
        let start = app.buttons["开始训练"]
        reveal(view, app: app, fullyVisible: true)
        XCTAssertTrue(view.isHittable)
        XCTAssertTrue(start.exists)
        XCTAssertGreaterThanOrEqual(view.frame.height, 44)
        XCTAssertGreaterThanOrEqual(start.frame.height, 44)
        XCTAssertGreaterThanOrEqual(view.frame.width, 44)
        XCTAssertGreaterThanOrEqual(start.frame.width, 44)
        XCTAssertLessThanOrEqual(view.frame.maxX, start.frame.minX)
        capture(large ? "home-plan-large" : "home-plan-normal", app: app)
        view.tap()
        let savedAction = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "计划-动作-", "保存的计划动作")).firstMatch
        XCTAssertTrue(savedAction.waitForExistence(timeout: 5))
        XCTAssertEqual(savedAction.value as? String, "已收起")
        reveal(savedAction, app: app, fullyVisible: true)
        XCTAssertGreaterThanOrEqual(savedAction.frame.height, 44)
        savedAction.tap()
        XCTAssertEqual(app.staticTexts["计划-负重-保存的计划动作-1"].label, "25")
        XCTAssertEqual(app.staticTexts["计划-次数-保存的计划动作-1"].label, "8")
        let savedNotes = app.buttons["计划-动作说明-保存的计划动作"]
        reveal(savedNotes, app: app, fullyVisible: true)
        XCTAssertGreaterThanOrEqual(savedNotes.frame.height, 44)
        savedNotes.tap()
        XCTAssertFalse(app.staticTexts["模板已修改动作"].exists)
        XCTAssertTrue(app.staticTexts["保存的备注"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "25 kg")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "20 kg")).firstMatch.exists)
        app.navigationBars["动作说明"].buttons["完成"].tap()
        let unknownAction = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "计划-动作-", "待校准负重动作")).firstMatch
        reveal(unknownAction, app: app, fullyVisible: true)
        unknownAction.tap()
        let unknown = app.staticTexts["计划-负重-待校准负重动作-1"]
        reveal(unknown, app: app)
        XCTAssertEqual(unknown.label, "—")
        XCTAssertEqual(app.staticTexts["计划-次数-待校准负重动作-1"].label, "6")
        XCTAssertFalse(app.buttons["完成第 1 组"].exists)
        capture(large ? "saved-plan-large" : "saved-plan-normal", app: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["下周保存计划"].waitForExistence(timeout: 5))
        XCTAssertEqual(probe.value as? String, before)
        XCTAssertTrue(app.buttons["训练日期-" + dateKey(Calendar.current.date(byAdding: .day, value: 7, to: Date())!)].isSelected)
        XCTAssertTrue(app.staticTexts["其他日期活动训练"].exists)
        revealWeek(app)
        let savedDayID = "训练日期-" + dateKey(Calendar.current.date(byAdding: .day, value: 7, to: Date())!)
        let emptyDayID = "训练日期-" + dateKey(Calendar.current.date(byAdding: .day, value: 6, to: Date())!)
        let emptyDay = app.buttons[emptyDayID]
        selectDay(6, app: app)
        XCTAssertTrue(emptyDay.isHittable, "fixture在下周计划前一天明确保存了空计划，必须选择这一实际安排")
        XCTAssertTrue(emptyDay.isSelected)
        reveal(view, app: app, fullyVisible: true)
        view.tap()
        XCTAssertTrue(app.staticTexts["计划-无保存明细"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["模板已修改动作"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertEqual(probe.value as? String, before)
        revealWeek(app)
        selectDay(7, app: app)
        XCTAssertTrue(app.buttons[savedDayID].isHittable)
        XCTAssertTrue(app.buttons[savedDayID].isSelected)
        revealWeek(app)
        capture(large ? "week-before-right-large" : "week-before-right-normal", app: app)
        selectDay(0, app: app)
        let today = app.buttons["训练日期-" + dateKey(Date())]
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        XCTAssertTrue(today.isSelected)
        revealWeek(app)
        selectDay(7, app: app)
        XCTAssertTrue(app.staticTexts["下周保存计划"].waitForExistence(timeout: 5))
        revealWeek(app)
        let y = week.frame.minY
        app.scrollViews["训练日期滚动"].swipeUp()
        XCTAssertTrue(app.staticTexts["下周保存计划"].exists)
        XCTAssertLessThan(week.frame.minY, y - 5, "从日期条开始竖拖仍应滚动页面")
        revealWeek(app)
        XCTAssertEqual(probe.value as? String, before)
        app.buttons["训练-回到今天"].tap()
        XCTAssertTrue(app.buttons["训练日期-" + dateKey(Date())].isSelected)
        XCTAssertEqual(app.staticTexts["训练-训练标题"].label, "准备开练")
        assertTodayHidden(app)
    }

    func testHomePlanWeek() { homePlanWeek(large: false) }
    func testHomePlanWeekAccessibilityLarge() { homePlanWeek(large: true) }

    func testSavedPlanShowsConcreteRepsAndOriginalRangesWithSeparateActuals() {
        savedPlanTrainingRows(large: false)
    }

    func testSavedPlanTrainingRowsAtLargestAccessibilitySize() {
        savedPlanTrainingRows(large: true)
    }

    private func savedPlanTrainingRows(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-home-plan-week", "--ui-testing-saved-plan-rows"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        let probe = app.staticTexts["训练-只读校验"]
        XCTAssertTrue(probe.waitForExistence(timeout: 20))
        let before = probe.value as? String
        XCTAssertNotNil(before)
        let plan = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-查看计划")).firstMatch
        reveal(plan, app: app)
        plan.tap()
        let name = "保加利亚单腿蹲"
        let exercise = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@",
            "计划-动作-", name)).firstMatch
        reveal(exercise, app: app)
        exercise.tap()
        if !large { XCTAssertTrue(app.staticTexts["每侧次数"].exists) }
        for (index, expected) in ["10", "10", "8", "8"].enumerated() {
            let amount = app.staticTexts["计划-次数-\(name)-\(index + 1)"]
            let load = app.staticTexts["计划-负重-\(name)-\(index + 1)"]
            if large { reveal(amount, app: app) }
            XCTAssertEqual(amount.label, expected)
            XCTAssertEqual(load.label, ["20", "22.5", "22.5", "25"][index])
            XCTAssertEqual(load.frame.width, amount.frame.width, accuracy: 1)
            XCTAssertEqual(load.frame.midY, amount.frame.midY, accuracy: 1)
        }
        XCTAssertFalse(app.buttons["完成第 1 组"].exists)
        XCTAssertFalse(app.staticTexts["计划-原目标-\(name)-1"].exists)
        if !large { capture("saved-plan-native-set-rows", app: app) }

        let action = app.buttons["计划-动作说明-\(name)"]
        reveal(action, app: app, fullyVisible: true)
        action.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].waitForExistence(timeout: 5))
        for (index, expected) in ["20 kg · 每侧 10–12 次", "22.5 kg · 每侧 10 次",
                                  "22.5 kg · 每侧 8–10 次", "25 kg · 每侧 8 次"].enumerated() {
            let original = app.staticTexts["计划-原目标-\(name)-\(index + 1)"]
            reveal(original, app: app)
            XCTAssertEqual(original.label, expected)
        }
        if !large { capture("saved-plan-action-details", app: app) }

        for (title, load) in [("本次实练", "24"), ("上次实练", "17.5")] {
            let record = app.buttons["计划-\(title)-\(name)"]
            reveal(record, app: app)
            record.tap()
            let value = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", "重量 \(load) kg")).firstMatch
            reveal(value, app: app)
            XCTAssertTrue(value.exists)
        }
        XCTAssertFalse(app.staticTexts["99"].exists)
        app.navigationBars["动作说明"].buttons["完成"].tap()
        app.navigationBars["查看计划"].buttons.firstMatch.tap()
        XCTAssertEqual(probe.value as? String, before)
    }

    func testSavedPlanIllustratedCards() { illustratedCards(large: false) }
    func testSavedPlanIllustratedCardsAccessibilityLarge() { illustratedCards(large: true) }

    func testBackCoreArtworkAcrossSavedAndCurrentPlan() { backCoreArtwork(large: false) }
    func testBackCoreArtworkAcrossSavedAndCurrentPlanAccessibilityLarge() { backCoreArtwork(large: true) }

    private func backCoreArtwork(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-back-core-artwork"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.scrollViews["训练日期滚动"].waitForExistence(timeout: 20))
        revealWeek(app)
        selectDay(7, app: app)
        let view = app.buttons["训练-查看计划"]
        reveal(view, app: app, fullyVisible: true)
        view.tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
        let savedNames = ["双滑轮低位划船", "双滑轮高位下拉", "杠铃划船", "站姿俯身绳索直臂下拉",
            "负重罗马椅背伸", "垫高绳索站姿侧屈，侧腹", "站姿水平伐木，侧腹与旋转", "前臂支撑架举腿"]
        let currentNames = ["Dual Pulley Low Row", "Dual Pulley Pulldown", "Barbell Row", "绳索直臂下压",
            "负重罗马椅背伸", "垫高绳索站姿侧屈", "站姿水平伐木", "举腿"]
        let size = large ? "large" : "normal"
        let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "计划-动作-"))
        XCTAssertEqual(cards.count, savedNames.count)
        if !large {
            let sampleAction = cards.firstMatch
            reveal(sampleAction, app: app, fullyVisible: true)
            sampleAction.tap()
            let target = app.staticTexts["计划-次数-双滑轮低位划船，背部主项-1"]
            reveal(target, app: app)
            XCTAssertEqual(target.label, "10")
            XCTAssertTrue(app.staticTexts["计划目标"].exists)
            XCTAssertFalse(app.textFields["actual-reps-\(currentNames[0])-1"].exists)
            capture("03-saved-plan-sample", app: app)
            reveal(sampleAction, app: app, fullyVisible: true)
            sampleAction.tap()
        }
        for (index, name) in savedNames.enumerated() {
            let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@",
                "计划-动作-", name)).firstMatch
            reveal(card, app: app, fullyVisible: true)
            XCTAssertTrue(card.isHittable)
            XCTAssertEqual(card.value as? String, "已收起")
            capture("artwork-64-saved-\(size)-\(index)", app: app)
        }
        let leg = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@",
            "计划-动作-", "前臂支撑架举腿")).firstMatch
        leg.tap()
        XCTAssertEqual(leg.value as? String, "已展开")
        let target = app.staticTexts["计划-次数-举腿-1"]
        reveal(target, app: app)
        XCTAssertEqual(target.label, "10")
        let notes = app.buttons["计划-动作说明-举腿"]
        reveal(notes, app: app, fullyVisible: true)
        notes.tap()
        let savedNote = app.staticTexts["隔离插图测试备注。保存的快照名称与当前动作库名称独立保留。"]
        reveal(savedNote, app: app)
        XCTAssertTrue(savedNote.exists)
        capture("artwork-saved-target-notes-\(size)", app: app)
        app.navigationBars["动作说明"].buttons["完成"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        let start = app.buttons["开始训练"]
        reveal(start, app: app, fullyVisible: true, attempts: 16)
        start.tap()
        XCTAssertTrue(app.buttons["完成第 1 组"].firstMatch.waitForExistence(timeout: 10))
        let expanded = app.buttons["折叠"]
        for (index, name) in currentNames.enumerated() {
            let collapsed = app.buttons["切换动作-\(name)"]
            if !collapsed.exists, expanded.exists {
                reveal(expanded, app: app, fullyVisible: true)
                expanded.tap()
                XCTAssertTrue(collapsed.waitForExistence(timeout: 5))
            }
            reveal(collapsed, app: app, fullyVisible: true, attempts: 16)
            XCTAssertTrue(collapsed.isHittable)
            capture("artwork-52-current-collapsed-\(size)-\(index)", app: app)
            collapsed.tap()
            XCTAssertTrue(expanded.waitForExistence(timeout: 5))
            reveal(expanded, app: app, fullyVisible: true)
            XCTAssertTrue(app.buttons["active-exercise-details-\(name)"].exists)
            if !large && index == 0 {
                XCTAssertTrue(app.textFields["actual-reps-\(name)-1"].exists)
                capture("04-active-workout-sample", app: app)
            }
            capture("artwork-58-current-expanded-\(size)-\(index)", app: app)
            reveal(expanded, app: app, fullyVisible: true)
            expanded.tap()
            XCTAssertTrue(collapsed.waitForExistence(timeout: 5))
        }
        app.xfitWorkoutAction("调整今日菜单").tap()
        let firstPosition = app.staticTexts["排序位置-\(currentNames[0])"]
        XCTAssertTrue(firstPosition.waitForExistence(timeout: 5))
        XCTAssertEqual(firstPosition.label, "第 1 个动作")
        app.buttons["下移动作-\(currentNames[0])"].tap()
        XCTAssertEqual(firstPosition.label, "第 2 个动作")
        app.buttons["完成动作排序"].tap()
        for (index, name) in [currentNames[1], currentNames[0]].enumerated() {
            let card = app.buttons["切换动作-\(name)"]
            if !card.exists, expanded.exists {
                reveal(expanded, app: app, fullyVisible: true, attempts: 16)
                expanded.tap()
            }
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            reveal(card, app: app, fullyVisible: true, attempts: 20)
            XCTAssertTrue(card.isHittable)
            capture("artwork-52-current-reordered-\(size)-\(index)", app: app)
        }
        XCTAssertFalse(app.buttons["第 1 组已完成"].exists, "浏览、展开与排序不能完成任何训练组")
    }

    private func illustratedCards(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-home-plan-week", "--ui-testing-saved-plan-cards"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.scrollViews["训练日期滚动"].waitForExistence(timeout: 20))
        revealWeek(app)
        selectDay(7, app: app)
        let view = app.buttons["训练-查看计划"]
        reveal(view, app: app, fullyVisible: true)
        view.tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
        let names = ["史密斯卧推", "器械上斜卧推，上胸推举", "坐姿飞鸟，胸部夹胸", "站姿绳索夹胸，胸部夹胸",
            "史密斯肩推", "坐姿哑铃侧平举，肩中束", "绳索反向飞鸟，肩后束", "器械坐姿侧平举，肩中束"]
        let allCards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "计划-动作-"))
        let expandAll = app.buttons["计划-全部展开"]
        reveal(expandAll, app: app, fullyVisible: true)
        expandAll.tap()
        XCTAssertEqual(expandAll.label, "收起全部动作")
        XCTAssertEqual(allCards.count, names.count)
        XCTAssertTrue(allCards.allElementsBoundByIndex.allSatisfy { $0.value as? String == "已展开" })
        expandAll.tap()
        XCTAssertEqual(expandAll.label, "展开全部动作")
        XCTAssertTrue(allCards.allElementsBoundByIndex.allSatisfy { $0.value as? String == "已收起" })
        for (index, name) in names.enumerated() {
            let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "计划-动作-", name)).firstMatch
            reveal(card, app: app, fullyVisible: true)
            XCTAssertTrue(card.isHittable)
            XCTAssertGreaterThanOrEqual(card.frame.height, 44)
            XCTAssertGreaterThanOrEqual(card.frame.width, 44)
            XCTAssertEqual(card.value as? String, "已收起")
            capture("saved-plan-card-\(large ? "large" : "normal")-\(index)", app: app)
        }
        let last = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "计划-动作-", names[7])).firstMatch
        last.tap()
        XCTAssertEqual(last.value as? String, "已展开")
        capture(large ? "saved-plan-color-expanded-large" : "saved-plan-color-expanded-normal", app: app)
        last.tap()
        XCTAssertEqual(last.value as? String, "已收起")
        capture(large ? "saved-plan-color-collapsed-large" : "saved-plan-color-collapsed-normal", app: app)
        last.tap()
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "RIR 1–2")).firstMatch.exists)
        let condition = app.staticTexts["本组后条件递减，安全换片时执行"]
        XCTAssertFalse(condition.exists)
        let notes = app.buttons["计划-动作说明-器械坐姿侧平举，肩中束"]
        reveal(notes, app: app, fullyVisible: true)
        XCTAssertGreaterThanOrEqual(notes.frame.height, 44)
        let originalNotes = app.staticTexts["隔离测试保存的完整备注。不能安全快速换片时跳过递减，不同时做两种强化。"]
        notes.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].exists)
        let conditionWithCue = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@",
            "本组后条件递减，安全换片时执行")).firstMatch
        reveal(conditionWithCue, app: app)
        XCTAssertTrue(conditionWithCue.exists)
        reveal(originalNotes, app: app)
        XCTAssertTrue(originalNotes.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "RIR 1–2")).firstMatch.exists)
        capture(large ? "saved-plan-full-notes-large" : "saved-plan-full-notes-normal", app: app)
    }

    func testHomePlanContinuesOriginalOtherDateSession() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-home-plan-week"]
        app.launch()
        XCTAssertTrue(app.scrollViews["训练日期滚动"].waitForExistence(timeout: 20))
        selectDay(7, app: app)
        let probe = app.staticTexts["训练-只读校验"]
        let before = probe.value as? String
        let start = app.buttons["开始训练"]
        reveal(start, app: app, fullyVisible: true); start.tap()
        XCTAssertTrue(app.alerts["操作未完成"].waitForExistence(timeout: 5))
        app.alerts.buttons["知道了"].tap()
        XCTAssertEqual(probe.value as? String, before)
        let resume = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-其他日期继续-")).firstMatch
        XCTAssertTrue(resume.exists)
        reveal(resume, app: app, fullyVisible: true); resume.tap()
        XCTAssertTrue(app.staticTexts["原会话保留动作"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["第 1 组已完成"].firstMatch.exists)
        capture("home-plan-original-session-resumed", app: app)
    }

    func testHomePlanStartUsesIndependentRightAction() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-home-plan-week", "--ui-testing-home-plan-no-active"]
        app.launch()
        XCTAssertTrue(app.scrollViews["训练日期滚动"].waitForExistence(timeout: 20))
        selectDay(7, app: app)
        let start = app.buttons["开始训练"]
        reveal(start, app: app, fullyVisible: true); start.tap()
        XCTAssertTrue(app.buttons["完成第 1 组"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.navigationBars["查看计划"].exists)
        capture("home-plan-started-with-right-action", app: app)
    }

    private func launch(ready: Bool, large: Bool = false, preview: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-meal-camera-unavailable"] + (ready ? ["--ui-testing-coach-ready"] : [])
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        if preview { app.launchArguments.append("--ui-redesign-preview") }
        app.launch()
        XCTAssertTrue(app.buttons["主导航-训练"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.xfitTabButtons.count, 5)
        XCTAssertTrue(app.buttons["主导航-训练"].isSelected)
        XCTAssertTrue(app.scrollViews["训练日期滚动"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["展开本周日期"].exists)
        let formatter = DateFormatter(); formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        let day = Calendar.current.date(byAdding: .day, value: -2, to: Date())!
        let sourceDay = app.buttons["训练日期-" + formatter.string(from: day)]
        if sourceDay.waitForExistence(timeout: 2) {
            sourceDay.tap()
            XCTAssertTrue(app.otherElements["训练-当天实际"].waitForExistence(timeout: 5))
        } else {
            let today = app.buttons["训练日期-" + formatter.string(from: Date())]
            XCTAssertTrue(today.isSelected)
            XCTAssertFalse(app.buttons["训练-训练总结"].exists)
        }
        return app
    }
    private func reveal(_ element: XCUIElement, app: XCUIApplication, fullyVisible: Bool = false, attempts: Int = 8) {
        for _ in 0..<attempts {
            if !fullyVisible {
                if element.isHittable { return }
                app.scrollViews.firstMatch.swipeUp()
                continue
            }
            let navigationBottom = app.navigationBars.allElementsBoundByIndex.filter(\.isHittable).map { $0.frame.maxY }.max() ?? app.frame.minY
            let dateMenu = app.buttons["训练-日期菜单"]
            let top = max(navigationBottom, dateMenu.exists && dateMenu.isHittable ? dateMenu.frame.maxY + 6 : app.frame.minY)
            let visibleTabs = app.xfitTabButtons.allElementsBoundByIndex.filter(\.isHittable)
            var bottom = visibleTabs.isEmpty ? app.frame.maxY : app.xfitTabBar.frame.minY
            let coachFooter = app.otherElements["32组-底部操作"]
            if coachFooter.exists && !["32组-调整原因", "32组-保存本日新版本"].contains(element.exists ? element.identifier : "") {
                bottom = min(bottom, coachFooter.frame.minY)
            }
            let confirmationFooter = app.buttons["确认-保存安排"]
            if confirmationFooter.exists && confirmationFooter.isHittable
                && (element.exists ? element.identifier : "") != "确认-保存安排" {
                bottom = min(bottom, confirmationFooter.frame.minY)
            }
            let fixedPlan = app.buttons["复盘-下一次计划"]
            if fixedPlan.exists && fixedPlan.isHittable && element.identifier != fixedPlan.identifier {
                bottom = min(bottom, fixedPlan.frame.minY)
            }
            if element.exists {
                let frame = element.frame
                if element.isHittable && frame.minY >= top + 8 && frame.maxY <= bottom - 8 { return }
                // Hold before release so scroll inertia cannot overshoot the visible area.
                let viewport = max(1, bottom - top)
                let delta = (top + bottom) / 2 - frame.midY
                let distance = min(max(abs(delta), 32), min(180, viewport * 0.35))
                let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
                let startY = (delta < 0 ? bottom - 16 : top + 16) - app.frame.minY
                let start = origin.withOffset(CGVector(dx: 0, dy: startY))
                let end = origin.withOffset(CGVector(dx: 0,
                    dy: startY + (delta < 0 ? -distance : distance)))
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
            } else {
                app.scrollViews.firstMatch.swipeUp(velocity: .slow)
            }
        }
        if fullyVisible { XCTFail("目标控件仍未完整进入可操作区域：\(element.identifier)") }
        else { XCTAssertTrue(element.isHittable, "目标元素不能正常滚动到达：\(element)") }
    }
    private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func openSummary(_ app: XCUIApplication) {
        XCTAssertFalse(app.buttons["训练-训练总结"].exists)
        app.buttons["主导航-进展"].tap()
        if !app.navigationBars["训练历史"].exists {
            let more = app.buttons["进展-更多"]
            XCTAssertTrue(more.waitForExistence(timeout: 5))
            reveal(more, app: app)
            XCTAssertTrue(more.isHittable)
            XCTAssertGreaterThanOrEqual(more.frame.width, 44)
            XCTAssertGreaterThanOrEqual(more.frame.height, 44)
            more.tap()
            let history = app.buttons["训练历史"]
            XCTAssertTrue(history.waitForExistence(timeout: 5))
            XCTAssertTrue(history.isHittable)
            history.tap()
        }
        XCTAssertTrue(app.navigationBars["训练历史"].waitForExistence(timeout: 5))
        let summary = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "训练历史-记录-", "下肢综合 · 隔离测试")).firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "训练历史-记录-", "下肢综合 · 隔离测试")).count, 1)
        XCTAssertNotNil(UUID(uuidString: String(summary.identifier.dropFirst("训练历史-记录-".count))))
        reveal(summary, app: app)
        XCTAssertTrue(summary.isHittable)
        for title in ["查看本次复盘", "补充恢复反馈", "审阅下一次计划", "核对安排保存结果", "查看已确认安排"] {
            XCTAssertFalse(app.buttons[title].exists, "首页不再分散显示训练总结内部的操作")
        }
        XCTAssertFalse(app.staticTexts["可查看"].exists)
        summary.tap()
        XCTAssertTrue(app.navigationBars["训练总结"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["反馈-下一步或保存"].exists, "进入总结不自动弹出反馈")
    }

    private func dateKey(_ date: Date) -> String {
        let formatter = DateFormatter(); formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func assertWeekControls(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let dates = visibleDates(app)
        let strip = app.scrollViews["训练日期滚动"]
        let viewport = strip.frame
        let geometry = dates.count >= 2 ? "" : strip.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-")).allElementsBoundByIndex.map { button in
            let f = button.frame
            return button.identifier + String(format: " frame=%.17g,%.17g,%.17g,%.17g viewport=%.17g,%.17g,%.17g,%.17g hit=%@ contains=%@", Double(f.minX), Double(f.minY), Double(f.maxX), Double(f.maxY), Double(viewport.minX), Double(viewport.minY), Double(viewport.maxX), Double(viewport.maxY), String(button.isHittable), String(viewport.contains(f)))
        }.joined(separator: "\n")
        XCTAssertGreaterThanOrEqual(dates.count, 2, "连续日期条至少应有两个完整可点的日期\n" + geometry, file: file, line: line)
        XCTAssertEqual(Set(dates.map(\.identifier)).count, dates.count, "可见日期身份必须唯一", file: file, line: line)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let formatter = DateFormatter(); formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        var previous: (day: Date, frame: CGRect)?
        for date in dates {
            XCTAssertTrue(date.isHittable, file: file, line: line)
            XCTAssertGreaterThanOrEqual(date.frame.width, 44, file: file, line: line)
            XCTAssertGreaterThanOrEqual(date.frame.height, 44, file: file, line: line)
            let key = String(date.identifier.dropFirst("训练日期-".count))
            guard let day = formatter.date(from: key) else {
                XCTFail("日期按钮必须带真实本地日身份：\(date.identifier)", file: file, line: line)
                continue
            }
            XCTAssertTrue(date.label.hasPrefix(day.formatted(.dateTime.month().day().weekday())),
                "日期标签必须对应按钮本地日身份", file: file, line: line)
            if let previous {
                let expected = calendar.date(byAdding: .day, value: 1, to: previous.day)!
                XCTAssertEqual(key, formatter.string(from: expected), "完全可见日期必须逐日连续，不能缺中间一天", file: file, line: line)
                XCTAssertEqual(date.frame.minX, previous.frame.maxX, accuracy: 1,
                    "日期格之间不能出现整格空白或重叠", file: file, line: line)
                XCTAssertEqual(date.frame.minY, previous.frame.minY, accuracy: 1, file: file, line: line)
                XCTAssertEqual(date.frame.height, previous.frame.height, accuracy: 1, file: file, line: line)
            }
            previous = (day, date.frame)
        }
        if let first = dates.first, let last = dates.last {
            let viewport = app.scrollViews["训练日期滚动"].frame
            XCTAssertLessThan(first.frame.minX - viewport.minX, first.frame.width + 1,
                "日期条左侧最多只能裁切一格，不能隐藏完整日期格", file: file, line: line)
            XCTAssertLessThan(viewport.maxX - last.frame.maxX, last.frame.width + 1,
                "日期条右侧最多只能裁切一格，不能隐藏完整日期格", file: file, line: line)
        }
    }

    private func visibleDates(_ app: XCUIApplication) -> [XCUIElement] {
        let strip = app.scrollViews["训练日期滚动"]
        guard strip.exists else { return [] }
        let roundedViewport = dateViewport(strip.frame)
        return strip.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
            .allElementsBoundByIndex.filter { roundedViewport.contains($0.frame) && $0.isHittable }
            .sorted { $0.frame.minX < $1.frame.minX }
    }

    func testPersistentWeekKeepsTodayIndependentOfSelectedDate() {
        // Week navigation does not depend on a coach session two days ago;
        // that fixture is outside the visible week on Mondays and Tuesdays.
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let today = app.buttons["训练日期-" + dateKey(Date())]
        XCTAssertTrue(today.waitForExistence(timeout: 20))
        XCTAssertTrue(today.isHittable)
        XCTAssertTrue(today.isSelected)
        XCTAssertEqual(today.value as? String, "今天，已选中")
        assertWeekControls(app)
        capture("week-01-today-selected", app: app)

        guard let other = visibleDates(app).first(where: { $0.identifier != today.identifier }) else {
            return XCTFail("需要一个可见的其他日期")
        }
        other.tap()
        XCTAssertTrue(other.isSelected)
        XCTAssertEqual(other.value as? String, "已选中")
        XCTAssertFalse(today.isSelected)
        XCTAssertEqual(today.value as? String, "今天，未选中")
        assertWeekControls(app)
        capture("week-02-today-and-selection", app: app)

        app.buttons["训练-回到今天"].tap()
        XCTAssertTrue(today.isSelected)
        XCTAssertEqual(today.value as? String, "今天，已选中")
        assertTodayHidden(app)
    }

    private func verifyUpcomingTimeline(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach-loop", "--ui-testing-home-timeline"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        let today = app.buttons["训练日期-" + dateKey(Date())]
        XCTAssertTrue(today.waitForExistence(timeout: 20))
        XCTAssertTrue(today.isHittable)
        assertWeekControls(app)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-接下来-"))
        XCTAssertEqual(rows.count, 2)
        let bike = rows.matching(NSPredicate(format: "label CONTAINS %@", "固定单车")).firstMatch
        reveal(bike, app: app)
        XCTAssertTrue(bike.label.contains("35 分钟"))
        XCTAssertFalse(bike.label.contains("R1"))
        XCTAssertFalse(bike.label.contains("2026-"))
        capture(large ? "timeline-large" : "timeline-normal", app: app)
        bike.tap()
        XCTAssertTrue(app.navigationBars["训练安排"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["日程-日期菜单-" + dateKey(Date().addingTimeInterval(86_400))].exists)
        XCTAssertFalse(app.buttons["日程-日期菜单-" + dateKey(Date().addingTimeInterval(172_800))].exists)
        XCTAssertTrue(app.buttons["安排-完整日程"].exists)
        capture(large ? "timeline-detail-large" : "timeline-detail", app: app)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertTrue(app.scrollViews["训练日期滚动"].waitForExistence(timeout: 5))
        XCTAssertTrue(today.isSelected)
        XCTAssertEqual(today.value as? String, "今天，已选中")
        for _ in 0..<8 {
            if today.isHittable { break }
            app.scrollViews.firstMatch.swipeDown()
        }
        assertWeekControls(app)
        let tomorrow = app.buttons["训练日期-" + dateKey(Date().addingTimeInterval(86_400))]
        XCTAssertTrue(tomorrow.isHittable, "连续日期条应能点到今天旁边的明天，包括跨周或跨月")
        tomorrow.tap()
        XCTAssertTrue(tomorrow.isSelected)
        XCTAssertEqual(today.value as? String, "今天，未选中")
        XCTAssertFalse(rows.matching(NSPredicate(format: "label CONTAINS %@", "固定单车")).firstMatch.exists)
        XCTAssertTrue(rows.matching(NSPredicate(format: "label CONTAINS %@", "背部＋二头")).firstMatch.exists)
    }

    func testUpcomingTimelineOpensOnlyTheChosenPlanAndPreservesSelectedDate() {
        verifyUpcomingTimeline(large: false)
    }

    func testUpcomingTimelineLargeTypeKeepsDatesAndPlanNavigationReachable() {
        verifyUpcomingTimeline(large: true)
    }

    func testTrainingStatusStaysWithPartialWorkoutTitleAndPendingPlanIsSeparate() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-recorded-day", "--ui-testing-recorded-day-partial"]
        app.launch()
        let actual = app.otherElements["训练-场次-session:DAD00000-0000-4000-8000-000000000001"]
        XCTAssertTrue(actual.waitForExistence(timeout: 15))
        let status = actual.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "已记录")).firstMatch
        XCTAssertTrue(status.exists, app.debugDescription)
        XCTAssertEqual(actual.staticTexts["17 / 20"].label, "17 / 20")
        let title = actual.staticTexts["UI实际下肢"]
        XCTAssertEqual(title.label, "UI实际下肢")
        XCTAssertGreaterThanOrEqual(status.frame.minY, title.frame.maxY)
        XCTAssertLessThanOrEqual(status.frame.minY - title.frame.maxY, 16)
        assertWeekControls(app)
        capture("week-03-partial-status-with-title", app: app)
        let pending = app.buttons["训练-其他待完成安排"]
        reveal(pending, app: app)
        XCTAssertTrue(pending.label.contains("安排待完成"))
        XCTAssertFalse(actual.buttons["训练-其他待完成安排"].exists)
        XCTAssertGreaterThanOrEqual(pending.frame.minY, actual.frame.maxY)
    }

    func testFiveSprintPagesKeepTrainingNutritionProgressToolsAndProfileEntries() {
        let app = launch(ready: true)
        assertSimplifiedDateHeader(app)
        capture("01-training", app: app)
        revealWeek(app)
        let today = app.buttons["训练日期-" + dateKey(Date())]
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        today.tap()
        XCTAssertTrue(today.isSelected)
        selectDay(7, app: app)
        let nextWeekDay = app.buttons["训练日期-" + dateKey(Calendar.current.date(byAdding: .day, value: 7, to: Date())!)]
        XCTAssertTrue(nextWeekDay.waitForExistence(timeout: 5))
        XCTAssertTrue(nextWeekDay.isSelected)
        let returnToToday = app.buttons["训练-回到今天"]
        XCTAssertTrue(returnToToday.waitForExistence(timeout: 5))
        XCTAssertTrue(returnToToday.isHittable)
        returnToToday.tap()
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        XCTAssertTrue(today.isSelected)
        assertTodayHidden(app)
        capture("00-training-today", app: app)
        app.buttons["主导航-饮食"].tap()
        XCTAssertTrue(app.buttons["饮食-更多"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["饮食-拍照记餐"].exists)
        XCTAssertFalse(app.staticTexts["饮食。"].exists)
        capture("02-nutrition", app: app)
        app.buttons["主导航-进展"].tap()
        XCTAssertTrue(app.buttons["进展-身体"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["进展-更多"].exists)
        XCTAssertFalse(app.staticTexts["进展。"].exists)
        capture("03-progress", app: app)
        app.buttons["主导航-工具"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["工具中心"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["工具。"].exists)
        capture("04-tools", app: app)
        app.buttons["主导航-我的"].tap()
        XCTAssertTrue(app.staticTexts["训练档案"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["训练历史"].exists)
        XCTAssertTrue(app.buttons["打开设置"].exists)
        XCTAssertFalse(app.staticTexts["我的。"].exists)
        capture("04-profile", app: app)
    }

    func testRecordMealKeepsPhotoEntryAndCancelDoesNotAddAnotherMeal() {
        let app = launch(ready: true)
        app.buttons["主导航-饮食"].tap()
        XCTAssertTrue(app.staticTexts["隔离示例餐食"].waitForExistence(timeout: 5))
        let photo = app.buttons.matching(identifier: "饮食-拍照记餐").firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 5)); photo.tap()
        XCTAssertTrue(app.navigationBars["拍照记录"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["餐食照片-保存"].isEnabled)
        app.buttons["餐食照片-取消"].tap()
        let meals = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "饮食-餐食-"))
        XCTAssertTrue(meals.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(meals.count, 1)
    }

    func testMorningFeedbackIsOneQuestionAtATimeAndUnknownDateKeepsDraft() {
        let app = launch(ready: false)
        openSummary(app)
        let morning = app.buttons["复盘-次晨恢复"]
        reveal(morning, app: app); morning.tap()
        XCTAssertTrue(app.buttons["没有不适"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["和平时一样"].exists)
        capture("05-feedback", app: app)
        app.buttons["没有不适"].tap(); app.buttons["反馈-下一步或保存"].tap()
        XCTAssertTrue(app.buttons["和平时一样"].waitForExistence(timeout: 4))
        app.buttons["和平时一样"].tap(); app.buttons["反馈-下一步或保存"].tap()
        XCTAssertTrue(app.buttons["恢复不错"].waitForExistence(timeout: 4))
        app.buttons["恢复不错"].tap(); app.buttons["反馈-下一步或保存"].tap()
        XCTAssertTrue(app.buttons["复盘-下一次计划"].waitForExistence(timeout: 5))
        capture("06-review", app: app)
        app.buttons["复盘-下一次计划"].tap()
        let generate = app.buttons["计划-生成草案"]
        XCTAssertTrue(generate.waitForExistence(timeout: 5)); generate.tap()
        let review = app.buttons["计划-审阅确认"]
        XCTAssertTrue(review.waitForExistence(timeout: 5)); XCTAssertFalse(review.isEnabled)
        XCTAssertTrue(app.staticTexts["尚未选择"].exists)
        capture("07-draft", app: app)
    }

    func testTrainingPlanDateSheetCanCancelAndConfirmDraftDate() {
        let app = launch(ready: false)
        openSummary(app)
        app.buttons["复盘-下一次计划"].tap()
        let generate = app.buttons["计划-生成草案"]
        XCTAssertTrue(generate.waitForExistence(timeout: 5))
        generate.tap()

        let dateRow = app.buttons["计划-选择日期"]
        reveal(dateRow, app: app, fullyVisible: true)
        XCTAssertTrue(dateRow.isHittable)
        XCTAssertTrue(dateRow.label.contains("尚未选择"))
        dateRow.tap()
        let picker = app.navigationBars["选择训练日期"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.buttons["取消"].tap()
        XCTAssertTrue(dateRow.waitForExistence(timeout: 5))
        XCTAssertTrue(dateRow.label.contains("尚未选择"))
        dateRow.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let confirm = picker.buttons["选定日期"]
        XCTAssertTrue(confirm.isHittable)
        capture("coach-plan-date-picker", app: app)
        confirm.tap()

        let dated = NSPredicate(format: "label MATCHES %@", "(?s).*\\d{4}-\\d{2}-\\d{2}.*")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: dated, object: dateRow)], timeout: 5), .completed)
        XCTAssertFalse(picker.exists)
    }

    func testCompletePlanConfirmationSavesAndReadonlySnapshotRetainsDateAndDose() {
        let app = launch(ready: true)
        openSummary(app)
        app.buttons["复盘-下一次计划"].tap()
        let review = app.buttons["计划-审阅确认"]
        XCTAssertTrue(review.waitForExistence(timeout: 6)); XCTAssertTrue(review.isEnabled)
        capture("08-plan", app: app)
        review.tap()
        let checkbox = app.switches["确认-核对完整计划"]
        XCTAssertTrue(checkbox.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["确认-保存安排"].isEnabled)
        reveal(checkbox, app: app); checkbox.tap()
        XCTAssertTrue(app.buttons["确认-保存安排"].isEnabled)
        app.buttons["确认-保存安排"].tap()
        XCTAssertTrue(app.staticTexts["页标题-已安排"].waitForExistence(timeout: 8))
        capture("09-saved", app: app)
        app.buttons["完成"].tap()
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["训练总结"].waitForExistence(timeout: 5))
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "训练历史-记录-", "下肢综合 · 隔离测试")).firstMatch.waitForExistence(timeout: 5))
        openSummary(app)
        app.buttons["复盘-下一次计划"].tap()
        let snapshot = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "完整快照保留")).firstMatch
        reveal(snapshot, app: app); snapshot.tap()
        XCTAssertTrue(app.staticTexts["已保存安排 · 完整确认快照"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["测试腿举"].exists)
        capture("10-confirmed-snapshot", app: app)
    }

    func testHomeOmitsSummaryAndProgressKeepsRecoveryAndPlanReachable() {
        for ready in [false, true] {
            let app = launch(ready: ready)
            capture(ready ? "summary-home-with-ready-plan" : "summary-home-with-missing-recovery", app: app)
            openSummary(app)
            XCTAssertTrue(app.buttons["复盘-次晨恢复"].exists)
            XCTAssertTrue(app.buttons["复盘-下一次计划"].exists)
        }
    }

    func testLargestTextSummaryKeepsRecoveryAndPlanReachable() {
        let app = launch(ready: false, large: true)
        openSummary(app)
        let morning = app.buttons["复盘-次晨恢复"]
        reveal(morning, app: app, fullyVisible: true)
        XCTAssertGreaterThanOrEqual(morning.frame.height, 44)
        capture("summary-large", app: app)
        morning.tap()
        XCTAssertTrue(app.navigationBars["次晨恢复"].waitForExistence(timeout: 5))
        let choice = app.buttons["没有不适"]
        reveal(choice, app: app); choice.tap()
        XCTAssertTrue(choice.isSelected)
        app.navigationBars["次晨恢复"].buttons["稍后"].tap()
        XCTAssertTrue(app.navigationBars["训练总结"].waitForExistence(timeout: 5))
        reveal(morning, app: app, fullyVisible: true); morning.tap()
        XCTAssertTrue(app.navigationBars["次晨恢复"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["没有不适"].isSelected, "取消的反馈不能写入已有记录")
        app.navigationBars["次晨恢复"].buttons["稍后"].tap()
        XCTAssertTrue(app.navigationBars["训练总结"].waitForExistence(timeout: 5))
        let next = app.buttons["复盘-下一次计划"]
        XCTAssertTrue(next.isHittable)
        XCTAssertGreaterThanOrEqual(next.frame.height, 44)
        next.tap()
        XCTAssertTrue(app.navigationBars["下一次计划"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["计划-生成草案"].exists)
    }

    func testSprintSecondaryPagesAndEditorsRemainReachableWithoutSaving() {
        let app = launch(ready: true, preview: true)
        app.buttons["主导航-我的"].tap()
        app.buttons["身体记录"].tap()
        XCTAssertTrue(app.navigationBars["身体数据"].waitForExistence(timeout: 5))
        capture("11-body-records", app: app)
        app.buttons["快速记录体重"].tap()
        XCTAssertTrue(app.textFields["快速体重输入"].waitForExistence(timeout: 5))
        capture("12-weight-editor", app: app)
        app.buttons["取消"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["模板与动作"].tap()
        let library = app.buttons["动作库入口"]
        reveal(library, app: app); library.tap()
        XCTAssertTrue(app.navigationBars["动作库"].waitForExistence(timeout: 5))
        capture("13-exercise-library", app: app)
        app.buttons["新建动作"].tap()
        XCTAssertTrue(app.navigationBars["新建动作"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["保存"].isEnabled)
        capture("14-exercise-editor", app: app)
        app.buttons["取消"].tap()
        app.buttons["主导航-进展"].tap()
        app.buttons["进展-更多"].tap()
        let goal = app.buttons["目标与周期"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5)); goal.tap()
        XCTAssertTrue(app.navigationBars["目标与周期"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["减脂每周复盘"].waitForExistence(timeout: 5))
        capture("15-goal-cycle", app: app)
        app.buttons["主导航-饮食"].tap()
        let allMeals = app.buttons["餐单与备餐"]
        reveal(allMeals, app: app); allMeals.tap()
        XCTAssertTrue(app.navigationBars["餐单与备餐"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["饮食-明日备餐"].waitForExistence(timeout: 5))
        capture("16-nutrition-tools", app: app)
        let prep = app.buttons["饮食-明日备餐"]
        reveal(prep, app: app); prep.tap()
        XCTAssertTrue(app.buttons["备餐-食谱-午餐"].waitForExistence(timeout: 5))
        capture("17-meal-prep", app: app)
        app.buttons["备餐-食谱-午餐"].tap()
        XCTAssertTrue(app.navigationBars["食谱详情"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["食谱-原配方份数"].exists)
        capture("18-recipe", app: app)
    }

    func testSprintLargeTypeNavigationBodyAndDataActionsRemainReachable() {
        let app = launch(ready: true, large: true, preview: true)
        assertWeekControls(app)
        capture("19-large-training", app: app)
        app.buttons["主导航-饮食"].tap()
        let meal = app.buttons["饮食-拍照记餐"]
        reveal(meal, app: app)
        XCTAssertGreaterThanOrEqual(meal.frame.height, 44)
        capture("20-large-nutrition", app: app)
        app.buttons["主导航-进展"].tap()
        let more = app.buttons["进展-更多"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertTrue(more.isHittable)
        XCTAssertGreaterThanOrEqual(more.frame.width, 44)
        XCTAssertGreaterThanOrEqual(more.frame.height, 44)
        more.tap()
        let trends = app.buttons["原统计与趋势"]
        XCTAssertTrue(trends.waitForExistence(timeout: 5)); trends.tap()
        XCTAssertTrue(app.navigationBars["训练趋势"].waitForExistence(timeout: 5))
        capture("21a-large-training-trends", app: app)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["进展-身体"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["进展-身体趋势图"].firstMatch.exists)
        let body = app.buttons["记录与查看身体数据"]
        reveal(body, app: app)
        XCTAssertGreaterThanOrEqual(body.frame.height, 44)
        capture("21-large-progress", app: app)
        body.tap()
        XCTAssertTrue(app.navigationBars["身体数据"].waitForExistence(timeout: 5))
        capture("21b-large-body-records", app: app)
        app.buttons["主导航-我的"].tap()
        let settings = app.buttons["打开设置"]
        reveal(settings, app: app); settings.tap()
        XCTAssertTrue(app.buttons["设置-数据"].waitForExistence(timeout: 5))
        app.buttons["设置-数据"].tap()
        let generate = app.buttons["设置-生成备份"]
        reveal(generate, app: app)
        XCTAssertGreaterThanOrEqual(generate.frame.height, 44)
        XCTAssertTrue(app.buttons["设置-导入备份"].exists)
        capture("22-large-data", app: app)
    }

    func testSprintWorkoutKeepsPrefillEditableAndCompletesOnlySelectedSet() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-预填测试推胸-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 8))
        XCTAssertEqual(weight.value as? String, "25")
        XCTAssertEqual(app.buttons["完成第 1 组"].firstMatch.value as? String, "未完成")
        weight.tap()
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + "22.5")
        app.buttons["完成"].firstMatch.tap()
        capture("23-workout-editable", app: app)
        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5)); resume.tap()
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertEqual(weight.value as? String, "22.5")
        XCTAssertEqual(app.buttons["完成第 1 组"].firstMatch.value as? String, "未完成")
        let complete = app.buttons["完成第 1 组"].firstMatch
        reveal(complete, app: app); complete.tap()
        XCTAssertTrue(app.buttons["第 1 组已完成"].exists)
        XCTAssertEqual(app.buttons["完成第 2 组"].firstMatch.value as? String, "未完成")
        capture("24-workout-only-one-completed", app: app)
    }
    private func openCoach32Plan() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-coach32"]
        app.launch()
        let progress = app.buttons["主导航-进展"]
        XCTAssertTrue(progress.waitForExistence(timeout: 20));progress.tap()
        let more = app.buttons["进展-更多"]
        reveal(more,app: app);XCTAssertTrue(more.waitForExistence(timeout: 5));more.tap()
        let history = app.buttons["训练历史"]
        reveal(history,app: app);XCTAssertTrue(history.waitForExistence(timeout: 5));history.tap()
        let summary = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "训练历史-记录-", "自动32组 · 隔离测试")).firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 8));reveal(summary,app: app);summary.tap()
        XCTAssertTrue(app.navigationBars["训练总结"].waitForExistence(timeout: 6),app.debugDescription)
        let plan = app.buttons["复盘-下一次计划"]
        if !plan.waitForExistence(timeout: 8) { capture("coach32-summary-failure",app: app) }
        XCTAssertTrue(plan.exists,app.debugDescription);reveal(plan,app: app);plan.tap()
        XCTAssertTrue(app.buttons["32组-编辑单课"].waitForExistence(timeout: 8))
        return app
    }

    func testCoach32NormalEditorExposesFullPrescriptionAndExplanation() {
        let app = openCoach32Plan()
        app.buttons["32组-编辑单课"].tap()
        let movement = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "展开逐组目标与编辑")).firstMatch
        reveal(movement, app: app, fullyVisible: true); movement.tap()
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "32组-目标余力下限-")).firstMatch.exists)
        let reps = app.steppers.matching(NSPredicate(format: "label BEGINSWITH %@", "目标次数下限")).firstMatch
        reveal(reps, app: app, fullyVisible: true); XCTAssertTrue(reps.isHittable)
        let rest = app.steppers.matching(NSPredicate(format: "label BEGINSWITH %@", "休息下限")).firstMatch
        reveal(rest, app: app, fullyVisible: true); XCTAssertTrue(rest.isHittable)
        let cue = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND (elementType == %ld OR elementType == %ld)",
            "32组-努力条件-", XCUIElement.ElementType.textField.rawValue,
            XCUIElement.ElementType.textView.rawValue)).firstMatch
        reveal(cue, app: app, fullyVisible: true)
        XCTAssertTrue(cue.isEnabled)
        XCTAssertFalse((cue.value as? String ?? "").isEmpty)
        cue.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.buttons["完成"].firstMatch.tap()
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.keyboards.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 3), .completed)
        capture("coach32-full-prescription", app: app)
        let explanation = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "动作说明-")).firstMatch
        reveal(explanation, app: app, fullyVisible: true, attempts: 28); explanation.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].waitForExistence(timeout: 5))
        capture("coach32-exercise-explanation", app: app)
    }

    func testCoach32NormalFullReviewSaves32WithOriginalActuals() {
        let app = openCoach32Plan()
        let review = app.buttons["计划-审阅确认"]
        XCTAssertTrue(review.waitForExistence(timeout: 5));XCTAssertTrue(review.isEnabled, app.debugDescription);review.tap()
        XCTAssertTrue(app.otherElements["32组-完整审阅"].exists || app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "正常目标")).firstMatch.exists)
        let consent = app.switches["确认-核对完整计划"]
        reveal(consent,app: app);XCTAssertTrue(consent.exists)
        consent.tap();app.buttons["确认-保存安排"].tap()
        XCTAssertTrue(app.staticTexts["页标题-已安排"].waitForExistence(timeout: 10))
        capture("coach32-normal-saved",app: app)
    }

    private func enableSwitch(_ control: XCUIElement, app: XCUIApplication) {
        reveal(control, app: app, fullyVisible: true)
        XCTAssertTrue(control.isEnabled)
        let child = control.switches.firstMatch
        let target = child.exists ? child : control
        XCTAssertTrue(target.isHittable)
        if (control.value as? String) != "1" { target.tap() }
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: control)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 3), .completed, app.debugDescription)
        XCTAssertEqual(control.value as? String, "1")
    }

    func testCoach32DatedAdjustmentOmitThenFullReviewSaves() {
        let app = openCoach32Plan()
        app.buttons["32组-编辑单课"].tap()
        app.buttons["本日减量或替换"].tap()
        let toggle = app.switches["32组-单日调整"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        enableSwitch(toggle, app: app)
        let reason = app.textViews["32组-调整原因"]
        let field = reason.exists ? reason : app.textFields["32组-调整原因"]
        field.tap();field.typeText("本日明确时间减量")
        let done = app.buttons["完成"]
        if done.exists && done.isHittable { done.tap() }
        app.swipeUp()
        let omit = app.switches.matching(NSPredicate(format: "identifier BEGINSWITH %@", "32组-省去-")).firstMatch
        enableSwitch(omit, app: app)
        let save = app.buttons["32组-保存本日新版本"]
        reveal(save,app: app);XCTAssertTrue(save.isEnabled);save.tap()
        let review = app.buttons["计划-审阅确认"]
        XCTAssertTrue(review.waitForExistence(timeout: 5));XCTAssertTrue(review.isEnabled, app.debugDescription);review.tap()
        let adjustment = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "单日调整")).firstMatch
        XCTAssertTrue(adjustment.exists)
        let consent = app.switches["确认-核对完整计划"]
        enableSwitch(consent, app: app)
        let confirm = app.buttons["确认-保存安排"]
        XCTAssertTrue(confirm.isEnabled, app.debugDescription);confirm.tap()
        XCTAssertTrue(app.staticTexts["页标题-已安排"].waitForExistence(timeout: 10), app.debugDescription)
        capture("coach32-adjusted-saved",app: app)
    }

}
