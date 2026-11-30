import XCTest

final class CraftberryUITests: XCTestCase {
    func testReleaseScreensAndAIConsent() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-consent"]
        app.launch()
        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))
        saveReleaseScreenshot("Craftberry welcome")
        app.buttons["craftberry.pro"].tap()
        XCTAssertTrue(app.buttons["craftberry.restorePurchases"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["craftberry.proPrivacy"].exists)
        app.buttons["Done"].tap()
        let prompt = app.textViews["craftberry.prompt"]
        prompt.tap()
        prompt.typeText("A cyan sword, 14 damage, crafted from diamonds")
        dismissKeyboardIfPresent(in: app)
        app.buttons["craftberry.generate"].tap()
        XCTAssertTrue(app.buttons["craftberry.allowAIConsent"].waitForExistence(timeout: 5))
        saveReleaseScreenshot("Craftberry AI consent")
        app.buttons["craftberry.allowAIConsent"].tap()
        XCTAssertTrue(waitForElement("craftberry.state.ready", in: app, timeout: 8))
        saveReleaseScreenshot("Craftberry ready project")
    }

    private func saveReleaseScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDeterministicSwordExportBuildsAndOpensShareSheetInOneStep() throws {
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))

        let prompt = app.textViews["craftberry.prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        prompt.typeText("A cyan sword, 14 damage, crafted from diamonds")
        dismissKeyboardIfPresent(in: app)

        app.buttons["craftberry.generate"].tap()
        XCTAssertTrue(waitForElement("craftberry.state.generating", in: app, timeout: 3))
        XCTAssertTrue(waitForElement("craftberry.state.ready", in: app, timeout: 8))

        app.buttons["craftberry.exportToMinecraft"].tap()
        XCTAssertTrue(waitForElement("craftberry.state.building", in: app, timeout: 3))
        XCTAssertTrue(waitForElement("ActivityListView", in: app, timeout: 8))

        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Craftberry share sheet"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testDeterministicRedstoneToolSetCanBuild() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-redstone-tool-set"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))

        let prompt = app.textViews["craftberry.prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        prompt.typeText("Generate a redstone tool set crafted from redstone")
        dismissKeyboardIfPresent(in: app)

        app.buttons["craftberry.generate"].tap()
        XCTAssertTrue(waitForElement("craftberry.state.ready", in: app, timeout: 8))
        XCTAssertTrue(app.staticTexts["Redstone"].waitForExistence(timeout: 2))
        XCTAssertTrue(waitForElement("craftberry.recipeBook", in: app, timeout: 2))
        XCTAssertTrue(app.staticTexts["6"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Items"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Recipes"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Redstone Sword"].waitForExistence(timeout: 2))
        app.staticTexts["Redstone Sword"].tap()
        XCTAssertTrue(waitForElement("craftberry.recipeDetail.redstone_uitest_sword", in: app, timeout: 3))
        XCTAssertTrue(app.staticTexts["2 Redstone Ingot + Stick -> Redstone Sword"].waitForExistence(timeout: 2))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(waitForElement("craftberry.state.ready", in: app, timeout: 3))

        app.buttons["craftberry.exportToMinecraft"].tap()
        XCTAssertTrue(waitForElement("craftberry.state.built", in: app, timeout: 10))
    }

    func testDeterministicRedstoneBlockSetCanBuild() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-redstone-block-set"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))

        let prompt = app.textViews["craftberry.prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        prompt.typeText("Generate a redstone block set crafted from redstone")
        dismissKeyboardIfPresent(in: app)

        app.buttons["craftberry.generate"].tap()
        if !waitForElement("craftberry.state.ready", in: app, timeout: 8) {
            if app.descendants(matching: .any)["craftberry.state.failed"].waitForExistence(timeout: 1) {
                XCTFail("Block set generation failed (ready not reached, failed state present): \(app.debugDescription)")
            } else {
                XCTFail("Block set generation failed (neither ready nor failed): \(app.debugDescription)")
            }
        }
        XCTAssertTrue(app.staticTexts["Redstone"].waitForExistence(timeout: 2))
    }

    func testDeterministicRevisionKeepsProjectAndShowsBuildSummary() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-revision-flow"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))
        let prompt = app.textViews["craftberry.prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        prompt.typeText("Create a cyan test sword")
        dismissKeyboardIfPresent(in: app)

        app.buttons["craftberry.generate"].tap()
        XCTAssertTrue(waitForElement("craftberry.state.ready", in: app, timeout: 8))
        XCTAssertTrue(app.staticTexts["Cyan Test Sword"].waitForExistence(timeout: 2))

        app.buttons["craftberry.reviseProject"].tap()
        let revisionPrompt = app.textViews["craftberry.revisionPrompt"]
        XCTAssertTrue(revisionPrompt.waitForExistence(timeout: 3))
        revisionPrompt.tap()
        revisionPrompt.typeText("Increase the sword's damage")
        app.buttons["craftberry.dismissRevisionKeyboard"].tap()

        app.buttons["craftberry.applyRevision"].tap()

        XCTAssertTrue(waitForElement("craftberry.state.built", in: app, timeout: 12))
        let summary = app.descendants(matching: .any)["craftberry.revisionSummary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 3))
        XCTAssertTrue(summary.label.contains("Build version 1.0.1"))
        XCTAssertTrue(summary.label.contains("changed"), "Unexpected revision summary: \(summary.label)")
        XCTAssertTrue(app.staticTexts["Cyan Test Sword"].waitForExistence(timeout: 2))
    }

    func testOpenSavedProjectPresentsDocumentPicker() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))
        app.buttons["craftberry.openSavedProject"].tap()

        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5))
    }

    /// Calibration only: proving the picker opens and cancels does not verify Files selection,
    /// pixel import, project persistence, or the exported add-on. See the manual acceptance
    /// checkpoint in docs/TEXTURE_IMPORT_ACCEPTANCE.md for the full user-provider flow.
    func testTextureDocumentPickerPresentsAndCancelsForCalibration() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-open-project"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.ready", in: app, timeout: 8))
        let importButton = app.buttons["craftberry.importItemArt"]
        XCTAssertTrue(importButton.waitForExistence(timeout: 3))
        importButton.tap()

        let itemAction = app.buttons["Saved Cyan Sword"]
        XCTAssertTrue(itemAction.waitForExistence(timeout: 3))
        itemAction.tap()

        let pickerShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        pickerShot.name = "PNG Files picker calibration (selection not performed)"
        pickerShot.lifetime = .keepAlways
        add(pickerShot)
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), app.debugDescription)
        app.buttons["Cancel"].tap()
    }

    func testDeterministicImportedSidecarCanBeRevised() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-open-project", "--ui-testing-revision-flow"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.ready", in: app, timeout: 8))
        XCTAssertTrue(app.staticTexts["Saved Cyan Sword"].waitForExistence(timeout: 2))

        app.buttons["craftberry.reviseProject"].tap()
        let revisionPrompt = app.textViews["craftberry.revisionPrompt"]
        XCTAssertTrue(revisionPrompt.waitForExistence(timeout: 3))
        revisionPrompt.tap()
        revisionPrompt.typeText("Increase the sword's damage")
        app.buttons["craftberry.dismissRevisionKeyboard"].tap()
        app.buttons["craftberry.applyRevision"].tap()

        XCTAssertTrue(waitForElement("craftberry.state.built", in: app, timeout: 12))
        let summary = app.descendants(matching: .any)["craftberry.revisionSummary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 3))
        XCTAssertTrue(summary.label.contains("Build version 1.0.1"))
        XCTAssertTrue(app.staticTexts["Cyan Test Sword"].waitForExistence(timeout: 2))
    }

    func testSaveProjectSidecarOpensShareSheet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-open-project"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.ready", in: app, timeout: 8))
        let saveButton = app.buttons["craftberry.saveProjectSidecar"]
        XCTAssertTrue(saveButton.exists)
        saveButton.tap()

        XCTAssertTrue(waitForElement("ActivityListView", in: app, timeout: 8))
    }

    func testShufflingExamplePromptsShowsDifferentSuggestions() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))

        let before = suggestionLabels(in: app)
        XCTAssertEqual(before.count, 3)

        app.buttons["craftberry.shuffleSuggestions"].tap()

        let after = suggestionLabels(in: app)
        XCTAssertEqual(after.count, 3)
        XCTAssertTrue(Set(before).isDisjoint(with: Set(after)))

        app.buttons["craftberry.suggestion.0"].tap()
        XCTAssertTrue(app.textViews["craftberry.prompt"].waitForExistence(timeout: 3))
        XCTAssertFalse((app.textViews["craftberry.prompt"].value as? String ?? "").isEmpty)
    }

    func testPrivacyDisclosureAndTelemetryOptInAreAvailable() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))
        app.buttons["craftberry.privacySettings"].tap()

        XCTAssertTrue(app.navigationBars["Privacy & Data"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "prompts, artwork, project names, or files")).firstMatch.exists)
        let telemetrySwitch = app.switches["craftberry.telemetryOptIn"]
        XCTAssertTrue(telemetrySwitch.waitForExistence(timeout: 3))
        if (telemetrySwitch.value as? String) != "1" { telemetrySwitch.tap() }
        XCTAssertEqual(telemetrySwitch.value as? String, "1")
        app.buttons["craftberry.deleteTelemetry"].tap()
        XCTAssertTrue(app.staticTexts["craftberry.privacyStatus"].waitForExistence(timeout: 3))
        telemetrySwitch.tap()
        XCTAssertEqual(telemetrySwitch.value as? String, "0")
        XCTAssertTrue(app.buttons["Done"].exists)
    }

    func testFreshInstallShowsFiveOfFiveFreeCrafts() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))
        let counter = app.staticTexts["craftberry.freeCrafts"]
        XCTAssertTrue(counter.waitForExistence(timeout: 5))
        XCTAssertEqual(counter.label, "5 of 5 free crafts left")
        XCTAssertEqual(app.buttons["craftberry.proUpgrade"].label, "Try Pro free")
        saveReleaseScreenshot("Craftberry home 5 of 5")

        app.buttons["craftberry.settings"].tap()
        XCTAssertTrue(waitForElement("craftberry.settingsPlan", in: app, timeout: 5))
        XCTAssertEqual(app.staticTexts["craftberry.settingsPlan"].label, "Free plan")
        XCTAssertEqual(app.staticTexts["craftberry.settingsCraftsUsed"].label, "0 of 5 free crafts used")
        XCTAssertTrue(app.buttons["craftberry.settingsUpgrade"].exists)
        saveReleaseScreenshot("Craftberry settings free plan")
        app.buttons["Done"].tap()

        XCTAssertTrue(counter.waitForExistence(timeout: 5))
    }

    func testExhaustedFreeCraftsShowsGoPro() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-free-crafts=0"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))
        let counter = app.staticTexts["craftberry.freeCrafts"]
        XCTAssertTrue(counter.waitForExistence(timeout: 5))
        XCTAssertEqual(counter.label, "No free crafts left")
        XCTAssertEqual(app.buttons["craftberry.proUpgrade"].label, "Go Pro")
        saveReleaseScreenshot("Craftberry home no free crafts")

        app.buttons["craftberry.settings"].tap()
        XCTAssertTrue(waitForElement("craftberry.settingsPlan", in: app, timeout: 5))
        XCTAssertEqual(app.staticTexts["craftberry.settingsCraftsUsed"].label, "5 of 5 free crafts used")
        XCTAssertEqual(app.buttons["craftberry.settingsUpgrade"].label, "Go Pro")
        saveReleaseScreenshot("Craftberry settings no free crafts")
    }

    func testGenerationResponseUpdatesTheFreeCounter() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-allowance=3"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))
        XCTAssertEqual(app.staticTexts["craftberry.freeCrafts"].label, "5 of 5 free crafts left")

        let prompt = app.textViews["craftberry.prompt"]
        prompt.tap()
        prompt.typeText("A cyan sword, 14 damage")
        dismissKeyboardIfPresent(in: app)
        app.buttons["craftberry.generate"].tap()
        XCTAssertTrue(waitForElement("craftberry.state.ready", in: app, timeout: 10))
        app.buttons["Start over"].tap()

        let counter = app.staticTexts["craftberry.freeCrafts"]
        XCTAssertTrue(counter.waitForExistence(timeout: 5))
        XCTAssertEqual(counter.label, "3 of 5 free crafts left")
    }

    func testProSubscriberSeesNoCounter() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-pro"]
        app.launch()

        XCTAssertTrue(waitForElement("craftberry.state.editing", in: app, timeout: 8))
        XCTAssertFalse(app.staticTexts["craftberry.freeCrafts"].exists)
        XCTAssertTrue(app.staticTexts["Craftberry exports Bedrock add-ons and ready-to-play worlds"].exists)
        saveReleaseScreenshot("Craftberry home Pro")

        app.buttons["craftberry.settings"].tap()
        XCTAssertTrue(waitForElement("craftberry.settingsPlan", in: app, timeout: 5))
        XCTAssertEqual(app.staticTexts["craftberry.settingsPlan"].label, "Craftberry Pro")
        saveReleaseScreenshot("Craftberry settings Pro")
    }

    private func suggestionLabels(in app: XCUIApplication) -> [String] {
        (0..<3).compactMap { index in
            let button = app.buttons["craftberry.suggestion.\(index)"]
            guard button.waitForExistence(timeout: 3) else { return nil }
            return button.label
        }
    }

    private func waitForElement(_ identifier: String, in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        app.descendants(matching: .any)[identifier].waitForExistence(timeout: timeout)
    }

    /// The keyboard's Done accessory button sits directly above the software keyboard, which
    /// otherwise overlaps and intercepts taps intended for the Generate button underneath it.
    private func dismissKeyboardIfPresent(in app: XCUIApplication) {
        let doneButton = app.buttons["craftberry.dismissKeyboard"]
        guard doneButton.waitForExistence(timeout: 2) else { return }
        doneButton.tap()
    }
}
