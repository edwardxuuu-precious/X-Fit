import XCTest

final class WorkoutExerciseOrderUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testExerciseExplanationKeepsUnfinishedWorkoutInput() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-杠铃卧推-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 8)); weight.tap()
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 16) + "27.5")
        let details = app.buttons["active-exercise-details-杠铃卧推"]
        reveal(details, in: app); XCTAssertTrue(details.exists); details.tap()
        let explanation = app.buttons["动作说明与演示"]
        reveal(explanation, in: app); explanation.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].waitForExistence(timeout: 5))
        app.navigationBars["动作说明"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["动作详情"].waitForExistence(timeout: 5))
        reveal(explanation, in: app); explanation.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].waitForExistence(timeout: 5))
        let candidate = app.buttons["动作说明候选-0025"]
        reveal(candidate, in: app); XCTAssertTrue(candidate.exists); candidate.tap()
        XCTAssertTrue(app.staticTexts["动作说明中文名"].waitForExistence(timeout: 5))
        let play = app.buttons["播放动作演示"]
        reveal(play, in: app); XCTAssertTrue(play.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Goulart")).firstMatch.exists)
        play.tap()
        let ready = app.staticTexts["动作演示已就绪"]
        let unavailable = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "视频暂时无法播放")).firstMatch
        for _ in 0..<3 {
            if ready.exists || unavailable.exists { break }
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let from = origin.withOffset(CGVector(dx: app.frame.minX + 8, dy: app.frame.midY + 60))
            let to = origin.withOffset(CGVector(dx: app.frame.minX + 8, dy: app.frame.midY - 60))
            from.press(forDuration: 0.01, thenDragTo: to)
        }
        let playbackResult = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true"), object: ready)
        if XCTWaiter.wait(for: [playbackResult], timeout: 22) != .completed {
            XCTAssertTrue(unavailable.exists, "网络不可用时应显示文字保底及重试，而不是一直空白")
        }
        app.buttons["完成"].firstMatch.tap()
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertTrue((weight.value as? String ?? "").contains("27.5"))
        XCTAssertFalse(app.buttons["第 1 组已完成"].exists)
    }

    func testInstructionsAreCollapsedAndFullOriginalIsReachableAtLargestType() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-long-exercise-notes",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        XCTAssertTrue(app.textFields["actual-weight-杠铃卧推-1"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["训练口径-杠铃卧推"].exists)
        XCTAssertFalse(app.staticTexts["训练条件-杠铃卧推"].exists)
        XCTAssertFalse(app.staticTexts["训练说明全文-杠铃卧推"].exists)
        let detail = app.buttons["active-exercise-details-杠铃卧推"]
        reveal(detail, in: app); detail.tap()
        let provenance = app.buttons["动作原始记录-杠铃卧推"]
        reveal(provenance, in: app); provenance.tap()
        let original = app.staticTexts["训练说明全文-杠铃卧推"]
        reveal(original, in: app)
        XCTAssertTrue(original.label.contains("最后一条：左肘疼痛逐组增加时停止该动作"))
        XCTAssertTrue(app.descendants(matching: .any)["训练口径-杠铃卧推"].firstMatch.exists)
        app.buttons["关闭动作详情"].tap()
        XCTAssertTrue(app.scrollViews["workout-exercise-details-scroll"].waitForNonExistence(timeout: 5))
    }

    func testArrowSortingPersistsAndKeepsCompletedActualAndExpandedExercise() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-杠铃卧推-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 8)); weight.tap()
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 16) + "27.5")
        app.buttons["完成"].firstMatch.tap()
        app.buttons["完成第 1 组"].firstMatch.tap()
        let completed = app.buttons["第 1 组已完成"].firstMatch
        XCTAssertTrue(completed.label.contains("27.5"))
        openOrderFromAdjustment(in: app)
        let position = app.staticTexts["排序位置-杠铃卧推"]
        XCTAssertTrue(position.waitForExistence(timeout: 5)); XCTAssertEqual(position.label, "第 1 个动作")
        let down = app.buttons["下移动作-杠铃卧推"]
        XCTAssertTrue(down.isEnabled); down.tap()
        XCTAssertEqual(position.label, "第 2 个动作")
        closeOrderToWorkout(in: app)
        XCTAssertTrue(app.staticTexts["展开动作标题-杠铃卧推"].waitForExistence(timeout: 5))
        XCTAssertTrue(completed.label.contains("27.5"))
        openOrderFromAdjustment(in: app)
        XCTAssertTrue(position.waitForExistence(timeout: 5)); XCTAssertEqual(position.label, "第 2 个动作")
        app.buttons["上移动作-杠铃卧推"].tap()
        XCTAssertEqual(position.label, "第 1 个动作")
        closeOrderToWorkout(in: app)
        XCTAssertTrue(completed.label.contains("27.5"))
    }

    func testNativeDragChangesOnlyCurrentExerciseOrder() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        XCTAssertTrue(app.xfitWorkoutAction("调整今日菜单").waitForExistence(timeout: 8)); app.xfitWorkoutAction("调整今日菜单").tap()
        let position = app.staticTexts["排序位置-杠铃卧推"]
        XCTAssertTrue(position.waitForExistence(timeout: 5))
        XCTAssertEqual(position.label, "第 1 个动作")
        // Section headers are cells too. Target the real exercise row and UIKit's
        // reorder handle; dragging the header instead dismisses the sheet.
        let first = app.cells.containing(.staticText, identifier: "排序位置-杠铃卧推").firstMatch
        let second = app.cells.containing(.staticText, identifier: "排序位置-上斜哑铃卧推").firstMatch
        XCTAssertTrue(first.exists && second.exists)
        let handle = first.buttons.matching(NSPredicate(
            format: "label CONTAINS[c] %@ OR label CONTAINS %@", "Reorder", "重新排序"
        )).firstMatch
        XCTAssertTrue(handle.waitForExistence(timeout: 5)); XCTAssertTrue(handle.isHittable)
        handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.6, thenDragTo: second.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.9)))
        XCTAssertTrue(app.navigationBars["动作顺序"].exists, "Native row dragging must keep the sorting sheet open")
        XCTAssertEqual(position.label, "第 2 个动作")
        app.buttons["完成动作排序"].tap()
        XCTAssertTrue(app.staticTexts["展开动作标题-杠铃卧推"].waitForExistence(timeout: 5))
    }

    func testSortingRestoresEditingFieldWithoutCompletingSet() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-杠铃卧推-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 8)); weight.tap()
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 16) + "27.5")
        openOrderFromAdjustment(in: app)
        let down = app.buttons["下移动作-杠铃卧推"]
        XCTAssertTrue(down.waitForExistence(timeout: 5)); down.tap()
        closeOrderToWorkout(in: app)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        // Do not tap the field again: typing must resume the same input/selection.
        weight.typeText("5")
        XCTAssertEqual(weight.value as? String, "27.55")
        XCTAssertEqual(app.buttons["完成第 1 组"].firstMatch.value as? String, "未完成")
        XCTAssertTrue(app.staticTexts["展开动作标题-杠铃卧推"].exists)
    }

    private func openOrderFromAdjustment(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let adjust = app.buttons["active-workout-adjust-exercises"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 5), file: file, line: line)
        adjust.tap()
        let order = app.buttons["active-adjust-order"]
        XCTAssertTrue(order.waitForExistence(timeout: 5), "调整动作应提供直接调序入口", file: file, line: line)
        order.tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForExistence(timeout: 5), file: file, line: line)
    }

    private func closeOrderToWorkout(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.buttons["完成动作排序"].tap()
        let done = app.buttons["active-adjust-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), file: file, line: line)
        done.tap()
    }

    func testDirectExerciseAdjustmentAddsAndRemovesDuringTraining() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent", "--ui-testing-reset-store"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()

        let open = app.buttons["active-workout-adjust-exercises"]
        XCTAssertTrue(open.waitForExistence(timeout: 8))
        let complete = app.buttons["完成第 1 组"].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        complete.tap()
        let completed = app.buttons["第 1 组已完成"].firstMatch
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        let completedRecord = completed.label
        XCTAssertTrue(app.staticTexts["1/12 组"].exists)
        attachWorkoutPreview(app, name: "active-exercise-entry")

        open.tap()
        let done = app.buttons["active-adjust-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        let remove = app.buttons["active-adjust-remove-上斜哑铃卧推"]
        XCTAssertTrue(remove.isHittable)
        let protected = app.buttons["active-adjust-remove-杠铃卧推"]
        XCTAssertTrue(!protected.exists || !protected.isEnabled)
        attachWorkoutPreview(app, name: "active-exercise-adjustment")

        remove.tap()
        let confirm = app.buttons["确认移除"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        attachWorkoutPreview(app, name: "active-exercise-removal-confirmation")
        app.buttons["取消"].tap()
        XCTAssertTrue(remove.isHittable)
        remove.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(app.staticTexts["1/9 组"].waitForExistence(timeout: 5))
        XCTAssertEqual(completed.label, completedRecord)

        open.tap()
        let add = app.buttons["active-adjust-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("高位下拉")
        let result = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "exercise-picker-option-", "高位下拉"
        )).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        XCTAssertTrue(app.navigationBars["本次设置"].waitForExistence(timeout: 5))
        let stepper = app.steppers.matching(NSPredicate(format: "label BEGINSWITH %@", "组数：")).firstMatch
        XCTAssertTrue(stepper.waitForExistence(timeout: 5))
        let addedSets = try XCTUnwrap(Int(stepper.label.replacingOccurrences(of: "组数：", with: "")))
        app.buttons["使用上次设置"].tap()
        let added = app.buttons["active-adjust-remove-高位下拉"]
        XCTAssertTrue(added.waitForExistence(timeout: 5))
        done.tap()
        let updatedCount = app.staticTexts["1/\(9 + addedSets) 组"]
        XCTAssertTrue(updatedCount.waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent"]
        app.launch()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 15))
        resume.tap()
        XCTAssertTrue(updatedCount.waitForExistence(timeout: 8))
        XCTAssertTrue(completed.exists)
        XCTAssertEqual(completed.label, completedRecord)
        open.tap()
        XCTAssertTrue(added.waitForExistence(timeout: 5))
        XCTAssertFalse(remove.exists)
    }

    private func attachWorkoutPreview(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let detailsScroll = app.scrollViews["workout-exercise-details-scroll"].firstMatch
        let explanationBar = app.navigationBars["动作说明"]
        let inExplanation = explanationBar.exists
        let inDetails = !inExplanation && detailsScroll.exists
        let scroll: XCUIElement
        if inExplanation {
            scroll = app.collectionViews.firstMatch.exists ? app.collectionViews.firstMatch : app.tables.firstMatch
        } else {
            scroll = inDetails ? detailsScroll : app.scrollViews["active-workout-scroll"].firstMatch
        }
        XCTAssertTrue(scroll.exists)
        for _ in 0..<18 {
            let bar = inExplanation ? explanationBar : (inDetails ? app.navigationBars["动作详情"] : app.navigationBars.firstMatch)
            let top = max(scroll.frame.minY, bar.frame.maxY) + 8
            let navigation = app.otherElements["主导航"]
            let bottom = min(scroll.frame.maxY, !inDetails && !inExplanation && navigation.exists ? navigation.frame.minY : app.frame.maxY) - (inExplanation ? 0 : 8)
            let visible = CGRect(x: scroll.frame.minX, y: top, width: scroll.frame.width, height: bottom - top)
            var needsDown = false
            if element.exists {
                let frame = element.frame
                // Long, noninteractive original text is read by scrolling to its
                // final line, not by asking XCTest to tap its offscreen center.
                let longText = frame.height > visible.height
                if longText {
                    let tail = CGRect(x: frame.minX, y: frame.maxY - 44, width: frame.width, height: 44)
                    if tail.intersection(visible).height >= 44 { return }
                    needsDown = tail.minY < top
                } else {
                    let readable = element.elementType == .staticText || element.elementType == .other || element.isHittable
                    if readable && visible.contains(frame) { return }
                    needsDown = frame.minY < top
                }
            }
            let halfStep = min(CGFloat(90), visible.height * 0.2)
            let center = visible.midY
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: visible.midX, dy: center + (needsDown ? -halfStep : halfStep)))
            let end = origin.withOffset(CGVector(dx: visible.midX, dy: center + (needsDown ? halfStep : -halfStep)))
            start.press(forDuration: 0.01, thenDragTo: end)
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "unreachable-workout-content"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        XCTFail("训练内容未滚动到导航栏与底栏之间的可读区域：\(element)")
    }
}
