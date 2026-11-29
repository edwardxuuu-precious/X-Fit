import XCTest

final class EditableTrainingPlanUITests: XCTestCase {
    private let bike = "EBAE7A90-2026-4118-8000-000000000001"
    private let elliptical = "EBAE7A90-2026-4118-8000-000000000002"

    override func setUpWithError() throws { continueAfterFailure = false }

    func testCardioReplacementRecordsTheNewProject() { replaceCardio(large: false) }
    func testCardioReplacementAtLargestTextSize() { replaceCardio(large: true) }
    func testStrengthReplacementUsesOriginalSetCountAndReadsBackExplicitChange() { replaceStrength(large: false) }
    func testStrengthReplacementAndConfirmationAtLargestTextSize() { replaceStrength(large: true) }

    private func replaceStrength(large: Bool) {
        let app = launch(large: large, replacementSets: true)
        let size = large ? "large" : "normal"
        let highClean = "5F2651A1-C333-4FC9-997B-22A507733072"
        let original = "78395A64-B293-4E9C-91BA-69A127F9DCAF"
        let saved = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-查看计划")).firstMatch
        reveal(saved, in: app)
        saved.tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
        let hackSquat = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "计划-动作-", "哈克深蹲")).firstMatch
        reveal(hackSquat, in: app)
        hackSquat.tap()
        reveal(app.staticTexts["计划-次数-哈克深蹲-1"], in: app)
        screenshot("01-view-strength-plan-\(size)", app: app)

        let edit = app.buttons["计划-编辑"]
        for _ in 0..<5 where !edit.isHittable { app.swipeDown() }
        reveal(edit, in: app)
        edit.tap()
        let replace = app.buttons["计划编辑-替换-" + original]
        reveal(replace, in: app)
        replace.tap()
        let search = app.searchFields["exercise-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("高翻")
        let choice = app.buttons["exercise-picker-option-" + highClean]
        reveal(choice, in: app)
        choice.tap()
        let setup = app.buttons["使用上次设置"]
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        let groupCount = app.steppers["组数：4"]
        XCTAssertTrue(groupCount.waitForExistence(timeout: 5))
        setup.tap()

        let row = app.buttons["计划编辑-动作-" + highClean]
        reveal(row, in: app)
        XCTAssertTrue(row.label.contains("4 组"), row.label)
        let source = app.staticTexts["计划编辑-历史参考-" + highClean]
        XCTAssertTrue(source.label.contains("2026-11-13"))
        if row.value as? String == "已收起" { row.tap() }
        reveal(app.staticTexts["计划编辑-次数-高翻-1"], in: app)
        XCTAssertFalse(app.staticTexts["计划编辑-次数-高翻-5"].exists)
        screenshot("02-edit-strength-plan-\(size)", app: app)

        let preview = app.buttons["计划编辑-预览"]
        XCTAssertTrue(preview.isHittable)
        preview.tap()
        XCTAssertTrue(app.staticTexts["计划确认-变更摘要"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["计划确认-历史参考-" + highClean].label.contains("2026-11-13"))
        screenshot("03-confirm-strength-plan-\(size)", app: app)
        let fullPlan = app.buttons["计划确认-完整计划"]
        XCTAssertEqual(fullPlan.value as? String, "已收起")
        let review = app.scrollViews["计划确认-正文"]
        reveal(fullPlan, inside: review)
        fullPlan.tap()
        XCTAssertEqual(fullPlan.value as? String, "已展开")
        let confirmRow = app.buttons["计划确认-动作-" + highClean]
        reveal(confirmRow, inside: review)
        confirmRow.tap()
        reveal(app.staticTexts["计划确认-次数-高翻-1"], inside: review)
        XCTAssertFalse(app.staticTexts["计划确认-次数-高翻-5"].exists)
        screenshot("04-confirm-strength-set-details-\(size)", app: app)
        app.buttons["计划编辑-返回编辑"].tap()
        reveal(row, in: app)
        XCTAssertTrue(row.label.contains("4 组"), row.label)

        let change = app.buttons["计划编辑-逐组目标-" + highClean]
        if row.value as? String == "已收起" { row.tap() }
        reveal(change, in: app)
        change.tap()
        let increase = groupCount.buttons["Increment"]
        for _ in 0..<10 {
            let top = app.navigationBars["本次设置"].frame.maxY
            if increase.isHittable && increase.frame.minY >= top
                && increase.frame.maxY < setup.frame.minY - 8 { break }
            if increase.frame.minY < top { app.swipeDown() }
            else { app.swipeUp() }
        }
        XCTAssertTrue(increase.isHittable)
        increase.tap()
        XCTAssertTrue(app.steppers["组数：5"].waitForExistence(timeout: 5))
        setup.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        preview.tap()
        app.buttons["计划编辑-确认保存"].tap()
        XCTAssertTrue(app.staticTexts["计划-保存结果"].waitForExistence(timeout: 5))
        let savedClean = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "计划-动作-", "高翻")).firstMatch
        reveal(savedClean, in: app)
        XCTAssertTrue(savedClean.label.contains("5 组"), savedClean.label)
        savedClean.tap()
        reveal(app.staticTexts["计划-次数-高翻-5"], in: app)
    }

    func testConvertsCardioPlanToRopeAndReopensIt() {
        let app = launch()
        openBike(in: app)
        app.buttons["计划-编辑"].tap()
        let type = app.descendants(matching: .any)["计划编辑-训练类型"]
        reveal(type, in: app)
        type.tap()
        app.buttons["跳绳"].tap()
        let count = app.textFields["跳绳菜单-计划次数"]
        reveal(count, in: app)
        count.tap()
        count.typeText("420")
        app.buttons["跳绳菜单-收起键盘"].tap()
        let preview = app.buttons["计划编辑-预览"]
        reveal(preview, in: app)
        preview.tap()
        XCTAssertTrue(app.staticTexts["420 次"].waitForExistence(timeout: 5))
        app.buttons["计划编辑-确认保存"].tap()
        let result = app.staticTexts["计划-保存结果"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["计划-标题"].label, "跳绳")
        let action = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "计划-动作-")).firstMatch
        XCTAssertTrue(action.label.contains("跳绳"))
        app.navigationBars["查看计划"].buttons.firstMatch.tap()
        XCTAssertFalse(app.buttons["训练-查看计划-" + bike].exists)
        XCTAssertTrue(app.staticTexts["跳绳同日计划"].exists)
    }

    func testSwapsTheTwoSelectedPlansAndKeepsSameDayRope() { swapPlans(large: false) }

    func testSwapsTheTwoSelectedPlansAtLargestTextSize() { swapPlans(large: true) }

    func testSwapBackRestoresScrolledCandidateAndPreviewCancelDoesNotSave() {
        let app = launch(swapDesign: true)
        openBike(in: app)
        openSwap(in: app)

        let late = app.buttons["计划互换-候选-EBAE7A90-2026-4118-8000-000000000012"]
        XCTAssertFalse(late.isHittable)
        reveal(late, in: app)
        let candidateY = late.frame.midY
        late.tap()
        XCTAssertTrue(app.scrollViews["计划互换-预览"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["计划互换-第一天-换入"].label, "恢复骑行 · 35 分钟")
        app.navigationBars["互换预览"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["选日期"].waitForExistence(timeout: 5))
        XCTAssertTrue(late.isHittable)
        XCTAssertEqual(late.frame.midY, candidateY, accuracy: 8)
        XCTAssertFalse(app.buttons["计划互换-确认"].exists)

        late.tap()
        let cancel = app.buttons["计划互换-取消"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["计划-标题"].label, "固定单车连续骑行")
        XCTAssertFalse(app.staticTexts["计划-保存结果"].exists)
        app.navigationBars["查看计划"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["训练-查看计划-" + bike].exists)
        XCTAssertTrue(app.staticTexts["跳绳同日计划"].exists)
    }

    private func swapPlans(large: Bool) {
        let app = launch(large: large, swapDesign: true)
        openBike(in: app)
        openSwap(in: app)

        let selectionBar = app.navigationBars["选日期"]
        let reviewBar = app.navigationBars["互换预览"]
        let candidate = app.buttons["计划互换-候选-" + elliptical]
        let confirm = app.buttons["计划互换-确认"]
        let result = app.staticTexts["计划-保存结果"]
        let size = large ? "large" : "normal"

        XCTAssertTrue(app.staticTexts["当前课次"].exists)
        let sourceDate = app.staticTexts["计划互换-当前日期"].label
        reveal(candidate, in: app)
        let candidateDate = String(candidate.label.split(separator: "，").last ?? "")
        XCTAssertNotEqual(sourceDate, candidateDate)
        XCTAssertGreaterThanOrEqual(candidate.frame.height, 44)
        XCTAssertFalse(confirm.exists)
        screenshot("01-swap-a-select-date-\(size)", app: app)

        candidate.tap()
        XCTAssertTrue(reviewBar.waitForExistence(timeout: 5))
        let review = app.scrollViews["计划互换-预览"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["计划互换-第一天-日期"].label, sourceDate)
        XCTAssertEqual(app.staticTexts["计划互换-第一天-原课次"].label, "固定单车连续骑行")
        XCTAssertEqual(app.staticTexts["计划互换-第一天-换入"].label, "椭圆机连续训练")
        let lastIncoming = app.staticTexts["计划互换-第二天-换入"]
        if large {
            screenshot("02-swap-a-confirm-large-top", app: app)
            for _ in 0..<6 {
                if lastIncoming.isHittable && confirm.isHittable { break }
                review.swipeUp()
            }
        }
        XCTAssertEqual(app.staticTexts["计划互换-第二天-日期"].label, candidateDate)
        XCTAssertEqual(app.staticTexts["计划互换-第二天-原课次"].label, "椭圆机连续训练")
        XCTAssertEqual(lastIncoming.label, "固定单车连续骑行")
        XCTAssertTrue(lastIncoming.isHittable)
        XCTAssertTrue(confirm.isHittable)
        XCTAssertLessThanOrEqual(lastIncoming.frame.maxY, confirm.frame.minY)
        screenshot("02-swap-a-confirm-\(size)", app: app)

        reviewBar.buttons.firstMatch.tap()
        XCTAssertTrue(selectionBar.waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.exists)
        app.buttons["计划互换-取消"].tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
        XCTAssertFalse(result.exists)
        XCTAssertEqual(app.staticTexts["计划-标题"].label, "固定单车连续骑行")

        openSwap(in: app)
        reveal(candidate, in: app)
        candidate.tap()
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        reveal(confirm, in: app)
        confirm.tap()
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "已互换两天计划")
        app.navigationBars["查看计划"].buttons.firstMatch.tap()
        let otherPlan = app.buttons["训练-查看计划-" + elliptical]
        XCTAssertTrue(otherPlan.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["跳绳同日计划"].exists)
        XCTAssertFalse(app.buttons["训练-查看计划-" + bike].exists)
    }

    private func openSwap(in app: XCUIApplication) {
        let more = app.buttons["计划-更多"]
        reveal(more, in: app)
        more.tap()
        app.buttons["互换两天"].tap()
        XCTAssertTrue(app.navigationBars["选日期"].waitForExistence(timeout: 5))
    }

    func testPendingStrengthOrderCanBeCancelledAndSavedBeforeStarting() {
        let app = launch(strengthOrder: true)
        openStrengthPlan(in: app)
        openExerciseOrder(in: app)

        let rowPosition = app.staticTexts["排序位置-验证划船"]
        XCTAssertEqual(rowPosition.label, "第 2 个动作")
        app.buttons["上移动作-验证划船"].tap()
        XCTAssertEqual(rowPosition.label, "第 1 个动作")
        app.navigationBars["动作顺序"].buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
        XCTAssertTrue(strengthPlanRows(in: app).firstMatch.label.contains("验证卧推"))

        openExerciseOrder(in: app)
        XCTAssertEqual(rowPosition.label, "第 2 个动作")
        app.buttons["上移动作-验证划船"].tap()
        screenshot("待练计划调整动作顺序", app: app)
        let preview = app.buttons["计划编辑-预览"]
        reveal(preview, in: app)
        preview.tap()
        XCTAssertEqual(rowPosition.label, "第 1 个动作")
        XCTAssertFalse(app.buttons["上移动作-验证划船"].exists)
        let save = app.buttons["计划编辑-确认保存"]
        reveal(save, in: app)
        save.tap()
        XCTAssertTrue(app.staticTexts["计划-保存结果"].waitForExistence(timeout: 5))
        XCTAssertTrue(strengthPlanRows(in: app).firstMatch.label.contains("验证划船"))

        app.navigationBars["查看计划"].buttons.firstMatch.tap()
        openStrengthPlan(in: app)
        XCTAssertTrue(strengthPlanRows(in: app).firstMatch.label.contains("验证划船"))
        app.navigationBars["查看计划"].buttons.firstMatch.tap()
        let start = app.buttons["开始训练"]
        reveal(start, in: app)
        start.tap()
        let weight = app.textFields["actual-weight-验证划船-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 8))
        XCTAssertEqual((weight.value as? String).flatMap(Double.init), 25)
        XCTAssertEqual((app.textFields["actual-reps-验证划船-1"].value as? String).flatMap(Int.init), 10)
    }

    func testStartedStrengthOrderMovesOnlyUntouchedActionsAndKeepsSavedPlan() {
        let app = launch(active: true, strengthOrder: true)
        openStrengthPlan(in: app)
        openExerciseOrder(in: app)

        let lockedPosition = app.staticTexts["排序位置-验证卧推"]
        let rowPosition = app.staticTexts["排序位置-验证划船"]
        let curlPosition = app.staticTexts["排序位置-验证弯举"]
        let save = app.buttons["remaining-plan-save"]
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "排序锁定-验证卧推").firstMatch.exists)
        XCTAssertFalse(app.buttons["下移动作-验证卧推"].exists)
        XCTAssertEqual(lockedPosition.label, "第 1 个动作")
        XCTAssertEqual(rowPosition.label, "第 2 个动作")
        XCTAssertFalse(save.isEnabled)
        app.buttons["下移动作-验证划船"].tap()
        XCTAssertEqual(lockedPosition.label, "第 1 个动作")
        XCTAssertEqual(curlPosition.label, "第 2 个动作")
        XCTAssertEqual(rowPosition.label, "第 3 个动作")
        screenshot("进行中计划调整动作顺序", app: app)
        save.tap()
        XCTAssertTrue(app.staticTexts["计划-保存结果"].waitForExistence(timeout: 5))
        XCTAssertTrue(strengthPlanRows(in: app).element(boundBy: 1).label.contains("验证划船"))

        openExerciseOrder(in: app)
        XCTAssertEqual(rowPosition.label, "第 3 个动作")
        app.navigationBars["动作顺序"].buttons["取消"].tap()
        app.navigationBars["查看计划"].buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        reveal(resume, in: app)
        resume.tap()
        let manualWeight = app.textFields["actual-weight-验证卧推-2"]
        XCTAssertTrue(manualWeight.waitForExistence(timeout: 8))
        XCTAssertEqual(manualWeight.value as? String, "22.5")
        XCTAssertTrue(app.buttons["第 1 组已完成"].firstMatch.exists)
        app.xfitWorkoutAction("调整今日菜单").tap()
        XCTAssertTrue(curlPosition.waitForExistence(timeout: 5))
        XCTAssertEqual(curlPosition.label, "第 2 个动作")
    }

    func testEditsOnlyTheRemainingTargetInsideSavedPlan() {
        let app = launch(active: true)
        openStrengthPlan(in: app)
        openExerciseOrder(in: app)
        XCTAssertTrue(app.staticTexts["remaining-order-unavailable"].exists)
        XCTAssertFalse(app.buttons["remaining-plan-save"].isEnabled)
        app.navigationBars["动作顺序"].buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
        screenshot("力量动作在查看计划中的样式", app: app)
        app.buttons["计划-调整剩余"].tap()
        XCTAssertTrue(app.navigationBars["调整剩余"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: "已锁定").count, 2)
        XCTAssertFalse(app.textFields["remaining-target-reps-1"].exists)
        let reps = app.textFields["remaining-target-reps-3"]
        reveal(reps, in: app)
        reps.tap()
        reps.typeText(XCUIKeyboardKey.delete.rawValue + "12")
        let save = app.buttons["remaining-plan-save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let result = app.staticTexts["计划-保存结果"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "已保存剩余训练调整")
        app.buttons["计划-调整剩余"].tap()
        XCTAssertTrue(reps.waitForExistence(timeout: 5))
        XCTAssertEqual(reps.value as? String, "12")
        XCTAssertEqual(app.staticTexts.matching(identifier: "已锁定").count, 2)
        app.navigationBars["调整剩余"].buttons["取消"].tap()
        app.navigationBars["查看计划"].buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        reveal(resume, in: app)
        resume.tap()
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForExistence(timeout: 10))
        let liveReps = app.textFields["actual-reps-验证卧推-3"]
        XCTAssertTrue(liveReps.waitForExistence(timeout: 5))
        XCTAssertEqual(liveReps.value as? String, "12")
        screenshot("同一力量动作在真实训练中的样式", app: app)
    }

    private func replaceCardio(large: Bool) {
        let app = launch(large: large)
        openBike(in: app)
        XCTAssertFalse(app.buttons["计划-调整顺序"].exists)
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "计划-动作-")).firstMatch
        reveal(row, in: app)
        XCTAssertEqual(row.value as? String, "已收起")
        row.tap()
        XCTAssertEqual(row.value as? String, "已展开")
        XCTAssertGreaterThanOrEqual(row.frame.height, 44)
        screenshot("力量训练样式的有氧计划动作行", app: app)
        let replace = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "计划-替换-")).firstMatch
        reveal(replace, in: app)
        replace.tap()
        let choice = app.buttons["计划编辑-有氧选项-椭圆机连续训练"]
        if !choice.waitForExistence(timeout: 3) {
            let openChoice = app.buttons["计划编辑-有氧项目"]
            reveal(openChoice, in: app)
            openChoice.tap()
        }
        reveal(choice, in: app)
        choice.tap()
        let preview = app.buttons["计划编辑-预览"]
        reveal(preview, in: app)
        preview.tap()
        XCTAssertTrue(app.navigationBars["确认计划"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["40 分钟"].exists)
        let save = app.buttons["计划编辑-确认保存"]
        reveal(save, in: app)
        save.tap()
        XCTAssertTrue(app.staticTexts["计划-标题"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["计划-标题"].label, "椭圆机连续训练")
        app.navigationBars["查看计划"].buttons.firstMatch.tap()
        XCTAssertFalse(app.buttons["训练-查看计划-" + bike].exists)
        let record = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-记录有氧-")).firstMatch
        reveal(record, in: app)
        record.tap()
        XCTAssertTrue(app.navigationBars["记录有氧"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["训练记录-动作"].label.contains("椭圆机连续训练"))
        let minutes = app.textFields["有氧-实际分钟"]
        reveal(minutes, in: app)
        minutes.tap()
        minutes.typeText("40")
        let keyboardDone = app.buttons["有氧-收起键盘"]
        XCTAssertTrue(keyboardDone.waitForExistence(timeout: 5))
        keyboardDone.tap()
        screenshot("平面有氧录入及实际时长", app: app)
        let saveRecord = app.buttons["有氧-保存实际"]
        reveal(saveRecord, in: app)
        saveRecord.tap()
        let recordSummary = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练-查看记录-")).firstMatch
        reveal(recordSummary, in: app)
        recordSummary.tap()
        XCTAssertTrue(app.navigationBars["训练总结"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["椭圆机连续训练"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["有氧-实际摘要"].label.contains("40 分钟"))
    }

    private func launch(active: Bool = false, large: Bool = false, swapDesign: Bool = false,
                        strengthOrder: Bool = false, replacementSets: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-editable-plan"]
        if active { app.launchArguments.append("--ui-testing-editable-plan-active") }
        if strengthOrder { app.launchArguments.append("--ui-testing-strength-order") }
        if replacementSets { app.launchArguments.append("--ui-testing-plan-replacement-sets") }
        if swapDesign { app.launchArguments += ["--ui-testing-swap-design", "--ui-testing-animations"] }
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.scrollViews["训练日期滚动"].waitForExistence(timeout: 20))
        return app
    }

    private func openStrengthPlan(in app: XCUIApplication) {
        let open = app.buttons["训练-查看计划"]
        reveal(open, in: app)
        open.tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
    }

    private func openExerciseOrder(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let order = app.buttons["计划-调整顺序"]
        XCTAssertTrue(order.waitForExistence(timeout: 5), "查看计划应提供直接调序入口", file: file, line: line)
        order.tap()
        XCTAssertTrue(app.navigationBars["动作顺序"].waitForExistence(timeout: 5), file: file, line: line)
    }

    private func strengthPlanRows(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "计划-动作-"))
    }

    private func openBike(in app: XCUIApplication) {
        let open = app.buttons["训练-查看计划-" + bike]
        reveal(open, in: app)
        open.tap()
        XCTAssertTrue(app.navigationBars["查看计划"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["计划-标题"].label, "固定单车连续骑行")
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<12 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable, file: file, line: line)
    }

    private func screenshot(_ title: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func reveal(_ element: XCUIElement, inside scroll: XCUIElement,
                        file: StaticString = #filePath, line: UInt = #line) {
        func canTap() -> Bool {
            guard element.exists, element.isHittable else { return false }
            let frame = element.frame
            return scroll.frame.insetBy(dx: 0, dy: 8).contains(CGPoint(x: frame.midX, y: frame.midY))
        }
        for _ in 0..<10 {
            if canTap() { return }
            let lower = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
            let upper = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.27))
            lower.press(forDuration: 0.05, thenDragTo: upper)
        }
        XCTAssertTrue(canTap(), file: file, line: line)
    }
}
