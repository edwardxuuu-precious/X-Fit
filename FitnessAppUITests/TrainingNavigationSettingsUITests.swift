import XCTest

final class TrainingNavigationSettingsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testFiveDestinationsIncludeDedicatedToolsAndOneSettingsEntry() {
        let app = launch()
        let titles = ["训练", "饮食", "进展", "工具", "我的"]
        XCTAssertEqual(app.xfitTabButtons.count, titles.count)
        for title in titles {
            let tab = app.buttons["主导航-" + title]
            XCTAssertTrue(tab.exists)
            XCTAssertGreaterThanOrEqual(tab.frame.height, 44)
            tab.tap()
            XCTAssertTrue(tab.isSelected)
        }
        XCTAssertTrue(app.buttons["打开设置"].exists)
        XCTAssertTrue(app.buttons["偏好与编排"].exists)
        XCTAssertFalse(app.buttons["我的-备份与恢复"].exists)
        XCTAssertFalse(app.buttons["更多记录工具"].exists)
        XCTAssertFalse(app.buttons["导入历史训练"].exists)
        capture("five-tabs-profile-single-settings", app)

        app.buttons["主导航-工具"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["工具中心"].waitForExistence(timeout: 5))
        let quickWater = app.buttons["记录喝水"]
        reveal(quickWater, app)
        XCTAssertTrue(quickWater.isHittable)
        XCTAssertTrue(app.buttons["记录跳绳"].exists)
        XCTAssertTrue(app.buttons["记录久坐"].exists)
        XCTAssertTrue(app.buttons["工具记录体重"].exists)
        capture("tools-dedicated-destination", app)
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

    func testJianqiangBrandKeepsFivePagesNutritionDateAndAboutReachable() {
        jianqiangBrandWorkflow(large: false)
    }

    func testJianqiangBrandKeepsFivePagesNutritionDateAndAboutReachableAtLargestType() {
        jianqiangBrandWorkflow(large: true)
    }

    func testJianqiangHomeScreenShowsInstalledBrand() {
        let app = launch()
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.activate()
        let icon = springboard.icons["渐强"].firstMatch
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
        attachment.name = "jianqiang-installed-home-icon"
        attachment.lifetime = .keepAlways
        add(attachment)
        let hierarchy = XCTAttachment(string: springboard.debugDescription)
        hierarchy.name = "jianqiang-home-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        XCTAssertTrue(visibleIcon(), "系统主屏必须显示完整可点的已安装渐强图标")
        app.activate()
        XCTAssertTrue(app.buttons["主导航-训练"].waitForExistence(timeout: 5))
    }

    private func jianqiangBrandWorkflow(large: Bool) {
        let app = launch(large: large)
        let size = large ? "largest-type" : "normal-type"
        XCTAssertEqual(app.xfitTabButtons.count, 5)
        XCTAssertTrue(app.buttons["训练-日期菜单"].waitForExistence(timeout: 5))
        let schedule = app.buttons["训练-日程"]
        XCTAssertTrue(schedule.isHittable)
        XCTAssertGreaterThanOrEqual(schedule.frame.height, 44)
        assertNoTopBrand(app)
        capture("jianqiang-training-" + size, app)

        app.buttons["主导航-饮食"].tap()
        let range = app.staticTexts["饮食-浏览范围"]
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        let originalRange = range.label
        XCTAssertFalse(originalRange.isEmpty, "浏览范围必须向 VoiceOver 报告当前日期范围")
        let recordMeal = app.buttons["饮食-拍照记餐"]
        XCTAssertTrue(recordMeal.exists)
        XCTAssertTrue(recordMeal.isEnabled)
        assertNoTopBrand(app)
        capture("jianqiang-nutrition-" + size, app)

        let today = Date()
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today)!
        selectNutritionDate(tomorrow, displayedDate: today, app)
        XCTAssertNotEqual(range.label, originalRange)
        let future = app.staticTexts["未来日期"]
        reveal(future, app, requiresTap: false)
        XCTAssertTrue(future.exists)
        XCTAssertFalse(recordMeal.isEnabled, "未来日期仍不能记录餐食")
        capture("jianqiang-nutrition-future-" + size, app)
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
        XCTAssertTrue(app.buttons["目标与周期"].waitForExistence(timeout: 5))
        app.buttons["目标与周期"].tap()
        XCTAssertTrue(app.navigationBars["目标与周期"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(body.frame.height, 44)
        body.tap()
        XCTAssertTrue(body.isSelected)
        XCTAssertTrue(app.buttons["记录与查看身体数据"].exists)
        assertNoTopBrand(app)
        capture("jianqiang-progress-" + size, app)

        app.buttons["主导航-工具"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["工具中心"].waitForExistence(timeout: 5))
        let water = app.buttons["记录喝水"]
        reveal(water, app)
        XCTAssertTrue(water.isHittable)
        XCTAssertGreaterThanOrEqual(water.frame.height, 44)
        assertNoTopBrand(app)
        capture("jianqiang-tools-" + size, app)

        app.buttons["主导航-我的"].tap()
        XCTAssertTrue(app.staticTexts["训练档案"].waitForExistence(timeout: 5))
        let settings = app.buttons["打开设置"]
        reveal(settings, app)
        XCTAssertGreaterThanOrEqual(settings.frame.height, 44)
        assertNoTopBrand(app)
        capture("jianqiang-profile-" + size, app)
        settings.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        let about = app.buttons["设置-关于"].firstMatch
        reveal(about, app)
        XCTAssertTrue(about.label.contains("关于渐强"))
        XCTAssertGreaterThanOrEqual(about.frame.height, 44)
        about.tap()
        let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "渐强 ")).firstMatch
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        reveal(version, app, requiresTap: false)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "X-Fit")).firstMatch.exists)
        capture("jianqiang-about-" + size, app)
        app.navigationBars["设置"].buttons.firstMatch.tap()
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        app.buttons["主导航-训练"].tap()
        XCTAssertTrue(app.buttons["训练-日期菜单"].waitForExistence(timeout: 5))
    }

    private func assertNoTopBrand(_ app: XCUIApplication) {
        XCTAssertFalse(app.staticTexts["XFIT"].exists)
        for page in ["训练", "饮食", "进展", "工具", "我的"] {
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
        reveal(terminology, app)
        XCTAssertTrue(terminology.isHittable)
        let backup = app.buttons["设置-生成备份"]
        XCTAssertTrue(backup.waitForExistence(timeout: 5))
        reveal(backup, app)
        XCTAssertGreaterThanOrEqual(backup.frame.height, 44)
        let historyImport = app.buttons["设置-导入历史训练"]
        reveal(historyImport, app); historyImport.tap()
        XCTAssertTrue(app.navigationBars["导入历史训练"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        let export = app.buttons["设置-导出减脂周期"]
        reveal(export, app)
        XCTAssertTrue(export.isHittable)
        XCTAssertGreaterThanOrEqual(export.frame.height, 44)
        export.tap()
        XCTAssertTrue(app.navigationBars["周期导出"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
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

    func testRecordingToolsStartsCollapsedAndPreservesWaterCancellationAndUndo() {
        let app = launch(dailyRecording: true)
        app.buttons["主导航-工具"].tap()
        XCTAssertFalse(app.textFields["Agent输入"].exists, "记录页初次显示应收起助手")
        for identifier in ["记录喝水", "记录跳绳", "记录久坐", "工具记录体重"] {
            XCTAssertTrue(app.buttons[identifier].isHittable, "四个记录入口应直接可见，无需横滑")
        }
        capture("daily-tools-record-first", app)
        app.buttons["记录喝水"].tap()
        XCTAssertTrue(app.buttons["Agent确认执行"].waitForExistence(timeout: 4))
        app.buttons["取消"].tap()
        XCTAssertFalse(app.staticTexts["已记录 250 ml 饮水"].exists)
        app.buttons["记录喝水"].tap()
        XCTAssertTrue(app.buttons["Agent确认执行"].waitForExistence(timeout: 4))
        app.buttons["Agent确认执行"].tap()
        let result = app.staticTexts["已记录 250 ml 饮水"]
        reveal(result, app)
        XCTAssertTrue(result.waitForExistence(timeout: 4))
        let undo = app.buttons["撤销"].firstMatch
        reveal(undo, app); undo.tap()
        XCTAssertFalse(app.descendants(matching: .any)["工具今日摘要"].staticTexts["250"].exists)
        let assistant = app.buttons["打开Agent输入"]
        reveal(assistant, app); assistant.tap()
        XCTAssertTrue(app.textFields["Agent输入"].waitForExistence(timeout: 3))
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
        app.buttons["主导航-工具"].tap()
        for identifier in ["记录喝水", "记录跳绳", "记录久坐", "工具记录体重"] {
            let button = app.buttons[identifier]
            reveal(button, app)
            XCTAssertTrue(button.isHittable)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        capture("daily-tools-largest-type", app)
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
