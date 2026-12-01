import XCTest

final class ExerciseDisplayNamesUITests: XCTestCase {
    private let curlID = "62B46047-BCE1-45F0-B53E-73A58771C9F9"
    private let pendingCurlID = "F4BEA1AD-7CE9-490F-B333-6928F25C417D"

    override func setUpWithError() throws { continueAfterFailure = false }

    func testPersonalLibraryAndPickerUseSameReviewedNamesAndKeepRawEditField() {
        verifyLibraryAndPicker(largestType: false)
    }

    func testPersonalLibraryAndPickerRemainUsableAtLargestType() {
        verifyLibraryAndPicker(largestType: true)
    }

    func testActiveWorkoutAndDetailsKeepRawLookupsAndActualValues() {
        let app = launchFixture()
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let title = app.staticTexts["展开动作标题-Leg Curl"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertTrue(title.label.contains("站姿腿弯举"))
        XCTAssertFalse(title.label.contains("坐姿"))
        let weight = app.textFields["actual-weight-Leg Curl-1"]
        reveal(weight, in: app)
        XCTAssertEqual(weight.value as? String, "12.5")
        XCTAssertEqual(app.textFields["actual-reps-Leg Curl-1"].value as? String, "8")
        XCTAssertFalse(app.buttons["rir-Leg Curl-1"].exists)
        capture("display-names-active-standing-curl", in: app)
        let details = app.buttons["active-exercise-details-Leg Curl"]
        reveal(details, in: app); details.tap()
        let source = app.staticTexts["个人动作显示名"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertEqual(source.label, "站姿腿弯举")
        let provenance = app.buttons["动作原始记录-Leg Curl"]
        reveal(provenance, in: app); provenance.tap()
        XCTAssertTrue(app.staticTexts["个人动作原始名称"].exists || app.otherElements["个人动作原始名称"].exists)
        capture("display-names-active-source", in: app)
        let explanation = app.buttons["动作说明与演示"]
        reveal(explanation, in: app, below: app.navigationBars["动作详情"])
        explanation.tap()
        XCTAssertTrue(app.navigationBars["动作说明"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["个人动作显示名"].firstMatch.label, "站姿腿弯举")
        app.buttons["完成"].firstMatch.tap()
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertEqual(weight.value as? String, "12.5")
        XCTAssertFalse(app.buttons["rir-Leg Curl-1"].exists)
    }

    func testHistoryEditorAndNewHistoricalEntryUseReviewedTitleWithoutChangingValues() {
        let app = launchFixture()
        let mine = app.buttons["主导航-我的"]
        XCTAssertTrue(mine.waitForExistence(timeout: 15)); mine.tap()
        app.buttons["训练历史"].tap()
        let history = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "个人名称历史")).firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 5)); history.tap()
        XCTAssertTrue(app.staticTexts["站姿腿弯举"].firstMatch.waitForExistence(timeout: 5))
        capture("display-names-history", in: app)
        app.buttons["编辑历史"].tap()
        XCTAssertTrue(app.navigationBars["编辑历史训练"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["站姿腿弯举"].firstMatch.exists)
        let weight = app.textFields["kg"].firstMatch
        reveal(weight, in: app)
        XCTAssertEqual(weight.value as? String, "12.5")
        XCTAssertEqual(app.textFields["历史编辑-Leg Curl-第1组-重量"].value as? String, "8")
        app.buttons["取消"].firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        let supplement = app.buttons["补录"]
        XCTAssertTrue(supplement.waitForExistence(timeout: 5)); supplement.tap()
        let add = app.buttons["添加动作"]
        reveal(add, in: app); add.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5)); replace(search, with: "站姿腿弯举", in: app)
        let selection = app.buttons["exercise-picker-option-" + curlID]
        XCTAssertTrue(selection.waitForExistence(timeout: 5)); reveal(selection, in: app); selection.tap()
        XCTAssertTrue(app.staticTexts["站姿腿弯举"].firstMatch.waitForExistence(timeout: 5))
        capture("display-names-historical-entry", in: app)
        app.buttons["取消"].firstMatch.tap()
    }

    func testNormalRealCopyPreviewUsesNoFixtureArgumentsAndKeepsNovember11Draft() throws {
        guard ProcessInfo.processInfo.environment["XFIT_LOCAL_CATALOG_PREVIEW"] == "1" else {
            throw XCTSkip("仅对根任务准备的真实手机副本显式运行")
        }
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        let day = app.buttons["训练日期-2026-11-11"]
        XCTAssertTrue(day.waitForExistence(timeout: 20)); reveal(day, in: app); day.tap()
        let resume = app.buttons["继续训练"]
        let start = app.buttons["开始训练"]
        if resume.waitForExistence(timeout: 5) { resume.tap() }
        else { XCTAssertTrue(start.waitForExistence(timeout: 5)); start.tap() }
        let raw = "Leg Curl（本次变式待确认）"
        let toggle = app.buttons["切换动作-" + raw]
        let expanded = app.staticTexts["展开动作标题-" + raw]
        if !expanded.exists { reveal(toggle, in: app); XCTAssertTrue(toggle.exists); toggle.tap() }
        reveal(expanded, in: app)
        XCTAssertTrue(expanded.label.contains("站姿腿弯举"))
        XCTAssertFalse(expanded.label.contains("待确认"))
        let weight = app.textFields["actual-weight-" + raw + "-1"]
        let reps = app.textFields["actual-reps-" + raw + "-1"]
        let rir = app.buttons["rir-" + raw + "-1"]
        reveal(weight, in: app)
        let originalWeight = weight.value as? String
        let originalReps = reps.value as? String
        XCTAssertEqual(originalWeight, "20")
        XCTAssertEqual(originalReps, "14")
        XCTAssertFalse(rir.exists)
        for (index, expected) in [("20", "14"), ("25", "12"), ("30", "10"), ("35", "6")].enumerated() {
            let rowWeight = app.textFields["actual-weight-" + raw + "-\(index + 1)"]
            reveal(rowWeight, in: app)
            XCTAssertEqual(rowWeight.value as? String, expected.0)
            XCTAssertEqual(app.textFields["actual-reps-" + raw + "-\(index + 1)"].value as? String, expected.1)
            XCTAssertFalse(app.buttons["rir-" + raw + "-\(index + 1)"].exists)
        }
        reveal(expanded, in: app)
        capture("real-copy-nov11-standing-curl", in: app)
        let detail = app.buttons["active-exercise-details-" + raw]
        reveal(detail, in: app); detail.tap()
        XCTAssertEqual(app.staticTexts["个人动作显示名"].firstMatch.label, "站姿腿弯举")
        capture("real-copy-nov11-standing-curl-source", in: app)
        let finalHistory = app.descendants(matching: .any)["详情历史组-" + raw + "-4"].firstMatch
        reveal(finalHistory, in: app)
        XCTAssertTrue(finalHistory.label.contains("35 kg × 6"))
        let plan = app.buttons["详情本次计划-" + raw]
        reveal(plan, in: app); plan.tap()
        let finalTarget = app.staticTexts["完整训练目标-" + raw + "-4"]
        reveal(finalTarget, in: app)
        XCTAssertTrue(finalTarget.label.contains("30 × 8") && finalTarget.label.contains("休息"))
        XCTAssertFalse(finalTarget.label.contains("RIR"))
        capture("real-copy-nov11-standing-curl-plan", in: app)
        let provenance = app.buttons["动作原始记录-" + raw]
        reveal(provenance, in: app); provenance.tap()
        let original = app.staticTexts["训练说明全文-" + raw]
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        XCTAssertTrue(original.label.contains("旧两种侧别仍unknown"))
        XCTAssertEqual(app.staticTexts["个人动作原始名称"].label, raw)
        app.buttons["关闭动作详情"].tap()
        reveal(weight, in: app)
        XCTAssertEqual(weight.value as? String, originalWeight)
        XCTAssertEqual(reps.value as? String, originalReps)
        XCTAssertFalse(rir.exists)
        app.navigationBars.buttons.firstMatch.tap()
    }

    private func verifyLibraryAndPicker(largestType: Bool) {
        let app = launchFixture(largestType: largestType)
        let mine = app.buttons["主导航-我的"]
        XCTAssertTrue(mine.waitForExistence(timeout: 15)); mine.tap()
        app.buttons["模板与动作"].tap()
        let library = app.buttons["动作库入口"]
        reveal(library, in: app); library.tap()
        let search = app.textFields["exercise-library-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5)); replace(search, with: "Leg Curl", in: app)
        let title = app.staticTexts["exercise-name-Leg Curl"]
        reveal(title, in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5)); XCTAssertEqual(title.label, "站姿腿弯举")
        replace(search, with: "站姿腿弯举", in: app)
        reveal(title, in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        capture(largestType ? "display-names-library-largest" : "display-names-library", in: app)
        let menu = app.buttons["exercise-menu-Leg Curl"]
        reveal(menu, in: app); menu.tap(); app.buttons["编辑动作"].tap()
        XCTAssertEqual(app.textFields["动作名称"].value as? String, "Leg Curl")
        XCTAssertEqual(app.staticTexts["个人动作显示名"].firstMatch.label, "站姿腿弯举")
        app.buttons["取消"].firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        let templates = app.buttons["专项模板入口"]
        reveal(templates, in: app); templates.tap()
        let newTemplate = app.buttons["新建专项模板"]
        reveal(newTemplate, in: app); newTemplate.tap()
        let addAction = app.buttons["模板添加动作"]
        reveal(addAction, in: app); addAction.tap()
        let pickerSearch = app.searchFields.firstMatch
        XCTAssertTrue(pickerSearch.waitForExistence(timeout: 5))
        replace(pickerSearch, with: "Leg Curl", in: app)
        let first = app.buttons["exercise-picker-option-" + curlID]
        let second = app.buttons["exercise-picker-option-" + pendingCurlID]
        revealInPicker(first, scrollingUp: true, in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.label.contains("站姿腿弯举"))
        revealInPicker(second, scrollingUp: true, in: app)
        XCTAssertTrue(second.exists)
        revealInPicker(pickerSearch, scrollingUp: false, in: app)
        replace(pickerSearch, with: "站姿腿弯举", in: app)
        revealInPicker(first, scrollingUp: true, in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        revealInPicker(second, scrollingUp: true, in: app)
        XCTAssertTrue(second.exists)
        capture(largestType ? "display-names-picker-largest" : "display-names-picker", in: app)
        revealInPicker(pickerSearch, scrollingUp: false, in: app)
        revealInPicker(first, scrollingUp: true, in: app); first.tap()
        XCTAssertTrue(app.staticTexts["站姿腿弯举"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["取消"].firstMatch.tap()
    }

    func testSelectionPickerUnifiesAliasesAndExcludesTheWholeChosenGroup() {
        let app = launchFixture(selection: true)
        openNewTemplatePicker(in: app)
        let search = app.searchFields.firstMatch
        let primary = app.buttons["exercise-picker-option-96CEEEA6-01FF-49CF-8B5C-4DB411207B19"]
        let alias = app.buttons["exercise-picker-option-F4EDE59A-9061-48B9-97E1-C7F3677615F5"]
        let third = app.buttons["exercise-picker-option-5D749DD6-3353-4E6A-BCD8-2D071DC3BB23"]
        replace(search, with: "Dumbbell Side Pull", in: app)
        revealInPicker(primary, scrollingUp: true, in: app)
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        XCTAssertFalse(alias.exists)
        capture("selection-old-english-one-entry", in: app)
        replace(search, with: "站姿侧平举", in: app)
        revealInPicker(primary, scrollingUp: true, in: app)
        XCTAssertTrue(primary.exists)
        XCTAssertFalse(third.exists)
        capture("selection-all-confirmed-raises-one-entry", in: app)
        primary.tap()
        let add = app.buttons["模板添加动作"]
        reveal(add, in: app); add.tap()
        let nextSearch = app.searchFields.firstMatch
        replace(nextSearch, with: "Dumbbell Side Pull", in: app)
        XCTAssertTrue(primary.waitForNonExistence(timeout: 5))
        XCTAssertFalse(alias.exists)
        replace(nextSearch, with: "站姿侧平举", in: app)
        XCTAssertTrue(third.waitForNonExistence(timeout: 5))
        XCTAssertFalse(primary.exists)
        capture("selection-group-excluded-after-adding", in: app)
        app.buttons["取消"].firstMatch.tap()
        app.buttons["取消"].firstMatch.tap()
    }

    func testReplacementPickerHasOneConfirmedEntryAndCancellationKeepsOriginalInputs() {
        let app = launchFixture(selection: true)
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let replaceAction = app.buttons["active-replace-exercise-Leg Curl"]
        reveal(replaceAction, in: app); replaceAction.tap()
        let warning = app.alerts["剩余组已有输入"]
        if warning.waitForExistence(timeout: 1) { warning.buttons["继续选择替换动作"].tap() }
        XCTAssertTrue(app.navigationBars["替换剩余动作"].waitForExistence(timeout: 5))
        let search = app.searchFields.firstMatch
        replace(search, with: "Dumbbell Side Pull", in: app)
        let primary = app.buttons["exercise-picker-option-96CEEEA6-01FF-49CF-8B5C-4DB411207B19"]
        reveal(primary, in: app)
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["exercise-picker-option-F4EDE59A-9061-48B9-97E1-C7F3677615F5"].exists)
        capture("selection-replacement-one-entry", in: app)
        app.buttons["取消"].firstMatch.tap()
        let weight = app.textFields["actual-weight-Leg Curl-1"]
        reveal(weight, in: app)
        XCTAssertEqual(weight.value as? String, "12.5")
        XCTAssertEqual(app.textFields["actual-reps-Leg Curl-1"].value as? String, "8")
    }

    func testReplacementShowsExactArtworkAndCancellationKeepsOriginalInputs() {
        checkReplacementArtwork(largestType: false)
    }

    func testReplacementArtworkAndSettingsAreReachableAtLargestType() {
        checkReplacementArtwork(largestType: true)
    }

    private func checkReplacementArtwork(largestType: Bool) {
        let standingID = "C1BB8E6C-AF6C-421A-8001-51F2CA873587"
        let app = launchFixture(largestType: largestType, artwork: true)
        let start = app.buttons["开始训练"]
        XCTAssertTrue(start.waitForExistence(timeout: 15)); start.tap()
        let weight = app.textFields["actual-weight-Abductor-1"]
        XCTAssertTrue(weight.waitForExistence(timeout: 8))
        let originalWeight = weight.value as? String
        let originalReps = app.textFields["actual-reps-Abductor-1"].value as? String
        let originalCompletion = app.buttons["完成第 1 组"].firstMatch.value as? String
        XCTAssertNotNil(originalWeight)
        XCTAssertNotNil(originalReps)
        XCTAssertEqual(originalCompletion, "未完成")

        let replaceAction = app.buttons["active-replace-exercise-Abductor"]
        reveal(replaceAction, in: app); replaceAction.tap()
        let warning = app.alerts["剩余组已有输入"]
        if warning.waitForExistence(timeout: 1) { warning.buttons["继续选择替换动作"].tap() }
        let picker = app.navigationBars["替换剩余动作"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let search = app.searchFields.firstMatch
        replace(search, with: "腿弯举", in: app, requireFocus: true)

        let standing = app.buttons["exercise-picker-option-" + standingID]
        reveal(standing, in: app, below: picker)
        let standingThumbnail = app.collectionViews.images["exercise-artwork-" + standingID]
        let pickerWidth = standingThumbnail.exists ? standingThumbnail.frame.width : 0
        capture(largestType ? "artwork-picker-largest" : "artwork-picker", in: app)
        XCTAssertGreaterThan(pickerWidth, 0, "替换搜索结果应显示站姿腿弯举图示")
        if !largestType {
            XCTAssertTrue(app.collectionViews.images["exercise-artwork-BED023F2-C4D6-4B0B-82D8-6A163644AB4E"].exists,
                          "坐姿腿弯举应显示其独立图示")
        }
        standing.tap()

        let setup = app.navigationBars["本次设置"]
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        let largeArtwork = app.scrollViews.images["exercise-artwork-" + standingID]
        if largeArtwork.exists { reveal(largeArtwork, in: app, below: setup) }
        capture(largestType ? "artwork-setup-largest" : "artwork-setup", in: app)
        XCTAssertTrue(largeArtwork.exists, "本次设置应显示站姿腿弯举图示")
        if largeArtwork.exists { XCTAssertGreaterThan(largeArtwork.frame.width, pickerWidth) }
        XCTAssertTrue(app.buttons["使用上次设置"].isHittable)
        setup.buttons["取消"].tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))

        if !largestType {
            let unavailable: [(String, String)] = [
                ("图示验证缺图动作", "98AD681B-65D1-4C08-A11F-F4461FF70134")
            ]
            for (query, id) in unavailable {
                replace(search, with: query, in: app, requireFocus: true)
                let row = app.buttons["exercise-picker-option-" + id]
                reveal(row, in: app, below: picker)
                XCTAssertTrue(row.isHittable)
                let unavailableID = "exercise-artwork-unavailable-" + id
                let pickerNotice = app.collectionViews.descendants(matching: .any)[unavailableID]
                XCTAssertEqual(pickerNotice.label, "暂无图示")
                XCTAssertFalse(app.collectionViews.images["exercise-artwork-" + id].exists)
                row.tap()
                XCTAssertTrue(setup.waitForExistence(timeout: 5))
                XCTAssertEqual(app.scrollViews.staticTexts[unavailableID].label, "暂无图示")
                XCTAssertFalse(app.scrollViews.images["exercise-artwork-" + id].exists)
                setup.buttons["取消"].tap()
                XCTAssertTrue(picker.waitForExistence(timeout: 5))
            }

            let rearFlyID = "67518BD0-1C2E-464C-8753-EB48E62581DB"
            replace(search, with: "绳索反向飞鸟", in: app, requireFocus: true)
            let rearFlyRow = app.buttons["exercise-picker-option-" + rearFlyID]
            reveal(rearFlyRow, in: app, below: picker)
            XCTAssertTrue(rearFlyRow.isHittable)
            XCTAssertTrue(app.collectionViews.images["exercise-artwork-" + rearFlyID].waitForExistence(timeout: 5))
            rearFlyRow.tap()
            XCTAssertTrue(setup.waitForExistence(timeout: 5))
            XCTAssertTrue(app.scrollViews.images["exercise-artwork-" + rearFlyID].waitForExistence(timeout: 5))
            setup.buttons["取消"].tap()
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
        }
        picker.buttons["取消"].tap()
        reveal(weight, in: app)
        XCTAssertEqual(weight.value as? String, originalWeight)
        XCTAssertEqual(app.textFields["actual-reps-Abductor-1"].value as? String, originalReps)
        XCTAssertEqual(app.buttons["完成第 1 组"].firstMatch.value as? String, originalCompletion)
        XCTAssertFalse(app.textFields["actual-weight-腿弯举-1"].exists)
    }

    func testNormalRealCopySelectionUnifiesAllConfirmedRaises() throws {
        guard ProcessInfo.processInfo.environment["XFIT_SELECTION_REAL_COPY"] == "1" else {
            throw XCTSkip("仅对根任务准备的真实手机副本显式运行")
        }
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        openNewTemplatePicker(in: app)
        let search = app.searchFields.firstMatch
        let primary = app.buttons["exercise-picker-option-96CEEEA6-01FF-49CF-8B5C-4DB411207B19"]
        let alias = app.buttons["exercise-picker-option-F4EDE59A-9061-48B9-97E1-C7F3677615F5"]
        let third = app.buttons["exercise-picker-option-5D749DD6-3353-4E6A-BCD8-2D071DC3BB23"]
        replace(search, with: "Dumbbell Side Pull", in: app, requireFocus: true)
        revealInPicker(primary, scrollingUp: true, in: app)
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        XCTAssertFalse(alias.exists)
        capture("real-copy-selection-old-english-one-entry", in: app)
        replace(search, with: "站姿侧平举", in: app, requireFocus: true)
        revealInPicker(primary, scrollingUp: true, in: app)
        XCTAssertTrue(primary.exists)
        XCTAssertFalse(alias.exists)
        XCTAssertFalse(third.exists)
        capture("real-copy-selection-all-confirmed-raises-one-entry", in: app)
        app.buttons["取消"].firstMatch.tap()
        app.buttons["取消"].firstMatch.tap()
    }

    private func openNewTemplatePicker(in app: XCUIApplication) {
        let mine = app.buttons["主导航-我的"]
        XCTAssertTrue(mine.waitForExistence(timeout: 15)); mine.tap()
        let plans = app.buttons["模板与动作"]
        XCTAssertTrue(plans.waitForExistence(timeout: 5)); plans.tap()
        let templates = app.buttons["专项模板入口"]
        reveal(templates, in: app); templates.tap()
        let newTemplate = app.buttons["新建专项模板"]
        reveal(newTemplate, in: app); newTemplate.tap()
        let add = app.buttons["模板添加动作"]
        reveal(add, in: app); add.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
    }

    private func launchFixture(largestType: Bool = false, selection: Bool = false, artwork: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-redesign-preview", "--ui-testing-personal-display-names"]
        if selection { app.launchArguments.append("--ui-testing-exercise-selection") }
        if artwork { app.launchArguments.append("--ui-testing-exercise-artwork") }
        if largestType {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    private func replace(_ field: XCUIElement, with text: String, in app: XCUIApplication, requireFocus: Bool = false) {
        reveal(field, in: app); field.tap()
        if requireFocus {
            let editing = app.buttons["动作搜索-收起键盘"]
            if !editing.waitForExistence(timeout: 2) {
                field.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
            }
            XCTAssertTrue(editing.waitForExistence(timeout: 5), "输入前确认原生搜索框已取得焦点")
        }
        if let value = field.value as? String, !value.isEmpty, value != field.placeholderValue {
            field.press(forDuration: 0.8)
            let chinese = app.menuItems["全选"]
            let english = app.menuItems["Select All"]
            if chinese.waitForExistence(timeout: 1) { chinese.tap() }
            else if english.exists { english.tap() }
            else {
                field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
                let current = field.value as? String ?? ""
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
            }
        }
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text, "搜索检查前先确认输入已完整替换")
        if app.buttons["动作搜索-收起键盘"].exists { app.buttons["动作搜索-收起键盘"].tap() }
        else if app.keyboards.firstMatch.exists {
            if app.buttons["完成"].firstMatch.exists { app.buttons["完成"].firstMatch.tap() }
            else { field.typeText("\n") }
        }
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, below navigationBar: XCUIElement? = nil) {
        for _ in 0..<20 {
            let visibleTop = navigationBar.map { $0.frame.maxY + 8 } ?? app.frame.minY
            if element.exists && element.isHittable && app.frame.contains(element.frame)
                && element.frame.minY >= visibleTop { return }
            if element.exists && element.frame.minY < max(visibleTop, app.frame.midY) { app.swipeDown() }
            else { app.swipeUp() }
        }
    }

    private func revealInPicker(_ element: XCUIElement, scrollingUp: Bool, in app: XCUIApplication) {
        var previousFrame: CGRect?
        var previousDistance: CGFloat = 0
        var dragOffset: CGFloat = 0
        for _ in 0..<20 {
            let top = app.navigationBars["添加模板动作"].frame.maxY + 8
            let bottom = app.frame.maxY - 20
            let frame = element.exists ? element.frame : nil
            if let frame, element.isHittable && frame.minY >= top
                && frame.maxY <= bottom { return }
            if let frame, let previousFrame, abs(frame.height - previousFrame.height) < 1 {
                let movement = abs(frame.minY - previousFrame.minY)
                if movement > 0.5 {
                    dragOffset = min(24, max(0, previousDistance - movement))
                } else {
                    dragOffset = min(24, dragOffset + 4)
                }
            }
            let list = app.collectionViews.element(boundBy: app.collectionViews.count - 1)
            let upward: Bool
            let missingDistance: CGFloat
            if let frame {
                let targetY = (top + bottom - frame.height) / 2
                upward = frame.minY > targetY
                missingDistance = abs(frame.minY - targetY)
            } else {
                upward = scrollingUp
                missingDistance = 160
            }
            let distance = min(160, max(1, missingDistance + dragOffset))
            previousFrame = frame
            previousDistance = distance
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            let end = start.withOffset(CGVector(dx: 0, dy: upward ? -distance : distance))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: 200, thenHoldForDuration: 0.2)
        }
        let top = app.navigationBars["添加模板动作"].frame.maxY + 8
        let bottom = app.frame.maxY - 20
        if element.exists && element.isHittable && element.frame.minY >= top
            && element.frame.maxY <= bottom { return }
        capture("picker-visibility-failure", in: app)
        let frame = element.exists ? String(describing: element.frame) : "missing"
        XCTFail("选择器目标未完整进入可点击区域：\(element)，frame=\(frame)，allowedY=\(top)...\(bottom)")
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
