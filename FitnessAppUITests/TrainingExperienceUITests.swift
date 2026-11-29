import XCTest

final class TrainingExperienceUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testBandResistanceCanDifferBySetAndReopensInHistory() {
        let app = XCUIApplication()
        let arguments = ["--ui-testing", "--ui-testing-persistent", "--ui-testing-band-resistance"]
        app.launchArguments = arguments + ["--ui-testing-reset-store"]
        app.launch()
        defer { app.terminate() }

        let start = app.buttons["开始训练"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        let first = app.textFields["actual-band-resistance-弹力带抗旋转推-1"]
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        reveal(first, in: app)
        first.tap()
        first.typeText("15-25 lb")
        let completeFirst = app.buttons["完成第 1 组"]
        reveal(completeFirst, in: app)
        completeFirst.tap()
        let completedFirst = app.buttons["第 1 组已完成"]
        XCTAssertTrue(completedFirst.label.contains("阻力 15-25 lb"))

        let second = app.textFields["actual-band-resistance-弹力带抗旋转推-2"]
        reveal(second, in: app)
        second.tap()
        second.typeText("10 kg\n")
        app.terminate()
        app.launchArguments = arguments
        app.launch()
        let resume = app.buttons["继续训练"].firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 15))
        resume.tap()
        XCTAssertTrue(second.waitForExistence(timeout: 8))
        XCTAssertEqual(second.value as? String, "10 kg")
        XCTAssertTrue(completedFirst.label.contains("阻力 15-25 lb"))

        for number in 2...3 {
            let complete = app.buttons["完成第 \(number) 组"]
            reveal(complete, in: app)
            complete.tap()
        }
        let skipFeeling = app.buttons["跳过感受并收起"]
        if skipFeeling.exists {
            reveal(skipFeeling, in: app)
            skipFeeling.tap()
        }
        let finish = app.buttons["active-workout-finish"]
        reveal(finish, in: app)
        finish.tap()
        let confirm = app.buttons["完成训练"]
        if confirm.waitForExistence(timeout: 2) { confirm.tap() }
        let close = app.buttons["关闭训练完成反馈"]
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        close.tap()
        let actual = app.descendants(matching: .any)["训练-当天实际"]
        XCTAssertTrue(actual.waitForExistence(timeout: 8))
        let record = actual.buttons.containing(.staticText, identifier: "训练-训练标题").firstMatch
        reveal(record, in: app)
        record.tap()
        XCTAssertTrue(app.buttons["编辑历史"].waitForExistence(timeout: 8))
        let firstHistory = app.staticTexts["history-band-resistance-弹力带抗旋转推-1"]
        let secondHistory = app.staticTexts["history-band-resistance-弹力带抗旋转推-2"]
        XCTAssertTrue(firstHistory.waitForExistence(timeout: 5))
        XCTAssertEqual(firstHistory.label, "阻力 15-25 lb")
        XCTAssertEqual(secondHistory.label, "阻力 10 kg")
        XCTAssertFalse(app.staticTexts["history-band-resistance-弹力带抗旋转推-3"].exists)
        XCTAssertTrue(app.staticTexts["第 3 组"].exists)
    }

    func testHistoryDefaultRecordingKeepsInputAcrossRIRNotesReentryAndCompletion() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-杠铃卧推-1"]
        let reps = app.textFields["actual-reps-杠铃卧推-1"]
        let rir = app.buttons["rir-杠铃卧推-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 10))
        XCTAssertEqual(weight.value as? String, "25")
        XCTAssertEqual(app.staticTexts["实际口径-杠铃卧推"].label, "重量双边 · 次数双边")
        XCTAssertEqual(reps.value as? String, "12")
        XCTAssertFalse(app.staticTexts["余力"].exists)
        XCTAssertFalse(rir.exists)
        XCTAssertFalse(app.buttons["rir-杠铃卧推-2"].exists)
        let table = XCTAttachment(screenshot: app.screenshot())
        table.name = "recording-history-default-table"; table.lifetime = .keepAlways; add(table)

        let detail = app.buttons["active-exercise-details-杠铃卧推"]
        detail.tap()
        let prMenu = app.buttons["active-pr-tests-杠铃卧推"]
        XCTAssertTrue(prMenu.waitForExistence(timeout: 5)); prMenu.tap()
        let firstSet = app.buttons["pr-test-set-1"]
        XCTAssertTrue(firstSet.waitForExistence(timeout: 5)); firstSet.tap()
        XCTAssertTrue(rir.waitForExistence(timeout: 5))
        XCTAssertEqual(rir.value as? String, "—")
        XCTAssertTrue(rir.isHittable)
        XCTAssertGreaterThanOrEqual(rir.frame.height, 44)
        XCTAssertFalse(app.buttons["rir-杠铃卧推-2"].exists)
        weight.tap()
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2)); weight.typeText("27.5")
        reveal(rir, in: app); rir.tap()
        XCTAssertTrue(app.buttons["RIR 2 · 还能做 2 次"].waitForExistence(timeout: 5))
        let sheet = XCTAttachment(screenshot: app.screenshot())
        sheet.name = "recording-rir-sheet"; sheet.lifetime = .keepAlways; add(sheet)
        app.buttons["取消"].firstMatch.tap()
        XCTAssertEqual(weight.value as? String, "27.5")
        XCTAssertEqual(reps.value as? String, "12")
        XCTAssertEqual(rir.value as? String, "—")
        rir.tap(); app.buttons["RIR 2 · 还能做 2 次"].tap()
        XCTAssertEqual(rir.value as? String, "2")
        XCTAssertEqual(app.buttons["完成第 1 组"].firstMatch.value as? String, "未完成")
        let notesToggle = app.buttons["动作备注入口-杠铃卧推"]
        reveal(notesToggle, in: app); notesToggle.tap()
        let notes = app.textViews["动作备注-杠铃卧推"]
        reveal(notes, in: app); notes.tap(); notes.typeText("本次录入备注")
        let keyboardDone = app.buttons["完成"].firstMatch
        if keyboardDone.exists { keyboardDone.tap() }
        reveal(notesToggle, in: app); notesToggle.tap()
        XCTAssertFalse(notes.exists)
        XCTAssertTrue(notesToggle.label.contains("本次录入备注"))
        XCTAssertTrue(notesToggle.label.contains("已填"))
        reveal(detail, in: app); detail.tap()
        XCTAssertTrue(app.navigationBars["动作详情"].waitForExistence(timeout: 5))
        closeExerciseDetails(in: app)
        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5)); resume.tap()
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        reveal(weight, in: app)
        XCTAssertEqual(weight.value as? String, "27.5"); XCTAssertEqual(reps.value as? String, "12")
        XCTAssertEqual(rir.value as? String, "2")
        XCTAssertFalse(app.buttons["rir-杠铃卧推-2"].exists)
        let complete = app.buttons["完成第 1 组"].firstMatch
        reveal(complete, in: app); complete.tap()
        let completed = app.buttons["第 1 组已完成"]
        XCTAssertTrue(completed.waitForExistence(timeout: 5)); XCTAssertTrue(completed.label.contains("27.5"))
        rir.tap(); app.buttons["RIR 3 · 还能做 3 次"].tap()
        XCTAssertTrue(completed.exists)
        XCTAssertEqual(completed.value as? String, "已完成")
        XCTAssertEqual(rir.value as? String, "3")
        rir.tap(); app.buttons["不记录 RIR"].tap()
        XCTAssertEqual(rir.value as? String, "—")
        XCTAssertEqual(completed.value as? String, "已完成")
        reveal(detail, in: app); detail.tap()
        XCTAssertTrue(prMenu.waitForExistence(timeout: 5)); prMenu.tap()
        XCTAssertTrue(firstSet.waitForExistence(timeout: 5)); firstSet.tap()
        XCTAssertTrue(rir.waitForNonExistence(timeout: 5))
        XCTAssertTrue(completed.exists)
        reveal(notesToggle, in: app)
        XCTAssertTrue(notesToggle.label.contains("本次录入备注"))
        if !notes.exists { notesToggle.tap() }
        reveal(notes, in: app); XCTAssertTrue((notes.value as? String)?.contains("本次录入备注") == true)
        let final = XCTAttachment(screenshot: app.screenshot())
        final.name = "recording-notes-persisted"; final.lifetime = .keepAlways; add(final)
    }

    func testTemplateActionSearchAddsOnlyDraftAndCancelKeepsLibraryUnchanged() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview"]
        app.launch()
        let mine = app.buttons["主导航-我的"]
        XCTAssertTrue(mine.waitForExistence(timeout: 15)); mine.tap()
        app.buttons["模板与动作"].tap()
        app.buttons["专项模板入口"].tap()
        app.buttons["新建专项模板"].tap()
        let addAction = app.buttons["模板添加动作"]
        func revealTemplateAction() {
            let navigation = app.navigationBars["新建专项模板"]
            XCTAssertTrue(navigation.waitForExistence(timeout: 5))
            let containers = app.collectionViews.allElementsBoundByIndex + app.scrollViews.allElementsBoundByIndex
            guard let form = containers.first(where: \.isHittable) else {
                return XCTFail("模板sheet必须有可见的Form滚动容器")
            }
            let viewport = form.frame.intersection(app.frame)
            let top = max(viewport.minY, navigation.frame.maxY) + 8
            let bottom = viewport.maxY - 8
            for _ in 0..<10 {
                if addAction.exists && addAction.isHittable && addAction.frame.minY >= top && addAction.frame.maxY < bottom { return }
                let center = (top + bottom) / 2
                let delta = addAction.exists ? center - addAction.frame.midY : -180
                let distance = min(max(abs(delta), 32), min(180, (bottom - top) * 0.35))
                let start = app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: viewport.midX, dy: center - app.frame.minY))
                start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: delta < 0 ? -distance : distance)))
            }
            XCTAssertTrue(addAction.isHittable && addAction.frame.minY >= top && addAction.frame.maxY < bottom)
        }
        XCTAssertTrue(addAction.waitForExistence(timeout: 5)); revealTemplateAction(); addAction.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap(); search.typeText("bench")
        let bench = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "杠铃卧推")).firstMatch
        XCTAssertTrue(bench.waitForExistence(timeout: 5))
        let hide = app.buttons["动作搜索-收起键盘"]
        if hide.exists { hide.tap() }
        bench.tap()
        let templateShot = XCTAttachment(screenshot: app.screenshot())
        templateShot.name = "template-after-search-selection"
        templateShot.lifetime = .keepAlways
        add(templateShot)
        XCTAssertTrue(app.navigationBars["新建专项模板"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["杠铃卧推"].exists)
        revealTemplateAction()
        XCTAssertTrue(addAction.exists && addAction.isHittable, "添加动作必须仍可滚动到并点击")
        XCTAssertGreaterThanOrEqual(addAction.frame.height, 44)
        app.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["专项模板"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "新训练计划")).firstMatch.exists)
    }

    func testLargestTypeCanReachAddSetAndCompleteFrozenInstructions() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-long-exercise-notes",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        func revealWorkoutContent(_ element: XCUIElement) {
            let detailsScroll = app.scrollViews["workout-exercise-details-scroll"].firstMatch
            let inDetails = detailsScroll.exists
            let scroll = inDetails ? detailsScroll : app.scrollViews["active-workout-scroll"].firstMatch
            XCTAssertTrue(scroll.exists)
            for _ in 0..<18 {
                let navigationBar = inDetails ? app.navigationBars["动作详情"] : app.navigationBars.firstMatch
                let top = max(scroll.frame.minY, navigationBar.frame.maxY) + 8
                let rail = app.xfitTabBar
                let bottom = min(scroll.frame.maxY, !inDetails && rail.exists ? rail.frame.minY : app.frame.maxY) - 8
                let visible = CGRect(x: scroll.frame.minX, y: top, width: scroll.frame.width, height: bottom - top)
                guard visible.height > 0 else { return XCTFail("训练正文必须有可见的滚动区域") }
                var needsDown = false
                var longTextDistance: CGFloat?
                if element.exists {
                    let frame = element.frame
                    if frame.height > visible.height {
                        // Read the end of long original text; its offscreen
                        // center does not need to be a tappable control.
                        let tail = CGRect(x: frame.minX, y: frame.maxY - 44, width: frame.width, height: 44)
                        if tail.intersection(visible).height >= 44 { return }
                        needsDown = tail.minY < top
                        longTextDistance = abs(tail.midY - visible.midY)
                    } else {
                        if element.isHittable && visible.contains(frame) { return }
                        needsDown = frame.minY < top
                    }
                }
                let halfStep = longTextDistance.map { min($0 / 2, visible.height * 0.35) }
                    ?? min(CGFloat(90), visible.height * 0.2)
                let origin = app.coordinate(withNormalizedOffset: .zero)
                let from = origin.withOffset(CGVector(dx: visible.midX, dy: visible.midY + (needsDown ? -halfStep : halfStep)))
                let to = origin.withOffset(CGVector(dx: visible.midX, dy: visible.midY + (needsDown ? halfStep : -halfStep)))
                from.press(forDuration: 0.05, thenDragTo: to)
            }
            XCTFail("最大字号下必须能滚动到训练控件或完整说明末尾：\(element)")
        }
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-杠铃卧推-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 8))
        revealWorkoutContent(weight)
        XCTAssertGreaterThanOrEqual(weight.frame.height, 44)
        let rir = app.buttons["rir-杠铃卧推-1"]
        XCTAssertFalse(rir.exists)
        markFirstSetForPR("杠铃卧推", in: app)
        revealWorkoutContent(rir); rir.tap()
        let rirChoice = app.buttons["RIR 2 · 还能做 2 次"]
        let rirScroll = app.otherElements["workout-rir-sheet"].scrollViews.firstMatch
        XCTAssertTrue(rirScroll.waitForExistence(timeout: 5))
        for _ in 0..<4 {
            if rirChoice.exists && rirChoice.isHittable
                && rirChoice.frame.minY >= app.navigationBars["记录余力"].frame.maxY
                && rirChoice.frame.maxY <= app.frame.maxY - 8 { break }
            rirScroll.swipeUp()
        }
        XCTAssertTrue(rirChoice.waitForExistence(timeout: 5))
        XCTAssertTrue(rirChoice.isHittable)
        let rirShot = XCTAttachment(screenshot: app.screenshot())
        rirShot.name = "workout-rir-largest-type"; rirShot.lifetime = .keepAlways; add(rirShot)
        rirChoice.tap()
        XCTAssertEqual(rir.value as? String, "2")
        let addSetButton = app.buttons["active-add-set-杠铃卧推"]
        revealWorkoutContent(addSetButton)
        XCTAssertGreaterThanOrEqual(addSetButton.frame.height, 44)
        let reduceButton = app.buttons["active-reduce-set-杠铃卧推"]
        revealWorkoutContent(reduceButton)
        XCTAssertGreaterThanOrEqual(reduceButton.frame.height, 44)
        XCTAssertTrue(reduceButton.isHittable)
        let details = app.buttons["active-exercise-details-杠铃卧推"]
        revealWorkoutContent(details); details.tap()
        let provenance = app.buttons["动作原始记录-杠铃卧推"]
        revealWorkoutContent(provenance); provenance.tap()
        let fullNotes = app.staticTexts["训练说明全文-杠铃卧推"]
        revealWorkoutContent(fullNotes)
        XCTAssertTrue(fullNotes.waitForExistence(timeout: 5))
        XCTAssertTrue(fullNotes.label.contains("跳绳只能替代有氧，不能算完成背部力量训练。"))
        XCTAssertTrue(fullNotes.label.hasSuffix("最后一条：左肘疼痛逐组增加时停止该动作，手臂训练可以省去，不补组。"))
        XCTAssertGreaterThan(fullNotes.frame.width, 220)
        XCTAssertGreaterThan(fullNotes.frame.height, 100)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "workout-table-largest-type"
        shot.lifetime = .keepAlways
        add(shot)
        closeExerciseDetails(in: app)
    }

    func testBodyweightRecordingAndHistoryKeepSnapshotInDetails() {
        verifyBodyweightRecordingAndHistory(largestType: false)
    }

    func testBodyweightRecordingAndHistoryAtLargestTypeKeepSnapshotInDetails() {
        verifyBodyweightRecordingAndHistory(largestType: true)
    }

    private func verifyBodyweightRecordingAndHistory(largestType: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill", "--ui-testing-bodyweight-recording"]
        if largestType {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        } else {
            app.launchArguments.append("--ui-testing-bodyweight-with-snapshot")
        }
        app.launch()
        defer { app.terminate() }
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let replace = app.buttons["active-replace-exercise-预填测试推胸"]
        XCTAssertTrue(replace.waitForExistence(timeout: 8))
        reveal(replace, in: app); replace.tap()
        chooseReplacementExercise(named: "举腿", in: app)
        XCTAssertTrue(app.steppers["组数：4"].waitForExistence(timeout: 5))
        app.buttons["使用上次设置"].tap()

        let reps = app.textFields["actual-reps-举腿-1"]
        XCTAssertTrue(reps.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["展开动作标题-举腿"].label.contains("自重"))
        for number in 1...4 {
            XCTAssertFalse(app.textFields["actual-weight-举腿-\(number)"].exists)
            XCTAssertTrue(app.textFields["actual-reps-举腿-\(number)"].exists)
            XCTAssertFalse(app.buttons["rir-举腿-\(number)"].exists)
        }
        XCTAssertFalse(app.textFields["actual-reps-举腿-5"].exists)
        XCTAssertFalse(app.staticTexts["负重"].exists)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", #"^[0-9.,]+ kg$"#)).count, 0)
        XCTAssertFalse(app.staticTexts["暂无体重"].exists)
        let snapshot = app.staticTexts["体重快照-举腿"]
        let source = app.staticTexts["体重快照来源-举腿"]
        XCTAssertFalse(snapshot.exists)
        XCTAssertFalse(source.exists)

        reveal(reps, in: app)
        assertMinimumTapHeight(reps, in: app)
        reps.tap()
        reps.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (reps.value as? String ?? "").count))
        reps.typeText("12")
        app.buttons["完成"].firstMatch.tap()
        markFirstSetForPR("举腿", in: app)
        let rir = app.buttons["rir-举腿-1"]
        reveal(rir, in: app)
        XCTAssertFalse(app.buttons["rir-举腿-2"].exists)
        assertMinimumTapHeight(rir, in: app); rir.tap()
        let choice = app.buttons["RIR 2 · 还能做 2 次"]
        let rirScroll = app.otherElements["workout-rir-sheet"].scrollViews.firstMatch
        XCTAssertTrue(rirScroll.waitForExistence(timeout: 5))
        for _ in 0..<5 {
            if choice.exists && choice.isHittable
                && choice.frame.minY >= app.navigationBars["记录余力"].frame.maxY
                && choice.frame.maxY <= app.frame.maxY - 8 { break }
            rirScroll.swipeUp()
        }
        XCTAssertTrue(choice.isHittable); choice.tap()
        XCTAssertEqual(rir.value as? String, "2")
        let complete = app.buttons["完成第 1 组"].firstMatch
        reveal(complete, in: app); complete.tap()
        let completed = app.buttons["第 1 组已完成"]
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        XCTAssertTrue(completed.label.contains("自重 × 12 次"))
        XCTAssertTrue(completed.label.contains("RIR 2"))
        XCTAssertFalse(completed.label.contains("kg"))
        attachCompletion(app, name: "bodyweight-recording-\(largestType ? "largest" : "normal")")
        assertExerciseActionGroup(named: "举腿", in: app)
        attachCompletion(app, name: "bodyweight-actions-\(largestType ? "largest" : "normal")")

        let details = app.buttons["active-exercise-details-举腿"]
        reveal(details, in: app); details.tap()
        XCTAssertTrue(snapshot.waitForExistence(timeout: 5))
        reveal(snapshot, in: app)
        let snapshotText = snapshot.label
        let missingSnapshot = largestType
        XCTAssertEqual(snapshotText, missingSnapshot ? "暂无体重快照" : "体重快照 · 72.5 kg")
        if missingSnapshot {
            XCTAssertFalse(source.exists)
        } else {
            XCTAssertTrue(source.exists)
            XCTAssertTrue(source.label == "来源日期未知" || source.label.hasPrefix("来源测量 "))
            reveal(source, in: app)
        }
        attachCompletion(app, name: "bodyweight-details-\(largestType ? "largest" : "normal")")
        XCTAssertFalse(app.buttons["了解 RIR"].exists)
        closeExerciseDetails(in: app)
        XCTAssertFalse(snapshot.exists)
        let finish = app.buttons["active-workout-finish"]
        reveal(finish, in: app); finish.tap()
        let confirm = app.buttons["完成训练"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5)); confirm.tap()
        let close = app.buttons["关闭训练完成反馈"]
        XCTAssertTrue(close.waitForExistence(timeout: 5)); close.tap()
        let actual = app.descendants(matching: .any)["训练-当天实际"]
        XCTAssertTrue(actual.waitForExistence(timeout: 5))
        let record = actual.buttons.containing(.staticText, identifier: "训练-训练标题").firstMatch
        reveal(record, in: app); record.tap()
        XCTAssertTrue(app.buttons["编辑历史"].waitForExistence(timeout: 5))
        let historySnapshot = app.staticTexts["历史体重快照-举腿"]
        let historySource = app.staticTexts["自重来源日期-举腿"]
        XCTAssertFalse(historySnapshot.exists)
        XCTAssertFalse(historySource.exists)
        if missingSnapshot {
            XCTAssertTrue(app.staticTexts["自重训练量未知"].exists)
            XCTAssertFalse(app.staticTexts["0 kg"].exists)
        }
        let historyValue = app.staticTexts["自重 × 12 次"]
        reveal(historyValue, in: app)
        XCTAssertTrue(historyValue.exists)
        let volumeDetails = app.buttons["逐组训练量"].firstMatch
        reveal(volumeDetails, in: app); volumeDetails.tap()
        XCTAssertTrue(historySnapshot.waitForExistence(timeout: 5))
        reveal(historySnapshot, in: app)
        XCTAssertEqual(historySnapshot.label, snapshotText)
        if missingSnapshot {
            XCTAssertFalse(historySource.exists)
            XCTAssertTrue(app.staticTexts["训练量未知 · 暂无体重快照"].exists)
        } else {
            XCTAssertTrue(historySource.exists)
            XCTAssertTrue(historySource.label.contains("来源测量 ") || historySource.label.contains("来源日期未知"))
        }
        attachCompletion(app, name: "bodyweight-history-details-\(largestType ? "largest" : "normal")")
    }

    func testCompletedExerciseCanBeExpandedAndReceiveAnIncompleteExtraSet() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        XCTAssertTrue(app.textFields["actual-weight-预填测试推胸-1"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["实际口径-预填测试推胸"].label, "重量单边 · 次数双边")
        for number in 1...4 {
            let complete = app.buttons["完成第 \(number) 组"].firstMatch
            reveal(complete, in: app); complete.tap()
        }
        let skipFeeling = app.buttons["跳过感受并收起"]
        reveal(skipFeeling, in: app); skipFeeling.tap()
        let collapsed = app.buttons["切换动作-预填测试推胸"]
        reveal(collapsed, in: app); collapsed.tap()
        let reduce = app.buttons["active-reduce-set-预填测试推胸"]
        reveal(reduce, in: app)
        XCTAssertFalse(reduce.isEnabled)
        let addSetButton = app.buttons["active-add-set-预填测试推胸"]
        XCTAssertGreaterThanOrEqual(addSetButton.frame.height, 48)
        reveal(addSetButton, in: app); addSetButton.tap()
        let extra = app.textFields["actual-weight-预填测试推胸-5"]
        XCTAssertTrue(extra.waitForExistence(timeout: 5))
        XCTAssertEqual(extra.value as? String, "20")
        XCTAssertEqual(app.buttons["完成第 5 组"].firstMatch.value as? String, "未完成")
        for number in 1...4 { XCTAssertTrue(app.buttons["第 \(number) 组已完成"].exists) }
    }

    func testVisibleAddSetKeepsCompletedRowsAndExtraDraftAcrossReentry() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        let first = app.textFields["actual-weight-预填测试推胸-1"]
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        first.tap()
        first.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
        first.typeText("27.5")
        app.buttons["完成"].firstMatch.tap()
        app.buttons["完成第 1 组"].firstMatch.tap()
        let done = app.buttons["第 1 组已完成"]
        XCTAssertTrue(done.label.contains("27.5"))

        let addSetButton = app.buttons["active-add-set-预填测试推胸"]
        reveal(addSetButton, in: app)
        XCTAssertTrue(addSetButton.isHittable)
        addSetButton.tap()
        let extraWeight = app.textFields["actual-weight-预填测试推胸-5"]
        let extraReps = app.textFields["actual-reps-预填测试推胸-5"]
        reveal(extraWeight, in: app)
        XCTAssertEqual(extraWeight.value as? String, "20")
        XCTAssertEqual(extraReps.value as? String, "10")
        extraWeight.tap()
        extraWeight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
        extraWeight.typeText("22.5")
        app.buttons["完成"].firstMatch.tap()
        extraReps.tap()
        extraReps.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
        extraReps.typeText("12")
        app.buttons["完成"].firstMatch.tap()

        let details = app.buttons["active-exercise-details-预填测试推胸"]
        reveal(details, in: app)
        details.tap()
        XCTAssertTrue(app.navigationBars["动作详情"].waitForExistence(timeout: 5))
        closeExerciseDetails(in: app)
        XCTAssertFalse(app.buttons["rir-预填测试推胸-5"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        reveal(extraWeight, in: app)
        XCTAssertEqual(extraWeight.value as? String, "22.5")
        XCTAssertEqual(extraReps.value as? String, "12")
        XCTAssertEqual(app.buttons["完成第 5 组"].firstMatch.value as? String, "未完成")
        XCTAssertTrue(done.label.contains("27.5"))
        let remove = app.buttons["active-reduce-set-预填测试推胸"]
        reveal(remove, in: app)
        remove.tap()
        let confirmReduction = app.buttons["确认减组"]
        XCTAssertTrue(confirmReduction.waitForExistence(timeout: 5))
        confirmReduction.tap()
        XCTAssertFalse(extraWeight.exists)
        XCTAssertTrue(done.exists)
        for number in 2...4 {
            XCTAssertEqual(app.buttons["完成第 \(number) 组"].firstMatch.value as? String, "未完成")
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "workout-table-extra-set-conservation"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testReduceDefaultSetsProtectsDraftAndRestoresAfterReentry() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let firstWeight = app.textFields["actual-weight-预填测试推胸-1"]
        XCTAssertTrue(firstWeight.waitForExistence(timeout: 8))
        for number in 1...2 {
            let complete = app.buttons["完成第 \(number) 组"].firstMatch
            reveal(complete, in: app); complete.tap()
            XCTAssertTrue(app.buttons["第 \(number) 组已完成"].exists)
        }
        let fourth = app.textFields["actual-weight-预填测试推胸-4"]
        reveal(fourth, in: app); fourth.tap()
        fourth.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
        fourth.typeText("22.5")
        app.buttons["完成"].firstMatch.tap()
        let reduce = app.buttons["active-reduce-set-预填测试推胸"]
        reveal(reduce, in: app); reduce.tap()
        let cancel = app.buttons["取消"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5)); cancel.tap()
        XCTAssertEqual(fourth.value as? String, "22.5")
        reveal(reduce, in: app); reduce.tap()
        let confirm = app.buttons["确认减组"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5)); confirm.tap()
        XCTAssertFalse(fourth.exists)
        reveal(reduce, in: app); reduce.tap()
        XCTAssertFalse(app.textFields["actual-weight-预填测试推胸-3"].exists)
        XCTAssertTrue(app.buttons["第 1 组已完成"].exists)
        XCTAssertTrue(app.buttons["第 2 组已完成"].exists)
        assertExerciseActionGroup(named: "预填测试推胸", in: app)
        let reducedScreenshot = XCTAttachment(screenshot: app.screenshot())
        reducedScreenshot.name = "planned-sets-reduced-to-two"
        reducedScreenshot.lifetime = .keepAlways
        add(reducedScreenshot)
        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5)); resume.tap()
        let restore = app.buttons["active-restore-reduced-set-预填测试推胸"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        reveal(restore, in: app); restore.tap()
        XCTAssertTrue(app.textFields["actual-weight-预填测试推胸-3"].exists)
        reveal(restore, in: app); restore.tap()
        XCTAssertTrue(fourth.waitForExistence(timeout: 5))
        XCTAssertEqual(fourth.value as? String, "22.5")
        XCTAssertTrue(app.buttons["第 1 组已完成"].exists)
        XCTAssertTrue(app.buttons["第 2 组已完成"].exists)
    }

    func testReducingAllSetsShowsSkippedAndCanBeRestored() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let reduce = app.buttons["active-reduce-set-预填测试推胸"]
        XCTAssertTrue(reduce.waitForExistence(timeout: 8))
        for _ in 0..<4 { reveal(reduce, in: app); reduce.tap() }
        let skipped = app.staticTexts["active-skipped-预填测试推胸"]
        XCTAssertTrue(skipped.waitForExistence(timeout: 5))
        XCTAssertFalse(reduce.isEnabled)
        XCTAssertFalse(app.buttons["active-workout-finish"].isEnabled)
        let restore = app.buttons["active-restore-reduced-set-预填测试推胸"]
        reveal(restore, in: app); restore.tap()
        XCTAssertTrue(app.textFields["actual-weight-预填测试推胸-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(reduce.isEnabled)
    }

    func testDirectPartialReplacementKeepsCompletedRowsAndDefaultsToTwoSetsAfterReentry() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        XCTAssertTrue(app.textFields["actual-weight-预填测试推胸-1"].waitForExistence(timeout: 8))
        for number in 1...2 {
            let complete = app.buttons["完成第 \(number) 组"].firstMatch
            reveal(complete, in: app); complete.tap()
        }
        let replace = app.buttons["active-replace-exercise-预填测试推胸"]
        reveal(replace, in: app)
        assertMinimumTapHeight(replace, in: app)
        replace.tap()
        chooseReplacementExercise(named: "杠铃卧推", in: app)
        XCTAssertTrue(app.steppers["组数：2"].waitForExistence(timeout: 5))
        app.buttons["使用上次设置"].tap()

        let newFirst = app.textFields["actual-weight-杠铃卧推-1"]
        XCTAssertTrue(newFirst.waitForExistence(timeout: 8))
        XCTAssertEqual(newFirst.value as? String, "0", "新动作不能继承原推胸的25kg")
        XCTAssertTrue(app.textFields["actual-weight-杠铃卧推-2"].exists)
        XCTAssertFalse(app.textFields["actual-weight-杠铃卧推-3"].exists)
        XCTAssertFalse(app.textFields["actual-weight-预填测试推胸-3"].exists)
        let oldAction = app.buttons["切换动作-预填测试推胸"]
        reveal(oldAction, in: app)
        XCTAssertTrue(oldAction.label.contains("已完成 2 组"))
        oldAction.tap()
        XCTAssertTrue(app.buttons["第 1 组已完成"].exists)
        XCTAssertTrue(app.buttons["第 2 组已完成"].exists)
        XCTAssertTrue(app.buttons["第 1 组已完成"].label.contains("25 kg（单边） × 8（双边）"))
        XCTAssertTrue(app.buttons["第 2 组已完成"].label.contains("20 kg（单边） × 10（双边）"))
        XCTAssertFalse(app.buttons["active-replace-exercise-预填测试推胸"].isEnabled)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "active-partial-replacement-completed-source-and-new-action"
        shot.lifetime = .keepAlways
        add(shot)

        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5)); resume.tap()
        let newAction = app.buttons["切换动作-杠铃卧推"]
        reveal(newAction, in: app); newAction.tap()
        XCTAssertTrue(newFirst.waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["actual-weight-杠铃卧推-2"].exists)
        XCTAssertFalse(app.textFields["actual-weight-杠铃卧推-3"].exists)
        app.scrollViews["active-workout-scroll"].swipeDown()
        app.scrollViews["active-workout-scroll"].swipeDown()
        let currentShot = XCTAttachment(screenshot: app.screenshot())
        currentShot.name = "active-replacement-current-action-and-kept-source"
        currentShot.lifetime = .keepAlways
        add(currentShot)
    }

    func testReplacementDraftConfirmationAndPickerSetupCancellationKeepOriginalInput() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let fourth = app.textFields["actual-weight-预填测试推胸-4"]
        XCTAssertTrue(fourth.waitForExistence(timeout: 8))
        reveal(fourth, in: app); fourth.tap()
        fourth.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
        fourth.typeText("22.5")
        let replace = app.buttons["active-replace-exercise-预填测试推胸"]
        app.buttons["完成"].firstMatch.tap()
        reveal(replace, in: app); replace.tap()
        let warning = app.alerts["剩余组已有输入"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        warning.buttons["取消"].tap()
        XCTAssertEqual(fourth.value as? String, "22.5")
        XCTAssertFalse(app.navigationBars["替换剩余动作"].exists)

        replace.tap()
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        warning.buttons["继续选择替换动作"].tap()
        XCTAssertTrue(app.navigationBars["替换剩余动作"].waitForExistence(timeout: 5))
        app.navigationBars["替换剩余动作"].buttons["取消"].tap()
        XCTAssertEqual(fourth.value as? String, "22.5")
        XCTAssertFalse(app.buttons["切换动作-杠铃卧推"].exists)

        replace.tap()
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        warning.buttons["继续选择替换动作"].tap()
        chooseReplacementExercise(named: "杠铃卧推", in: app)
        XCTAssertTrue(app.steppers["组数：4"].waitForExistence(timeout: 5))
        app.navigationBars["本次设置"].buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["替换剩余动作"].waitForExistence(timeout: 5))
        app.navigationBars["替换剩余动作"].buttons["取消"].tap()
        XCTAssertEqual(fourth.value as? String, "22.5")
        for number in 1...4 {
            XCTAssertTrue(app.textFields["actual-weight-预填测试推胸-\(number)"].exists)
            XCTAssertEqual(app.buttons["完成第 \(number) 组"].firstMatch.value as? String, "未完成")
        }
        XCTAssertFalse(app.textFields["actual-weight-杠铃卧推-1"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5)); resume.tap()
        XCTAssertTrue(fourth.waitForExistence(timeout: 5))
        XCTAssertEqual(fourth.value as? String, "22.5")
    }

    func testZeroCompletedReplacementAtLargestTypeKeepsDirectButtonReachableAndUsesChosenCount() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let replace = app.buttons["active-replace-exercise-预填测试推胸"]
        XCTAssertTrue(replace.waitForExistence(timeout: 8))
        reveal(replace, in: app)
        assertMinimumTapHeight(replace, in: app)
        XCTAssertGreaterThanOrEqual(replace.frame.minX, app.frame.minX)
        XCTAssertLessThanOrEqual(replace.frame.maxX, app.frame.maxX)
        replace.tap()
        chooseReplacementExercise(named: "杠铃卧推", in: app)
        let sets = app.steppers["组数：4"]
        XCTAssertTrue(sets.waitForExistence(timeout: 5))
        let decrease = sets.buttons["Decrement"].firstMatch
        let use = app.buttons["使用上次设置"]
        for _ in 0..<10 {
            let top = app.navigationBars["本次设置"].frame.maxY
            if decrease.isHittable && decrease.frame.minY >= top
                && decrease.frame.maxY < use.frame.minY - 8 { break }
            if decrease.frame.minY < top { app.swipeDown() }
            else { app.swipeUp() }
        }
        XCTAssertTrue(decrease.isHittable); decrease.tap()
        XCTAssertTrue(app.steppers["组数：3"].waitForExistence(timeout: 5))
        XCTAssertTrue(use.exists); use.tap()
        let newFirst = app.textFields["actual-weight-杠铃卧推-1"]
        XCTAssertTrue(newFirst.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["active-replace-exercise-预填测试推胸"].exists)
        XCTAssertTrue(app.textFields["actual-weight-杠铃卧推-3"].exists)
        XCTAssertFalse(app.textFields["actual-weight-杠铃卧推-4"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "active-zero-completed-replacement-largest-type"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testCameraReplacementDefaultsToRemainingSetsAndKeepsChosenCount() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill", "--ui-testing-equipment-recognition"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        for number in 1...2 {
            let complete = app.buttons["完成第 \(number) 组"].firstMatch
            XCTAssertTrue(complete.waitForExistence(timeout: 8))
            reveal(complete, in: app); complete.tap()
        }
        let replace = app.buttons["active-replace-exercise-预填测试推胸"]
        reveal(replace, in: app); replace.tap()
        let camera = app.buttons["拍照识别器械"]
        XCTAssertTrue(camera.waitForExistence(timeout: 5)); camera.tap()
        let scan = app.buttons["开始识别器械"]
        XCTAssertTrue(scan.waitForExistence(timeout: 5)); scan.tap()
        let candidate = app.buttons["识别动作-钟摆深蹲机"]
        XCTAssertTrue(candidate.waitForExistence(timeout: 8))
        for _ in 0..<5 {
            if candidate.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(candidate.isHittable); candidate.tap()
        let sets = app.steppers["组数：2"]
        XCTAssertTrue(sets.waitForExistence(timeout: 5))
        sets.buttons["Increment"].tap()
        XCTAssertTrue(app.steppers["组数：3"].exists)
        app.buttons["使用上次设置"].tap()
        XCTAssertTrue(app.textFields["actual-weight-钟摆深蹲机-1"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.textFields["actual-weight-钟摆深蹲机-3"].exists)
        XCTAssertFalse(app.textFields["actual-weight-钟摆深蹲机-4"].exists)
        XCTAssertTrue(app.buttons["切换动作-预填测试推胸"].label.contains("已完成 2 组"))
    }

    private func assertMinimumTapHeight(_ element: XCUIElement, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line) {
        guard let pixelWidth = XCUIScreen.main.screenshot().image.cgImage?.width,
              app.frame.width > 0 else {
            return XCTFail("无法读取屏幕像素尺寸", file: file, line: line)
        }
        let scale = CGFloat(pixelWidth) / app.frame.width
        XCTAssertGreaterThanOrEqual((element.frame.height * scale).rounded(), (44 * scale).rounded(),
            "触控高度至少为44pt，按显示像素核对", file: file, line: line)
    }

    private func chooseReplacementExercise(named exerciseName: String, in app: XCUIApplication) {
        XCTAssertTrue(app.navigationBars["替换剩余动作"].waitForExistence(timeout: 5))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap(); search.typeText(exerciseName)
        let hide = app.buttons["动作搜索-收起键盘"]
        if hide.waitForExistence(timeout: 3) && hide.isHittable { hide.tap() }
        else { search.typeText("\n") }
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", exerciseName)).firstMatch
        for _ in 0..<8 {
            let top = app.navigationBars["替换剩余动作"].frame.maxY
            if option.exists && option.isHittable && option.frame.minY >= top { break }
            app.swipeUp()
        }
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        XCTAssertTrue(option.isHittable)
        option.tap()
        XCTAssertTrue(app.navigationBars["本次设置"].waitForExistence(timeout: 5))
    }

    func testHistoryEditKeepsSkippedExerciseAtZeroSets() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent", "--ui-testing-reset-store"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let first = app.buttons["完成第 1 组"].firstMatch
        reveal(first, in: app); first.tap()
        let next = app.buttons["切换动作-上斜哑铃卧推"]
        XCTAssertTrue(next.waitForExistence(timeout: 5)); reveal(next, in: app); next.tap()
        let reduce = app.buttons["active-reduce-set-上斜哑铃卧推"]
        XCTAssertTrue(reduce.waitForExistence(timeout: 5))
        for _ in 0..<3 { reveal(reduce, in: app); reduce.tap() }
        XCTAssertTrue(app.staticTexts["active-skipped-上斜哑铃卧推"].exists)
        let finish = app.buttons["active-workout-finish"]
        reveal(finish, in: app); finish.tap()
        let confirm = app.buttons["完成训练"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5)); confirm.tap()
        let close = app.buttons["关闭训练完成反馈"]
        XCTAssertTrue(close.waitForExistence(timeout: 5)); close.tap()
        let actual = app.descendants(matching: .any)["训练-当天实际"]
        XCTAssertTrue(actual.waitForExistence(timeout: 5))
        let record = actual.buttons.containing(.staticText, identifier: "训练-训练标题").firstMatch
        reveal(record, in: app); record.tap()
        let edit = app.buttons["编辑历史"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5)); edit.tap()
        XCTAssertTrue(app.navigationBars["编辑历史训练"].waitForExistence(timeout: 5))
        let zeroSets = app.steppers["history-edit-set-count-上斜哑铃卧推"]
        reveal(zeroSets, in: app)
        XCTAssertEqual(zeroSets.label, "完成组数：0")
        let untouched = app.steppers["history-edit-set-count-绳索下压"]
        reveal(untouched, in: app)
        XCTAssertEqual(untouched.label, "完成组数：0")
        app.navigationBars["编辑历史训练"].buttons["保存"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5)); edit.tap()
        XCTAssertTrue(app.navigationBars["编辑历史训练"].waitForExistence(timeout: 5))
        reveal(zeroSets, in: app)
        XCTAssertEqual(zeroSets.label, "完成组数：0", "保存历史编辑不能替跳过的动作生成完成组")
        reveal(untouched, in: app)
        XCTAssertEqual(untouched.label, "完成组数：0", "保存历史编辑不能替其他未做动作生成完成组")
        app.terminate()
    }

    func testConfirmedDailyPrefillIsEditableSurvivesReentryAndOnlyCompletesOnTap() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        let firstWeight = app.textFields["actual-weight-预填测试推胸-1"]
        XCTAssertTrue(firstWeight.waitForExistence(timeout: 8))
        for number in 1...4 {
            let weight = app.textFields["actual-weight-预填测试推胸-\(number)"]
            let reps = app.textFields["actual-reps-预填测试推胸-\(number)"]
            XCTAssertEqual(weight.value as? String, number == 1 ? "25" : "20")
            XCTAssertEqual(reps.value as? String, number == 1 ? "8" : "10")
            XCTAssertEqual(app.buttons["完成第 \(number) 组"].firstMatch.value as? String, "未完成")
        }
        firstWeight.tap()
        firstWeight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
        firstWeight.typeText("22.5")
        app.buttons["完成"].firstMatch.tap()
        let firstReps = app.textFields["actual-reps-预填测试推胸-1"]
        firstReps.tap()
        firstReps.typeText(XCUIKeyboardKey.delete.rawValue)
        firstReps.typeText("9")
        app.buttons["完成"].firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertEqual(firstWeight.value as? String, "22.5")
        XCTAssertEqual(firstReps.value as? String, "9")
        XCTAssertEqual(app.buttons["完成第 1 组"].firstMatch.value as? String, "未完成")
        for number in 1...4 {
            XCTAssertFalse(app.buttons["rir-预填测试推胸-\(number)"].exists)
        }
        let detail = app.buttons["active-exercise-details-预填测试推胸"]
        reveal(detail, in: app); detail.tap()
        let restore = app.buttons["恢复计划默认值"].firstMatch
        reveal(restore, in: app); restore.tap()
        closeExerciseDetails(in: app)
        XCTAssertEqual(firstWeight.value as? String, "25")
        XCTAssertEqual(firstReps.value as? String, "8")
        let complete = app.buttons["完成第 1 组"].firstMatch
        reveal(complete, in: app)
        complete.tap()
        XCTAssertTrue(app.buttons["第 1 组已完成"].exists)
        for number in 2...4 {
            XCTAssertEqual(app.buttons["完成第 \(number) 组"].firstMatch.value as? String, "未完成")
        }
        XCTAssertFalse(app.staticTexts["训练完成-实际总结"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "daily-r2-prefill-edit-restore-user-completion"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testConfirmedNewActionIsExplicitInPreviewAndCanStartWithoutManualCatalogEntry() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview", "--ui-testing-confirmed-plan-import",
                               "--ui-testing-confirmed-plan-new-catalog"]
        app.launch()
        openTrainingPlan(app)
        let load = app.buttons["已确认计划-导入"]
        XCTAssertTrue(load.waitForExistence(timeout: 5))
        load.tap()
        let explanation = app.staticTexts["已确认计划-新增动作说明"]
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        XCTAssertTrue(explanation.label.contains("新增 1 个动作"))
        XCTAssertTrue(app.staticTexts["测试MTS下斜推胸机 · kg · 胸部"].exists)
        let confirm = app.buttons["已确认计划-确认导入"]
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["已确认计划-结果"].waitForExistence(timeout: 5))
        let firstDay = app.buttons["已确认计划-查看首日"]
        reveal(firstDay, in: app)
        firstDay.tap()
        assertSourceDayMenu(app)
        let start = app.buttons["日期菜单-开始力量"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let weight = app.textFields["actual-weight-测试MTS器械下斜推胸-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertTrue(["", "重量"].contains(weight.value as? String ?? ""))
        XCTAssertEqual(app.buttons["完成第 1 组"].firstMatch.value as? String, "未完成")
    }

    func testConfirmedPlanCanBeReviewedImportedAndStartedWithHistoryDefaultsAndPerSetTargets() {
        verifyConfirmedPlanInlineDefaults(largestType: false)
    }

    func testConfirmedPlanInlineDefaultsAndPROptInAtLargestType() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-预填测试推胸-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 10))
        XCTAssertEqual(weight.value as? String, "25")
        XCTAssertEqual(app.textFields["actual-reps-预填测试推胸-1"].value as? String, "8")
        let rir = app.buttons["rir-预填测试推胸-1"]
        XCTAssertFalse(rir.exists)
        markFirstSetForPR("预填测试推胸", in: app)
        reveal(rir, in: app)
        XCTAssertTrue(rir.isHittable)
        XCTAssertGreaterThanOrEqual(rir.frame.height, 44)
        XCTAssertEqual(rir.value as? String, "—")
        XCTAssertFalse(rir.label.contains("目标"))
        XCTAssertFalse(app.buttons["rir-预填测试推胸-2"].exists)
        XCTAssertFalse(app.staticTexts["上次实际逐组-预填测试推胸"].exists)
        XCTAssertFalse(app.staticTexts["训练目标-预填测试推胸-1"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "inline-defaults-largest-type-rir"; shot.lifetime = .keepAlways; add(shot)
        rir.tap()
        let choice = app.buttons["RIR 2 · 还能做 2 次"]
        if !choice.isHittable { app.swipeUp() }
        XCTAssertTrue(choice.isHittable); choice.tap()
        XCTAssertEqual(rir.value as? String, "2")
        XCTAssertFalse(app.buttons["第 1 组已完成"].exists)
    }

    private func verifyConfirmedPlanInlineDefaults(largestType: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview", "--ui-testing-confirmed-plan-import"]
        if largestType {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        openTrainingPlan(app)
        let load = app.buttons["已确认计划-导入"]
        XCTAssertTrue(load.waitForExistence(timeout: 5))
        load.tap()
        XCTAssertTrue(app.staticTexts["IMPORT-UI-R1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "顶组 · 8–10")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "回退组 · 10–12")).firstMatch.exists)
        let confirm = app.buttons["已确认计划-确认导入"]
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["已确认计划-结果"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["已确认计划-结果"].label.contains("1 项日程"))
        load.tap()
        XCTAssertTrue(app.navigationBars["确认加入日程"].waitForExistence(timeout: 5))
        XCTAssertEqual(confirm.label, "核验已导入计划")
        XCTAssertTrue(confirm.isEnabled); confirm.tap()
        XCTAssertTrue(app.navigationBars["训练编排"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["已确认计划-结果"].label.contains("新增 0 项日程"))
        let firstDay = app.buttons["已确认计划-查看首日"]
        reveal(firstDay, in: app)
        firstDay.tap()
        assertSourceDayMenu(app)
        let start = app.buttons["日期菜单-开始力量"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForExistence(timeout: 5))
        for number in 1...2 {
            let weight = app.textFields["actual-weight-测试推胸-\(number)"]
            XCTAssertTrue(weight.exists)
            XCTAssertEqual(weight.value as? String, "25", "匹配历史实际优先，原计划目标仍保留")
            XCTAssertEqual(app.buttons["完成第 \(number) 组"].firstMatch.value as? String, "未完成")
            XCTAssertFalse(app.buttons["rir-测试推胸-\(number)"].exists)
        }
        XCTAssertFalse(app.textFields["actual-reps-测试推胸-3"].exists, "历史四组不得扩成本次四组")
        XCTAssertEqual(app.textFields["actual-reps-测试推胸-1"].value as? String, "12")
        XCTAssertEqual(app.textFields["actual-reps-测试推胸-2"].value as? String, "12")
        XCTAssertFalse(app.staticTexts["训练目标-测试推胸-1"].exists)
        XCTAssertFalse(app.staticTexts["上次实际逐组-测试推胸"].exists)
        XCTAssertFalse(app.staticTexts["训练完成-实际总结"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = largestType ? "inline-defaults-largest-type" : "inline-defaults-normal-training"
        shot.lifetime = .keepAlways
        add(shot)
        let detail = app.buttons["active-exercise-details-测试推胸"]
        reveal(detail, in: app); detail.tap()
        let plan = app.buttons["详情本次计划-测试推胸"]
        reveal(plan, in: app); plan.tap()
        let firstTarget = app.staticTexts["完整训练目标-测试推胸-1"]
        let secondTarget = app.staticTexts["完整训练目标-测试推胸-2"]
        reveal(firstTarget, in: app)
        XCTAssertTrue(firstTarget.label.contains("8–10") && firstTarget.label.contains("休息 180 秒"))
        XCTAssertTrue(secondTarget.label.contains("10–12") && secondTarget.label.contains("休息 150–180 秒"))
        XCTAssertFalse(firstTarget.label.contains("RIR"))
        XCTAssertFalse(secondTarget.label.contains("RIR"))
    }

    func testNewWorkoutPrefillsHistoricalDraftAndRestoresOriginalPlanWithoutCompleting() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        XCTAssertTrue(app.textFields["actual-weight-杠铃卧推-1"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["上次实际逐组-杠铃卧推"].exists)
        XCTAssertFalse(app.staticTexts["训练目标-杠铃卧推-1"].exists)
        let historyShot = XCTAttachment(screenshot: app.screenshot())
        historyShot.name = "inline-defaults-main-card"; historyShot.lifetime = .keepAlways; add(historyShot)
        XCTAssertFalse(app.staticTexts["历史预填，非本次负重建议 · 可修改"].exists)

        // Four completed historical sets must not expand today's three-set plan.
        XCTAssertEqual(app.textFields.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "actual-weight-杠铃卧推-")
        ).count, 3)
        for number in 1...3 {
            XCTAssertEqual(app.textFields["actual-weight-杠铃卧推-\(number)"].value as? String, "25")
            XCTAssertEqual(app.textFields["actual-reps-杠铃卧推-\(number)"].value as? String, "12")
            XCTAssertEqual(app.buttons["完成第 \(number) 组"].firstMatch.value as? String, "未完成")
        }
        XCTAssertFalse(app.buttons["第 1 组已完成"].exists)

        for number in 1...3 {
            XCTAssertFalse(app.buttons["rir-杠铃卧推-\(number)"].exists, "历史余力不会开启本次 PR 测试")
        }
        let detail = app.buttons["active-exercise-details-杠铃卧推"]
        reveal(detail, in: app); detail.tap()
        XCTAssertTrue(app.staticTexts["上次实际日期-杠铃卧推"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["上次实际组数-杠铃卧推"].label, "4 组")
        let firstHistory = app.descendants(matching: .any)["详情历史组-杠铃卧推-1"].firstMatch
        let lastHistory = app.descendants(matching: .any)["详情历史组-杠铃卧推-4"].firstMatch
        reveal(firstHistory, in: app); XCTAssertTrue(firstHistory.label.contains("25 kg × 12"))
        reveal(lastHistory, in: app); XCTAssertTrue(lastHistory.label.contains("25 kg × 12"))
        XCTAssertTrue(app.staticTexts["历史预填，非本次负重建议 · 可修改"].waitForExistence(timeout: 5))
        let settings = app.buttons["详情记录设置-杠铃卧推"]
        reveal(settings, in: app); settings.tap()
        let side = app.descendants(matching: .any)["active-measurement-side-杠铃卧推"]
        XCTAssertTrue(side.buttons["双边"].isSelected)
        let restore = app.buttons["恢复计划默认值"].firstMatch
        reveal(restore, in: app); restore.tap()
        XCTAssertTrue(app.staticTexts["实际记录与原计划分别保留"].waitForExistence(timeout: 5))
        closeExerciseDetails(in: app)
        for number in 1...3 {
            XCTAssertEqual(app.textFields["actual-weight-杠铃卧推-\(number)"].value as? String, "40")
            XCTAssertEqual(app.textFields["actual-reps-杠铃卧推-\(number)"].value as? String, "8")
            XCTAssertEqual(app.buttons["完成第 \(number) 组"].firstMatch.value as? String, "未完成")
        }
        XCTAssertFalse(app.buttons["关闭训练完成反馈"].exists)
    }

    func testLatestUnknownRecordPrefillsFirstRowAndMissingRowsUsePlan() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history-prefill", "--ui-testing-history-newer-unknown"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let firstWeight = app.textFields["actual-weight-杠铃卧推-1"]
        XCTAssertTrue(firstWeight.waitForExistence(timeout: 10))
        XCTAssertEqual(firstWeight.value as? String, "31.25")
        XCTAssertEqual(app.textFields["actual-reps-杠铃卧推-1"].value as? String, "6")
        for number in 2...3 {
            XCTAssertEqual(app.textFields["actual-weight-杠铃卧推-\(number)"].value as? String, "40")
            XCTAssertEqual(app.textFields["actual-reps-杠铃卧推-\(number)"].value as? String, "8")
        }
        XCTAssertEqual(app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "actual-weight-杠铃卧推-")).count, 3)
        XCTAssertFalse(app.staticTexts["上次实际逐组-杠铃卧推"].exists)
        let detail = app.buttons["active-exercise-details-杠铃卧推"]
        reveal(detail, in: app); detail.tap()
        XCTAssertTrue(app.staticTexts["上次实际日期-杠铃卧推"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["上次实际组数-杠铃卧推"].label, "1 组")
        XCTAssertEqual(app.descendants(matching: .any)["详情历史组-杠铃卧推-1"].firstMatch.label, "第 1 组，31.25 kg × 6")
        XCTAssertFalse(app.staticTexts["历史默认来源-杠铃卧推"].exists)
    }

    func testUnknownHistoricalBasisPrefillsFieldsAndMovesReferenceIntoDetails() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history-prefill", "--ui-testing-history-unknown-basis"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-杠铃卧推-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 10))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "inline-defaults-unknown-basis"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertEqual(weight.value as? String, "25", "未注明口径的历史原值应直接进入输入框")
        for number in 1...3 {
            XCTAssertEqual(app.textFields["actual-weight-杠铃卧推-\(number)"].value as? String, "25")
            XCTAssertEqual(app.textFields["actual-reps-杠铃卧推-\(number)"].value as? String, "12")
            XCTAssertEqual(app.buttons["完成第 \(number) 组"].firstMatch.value as? String, "未完成")
            XCTAssertFalse(app.buttons["rir-杠铃卧推-\(number)"].exists)
        }
        XCTAssertEqual(app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "actual-weight-杠铃卧推-")).count, 3)
        XCTAssertFalse(app.staticTexts["上次实际逐组-杠铃卧推"].exists)
        XCTAssertFalse(app.staticTexts["训练目标-杠铃卧推-1"].exists)
        let detail = app.buttons["active-exercise-details-杠铃卧推"]
        reveal(detail, in: app); detail.tap()
        XCTAssertTrue(app.descendants(matching: .any)["详情历史组-杠铃卧推-1"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["历史记录口径-杠铃卧推"].label, "重量未注明 · 次数未注明")
        XCTAssertTrue(app.staticTexts["历史器械提示-杠铃卧推"].exists)
        closeExerciseDetails(in: app)
        weight.tap(); weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2)); weight.typeText("27.5")
        markFirstSetForPR("杠铃卧推", in: app)
        let rir = app.buttons["rir-杠铃卧推-1"]
        reveal(rir, in: app); rir.tap()
        app.buttons["取消"].firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5)); resume.tap()
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertEqual(weight.value as? String, "27.5")
        XCTAssertEqual(app.textFields["actual-reps-杠铃卧推-1"].value as? String, "12")
        XCTAssertFalse(app.buttons["第 1 组已完成"].exists)
    }

    func testPhoneCopyPreviewShowsUpcomingInlineDefaults() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["XFIT_LOCAL_PHONE_PREVIEW"] == "1",
            "仅在Coordinator已验证的独立手机副本模拟器运行")
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        let day = app.buttons["训练日期-2026-11-11"]
        XCTAssertTrue(day.waitForExistence(timeout: 15)); day.tap()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        reveal(start, in: app); XCTAssertTrue(start.isHittable); start.tap()
        let weights = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "actual-weight-"))
        XCTAssertTrue(weights.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(weights.count, 4)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "上次实际逐组-")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练目标-")).firstMatch.exists)
        let rirControls = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "rir-"))
        XCTAssertEqual(rirControls.count, 0, "历史确认计划不会开启日常训练的余力输入")
        XCTAssertFalse(app.buttons["第 1 组已完成"].exists)
        let finish = app.buttons["active-workout-finish"]
        XCTAssertTrue(finish.exists)
        XCTAssertFalse(finish.isHittable, "七动作长列表的开头不显示完成入口")
        attachCompletion(app, name: "phone-copy-20261109-ordinary-recording-top")
        reveal(finish, in: app)
        XCTAssertTrue(finish.isHittable)
        XCTAssertFalse(finish.isEnabled)
        XCTAssertLessThanOrEqual(finish.frame.maxY, app.xfitTabBar.frame.minY)
        attachCompletion(app, name: "phone-copy-20261109-scroll-finish-footer-bottom")
    }

    func testSeatedDipBilingualSearchUsesCanonicalActionAndCannotRestoreMergedDuplicate() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-seated-dip"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        let addExercise = app.xfitWorkoutAction("临时加动作")
        XCTAssertTrue(addExercise.waitForExistence(timeout: 10))
        addExercise.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("seated dip")

        let pickerOptions = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "exercise-picker-option-"))
        let standard = pickerOptions.matching(NSPredicate(
            format: "label BEGINSWITH %@", "坐姿器械臂屈伸"
        ))
        XCTAssertTrue(standard.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(standard.count, 1)
        let standardLabel = standard.firstMatch.label
        XCTAssertTrue(standardLabel.contains("Seated Dip"), standardLabel)
        XCTAssertTrue(standardLabel.contains("肱三头肌") && standardLabel.contains("胸部"), standardLabel)
        XCTAssertFalse(standardLabel.contains("Shoulder Press Machine") || standardLabel.contains("Unverified"), standardLabel)
        let merged = pickerOptions.matching(NSPredicate(format: "label BEGINSWITH %@", "seated dip")).firstMatch
        XCTAssertTrue(merged.waitForExistence(timeout: 5))
        XCTAssertTrue(merged.label.contains("已合并") && merged.label.contains("使用主动作"), merged.label)
        XCTAssertFalse(merged.label.contains("恢复"), "合并条目不能普通恢复成重复动作：\(merged.label)")

        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "seated dip".count))
        search.typeText("坐姿器械臂屈伸")
        XCTAssertTrue(standard.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(standard.count, 1)
        XCTAssertTrue(merged.waitForExistence(timeout: 5))
        let hideKeyboard = app.buttons["动作搜索-收起键盘"]
        if hideKeyboard.exists { hideKeyboard.tap() }
        merged.tap()
        XCTAssertTrue(app.navigationBars["本次设置"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["坐姿器械臂屈伸"].exists,
            "合并源应打开标准动作的设置，而不是恢复源UUID")
        let setCount = app.steppers.matching(NSPredicate(format: "label BEGINSWITH %@", "组数：")).firstMatch
        XCTAssertTrue(setCount.waitForExistence(timeout: 5))
        guard let configuredSetCount = Int(setCount.label.replacingOccurrences(of: "组数：", with: "")),
              (1...12).contains(configuredSetCount) else {
            return XCTFail("本次设置必须显示真实配置的组数：\(setCount.label)")
        }
        app.buttons["使用上次设置"].tap()
        let addedTitle = app.staticTexts["展开动作标题-坐姿器械臂屈伸"]
        reveal(addedTitle, in: app)
        XCTAssertEqual(app.textFields.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "actual-reps-坐姿器械臂屈伸-"
        )).count, configuredSetCount, "使用上次设置须按刚确认的组数添加一次，不受旧默认3组影响")
        for number in 1...configuredSetCount {
            XCTAssertTrue(app.textFields["actual-reps-坐姿器械臂屈伸-\(number)"].exists)
        }
        XCTAssertFalse(app.textFields["actual-reps-坐姿器械臂屈伸-\(configuredSetCount + 1)"].exists)
        XCTAssertFalse(app.textFields["actual-reps-seated dip-1"].exists)

        let addAgain = app.xfitWorkoutAction("临时加动作")
        XCTAssertTrue(addAgain.waitForExistence(timeout: 5))
        addAgain.tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("seated dip")
        XCTAssertTrue(app.staticTexts["没有找到“seated dip”"].waitForExistence(timeout: 5))
        XCTAssertFalse(standard.firstMatch.exists)
        XCTAssertFalse(merged.exists,
            "标准动作已加入本次后，其合并源也须排除，不能再加一份重复训练")
    }

    func testFailedWorkoutSaveStaysVisibleAfterBackAndTabSwitchThenRetryPersistsWithoutCompleting() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("保存失败注入只在模拟器的独立 UI 测试存储执行，不触及手机数据")
        #endif
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent", "--ui-testing-reset-store",
                               "--ui-testing-workout-save-failure"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForExistence(timeout: 10))
        let banner = app.staticTexts["训练保存失败提示"]
        XCTAssertFalse(banner.exists, "Initial workout preparation must not trigger the test failure")

        let weight = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "actual-weight-")).firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        let weightID = weight.identifier
        weight.tap()
        let old = (weight.value as? String) ?? ""
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        weight.typeText("25.125")
        let done = app.buttons["完成"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        done.tap()
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["操作失败"].exists, "Save failure must remain non-modal when leaving")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["继续训练"].waitForExistence(timeout: 5))
        XCTAssertTrue(banner.exists, "The failure must outlive the workout view")
        app.xfitTabButtons["饮食"].tap()
        XCTAssertTrue(app.buttons["饮食-拍照记餐"].waitForExistence(timeout: 5))
        XCTAssertTrue(banner.exists, "The failure must stay visible on another tab")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "workout-save-failure-after-back-and-tab"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["重试训练保存"].tap()
        XCTAssertTrue(banner.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["训练完成-实际总结"].exists)
        XCTAssertFalse(app.buttons["关闭训练完成反馈"].exists)
        app.xfitTabButtons["训练"].tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(app.textFields[weightID].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields[weightID].value as? String, "25.125")
        XCTAssertTrue(app.buttons["完成第 1 组"].firstMatch.exists)

        app.terminate()
        app.launchArguments = ["--ui-testing", "--ui-testing-persistent"]
        app.launch()
        XCTAssertTrue(resume.waitForExistence(timeout: 15))
        XCTAssertFalse(banner.exists)
        resume.tap()
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields[weightID].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields[weightID].value as? String, "25.125", "Explicit retry must save the actual value across restart")
        XCTAssertTrue(app.buttons["完成第 1 组"].firstMatch.exists)
        XCTAssertFalse(app.buttons["关闭训练完成反馈"].exists)
    }

    func testKeyboardHidesMainNavigationAndPreservesWorkoutInput() {
        verifyKeyboardNavigation(large: false)
    }

    func testKeyboardHidesMainNavigationAndPreservesWorkoutInputAtLargestTextSize() {
        verifyKeyboardNavigation(large: true)
    }

    private func verifyKeyboardNavigation(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history-prefill"]
        if large {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let training = app.buttons["主导航-训练"]
        XCTAssertTrue(training.waitForExistence(timeout: 15))
        XCTAssertTrue(training.isSelected)
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 5)); start.tap()
        let weight = app.textFields["actual-weight-杠铃卧推-1"]
        let reps = app.textFields["actual-reps-杠铃卧推-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 8))
        XCTAssertTrue(app.xfitTabBar.exists)
        XCTAssertTrue(training.isSelected)

        for (field, expected) in [(weight, "27.5"), (reps, "11")] {
            reveal(field, in: app)
            field.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
            XCTAssertTrue(app.xfitTabBar.waitForNonExistence(timeout: 5), "键盘显示时主导航必须整体隐藏")
            XCTAssertEqual(app.xfitTabButtons.count, 0, "隐藏导航不能保留可点击或辅助功能入口")
            let previous = field.value as? String ?? ""
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
            field.typeText(expected)
            XCTAssertEqual(field.value as? String, expected)
            attachCompletion(app, name: "keyboard-main-navigation-hidden-\(large ? "large" : "normal")-\(field.identifier)")
            let done = app.buttons["完成"].firstMatch
            XCTAssertTrue(done.isHittable, "保留键盘完成收起入口")
            done.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.xfitTabBar.waitForExistence(timeout: 5))
            XCTAssertTrue(training.isSelected, "收起键盘后恢复原选中页")
            XCTAssertEqual(app.xfitTabButtons.count, 5)
            XCTAssertEqual(field.value as? String, expected, "显隐导航不能丢失录入值")
        }

        let notesToggle = app.buttons["动作备注入口-杠铃卧推"]
        reveal(notesToggle, in: app); notesToggle.tap()
        let notes = app.textViews["动作备注-杠铃卧推"]
        reveal(notes, in: app); notes.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.xfitTabBar.waitForNonExistence(timeout: 5))
        notes.typeText("keyboard icon check")
        XCTAssertTrue((notes.value as? String)?.contains("keyboard icon check") == true)
        app.scrollViews["active-workout-scroll"].swipeDown()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.xfitTabBar.waitForExistence(timeout: 5))
        XCTAssertTrue(training.isSelected)

        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5)); resume.tap()
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        reveal(weight, in: app)
        XCTAssertEqual(weight.value as? String, "27.5")
        XCTAssertEqual(reps.value as? String, "11")
        XCTAssertTrue(notesToggle.label.contains("keyboard icon check"))
        XCTAssertEqual(app.buttons["完成第 1 组"].firstMatch.value as? String, "未完成")
        XCTAssertTrue(training.isSelected)
        attachCompletion(app, name: large ? "keyboard-main-navigation-restored-large" : "keyboard-main-navigation-restored-normal")
    }

    func testExerciseNoteStaysAboveKeyboardAndPersistsOnResume() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()

        let scroll = app.scrollViews["active-workout-scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 8))
        let toggle = app.buttons["动作备注入口-杠铃卧推"]
        reveal(toggle, in: app)
        toggle.tap()

        let note = app.textViews["动作备注-杠铃卧推"]
        let keyboard = app.keyboards.firstMatch
        let original = "Black band 1"
        let addition = " with control"
        let insertionPoint = note.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.18))
        func dismissNoteKeyboard() {
            scroll.swipeDown()
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        }

        reveal(note, in: app)
        insertionPoint.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        note.typeText(original)
        dismissNoteKeyboard()
        XCTAssertTrue(toggle.label.contains(original))

        reveal(note, in: app)
        let navigation = app.navigationBars.firstMatch
        let tabBar = app.xfitTabBar
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        let top = max(scroll.frame.minY, navigation.frame.maxY)
        let bottom = min(scroll.frame.maxY, tabBar.frame.minY)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let anchor = origin.withOffset(CGVector(dx: scroll.frame.midX - app.frame.minX, dy: (top + bottom) / 2 - app.frame.minY))
        let visibleBottomGap: ClosedRange<CGFloat> = 8...72
        for _ in 0..<5 {
            let gap = bottom - note.frame.maxY
            if visibleBottomGap.contains(gap) { break }
            let distance = min(max(gap - 25, -(bottom - top) * 0.4), (bottom - top) * 0.4)
            anchor.press(forDuration: 0.05, thenDragTo: anchor.withOffset(CGVector(dx: 0, dy: distance)),
                withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        let beforeFocus = note.frame
        XCTAssertTrue(note.isHittable && visibleBottomGap.contains(bottom - beforeFocus.maxY),
            "备注输入框必须先完整显示在视口底部附近，当前间距 \(bottom - beforeFocus.maxY)")
        XCTAssertEqual(note.value as? String, original)

        insertionPoint.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let editor = note.frame
            return keyboard.exists && note.isHittable
                && editor.minY >= max(scroll.frame.minY, navigation.frame.maxY)
                && editor.maxY <= min(scroll.frame.maxY, keyboard.frame.minY)
        }, object: nil)
        let result = XCTWaiter.wait(for: [visible], timeout: 4)
        attachCompletion(app, name: "exercise-note-keyboard-after-focus")
        XCTAssertTrue(keyboard.frame.contains(CGPoint(x: beforeFocus.midX, y: beforeFocus.midY)),
            "键盘应覆盖点按前的备注位置，备注 \(beforeFocus)，键盘 \(keyboard.frame)")
        XCTAssertEqual(result, .completed,
            "点按后备注框应完整显示在键盘上方，备注 \(note.frame)，键盘 \(keyboard.frame)")

        note.typeText(addition)
        dismissNoteKeyboard()
        navigation.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        reveal(toggle, in: app)
        if !note.exists { toggle.tap() }
        reveal(note, in: app)
        XCTAssertEqual(note.value as? String, original + addition)
        attachCompletion(app, name: "exercise-note-after-resuming")
    }

    func testFinishFooterScrollsWithWorkoutAndRemainsReachableAfterKeyboardAndReentry() {
        verifyScrollableFinishFooter(large: false)
    }

    func testFinishFooterScrollsAndRemainsReachableAtLargestTextSize() {
        verifyScrollableFinishFooter(large: true)
    }

    func testFinishFooterIsNaturallyVisibleWhenCollapsedWorkoutFitsViewport() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-daily-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        XCTAssertTrue(app.textFields["actual-weight-预填测试推胸-1"].waitForExistence(timeout: 8))
        let collapse = app.buttons["折叠"].firstMatch
        XCTAssertTrue(collapse.isHittable); collapse.tap()
        let finish = app.buttons["active-workout-finish"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        XCTAssertTrue(finish.isHittable, "短列表中的完成入口自然进入视口")
        XCTAssertFalse(finish.isEnabled)
        XCTAssertGreaterThanOrEqual(finish.frame.height, 54)
        XCTAssertLessThanOrEqual(finish.frame.maxY, app.xfitTabBar.frame.minY)
        attachCompletion(app, name: "finish-footer-short-list")
    }

    private func verifyScrollableFinishFooter(large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history-prefill"]
        if large {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let scroll = app.scrollViews["active-workout-scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 8))
        let finish = app.buttons["active-workout-finish"]
        XCTAssertTrue(finish.waitForExistence(timeout: 8))
        XCTAssertFalse(finish.isHittable, "长列表开头不常驻完成入口")
        XCTAssertFalse(finish.isEnabled, "没有完成组时仍不能结束训练")
        XCTAssertFalse(app.buttons["结束本次训练"].exists, "只保留列表末尾的主完成入口")
        let initialFrame = finish.frame
        let completeSet = app.buttons["完成第 1 组"].firstMatch
        reveal(completeSet, in: app); completeSet.tap()
        XCTAssertTrue(app.buttons["第 1 组已完成"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(finish.isEnabled)
        let distanceToFooter = finish.frame.minY - app.xfitTabBar.frame.minY
        XCTAssertGreaterThan(distanceToFooter, 0, "完成一组后入口仍在长列表末尾")
        let middleOffset = min(CGFloat(90), distanceToFooter / 4)
        let middle = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        middle.press(forDuration: 0.1,
            thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -middleOffset)),
            withVelocity: XCUIGestureVelocity(rawValue: 60), thenHoldForDuration: 0.5)
        XCTAssertFalse(finish.isHittable, "列表中段不常驻完成入口")
        attachCompletion(app, name: large ? "finish-footer-middle-large" : "finish-footer-middle-normal")
        reveal(finish, in: app)
        XCTAssertTrue(finish.isHittable)
        XCTAssertLessThan(finish.frame.minY, initialFrame.minY, "完成入口随列表移动")
        XCTAssertGreaterThanOrEqual(finish.frame.height, 54)
        XCTAssertGreaterThanOrEqual(finish.frame.width, app.frame.width - 48)
        XCTAssertLessThanOrEqual(finish.frame.maxY, app.xfitTabBar.frame.minY)
        XCTAssertTrue(app.descendants(matching: .any)["active-workout-finish-footer"].firstMatch.exists)
        attachCompletion(app, name: large ? "finish-footer-bottom-large" : "finish-footer-bottom-normal")
        reveal(app.staticTexts["1/12 组"], in: app)
        XCTAssertFalse(finish.isHittable, "向上回到列表开头后完成入口离开视口")
        reveal(finish, in: app); finish.tap()
        let confirmation = app.buttons["完成训练"].firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "未勾选的组不会计入训练容量")).firstMatch.exists)
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["继续记录", "取消", "Cancel"])).firstMatch
        if cancel.exists {
            cancel.tap()
        } else {
            let dismiss = app.otherElements["PopoverDismissRegion"]
            XCTAssertTrue(dismiss.exists, "原生弹出式确认必须提供点空白取消的区域")
            dismiss.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.08)).tap()
        }
        reveal(finish, in: app)
        XCTAssertTrue(finish.isHittable)
        XCTAssertEqual(finish.value as? String, "已完成 1 组，共 12 组", "取消不能将其他组补记为完成")
        XCTAssertFalse(app.staticTexts["本次进度"].exists, "进度并入按钮，不再单占一行")
        XCTAssertFalse(app.buttons["放弃本次训练"].exists, "正文不再有第二套退出区")

        let nextWeight = app.textFields["actual-weight-杠铃卧推-2"]
        reveal(nextWeight, in: app); nextWeight.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        XCTAssertFalse(finish.exists, "键盘录入期间收起完成区，给输入留出空间")
        let keyboardDone = app.buttons["完成"].firstMatch
        XCTAssertTrue(keyboardDone.isHittable); keyboardDone.tap()
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        reveal(finish, in: app)
        XCTAssertTrue(finish.isHittable)
        XCTAssertLessThanOrEqual(finish.frame.maxY, app.xfitTabBar.frame.minY)
        XCTAssertEqual(finish.value as? String, "已完成 1 组，共 12 组")
        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        let dates = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
        XCTAssertTrue(dates.allElementsBoundByIndex.contains {
            $0.isSelected && $0.label.contains("训练进行中")
        })
        resume.tap()
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        reveal(finish, in: app)
        XCTAssertTrue(finish.isHittable)
        XCTAssertEqual(finish.value as? String, "已完成 1 组，共 12 组", "返回再进入保留真实完成组数")
        attachCompletion(app, name: large ? "finish-footer-keyboard-reentry-large" : "finish-footer-keyboard-reentry-normal")
    }

    func testDiscardInMoreMenuKeepsOriginalConfirmationAndCanCancelOrExit() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-history-prefill"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-杠铃卧推-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 8)); weight.tap()
        let original = (weight.value as? String) ?? ""
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + "27.5")
        app.buttons["完成"].firstMatch.tap()
        XCTAssertFalse(app.buttons["放弃本次训练"].exists)
        let more = app.buttons["训练更多操作"]
        more.tap()
        XCTAssertTrue(app.buttons["动作列表与排序"].exists)
        XCTAssertTrue(app.buttons["临时加动作"].exists)
        let discard = app.buttons["放弃本次训练"]
        XCTAssertTrue(discard.waitForExistence(timeout: 3)); discard.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@",
            "本次训练不会计入历史和统计，原训练日程会恢复为等待开始")).firstMatch.waitForExistence(timeout: 3))
        let cancel = app.buttons["继续训练"].firstMatch
        if cancel.exists { cancel.tap() }
        else {
            let dismiss = app.otherElements["PopoverDismissRegion"]
            XCTAssertTrue(dismiss.exists)
            dismiss.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.08)).tap()
        }
        XCTAssertEqual(weight.value as? String, "27.5", "取消放弃保留已输入的实际重量")
        let finish = app.buttons["active-workout-finish"]
        reveal(finish, in: app)
        XCTAssertTrue(finish.isHittable)
        attachCompletion(app, name: "green-finish-discard-cancelled")
        more.tap(); discard.tap()
        app.buttons["放弃并退出"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 8), "放弃后原安排恢复等待开始")
        XCTAssertFalse(app.buttons["继续训练"].exists)
        XCTAssertFalse(app.buttons["关闭训练完成反馈"].exists, "放弃不算完成")
    }

    func testFinishingPartialWorkoutShowsSavedActualSummaryAndCanCloseIt() {
        let app = XCUIApplication()
        finishOneWorkingSet(in: app)
        let summary = app.staticTexts["训练完成-实际总结"]
        XCTAssertTrue(summary.waitForExistence(timeout: 3))
        XCTAssertTrue(summary.label.hasPrefix("1 个工作组"))
        XCTAssertTrue(app.staticTexts["本次训练已记录"].exists)
        let card = app.descendants(matching: .any)["训练完成-卡片"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 1))
        let close = app.buttons["关闭训练完成反馈"]
        XCTAssertTrue(close.isEnabled && close.isHittable)
        let done = app.buttons["训练完成-完成按钮"]
        XCTAssertTrue(done.isEnabled && done.isHittable)
        let closeFrame = close.frame
        let doneFrame = done.frame
        let summaryFrame = summary.frame
        XCTAssertGreaterThanOrEqual(closeFrame.width, 44)
        XCTAssertGreaterThanOrEqual(closeFrame.height, 44)
        XCTAssertGreaterThanOrEqual(doneFrame.height, 54)
        XCTAssertEqual(doneFrame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(summaryFrame.midX, app.frame.midX, accuracy: 2)
        XCTAssertGreaterThanOrEqual(doneFrame.minX, app.frame.minX + 20)
        XCTAssertLessThanOrEqual(doneFrame.maxX, app.frame.maxX - 20)
        XCTAssertLessThanOrEqual(abs(closeFrame.union(doneFrame).midY - app.frame.midY), app.frame.height * 0.05,
            "可见完成反馈应位于屏幕中央，不回到顶部横幅")
        XCTAssertFalse(app.buttons["主导航-饮食"].isHittable, "玻璃浮层期间不得误触底部导航")
        attachCompletion(app, name: "completion-centered-glass")
        close.tap()
        XCTAssertTrue(app.buttons["训练-日期菜单"].waitForExistence(timeout: 5))
        XCTAssertFalse(summary.exists)
        XCTAssertEqual(app.staticTexts["训练-当天状态"].label, "已记录 1/12 组",
            "训练卡片保留实际记录组数")
        let dates = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
        XCTAssertTrue(dates.allElementsBoundByIndex.contains {
            $0.isSelected && $0.label.contains("训练已结束，已记录 1/12 组")
        })
        attachCompletion(app, name: "completion-home-date-marker")
    }

    func testCompletionFireworksRecordingAndDoneReturnsToTraining() {
        let app = XCUIApplication()
        finishOneWorkingSet(in: app, arguments: ["--ui-testing-animations"])
        let summary = app.staticTexts["训练完成-实际总结"]
        XCTAssertTrue(summary.waitForExistence(timeout: 3))
        XCTAssertTrue(summary.label.hasPrefix("1 个工作组"))
        attachCompletion(app, name: "completion-fireworks-running")
        Thread.sleep(forTimeInterval: 2)
        let done = app.buttons["训练完成-完成按钮"]
        XCTAssertTrue(done.isHittable)
        done.tap()
        XCTAssertTrue(app.buttons["训练-日期菜单"].waitForExistence(timeout: 5))
        XCTAssertFalse(summary.exists)
        XCTAssertEqual(app.staticTexts["训练-当天状态"].label, "已记录 1/12 组")
    }

    func testCompletionAtLargestTypeKeepsCloseAndDoneReachable() {
        let app = XCUIApplication()
        finishOneWorkingSet(in: app, arguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        let summary = app.staticTexts["训练完成-实际总结"]
        XCTAssertTrue(summary.waitForExistence(timeout: 3))
        let close = app.buttons["关闭训练完成反馈"]
        XCTAssertTrue(close.isHittable)
        let done = app.buttons["训练完成-完成按钮"]
        let content = app.scrollViews["训练完成-内容滚动"]
        for _ in 0..<3 {
            if done.isHittable { break }
            XCTAssertTrue(content.exists, "大字号溢出时卡片内容必须可滚动")
            content.swipeUp()
        }
        XCTAssertTrue(done.isHittable)
        XCTAssertTrue(close.isHittable, "滚动卡片不能带走关闭入口")
        attachCompletion(app, name: "completion-largest-type")
        done.tap()
        XCTAssertTrue(app.buttons["训练-日期菜单"].waitForExistence(timeout: 5))
    }

    private func finishOneWorkingSet(in app: XCUIApplication, arguments: [String] = []) {
        app.launchArguments = ["--ui-testing"] + arguments
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        let completeSet = app.buttons["完成第 1 组"].firstMatch
        reveal(completeSet, in: app)
        completeSet.tap()
        XCTAssertTrue(app.buttons["第 1 组已完成"].firstMatch.waitForExistence(timeout: 5))
        let finish = app.buttons["active-workout-finish"]
        reveal(finish, in: app)
        XCTAssertTrue(finish.isHittable, "滚到列表末尾可完成训练")
        finish.tap()
        let confirm = app.buttons["完成训练"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
    }

    private func attachCompletion(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func assertSourceDayMenu(_ app: XCUIApplication) {
        XCTAssertTrue(app.navigationBars["训练菜单"].waitForExistence(timeout: 5))
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd"
        XCTAssertTrue(app.descendants(matching: .any)["日期菜单-" + formatter.string(from: Date())].exists)
    }

    private func openTrainingPlan(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["主导航-我的"].waitForExistence(timeout: 15))
        app.buttons["主导航-我的"].tap()
        let management = app.buttons["模板与动作"]
        reveal(management, in: app); management.tap()
        let plans = app.buttons["训练管理-训练编排导入"]
        XCTAssertTrue(plans.waitForExistence(timeout: 5))
        reveal(plans, in: app); plans.tap()
        XCTAssertTrue(app.navigationBars["训练编排"].waitForExistence(timeout: 5))
    }

    private func markFirstSetForPR(_ exerciseName: String, in app: XCUIApplication) {
        let details = app.buttons["active-exercise-details-\(exerciseName)"]
        reveal(details, in: app); details.tap()
        let menu = app.buttons["active-pr-tests-\(exerciseName)"]
        reveal(menu, in: app); menu.tap()
        let set = app.buttons["pr-test-set-1"].firstMatch
        XCTAssertTrue(set.waitForExistence(timeout: 5)); set.tap()
        XCTAssertTrue(app.scrollViews["workout-exercise-details-scroll"].waitForNonExistence(timeout: 5))
    }

    private func closeExerciseDetails(in app: XCUIApplication) {
        let close = app.buttons["关闭动作详情"]
        XCTAssertTrue(close.waitForExistence(timeout: 5)); close.tap()
        XCTAssertTrue(app.scrollViews["workout-exercise-details-scroll"].waitForNonExistence(timeout: 5))
    }

    private func assertExerciseActionGroup(named name: String, in app: XCUIApplication) {
        let controls = [app.buttons["active-add-set-\(name)"], app.buttons["active-reduce-set-\(name)"],
            app.buttons["动作备注入口-\(name)"]]
        reveal(controls[0], in: app)
        let top = app.navigationBars.firstMatch.frame.maxY + 8
        let bottom = app.xfitTabBar.frame.minY - 8
        for control in controls {
            XCTAssertTrue(control.exists && control.isHittable)
            XCTAssertGreaterThanOrEqual(control.frame.height, 48)
            XCTAssertGreaterThanOrEqual(control.frame.width, 44)
            XCTAssertGreaterThanOrEqual(control.frame.minY, top)
            XCTAssertLessThanOrEqual(control.frame.maxY, bottom)
            XCTAssertEqual(control.frame.midY, controls[0].frame.midY, accuracy: 2)
            XCTAssertEqual(control.frame.height, controls[0].frame.height, accuracy: 2)
            XCTAssertEqual(control.frame.width, controls[0].frame.width, accuracy: 2)
        }
        XCTAssertLessThanOrEqual(controls[0].frame.maxX, controls[1].frame.minX)
        XCTAssertLessThanOrEqual(controls[1].frame.maxX, controls[2].frame.minX)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let detailsScroll = app.scrollViews["workout-exercise-details-scroll"].firstMatch
        let inDetails = detailsScroll.exists
        let scroll = inDetails ? detailsScroll : app.scrollViews["active-workout-scroll"].firstMatch
        let navigationBar = inDetails ? app.navigationBars["动作详情"] : app.navigationBars.firstMatch
        let top = navigationBar.exists ? navigationBar.frame.maxY + 8 : app.frame.minY + 68
        let tabBar = app.xfitTabBar
        let bottom = (inDetails || !tabBar.exists ? app.frame.maxY : tabBar.frame.minY) - 8
        for _ in 0..<16 {
            if element.exists && element.isHittable && element.frame.minY >= top && element.frame.maxY < bottom { return }
            let needsDown = element.exists && element.frame.minY < top
            if scroll.exists {
                let visibleBottom = min(scroll.frame.maxY - 8, bottom)
                let middle = (max(scroll.frame.minY, top) + visibleBottom) / 2
                let step = min(CGFloat(90), (visibleBottom - top) * 0.2)
                let origin = app.coordinate(withNormalizedOffset: .zero)
                let from = origin.withOffset(CGVector(dx: scroll.frame.midX, dy: middle + (needsDown ? -step : step)))
                let to = origin.withOffset(CGVector(dx: scroll.frame.midX, dy: middle + (needsDown ? step : -step)))
                from.press(forDuration: 0.05, thenDragTo: to)
            } else if needsDown { app.swipeDown() }
            else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable && element.frame.minY >= top && element.frame.maxY < bottom)
    }

    func testForegroundHomeReturnsToTodayWithoutEndingAnUnfinishedWorkout() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        let resume = app.buttons["继续训练"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        let days = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
        guard let todayID = days.allElementsBoundByIndex.first(where: { $0.isSelected })?.identifier,
              let otherDay = visibleEarlierDay(app, selectedID: todayID) else {
            return XCTFail("周历必须提供当前日期和可选择的其他日期")
        }
        let today = app.buttons[todayID]
        let chosenID = otherDay.identifier
        otherDay.tap()
        XCTAssertTrue(otherDay.isSelected)
        XCTAssertEqual(days.allElementsBoundByIndex.first(where: { $0.isSelected })?.identifier, chosenID)

        XCUIDevice.shared.press(.home)
        app.activate()

        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        let isToday = NSPredicate(format: "isSelected == true")
        expectation(for: isToday, evaluatedWith: today)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(days.allElementsBoundByIndex.first(where: { $0.isSelected })?.identifier, todayID)
        XCTAssertFalse(app.buttons["关闭训练完成反馈"].exists)
        resume.tap()
        XCTAssertTrue(app.scrollViews["active-workout-scroll"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["完成第 1 组"].firstMatch.exists,
            "回前台只刷新首页日期，不结束训练或标记实际组完成")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        otherDay.tap()
        XCTAssertTrue(otherDay.isSelected)
        XCTAssertEqual(days.allElementsBoundByIndex.first(where: { $0.isSelected })?.identifier, chosenID)
        app.buttons["训练日程"].tap()
        XCTAssertTrue(app.navigationBars["训练日程"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.navigationBars["训练日程"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        expectation(for: isToday, evaluatedWith: today)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(days.allElementsBoundByIndex.first(where: { $0.isSelected })?.identifier, todayID,
            "排期页面回前台也须回到今天，不能被库里的未结束训练阻断")
    }

    func testTodayButtonAndScheduleReturnPreserveChosenDayUntilExplicitToday() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview"]
        app.launch()
        let days = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
        XCTAssertTrue(days.firstMatch.waitForExistence(timeout: 15))
        guard let originalID = days.allElementsBoundByIndex.first(where: { $0.isSelected })?.identifier,
              let otherDay = visibleEarlierDay(app, selectedID: originalID) else {
            return XCTFail("周历必须提供可选择的其他日期")
        }
        let originalDay = app.buttons[originalID]
        otherDay.tap()
        XCTAssertTrue(otherDay.isSelected)
        app.buttons["训练日程"].tap()
        XCTAssertTrue(app.navigationBars["训练日程"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["日程-回到今天"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(otherDay.isSelected, "从日程返回不能重置用户选中的历史日期")
        app.buttons["训练-回到今天"].tap()
        XCTAssertTrue(originalDay.isSelected)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "training-fixture-local-today-and-shared-date"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func visibleEarlierDay(_ app: XCUIApplication, selectedID: String) -> XCUIElement? {
        let strip = app.scrollViews["训练日期滚动"]
        guard strip.exists else { return nil }
        let rounding = max(abs(strip.frame.maxX), abs(strip.frame.maxY)).ulp * 8
        let viewport = strip.frame.insetBy(dx: -rounding, dy: -rounding)
        let days = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "训练日期-"))
        guard let identifier = days.allElementsBoundByIndex.first(where: {
            $0.identifier < selectedID && !$0.isSelected && $0.isHittable && viewport.contains($0.frame)
        })?.identifier else { return nil }
        return app.buttons[identifier]
    }
}
