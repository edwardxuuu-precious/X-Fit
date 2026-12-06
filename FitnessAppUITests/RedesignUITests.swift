import XCTest

final class RedesignUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(
        large: Bool = false,
        lowerBodyWeek: Bool = false
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview"]
        if lowerBodyWeek { app.launchArguments.append("--ui-testing-lower-body-week") }
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.xfitTabButtons["训练"].waitForExistence(timeout: 15))
        return app
    }

    private func openSettingsData(_ app: XCUIApplication) {
        app.buttons["主导航-我的"].tap()
        for _ in 0..<6 {
            if app.navigationBars["设置"].exists { break }
            let settings = app.buttons["打开设置"]
            if settings.exists { reveal(settings, app); settings.tap(); break }
            let back = app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
        }
        let data = app.buttons["设置-数据"]
        XCTAssertTrue(data.waitForExistence(timeout: 5)); data.tap()
    }
    private func capture(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
    private func reveal(_ item: XCUIElement, _ app: XCUIApplication) {
        func bounds() -> (top: CGFloat, bottom: CGFloat) {
            let window = app.windows.firstMatch.frame
            let bars = app.navigationBars.allElementsBoundByIndex.filter {
                $0.frame.height > 0 && $0.frame.intersects(window)
                    && ($0.isHittable || $0.buttons.allElementsBoundByIndex.contains(where: \.isHittable))
            }
            let top = max(window.minY, bars.map { $0.frame.maxY }.max() ?? window.minY) + 8
            var bottom = window.maxY - 8
            let tabBar = app.xfitTabBar
            if tabBar.exists && app.xfitTabButtons.allElementsBoundByIndex.contains(where: \.isHittable) {
                bottom = min(bottom, tabBar.frame.minY - 8)
            }
            for identifier in ["饮食-拍照记餐"] {
                if identifier == "饮食-拍照记餐" && !app.navigationBars["餐单与备餐"].exists { continue }
                if item.exists && item.identifier == identifier { continue }
                let footer = app.buttons.matching(identifier: identifier).firstMatch
                if footer.exists && footer.isHittable { bottom = min(bottom, footer.frame.minY - 8) }
            }
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists && keyboard.frame.intersects(window) { bottom = min(bottom, keyboard.frame.minY - 8) }
            return (top, bottom)
        }
        for _ in 0..<8 {
            let visible = bounds()
            if item.exists && item.isHittable && item.frame.midY > visible.top && item.frame.midY < visible.bottom { return }
            let viewport = visible.bottom - visible.top
            guard viewport > 44 else { XCTFail("当前页面必须有可滚动的内容区"); return }
            let center = (visible.top + visible.bottom) / 2
            let delta = item.exists && !item.frame.isEmpty ? center - item.frame.midY : -viewport
            let distance = min(max(abs(delta), 32), viewport * 0.8)
            let startY = delta < 0 ? visible.bottom - 8 : visible.top + 8
            let window = app.windows.firstMatch
            let start = window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: window.frame.width / 2, dy: startY - window.frame.minY))
            let end = start.withOffset(CGVector(dx: 0, dy: delta < 0 ? -distance : distance))
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        let visible = bounds()
        capture("reveal-budget-exhausted", app)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "reveal-budget-exhausted-accessibility"
        tree.lifetime = .keepAlways
        add(tree)
        XCTAssertTrue(item.isHittable)
        XCTAssertGreaterThan(item.frame.midY, visible.top, "点击中心必须位于导航栏下方")
        XCTAssertLessThan(item.frame.midY, visible.bottom, "点击中心必须位于当前固定底部操作区上方")
    }
    private func launchRecordedDay(partial: Bool = false, large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview", "--ui-testing-recorded-day"]
        if partial { app.launchArguments.append("--ui-testing-recorded-day-partial") }
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["训练-查看记录-DAD00000-0000-4000-8000-000000000001"].waitForExistence(timeout: 15))
        return app
    }

    private func verifyMonthlySchedule(large: Bool) {
        let app = launchRecordedDay(partial: true, large: large)
        let dayButtons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
        guard let other = dayButtons.allElementsBoundByIndex.first(where: { !$0.isSelected && $0.isHittable }) else {
            return XCTFail("需要一个可选择的其他日期")
        }
        let chosen = String(other.identifier.dropFirst("训练日期-".count))
        other.tap()
        app.buttons["训练日程"].tap()
        let month = app.buttons["日程-选择月份"]
        XCTAssertTrue(month.waitForExistence(timeout: 8))
        let expectedMonth = String(chosen.prefix(7))
        XCTAssertEqual(month.value as? String, expectedMonth)
        XCTAssertFalse(app.staticTexts["页标题-训练日程"].exists, "正文不再重复导航标题")
        XCTAssertFalse(app.buttons["日程-分类-记录"].exists)
        let calendar = app.buttons["日程-折叠日历"]
        XCTAssertGreaterThanOrEqual(calendar.frame.height, 44)
        XCTAssertEqual(calendar.value as? String, "两周")
        XCTAssertTrue(app.buttons["日程-日历日期-" + chosen].waitForExistence(timeout: 5))
        month.tap()
        XCTAssertTrue(app.navigationBars["选择月份"].waitForExistence(timeout: 5))
        app.buttons["取消"].tap()
        XCTAssertEqual(month.value as? String, expectedMonth)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM"
        let currentMonthDate = formatter.date(from: expectedMonth) ?? Date()
        let prevMonthDate = Calendar.current.date(byAdding: .month, value: -1, to: currentMonthDate) ?? Date()
        let prevMonthKey = formatter.string(from: prevMonthDate)
        month.tap()
        if Calendar.current.component(.year, from: prevMonthDate) < Calendar.current.component(.year, from: currentMonthDate) {
            app.buttons["上一年"].tap()
        }
        app.buttons["日程-月份-" + prevMonthKey].tap()
        XCTAssertEqual(month.value as? String, prevMonthKey)
        capture("schedule-month-previous", app)
        month.tap()
        if Calendar.current.component(.year, from: prevMonthDate) < Calendar.current.component(.year, from: currentMonthDate) {
            app.buttons["下一年"].tap()
        }
        app.buttons["日程-月份-" + expectedMonth].tap()
        XCTAssertEqual(month.value as? String, expectedMonth)
        calendar.tap()
        XCTAssertEqual(calendar.value as? String, "整月")
        let selectedDate = app.buttons["日程-日历日期-" + chosen]
        XCTAssertTrue(selectedDate.waitForExistence(timeout: 5))
        capture(large ? "schedule-calendar-large" : "schedule-calendar-normal", app)
        selectedDate.tap()
        XCTAssertEqual(calendar.value as? String, "两周")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(other.isSelected, "切月、日期定位与返回不能修改首页选日")
        app.buttons["训练日程"].tap()
        app.buttons["日程-回到今天"].tap()
        let oldPlan = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "UI旧安排")).firstMatch
        reveal(oldPlan, app)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "日程-安排操作-")).firstMatch.exists,
            "卡片按确认稿只保留类型、名称和状态，安排操作从长按进入")
        oldPlan.press(forDuration: 1)
        app.buttons["跳过训练"].tap()
        app.alerts.buttons["确认跳过"].tap()
        XCTAssertTrue(oldPlan.label.contains("已跳过"))
        oldPlan.press(forDuration: 1); app.buttons["恢复训练"].tap()
        XCTAssertFalse(oldPlan.label.contains("已跳过"))
        app.buttons["新增训练安排"].tap()
        XCTAssertTrue(app.buttons["从现有模板安排"].waitForExistence(timeout: 5))
        app.buttons["从现有模板安排"].tap()
        XCTAssertTrue(app.navigationBars["临时加练"].waitForExistence(timeout: 5))
        app.buttons["取消"].tap()
        capture(large ? "schedule-month-small-accessibility" : "schedule-month-normal", app)
        let actual = app.buttons["实际训练-DAD00000-0000-4000-8000-000000000001"]
        reveal(actual, app)
        XCTAssertEqual(app.buttons.matching(identifier: actual.identifier).count, 1, "关联实际仅展示一次")
        XCTAssertTrue(actual.label.contains("17/20"))
        XCTAssertFalse(app.staticTexts["已记录 17/20 组"].exists, "列表使用图形，无障碍标签保留精确数字")
        XCTAssertTrue(oldPlan.exists, "待完成安排与实际同屏保留")
        capture(large ? "schedule-graphics-small-accessibility" : "schedule-graphics-normal", app)
        actual.tap()
        XCTAssertTrue(app.navigationBars["UI实际下肢"].waitForExistence(timeout: 8))
    }

    func testMonthlySchedulePreservesDateActionsAndLinkedActualDetail() {
        verifyMonthlySchedule(large: false)
    }

    func testMonthlyScheduleRemainsUsableAtLargestAccessibilitySize() {
        verifyMonthlySchedule(large: true)
    }

    func testEmptyMonthCalendarDateRetainsDateMenuAndMonth() {
        let app = launchRecordedDay()
        app.buttons["训练日程"].tap()
        let future = Calendar.current.date(byAdding: .year, value: 3, to: Date())!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM"
        let targetMonth = formatter.string(from: future)
        app.buttons["日程-选择月份"].tap()
        for _ in 0..<3 { app.buttons["下一年"].tap() }
        app.buttons["日程-月份-" + targetMonth].tap()
        XCTAssertTrue(app.staticTexts["日程-空月份"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["日程-选择月份"].value as? String, targetMonth)
        app.buttons["日程-折叠日历"].tap()
        XCTAssertEqual(app.buttons["日程-折叠日历"].value as? String, "整月")
        app.buttons["日程-日历日期-" + targetMonth + "-01"].tap()
        XCTAssertEqual(app.buttons["日程-折叠日历"].value as? String, "两周")
        let emptyDate = app.buttons["日程-空日期"]
        XCTAssertTrue(emptyDate.waitForExistence(timeout: 5))
        XCTAssertTrue(emptyDate.isHittable)
        capture("schedule-empty-month-selected-date", app)
        emptyDate.tap()
        XCTAssertTrue(app.navigationBars["训练菜单"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertEqual(app.buttons["日程-选择月份"].value as? String, targetMonth)
    }

    func testIndependentActualAndOldPlanRemainDistinctAndHistoryOnlyDayIsReachable() {
        let app = launchRecordedDay()
        XCTAssertTrue(app.otherElements["训练-场次-session:DAD00000-0000-4000-8000-000000000001"].staticTexts["已完成"].exists)
        XCTAssertTrue(app.buttons["训练-其他待完成安排"].label.contains("安排待完成"))
        let actual = app.buttons["训练-查看记录-DAD00000-0000-4000-8000-000000000001"]
        XCTAssertTrue(actual.exists, app.debugDescription)
        reveal(actual, app)
        XCTAssertTrue(actual.isHittable)
        XCTAssertTrue(app.buttons["训练-其他待完成安排"].exists)
        capture("day-status-actual-with-pending-plan", app)
        actual.tap()
        XCTAssertTrue(app.navigationBars["UI实际下肢"].waitForExistence(timeout: 8))
        app.navigationBars.buttons.firstMatch.tap()
        let calendar = app.buttons["训练日程"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 5)); calendar.tap()
        let olderDate = Calendar.current.date(byAdding: .day, value: -60, to: Date())!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM"
        app.buttons["日程-选择月份"].tap()
        if Calendar.current.component(.year, from: olderDate) < Calendar.current.component(.year, from: Date()) {
            app.buttons["上一年"].tap()
        }
        app.buttons["日程-月份-" + formatter.string(from: olderDate)].tap()
        let older = app.buttons["实际训练-DAD00000-0000-4000-8000-000000000002"]
        for _ in 0..<12 {
            if older.exists && older.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(older.isHittable, "没有日程的实际训练日也必须出现在日程列表")
        older.tap()
        XCTAssertTrue(app.navigationBars["UI无安排实际"].waitForExistence(timeout: 8))
    }

    func testPartialActualSeventeenOfTwentyAndCurrentMainPages() {
        let app = launchRecordedDay(partial: true)
        let dates = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
        XCTAssertTrue(dates.allElementsBoundByIndex.contains {
            $0.isSelected && $0.label.contains("训练已结束，已记录 17/20 组")
        })
        XCTAssertEqual(app.otherElements["训练-场次-session:DAD00000-0000-4000-8000-000000000001"].staticTexts["17 / 20"].label, "17 / 20")
        XCTAssertTrue(app.buttons["训练-其他待完成安排"].label.contains("安排待完成"))
        capture("day-status-seventeen-of-twenty", app)
        app.buttons["训练日程"].tap()
        let actualRow = app.buttons["实际训练-DAD00000-0000-4000-8000-000000000001"]
        XCTAssertTrue(actualRow.waitForExistence(timeout: 5))
        XCTAssertTrue(actualRow.label.contains("17/20"))
        XCTAssertFalse(app.staticTexts["已记录 17/20 组"].exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "UI旧安排")).firstMatch.exists)
        capture("day-status-schedule-partial", app)
        app.xfitTabButtons["饮食"].tap(); capture("entry-nutrition-current", app)
        app.xfitTabButtons["进展"].tap(); capture("entry-progress-current", app)
        app.xfitTabButtons["我的"].tap(); capture("entry-profile-current", app)
        XCTAssertEqual(app.xfitTabButtons.count, 4)
    }

    func testActualDayRemainsReadableAtAccessibilityTextSize() {
        let app = launchRecordedDay(partial: true, large: true)
        XCTAssertEqual(app.otherElements["训练-场次-session:DAD00000-0000-4000-8000-000000000001"].staticTexts["17 / 20"].label, "17 / 20")
        let actual = app.buttons["训练-查看记录-DAD00000-0000-4000-8000-000000000001"]
        XCTAssertTrue(actual.waitForExistence(timeout: 5))
        reveal(actual, app)
        capture("day-status-accessibility-size", app)
        actual.tap()
        XCTAssertTrue(app.navigationBars["UI实际下肢"].waitForExistence(timeout: 8))
    }
    func testProfileBackupDirectEntryAndSettingsTabs() {
        let app = launch()
        app.xfitTabButtons["我的"].tap()
        capture("20-profile", app)
        openSettingsData(app)
        let generate = app.buttons["设置-生成备份"]
        XCTAssertTrue(generate.waitForExistence(timeout: 5))
        XCTAssertTrue(generate.isHittable, "设置的数据模式必须可直接生成备份")
        capture("21-backup", app)
        generate.tap()
        XCTAssertTrue(app.buttons["分享最新备份"].waitForExistence(timeout: 5))
        app.buttons["设置-通用"].tap()
        XCTAssertTrue(app.switches.matching(NSPredicate(format: "label CONTAINS %@", "训练日提醒")).firstMatch.waitForExistence(timeout: 5))
        capture("22-preferences", app)
        app.buttons["设置-数据"].tap()
        XCTAssertTrue(generate.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["设置-导入备份"].exists)
    }
    func testCoreTrainingAndResume() {
        let app = launch()
        XCTAssertEqual(app.xfitTabButtons.count, 4)
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.isHittable)
        capture("01-training-home", app)
        start.tap()
        let complete = app.buttons["完成第 1 组"].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 8))
        XCTAssertEqual(complete.value as? String, "未完成")
        capture("02-training-record", app)
        reveal(complete, app); complete.tap()
        XCTAssertTrue(app.buttons["第 1 组已完成"].firstMatch.waitForExistence(timeout: 5))
        let completed = app.buttons["第 1 组已完成"].firstMatch
        XCTAssertEqual(completed.value as? String, "已完成")
        capture("02a-training-completed-set", app)
        completed.tap()
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        XCTAssertEqual(complete.value as? String, "未完成")
        complete.tap()
        app.xfitTabButtons["饮食"].tap()
        app.xfitTabButtons["训练"].tap()
        XCTAssertTrue(app.buttons["第 1 组已完成"].firstMatch.exists)
    }
    func testCoreMuscleSelection() {
        let app = launch()
        app.buttons["开始训练"].tap()
        let add = app.xfitWorkoutAction("临时加动作")
        XCTAssertTrue(add.waitForExistence(timeout: 8)); add.tap()
        let exerciseSearch = app.searchFields.firstMatch
        XCTAssertTrue(exerciseSearch.waitForExistence(timeout: 5))
        exerciseSearch.tap(); exerciseSearch.typeText("高位下拉\n")
        XCTAssertTrue(app.staticTexts["高位下拉"].firstMatch.waitForExistence(timeout: 5))
        let map = app.buttons["打开肌群图筛选"]
        XCTAssertTrue(map.waitForExistence(timeout: 5)); map.tap()
        XCTAssertTrue(app.textFields["肌群中文搜索"].waitForExistence(timeout: 5))
        let chestRegion = app.buttons["training-region-front-chest"]
        XCTAssertTrue(chestRegion.isHittable); chestRegion.tap()
        XCTAssertEqual(app.buttons["胸部"].value as? String, "已选择")
        let shoulder = app.buttons["training-region-front-right-shoulder"]
        XCTAssertTrue(shoulder.isHittable)
        shoulder.tap()
        XCTAssertEqual(app.buttons["肩部"].value as? String, "已选择")
        XCTAssertEqual(app.buttons["胸部"].value as? String, "已选择", "相邻肩部点击不得取消胸部")
        shoulder.tap()
        XCTAssertEqual(app.buttons["肩部"].value as? String, "未选择")
        capture("03-muscle-selection", app)
        for name in ["肩部", "腿部", "小腿"] { app.buttons[name].tap() }
        capture("03c-muscle-reference-selection", app)
        for name in ["肩部", "腿部", "小腿"] { app.buttons[name].tap() }
        app.buttons["背面"].tap()
        let backRegion = app.buttons["training-region-back-left-lat"]
        XCTAssertTrue(backRegion.isHittable); backRegion.tap()
        XCTAssertEqual(app.buttons["背部"].value as? String, "已选择")
        capture("03b-muscle-back", app)
        backRegion.tap()
        XCTAssertEqual(app.buttons["背部"].value as? String, "未选择")
        app.buttons["完成"].tap()
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        XCTAssertTrue(map.label.contains("胸部"))
        XCTAssertFalse(app.staticTexts["高位下拉"].firstMatch.exists)
        map.tap()
        XCTAssertTrue(app.textFields["肌群中文搜索"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["胸部"].value as? String, "已选择")
        app.buttons["清除"].tap()
        app.buttons["完成"].tap()
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        XCTAssertEqual(map.label, "按肌群选择")
        XCTAssertTrue(app.staticTexts["高位下拉"].firstMatch.waitForExistence(timeout: 5))
    }






    func testConfirmedTrainingPreferenceIsVisibleFromProfile() {
        let app = launch()
        app.xfitTabButtons["我的"].tap()
        let preference = app.buttons["偏好与编排"]
        reveal(preference, app)
        XCTAssertTrue(preference.exists); preference.tap()
        XCTAssertTrue(app.navigationBars["训练偏好"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["四日部位分化"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["训练偏好-摘要"].exists)
        let complete = app.buttons["训练偏好-完整规则"]
        reveal(complete, app); complete.tap()
        let focusLimit = app.staticTexts["每次只聚焦 1 个主肌群与 1 个辅助肌群，不采用全身混合训练"]
        reveal(focusLimit, app)
        XCTAssertTrue(focusLimit.exists)
        capture("training-preferences-profile", app)
    }






    func testFullBodyEntryCanSaveWaistOnlyCancelAndEditSameRecord() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent", "--ui-testing-reset-store"]
        app.launch()

        func openBodyData() {
            XCTAssertTrue(app.xfitTabButtons["我的"].waitForExistence(timeout: 10))
            app.xfitTabButtons["我的"].tap()
            let entry = app.buttons["身体记录"]
            reveal(entry, app)
            entry.tap()
            XCTAssertTrue(app.navigationBars["身体数据"].waitForExistence(timeout: 5))
        }
        func openFullEditor() {
            let entry = app.buttons["记录完整身体数据"]
            reveal(entry, app)
            entry.tap()
            XCTAssertTrue(app.navigationBars["记录身体数据"].waitForExistence(timeout: 5))
        }
        func assertOptionalFieldIsEmpty(_ field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertTrue(field.exists, file: file, line: line)
            XCTAssertEqual(field.placeholderValue, "可选", file: file, line: line)
            if let value = field.value {
                guard let text = value as? String else {
                    XCTFail("可选输入返回了非文本值：\(value)", file: file, line: line)
                    return
                }
                XCTAssertTrue(text.isEmpty || text == "可选", "字段应为空，实际：\(text)", file: file, line: line)
            }
        }
        func replace(_ field: XCUIElement, with value: String) {
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            let old = field.value as? String ?? ""
            if !old.isEmpty && old != "可选" {
                // The optional numeric field is trailing-aligned. Place the caret
                // after its value before deleting, rather than in its empty left padding.
                field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
            }
            assertOptionalFieldIsEmpty(field)
            field.typeText(value)
        }
        func finishNumericInput() {
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
            let done = app.buttons["完成"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 3))
            XCTAssertTrue(done.isHittable)
            done.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3), "先通过表单的完成按钮收起数字键盘，再滚动到备注")
        }

        openBodyData()
        openFullEditor()
        replace(app.textFields["完整身体数据-腰围"], with: "96")
        finishNumericInput()
        let notes = app.descendants(matching: .any).matching(identifier: "完整身体数据-备注").firstMatch
        reveal(notes, app); notes.tap(); notes.typeText("UI取消完整身体记录")
        app.navigationBars["记录身体数据"].buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["身体数据"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "UI取消完整身体记录")).firstMatch.exists)

        openFullEditor()
        assertOptionalFieldIsEmpty(app.textFields["完整身体数据-腰围"])
        replace(app.textFields["完整身体数据-腰围"], with: "96")
        finishNumericInput()
        reveal(notes, app); notes.tap(); notes.typeText("UI仅腰围持久记录")
        app.navigationBars["记录身体数据"].buttons["保存"].tap()
        XCTAssertTrue(app.navigationBars["身体数据"].waitForExistence(timeout: 5))
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "身体历史-记录-", "腰 96 cm")).firstMatch
        reveal(row, app)
        let rowEvidence = XCTAttachment(string: row.debugDescription)
        rowEvidence.name = "仅腰围记录的可访问性结构"
        rowEvidence.lifetime = .keepAlways
        add(rowEvidence)
        let recordID = row.identifier
        XCTAssertTrue(recordID.hasPrefix("身体历史-记录-"))
        row.tap()
        XCTAssertTrue(app.navigationBars["身体记录详情"].waitForExistence(timeout: 5))
        let edit = app.buttons["身体详情-编辑"]
        reveal(edit, app); edit.tap()
        XCTAssertTrue(app.navigationBars["编辑身体数据"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["完整身体数据-腰围"].value as? String, "96", "保存后重新打开，应读取实际存储的腰围")
        assertOptionalFieldIsEmpty(app.textFields["完整身体数据-体重"])
        replace(app.textFields["完整身体数据-腰围"], with: "95")
        finishNumericInput()
        app.navigationBars["编辑身体数据"].buttons["保存"].tap()
        XCTAssertTrue(app.navigationBars["身体记录详情"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let edited = app.buttons[recordID]
        reveal(edited, app)
        XCTAssertEqual(app.buttons.matching(identifier: recordID).count, 1)
        edited.tap()
        XCTAssertTrue(app.navigationBars["身体记录详情"].waitForExistence(timeout: 5))
        reveal(edit, app); edit.tap()
        XCTAssertTrue(app.navigationBars["编辑身体数据"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["完整身体数据-腰围"].value as? String, "95", "编辑必须写回同一 UUID 的记录")
        assertOptionalFieldIsEmpty(app.textFields["完整身体数据-体重"])
        app.navigationBars["编辑身体数据"].buttons["取消"].tap()

        app.terminate()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent"]
        app.launch()
        openBodyData()
        let restored = app.buttons[recordID]
        reveal(restored, app)
        XCTAssertEqual(app.buttons.matching(identifier: recordID).count, 1)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "UI取消完整身体记录")).firstMatch.exists)
        restored.tap()
        XCTAssertTrue(app.navigationBars["身体记录详情"].waitForExistence(timeout: 5))
        reveal(edit, app); edit.tap()
        XCTAssertTrue(app.navigationBars["编辑身体数据"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["完整身体数据-腰围"].value as? String, "95", "重启后应保留同一记录的更新值")
        assertOptionalFieldIsEmpty(app.textFields["完整身体数据-体重"])
        app.navigationBars["编辑身体数据"].buttons["取消"].tap()
    }

}
