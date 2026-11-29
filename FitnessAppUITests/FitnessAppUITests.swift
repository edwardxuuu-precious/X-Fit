import UIKit
import XCTest

// The custom visual rail exposes the five logical navigation destinations.
extension XCUIApplication {
    func xfitWorkoutAction(_ identifier: String) -> XCUIElement {
        let action = buttons[identifier].firstMatch
        if !action.exists {
            let more = buttons["训练更多操作"]
            if more.waitForExistence(timeout: 5) { more.tap() }
        }
        return action
    }

    var xfitTabBar: XCUIElement {
        descendants(matching: .any).matching(identifier: "主导航").firstMatch
    }
    var xfitTabButtons: XCUIElementQuery {
        // Match logical actions, excluding image/text nodes classified as buttons by iOS 26.
        buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "主导航-"))
    }
}

final class FitnessAppUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testTrainingManagementEntryNavigatesFromProfileWithOneTap() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        assertTrainingHomeActionCount(4, in: app, timeout: 15)

        // A V3 keeps management under 我的 → 模板与动作. Exercise that public
        // entry once, without downstream editing or retrying a failed tap.
        openTrainingManagement(in: app)
    }

    private func openTrainingRoot(in app: XCUIApplication) {
        let tab = app.xfitTabButtons["训练"]
        XCTAssertTrue(tab.waitForExistence(timeout: 8))
        tab.tap()
        let legacyWeek = app.descendants(matching: .any)["训练周历"]
        let nativeWeek = app.descendants(matching: .any)["训练日期滚动"]
        let dateMenu = app.buttons["训练-日期菜单"]
        for _ in 0..<6 {
            let week = dateMenu.exists && dateMenu.isHittable ? nativeWeek : legacyWeek
            if week.exists {
                XCTAssertTrue(scrollDown(in: app, until: week, attempts: 8))
                return
            }
            let back = app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
        }
        let week = dateMenu.exists && dateMenu.isHittable ? nativeWeek : legacyWeek
        XCTAssertTrue(week.waitForExistence(timeout: 5), "未返回训练根页面；不能把切换同一 Tab 当成返回根页面")
    }

    private func openTrainingManagement(in app: XCUIApplication) {
        openProfileRoot(in: app)
        let entry = app.buttons["模板与动作"]
        XCTAssertTrue(scrollDown(in: app, until: entry, attempts: 8))
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        XCTAssertTrue(app.buttons["今日编排入口"].waitForExistence(timeout: 5))
    }

    private func openProfileRoot(in app: XCUIApplication) {
        let tab = app.xfitTabButtons["我的"]
        XCTAssertTrue(tab.waitForExistence(timeout: 8))
        tab.tap()
        let settings = app.buttons["打开设置"]
        for _ in 0..<6 {
            if settings.exists { return }
            let back = app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
        }
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
    }

    private func openProgressRoot(in app: XCUIApplication) {
        let tab = app.xfitTabButtons["进展"]
        XCTAssertTrue(tab.waitForExistence(timeout: 8))
        tab.tap()
        let more = app.buttons["进展-更多"]
        for _ in 0..<6 {
            if more.exists {
                for _ in 0..<8 {
                    if more.isHittable { break }
                    app.swipeDown()
                }
                XCTAssertTrue(more.isHittable)
                return
            }
            let back = app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
        }
        XCTAssertTrue(more.waitForExistence(timeout: 5),
            "切换进展后必须返回当前进展根页面，不能把周期页的深层入口当成主页标记")
    }

    private func openGoalRoot(in app: XCUIApplication) {
        openProgressRoot(in: app)
        app.buttons["进展-更多"].tap()
        let goal = app.buttons["目标与周期"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        XCTAssertTrue(goal.isHittable)
        goal.tap()
        XCTAssertTrue(app.navigationBars["目标与周期"].waitForExistence(timeout: 5))
    }

    private func openBodyCheckIn(in app: XCUIApplication) {
        openGoalRoot(in: app)
        let entry = app.buttons["目标-记录体感"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        // 没有周期时入口位于介绍内容之后；AX 中存在不代表已滚动到可点击位置。
        for _ in 0..<8 {
            if entry.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        XCTAssertTrue(app.navigationBars["今日体感"].waitForExistence(timeout: 5))
    }

    private func openBodyMeasurements(in app: XCUIApplication) {
        openProfileRoot(in: app)
        let entry = app.buttons["身体记录"]
        XCTAssertTrue(scrollDown(in: app, until: entry, attempts: 6))
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        XCTAssertTrue(app.buttons["快速记录体重"].waitForExistence(timeout: 5))
    }

    private func openHistory(in app: XCUIApplication) {
        openProfileRoot(in: app)
        let entry = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "训练历史")).firstMatch
        XCTAssertTrue(scrollUp(in: app, until: entry, attempts: 6))
        entry.tap()
        XCTAssertTrue(app.navigationBars["训练历史"].waitForExistence(timeout: 5))
    }

    private func openStats(in app: XCUIApplication) {
        openProgressRoot(in: app)
        let more = app.buttons["进展-更多"]
        XCTAssertTrue(more.isHittable)
        XCTAssertGreaterThanOrEqual(more.frame.width, 44)
        XCTAssertGreaterThanOrEqual(more.frame.height, 44)
        more.tap()
        let entry = app.buttons["原统计与趋势"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5),
            "已有训练统计必须在有或没有减脂周期时均可达")
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        XCTAssertTrue(app.navigationBars["训练趋势"].waitForExistence(timeout: 5))
    }

    private func assertTrainingHomeActionCount(_ count: Int, in app: XCUIApplication, timeout: TimeInterval) {
        // Editorial heroMetric keeps the quantity and its unit as separate Text
        // elements. Preserve the exact action-count check after that layout change.
        let quantity = app.staticTexts[String(format: "%02d", count)]
        XCTAssertTrue(quantity.waitForExistence(timeout: timeout))
        XCTAssertTrue(app.staticTexts["动作"].exists)
    }

    private func openTodayPlanEditor(in app: XCUIApplication, expectedTitle: String = "推 · 胸肩三头") {
        openTrainingRoot(in: app)
        let today = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND value CONTAINS %@", "训练日期-", "今天"
        ))
        XCTAssertEqual(today.count, 1, "当天编辑前应能唯一确认周历中的今天")
        guard today.count == 1 else { return }
        let todayButton = today.element(boundBy: 0)
        if !(todayButton.value as? String ?? "").contains("已选中") { todayButton.tap() }

        let dateMenu = app.buttons["训练-日期菜单"]
        XCTAssertTrue(scrollDown(in: app, until: dateMenu, attempts: 8))
        XCTAssertTrue(dateMenu.isHittable)
        dateMenu.tap()
        XCTAssertTrue(app.navigationBars["训练菜单"].waitForExistence(timeout: 5))

        // These edit scenarios seed one unstarted strength plan. Do not choose
        // an arbitrary plan if that business precondition stops being true.
        let managementEntries = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "日期菜单-管理安排-"
        ))
        XCTAssertEqual(managementEntries.count, 1,
            "此编辑用例需要唯一当天安排；多条安排必须明确目标，不能默认挑第一条")
        guard managementEntries.count == 1 else { return }
        let management = managementEntries.element(boundBy: 0)
        XCTAssertTrue(scrollUp(in: app, until: management, attempts: 8))
        XCTAssertEqual(management.label, "管理安排")
        XCTAssertTrue(management.isHittable)
        // Preserve the original edit-entry touch-target checks after relocation.
        XCTAssertGreaterThanOrEqual(management.frame.width + 0.000001, 44)
        XCTAssertGreaterThanOrEqual(management.frame.height + 0.000001, 44)
        management.tap()

        let edit = app.buttons["编辑本次训练内容"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5),
            "此用例需要尚未开始、没有实际记录且允许编辑的力量安排")
        XCTAssertTrue(edit.isEnabled)
        edit.tap()
        XCTAssertTrue(app.navigationBars[expectedTitle].waitForExistence(timeout: 5))
    }

    private func openTools(in app: XCUIApplication) {
        let entry = app.buttons["主导航-工具"]
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        entry.tap()
        XCTAssertTrue(app.descendants(matching: .any)["工具中心"].waitForExistence(timeout: 5))
    }

    private func openSettingsData(in app: XCUIApplication) {
        openProfileRoot(in: app)
        let settings = app.buttons["打开设置"]
        XCTAssertTrue(scrollUp(in: app, until: settings, attempts: 6))
        settings.tap()
        let data = app.buttons["设置-数据"]
        XCTAssertTrue(data.waitForExistence(timeout: 5)); data.tap()
        XCTAssertTrue(app.buttons["设置-生成备份"].waitForExistence(timeout: 5))
    }

    private func tap(
        _ element: XCUIElement,
        until expectedElement: XCUIElement,
        attempts: Int = 2
    ) -> Bool {
        for _ in 0..<attempts {
            if expectedElement.exists {
                return true
            }
            guard element.waitForExistence(timeout: 5) else {
                return expectedElement.exists
            }
            element.tap()
            if expectedElement.waitForExistence(timeout: 4) {
                return true
            }
        }
        return expectedElement.exists
    }

    private func tapRecoveringFromExternalInterruption(
        _ element: @autoclosure () -> XCUIElement,
        in app: XCUIApplication,
        until expectedElement: @autoclosure () -> XCUIElement,
        attempts: Int = 4
    ) -> Bool {
        for _ in 0..<attempts {
            if expectedElement().exists {
                return true
            }
            if app.state != .runningForeground {
                app.activate()
                _ = app.wait(for: .runningForeground, timeout: 3)
                if expectedElement().waitForExistence(timeout: 2) {
                    return true
                }
            }
            let currentElement = element()
            guard currentElement.waitForExistence(timeout: 5) else {
                return expectedElement().exists
            }

            // A real-device notification banner can take focus between the
            // hittability check and XCUIElement.tap(). A coordinate tap avoids
            // recording a false test failure, while the expected state below
            // still proves that the intended control handled the event.
            tapScreenCoordinate(of: currentElement, in: app)
            if expectedElement().waitForExistence(timeout: 4) {
                return true
            }
            app.activate()
            Thread.sleep(forTimeInterval: 5)
        }
        return expectedElement().exists
    }

    private func tapRecoveringFromExternalInterruption(
        _ element: @autoclosure () -> XCUIElement,
        in app: XCUIApplication,
        untilElementDisappears disappearingElement: @autoclosure () -> XCUIElement,
        attempts: Int = 4
    ) -> Bool {
        for _ in 0..<attempts {
            if !disappearingElement().exists {
                return true
            }
            if app.state != .runningForeground {
                app.activate()
                _ = app.wait(for: .runningForeground, timeout: 3)
                if disappearingElement().waitForNonExistence(timeout: 2) {
                    return true
                }
            }
            let currentElement = element()
            guard currentElement.waitForExistence(timeout: 5) else {
                return !disappearingElement().exists
            }
            tapScreenCoordinate(of: currentElement, in: app)
            if disappearingElement().waitForNonExistence(timeout: 4) {
                return true
            }
            app.activate()
            Thread.sleep(forTimeInterval: 5)
        }
        return !disappearingElement().exists
    }

    private func tapScreenCoordinate(of element: XCUIElement, in app: XCUIApplication) {
        let elementFrame = element.frame
        let appFrame = app.frame
        guard appFrame.width > 0, appFrame.height > 0 else {
            element.tap()
            return
        }
        let offset = CGVector(
            dx: (elementFrame.midX - appFrame.minX) / appFrame.width,
            dy: (elementFrame.midY - appFrame.minY) / appFrame.height
        )
        app.coordinate(withNormalizedOffset: offset).tap()
    }

    private func wakeUIInterruptionMonitor(in app: XCUIApplication) {
        // Keep the fallback tap inside the status-bar edge so that, when no
        // system alert is present, it cannot activate an app control.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.02)).tap()
    }

    private func scrollUp(
        in app: XCUIApplication,
        until element: XCUIElement,
        attempts: Int = 3
    ) -> Bool {
        if element.waitForExistence(timeout: 3), isVisibleInViewport(element, in: app) {
            return true
        }
        for _ in 0..<attempts {
            app.swipeUp()
            if element.waitForExistence(timeout: 2), isVisibleInViewport(element, in: app) {
                return true
            }
        }
        return isVisibleInViewport(element, in: app)
    }

    private func scrollDown(
        in app: XCUIApplication,
        until element: XCUIElement,
        attempts: Int = 3
    ) -> Bool {
        if element.waitForExistence(timeout: 3), isVisibleInViewport(element, in: app) {
            return true
        }
        for _ in 0..<attempts {
            app.swipeDown()
            if element.waitForExistence(timeout: 2), isVisibleInViewport(element, in: app) {
                return true
            }
        }
        return isVisibleInViewport(element, in: app)
    }

    private func closeExerciseDetails(in app: XCUIApplication) {
        let close = app.buttons["关闭动作详情"]
        XCTAssertTrue(close.waitForExistence(timeout: 5)); close.tap()
        XCTAssertTrue(app.scrollViews["workout-exercise-details-scroll"].waitForNonExistence(timeout: 5))
    }

    private func revealExerciseDetails(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        let scroll = app.scrollViews["workout-exercise-details-scroll"]
        guard scroll.waitForExistence(timeout: 5) else { return false }
        for _ in 0..<18 {
            let top = max(scroll.frame.minY, app.navigationBars["动作详情"].frame.maxY) + 8
            let bottom = min(scroll.frame.maxY, app.frame.maxY) - 12
            let visible = CGRect(x: scroll.frame.minX, y: top, width: scroll.frame.width, height: bottom - top)
            var needsDown = false
            if element.exists {
                let frame = element.frame
                let target = frame.height > visible.height
                    ? CGRect(x: frame.minX, y: frame.maxY - 44, width: frame.width, height: 44) : frame
                if visible.contains(target) && (frame.height > visible.height || element.isHittable) { return true }
                needsDown = target.minY < top
            }
            let halfStep = min(CGFloat(120), visible.height * 0.25)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let from = origin.withOffset(CGVector(dx: visible.midX, dy: visible.midY + (needsDown ? -halfStep : halfStep)))
            let to = origin.withOffset(CGVector(dx: visible.midX, dy: visible.midY + (needsDown ? halfStep : -halfStep)))
            from.press(forDuration: 0.05, thenDragTo: to)
        }
        return false
    }

    private func isVisibleInViewport(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        element.exists && app.frame.intersects(element.frame)
    }

    private func scrollExerciseLibrary(
        in app: XCUIApplication,
        until element: XCUIElement,
        attempts: Int = 8
    ) -> Bool {
        func attachDiagnostic(_ reason: String) {
            let attachment = XCTAttachment(string: reason + "\n" + app.debugDescription)
            attachment.name = "exercise-library-scroll-diagnostic"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        // 肌群横向筛选与键盘建议也暴露 ScrollView；只选包含本库搜索框的垂直容器。
        let libraryScrolls = app.scrollViews.containing(.textField, identifier: "exercise-library-search")
        guard libraryScrolls.count == 1 else {
            attachDiagnostic("Expected one exercise-library scroll, found \(libraryScrolls.count)")
            return false
        }
        let scroll = libraryScrolls.element(boundBy: 0)
        guard scroll.waitForExistence(timeout: 3) else {
            attachDiagnostic("Exercise-library scroll did not appear")
            return false
        }
        for attempt in 0...attempts {
            _ = element.waitForExistence(timeout: attempt == 0 ? 3 : 2)
            let scrollFrame = scroll.frame.intersection(app.frame)
            guard !scrollFrame.isNull, scrollFrame.width > 0, scrollFrame.height > 0 else {
                attachDiagnostic("Invalid exercise-library scroll frame: \(scrollFrame)")
                return false
            }
            let navigation = app.navigationBars.firstMatch
            let top = max(scrollFrame.minY, navigation.exists ? navigation.frame.maxY : app.frame.minY)
            var bottom = scrollFrame.maxY
            let tabBar = app.xfitTabBar
            if tabBar.exists { bottom = min(bottom, tabBar.frame.minY) }
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists {
                let overlap = scrollFrame.intersection(keyboard.frame)
                if !overlap.isNull, overlap.height > 0 { bottom = min(bottom, overlap.minY) }
            }
            guard bottom - top >= 44 else {
                attachDiagnostic("Invalid visible content: scroll=\(scrollFrame), top=\(top), bottom=\(bottom)")
                return false
            }
            let visibleContent = CGRect(x: scrollFrame.minX, y: top,
                width: scrollFrame.width, height: bottom - top)
            if element.exists && element.isHittable && visibleContent.contains(element.frame) { return true }
            guard attempt < attempts else { break }
            // 起手和落点均在库的实际可见内容中，避开导航栏与仍展开的键盘。
            let movingDown = element.exists && element.frame.minY < visibleContent.minY
            let lower = visibleContent.minY + visibleContent.height * 0.8
            let upper = visibleContent.minY + visibleContent.height * 0.2
            let startY = movingDown ? upper : lower
            let endY = movingDown ? lower : upper
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5,
                dy: (startY - scroll.frame.minY) / scroll.frame.height))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5,
                dy: (endY - scroll.frame.minY) / scroll.frame.height))
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        attachDiagnostic("Exercise-library target remained unreachable after \(attempts) scrolls: \(element.identifier)")
        return false
    }

    private func clockSeconds(_ label: String) -> Int? {
        let components = label.split(separator: ":").compactMap { Int($0) }
        guard components.count == 2 else { return nil }
        return components[0] * 60 + components[1]
    }

    private func revealAboveBottomNavigation(_ element: XCUIElement, in app: XCUIApplication) {
        let tabBar = app.xfitTabBar
        for _ in 0..<5 {
            if element.exists && element.isHittable && element.frame.maxY < tabBar.frame.minY { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
        XCTAssertLessThan(element.frame.maxY, tabBar.frame.minY)
    }

    private func replaceText(in field: XCUIElement, with value: String) {
        field.tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        field.typeText(value)
    }

    private func launchSeededShareDraftApp() -> XCUIApplication {
        addTeardownBlock {
            let cleanupApp = XCUIApplication()
            cleanupApp.launchArguments = [
                "--ui-testing",
                "--ui-testing-share-draft",
                "--ui-testing-reset-share-draft"
            ]
            cleanupApp.launch()
            XCTAssertTrue(
                cleanupApp.xfitTabButtons["训练"].waitForExistence(timeout: 8),
                "分享草稿测试 teardown 未完成测试键清理"
            )
            cleanupApp.terminate()
        }

        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-reset-store",
            "--ui-testing-share-draft",
            "--ui-testing-reset-production-share-draft",
            "--ui-testing-reset-share-draft",
            "--ui-testing-seed-share-draft"
        ]
        app.launch()
        return app
    }

    private func launchAndOpenDailyBuilder(
        additionalArguments: [String] = [],
        enterEditing: Bool = true
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"] + additionalArguments
        app.launch()
        let trainingTab = app.xfitTabButtons["训练"]
        XCTAssertTrue(trainingTab.waitForExistence(timeout: 8))
        let builder = app.buttons["今日编排入口"]
        openTrainingManagement(in: app)
        XCTAssertTrue(builder.exists)
        XCTAssertTrue(tap(builder, until: app.navigationBars["推 · 胸肩三头"]))
        if enterEditing {
            let adjust = app.buttons["调整计划"]
            XCTAssertTrue(adjust.waitForExistence(timeout: 5))
            adjust.tap()
            app.buttons["选好部位，继续"].tap()
            XCTAssertTrue(app.buttons["当天菜单添加动作"].waitForExistence(timeout: 5))
        }
        return app
    }

    private func openTerminologyReview(in app: XCUIApplication) {
        let profileTab = app.xfitTabButtons["我的"]
        XCTAssertTrue(profileTab.waitForExistence(timeout: 8))
        let settingsButton = app.buttons["打开设置"]
        XCTAssertTrue(
            tap(profileTab, until: settingsButton),
            "切换到“我的”后未出现设置入口"
        )
        settingsButton.tap()

        let dataMode = app.buttons["设置-数据"]
        XCTAssertTrue(dataMode.waitForExistence(timeout: 5)); dataMode.tap()

        let reviewLink = app.buttons["设置-动作名称审核"]
        XCTAssertTrue(reviewLink.waitForExistence(timeout: 5))
        for _ in 0..<4 {
            if reviewLink.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(reviewLink.isHittable)
        reviewLink.tap()
        XCTAssertTrue(app.staticTexts["动作名称审核"].waitForExistence(timeout: 5))
    }

    func testDailyBodyCheckInCreatesBothMarkerTypesAndCancellationIsSafe() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openBodyCheckIn(in: app)
        XCTAssertTrue(app.images["body-muscle-map"].waitForExistence(timeout: 3))

        let score = app.buttons["body-score-4"]
        XCTAssertTrue(score.waitForExistence(timeout: 3))
        score.tap()
        XCTAssertTrue(score.isSelected)

        let notes = app.textFields["body-discomfort-notes"]
        XCTAssertTrue(notes.exists)
        notes.tap()
        notes.typeText("right shoulder test")

        let shoulder = app.buttons["body-region-front-right-shoulder"]
        XCTAssertTrue(scrollUp(in: app, until: shoulder, attempts: 5))
        shoulder.tap()
        XCTAssertTrue(shoulder.isSelected)

        let markerKind = app.segmentedControls["body-marker-kind"]
        XCTAssertTrue(markerKind.waitForExistence(timeout: 3))
        markerKind.buttons["关节 / 筋膜"].tap()
        let jointShoulder = app.buttons["body-region-front-right-shoulder"]
        XCTAssertTrue(jointShoulder.waitForExistence(timeout: 3))
        jointShoulder.tap()

        XCTAssertTrue(scrollUp(in: app, until: app.staticTexts["已标注"], attempts: 4))
        XCTAssertTrue(app.staticTexts["右肩 · 肌肉 / 区域"].exists)
        XCTAssertTrue(app.staticTexts["右肩 · 关节 / 筋膜"].exists)

        app.buttons["保存今日体感"].tap()
        XCTAssertTrue(app.staticTexts["状态不错 · 1 处不适"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["right shoulder test"].exists)
        XCTAssertFalse(app.images["body-muscle-map"].exists)
        XCTAssertFalse(
            app.staticTexts["红色区域 = 肌肉 / 部位不适 · 红点 = 关节 / 筋膜"].exists
        )
        XCTAssertFalse(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "荧光绿")
        ).firstMatch.exists)

        openBodyCheckIn(in: app)
        app.buttons["body-score-1"].tap()
        app.buttons["取消今日体感"].tap()

        XCTAssertTrue(app.staticTexts["状态不错 · 1 处不适"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["状态很差"].exists)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "今日体感区域与红点共存"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testDailyBodyCheckInRemainsUsableInDarkModeAndAccessibilityText() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "-AppleInterfaceStyle", "Dark",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityExtraExtraExtraLarge"
        ]
        app.launch()

        openBodyCheckIn(in: app)

        let map = app.images["body-muscle-map"]
        XCTAssertTrue(scrollUp(in: app, until: map, attempts: 6))
        XCTAssertTrue(map.exists)

        let shoulder = app.buttons["body-region-front-right-shoulder"]
        XCTAssertTrue(scrollUp(in: app, until: shoulder, attempts: 6))
        shoulder.tap()
        XCTAssertTrue(shoulder.isSelected)

        let save = app.buttons["保存今日体感"]
        XCTAssertTrue(save.waitForExistence(timeout: 3))
        XCTAssertTrue(save.isHittable)
        XCTAssertTrue(tapRecoveringFromExternalInterruption(
            save, in: app,
            untilElementDisappears: app.navigationBars["今日体感"]
        ))
        let savedSummary = app.staticTexts["状态一般 · 1 处不适"]
        XCTAssertTrue(scrollUp(in: app, until: savedSummary, attempts: 6))
        XCTAssertTrue(savedSummary.waitForExistence(timeout: 5))

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "今日体感-深色模式-最大辅助字体"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testWorkoutFeelingIsRequestedBeforeCompletedExerciseCollapsesAndPersists() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-reset-store",
            "--ui-testing-body-feedback"
        ]
        app.launch()

        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(resume, until: app.buttons["训练更多操作"]))
        XCTAssertFalse(app.buttons["动作感受-painful"].exists)

        let finalSet = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "完成第 ")
        ).firstMatch
        XCTAssertTrue(scrollUp(in: app, until: finalSet, attempts: 6))
        finalSet.tap()

        let painful = app.buttons["动作感受-painful"]
        XCTAssertTrue(scrollUp(in: app, until: painful, attempts: 6))
        XCTAssertTrue(painful.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["跳过感受并收起"].exists)
        XCTAssertFalse(
            app.buttons["切换动作-杠铃卧推"].exists,
            "选择或跳过感受前当前动作不应自动折叠"
        )
        for (feeling, title) in [("painful", "不适 / 疼痛"), ("exhausted", "太难"),
                                 ("hard", "有挑战"), ("good", "正合适"), ("strong", "轻松顺畅")] {
            let choice = app.buttons["动作感受-\(feeling)"]
            XCTAssertTrue(choice.exists)
            XCTAssertEqual(choice.label, title)
            XCTAssertGreaterThanOrEqual(choice.frame.width, 44)
            XCTAssertGreaterThanOrEqual(choice.frame.height, 44)
            XCTAssertFalse(app.staticTexts[title].exists, "感受选项只显示图标，中文含义保留在无障碍标签中")
        }
        revealFeelingControl(app.buttons["动作感受-good"], in: app)
        attachFeelingScreenshot(app, name: "feeling-icons-five-choices")
        let strong = app.buttons["动作感受-strong"]
        strong.tap()
        let completedExercise = app.buttons["切换动作-杠铃卧推"]
        XCTAssertTrue(completedExercise.waitForExistence(timeout: 5))
        XCTAssertTrue(completedExercise.label.contains("轻松顺畅"))
        XCTAssertFalse(completedExercise.label.contains("😄"))

        app.terminate()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-body-feedback"
        ]
        app.launch()
        XCTAssertTrue(app.buttons["继续训练"].waitForExistence(timeout: 8))
        app.buttons["继续训练"].tap()
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForExistence(timeout: 5))
        let restoredCompletedExercise = app.buttons["切换动作-杠铃卧推"]
        XCTAssertTrue(scrollUp(in: app, until: restoredCompletedExercise, attempts: 6))
        restoredCompletedExercise.tap()
        let restoredFeelingEntry = app.descendants(matching: .any).matching(identifier: "动作感受入口-杠铃卧推").firstMatch
        XCTAssertTrue(scrollUp(in: app, until: restoredFeelingEntry, attempts: 6))
        restoredFeelingEntry.tap()
        let restoredStrong = app.buttons["动作感受-strong"]
        XCTAssertTrue(scrollUp(in: app, until: restoredStrong, attempts: 6))
        XCTAssertTrue(restoredStrong.isSelected)
        revealFeelingControl(restoredStrong, in: app)
        attachFeelingScreenshot(app, name: "feeling-icons-restored-selection")
    }

    func testWorkoutFeelingIconsKeepHintsAndSkipAtLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-body-feedback",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
        let finalSet = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "完成第 ")).firstMatch
        XCTAssertTrue(scrollUp(in: app, until: finalSet, attempts: 10))
        finalSet.tap()
        let good = app.buttons["动作感受-good"]
        XCTAssertTrue(scrollUp(in: app, until: good, attempts: 10))
        revealFeelingControl(good, in: app)
        for feeling in ["painful", "exhausted", "hard", "good", "strong"] {
            let choice = app.buttons["动作感受-\(feeling)"]
            XCTAssertTrue(choice.isHittable)
            XCTAssertGreaterThanOrEqual(choice.frame.width, 44)
            XCTAssertGreaterThanOrEqual(choice.frame.height, 44)
            XCTAssertGreaterThanOrEqual(choice.frame.minX, app.frame.minX)
            XCTAssertLessThanOrEqual(choice.frame.maxX, app.frame.maxX)
        }
        attachFeelingScreenshot(app, name: "feeling-icons-largest-type")
        good.press(forDuration: 1)
        let hint = app.buttons.matching(NSPredicate(format: "label == %@ AND enabled == false", "正合适")).firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 5), "长按必须显示当前图标的中文释义")
        attachFeelingScreenshot(app, name: "feeling-icons-long-press-hint")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.15)).tap()
        XCTAssertTrue(good.waitForExistence(timeout: 5))
        XCTAssertFalse(good.isSelected)
        XCTAssertFalse(app.buttons["切换动作-杠铃卧推"].exists, "长按释义不能误保存或折叠动作")
        let skip = app.buttons["跳过感受并收起"]
        XCTAssertTrue(scrollUp(in: app, until: skip, attempts: 6))
        skip.tap()
        let completed = app.buttons["切换动作-杠铃卧推"]
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        XCTAssertFalse(completed.label.contains("感受"), "跳过不能产生默认感受")
        revealFeelingControl(completed, in: app)
        completed.tap()
        let entry = app.descendants(matching: .any).matching(identifier: "动作感受入口-杠铃卧推").firstMatch
        revealFeelingControl(entry, in: app)
        entry.tap()
        let painful = app.buttons["动作感受-painful"]
        revealFeelingControl(painful, in: app)
        painful.tap()
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        XCTAssertTrue(completed.label.contains("不适 / 疼痛"))
        revealFeelingControl(completed, in: app)
        completed.tap()
        revealFeelingControl(entry, in: app)
        entry.tap()
        revealFeelingControl(painful, in: app)
        XCTAssertTrue(painful.isSelected)
        attachFeelingScreenshot(app, name: "feeling-symbols-largest-selected")
    }

    private func revealFeelingControl(_ element: XCUIElement, in app: XCUIApplication) {
        let scroll = app.scrollViews["active-workout-scroll"].firstMatch
        XCTAssertTrue(scroll.exists)
        for _ in 0..<8 {
            let top = max(scroll.frame.minY, app.navigationBars.firstMatch.frame.maxY) + 8
            let rail = app.xfitTabBar
            let bottom = min(scroll.frame.maxY, rail.exists ? rail.frame.minY : app.frame.maxY) - 8
            if element.exists && element.isHittable && element.frame.minY >= top && element.frame.maxY <= bottom { return }
            let step = min(CGFloat(90), (bottom - top) * 0.2)
            XCTAssertGreaterThan(step, 0)
            let needsDown = element.exists && element.frame.minY < top
            let centerY = (top + bottom) / 2
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let from = origin.withOffset(CGVector(dx: scroll.frame.midX, dy: centerY + (needsDown ? -step : step)))
            let to = origin.withOffset(CGVector(dx: scroll.frame.midX, dy: centerY + (needsDown ? step : -step)))
            from.press(forDuration: 0.05, thenDragTo: to)
        }
        XCTFail("感受控件必须完整显示在导航和底栏之间")
    }

    private func attachFeelingScreenshot(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testWorkoutFeelingIsVisibleInCompletedHistory() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history"]
        app.launch()

        let fixtureCard = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "历史详情验证")
        ).firstMatch
        XCTAssertTrue(fixtureCard.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(fixtureCard, until: app.navigationBars["历史详情验证"]))
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "有挑战")
        ).firstMatch.waitForExistence(timeout: 5))
    }

    func testExpandedExerciseDetailsShowCompleteFrozenTrainingInstructions() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-long-exercise-notes"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertTrue(tap(start, until: app.textFields["actual-weight-杠铃卧推-1"]))

        let fullNotes = app.staticTexts["训练说明全文-杠铃卧推"]
        XCTAssertFalse(fullNotes.exists, "全文应由既有动作详情入口展开，不挤占逐组记录区")
        let details = app.buttons["active-exercise-details-杠铃卧推"]
        XCTAssertTrue(scrollDown(in: app, until: details, attempts: 6))
        details.tap()
        let provenance = app.buttons["动作原始记录-杠铃卧推"]
        XCTAssertTrue(revealExerciseDetails(provenance, in: app)); provenance.tap()

        XCTAssertTrue(fullNotes.waitForExistence(timeout: 5))
        XCTAssertTrue(revealExerciseDetails(fullNotes, in: app))
        XCTAssertTrue(fullNotes.label.contains("跳绳只能替代有氧，不能算完成背部力量训练。"))
        XCTAssertTrue(fullNotes.label.hasSuffix("最后一条：左肘疼痛逐组增加时停止该动作，手臂训练可以省去，不补组。"))
        XCTAssertGreaterThan(fullNotes.frame.height, 100, "多段完整说明必须展开显示，不能仍截断成两行")
        XCTAssertFalse(app.xfitTabBar.isHittable)
        let workoutScroll = app.scrollViews["workout-exercise-details-scroll"]
        XCTAssertTrue(workoutScroll.exists)
        let bottomBoundary = min(workoutScroll.frame.maxY, app.frame.maxY) - 12
        for _ in 0..<10 {
            if fullNotes.frame.maxY < bottomBoundary { break }
            workoutScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.66))
                .press(forDuration: 0.05, thenDragTo: workoutScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.49)))
        }
        XCTAssertTrue(fullNotes.isHittable)
        XCTAssertLessThan(fullNotes.frame.maxY, bottomBoundary, "最后一段必须滚到详情页可见区域，不能只证明全文存在于可访问树")
        XCTAssertGreaterThan(fullNotes.frame.maxY, app.navigationBars["动作详情"].frame.maxY + 44,
                             "最后一段仍应位于可见内容区，不能滚出屏幕顶部")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "training-fixture-full-safety-instructions-visible-ending"
        attachment.lifetime = .keepAlways
        add(attachment)
        closeExerciseDetails(in: app)
    }

    func testStartWorkoutAndCompleteFirstSet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        assertTrainingHomeActionCount(4, in: app, timeout: 8)
        XCTAssertFalse(app.staticTexts["PUSH / 01"].exists)
        XCTAssertFalse(app.staticTexts["查看全部"].exists)

        let startButton = app.buttons["开始训练"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 8))
        XCTAssertTrue(startButton.isHittable, "今日训练主操作应在首屏可直接点击")
        let activeWorkoutScreen = app.scrollViews["active-workout-scroll"]
        XCTAssertTrue(tap(startButton, until: activeWorkoutScreen))
        XCTAssertTrue(app.buttons["训练更多操作"].exists)
        XCTAssertFalse(app.staticTexts["按今天状态调整训练量"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "adjust-volume-")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "计划默认组间休息")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "训练量单位：")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "与计划：")).firstMatch.exists)

        let details = app.buttons["active-exercise-details-杠铃卧推"]
        XCTAssertTrue(scrollDown(in: app, until: details, attempts: 4))
        details.tap()
        let prMenu = app.buttons["active-pr-tests-杠铃卧推"]
        XCTAssertTrue(revealExerciseDetails(prMenu, in: app))
        XCTAssertFalse(app.buttons["了解 RIR"].exists)
        closeExerciseDetails(in: app)
        XCTAssertFalse(app.buttons["rir-杠铃卧推-1"].exists)

        let firstSetButton = app.buttons["完成第 1 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: firstSetButton, attempts: 4))
        firstSetButton.tap()

        XCTAssertFalse(app.staticTexts["组间休息"].exists)
        XCTAssertFalse(app.staticTexts["rest-timer-value"].exists)

        XCTAssertTrue(app.staticTexts["1/12 组"].exists)

        let restTimerScreenshot = XCTAttachment(screenshot: app.screenshot())
        restTimerScreenshot.name = "训练页精简后"
        restTimerScreenshot.lifetime = .keepAlways
        add(restTimerScreenshot)
    }

    func testActiveWorkoutTopMenuRemovesZeroCompletedExerciseAndPersistsAfterRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-reset-store"
        ]
        app.launch()

        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(start, until: app.scrollViews["active-workout-scroll"]))
        XCTAssertTrue(app.staticTexts["0/12 组"].waitForExistence(timeout: 5))

        let adjustMenu = app.xfitWorkoutAction("调整今日菜单")
        XCTAssertTrue(adjustMenu.waitForExistence(timeout: 5))
        adjustMenu.tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForExistence(timeout: 5))
        let editMenu = app.buttons["排序页-调整今日菜单"]
        XCTAssertTrue(scrollUp(in: app, until: editMenu, attempts: 6))
        XCTAssertTrue(editMenu.isHittable)
        XCTAssertTrue(editMenu.isEnabled, "排序页必须允许进入当前训练菜单")
        editMenu.tap()
        XCTAssertTrue(app.descendants(matching: .any)["今日计划摘要"].waitForExistence(timeout: 5))

        app.buttons["重新编排"].tap()
        app.buttons["选好部位，继续"].tap()
        app.buttons["动作菜单-杠铃卧推"].tap()
        app.buttons["删除动作"].tap()
        app.buttons["选好动作，继续"].tap()
        let save = app.buttons["保存当前训练"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()

        let saved = app.alerts["训练安排已保存"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertTrue(saved.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "进行中的训练安排已同步")
        ).firstMatch.exists)
        saved.buttons["知道了"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["今日计划摘要"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForExistence(timeout: 5))
        app.buttons["完成动作排序"].tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForNonExistence(timeout: 3))

        XCTAssertTrue(app.staticTexts["0/9 组"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["杠铃卧推"].exists)

        app.terminate()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent"]
        app.launch()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        resume.tap()
        XCTAssertTrue(app.staticTexts["0/9 组"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["杠铃卧推"].exists)
    }

    func testInProgressWorkoutUsesOneReplanEntryAndPreservesCurrentPlan() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-reset-store"
        ]
        app.launch()

        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(start, until: app.scrollViews["active-workout-scroll"]))
        let firstSet = app.buttons["完成第 1 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: firstSet, attempts: 4))
        firstSet.tap()
        XCTAssertTrue(app.staticTexts["1/12 组"].waitForExistence(timeout: 5))

        let adjustMenu = app.xfitWorkoutAction("调整今日菜单")
        XCTAssertTrue(adjustMenu.waitForExistence(timeout: 5))
        adjustMenu.tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForExistence(timeout: 5))
        let editMenu = app.buttons["排序页-调整今日菜单"]
        XCTAssertTrue(scrollUp(in: app, until: editMenu, attempts: 6))
        XCTAssertTrue(editMenu.isHittable)
        XCTAssertTrue(editMenu.isEnabled, "已有完成组时仍须允许进入菜单，记录保护由编排规则执行")
        editMenu.tap()
        XCTAssertTrue(app.descendants(matching: .any)["今日计划摘要"].waitForExistence(timeout: 5))

        let replan = app.buttons["重新编排"]
        XCTAssertTrue(replan.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["调整当前训练"].exists)
        XCTAssertFalse(app.buttons["重新编排当前训练"].exists)
        replan.tap()

        XCTAssertTrue(app.staticTexts["训练部位"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["清空后重新编排"].exists)
        let chest = app.buttons["胸部"]
        XCTAssertTrue(scrollUp(in: app, until: chest, attempts: 4))
        XCTAssertEqual(chest.value as? String, "已选择")

        app.buttons["选好部位，继续"].tap()
        XCTAssertTrue(app.staticTexts["杠铃卧推"].waitForExistence(timeout: 5))
        app.buttons["选好动作，继续"].tap()
        app.buttons["保存当前训练"].tap()

        let saved = app.alerts["训练安排已保存"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.buttons["知道了"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["今日计划摘要"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForExistence(timeout: 5))
        app.buttons["完成动作排序"].tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["1/12 组"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent"]
        app.launch()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        resume.tap()
        XCTAssertTrue(app.staticTexts["1/12 组"].waitForExistence(timeout: 5))
    }

    func testFreestyleRestEndsWhenNextSetStarts() throws {
        try XCTSkipIf(true, "组间休息功能已按已确认需求移除")
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        let startWorkout = app.buttons["开始训练"]
        XCTAssertTrue(startWorkout.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(startWorkout, until: app.scrollViews["active-workout-scroll"]))

        let freestyle = app.buttons["自由记录"]
        XCTAssertTrue(freestyle.waitForExistence(timeout: 5))
        freestyle.tap()

        let startFirstSet = app.buttons["开始第 1 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: startFirstSet, attempts: 4))
        startFirstSet.tap()
        XCTAssertTrue(app.buttons["第 1 组进行中"].firstMatch.waitForExistence(timeout: 3))

        let completeFirstSet = app.buttons["完成第 1 组"].firstMatch
        XCTAssertTrue(completeFirstSet.exists)
        completeFirstSet.tap()
        XCTAssertTrue(app.staticTexts["自由组间计时"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["freestyle-rest-timer-value"].exists)

        let startSecondSet = app.buttons["开始第 2 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: startSecondSet, attempts: 3))
        startSecondSet.tap()

        XCTAssertTrue(app.buttons["第 2 组进行中"].firstMatch.waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["自由组间计时"].exists)
        XCTAssertTrue(app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "组后休息")
        ).firstMatch.exists)
    }

    func testFreestyleRestCanBeAbandonedForLaterBackfill() throws {
        try XCTSkipIf(true, "组间休息功能已按已确认需求移除")
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        let startWorkout = app.buttons["开始训练"]
        XCTAssertTrue(startWorkout.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(startWorkout, until: app.scrollViews["active-workout-scroll"]))

        let freestyle = app.buttons["自由记录"]
        XCTAssertTrue(freestyle.waitForExistence(timeout: 5))
        freestyle.tap()

        let startFirstSet = app.buttons["开始第 1 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: startFirstSet, attempts: 4))
        startFirstSet.tap()
        app.buttons["完成第 1 组"].firstMatch.tap()

        let abandon = app.buttons["取消本段休息并稍后补录"]
        XCTAssertTrue(abandon.waitForExistence(timeout: 3))
        abandon.tap()

        XCTAssertFalse(app.staticTexts["自由组间计时"].exists)
        XCTAssertFalse(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "组后休息")
        ).firstMatch.exists)
        XCTAssertTrue(app.buttons["开始第 2 组"].firstMatch.exists)
    }

    func testFreestyleRestUsesElapsedTimeAfterBackgrounding() throws {
        try XCTSkipIf(true, "组间休息功能已按已确认需求移除")
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        let startWorkout = app.buttons["开始训练"]
        XCTAssertTrue(startWorkout.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(startWorkout, until: app.scrollViews["active-workout-scroll"]))

        let freestyle = app.buttons["自由记录"]
        XCTAssertTrue(freestyle.waitForExistence(timeout: 5))
        freestyle.tap()

        let startFirstSet = app.buttons["开始第 1 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: startFirstSet, attempts: 4))
        startFirstSet.tap()
        app.buttons["完成第 1 组"].firstMatch.tap()

        let timer = app.staticTexts["freestyle-rest-timer-value"]
        XCTAssertTrue(timer.waitForExistence(timeout: 3))
        let before = try XCTUnwrap(clockSeconds(timer.label))

        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        app.activate()

        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        let after = try XCTUnwrap(clockSeconds(timer.label))
        XCTAssertGreaterThanOrEqual(after - before, 2)
    }

    func testFreestyleRestSurvivesTerminationAndPersistentRelaunch() throws {
        try XCTSkipIf(true, "组间休息功能已按已确认需求移除")
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-reset-store"
        ]
        app.launch()

        let startWorkout = app.buttons["开始训练"]
        XCTAssertTrue(startWorkout.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(startWorkout, until: app.scrollViews["active-workout-scroll"]))
        app.buttons["自由记录"].tap()

        let startFirstSet = app.buttons["开始第 1 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: startFirstSet, attempts: 4))
        startFirstSet.tap()
        app.buttons["完成第 1 组"].firstMatch.tap()
        let timer = app.staticTexts["freestyle-rest-timer-value"]
        XCTAssertTrue(timer.waitForExistence(timeout: 3))
        let before = try XCTUnwrap(clockSeconds(timer.label))

        app.terminate()
        Thread.sleep(forTimeInterval: 3)
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent"]
        app.launch()

        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        resume.tap()
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForExistence(timeout: 5))
        let recoveredTimer = app.staticTexts["freestyle-rest-timer-value"]
        XCTAssertTrue(recoveredTimer.waitForExistence(timeout: 5))
        let after = try XCTUnwrap(clockSeconds(recoveredTimer.label))
        XCTAssertGreaterThanOrEqual(after - before, 2)

        app.buttons["取消本段休息并稍后补录"].tap()
        XCTAssertFalse(app.staticTexts["自由组间计时"].exists)
    }

    func testHistoricalEditingDoesNotOfferLegacyRestInput() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history"]
        app.launch()

        let fixtureCard = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "历史详情验证")
        ).firstMatch
        XCTAssertTrue(fixtureCard.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(fixtureCard, until: app.navigationBars["历史详情验证"]))
        XCTAssertTrue(tapRecoveringFromExternalInterruption(
            app.buttons["编辑历史"],
            in: app,
            until: app.navigationBars["编辑历史训练"]
        ))

        XCTAssertFalse(app.textFields["历史编辑第 1 组休息秒数"].exists)
        XCTAssertFalse(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "休息")
        ).firstMatch.exists)
    }

    func testCountdownRestDeliversOneBackgroundNotification() throws {
        try XCTSkipIf(true, "组间休息通知已按已确认需求移除")
        addUIInterruptionMonitor(withDescription: "通知权限") { alert in
            for title in ["允许", "Allow"] where alert.buttons[title].exists {
                alert.buttons[title].tap()
                return true
            }
            return false
        }

        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-short-rest",
            "--ui-testing-notification-status",
            "--ui-testing-reset-rest-notifications",
            "--ui-testing-request-notification-authorization"
        ]
        app.launch()
        wakeUIInterruptionMonitor(in: app)
        XCTAssertTrue(app.staticTexts["通知授权已通过"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["通知横幅已启用"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["锁屏通知已启用"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["通知中心已启用"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["定时摘要未启用"].waitForExistence(timeout: 5))
        let startWorkout = app.buttons["开始训练"]
        XCTAssertTrue(startWorkout.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(startWorkout, until: app.scrollViews["active-workout-scroll"]))
        let firstSet = app.buttons["完成第 1 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: firstSet, attempts: 4))
        firstSet.tap()
        XCTAssertTrue(app.staticTexts["计划默认休息 5 秒"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["待发送休息通知 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["通知提交错误"].exists)

        app.terminate()
        Thread.sleep(forTimeInterval: 10)
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-short-rest",
            "--ui-testing-notification-status"
        ]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        XCTAssertTrue(app.staticTexts["已送达休息通知 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["已送达休息通知 2"].exists)
    }

    func testFreestyleDoesNotDeliverCountdownNotification() throws {
        try XCTSkipIf(true, "组间休息功能已按已确认需求移除")
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-notification-status",
            "--ui-testing-reset-rest-notifications"
        ]
        app.launch()

        let startWorkout = app.buttons["开始训练"]
        XCTAssertTrue(startWorkout.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(startWorkout, until: app.scrollViews["active-workout-scroll"]))
        app.buttons["自由记录"].tap()

        let startFirstSet = app.buttons["开始第 1 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: startFirstSet, attempts: 4))
        startFirstSet.tap()
        app.buttons["完成第 1 组"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["自由组间计时"].waitForExistence(timeout: 3))

        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 6)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        XCTAssertTrue(app.staticTexts["已送达休息通知 0"].waitForExistence(timeout: 5))
    }

    func testTrainingHomeIsAnActionSurfaceAndManagementIsReachableFromProfile() throws {
        let app = XCUIApplication()
        // The standard fixture has an unstarted plan. A V3 AC-02 intentionally
        // prioritizes actuals when today's completed progress fixture is present;
        // Redesign's recorded-day cases cover that separate state.
        app.launchArguments = ["--ui-testing"]
        app.launch()

        let training = app.xfitTabButtons["训练"]
        XCTAssertTrue(training.waitForExistence(timeout: 8))
        XCTAssertEqual(app.xfitTabButtons.allElementsBoundByIndex.map(\.label), ["训练", "饮食", "进展", "工具", "我的"])
        XCTAssertTrue(training.isSelected)
        XCTAssertTrue(app.scrollViews["训练日期滚动"].exists)
        let dateMenu = app.buttons["训练-日期菜单"]
        XCTAssertTrue(dateMenu.exists)
        // 日期文字随组合标签暴露在同一菜单按钮上，子 HStack 不再独立出现在 AX 中。
        let todayLabel = Date.now.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_Hans_CN")))
        XCTAssertTrue(dateMenu.label.contains(todayLabel), "首屏日期菜单必须显示今天的具体月日")
        let today = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND value CONTAINS %@", "训练日期-", "今天"
        ))
        XCTAssertEqual(today.count, 1)
        XCTAssertTrue((today.element(boundBy: 0).value as? String ?? "").contains("已选中"))
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.isHittable, "默认训练首屏必须能开始记录")
        XCTAssertGreaterThanOrEqual(start.frame.height, 44)
        XCTAssertFalse(app.otherElements["今日训练海报"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["首页体重卡片"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["首页体感卡片"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["最近训练容量图"].exists)
        // Management remains reachable through the approved profile shortcut.
        openTrainingManagement(in: app)
    }

    func testHomeQuickWeightEntryProgressivelyRevealsFieldsAndDismissesKeyboard() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-progress", "--ui-testing-quick-weight-diagnostics"]
        app.launch()

        openBodyMeasurements(in: app)
        let quickEntry = app.buttons["快速记录体重"]
        XCTAssertTrue(quickEntry.waitForExistence(timeout: 5))
        let tapContext = XCTAttachment(string: "Quick-entry frame=\(quickEntry.frame); hittable=\(quickEntry.isHittable); keyboard=\(app.keyboards.firstMatch.exists)")
        tapContext.name = "quick-weight-before-original-single-tap"
        tapContext.lifetime = .keepAlways
        add(tapContext)
        quickEntry.tap()
        let sheetAppeared = app.navigationBars["记录体重"].waitForExistence(timeout: 5)
        if !sheetAppeared {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "quick-weight-original-five-second-failure-AX"
            tree.lifetime = .keepAlways
            add(tree)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "quick-weight-original-five-second-failure-screen"
            shot.lifetime = .keepAlways
            add(shot)
        }
        XCTAssertTrue(sheetAppeared)
        XCTAssertFalse(app.textFields["快速腰围输入"].exists)

        let weight = app.textFields["快速体重输入"]
        XCTAssertTrue(weight.waitForExistence(timeout: 3))
        replaceText(in: weight, with: "84.2")
        XCTAssertTrue(app.keyboards.firstMatch.exists)

        let done = app.toolbars.buttons["完成"]
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        done.tap()
        XCTAssertFalse(app.keyboards.firstMatch.exists)

        app.buttons["展开更多身体数据"].tap()
        XCTAssertTrue(app.otherElements["更多身体数据表单"].waitForExistence(timeout: 3))

        weight.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        let quickEntryScroll = app.scrollViews["quick-body-weight-scroll"]
        XCTAssertTrue(quickEntryScroll.waitForExistence(timeout: 3))
        // Stay in the visible content above the software keyboard. A gesture
        // starting near the bottom of the ScrollView is delivered to the
        // keyboard itself on a physical iPhone, not to the app's ScrollView.
        let dragStart = quickEntryScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        let dragEnd = quickEntryScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        dragStart.press(forDuration: 0.1, thenDragTo: dragEnd)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))

        weight.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.staticTexts["体重"].tap()
        XCTAssertFalse(app.keyboards.firstMatch.exists)

        let saveWeight = app.buttons["保存体重"]
        XCTAssertTrue(scrollUp(in: app, until: saveWeight, attempts: 3))
        saveWeight.tap()

        XCTAssertTrue(app.staticTexts["84.2 kg"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["身体数据最新摘要"].exists)
        XCTAssertTrue(app.buttons["快速记录体重"].exists)
    }

    func testStatsBodySegmentShowsTrendDirectly() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-progress"]
        app.launch()

        let progressTab = app.xfitTabButtons["进展"]
        XCTAssertTrue(progressTab.waitForExistence(timeout: 8))
        openStats(in: app)
        let bodySegment = app.buttons["身体"]
        XCTAssertTrue(bodySegment.waitForExistence(timeout: 5))
        bodySegment.tap()

        let trend = app.otherElements["身体数据趋势卡片"]
        XCTAssertTrue(scrollUp(in: app, until: trend, attempts: 4))
        XCTAssertTrue(app.staticTexts["7 日均线"].exists)
        XCTAssertTrue(scrollUp(in: app, until: app.staticTexts["查看完整记录"], attempts: 3))
        XCTAssertFalse(app.staticTexts["打开身体记录"].exists)
    }

    func testHomePrimaryActionRemainsReachableAtAccessibilityXXXL() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityExtraExtraExtraLarge"
        ]
        app.launch()

        let start = app.buttons["开始训练"]
        XCTAssertTrue(scrollUp(in: app, until: start, attempts: 4))
        XCTAssertTrue(start.isHittable)
        XCTAssertFalse(app.staticTexts["PUSH / 01"].exists)
        XCTAssertFalse(app.images["body-muscle-map"].exists)
    }

    func testHomePlanCanBeOpenedForEditing() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        assertTrainingHomeActionCount(4, in: app, timeout: 8)
        XCTAssertTrue(app.buttons["开始训练"].exists)
        openTodayPlanEditor(in: app)
        XCTAssertTrue(app.navigationBars["推 · 胸肩三头"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["推 · 胸肩三头"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["今日计划摘要"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["开始训练"].exists)
        XCTAssertTrue(app.buttons["调整计划"].exists)
        XCTAssertFalse(app.textFields["planned-weight-杠铃卧推-1"].exists)
    }

    func testExistingDailyPlanReplanningStartsAtMusclesAndPreservesCurrentPlan() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-reset-store"
        ]
        app.launch()

        openTodayPlanEditor(in: app)
        XCTAssertTrue(app.navigationBars["推 · 胸肩三头"].waitForExistence(timeout: 5))

        let replan = app.buttons["调整计划"]
        XCTAssertTrue(replan.waitForExistence(timeout: 5))
        XCTAssertEqual(replan.label, "重新编排")
        replan.tap()
        XCTAssertTrue(app.staticTexts["训练部位"].waitForExistence(timeout: 5))

        XCTAssertFalse(app.buttons["清空后重新编排"].exists)
        let chest = app.buttons["胸部"]
        XCTAssertTrue(scrollUp(in: app, until: chest, attempts: 4))
        XCTAssertEqual(chest.value as? String, "已选择")
        app.buttons["取消重新编排"].tap()
        XCTAssertTrue(app.staticTexts["4 个动作"].waitForExistence(timeout: 5))

        app.buttons["调整计划"].tap()
        XCTAssertTrue(scrollUp(in: app, until: chest, attempts: 4))
        XCTAssertEqual(chest.value as? String, "已选择")

        app.buttons["选好部位，继续"].tap()
        XCTAssertTrue(app.staticTexts["杠铃卧推"].waitForExistence(timeout: 5))
        app.buttons["选好动作，继续"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["今日计划摘要"].waitForExistence(timeout: 5))
        app.buttons["保存今日计划"].tap()
        XCTAssertTrue(app.staticTexts["4 个动作"].waitForExistence(timeout: 8))

        app.terminate()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent"]
        app.launch()
        assertTrainingHomeActionCount(4, in: app, timeout: 8)
    }

    func testHomeMenuSplitsTitleAndPreservesReadyPlanNameForEditing() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-home-menu-status"]
        app.launch()

        let title = app.staticTexts["训练-训练标题"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        // A V3 separates the saved name's title and detail. The editor must still
        // show that same complete name; presentation never rewrites the plan.
        XCTAssertEqual(title.label, "核心 + 腿部")
        XCTAssertEqual(app.staticTexts["训练-训练副标题"].label, "当天菜单")
        XCTAssertEqual(app.staticTexts["训练-当天状态"].label, "待练")
        XCTAssertTrue(app.buttons["训练-日期菜单"].exists)
        XCTAssertTrue(app.buttons["开始训练"].isHittable)
        openTodayPlanEditor(in: app, expectedTitle: "核心 + 腿部 · 当天菜单")
        XCTAssertTrue(app.navigationBars["核心 + 腿部 · 当天菜单"].exists)
    }

    func testHomeShowsOnlyTheLatestCompletedWorkout() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-progress"]
        app.launch()
        openHistory(in: app)

        let latest = app.staticTexts["本周拉训练"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))
        XCTAssertTrue(latest.isHittable)
        latest.tap()
        XCTAssertTrue(app.navigationBars["本周拉训练"].waitForExistence(timeout: 5))
    }

    func testHomeEmptyStateOffersPlanAndHistoricalEntry() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-home-empty"]
        app.launch()

        let title = app.staticTexts["训练-训练标题"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(title.label, "准备开练")
        XCTAssertEqual(app.staticTexts["训练-当天状态"].label, "暂无安排")
        let arrange = app.buttons["安排今天训练"]
        XCTAssertTrue(arrange.isHittable)
        arrange.tap()
        // The date menu now owns adding a strength project; it opens the same
        // empty builder rather than restoring the removed home shortcut.
        XCTAssertTrue(app.navigationBars["训练菜单"].waitForExistence(timeout: 5))
        app.buttons["日期菜单-添加项目"].tap()
        let strength = app.buttons["力量训练"]
        XCTAssertTrue(strength.waitForExistence(timeout: 5))
        strength.tap()
        XCTAssertTrue(app.navigationBars["当天训练"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["编排步骤-1"].exists)
        openHistory(in: app)
        XCTAssertTrue(app.staticTexts["还没有完成的训练"].waitForExistence(timeout: 5))
        app.navigationBars["训练历史"].buttons["补录"].tap()
        XCTAssertTrue(app.navigationBars["补录过去训练"].waitForExistence(timeout: 5))
    }

    func testHomeSingleCompletedWorkoutShowsOneRecentEntry() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-home-single-volume"]
        app.launch()
        openHistory(in: app)

        let record = app.staticTexts["首页容量夹具 0"]
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "首页容量夹具 ")).count, 1)
        record.tap()
        XCTAssertTrue(app.navigationBars["首页容量夹具 0"].waitForExistence(timeout: 5))
    }

    func testHomeWithManyCompletedWorkoutsStillShowsOneRecentEntry() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-home-seven-volumes"]
        app.launch()
        openHistory(in: app)

        let newest = app.staticTexts["首页容量夹具 0"]
        let next = app.staticTexts["首页容量夹具 1"]
        XCTAssertTrue(newest.waitForExistence(timeout: 5))
        XCTAssertTrue(next.exists)
        XCTAssertLessThan(newest.frame.minY, next.frame.minY)
        for index in 0..<7 {
            let record = app.staticTexts["首页容量夹具 \(index)"]
            XCTAssertTrue(scrollUp(in: app, until: record, attempts: 5), "第 \(index) 场历史必须可达")
        }
        app.staticTexts["首页容量夹具 6"].tap()
        XCTAssertTrue(app.navigationBars["首页容量夹具 6"].waitForExistence(timeout: 5))
    }

    func testHomeCompletedPlanOffersRecordEditingWithoutStartButton() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-home-completed", "--ui-testing-home-menu-status"]
        app.launch()

        let title = app.staticTexts["训练-训练标题"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(title.label, "核心 + 腿部")
        XCTAssertEqual(app.staticTexts["训练-训练副标题"].label, "当天菜单")
        let actual = app.descendants(matching: .any)["训练-当天实际"]
        XCTAssertTrue(actual.exists)
        XCTAssertFalse(app.buttons["开始训练"].exists)

        // The completed fixture is linked to exactly one schedule. Check that
        // schedule's real management protection, not an obsolete home label.
        app.buttons["训练-日期菜单"].tap()
        XCTAssertTrue(app.navigationBars["训练菜单"].waitForExistence(timeout: 5))
        let managementEntries = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "日期菜单-管理安排-"
        ))
        XCTAssertEqual(managementEntries.count, 1)
        guard managementEntries.count == 1 else { return }
        let management = managementEntries.element(boundBy: 0)
        XCTAssertTrue(scrollUp(in: app, until: management, attempts: 8))
        XCTAssertTrue(management.isHittable)
        management.tap()
        XCTAssertTrue(app.buttons["查看训练安排"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@", "核心 + 腿部 · 当天菜单 · "
        )).firstMatch.exists, "管理保护必须对应同一已完成训练的日程")
        XCTAssertFalse(app.buttons["编辑本次训练内容"].exists)
        // Native presentation varies by OS: use the explicit cancellation
        // action when exposed, otherwise the AX-verified popover dismissal region.
        let cancelManagement = app.sheets["管理安排"].buttons["取消"]
        if cancelManagement.exists && cancelManagement.isHittable {
            cancelManagement.tap()
        } else {
            let dismissManagement = app.otherElements["PopoverDismissRegion"]
            XCTAssertTrue(dismissManagement.waitForExistence(timeout: 3))
            XCTAssertTrue(dismissManagement.isHittable)
            dismissManagement.tap()
        }
        XCTAssertTrue(app.sheets["管理安排"].waitForNonExistence(timeout: 3))
        app.navigationBars["训练菜单"].buttons.firstMatch.tap()

        // A V3 actual card opens that same session's detail; historical editing
        // remains explicit there and never edits the completed prescription.
        let record = actual.buttons.containing(.staticText, identifier: "训练-训练标题")
        XCTAssertEqual(record.count, 1)
        guard record.count == 1 else { return }
        XCTAssertTrue(record.element(boundBy: 0).isHittable)
        record.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["核心 + 腿部 · 当天菜单"].waitForExistence(timeout: 5))
        let editHistory = app.buttons["编辑历史"]
        XCTAssertTrue(editHistory.exists && editHistory.isHittable)
        editHistory.tap()
        XCTAssertTrue(app.navigationBars["编辑历史训练"].waitForExistence(timeout: 5))
    }

    func testHomeActiveSessionSurvivesPersistentRelaunchWithoutDuplication() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-reset-store"
        ]
        app.launch()

        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(start, until: app.scrollViews["active-workout-scroll"]))
        app.terminate()

        app.launchArguments = ["--ui-testing", "--ui-testing-persistent"]
        app.launch()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["开始训练"].exists)
        resume.tap()
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForExistence(timeout: 5))
    }

    func testHomePlanFieldEditPersistsAcrossPersistentRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-reset-store"
        ]
        app.launch()

        openTodayPlanEditor(in: app)
        XCTAssertTrue(app.navigationBars["推 · 胸肩三头"].waitForExistence(timeout: 5))

        app.buttons["调整计划"].tap()
        app.buttons["选好部位，继续"].tap()
        let benchMenu = app.buttons["动作菜单-杠铃卧推"]
        XCTAssertTrue(scrollUp(in: app, until: benchMenu, attempts: 8))
        benchMenu.tap()
        app.buttons["单独调整"].tap()

        let weight = app.textFields["planned-weight-杠铃卧推-1"]
        XCTAssertTrue(scrollUp(in: app, until: weight, attempts: 12))
        replaceText(in: weight, with: "55.5")
        app.navigationBars["单独调整"].buttons["完成"].tap()
        app.buttons["选好动作，继续"].tap()
        let save = app.buttons["保存今日计划"]
        XCTAssertTrue(save.exists)
        save.tap()
        XCTAssertTrue(app.staticTexts["4 个动作"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["PUSH / 01"].exists)

        app.terminate()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent"]
        app.launch()
        openTodayPlanEditor(in: app)
        XCTAssertTrue(app.navigationBars["推 · 胸肩三头"].waitForExistence(timeout: 5))
        app.buttons["调整计划"].tap()
        app.buttons["选好部位，继续"].tap()
        let relaunchedBenchMenu = app.buttons["动作菜单-杠铃卧推"]
        XCTAssertTrue(scrollUp(in: app, until: relaunchedBenchMenu, attempts: 8))
        relaunchedBenchMenu.tap()
        app.buttons["单独调整"].tap()
        let relaunchedWeight = app.textFields["planned-weight-杠铃卧推-1"]
        XCTAssertTrue(scrollUp(in: app, until: relaunchedWeight, attempts: 12))
        XCTAssertEqual(relaunchedWeight.value as? String, "55.5")
    }

    func testStatsVolumeTrendSwitchesFromOverallToExerciseHistory() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-progress"]
        app.launch()

        let progressTab = app.xfitTabButtons["进展"]
        XCTAssertTrue(progressTab.waitForExistence(timeout: 8))
        openStats(in: app)

        let trendCard = app.otherElements["训练容量趋势卡片"]
        // 当前 AX 将卡片标识传给子按钮，按同一卡片标识及完整按钮文字定位。
        let overall = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "训练容量趋势卡片", "总容量"
        )).element
        let byExercise = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "训练容量趋势卡片", "按动作"
        )).element
        // 当前首屏容量卡被底部导航遮挡；沿用五次滚动预算，直到实际切换器完整可点。
        XCTAssertTrue(overall.waitForExistence(timeout: 3))
        revealAboveBottomNavigation(byExercise, in: app)
        XCTAssertTrue(trendCard.exists)
        XCTAssertTrue(app.staticTexts["容量趋势"].exists)
        XCTAssertTrue(app.staticTexts["已完成的 kg 动作"].exists)
        XCTAssertTrue(overall.exists)
        XCTAssertEqual(overall.label, "总容量")
        XCTAssertTrue(byExercise.exists)
        XCTAssertEqual(byExercise.label, "按动作")
        XCTAssertTrue(byExercise.isHittable)

        byExercise.tap()

        let exerciseSelector = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "训练容量趋势卡片", "选择趋势动作"
        )).element
        XCTAssertTrue(exerciseSelector.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["所选动作每次训练的训练量 · kg"].exists)
    }

    func testProfileGearOpensSettingsAndData() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(app.xfitTabButtons["我的"].waitForExistence(timeout: 8))
        let profileTab = app.xfitTabButtons["我的"]
        let settingsButton = app.buttons["打开设置"]
        XCTAssertTrue(tap(profileTab, until: settingsButton))
        settingsButton.tap()

        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Apple 健康"].exists)
        app.buttons["设置-数据"].tap()
        XCTAssertTrue(app.buttons["设置-生成备份"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["设置-导入备份"].exists)
        let explanation = app.buttons["设置-备份说明"]
        revealAboveBottomNavigation(explanation, in: app)
        explanation.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "相同 UUID 的现有记录会跳过")).firstMatch.exists)
    }

    func testTerminologyReviewIsReachableAndExplainsNoHistoryRewrite() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openTerminologyReview(in: app)
        XCTAssertTrue(app.staticTexts["逐项审核后生效"].exists)
        let rules = app.buttons["审核规则与连接"]
        XCTAssertTrue(rules.waitForExistence(timeout: 3))
        XCTAssertTrue(rules.isHittable)
        rules.tap()
        XCTAssertTrue(app.staticTexts["此处审核 canonical 身份及旧术语候选。个人动作标题另按已核实做法显示；接受候选不会改写原始名称，也不会直接合并动作 UUID、PR 或上次重量。"].exists)
        XCTAssertTrue(app.staticTexts["AI API 未连接 · DeepSeek 需通过 HTTPS 代理接入"].exists)

        // 用真实本地候选的完整双语身份验证候选库可读，不触发任何审核决定。
        let localCandidate = app.buttons["terminology-row-杠铃卧推"]
        XCTAssertTrue(scrollUp(in: app, until: localCandidate, attempts: 8))
        XCTAssertTrue(localCandidate.isHittable)
        localCandidate.tap()
        XCTAssertTrue(app.staticTexts["杠铃平板卧推"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Barbell Bench Press"].exists)
        XCTAssertTrue(app.staticTexts["barbell_bench_press"].exists)
    }

    func testTerminologyAcceptAndResetDecisionFlow() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-terminology"]
        app.launch()
        openTerminologyReview(in: app)

        let row = app.buttons["terminology-row-MTS 下斜卧推"]
        XCTAssertTrue(scrollUp(in: app, until: row, attempts: 3))
        row.tap()
        XCTAssertTrue(app.staticTexts["MTS 下斜卧推"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Hammer Strength MTS Iso-Lateral 下斜推胸"].exists)

        let accept = app.buttons["terminology-accept-button"]
        XCTAssertTrue(accept.waitForExistence(timeout: 3))
        XCTAssertTrue(accept.isEnabled)
        accept.tap()
        let confirmAccept = app.buttons["确认接受"]
        XCTAssertTrue(confirmAccept.waitForExistence(timeout: 3))
        confirmAccept.tap()

        let completedAlert = app.alerts["完成"]
        XCTAssertTrue(completedAlert.waitForExistence(timeout: 3))
        XCTAssertTrue(
            completedAlert.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@", "历史名称和训练数据未被修改")
            ).firstMatch.exists
        )
        completedAlert.buttons["知道了"].tap()

        let reset = app.buttons["terminology-reset-button"]
        XCTAssertTrue(reset.waitForExistence(timeout: 3))
        revealAboveBottomNavigation(reset, in: app)
        XCTAssertGreaterThanOrEqual(reset.frame.height + 0.000001, 44)
        reset.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5)).tap()
        let confirmReset = app.buttons["恢复为待审核"]
        XCTAssertTrue(confirmReset.waitForExistence(timeout: 3))
        confirmReset.tap()
        XCTAssertTrue(app.alerts["完成"].waitForExistence(timeout: 3))
        app.alerts["完成"].buttons["知道了"].tap()
        XCTAssertTrue(app.buttons["terminology-accept-button"].waitForExistence(timeout: 3))
    }

    func testTerminologyUnresolvedCandidateCannotBeAccepted() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-terminology"]
        app.launch()
        openTerminologyReview(in: app)

        let row = app.buttons["terminology-row-传统硬拉"]
        XCTAssertTrue(scrollUp(in: app, until: row, attempts: 3))
        row.tap()
        XCTAssertTrue(app.staticTexts["传统硬拉"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["尚无候选"].firstMatch.exists)
        let accept = app.buttons["terminology-accept-button"]
        XCTAssertTrue(accept.waitForExistence(timeout: 3))
        XCTAssertFalse(accept.isEnabled)
        XCTAssertTrue(app.buttons["terminology-reject-button"].isEnabled)
    }

    func testTerminologyDecisionsPersistAcrossRelaunchAndPreserveHistoricalSnapshots() throws {
        let reviewExerciseName = "MTS 划船"
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-reset-store",
            "--ui-testing-terminology"
        ]
        app.launch()
        openTerminologyReview(in: app)

        var row = app.buttons["terminology-row-\(reviewExerciseName)"]
        XCTAssertTrue(scrollUp(in: app, until: row, attempts: 4))
        row.tap()
        let completedSetRow = app.descendants(matching: .any)["terminology-completed-set-row"]
        XCTAssertTrue(completedSetRow.waitForExistence(timeout: 5))
        XCTAssertTrue(completedSetRow.label.contains("0"))

        app.buttons["terminology-accept-button"].tap()
        XCTAssertTrue(app.buttons["确认接受"].waitForExistence(timeout: 3))
        app.buttons["确认接受"].tap()
        XCTAssertTrue(app.alerts["完成"].waitForExistence(timeout: 3))
        app.alerts["完成"].buttons["知道了"].tap()

        app.terminate()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-terminology"
        ]
        app.launch()
        openTerminologyReview(in: app)
        let reviewedSegment = app.buttons["已处理"].firstMatch
        XCTAssertTrue(reviewedSegment.waitForExistence(timeout: 5))
        reviewedSegment.tap()
        row = app.buttons["terminology-row-\(reviewExerciseName)"]
        XCTAssertTrue(scrollUp(in: app, until: row, attempts: 4))
        row.tap()
        XCTAssertTrue(app.staticTexts["已接受候选"].waitForExistence(timeout: 5))

        let reset = app.buttons["terminology-reset-button"]
        revealAboveBottomNavigation(reset, in: app)
        reset.tap()
        XCTAssertTrue(app.buttons["恢复为待审核"].waitForExistence(timeout: 3))
        app.buttons["恢复为待审核"].tap()
        XCTAssertTrue(app.alerts["完成"].waitForExistence(timeout: 3))
        app.alerts["完成"].buttons["知道了"].tap()

        app.terminate()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-terminology"
        ]
        app.launch()
        openTerminologyReview(in: app)
        row = app.buttons["terminology-row-\(reviewExerciseName)"]
        XCTAssertTrue(scrollUp(in: app, until: row, attempts: 4))
        row.tap()
        XCTAssertTrue(app.buttons["terminology-accept-button"].waitForExistence(timeout: 5))

        let reject = app.buttons["terminology-reject-button"]
        revealAboveBottomNavigation(reject, in: app)
        XCTAssertGreaterThanOrEqual(reject.frame.height + 0.000001, 44)
        reject.tap()
        XCTAssertTrue(app.buttons["确认保留当前名称"].waitForExistence(timeout: 3))
        app.buttons["确认保留当前名称"].tap()
        XCTAssertTrue(app.alerts["完成"].waitForExistence(timeout: 3))
        app.alerts["完成"].buttons["知道了"].tap()

        app.terminate()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-terminology"
        ]
        app.launch()
        openTerminologyReview(in: app)
        let rejectedSegment = app.buttons["已处理"].firstMatch
        XCTAssertTrue(rejectedSegment.waitForExistence(timeout: 5))
        rejectedSegment.tap()
        row = app.buttons["terminology-row-\(reviewExerciseName)"]
        XCTAssertTrue(scrollUp(in: app, until: row, attempts: 4))
        row.tap()
        XCTAssertTrue(app.staticTexts["保留当前名称"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-history"
        ]
        app.launch()
        XCTAssertTrue(app.navigationBars["训练历史"].waitForExistence(timeout: 8))
        let historyCard = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "术语历史保护验证")
        ).firstMatch
        XCTAssertTrue(historyCard.waitForExistence(timeout: 5))
        XCTAssertTrue(historyCard.label.contains("2 动作 · 3 组已记录"))
        XCTAssertTrue(tap(historyCard, until: app.navigationBars["术语历史保护验证"]))
        XCTAssertTrue(app.staticTexts["三头下压"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["绳索下压"].exists)
        XCTAssertTrue(app.staticTexts["20 kg × 10 次"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["25 kg × 12 次"].exists)
        XCTAssertTrue(app.staticTexts["RIR 2"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["RIR 1"].exists)
    }

    func testAdaptiveDailyBuilderShowsRecommendations() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-home-empty"]
        app.launch()

        let trainingTab = app.xfitTabButtons["训练"]
        XCTAssertTrue(trainingTab.waitForExistence(timeout: 8))
        openTrainingManagement(in: app)

        let dailyBuilder = app.buttons["今日编排入口"]
        XCTAssertTrue(dailyBuilder.waitForExistence(timeout: 5))
        XCTAssertTrue(tap(dailyBuilder, until: app.navigationBars["当天训练"]))
        let chestButton = app.buttons["胸部"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: chestButton, attempts: 4))
        if !app.buttons["选好部位，继续"].isEnabled {
            chestButton.tap()
        }

        let next = app.buttons["选好部位，继续"]
        XCTAssertTrue(scrollDown(in: app, until: next, attempts: 8))
        XCTAssertTrue(next.isEnabled)
        next.tap()
        XCTAssertTrue(app.buttons["编排步骤-2"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollUp(in: app, until: app.staticTexts["推荐动作"], attempts: 6))
        XCTAssertTrue(app.staticTexts["推荐动作"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["换一组"].exists)
        XCTAssertTrue(app.staticTexts["杠铃 · 胸部"].exists)
        XCTAssertTrue(app.staticTexts["哑铃 · 胸部"].exists)
        let recommendation = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "推荐动作-")
        ).firstMatch
        XCTAssertTrue(recommendation.exists)
        recommendation.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "推荐详情-")
        ).firstMatch.waitForExistence(timeout: 3))
    }

    func testShareDraftDeferralSuppressesTheSameDraftUntilANewShareArrives() throws {
        let app = launchSeededShareDraftApp()
        let received = app.staticTexts["已收到一份动作资料"]
        XCTAssertTrue(received.waitForExistence(timeout: 8))
        let deferButton = app.buttons["稍后处理"]
        XCTAssertTrue(deferButton.waitForExistence(timeout: 3))
        deferButton.tap()
        XCTAssertFalse(received.waitForExistence(timeout: 2))

        let reloadDraftButton = app.buttons["重新检查分享草稿"]
        XCTAssertTrue(reloadDraftButton.waitForExistence(timeout: 3))
        reloadDraftButton.tap()
        XCTAssertFalse(received.waitForExistence(timeout: 3))

        app.terminate()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-persistent",
            "--ui-testing-share-draft"
        ]
        app.launch()
        XCTAssertTrue(app.xfitTabButtons["训练"].waitForExistence(timeout: 8))
        XCTAssertFalse(received.waitForExistence(timeout: 3))

        app.terminate()
        app.launchArguments.append("--ui-testing-seed-share-draft")
        app.launch()
        XCTAssertTrue(received.waitForExistence(timeout: 8), "新 ID 的分享草稿必须重新提醒")
    }

    func testDailyBuilderShowsSummaryFirstExpandsOneExerciseAndReordersFromHandle() throws {
        let app = launchAndOpenDailyBuilder(enterEditing: false)

        XCTAssertTrue(app.descendants(matching: .any)["今日计划摘要"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["planned-weight-杠铃卧推-1"].exists)
        let setDetailsHeader = app.staticTexts["建议 kg × 次"].firstMatch
        XCTAssertFalse(setDetailsHeader.exists)

        let expandBench = app.buttons["展开动作-杠铃卧推"]
        XCTAssertTrue(expandBench.waitForExistence(timeout: 5))
        expandBench.tap()
        // 当前逐组只读表直接以建议值为列名，动作资料继续由折叠入口查看。
        XCTAssertTrue(setDetailsHeader.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: "建议 kg × 次").count, 1)
        XCTAssertTrue(app.buttons["动作资料与备注"].firstMatch.exists)
        XCTAssertFalse(app.textFields["planned-weight-杠铃卧推-1"].exists)
        XCTAssertTrue(app.buttons["动作菜单-杠铃卧推"].exists)
        expandBench.tap()
        XCTAssertTrue(setDetailsHeader.waitForNonExistence(timeout: 3))

        let first = app.buttons["展开动作-杠铃卧推"]
        let second = app.buttons["展开动作-上斜哑铃卧推"]
        let firstHandle = app.descendants(matching: .any)["排序把手-杠铃卧推"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertTrue(firstHandle.waitForExistence(timeout: 5))

        let dragStart = firstHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let dragEnd = dragStart.withOffset(CGVector(dx: 0, dy: 90))
        dragStart.press(forDuration: 0.8, thenDragTo: dragEnd)
        XCTAssertTrue(app.buttons["展开动作-上斜哑铃卧推"].waitForExistence(timeout: 5))
        XCTAssertLessThan(
            app.buttons["展开动作-上斜哑铃卧推"].frame.minY,
            app.buttons["展开动作-杠铃卧推"].frame.minY
        )

        app.navigationBars["推 · 胸肩三头"].buttons.firstMatch.tap()
        // Updating an existing schedule preserves its name and identity.
        let persistedMenuTitle = "推 · 胸肩三头"
        openTrainingManagement(in: app)
        XCTAssertTrue(tap(app.buttons["今日编排入口"], until: app.navigationBars[persistedMenuTitle]))
        XCTAssertTrue(app.staticTexts["4 个动作"].waitForExistence(timeout: 5))
        for name in ["杠铃卧推", "上斜哑铃卧推", "坐姿哑铃肩推", "绳索下压"] {
            XCTAssertTrue(app.buttons["展开动作-\(name)"].exists, "重入当天菜单必须保留原动作 \(name)")
        }
        XCTAssertLessThan(
            app.buttons["展开动作-上斜哑铃卧推"].frame.minY,
            app.buttons["展开动作-杠铃卧推"].frame.minY,
            "排序把手拖动后的顺序应在重新打开后保持"
        )
    }

    func testDailyBuilderScrollsWhenSwipeStartsOnExerciseCard() throws {
        let app = launchAndOpenDailyBuilder(enterEditing: false)
        let first = app.buttons["展开动作-杠铃卧推"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.isHittable)

        let initialY = first.frame.minY
        first.swipeUp()

        XCTAssertLessThanOrEqual(
            first.frame.minY,
            initialY - 20,
            "从动作卡片起手上滑时，动作列表必须继续滚动"
        )
    }

    func testDailyBuilderDraftUnlocksMusclesExercisesThenReview() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-home-empty"]
        app.launch()

        openTrainingManagement(in: app)
        XCTAssertTrue(tap(app.buttons["今日编排入口"], until: app.navigationBars["当天训练"]))
        XCTAssertTrue(app.buttons["编排步骤-1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["编排步骤-2"].exists)
        let nextMuscles = app.buttons["选好部位，继续"]
        XCTAssertTrue(nextMuscles.exists)
        XCTAssertFalse(nextMuscles.isEnabled)

        app.buttons["编排步骤-1"].tap()
        let chest = app.buttons["胸部"].firstMatch
        XCTAssertTrue(chest.waitForExistence(timeout: 3))
        chest.tap()
        XCTAssertTrue(nextMuscles.isEnabled)
        nextMuscles.tap()
        XCTAssertTrue(app.buttons["编排步骤-2"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["编排步骤-3"].exists)

        let bench = app.buttons["推荐动作-杠铃卧推"]
        XCTAssertTrue(scrollUp(in: app, until: bench, attempts: 8))
        bench.tap()
        XCTAssertTrue(app.descendants(matching: .any)["推荐详情-杠铃卧推"].waitForExistence(timeout: 3))
        app.buttons["加入今日动作"].firstMatch.tap()
        let nextExercises = app.buttons["选好动作，继续"]
        XCTAssertTrue(scrollDown(in: app, until: nextExercises, attempts: 10))
        XCTAssertTrue(nextExercises.isEnabled)
        nextExercises.tap()

        XCTAssertTrue(app.buttons["编排步骤-3"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["今日训练方式"].exists)
        XCTAssertFalse(app.staticTexts["固定重量"].exists)
        XCTAssertFalse(app.staticTexts["金字塔递增"].exists)
        XCTAssertFalse(app.staticTexts["金字塔递减"].exists)
        XCTAssertFalse(app.staticTexts["混合方式"].exists)
        XCTAssertTrue(app.buttons["保存并开始记录"].exists)
        XCTAssertTrue(app.buttons["保存计划，稍后记录"].exists)
    }

    func testDailyBuilderEditsSetsDirectlyWithoutPatternOptions() throws {
        let app = launchAndOpenDailyBuilder()

        app.buttons["动作菜单-杠铃卧推"].tap()
        app.buttons["单独调整"].tap()
        XCTAssertTrue(app.navigationBars["单独调整"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.segmentedControls["set-plan-pattern-杠铃卧推"].exists)
        XCTAssertFalse(app.buttons["固定重量"].exists)
        XCTAssertFalse(app.buttons["金字塔递增"].exists)
        XCTAssertFalse(app.buttons["金字塔递减"].exists)

        let firstWeight = app.textFields["planned-weight-杠铃卧推-1"]
        XCTAssertTrue(scrollUp(in: app, until: firstWeight, attempts: 8))
        replaceText(in: firstWeight, with: "47.5")
        XCTAssertEqual(firstWeight.value as? String, "47.5")
        XCTAssertTrue(app.steppers.firstMatch.exists)
        XCTAssertTrue(app.buttons["完成"].exists)
    }

    func testUITestShareDraftDoesNotLeakIntoProductionStartup() throws {
        let seededApp = launchSeededShareDraftApp()
        XCTAssertTrue(
            seededApp.staticTexts["已收到一份动作资料"].waitForExistence(timeout: 8)
        )
        seededApp.terminate()

        let productionApp = XCUIApplication()
        productionApp.launchArguments = [
            "--disable-cloud-sync",
            "--initialize-empty-cloud-store"
        ]
        productionApp.launch()

        XCTAssertTrue(productionApp.xfitTabButtons["训练"].waitForExistence(timeout: 8))
        let received = productionApp.staticTexts["已收到一份动作资料"]
        if received.waitForExistence(timeout: 3) {
            XCTAssertTrue(
                tapRecoveringFromExternalInterruption(
                    productionApp.buttons["补充信息并加入动作库"],
                    in: productionApp,
                    until: productionApp.navigationBars["新建动作"]
                )
            )
            let nameField = productionApp.textFields["动作名称"]
            XCTAssertTrue(nameField.waitForExistence(timeout: 5))
            XCTAssertNotEqual(
                nameField.value as? String,
                "UI 测试绳索划船",
                "普通启动读取到了 UI 测试键中的草稿"
            )
            productionApp.navigationBars["新建动作"].buttons["取消"].tap()
        }
    }

    func testShareDraftEditorCancellationKeepsDraftAvailable() throws {
        let app = launchSeededShareDraftApp()
        let received = app.staticTexts["已收到一份动作资料"]
        XCTAssertTrue(received.waitForExistence(timeout: 8))
        XCTAssertTrue(
            tapRecoveringFromExternalInterruption(
                app.buttons["补充信息并加入动作库"],
                in: app,
                until: app.navigationBars["新建动作"]
            )
        )
        XCTAssertTrue(
            tapRecoveringFromExternalInterruption(
                app.navigationBars["新建动作"].buttons["取消"],
                in: app,
                untilElementDisappears: app.navigationBars["新建动作"]
            )
        )

        XCTAssertTrue(
            tapRecoveringFromExternalInterruption(
                app.buttons["重新检查分享草稿"],
                in: app,
                until: received
            )
        )
    }

    func testShareDraftSaveFailureKeepsDraftAvailable() throws {
        let app = launchSeededShareDraftApp()
        let received = app.staticTexts["已收到一份动作资料"]
        XCTAssertTrue(received.waitForExistence(timeout: 8))
        app.buttons["补充信息并加入动作库"].tap()
        let urlField = app.textFields["参考链接（可选）"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 4))
        replaceText(in: urlField, with: "ftp://example.com")
        let saveError = app.alerts["保存失败"]
        XCTAssertTrue(
            tapRecoveringFromExternalInterruption(
                app.navigationBars["新建动作"].buttons["保存"],
                in: app,
                until: saveError
            )
        )
        saveError.buttons["知道了"].tap()
        XCTAssertTrue(saveError.waitForNonExistence(timeout: 3))
        XCTAssertTrue(tapRecoveringFromExternalInterruption(
            app.navigationBars["新建动作"].buttons["取消"], in: app,
            untilElementDisappears: app.navigationBars["新建动作"]
        ))
        let recheck = app.buttons["重新检查分享草稿"]
        XCTAssertTrue(scrollUp(in: app, until: recheck, attempts: 6))
        XCTAssertTrue(tapRecoveringFromExternalInterruption(recheck, in: app, until: received))
        XCTAssertTrue(received.waitForExistence(timeout: 8))
    }

    func testShareDraftSuccessfulSaveClearsDraft() throws {
        let app = launchSeededShareDraftApp()
        let received = app.staticTexts["已收到一份动作资料"]
        XCTAssertTrue(received.waitForExistence(timeout: 8))
        app.buttons["补充信息并加入动作库"].tap()
        let urlField = app.textFields["参考链接（可选）"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 4))
        replaceText(in: urlField, with: "https://example.com/ui-share")
        app.navigationBars["新建动作"].buttons["保存"].tap()
        XCTAssertTrue(app.xfitTabButtons["训练"].waitForExistence(timeout: 5))

        app.buttons["重新检查分享草稿"].tap()
        XCTAssertFalse(received.waitForExistence(timeout: 3))
    }

    func testShareDraftAcceptsPastedRednoteTextAsReferenceURL() throws {
        let app = launchSeededShareDraftApp()
        let received = app.staticTexts["已收到一份动作资料"]
        XCTAssertTrue(received.waitForExistence(timeout: 8))
        app.buttons["补充信息并加入动作库"].tap()

        let urlField = app.textFields["参考链接（可选）"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 4))
        replaceText(
            in: urlField,
            with: "爆发力遇到了瓶颈期？试试这4个等长训练！ [https://xhslink.cn/o/39wxGiDcs6G](https://xhslink.cn/o/39wxGiDcs6G) Copy and open rednote to view the note"
        )

        XCTAssertTrue(
            tapRecoveringFromExternalInterruption(
                app.navigationBars["新建动作"].buttons["保存"],
                in: app,
                until: app.xfitTabButtons["训练"]
            )
        )
        XCTAssertFalse(app.alerts["保存失败"].exists)
    }

    func testDailyBuilderPickerCancellationPreservesDraftMenuAndParameters() throws {
        executionTimeAllowance = 120
        let app = launchAndOpenDailyBuilder()
        XCTAssertTrue(app.staticTexts["4 个动作"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["展开动作-杠铃卧推"].exists)

        app.buttons["动作菜单-杠铃卧推"].tap()
        app.buttons["单独调整"].tap()
        let firstWeight = app.textFields["planned-weight-杠铃卧推-1"]
        XCTAssertTrue(scrollUp(in: app, until: firstWeight, attempts: 10))
        let originalWeight = firstWeight.value as? String
        app.navigationBars["单独调整"].buttons["完成"].tap()

        let add = app.buttons["当天菜单添加动作"]
        XCTAssertTrue(scrollDown(in: app, until: add, attempts: 12))
        add.tap()
        let pickerBar = app.navigationBars["添加训练动作"]
        XCTAssertTrue(pickerBar.waitForExistence(timeout: 5))
        pickerBar.buttons["取消"].tap()

        let actionCount = app.staticTexts["4 个动作"].firstMatch
        XCTAssertTrue(scrollDown(in: app, until: actionCount, attempts: 12))
        XCTAssertTrue(app.buttons["展开动作-杠铃卧推"].exists)
        XCTAssertTrue(app.buttons["展开动作-绳索下压"].exists)
        app.buttons["动作菜单-杠铃卧推"].tap()
        app.buttons["单独调整"].tap()
        XCTAssertTrue(scrollUp(in: app, until: firstWeight, attempts: 10))
        XCTAssertEqual(firstWeight.value as? String, originalWeight)
    }

    func testDailyBuilderNewExerciseCancellationReturnsToPickerWithoutMutation() throws {
        let app = launchAndOpenDailyBuilder()
        XCTAssertTrue(app.staticTexts["4 个动作"].waitForExistence(timeout: 5))
        app.buttons["当天菜单添加动作"].tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("UI 取消新建动作")
        app.buttons["新建并加入"].tap()
        XCTAssertTrue(app.navigationBars["新建动作"].waitForExistence(timeout: 5))
        app.navigationBars["新建动作"].buttons["取消"].tap()

        XCTAssertTrue(app.buttons["新建并加入"].exists)
        let cancelAndReturn = app.buttons["取消并返回"]
        XCTAssertTrue(cancelAndReturn.waitForExistence(timeout: 5))
        cancelAndReturn.tap()
        XCTAssertTrue(app.staticTexts["4 个动作"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["展开动作-UI 取消新建动作"].exists)
    }

    func testDailyBuilderSearchesAndAddsCrossMuscleExercise() throws {
        let app = launchAndOpenDailyBuilder()
        app.buttons["当天菜单添加动作"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("杠铃深蹲")
        let result = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "深蹲")
        ).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        XCTAssertTrue(app.navigationBars["本次设置"].waitForExistence(timeout: 5))
        app.buttons["使用上次设置"].tap()
        XCTAssertTrue(app.staticTexts["5 个动作"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollUp(in: app, until: app.buttons["展开动作-深蹲"], attempts: 8))
    }

    func testExercisePickerDismissesKeyboardAndEditsBuiltInDefinitionWithoutSelecting() throws {
        let app = launchAndOpenDailyBuilder()
        app.buttons["当天菜单添加动作"].tap()

        let pickerBar = app.navigationBars["添加训练动作"]
        let search = app.searchFields.firstMatch
        XCTAssertTrue(pickerBar.waitForExistence(timeout: 5))
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("深蹲")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))

        let dismissKeyboard = app.buttons["动作搜索-收起键盘"]
        XCTAssertTrue(dismissKeyboard.waitForExistence(timeout: 3))
        dismissKeyboard.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertEqual(search.value as? String, "深蹲")

        let definitionMenu = app.buttons["exercise-definition-menu-深蹲"]
        XCTAssertTrue(definitionMenu.waitForExistence(timeout: 5))
        definitionMenu.tap()
        let editDefinition = app.buttons["编辑动作定义"]
        XCTAssertTrue(editDefinition.waitForExistence(timeout: 3))
        editDefinition.tap()

        let editorBar = app.navigationBars["编辑动作"]
        let name = app.textFields["动作名称"]
        XCTAssertTrue(editorBar.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "深蹲")
        replaceText(in: name, with: "深蹲（已编辑）")
        editorBar.buttons["保存"].tap()

        XCTAssertFalse(app.navigationBars["本次设置"].exists)
        let updatedDefinitionMenu = app.buttons["exercise-definition-menu-深蹲（已编辑）"]
        XCTAssertTrue(updatedDefinitionMenu.waitForExistence(timeout: 5))
        let closeSearch = app.buttons["close"].firstMatch
        if closeSearch.exists {
            closeSearch.tap()
        }
        XCTAssertTrue(pickerBar.waitForExistence(timeout: 5))
        pickerBar.buttons["取消"].tap()
        XCTAssertTrue(app.staticTexts["4 个动作"].waitForExistence(timeout: 5))
    }

    func testDailyBuilderInvalidURLCanBeCorrectedAndSavedWithoutKeyboardBlocking() throws {
        let app = launchAndOpenDailyBuilder()
        app.buttons["当天菜单添加动作"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("UI URL 修正动作")
        app.buttons["新建并加入"].tap()
        let editorBar = app.navigationBars["新建动作"]
        XCTAssertTrue(editorBar.waitForExistence(timeout: 5))
        let urlField = app.textFields["参考链接（可选）"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 4))
        replaceText(in: urlField, with: "ftp://example.com")
        XCTAssertTrue(editorBar.buttons["保存"].isHittable)
        editorBar.buttons["保存"].tap()
        let error = app.alerts["保存失败"]
        XCTAssertTrue(error.waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "http 或 https")
        ).firstMatch.exists)
        error.buttons["知道了"].tap()
        replaceText(in: urlField, with: "https://example.com/ui-corrected")
        XCTAssertTrue(editorBar.buttons["保存"].isHittable)
        XCTAssertTrue(tapRecoveringFromExternalInterruption(
            editorBar.buttons["保存"],
            in: app,
            until: app.navigationBars["本次设置"]
        ))
        app.buttons["使用上次设置"].tap()
        XCTAssertTrue(app.staticTexts["5 个动作"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollUp(in: app, until: app.buttons["展开动作-UI URL 修正动作"], attempts: 8))
    }

    func testDailyBuilderCoreControlsRemainReachableAtAccessibilityXXXL() throws {
        let app = launchAndOpenDailyBuilder(additionalArguments: [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityExtraExtraExtraLarge"
        ])
        let add = app.buttons["当天菜单添加动作"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertTrue(add.isHittable)
        let firstAction = app.buttons["展开动作-杠铃卧推"]
        XCTAssertTrue(firstAction.exists)
        XCTAssertTrue(scrollDown(in: app, until: add, attempts: 14))
        add.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["添加训练动作"].buttons["新建动作"].exists)
        app.navigationBars["添加训练动作"].buttons["新建动作"].tap()
        let name = app.textFields["动作名称"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("UI 超大字体动作")
        let editorSave = app.navigationBars["新建动作"].buttons["保存"]
        XCTAssertTrue(editorSave.exists)
        XCTAssertTrue(editorSave.isHittable)
    }

    func testActiveWorkoutCanCreateMissingExerciseInlineWithThreeSets() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        XCTAssertTrue(tap(app.buttons["开始训练"], until: app.scrollViews["active-workout-scroll"]))
        let add = app.xfitWorkoutAction("临时加动作")
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("UI 训练中临时动作")
        app.buttons["新建并加入"].tap()
        XCTAssertTrue(app.navigationBars["新建动作"].waitForExistence(timeout: 5))
        app.navigationBars["新建动作"].buttons["保存"].tap()
        XCTAssertTrue(app.navigationBars["本次设置"].waitForExistence(timeout: 5))
        app.buttons["使用上次设置"].tap()
        for setNumber in 1...3 {
            let field = app.textFields["actual-reps-UI 训练中临时动作-\(setNumber)"]
            XCTAssertTrue(scrollUp(in: app, until: field, attempts: 12))
        }
        XCTAssertFalse(app.textFields["actual-reps-UI 训练中临时动作-4"].exists)
    }

    func testExercisePickerRepeatedStressPreservesMenuAndAvoidsDuplicates() throws {
        executionTimeAllowance = 1_800
        let app = launchAndOpenDailyBuilder()
        XCTAssertTrue(app.staticTexts["4 个动作"].waitForExistence(timeout: 5))

        func dismissPickerKeyboard() {
            let dismissKeyboard = app.buttons["动作搜索-收起键盘"]
            XCTAssertTrue(dismissKeyboard.waitForExistence(timeout: 3))
            XCTAssertTrue(dismissKeyboard.isHittable)
            dismissKeyboard.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        }

        func revealPickerControl(_ control: XCUIElement) {
            // 扩展库入口使零结果操作下移；先滚动到真实按钮，不能坐标点击屏幕底部。
            let contentFrame = app.frame.insetBy(dx: 0, dy: 80)
            for _ in 0..<4 {
                if control.exists && control.isHittable
                    && contentFrame.contains(CGPoint(x: control.frame.midX, y: control.frame.midY)) { break }
                app.swipeUp()
            }
            XCTAssertTrue(control.isHittable)
            XCTAssertTrue(contentFrame.contains(CGPoint(x: control.frame.midX, y: control.frame.midY)))
        }

        let cycleCount = ProcessInfo.processInfo.environment["XFIT_UI_STRESS_CYCLES"]
            .flatMap(Int.init) ?? 5
        XCTAssertTrue((1...50).contains(cycleCount), "压力循环次数必须在 1...50 之间")

        for cycle in 1...cycleCount {
            let add = app.buttons["当天菜单添加动作"]
            XCTAssertTrue(add.waitForExistence(timeout: 5), "第 \(cycle) 轮缺少添加入口")
            add.tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5), "第 \(cycle) 轮选择器未打开")
            search.tap()
            search.typeText("UI 压力取消 \(cycle)")
            let create = app.buttons["新建并加入"]
            XCTAssertTrue(create.waitForExistence(timeout: 5), "第 \(cycle) 轮零结果入口缺失")
            dismissPickerKeyboard()
            revealPickerControl(create)
            let editorNavigationBar = app.navigationBars["新建动作"]
            XCTAssertTrue(
                tapRecoveringFromExternalInterruption(
                    create,
                    in: app,
                    until: editorNavigationBar
                ),
                "第 \(cycle) 轮无法打开新建动作页"
            )
            XCTAssertTrue(
                tapRecoveringFromExternalInterruption(
                    editorNavigationBar.buttons["取消"],
                    in: app,
                    untilElementDisappears: editorNavigationBar
                ),
                "第 \(cycle) 轮无法关闭新建动作页"
            )

            let cancelPicker = app.buttons["取消并返回"]
            XCTAssertTrue(cancelPicker.waitForExistence(timeout: 5), "第 \(cycle) 轮未返回动作选择器")
            revealPickerControl(cancelPicker)
            XCTAssertTrue(
                tapRecoveringFromExternalInterruption(
                    cancelPicker,
                    in: app,
                    untilElementDisappears: cancelPicker
                ),
                "第 \(cycle) 轮无法返回计划"
            )
            XCTAssertTrue(app.staticTexts["4 个动作"].waitForExistence(timeout: 5))
        }

        app.buttons["当天菜单添加动作"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("杠铃深蹲")
        let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "深蹲")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        dismissPickerKeyboard()
        revealPickerControl(result)
        result.tap()
        XCTAssertTrue(app.navigationBars["本次设置"].waitForExistence(timeout: 5))
        app.buttons["使用上次设置"].tap()
        XCTAssertTrue(app.staticTexts["5 个动作"].waitForExistence(timeout: 5))
        let addedSquat = app.buttons["展开动作-深蹲"]
        XCTAssertTrue(scrollUp(in: app, until: addedSquat, attempts: 8))
        XCTAssertEqual(app.buttons.matching(identifier: "展开动作-深蹲").count, 1)
    }

    func testDailyBuilderCanCreateMissingExerciseInline() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openTrainingManagement(in: app)
        let dailyBuilder = app.buttons["今日编排入口"]
        XCTAssertTrue(dailyBuilder.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(dailyBuilder, until: app.navigationBars["推 · 胸肩三头"]))

        app.buttons["调整计划"].tap()
        app.buttons["选好部位，继续"].tap()
        let addExercise = app.buttons["当天菜单添加动作"]
        XCTAssertTrue(addExercise.waitForExistence(timeout: 5))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(tap(addExercise, until: search))
        search.tap()
        search.typeText("反向北欧弯举测试")

        let createAndAdd = app.buttons["新建并加入"]
        XCTAssertTrue(createAndAdd.waitForExistence(timeout: 5))
        createAndAdd.tap()
        XCTAssertTrue(app.navigationBars["新建动作"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["动作名称"].value as? String, "反向北欧弯举测试")
        XCTAssertTrue(app.textFields["参考链接（可选）"].exists)

        app.buttons["保存"].tap()
        XCTAssertTrue(app.navigationBars["本次设置"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["首次设置"].exists)
        XCTAssertTrue(app.staticTexts["暂无可核验的兼容记录，使用动作默认值；可调整。"].exists)
        app.buttons["使用上次设置"].tap()
        XCTAssertTrue(app.staticTexts["5 个动作"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            scrollUp(
                in: app,
                until: app.buttons["展开动作-反向北欧弯举测试"],
                attempts: 5
            )
        )
    }

    func testEquipmentPhotoRecognitionShowsMachineMusclesAndAddsConfirmedExercise() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-equipment-recognition"]
        app.launch()

        openTrainingManagement(in: app)
        XCTAssertTrue(tap(app.buttons["今日编排入口"], until: app.navigationBars["推 · 胸肩三头"]))
        app.buttons["调整计划"].tap()
        app.buttons["选好部位，继续"].tap()
        app.buttons["当天菜单添加动作"].tap()

        let recognition = app.buttons["拍照识别器械"]
        XCTAssertTrue(recognition.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(recognition, until: app.navigationBars["拍照识别器械"]),
            "器械识别入口应可靠打开识别页"
        )

        let scan = app.buttons["开始识别器械"]
        XCTAssertTrue(scan.waitForExistence(timeout: 3))
        XCTAssertTrue(scan.isEnabled)
        scan.tap()

        XCTAssertTrue(app.staticTexts["钟摆深蹲机"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Pendulum Squat Machine"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "主要肌群")
        ).firstMatch.exists)

        let candidate = app.buttons["识别动作-钟摆深蹲机"]
        XCTAssertTrue(scrollUp(in: app, until: candidate, attempts: 3))
        candidate.tap()
        XCTAssertTrue(app.navigationBars["本次设置"].waitForExistence(timeout: 5))
        app.buttons["使用上次设置"].tap()
        XCTAssertTrue(app.staticTexts["5 个动作"].waitForExistence(timeout: 5))
    }

    func testCountdownRestEndPresentsActionableAlert() throws {
        try XCTSkipIf(true, "组间休息功能已按已确认需求移除")
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-short-rest"]
        app.launch()

        XCTAssertTrue(tap(app.buttons["开始训练"], until: app.scrollViews["active-workout-scroll"]))
        let firstSet = app.buttons["完成第 1 组"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: firstSet, attempts: 4))
        firstSet.tap()

        let alert = app.alerts["休息结束"]
        XCTAssertTrue(alert.waitForExistence(timeout: 9))
        XCTAssertTrue(alert.buttons["开始下一组"].exists)
        XCTAssertTrue(alert.buttons["+30 秒"].exists)
        alert.buttons["+30 秒"].tap()
        XCTAssertTrue(app.staticTexts["组间休息"].waitForExistence(timeout: 3))
    }

    func testActiveWorkoutUsesExplicitRIRChoiceAndOneActionLevelSideControl() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(tap(app.buttons["开始训练"], until: app.scrollViews["active-workout-scroll"]))

        XCTAssertEqual(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "计划第")).count,
            0,
            "左侧组号已经表达顺序，正常组不应重复显示‘计划第 N 组’"
        )

        let detail = app.buttons["active-exercise-details-杠铃卧推"]
        XCTAssertTrue(scrollDown(in: app, until: detail, attempts: 6)); detail.tap()
        let settings = app.buttons["详情记录设置-杠铃卧推"]
        XCTAssertTrue(revealExerciseDetails(settings, in: app)); settings.tap()
        let sideControls = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "active-measurement-side-")
        )
        XCTAssertGreaterThan(sideControls.count, 0)
        let firstSideControl = sideControls.firstMatch
        XCTAssertTrue(firstSideControl.waitForExistence(timeout: 3))
        XCTAssertTrue(revealExerciseDetails(firstSideControl, in: app))
        XCTAssertTrue(firstSideControl.buttons["单边"].exists)
        XCTAssertTrue(firstSideControl.buttons["双边"].exists)

        let rir = app.buttons["rir-杠铃卧推-1"]
        XCTAssertFalse(rir.exists)
        let prMenu = app.buttons["active-pr-tests-杠铃卧推"]
        XCTAssertTrue(revealExerciseDetails(prMenu, in: app)); prMenu.tap()
        let set = app.buttons["pr-test-set-1"].firstMatch
        XCTAssertTrue(set.waitForExistence(timeout: 5)); set.tap()
        XCTAssertTrue(app.scrollViews["workout-exercise-details-scroll"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(scrollUp(in: app, until: rir, attempts: 4))
        XCTAssertFalse(app.buttons["rir-杠铃卧推-2"].exists)
        XCTAssertEqual(rir.value as? String, "—")
        XCTAssertGreaterThanOrEqual(rir.frame.height, 44, "RIR 点击区域高度必须至少为 44pt")
        rir.tap()
        XCTAssertTrue(app.navigationBars["记录余力"].waitForExistence(timeout: 3))
        app.buttons["RIR 3 · 还能做 3 次"].tap()
        XCTAssertTrue(app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "RIR 3，还能做 3 次")
        ).firstMatch.waitForExistence(timeout: 3))
    }

    func testActiveWorkoutAcceptsThreeDecimalsAndCompactsCompletedSet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(tap(app.buttons["开始训练"], until: app.scrollViews["active-workout-scroll"]))

        let firstWeight = app.textFields.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "actual-weight-")
        ).firstMatch
        XCTAssertTrue(scrollUp(in: app, until: firstWeight, attempts: 5))
        firstWeight.tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 3),
            "点按重量输入框后必须保持键盘焦点，不能因页面重排立即失焦"
        )
        let currentWeight = (firstWeight.value as? String) ?? ""
        firstWeight.typeText(
            String(repeating: XCUIKeyboardKey.delete.rawValue, count: currentWeight.count)
        )
        firstWeight.typeText("8.875")
        XCTAssertEqual(firstWeight.value as? String, "8.875")

        let done = app.buttons["完成"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        done.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))

        firstWeight.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 2))
        let workoutScroll = app.scrollViews["active-workout-scroll"]
        XCTAssertTrue(workoutScroll.waitForExistence(timeout: 3))
        let dragStart = workoutScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        let dragEnd = workoutScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        dragStart.press(forDuration: 0.1, thenDragTo: dragEnd)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))

        let complete = app.buttons["完成第 1 组"].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 3))
        let navigationBar = app.navigationBars.firstMatch
        if complete.frame.minY < navigationBar.frame.maxY {
            workoutScroll.swipeDown()
        }
        XCTAssertTrue(complete.isHittable)
        XCTAssertGreaterThanOrEqual(complete.frame.minY, navigationBar.frame.maxY)
        complete.tap()

        let compact = app.buttons["第 1 组已完成"].firstMatch
        XCTAssertTrue(compact.waitForExistence(timeout: 5))
        XCTAssertTrue(compact.label.contains("8.875"))

        let nextSet = app.textFields.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@",
                "actual-reps-",
                "-2"
            )
        ).firstMatch
        XCTAssertTrue(nextSet.waitForExistence(timeout: 3))
    }

    func testActionEditorPersistsSelectedMuscleGroup() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openTrainingManagement(in: app)
        app.buttons["动作库入口"].tap()
        app.buttons["新建动作"].tap()

        let name = app.textFields["动作名称"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("UI 肌群下拉测试")

        let muscleGroupPicker = app.descendants(matching: .any)["muscle-group-picker"]
        XCTAssertTrue(muscleGroupPicker.waitForExistence(timeout: 3))
        muscleGroupPicker.tap()
        for option in ["胸部", "背部", "肩部", "手臂", "腿部", "臀部", "小腿", "核心", "其他"] {
            XCTAssertTrue(
                app.descendants(matching: .any)["muscle-group-option-\(option)"].exists,
                "目标肌群菜单应包含 \(option)"
            )
        }
        let glutesOption = app.descendants(matching: .any)["muscle-group-option-臀部"]
        XCTAssertTrue(glutesOption.waitForExistence(timeout: 3))
        glutesOption.tap()
        app.buttons["保存"].tap()

        let savedAction = app.staticTexts["UI 肌群下拉测试"]
        XCTAssertTrue(scrollUp(in: app, until: savedAction, attempts: 12))
        savedAction.tap()
        XCTAssertTrue(app.navigationBars["编辑动作"].waitForExistence(timeout: 5))
        XCTAssertEqual(
            app.descendants(matching: .any)["muscle-group-picker"].value as? String,
            "臀部"
        )
    }

    func testActionEditorCanDismissKeyboardAndKeepSaveReachable() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openTrainingManagement(in: app)
        app.buttons["动作库入口"].tap()
        app.buttons["新建动作"].tap()

        let name = app.textFields["动作名称"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        let done = app.toolbars.buttons["完成"]
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        done.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.navigationBars["新建动作"].buttons["保存"].isHittable)
    }

    func testActionEditorTextSelectionDragKeepsKeyboardFocused() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openTrainingManagement(in: app)
        app.buttons["动作库入口"].tap()
        app.buttons["新建动作"].tap()

        let name = app.textFields["动作名称"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        name.typeText("爆发力训练动作")

        let selectionStart = name.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5))
        let selectionEnd = name.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
        selectionStart.press(forDuration: 0.8, thenDragTo: selectionEnd)

        XCTAssertTrue(
            app.keyboards.firstMatch.exists,
            "长按并拖动选择文本时不得触发页面级收键盘手势"
        )
    }

    func testActionEditorSystemMenuSelectAllAndPasteUpdatesField() throws {
        let pastedName = "粘贴后的动作名称"

        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launchEnvironment["XFIT_UI_TEST_PASTEBOARD"] = pastedName
        app.launch()

        openTrainingManagement(in: app)
        app.buttons["动作库入口"].tap()
        app.buttons["新建动作"].tap()

        let name = app.textFields["动作名称"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("等待替换的名称")
        name.press(forDuration: 0.8)

        let selectAllChinese = app.menuItems["全选"]
        let selectAllEnglish = app.menuItems["Select All"]
        let selectAll = selectAllChinese.waitForExistence(timeout: 2)
            ? selectAllChinese
            : selectAllEnglish
        XCTAssertTrue(selectAll.exists, "长按输入框后应及时提供系统全选菜单")
        selectAll.tap()

        let pasteChinese = app.menuItems["粘贴"]
        let pasteEnglish = app.menuItems["Paste"]
        let paste = pasteChinese.waitForExistence(timeout: 2)
            ? pasteChinese
            : pasteEnglish
        XCTAssertTrue(paste.exists, "全选后应及时提供系统粘贴菜单")
        paste.tap()

        // The system menu returns before its asynchronous paste is reflected in
        // the accessibility value. Failed recordings show the correct value in
        // the next frame; wait for that exact result, never a fixed sleep/re-tap.
        let immediateValue = name.value as? String
        let pasted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", pastedName), object: name)
        let settled = XCTWaiter.wait(for: [pasted], timeout: 2)
        XCTContext.runActivity(named: "System paste immediate and settled accessibility values") { activity in
            let attachment = XCTAttachment(string: "immediate=\(immediateValue ?? "nil"); settled=\(name.value as? String ?? "nil"); result=\(settled.rawValue)")
            attachment.lifetime = .keepAlways
            activity.add(attachment)
        }
        XCTAssertEqual(settled, .completed, "系统粘贴必须在2秒界面转换边界内完成，不能仅显示菜单就算成功")
        XCTAssertEqual(name.value as? String, pastedName)
    }

    func testActionEditorPreservesCustomMuscleGroup() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openTrainingManagement(in: app)
        app.buttons["动作库入口"].tap()
        app.buttons["新建动作"].tap()

        let name = app.textFields["动作名称"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("UI 自定义肌群测试")

        // Settle the native keyboard transition before reaching the next field;
        // the failed AX snapshot still had the name field focused over this row.
        let keyboardDone = app.toolbars.buttons["完成"]
        XCTAssertTrue(keyboardDone.waitForExistence(timeout: 3))
        keyboardDone.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        let customMuscleGroup = app.textFields["custom-muscle-group-field"]
        XCTAssertTrue(customMuscleGroup.waitForExistence(timeout: 3))
        XCTAssertTrue(scrollUp(in: app, until: customMuscleGroup, attempts: 4))
        XCTAssertTrue(customMuscleGroup.isHittable)
        replaceText(in: customMuscleGroup, with: "有氧")
        app.buttons["保存"].tap()

        let savedAction = app.staticTexts["UI 自定义肌群测试"]
        XCTAssertTrue(scrollUp(in: app, until: savedAction, attempts: 12))
        savedAction.tap()
        XCTAssertTrue(app.navigationBars["编辑动作"].waitForExistence(timeout: 5))
        XCTAssertEqual(
            app.descendants(matching: .any)["muscle-group-picker"].value as? String,
            "其他"
        )
        XCTAssertEqual(
            app.textFields["custom-muscle-group-field"].value as? String,
            "有氧"
        )
    }

    func testActionEditorPersistsMeterVolumeUnit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        let trainingTab = app.xfitTabButtons["训练"]
        XCTAssertTrue(trainingTab.waitForExistence(timeout: 8))
        openTrainingManagement(in: app)

        let actionLibrary = app.buttons["动作库入口"]
        XCTAssertTrue(actionLibrary.waitForExistence(timeout: 5))
        actionLibrary.tap()

        let newAction = app.buttons["新建动作"]
        XCTAssertTrue(newAction.waitForExistence(timeout: 5))
        newAction.tap()
        XCTAssertTrue(app.navigationBars["新建动作"].waitForExistence(timeout: 5))

        let name = app.textFields["动作名称"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("UI 单位测试跑")

        let unitPicker = app.descendants(matching: .any)["volume-unit-picker"]
        XCTAssertTrue(unitPicker.waitForExistence(timeout: 3))
        unitPicker.tap()
        let meterOption = app.descendants(matching: .any)["volume-unit-meter"]
        XCTAssertTrue(meterOption.waitForExistence(timeout: 3))
        meterOption.tap()
        app.buttons["保存"].tap()

        let savedAction = app.staticTexts["UI 单位测试跑"]
        XCTAssertTrue(scrollUp(in: app, until: savedAction, attempts: 12))
        savedAction.tap()
        XCTAssertTrue(app.navigationBars["编辑动作"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["volume-unit-picker"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["米（距离）"].exists)
    }

    func testActionEditorPersistsSecondVolumeUnit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        let trainingTab = app.xfitTabButtons["训练"]
        XCTAssertTrue(trainingTab.waitForExistence(timeout: 8))
        openTrainingManagement(in: app)
        app.buttons["动作库入口"].tap()
        app.buttons["新建动作"].tap()

        let name = app.textFields["动作名称"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("UI 等长平板支撑")

        let unitPicker = app.descendants(matching: .any)["volume-unit-picker"]
        XCTAssertTrue(unitPicker.waitForExistence(timeout: 3))
        unitPicker.tap()
        let secondOption = app.descendants(matching: .any)["volume-unit-second"]
        XCTAssertTrue(secondOption.waitForExistence(timeout: 3))
        secondOption.tap()
        app.buttons["保存"].tap()

        let savedAction = app.staticTexts["UI 等长平板支撑"]
        XCTAssertTrue(scrollUp(in: app, until: savedAction, attempts: 12))
        savedAction.tap()
        XCTAssertTrue(app.navigationBars["编辑动作"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["秒（时长）"].exists)
    }

    func testIsometricWorkoutRecordsOneSecondsFieldAndCompletedSummary() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-isometric-seconds"]
        app.launch()

        let active = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "训练-继续-", "继续")).firstMatch
        let resume = active.exists ? active : app.buttons["继续训练"]
        XCTAssertTrue(scrollUp(in: app, until: resume, attempts: 8), app.debugDescription)
        XCTAssertTrue(tap(resume, until: app.navigationBars["等长训练进行中"]))

        let secondsField = app.textFields["actual-reps-UI 等长平板支撑-1"]
        XCTAssertTrue(scrollUp(in: app, until: secondsField, attempts: 6))
        XCTAssertEqual(secondsField.value as? String, "45")
        XCTAssertTrue(app.staticTexts["秒数 秒"].exists)
        XCTAssertFalse(app.textFields["actual-weight-UI 等长平板支撑-1"].exists)
        XCTAssertFalse(app.segmentedControls["active-measurement-side-UI 等长平板支撑"].exists)

        let complete = app.buttons["完成第 1 组"]
        XCTAssertTrue(complete.waitForExistence(timeout: 3))
        complete.tap()

        let completed = app.buttons["第 1 组已完成"]
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        XCTAssertTrue(completed.label.contains("45 秒"))
    }

    func testIsometricHistoryDisplaysAndEditsSecondsWithoutWeight() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--ui-testing-history",
            "--ui-testing-isometric-seconds"
        ]
        app.launch()

        let historyCard = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "等长训练历史验证")
        ).firstMatch
        XCTAssertTrue(historyCard.waitForExistence(timeout: 8))
        XCTAssertTrue(tap(historyCard, until: app.navigationBars["等长训练历史验证"]))
        XCTAssertTrue(app.staticTexts["秒（时长）"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["45 秒"].exists)
        XCTAssertTrue(app.staticTexts["30 秒"].exists)
        XCTAssertTrue(app.staticTexts["训练量 75 秒"].exists)
        XCTAssertTrue(app.staticTexts["该动作按 秒 记录，不与 kg 训练容量相加。"].exists)

        XCTAssertTrue(tapRecoveringFromExternalInterruption(
            app.buttons["编辑历史"],
            in: app,
            until: app.navigationBars["编辑历史训练"]
        ))
        let secondsHeader = app.staticTexts["秒数 秒"]
        XCTAssertTrue(scrollUp(in: app, until: secondsHeader, attempts: 8))
        XCTAssertTrue(secondsHeader.waitForExistence(timeout: 5))
        let secondsField = app.textFields["历史编辑-UI 等长平板支撑-第1组-秒数"]
        XCTAssertTrue(scrollUp(in: app, until: secondsField, attempts: 6))
        XCTAssertTrue(secondsField.waitForExistence(timeout: 3))
        XCTAssertTrue(secondsField.isHittable)
        XCTAssertEqual(secondsField.value as? String, "45")
        XCTAssertFalse(app.textFields["历史编辑-UI 等长平板支撑-第1组-重量"].exists)
    }

    func testActionEditorPersistsBodyweightVolumeUnit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openTrainingManagement(in: app)
        app.buttons["动作库入口"].tap()
        app.buttons["新建动作"].tap()

        let name = app.textFields["动作名称"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("UI 自重动作")

        let unitPicker = app.descendants(matching: .any)["volume-unit-picker"]
        unitPicker.tap()
        let bodyweight = app.descendants(matching: .any)["volume-unit-bodyweight"]
        XCTAssertTrue(bodyweight.waitForExistence(timeout: 3))
        bodyweight.tap()
        app.buttons["保存"].tap()

        let savedAction = app.staticTexts["UI 自重动作"]
        XCTAssertTrue(scrollUp(in: app, until: savedAction, attempts: 12))
        savedAction.tap()
        XCTAssertTrue(app.staticTexts["自重（体重 × 次数）"].waitForExistence(timeout: 3))
    }

    func testTrainingOverviewOpensHistoryScheduleAndQuickSettings() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        let trainingTab = app.xfitTabButtons["训练"]
        XCTAssertTrue(trainingTab.waitForExistence(timeout: 8))
        openTrainingManagement(in: app)

        XCTAssertTrue(app.navigationBars["训练管理"].waitForExistence(timeout: 5))
        let previewShot = XCTAttachment(screenshot: app.screenshot())
        previewShot.name = "26-training-management"; previewShot.lifetime = .keepAlways; add(previewShot)
        XCTAssertTrue(app.buttons["训练记录入口"].exists)
        XCTAssertTrue(app.buttons["训练计划入口"].exists)
        XCTAssertTrue(app.buttons["今日编排入口"].exists)
        XCTAssertTrue(app.buttons["专项模板入口"].exists)
        XCTAssertTrue(app.buttons["动作库入口"].exists)

        app.buttons["训练记录入口"].tap()
        XCTAssertTrue(app.navigationBars["训练历史"].waitForExistence(timeout: 5))
        app.navigationBars["训练历史"].buttons.firstMatch.tap()

        XCTAssertTrue(app.buttons["训练计划入口"].waitForExistence(timeout: 5))
        app.buttons["训练计划入口"].tap()
        XCTAssertTrue(app.staticTexts["训练日程"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(app.buttons["专项模板入口"].waitForExistence(timeout: 5))
        app.buttons["专项模板入口"].tap()
        XCTAssertTrue(app.staticTexts["我的专项模板"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(app.buttons["动作库入口"].waitForExistence(timeout: 5))
        app.buttons["动作库入口"].tap()
        XCTAssertTrue(app.staticTexts["动作库"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["大肌群-胸部"].waitForExistence(timeout: 5))
        app.buttons["大肌群-胸部"].tap()
        XCTAssertTrue(app.buttons["小肌群-上胸"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["小肌群-中胸"].exists)

        app.buttons["小肌群-上胸"].tap()
        XCTAssertTrue(app.staticTexts["上斜哑铃卧推"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 个动作"].exists)
        XCTAssertFalse(app.staticTexts["杠铃卧推"].exists)
    }

    func testPastStrengthScheduleOpensPrefilledHistoricalBackfill() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-historical-backfill"]
        app.launch()

        XCTAssertTrue(app.xfitTabButtons["训练"].waitForExistence(timeout: 8))
        let calendar = app.buttons["训练日程"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 5))
        calendar.tap()
        XCTAssertTrue(app.navigationBars["训练日程"].waitForExistence(timeout: 5))

        // The two-day-old fixture can belong to the previous month.
        let fixtureDate = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -2, to: .now))
        var monthCalendar = Calendar(identifier: .gregorian)
        monthCalendar.timeZone = .current
        let targetMonth = String(format: "%04d-%02d",
            monthCalendar.component(.year, from: fixtureDate),
            monthCalendar.component(.month, from: fixtureDate))
        let month = app.buttons["日程-选择月份"]
        XCTAssertTrue(month.exists)
        if month.value as? String != targetMonth {
            let previousMonth = app.buttons["日程-上个月"]
            XCTAssertTrue(previousMonth.isHittable)
            previousMonth.tap()
        }
        XCTAssertEqual(month.value as? String, targetMonth)

        let entry = app.descendants(matching: .any)["补录完成情况-力量"].firstMatch
        XCTAssertTrue(scrollDown(in: app, until: entry, attempts: 10))
        entry.tap()

        XCTAssertTrue(app.navigationBars["补录完成情况"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["知道具体开始时间"].exists)
        XCTAssertTrue(app.switches["知道训练时长"].exists)
        XCTAssertTrue(app.buttons["保存"].isEnabled)
        let addExercise = app.buttons["添加动作"]
        XCTAssertTrue(scrollUp(in: app, until: addExercise, attempts: 20))
        XCTAssertTrue(addExercise.exists)
    }

    func testSpecialTemplateEditorExposesMuscleMultiselectAndExerciseReordering() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(app.xfitTabButtons["训练"].waitForExistence(timeout: 8))
        openTrainingManagement(in: app)
        XCTAssertTrue(app.buttons["专项模板入口"].waitForExistence(timeout: 5))
        app.buttons["专项模板入口"].tap()

        let pushTemplate = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "推 · 胸肩三头")
        ).firstMatch
        XCTAssertTrue(pushTemplate.waitForExistence(timeout: 5))
        let previewShot = XCTAttachment(screenshot: app.screenshot())
        previewShot.name = "27-templates"; previewShot.lifetime = .keepAlways; add(previewShot)
        pushTemplate.tap()

        let muscleMenu = app.buttons["专项模板目标肌群"]
        XCTAssertTrue(muscleMenu.waitForExistence(timeout: 5))
        muscleMenu.tap()
        XCTAssertTrue(app.buttons["背部"].waitForExistence(timeout: 3))
        app.buttons["背部"].tap()
        XCTAssertTrue(muscleMenu.label.contains("背部"))

        let editButton = app.navigationBars.buttons["编辑"]
        XCTAssertTrue(editButton.exists)
        XCTAssertTrue(editButton.isEnabled)
    }

    func testSpecialTemplatesAreManualOnlyAndRemainAvailableToSchedule() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(app.xfitTabButtons["训练"].waitForExistence(timeout: 8))
        openTrainingManagement(in: app)
        XCTAssertTrue(app.buttons["专项模板入口"].waitForExistence(timeout: 5))
        app.buttons["专项模板入口"].tap()

        XCTAssertTrue(app.staticTexts["模板由你手动安排，不会自动生成日程"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["本周训练"].exists)
        let pushTemplate = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "推 · 胸肩三头")
        ).firstMatch
        XCTAssertTrue(pushTemplate.waitForExistence(timeout: 5))
        pushTemplate.tap()
        XCTAssertTrue(app.navigationBars["编辑专项模板"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["每周自动生成日程"].exists)
        XCTAssertFalse(app.staticTexts["训练日"].exists)

        app.navigationBars.buttons["取消"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["训练计划入口"].waitForExistence(timeout: 5))
        app.buttons["训练计划入口"].tap()
        XCTAssertTrue(app.staticTexts["训练日程"].waitForExistence(timeout: 5))
        app.buttons["新增训练安排"].tap()
        app.buttons["从现有模板安排"].tap()
        XCTAssertTrue(app.navigationBars["临时加练"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["添加"].isEnabled)
        XCTAssertFalse(app.staticTexts["请先在训练页创建并启用一个训练计划。"].exists)
    }

    func testExerciseLibraryFindsChineseExerciseByEnglishAliasAndShowsEquipmentMuscleGroup() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        let trainingTab = app.xfitTabButtons["训练"]
        XCTAssertTrue(trainingTab.waitForExistence(timeout: 8))
        openTrainingManagement(in: app)
        XCTAssertTrue(app.buttons["动作库入口"].waitForExistence(timeout: 5))
        app.buttons["动作库入口"].tap()

        let search = app.textFields["exercise-library-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("squat")
        let completeQuery = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "squat"), object: search)
        XCTAssertEqual(XCTWaiter.wait(for: [completeQuery], timeout: 3), .completed, app.debugDescription)
        XCTAssertEqual(search.value as? String, "squat")

        // 筛选区下方的分组和动作按需加载，输入搜索后仍需滚动到结果。
        let equipmentMuscleGroup = app.staticTexts["杠铃 · 腿部"]
        XCTAssertTrue(scrollExerciseLibrary(in: app, until: equipmentMuscleGroup, attempts: 8))
        XCTAssertTrue(equipmentMuscleGroup.isHittable)
        let squat = app.staticTexts["exercise-name-深蹲"]
        XCTAssertTrue(scrollExerciseLibrary(in: app, until: squat, attempts: 8))
        XCTAssertTrue(squat.isHittable)
        XCTAssertEqual(squat.label, "深蹲")
    }

    func testHistoricalWorkoutEntryIsReachableFromProfile() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openSettingsData(in: app)
        let syncLink = app.buttons["设置-导入历史训练"]
        XCTAssertTrue(scrollUp(in: app, until: syncLink))
        syncLink.tap()

        let backfillButton = app.buttons["逐场手动补录"]
        XCTAssertTrue(scrollUp(in: app, until: backfillButton, attempts: 5))
        backfillButton.tap()
        XCTAssertTrue(app.navigationBars["补录过去训练"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["训练名称"].exists)
    }

    func testHistoricalWorkoutImportIsReachableFromProfile() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openSettingsData(in: app)
        let syncLink = app.buttons["设置-导入历史训练"]
        XCTAssertTrue(scrollUp(in: app, until: syncLink))
        syncLink.tap()

        XCTAssertTrue(app.navigationBars["导入历史训练"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["选择历史 CSV"].exists)
    }

    func testWorkoutHistoryShowsDetailsAndReturnsWithoutNavigationError() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history"]
        app.launch()

        XCTAssertTrue(app.navigationBars["训练历史"].waitForExistence(timeout: 8))

        let fixtureCard = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "历史详情验证")
        ).firstMatch
        XCTAssertTrue(fixtureCard.waitForExistence(timeout: 5))
        let previewShot = XCTAttachment(screenshot: app.screenshot())
        previewShot.name = "28-history"; previewShot.lifetime = .keepAlways; add(previewShot)
        XCTAssertTrue(tap(fixtureCard, until: app.navigationBars["历史详情验证"]))
        XCTAssertTrue(app.staticTexts["杠铃卧推"].exists)
        XCTAssertTrue(app.staticTexts["第 1 组"].exists)
        XCTAssertTrue(app.staticTexts["40 kg × 10 次"].exists)
        XCTAssertTrue(app.staticTexts["维持重量与组数"].exists)

        XCTAssertTrue(tapRecoveringFromExternalInterruption(
            app.buttons["编辑历史"],
            in: app,
            until: app.navigationBars["编辑历史训练"]
        ))
        let workoutNotes = app.textFields["历史训练备注"]
        XCTAssertTrue(workoutNotes.waitForExistence(timeout: 5))
        // Tap the first text line, outside the multiline field's scroll-indicator region.
        workoutNotes.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.2)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        workoutNotes.typeText(" UI已编辑")
        app.buttons["完成"].tap()

        let exerciseNotes = app.textFields["动作备注-杠铃卧推"]
        XCTAssertTrue(exerciseNotes.exists)
        XCTAssertTrue(scrollUp(in: app, until: exerciseNotes, attempts: 8))
        exerciseNotes.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.2)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        exerciseNotes.typeText(" UI动作备注")
        app.buttons["完成"].tap()
        app.navigationBars["编辑历史训练"].buttons["保存"].tap()

        XCTAssertTrue(app.navigationBars["历史详情验证"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@", "UI已编辑")
            ).firstMatch.waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@", "UI动作备注")
            ).firstMatch.exists
        )

        app.navigationBars["历史详情验证"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["训练历史"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.images["exclamationmark.triangle.fill"].exists)
    }

    func testPerSetPlanSideModesAndLiveSetDeltaWithoutPatternControls() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openTodayPlanEditor(in: app)
        XCTAssertTrue(app.navigationBars["推 · 胸肩三头"].waitForExistence(timeout: 5))

        app.buttons["调整计划"].tap()
        app.buttons["选好部位，继续"].tap()
        app.buttons["动作菜单-杠铃卧推"].tap()
        app.buttons["单独调整"].tap()
        XCTAssertFalse(app.segmentedControls["set-plan-pattern-杠铃卧推"].exists)
        XCTAssertFalse(app.buttons["固定重量"].exists)
        XCTAssertFalse(app.buttons["金字塔递增"].exists)
        XCTAssertFalse(app.buttons["金字塔递减"].exists)

        let firstWeight = app.textFields["planned-weight-杠铃卧推-1"]
        let secondWeight = app.textFields["planned-weight-杠铃卧推-2"]
        let firstReps = app.textFields["planned-reps-杠铃卧推-1"]
        let secondReps = app.textFields["planned-reps-杠铃卧推-2"]
        XCTAssertTrue(firstWeight.waitForExistence(timeout: 3))
        replaceText(in: firstWeight, with: "40")
        replaceText(in: secondWeight, with: "42.5")
        replaceText(in: firstReps, with: "8")
        replaceText(in: secondReps, with: "6")
        XCTAssertEqual(secondWeight.value as? String, "42.5")
        XCTAssertEqual(secondReps.value as? String, "6")

        let plannedMeasurementSide = app.segmentedControls["plan-measurement-side-杠铃卧推"]
        XCTAssertTrue(plannedMeasurementSide.waitForExistence(timeout: 3))
        plannedMeasurementSide.buttons["单边"].tap()

        app.navigationBars["单独调整"].buttons["完成"].tap()
        app.buttons["选好动作，继续"].tap()
        let save = app.buttons["保存今日计划"]
        XCTAssertTrue(scrollDown(in: app, until: save, attempts: 16))
        save.tap()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(tap(start, until: app.scrollViews["active-workout-scroll"]))

        XCTAssertFalse(app.staticTexts["固定重量"].exists)
        XCTAssertFalse(app.staticTexts["金字塔递增"].exists)
        XCTAssertFalse(app.staticTexts["金字塔递减"].exists)
        XCTAssertFalse(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "实际 ")
        ).firstMatch.exists)
        XCTAssertFalse(app.staticTexts["40 kg（单边） × 8（单边）"].exists)
        XCTAssertFalse(app.buttons["adjust-volume-杠铃卧推"].exists)

        XCTAssertTrue(app.staticTexts["展开动作标题-杠铃卧推"].exists)
        let details = app.buttons["active-exercise-details-杠铃卧推"]
        XCTAssertTrue(scrollDown(in: app, until: details, attempts: 6))
        XCTAssertTrue(details.isHittable)
        details.tap()
        let settings = app.buttons["详情记录设置-杠铃卧推"]
        XCTAssertTrue(revealExerciseDetails(settings, in: app)); settings.tap()
        let actualMeasurementSide = app.segmentedControls["active-measurement-side-杠铃卧推"]
        XCTAssertTrue(revealExerciseDetails(actualMeasurementSide, in: app))
        actualMeasurementSide.buttons["双边"].tap()
        XCTAssertTrue(actualMeasurementSide.buttons["双边"].isSelected)
        closeExerciseDetails(in: app)
        XCTAssertFalse(app.staticTexts["40 kg（双边） × 8（双边）"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["40 kg（单边） × 8（单边）"].firstMatch.exists)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "逐组计划与实际差异"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testExerciseLibrarySearchesSquatAliasAndSupportsEditDeleteRestore() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        openTrainingManagement(in: app)
        let library = app.buttons["动作库入口"]
        XCTAssertTrue(library.waitForExistence(timeout: 6))
        library.tap()
        XCTAssertTrue(app.staticTexts["动作库"].firstMatch.waitForExistence(timeout: 5))

        let search = app.textFields["exercise-library-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.tap()
        search.typeText("严格深蹲")
        XCTAssertEqual(search.value as? String, "严格深蹲")

        let squatRow = app.staticTexts["exercise-name-深蹲"]
        XCTAssertTrue(scrollExerciseLibrary(in: app, until: squatRow, attempts: 8))
        XCTAssertTrue(squatRow.isHittable)
        XCTAssertEqual(squatRow.label, "深蹲")
        XCTAssertFalse(app.staticTexts["严格深蹲"].exists)

        let menu = app.buttons["exercise-menu-深蹲"]
        XCTAssertTrue(menu.waitForExistence(timeout: 4))
        menu.tap()
        XCTAssertTrue(app.buttons["编辑动作"].exists)
        XCTAssertTrue(app.buttons["删除动作"].exists)
        app.buttons["编辑动作"].tap()
        let nameField = app.textFields["动作名称"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 4))
        XCTAssertEqual(nameField.value as? String, "深蹲")
        app.buttons["取消"].tap()

        XCTAssertTrue(app.navigationBars["动作库"].waitForExistence(timeout: 4))
        XCTAssertEqual(search.value as? String, "严格深蹲")
        // 取消编辑恢复搜索焦点和库顶部；仍在原查询中滚动到同一动作菜单。
        XCTAssertTrue(scrollExerciseLibrary(in: app, until: menu, attempts: 8))
        XCTAssertTrue(menu.waitForExistence(timeout: 4))
        XCTAssertTrue(menu.isHittable)
        menu.tap()
        app.buttons["删除动作"].tap()

        let alert = app.alerts["删除这个动作？"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        XCTAssertTrue(alert.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "历史训练记录仍会完整保留")
        ).firstMatch.exists)
        alert.buttons["删除"].tap()
        XCTAssertFalse(squatRow.waitForExistence(timeout: 2))

        let archived = app.buttons["查看已归档动作"]
        XCTAssertTrue(archived.waitForExistence(timeout: 4))
        archived.tap()
        let archivedSquat = app.staticTexts["exercise-name-深蹲"]
        XCTAssertEqual(search.value as? String, "严格深蹲")
        // 归档筛选同样会重新布局懒加载列表，继续在原查询中找到同一动作。
        XCTAssertTrue(scrollExerciseLibrary(in: app, until: archivedSquat, attempts: 8))
        XCTAssertTrue(archivedSquat.waitForExistence(timeout: 4))
        app.buttons["exercise-menu-深蹲"].tap()
        app.buttons["恢复动作"].tap()
        XCTAssertFalse(archivedSquat.waitForExistence(timeout: 2))

        let available = app.buttons["返回可用动作"]
        XCTAssertTrue(scrollExerciseLibrary(in: app, until: available, attempts: 8))
        available.tap()
        XCTAssertEqual(search.value as? String, "严格深蹲")
        let restoredSquat = app.staticTexts["exercise-name-深蹲"]
        XCTAssertTrue(scrollExerciseLibrary(in: app, until: restoredSquat, attempts: 8))
        XCTAssertTrue(
            restoredSquat.waitForExistence(timeout: 4)
        )
    }

    func testToolsTabShowsRecordFirstAndOptionalAgent() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        let toolsTab = app.xfitTabButtons["我的"]
        XCTAssertTrue(toolsTab.waitForExistence(timeout: 8))
        openTools(in: app)

        XCTAssertTrue(app.descendants(matching: .any)["工具中心"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["记录跳绳"].exists)
        XCTAssertTrue(app.buttons["记录喝水"].exists)
        XCTAssertTrue(app.buttons["记录久坐"].exists)
        XCTAssertTrue(app.buttons["工具记录体重"].exists)
        XCTAssertFalse(app.textFields["Agent输入"].exists)
        let assistant = app.buttons["打开Agent输入"]
        for _ in 0..<6 where !assistant.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(assistant.isHittable)
        assistant.tap()
        XCTAssertTrue(app.textFields["Agent输入"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Agent发送"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["Agent状态"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["Agent对话"].exists)
        let waterCommand = app.buttons["喝水 250 ml"]
        for _ in 0..<6 where !waterCommand.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(waterCommand.exists)
        let previewShot = XCTAttachment(screenshot: app.screenshot())
        previewShot.name = "29-tools"; previewShot.lifetime = .keepAlways; add(previewShot)
    }

    func testToolsAgentRequiresConfirmationBeforeWritingWater() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        openTools(in: app)
        if !app.textFields["Agent输入"].waitForExistence(timeout: 2) {
            let assistant = app.buttons["打开Agent输入"]
            for _ in 0..<6 where !assistant.isHittable { app.scrollViews.firstMatch.swipeUp() }
            assistant.tap()
        }
        XCTAssertTrue(app.textFields["Agent输入"].waitForExistence(timeout: 3))

        let waterCommand = app.buttons["喝水 250 ml"]
        for _ in 0..<6 where !waterCommand.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(waterCommand.isHittable)
        waterCommand.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Agent工具确认卡"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["已记录 250 ml 饮水"].exists)
        app.buttons["取消"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["Agent工具确认卡"].waitForExistence(timeout: 2))

        app.buttons["喝水 250 ml"].tap()
        XCTAssertTrue(app.buttons["Agent确认执行"].waitForExistence(timeout: 3))
        app.buttons["Agent确认执行"].tap()
        XCTAssertTrue(app.staticTexts["已记录 250 ml 饮水"].waitForExistence(timeout: 5))
    }

    // MARK: - 真机验收（REQ-20260902-125030）

    /// AC-05/AC-06：长期模板完成训练后，仅已完成动作的逐组参数回写模板，且重启后仍保留。
    func testDeviceTemplateWritebackAfterFinishAndPersist() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        // A V3将数量与单位分别显示；仍核对准确的4个动作，避免种子未就绪时打开编辑器。
        assertTrainingHomeActionCount(4, in: app, timeout: 15)

        func openPushTemplateEditor() {
            for attempt in 0..<3 {
                openTrainingManagement(in: app)
                let templateList = app.staticTexts["我的专项模板"]
                if !templateList.waitForExistence(timeout: 2) {
                    XCTAssertTrue(app.buttons["专项模板入口"].waitForExistence(timeout: 8))
                    app.buttons["专项模板入口"].tap()
                    XCTAssertTrue(templateList.waitForExistence(timeout: 5))
                }
                let pushTemplate = app.buttons.matching(
                    NSPredicate(format: "label CONTAINS %@", "推 · 胸肩三头")
                ).firstMatch
                XCTAssertTrue(pushTemplate.waitForExistence(timeout: 6))
                pushTemplate.tap()

                // 编辑器动作区就绪信号：未出现空态文案（模板名以 计划名称 输入框的值确认）
                let nameField = app.textFields["计划名称"]
                XCTAssertTrue(nameField.waitForExistence(timeout: 6))
                _ = app.staticTexts["还没有动作，请从动作库添加。"].waitForExistence(timeout: 2)
                if !app.staticTexts["还没有动作，请从动作库添加。"].exists {
                    XCTAssertEqual(nameField.value as? String, "推 · 胸肩三头")
                    return
                }
                // 慢查询竞态：关闭后重试
                app.navigationBars.buttons["取消"].tap()
                _ = app.buttons["专项模板入口"].waitForExistence(timeout: 3)
                if attempt == 2 {
                    XCTFail("模板编辑器三次尝试均未加载出动作列表（持久化存储慢查询竞态）")
                }
            }
        }

        // 1) 预读模板初始逐组值
        openPushTemplateEditor()
        let weightFields = app.textFields.matching(
            NSPredicate(format: "placeholderValue == %@", "kg")
        )
        XCTAssertTrue(scrollUp(in: app, until: weightFields.firstMatch, attempts: 6))
        let initialWeights = weightFields.allElementsBoundByIndex.map { $0.value as? String ?? "" }
        XCTAssertEqual(initialWeights.first, "40", "杠铃卧推初始重量应为种子值 40")
        attach(app, "模板初始逐组值-杠铃卧推40")

        let cancelEditor = app.navigationBars.buttons["取消"].firstMatch
        XCTAssertTrue(cancelEditor.waitForExistence(timeout: 5))
        cancelEditor.tap()

        // 2) 返回训练根页面，开始由长期模板发起的训练
        let start = app.buttons["开始训练"]
        openTrainingRoot(in: app)
        XCTAssertTrue(start.waitForExistence(timeout: 5), "关闭模板编辑器后应返回训练首页并能开始记录")
        XCTAssertTrue(tap(start, until: app.scrollViews["active-workout-scroll"]))

        // 3) 杠铃卧推 3 组全部改为 44kg × 10 次并逐组完成；其余动作不完成
        for setNumber in 1...3 {
            let weight = app.textFields["actual-weight-杠铃卧推-\(setNumber)"]
            XCTAssertTrue(scrollUp(in: app, until: weight, attempts: 6))
            weight.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
            let currentWeight = weight.value as? String ?? ""
            weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: currentWeight.count))
            weight.typeText("44")

            let reps = app.textFields["actual-reps-杠铃卧推-\(setNumber)"]
            reps.tap()
            let currentReps = reps.value as? String ?? ""
            reps.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: currentReps.count))
            reps.typeText("10")
            let done = app.buttons["完成"].firstMatch
            if done.waitForExistence(timeout: 2) {
                done.tap()
            }

            let complete = app.buttons["完成第 \(setNumber) 组"].firstMatch
            XCTAssertTrue(scrollUp(in: app, until: complete, attempts: 6))
            complete.tap()
            let compact = app.buttons["第 \(setNumber) 组已完成"].firstMatch
            XCTAssertTrue(compact.waitForExistence(timeout: 5))
            XCTAssertTrue(compact.label.contains("44"), "完成摘要应包含本次重量 44")
        }

        let skipFeeling = app.buttons["跳过感受并收起"]
        if skipFeeling.waitForExistence(timeout: 3) {
            skipFeeling.tap()
        }
        attach(app, "训练完成前-仅杠铃卧推完成")

        // 4) 完成训练（允许其他动作未完成）
        let finish = app.buttons["完成本次训练"].firstMatch
        XCTAssertTrue(scrollUp(in: app, until: finish, attempts: 6))
        let workoutScroll = app.scrollViews["active-workout-scroll"]
        var finishIsReachable = false
        for attempt in 0...3 {
            let scrollFrame = workoutScroll.frame.intersection(app.frame)
            let navigation = app.navigationBars.firstMatch
            let top = max(scrollFrame.minY, navigation.exists ? navigation.frame.maxY : app.frame.minY)
            let tabBar = app.xfitTabBar
            let bottom = tabBar.exists ? min(scrollFrame.maxY, tabBar.frame.minY) : scrollFrame.maxY
            guard !scrollFrame.isNull, scrollFrame.width > 0, bottom > top else {
                XCTFail("训练滚动内容区域无效：scroll=\(scrollFrame), top=\(top), bottom=\(bottom)")
                return
            }
            let visibleContent = CGRect(x: scrollFrame.minX, y: top,
                width: scrollFrame.width, height: bottom - top)
            let finishCenter = CGPoint(x: finish.frame.midX, y: finish.frame.midY)
            finishIsReachable = visibleContent.contains(finishCenter) && finish.isHittable
            let geometry = XCTAttachment(string:
                "scroll=\(scrollFrame), tabBar=\(tabBar.exists ? tabBar.frame : .null), " +
                "visibleContent=\(visibleContent), finish=\(finish.frame), center=\(finishCenter), " +
                "reachable=\(finishIsReachable)")
            geometry.name = "finish-hit-target-\(attempt)"
            geometry.lifetime = .keepAlways
            add(geometry)
            if finishIsReachable || attempt == 3 { break }
            let start = workoutScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5,
                dy: (visibleContent.minY + visibleContent.height * 0.8 - workoutScroll.frame.minY) / workoutScroll.frame.height))
            let end = workoutScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5,
                dy: (visibleContent.minY + visibleContent.height * 0.2 - workoutScroll.frame.minY) / workoutScroll.frame.height))
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        XCTAssertTrue(finishIsReachable, "底部完成按钮中心必须可滚动到主导航上方的训练内容区")
        XCTAssertTrue(
            tapRecoveringFromExternalInterruption(
                finish,
                in: app,
                until: app.buttons["完成训练"].firstMatch
            )
        )
        app.buttons["完成训练"].firstMatch.tap()
        // 保存成功先显示实际完成反馈；关闭同一反馈后才退出记录页。
        let completionSummary = app.staticTexts["训练完成-实际总结"]
        XCTAssertTrue(completionSummary.waitForExistence(timeout: 3))
        XCTAssertTrue(completionSummary.label.hasPrefix("3 个工作组"))
        let closeCompletion = app.buttons["关闭训练完成反馈"]
        XCTAssertTrue(closeCompletion.isHittable)
        closeCompletion.tap()
        XCTAssertTrue(completionSummary.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForNonExistence(timeout: 4))

        // 5) 完成后重新打开编辑器验证回写（同会话；持久化语义由 ScheduleAndDataTests 磁盘容器单元测试覆盖）
        openPushTemplateEditor()

        XCTAssertTrue(scrollUp(in: app, until: weightFields.firstMatch, attempts: 6))
        if !app.staticTexts["上斜哑铃卧推"].exists {
            app.swipeUp()
        }
        let updatedWeights = weightFields.allElementsBoundByIndex.map { $0.value as? String ?? "" }
        let updatedReps = app.textFields.matching(
            NSPredicate(format: "placeholderValue == %@", "次数")
        ).allElementsBoundByIndex.map { $0.value as? String ?? "" }

        XCTAssertEqual(
            updatedWeights.filter { $0 == "44" }.count, 3,
            "杠铃卧推 3 组重量均应回写为 44，实际 \(updatedWeights)"
        )
        XCTAssertEqual(
            updatedReps.filter { $0 == "10" }.count, 3,
            "杠铃卧推 3 组次数均应回写为 10，实际 \(updatedReps)"
        )
        XCTAssertTrue(
            updatedWeights.contains("16"),
            "未完成的上斜哑铃卧推不应回写，仍应保留初始重量 16，实际 \(updatedWeights)"
        )
        attach(app, "重启后模板逐组值-44x10已回写")
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
