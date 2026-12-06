import XCTest

final class TrainingNavigationSettingsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testFourDestinationsKeepCoreTabsAndOneSettingsEntry() {
        let app = launch()
        let titles = ["训练", "饮食", "进展", "我的"]
        XCTAssertEqual(app.xfitTabButtons.count, titles.count)
        XCTAssertFalse(app.buttons["主导航-工具"].exists)
        for title in titles {
            let tab = app.buttons["主导航-" + title]
            XCTAssertTrue(tab.exists)
            XCTAssertGreaterThanOrEqual(tab.frame.height, 44)
            tab.tap()
            XCTAssertTrue(tab.isSelected)
        }
        XCTAssertTrue(app.buttons["打开设置"].exists)
        XCTAssertTrue(app.buttons["偏好与编排"].exists)
        XCTAssertFalse(app.buttons["我的-整周训练教练"].exists)
        XCTAssertFalse(app.buttons["我的-备份与恢复"].exists)
        XCTAssertFalse(app.buttons["更多记录工具"].exists)
        XCTAssertFalse(app.buttons["导入历史训练"].exists)
        capture("four-tabs-profile-single-settings", app)

        app.buttons["主导航-训练"].tap()
        XCTAssertTrue(app.buttons["主导航-训练"].isSelected)
    }

    func testAddCardioUsesAccessiblePrimaryActionAndCanCancel() {
        let app = launch()
        let add = app.buttons["训练-添加当天运动"]
        reveal(add, app)
        add.tap()
        app.buttons["添加有氧运动"].tap()
        XCTAssertTrue(app.navigationBars["添加有氧"].waitForExistence(timeout: 5))
        let save = app.buttons["添加运动"]
        XCTAssertTrue(save.isHittable)
        XCTAssertGreaterThanOrEqual(save.frame.height, 44)
        capture("add-cardio-form", app)
        app.navigationBars["添加有氧"].buttons["取消"].tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["添加有氧"].exists)
    }

    func testPeakEraBrandKeepsFourPagesNutritionDateAndAboutReachable() {
        peakEraBrandWorkflow(large: false)
    }

    func testPeakEraBrandKeepsFourPagesNutritionDateAndAboutReachableAtLargestType() {
        peakEraBrandWorkflow(large: true)
    }

    func testPeakEraHomeScreenShowsInstalledBrand() {
        let app = launch()
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.activate()
        let icon = springboard.icons["PeakEra"].firstMatch
        func visibleIcon() -> Bool {
            guard icon.exists, icon.frame.width >= 44, icon.frame.height >= 44,
                  springboard.windows.firstMatch.frame.contains(icon.frame) else { return false }
            return icon.isHittable
        }
        if !visibleIcon() { springboard.swipeRight() }
        for _ in 0..<3 {
            if visibleIcon() { break }
            springboard.swipeLeft()
        }
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "peakera-installed-home-icon"
        attachment.lifetime = .keepAlways
        add(attachment)
        let hierarchy = XCTAttachment(string: springboard.debugDescription)
        hierarchy.name = "peakera-home-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        XCTAssertTrue(visibleIcon(), "系统主屏必须显示完整可点的已安装 PeakEra 图标")
        XCTAssertFalse(springboard.icons["渐强"].firstMatch.exists, "系统主屏不应残留旧显示名渐强")
        XCTAssertFalse(springboard.icons["Upcrest"].firstMatch.exists, "系统主屏不应残留旧显示名 Upcrest")
        app.activate()
        XCTAssertTrue(app.buttons["主导航-训练"].waitForExistence(timeout: 5))
    }

    private func peakEraBrandWorkflow(large: Bool) {
        let app = launch(large: large)
        let size = large ? "largest-type" : "normal-type"
        XCTAssertEqual(app.xfitTabButtons.count, 4)
        XCTAssertTrue(app.buttons["训练-日期菜单"].waitForExistence(timeout: 5))
        let schedule = app.buttons["训练-日程"]
        XCTAssertTrue(schedule.isHittable)
        XCTAssertGreaterThanOrEqual(schedule.frame.height, 44)
        assertNoTopBrand(app)
        capture("peakera-training-" + size, app)

        app.buttons["主导航-饮食"].tap()
        let range = app.staticTexts["饮食-浏览范围"]
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        let originalRange = range.label
        XCTAssertFalse(originalRange.isEmpty, "浏览范围必须向 VoiceOver 报告当前日期范围")
        let recordMeal = app.buttons["饮食-拍照记餐"]
        XCTAssertTrue(recordMeal.exists)
        XCTAssertTrue(recordMeal.isEnabled)
        assertNoTopBrand(app)
        capture("peakera-nutrition-" + size, app)

        let today = Date()
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today)!
        selectNutritionDate(tomorrow, displayedDate: today, app)
        XCTAssertNotEqual(range.label, originalRange)
        let future = app.staticTexts["未来日期"]
        reveal(future, app, requiresTap: false)
        XCTAssertTrue(future.exists)
        XCTAssertFalse(recordMeal.isEnabled, "未来日期仍不能记录餐食")
        capture("peakera-nutrition-future-" + size, app)
        selectNutritionDate(today, displayedDate: tomorrow, app)
        XCTAssertFalse(app.staticTexts["未来日期"].exists)
        XCTAssertTrue(recordMeal.isEnabled)
        app.buttons["饮食-回本周"].tap()
        XCTAssertEqual(range.label, originalRange, "返回本周必须回读原来的日期范围")

        app.buttons["主导航-进展"].tap()
        let body = app.buttons["进展-身体"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        let more = app.buttons["进展-更多"]
        XCTAssertTrue(more.exists)
        XCTAssertTrue(more.isHittable)
        XCTAssertGreaterThanOrEqual(more.frame.width, 44)
        XCTAssertGreaterThanOrEqual(more.frame.height, 44)
        more.tap()
        XCTAssertTrue(app.buttons["训练历史"].waitForExistence(timeout: 5))
        app.buttons["训练历史"].tap()
        XCTAssertTrue(app.navigationBars["训练历史"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(body.frame.height, 44)
        body.tap()
        XCTAssertTrue(body.isSelected)
        XCTAssertTrue(app.buttons["记录与查看身体数据"].exists)
        assertNoTopBrand(app)
        capture("peakera-progress-" + size, app)

        app.buttons["主导航-我的"].tap()
        XCTAssertTrue(app.staticTexts["训练档案"].waitForExistence(timeout: 5))
        let settings = app.buttons["打开设置"]
        reveal(settings, app)
        XCTAssertGreaterThanOrEqual(settings.frame.height, 44)
        assertNoTopBrand(app)
        capture("peakera-profile-" + size, app)
        settings.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        let about = app.buttons["设置-关于"].firstMatch
        reveal(about, app)
        XCTAssertTrue(about.label.contains("关于 PeakEra"))
        XCTAssertGreaterThanOrEqual(about.frame.height, 44)
        about.tap()
        let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "PeakEra ")).firstMatch
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        reveal(version, app, requiresTap: false)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "X-Fit")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "渐强")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Upcrest")).firstMatch.exists)
        capture("peakera-about-" + size, app)
        app.navigationBars["设置"].buttons.firstMatch.tap()
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        app.buttons["主导航-训练"].tap()
        XCTAssertTrue(app.buttons["训练-日期菜单"].waitForExistence(timeout: 5))
    }

    private func assertNoTopBrand(_ app: XCUIApplication) {
        XCTAssertFalse(app.staticTexts["XFIT"].exists)
        for page in ["训练", "饮食", "进展", "我的"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: page + "。").firstMatch.exists)
        }
    }

    private func selectNutritionDate(_ targetDate: Date, displayedDate: Date, _ app: XCUIApplication) {
        let more = app.buttons["饮食-更多"]
        reveal(more, app)
        XCTAssertGreaterThanOrEqual(more.frame.width, 44)
        XCTAssertGreaterThanOrEqual(more.frame.height, 44)
        more.tap()
        let date = app.buttons["饮食-选择日期"]
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        XCTAssertEqual(date.label, "选择饮食日期")
        XCTAssertTrue(date.isHittable)
        date.tap()
        XCTAssertTrue(app.descendants(matching: .any)["饮食-日期选择器"].waitForExistence(timeout: 5))
        if !Calendar.current.isDate(displayedDate, equalTo: targetDate, toGranularity: .month) {
            let labels = targetDate > displayedDate
                ? ["下个月", "下月", "Next Month", "Next month"]
                : ["上个月", "上月", "Previous Month", "Previous month"]
            let month = app.buttons.matching(NSPredicate(format: "label IN %@", labels))
                .allElementsBoundByIndex.first(where: \.isHittable)
            guard let month else { return XCTFail("系统日期选择器缺少可访问的月份切换按钮") }
            month.tap()
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN"); formatter.dateFormat = "yyyy年M月d日"
        let chinese = formatter.string(from: targetDate)
        formatter.locale = Locale(identifier: "en_US"); formatter.dateFormat = "MMMM d, yyyy"
        let english = formatter.string(from: targetDate)
        let fullDate = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", chinese, english))
            .allElementsBoundByIndex.first(where: \.isHittable)
        let number = String(Calendar.current.component(.day, from: targetDate))
        let day = app.buttons.matching(NSPredicate(format: "label IN %@", [number, number + "日"]))
            .allElementsBoundByIndex.first(where: \.isHittable)
        let dayText = app.staticTexts.matching(NSPredicate(format: "label IN %@", [number, number + "日"]))
            .allElementsBoundByIndex.first(where: \.isHittable)
        guard let target = fullDate ?? day ?? dayText else { return XCTFail("系统日期选择器无法找到目标日期") }
        target.tap()
        let done = app.buttons["完成"].firstMatch
        XCTAssertTrue(done.isHittable)
        done.tap()
        XCTAssertTrue(app.staticTexts["饮食-浏览范围"].waitForExistence(timeout: 5))
    }

    func testSettingsKeepsImportExportAndHealthReachableAtLargestType() {
        let app = launch(large: true)
        app.buttons["主导航-我的"].tap()
        let settings = app.buttons["打开设置"]
        reveal(settings, app); settings.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["设置-通用"].isSelected)
        XCTAssertTrue(app.switches.matching(NSPredicate(format: "label CONTAINS %@", "训练日提醒")).firstMatch.exists)
        let health = app.buttons["设置-健康数据说明"]
        reveal(health, app)
        XCTAssertTrue(health.isHittable)
        let terminology = app.buttons["设置-动作名称审核"]
        XCTAssertFalse(terminology.exists)

        app.buttons["设置-数据"].tap()
        XCTAssertFalse(terminology.exists)
        let backup = app.buttons["设置-生成备份"]
        XCTAssertTrue(backup.waitForExistence(timeout: 5))
        reveal(backup, app)
        XCTAssertGreaterThanOrEqual(backup.frame.height, 44)
        let historyImport = app.buttons["设置-导入历史训练"]
        reveal(historyImport, app); historyImport.tap()
        XCTAssertTrue(app.navigationBars["导入历史训练"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["设置-导出减脂周期"].exists)
        let restore = app.buttons["设置-导入备份"]
        reveal(restore, app)
        XCTAssertTrue(restore.isHittable)
        let csv = app.buttons["设置-生成训练CSV"]
        reveal(csv, app)
        XCTAssertTrue(csv.isHittable)
        capture("settings-data-largest-type", app)
    }

    func testDateSelectionRetainsTodayAndTrainingStatus() {
        dateSelectionRetainsToday(large: false)
    }

    func testDateSelectionRetainsTodayAndTrainingStatusAtLargestType() {
        dateSelectionRetainsToday(large: true)
    }

    private func dateSelectionRetainsToday(large: Bool) {
        let app = launch(large: large)
        let strip = app.scrollViews["训练日期滚动"]
        XCTAssertTrue(strip.waitForExistence(timeout: 5))
        reveal(strip, app)
        let frame = strip.frame
        let rounding = max(abs(frame.maxX), abs(frame.maxY)).ulp * 8
        let viewport = frame.insetBy(dx: -rounding, dy: -rounding)
        let days = strip.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
            .allElementsBoundByIndex.filter { viewport.contains($0.frame) && $0.isHittable }
            .map { app.buttons[$0.identifier] }
            .sorted { $0.frame.minX < $1.frame.minX }
        XCTAssertGreaterThanOrEqual(days.count, 2, "需有至少两个完整可点的日期")
        XCTAssertEqual(Set(days.map(\.identifier)).count, days.count)
        let formatter = DateFormatter(); formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        var previous: (day: Date, frame: CGRect)?
        for day in days {
            XCTAssertGreaterThanOrEqual(day.frame.width, 44)
            XCTAssertGreaterThanOrEqual(day.frame.height, 44)
            let key = String(day.identifier.dropFirst("训练日期-".count))
            guard let represented = formatter.date(from: key) else { return XCTFail("日期身份不是有效本地日：\(key)") }
            if let previous {
                XCTAssertEqual(key, formatter.string(from: Calendar.current.date(byAdding: .day, value: 1, to: previous.day)!))
                XCTAssertEqual(day.frame.minX, previous.frame.maxX, accuracy: 1, "可见日期格中间不能缺一格")
            }
            previous = (represented, day.frame)
        }
        XCTAssertFalse(app.staticTexts["训练。"].exists)
        XCTAssertFalse(app.buttons["上一周"].exists)
        XCTAssertFalse(app.buttons["下一周"].exists)
        XCTAssertTrue(app.buttons["训练-日程"].isHittable)
        XCTAssertFalse(app.buttons["训练-回到今天"].exists, "初始今天完整可见时不显示返回入口")
        guard let today = days.first(where: { ($0.value as? String)?.contains("今天") == true }),
              let other = days.first(where: { $0.identifier != today.identifier }) else {
            return XCTFail("需要可见的今天和另外一天")
        }
        let todayLabel = today.label
        XCTAssertTrue(today.isSelected)
        other.tap()
        XCTAssertTrue(other.isSelected)
        XCTAssertTrue((today.value as? String)?.contains("今天") == true)
        XCTAssertEqual(today.label, todayLabel)
        XCTAssertTrue(app.buttons["训练-回到今天"].waitForExistence(timeout: 3), "选中其他日期时显示返回今天")
        today.tap()
        XCTAssertTrue(today.isSelected)
        XCTAssertFalse(other.isSelected)
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
            object: app.buttons["训练-回到今天"])
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 3), .completed, "选中今天且完整可见后应隐藏返回入口")
        capture(large ? "date-selection-largest-type" : "date-green-selection-without-outline", app)
    }

    func testAboutCreditsEmotionArtworkAndLicense() {
        let app = launch()
        app.buttons["主导航-我的"].tap()
        let settings = app.buttons["打开设置"]
        reveal(settings, app); settings.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        let about = app.buttons["设置-关于"].firstMatch
        reveal(about, app); about.tap()
        let source = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH %@", "OpenMoji")).firstMatch
        let license = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH %@", "CC BY-SA 4.0")).firstMatch
        reveal(source, app)
        XCTAssertTrue(source.isHittable)
        reveal(license, app)
        XCTAssertTrue(license.isHittable)
        capture("settings-openmoji-credit", app)
    }

    func testPreferenceGroupsKeepDuplicateAndUnknownOriginalRules() {
        let app = launch(dailyRecording: true)
        app.buttons["主导航-我的"].tap()
        app.buttons["偏好与编排"].tap()
        XCTAssertTrue(app.navigationBars["训练偏好"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.descendants(matching: .any)["训练偏好-摘要"].exists)
        let version = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "TP-DAILY-RECORDING-UI")).firstMatch
        reveal(version, app)
        XCTAssertTrue(version.exists)
        let complete = app.buttons["训练偏好-完整规则"]
        reveal(complete, app); complete.tap()
        let unknown = app.staticTexts["UI新增未知约束，必须保留原文"]
        reveal(unknown, app, requiresTap: false)
        XCTAssertTrue(unknown.exists)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "UI重复约束原文")).count, 2)
        capture("daily-preferences-original-rules", app)
    }

    func testBodyHistoryShowsRecentSummaryAndAllSourcesHaveDetails() {
        let app = launch(dailyRecording: true)
        app.buttons["主导航-我的"].tap()
        let body = app.buttons["身体记录"]
        reveal(body, app); body.tap()
        XCTAssertTrue(app.navigationBars["身体数据"].waitForExistence(timeout: 4))
        let all = app.buttons["身体历史-查看全部"]
        reveal(all, app)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "完整尾部证据")).firstMatch.exists,
            "近期摘要不应展开来源长备注")
        let recent = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "身体历史-记录-"))
        reveal(recent.element(boundBy: 2), app)
        XCTAssertEqual(recent.count, 3)
        capture("daily-history-recent-three", app)
        recent.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["身体记录详情"].waitForExistence(timeout: 4))
        let notes = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "UI身体来源完整备注：")).firstMatch
        reveal(notes, app)
        XCTAssertTrue(notes.label.hasSuffix("完整尾部证据"))
        XCTAssertTrue(app.buttons["身体详情-编辑"].exists)
        XCTAssertTrue(app.buttons["身体详情-删除"].exists)
        let delete = app.buttons["身体详情-删除"]
        reveal(delete, app); delete.tap()
        app.navigationBars["身体记录详情"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars["身体记录详情"].exists)
        delete.tap()
        let confirmDelete = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@",
            "删除记录", "身体详情-删除")).firstMatch
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 4))
        confirmDelete.tap()
        XCTAssertTrue(app.navigationBars["身体数据"].waitForExistence(timeout: 4))
        reveal(all, app); all.tap()
        let health = app.buttons["身体历史-记录-D9110900-0000-4000-8000-000000000001"]
        reveal(health, app); health.tap()
        XCTAssertTrue(app.navigationBars["身体记录详情"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["UI健康来源原文，完整尾部证据"].exists)
        XCTAssertFalse(app.buttons["身体详情-编辑"].exists)
        XCTAssertFalse(app.buttons["身体详情-删除"].exists)
        capture("daily-history-health-readonly-details", app)
    }

    func testDailyRecordingPagesRemainReachableAtLargestType() {
        let app = launch(large: true, dailyRecording: true)
        app.buttons["主导航-我的"].tap()
        let preferences = app.buttons["偏好与编排"]
        reveal(preferences, app); preferences.tap()
        let complete = app.buttons["训练偏好-完整规则"]
        reveal(complete, app)
        XCTAssertTrue(complete.isHittable)
        complete.tap()
        let unknown = app.staticTexts["UI新增未知约束，必须保留原文"]
        reveal(unknown, app, requiresTap: false)
        XCTAssertTrue(unknown.exists)
        capture("daily-preferences-largest-type", app)
        app.navigationBars.buttons.firstMatch.tap()
        let body = app.buttons["身体记录"]
        reveal(body, app); body.tap()
        let all = app.buttons["身体历史-查看全部"]
        reveal(all, app)
        XCTAssertTrue(all.isHittable)
        XCTAssertGreaterThanOrEqual(all.frame.height, 44)
        all.tap()
        let health = app.buttons["身体历史-记录-D9110900-0000-4000-8000-000000000001"]
        reveal(health, app); health.tap()
        XCTAssertTrue(app.navigationBars["身体记录详情"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["身体详情-编辑"].exists)
        XCTAssertFalse(app.buttons["身体详情-删除"].exists)
        capture("daily-history-largest-type", app)
    }

    private func launch(large: Bool = false, dailyRecording: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview"]
        if dailyRecording { app.launchArguments.append("--ui-testing-daily-recording") }
        if large {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        XCTAssertTrue(app.buttons["主导航-训练"].waitForExistence(timeout: 15))
        return app
    }

    private func reveal(_ item: XCUIElement, _ app: XCUIApplication, requiresTap: Bool = true) {
        let scroll = app.scrollViews.firstMatch.exists ? app.scrollViews.firstMatch : app.collectionViews.firstMatch
        XCTAssertTrue(scroll.exists)
        var lastViewport = CGRect.zero
        for _ in 0..<10 {
            let viewport = scroll.frame
            let navigation = app.navigationBars.firstMatch
            let tabBar = app.descendants(matching: .any).matching(identifier: "主导航").firstMatch
            let review = app.buttons["计划-审阅确认"]
            let top = max(viewport.minY, navigation.exists ? navigation.frame.maxY : viewport.minY)
            var bottom = min(viewport.maxY, tabBar.exists ? tabBar.frame.minY : app.frame.maxY)
            if review.exists { bottom = min(bottom, review.frame.minY) }
            let visible = CGRect(x: viewport.minX, y: top, width: viewport.width, height: bottom - top)
            lastViewport = visible
            guard visible.height > 0 else { break }
            if !item.exists {
                scroll.swipeUp(velocity: .slow)
                continue
            }
            var needsDown = false
            var distance = visible.height
            if item.exists {
                let frame = item.frame
                let readable = !requiresTap || item.isHittable
                if readable && visible.contains(frame) { return }
                needsDown = frame.midY < visible.midY
                if !visible.intersects(frame) {
                    if needsDown { scroll.swipeDown(velocity: .slow) }
                    else { scroll.swipeUp(velocity: .slow) }
                    continue
                }
                distance = abs(frame.midY - visible.midY)
            }
            // R2 small-screen AX shows a one-point clipped card edge after
            // inertial overshoot. Center the complete target with a slow drag
            // and hold its end to stop momentum; retain full-frame assertions.
            let cap = min(180, visible.height * 0.6)
            let travel = min(cap, max(12, distance))
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: visible.midX, dy: visible.midY + (needsDown ? -travel / 2 : travel / 2)))
            let end = origin.withOffset(CGVector(dx: visible.midX, dy: visible.midY + (needsDown ? travel / 2 : -travel / 2)))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "unreachable-content-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        capture("unreachable-content-viewport", app)
        XCTFail("内容必须完整滚动到导航栏与固定底栏之间：\(item)，frame=\(item.frame)，viewport=\(lastViewport)，requiresTap=\(requiresTap)，isHittable=\(item.isHittable)")
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

final class TrainingUIAcceptanceCaptureUITests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["XFIT_CAPTURE_TRAINING_AUDIT"] == "1",
            "Set TEST_RUNNER_XFIT_CAPTURE_TRAINING_AUDIT=1 to capture 28-page training review screenshots."
        )
        continueAfterFailure = false
    }

    private func snap(_ name: String, _ app: XCUIApplication) {
        Thread.sleep(forTimeInterval: 0.35)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        let scroll = app.scrollViews.firstMatch.exists ? app.scrollViews.firstMatch : app.collectionViews.firstMatch
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            if scroll.exists { scroll.swipeUp() }
        }
    }

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"] + args
        app.launch()
        XCTAssertTrue(app.buttons["主导航-训练"].waitForExistence(timeout: 20))
        return app
    }

    func testCapture01_HomeMenuScheduleBuilderAndAddCardio() {
        let app = launch(["--ui-testing-coach-loop", "--ui-testing-home-timeline", "--ui-testing-date-menu", "--ui-testing-real-artwork-plan"])
        XCTAssertTrue(app.buttons["训练-日期菜单"].waitForExistence(timeout: 10))
        snap("TR-01_训练首页", app)

        app.buttons["训练-日期菜单"].tap()
        XCTAssertTrue(app.navigationBars["训练菜单"].waitForExistence(timeout: 8))
        snap("TR-02_训练菜单", app)

        app.buttons["日期菜单-添加项目"].tap()
        let addRope = app.buttons["日期菜单-添加跳绳"]
        XCTAssertTrue(addRope.waitForExistence(timeout: 5)); addRope.tap()
        XCTAssertTrue(app.navigationBars["安排跳绳"].waitForExistence(timeout: 5))
        snap("TR-23_安排跳绳", app)
        app.navigationBars["安排跳绳"].buttons["取消"].tap()
        app.navigationBars["训练菜单"].buttons.firstMatch.tap()

        let addToday = app.buttons["训练-添加当天运动"]
        scrollTo(addToday, in: app); addToday.tap()
        let addStrength = app.buttons["添加力量训练"]
        XCTAssertTrue(addStrength.waitForExistence(timeout: 5)); addStrength.tap()
        let addExercise = app.buttons["今日编排-添加动作"]
        XCTAssertTrue(addExercise.waitForExistence(timeout: 8)); addExercise.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("杠铃卧推")
        let bench = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "杠铃卧推")).firstMatch
        XCTAssertTrue(bench.waitForExistence(timeout: 5)); bench.tap()
        if app.navigationBars["本次设置"].waitForExistence(timeout: 5) {
            app.buttons["使用上次设置"].tap()
        }
        XCTAssertTrue(app.buttons["今日编排-保存计划"].waitForExistence(timeout: 8))
        snap("TR-12_手动安排力量训练", app)
        app.navigationBars.buttons.firstMatch.tap()

        scrollTo(addToday, in: app); addToday.tap()
        let addCardio = app.buttons["添加有氧运动"]
        XCTAssertTrue(addCardio.waitForExistence(timeout: 5)); addCardio.tap()
        XCTAssertTrue(app.navigationBars["添加有氧"].waitForExistence(timeout: 5))
        snap("TR-20_添加有氧", app)
        app.navigationBars["添加有氧"].buttons["取消"].tap()

        let scheduleBtn = app.buttons["训练-日程"]
        XCTAssertTrue(scheduleBtn.waitForExistence(timeout: 5)); scheduleBtn.tap()
        XCTAssertTrue(app.navigationBars["训练日程"].waitForExistence(timeout: 8))
        snap("TR-03_训练日程", app)

        app.buttons["日程-选择月份"].tap()
        XCTAssertTrue(app.navigationBars["选择月份"].waitForExistence(timeout: 5))
        snap("TR-04_选择月份", app)
        app.navigationBars["选择月份"].buttons["取消"].tap()

        app.buttons["新增训练安排"].tap()
        let fromTemplate = app.buttons["从现有模板安排"]
        XCTAssertTrue(fromTemplate.waitForExistence(timeout: 5)); fromTemplate.tap()
        XCTAssertTrue(app.navigationBars["临时加练"].waitForExistence(timeout: 5))
        snap("TR-05_临时加练", app)
        app.navigationBars["临时加练"].buttons["取消"].tap()
    }

    func testCapture02_SavedPlanEditSwapAndOrder() {
        let app = launch(["--ui-testing-editable-plan", "--ui-testing-strength-order", "--ui-testing-real-artwork-plan"])
        let viewPlan = app.buttons["训练-查看计划"]
        XCTAssertTrue(viewPlan.waitForExistence(timeout: 10)); viewPlan.tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 8))
        let expandAll = app.buttons["计划-全部展开"]
        if expandAll.waitForExistence(timeout: 3) { expandAll.tap() }
        snap("TR-07_查看计划", app)

        let orderBtn = app.buttons["计划-调整顺序"]
        scrollTo(orderBtn, in: app); orderBtn.tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForExistence(timeout: 6))
        snap("TR-27a_待练计划动作顺序", app)
        let moveDown = app.buttons["下移动作-杠铃卧推"]
        XCTAssertTrue(moveDown.waitForExistence(timeout: 5)); moveDown.tap()
        let previewOrder = app.buttons["计划编辑-预览"]
        scrollTo(previewOrder, in: app); previewOrder.tap()
        XCTAssertTrue(app.navigationBars["确认动作顺序"].waitForExistence(timeout: 5))
        snap("TR-27b_确认动作顺序", app)
        app.navigationBars["确认动作顺序"].buttons["返回编辑"].tap()
        app.navigationBars["动作顺序"].buttons["取消"].tap()

        let editBtn = app.buttons["计划-编辑"]
        XCTAssertTrue(editBtn.waitForExistence(timeout: 6)); editBtn.tap()
        XCTAssertTrue(app.navigationBars["编辑计划"].waitForExistence(timeout: 6))
        snap("TR-08a_编辑计划", app)
        app.navigationBars["编辑计划"].buttons["取消"].tap()

        let cardioApp = launch(["--ui-testing-editable-plan"])
        let cardioPlan = cardioApp.buttons["训练-查看计划-EBAE7A90-2026-4118-8000-000000000001"]
        XCTAssertTrue(cardioPlan.waitForExistence(timeout: 10)); scrollTo(cardioPlan, in: cardioApp); cardioPlan.tap()
        XCTAssertTrue(cardioApp.navigationBars["查看计划"].waitForExistence(timeout: 8))
        cardioApp.buttons["计划-编辑"].tap()
        XCTAssertTrue(cardioApp.navigationBars["编辑计划"].waitForExistence(timeout: 6))
        let cardioProject = cardioApp.buttons["计划编辑-有氧项目"]
        XCTAssertTrue(cardioProject.waitForExistence(timeout: 5)); scrollTo(cardioProject, in: cardioApp); cardioProject.tap()
        XCTAssertTrue(cardioApp.navigationBars["选择有氧项目"].waitForExistence(timeout: 5))
        snap("TR-11_选择有氧项目", cardioApp)
        let elliptical = cardioApp.buttons["计划编辑-有氧选项-椭圆机"]
        if elliptical.waitForExistence(timeout: 3) {
            elliptical.tap()
        } else {
            cardioApp.navigationBars["选择有氧项目"].buttons["取消"].tap()
        }
        let previewCardio = cardioApp.buttons["计划编辑-预览"]
        if previewCardio.waitForExistence(timeout: 4) && previewCardio.isEnabled {
            scrollTo(previewCardio, in: cardioApp); previewCardio.tap()
            XCTAssertTrue(cardioApp.navigationBars["确认计划"].waitForExistence(timeout: 5))
            snap("TR-08b_确认计划", cardioApp)
            cardioApp.navigationBars["确认计划"].buttons["返回编辑"].tap()
        }
        cardioApp.navigationBars["编辑计划"].buttons["取消"].tap()

        cardioApp.buttons["计划-更多"].tap()
        let swapBtn = cardioApp.buttons["计划-互换两天"]
        XCTAssertTrue(swapBtn.waitForExistence(timeout: 5)); swapBtn.tap()
        XCTAssertTrue(cardioApp.navigationBars["选日期"].waitForExistence(timeout: 6))
        snap("TR-10a_互换两天_选日期", cardioApp)
        let candidate = cardioApp.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "计划互换-候选-")).firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout: 5)); candidate.tap()
        XCTAssertTrue(cardioApp.navigationBars["互换预览"].waitForExistence(timeout: 6))
        snap("TR-10b_互换两天_互换预览", cardioApp)

        let activeApp = launch(["--ui-testing-editable-plan", "--ui-testing-editable-plan-active", "--ui-testing-strength-order", "--ui-testing-real-artwork-plan"])
        let activePlan = activeApp.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-查看计划")).firstMatch
        XCTAssertTrue(activePlan.waitForExistence(timeout: 10)); scrollTo(activePlan, in: activeApp); activePlan.tap()
        XCTAssertTrue(activeApp.navigationBars["查看计划"].waitForExistence(timeout: 8))
        activeApp.buttons["计划-调整剩余"].tap()
        XCTAssertTrue(activeApp.navigationBars["调整剩余"].waitForExistence(timeout: 6))
        snap("TR-09_调整剩余", activeApp)
        activeApp.navigationBars["调整剩余"].buttons["取消"].tap()
        activeApp.buttons["计划-调整顺序"].tap()
        XCTAssertTrue(activeApp.navigationBars["动作顺序"].waitForExistence(timeout: 6))
        snap("TR-28_已开始计划动作顺序", activeApp)
    }

    func testCapture03_ActiveWorkoutSubsheetsRIRAndCompletion() {
        let app = launch(["--ui-testing-real-artwork-plan"])
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let firstComplete = app.buttons["完成第 1 组"].firstMatch
        XCTAssertTrue(firstComplete.waitForExistence(timeout: 10)); firstComplete.tap()
        snap("TR-14_进行中训练", app)

        let details = app.buttons["active-exercise-details-杠铃卧推"]
        scrollTo(details, in: app); details.tap()
        XCTAssertTrue(app.navigationBars["动作详情"].waitForExistence(timeout: 6))
        snap("TR-15_实练动作详情", app)

        let prMenu = app.buttons["active-pr-tests-杠铃卧推"]
        scrollTo(prMenu, in: app); prMenu.tap()
        let prSet1 = app.buttons["pr-test-set-1"]
        if prSet1.waitForExistence(timeout: 4) {
            prSet1.tap()
            let rir = app.buttons["rir-杠铃卧推-1"]
            if rir.waitForExistence(timeout: 5) {
                scrollTo(rir, in: app); rir.tap()
                XCTAssertTrue(app.navigationBars["记录余力"].waitForExistence(timeout: 5))
                snap("TR-18_记录余力", app)
                app.navigationBars["记录余力"].buttons["取消"].tap()
            }
        } else {
            app.buttons["关闭动作详情"].tap()
        }

        let adjust = app.buttons["active-workout-adjust-exercises"]
        scrollTo(adjust, in: app); adjust.tap()
        XCTAssertTrue(app.navigationBars["调整动作"].waitForExistence(timeout: 6))
        snap("TR-17_调整动作", app)

        let order = app.buttons["active-adjust-order"]
        XCTAssertTrue(order.waitForExistence(timeout: 5)); order.tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForExistence(timeout: 6))
        snap("TR-16_本次动作排序", app)
        app.buttons["完成动作排序"].tap()
        app.buttons["active-adjust-done"].tap()

        let finish = app.buttons["active-workout-finish"]
        scrollTo(finish, in: app); finish.tap()
        let confirm = app.buttons["完成训练"]
        if confirm.waitForExistence(timeout: 3) { confirm.tap() }
        let card = app.descendants(matching: .any)["训练完成-卡片"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        snap("TR-19_训练完成反馈", app)
    }

    func testCapture04_CardioRopeRescheduleAndQuickBackfill() {
        let cardioApp = launch(["--ui-testing-coach-loop", "--ui-testing-cardio-menu"])
        let recordCardio = cardioApp.buttons["训练-记录有氧"]
        XCTAssertTrue(recordCardio.waitForExistence(timeout: 12)); recordCardio.tap()
        XCTAssertTrue(cardioApp.navigationBars["记录有氧"].waitForExistence(timeout: 6))
        snap("TR-21_记录有氧", cardioApp)
        let mins = cardioApp.textFields["有氧-实际分钟"]
        mins.tap(); mins.typeText("35")
        cardioApp.buttons["有氧-收起键盘"].tap()
        cardioApp.buttons["有氧-保存实际"].tap()
        let viewCardio = cardioApp.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-查看记录-")).firstMatch
        XCTAssertTrue(viewCardio.waitForExistence(timeout: 8)); viewCardio.tap()
        XCTAssertTrue(cardioApp.navigationBars["训练总结"].waitForExistence(timeout: 6))
        snap("TR-22_有氧训练总结", cardioApp)

        let ropeApp = launch(["--ui-testing-rope-ui"])
        let ropeMenu = ropeApp.buttons["训练-打开跳绳菜单"]
        XCTAssertTrue(ropeMenu.waitForExistence(timeout: 12)); ropeMenu.tap()
        let recRope = ropeApp.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "日期菜单-记录跳绳-")).firstMatch
        XCTAssertTrue(recRope.waitForExistence(timeout: 8)); recRope.tap()
        XCTAssertTrue(ropeApp.navigationBars["记录跳绳"].waitForExistence(timeout: 6))
        snap("TR-24_记录跳绳", ropeApp)
        let count = ropeApp.textFields["跳绳菜单-实际次数"]
        count.tap(); count.typeText("1600")
        ropeApp.buttons["跳绳菜单-收起键盘"].tap()
        ropeApp.buttons["跳绳菜单-保存实际"].tap()
        let ropeDetail = ropeApp.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "日期菜单-跳绳记录-")).firstMatch
        XCTAssertTrue(ropeDetail.waitForExistence(timeout: 8)); ropeDetail.tap()
        XCTAssertTrue(ropeApp.navigationBars["跳绳记录"].waitForExistence(timeout: 6))
        snap("TR-25_跳绳记录", ropeApp)

        let yesterdayFormatter = DateFormatter()
        yesterdayFormatter.calendar = Calendar(identifier: .gregorian)
        yesterdayFormatter.locale = Locale(identifier: "en_US_POSIX")
        yesterdayFormatter.dateFormat = "yyyy-MM-dd"
        let yesterdayKey = yesterdayFormatter.string(from: Calendar.current.date(byAdding: .day, value: -1, to: Date())!)

        let rescheduleApp = launch(["--ui-testing-coach-loop", "--ui-testing-past-reschedule"])
        let yesterdayBtn = rescheduleApp.buttons["训练日期-" + yesterdayKey]
        XCTAssertTrue(yesterdayBtn.waitForExistence(timeout: 8)); yesterdayBtn.tap()
        let pastBtn = rescheduleApp.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-调整过去计划日期")).firstMatch
        XCTAssertTrue(pastBtn.waitForExistence(timeout: 12)); scrollTo(pastBtn, in: rescheduleApp); pastBtn.tap()
        XCTAssertTrue(rescheduleApp.navigationBars["调整训练日期"].waitForExistence(timeout: 6))
        snap("TR-06a_调整训练日期", rescheduleApp)
        let previewMove = rescheduleApp.buttons["计划管理-预览改期"]
        XCTAssertTrue(previewMove.isEnabled); previewMove.tap()
        XCTAssertTrue(rescheduleApp.navigationBars["确认改期"].waitForExistence(timeout: 6))
        snap("TR-06b_确认改期", rescheduleApp)

        let quickRopeApp = launch(["--ui-testing-coach-loop", "--ui-testing-past-reschedule", "--ui-testing-past-reschedule-rope"])
        quickRopeApp.buttons["训练-日程"].tap()
        XCTAssertTrue(quickRopeApp.navigationBars["训练日程"].waitForExistence(timeout: 8))
        if Calendar.current.component(.day, from: Date()) == 1,
           let prevDate = Calendar.current.date(byAdding: .month, value: -1, to: Date()) {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM"
            let prevKey = formatter.string(from: prevDate)
            quickRopeApp.buttons["日程-选择月份"].tap()
            if Calendar.current.component(.year, from: prevDate) < Calendar.current.component(.year, from: Date()) {
                quickRopeApp.buttons["上一年"].tap()
            }
            let targetMonth = quickRopeApp.buttons["日程-月份-" + prevKey]
            if targetMonth.waitForExistence(timeout: 4) { targetMonth.tap() }
        }
        let backfillRope = quickRopeApp.buttons["补录完成情况-跳绳"]
        XCTAssertTrue(backfillRope.waitForExistence(timeout: 8)); scrollTo(backfillRope, in: quickRopeApp); backfillRope.tap()
        XCTAssertTrue(quickRopeApp.navigationBars["跳绳"].waitForExistence(timeout: 6))
        snap("TR-29_跳绳快记补录", quickRopeApp)
    }

    func testCapture05_AppleWatchCycling() {
        let app = launch(["--ui-testing-watch-cycling", "--ui-testing-watch-cycling-manual"])
        app.buttons["主导航-我的"].tap()
        app.buttons["打开设置"].tap()
        let toggle = app.switches["设置-同步 Apple Watch 骑行"]
        scrollTo(toggle, in: app); toggle.tap()
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 6), .completed)
        app.buttons["主导航-训练"].tap()
        let rideBtn = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-查看 Apple Watch 骑行-")).firstMatch
        XCTAssertTrue(rideBtn.waitForExistence(timeout: 8)); scrollTo(rideBtn, in: app); rideBtn.tap()
        XCTAssertTrue(app.navigationBars["骑行记录"].waitForExistence(timeout: 6))
        snap("TR-26_骑行记录", app)
    }
}
