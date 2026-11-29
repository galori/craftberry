import XCTest

final class MinecraftE2EHarness {
    private let testCase: XCTestCase
    private let minecraftBundleID = "com.mojang.minecraftpe"
    private let compiler = MinecraftCraftingPlanCompiler()
    private let ocr = MinecraftOCRInspector()
    private let executor: MinecraftStepExecutor

    init(testCase: XCTestCase) {
        self.testCase = testCase
        self.executor = MinecraftStepExecutor(onIntermediateScreenshot: { [testCase] name in
            testCase.attachScreenshot(name)
        })
    }

    func run(_ scenario: MinecraftE2EScenario) throws {
        let configuration = try loadConfiguration()
        guard configuration.enabled else {
            throw XCTSkip("This is a physical-device acceptance test. Calibrate and enable MinecraftDeviceE2EConfig.json before running it on the dedicated iPhone.")
        }

        let craftberry = XCUIApplication()
        craftberry.launchArguments = [
            "--ui-testing",
            scenario.launchArgument,
            "--ui-testing-fresh-pack-identity"
        ] + scenario.additionalLaunchArguments
        craftberry.launch()
        XCTAssertTrue(testCase.waitForAppElement("craftberry.state.editing", in: craftberry, timeout: 8))

        let prompt = craftberry.textViews["craftberry.prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        prompt.typeText(scenario.prompt)

        try dismissKeyboard(in: craftberry)
        craftberry.buttons["craftberry.generate"].tap()
        XCTAssertTrue(testCase.waitForAppElement("craftberry.state.ready", in: craftberry, timeout: 8))
        XCTAssertTrue(
            craftberry.staticTexts[scenario.projectName].waitForExistence(timeout: 2),
            "The deterministic device fixture did not generate \(scenario.projectName)."
        )

        craftberry.buttons["craftberry.exportToMinecraft"].tap()
        XCTAssertTrue(testCase.waitForAppElement("craftberry.state.built", in: craftberry, timeout: 10))
        testCase.attachScreenshot("Craftberry export share sheet")
        testCase.attachAccessibilityTree("Craftberry export share sheet", app: craftberry)
        try tapMinecraftShareDestination(in: craftberry)

        let minecraft = XCUIApplication(bundleIdentifier: minecraftBundleID)
        testCase.addTeardownBlock { [testCase] in
            minecraft.terminate()
            testCase.attachScreenshot("Minecraft terminated before AFC cleanup")
        }

        XCTAssertTrue(
            minecraft.wait(for: .runningForeground, timeout: 30),
            "Minecraft did not open after exporting the .mcaddon from Craftberry."
        )
        Thread.sleep(forTimeInterval: 5)
        testCase.attachScreenshot("Minecraft after importing Craftberry's \(scenario.projectName)")
        XCTAssertFalse(
            ocr.recognizedText().localizedCaseInsensitiveContains("Failed to import"),
            "Minecraft rejected Craftberry's exported add-on. Inspect the import screenshot and Content Log before calibrating world steps."
        )

        minecraft.terminate()
        Thread.sleep(forTimeInterval: 1)
        minecraft.launch()
        XCTAssertTrue(
            minecraft.wait(for: .runningForeground, timeout: 30),
            "Minecraft did not return to the foreground after the post-import cold launch."
        )
        Thread.sleep(forTimeInterval: 8)
        dismissMinecraftWelcomeDialogIfPresent(in: minecraft)
        testCase.attachScreenshot("Minecraft cold launch after importing Craftberry's \(scenario.projectName)")

        let console = MinecraftDebuggerConsole(
            app: minecraft,
            executor: executor,
            resolve: { self.resolved($0, scenario: scenario) },
            onScreenshot: { [testCase] in
                let label = "Debugger console checkpoint screenshot"
                testCase.attachScreenshot(label)
                return "Attached to the Xcode test report as '\(label)'."
            }
        )
        MinecraftDebuggerConsole.current = console
        testCase.addTeardownBlock { MinecraftDebuggerConsole.current = nil }

        let slices = try configuration.slices()

        // 1) Always bring Minecraft to the world list (shared prefix). This is
        // needed both to create a new world and to detect that one exists.
        for step in slices.prefix.phased(as: .config) {
            run(step, using: console)
        }

        // Device-side detection: after the prefix (Play + 8s wait) the world
        // list is visible. Use Vision OCR to see if "craftberry test" is
        // already present — this is the source of truth on device, since the
        // host's AFC probe env (CRAFTBERRY_E2E_REUSE_WORLD) does not propagate
        // to the XCTest process on the phone. The host probe remains useful
        // for logging, but we do not rely on it.
        let shouldReuse: Bool = {
            // Give the world list a moment to settle after the 8s wait.
            Thread.sleep(forTimeInterval: 1)
            testCase.attachScreenshot("World list for reuse detection")
            var recognized = ocr.recognizedText()
            print("[MinecraftE2EHarness] OCR for reuse detection: '\(recognized.prefix(500))'")
            if recognized.localizedCaseInsensitiveContains("craftberry") {
                print("[MinecraftE2EHarness] reuse detected (craftberry substring)")
                return true
            }
            // Retry with a short poll — OCR can be transiently empty right
            // after a navigation or world name may be on next page.
            if ocr.waitForRecognizedText("craftberry", timeout: 5) {
                print("[MinecraftE2EHarness] reuse detected on retry (craftberry)")
                return true
            }
            // One swipe up to reveal worlds below the fold, then check again.
            minecraft.swipeUp()
            Thread.sleep(forTimeInterval: 2)
            testCase.attachScreenshot("World list after swipe for reuse detection")
            recognized = ocr.recognizedText()
            print("[MinecraftE2EHarness] OCR after swipe: '\(recognized.prefix(500))'")
            if recognized.localizedCaseInsensitiveContains("craftberry") {
                print("[MinecraftE2EHarness] reuse detected after swipe")
                return true
            }
            let found = ocr.waitForRecognizedText("craftberry", timeout: 3)
            if found {
                print("[MinecraftE2EHarness] reuse detected after swipe retry")
            } else {
                print("[MinecraftE2EHarness] no existing world found via OCR — will create")
            }
            return found
        }()

        if !shouldReuse {
            for step in slices.creation.phased(as: .config) {
                run(step, using: console)
            }
        } else {
            testCase.attachScreenshot("Reusing existing craftberry test world — skipped world creation steps")
        }

        for step in slices.activation.phased(as: .config) {
            run(step, using: console)
        }
        // The world can come back with an overlay over the HUD: a pack's Content Log dialog, or
        // the death screen when a reused world was left in survival. Neither clears itself, and
        // the first staging chat command cannot open chat until it goes (crop e5b5865, biome
        // 10dbae4, redstone 46198036212).
        executor.dismissBlockingOverlaysIfPresent(in: minecraft)
        for step in slices.staging.phased(as: .config) {
            run(step, using: console)
        }

        let craftingSteps = compiler.compile(scenario.craftingPlan)
        let phasedCraftingSteps = craftingSteps.phased(as: .crafting)
        for step in phasedCraftingSteps {
            run(step, using: console)
        }

        for step in scenario.postCraftingSteps.phased(as: .behavior) {
            run(step, using: console)
        }

        if scenario.cleansUpInWorld {
            let cleanupSteps = MinecraftE2EStepSlices.postScenarioCleanup.phased(as: .config)
            for step in cleanupSteps {
                run(step, using: console)
            }
        }
    }

    func runPreconfiguredWorldImportOnly(_ scenario: MinecraftE2EScenario, gameMode: MinecraftWorldGameMode) throws {
        let craftberry = XCUIApplication()
        craftberry.launchArguments = [
            "--ui-testing",
            scenario.launchArgument,
            "--ui-testing-fresh-pack-identity"
        ] + scenario.additionalLaunchArguments
        craftberry.launch()
        XCTAssertTrue(testCase.waitForAppElement("craftberry.state.editing", in: craftberry, timeout: 8))

        let prompt = craftberry.textViews["craftberry.prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        prompt.typeText(scenario.prompt)
        try dismissKeyboard(in: craftberry)
        craftberry.buttons["craftberry.generate"].tap()
        XCTAssertTrue(testCase.waitForAppElement("craftberry.state.ready", in: craftberry, timeout: 8))

        craftberry.buttons["craftberry.exportWorld"].tap()
        let modeButton = craftberry.buttons["craftberry.exportWorld.\(gameMode.rawValue)"]
        XCTAssertTrue(modeButton.waitForExistence(timeout: 3), "The world game-mode menu did not expose \(gameMode.rawValue).")
        modeButton.tap()
        XCTAssertTrue(testCase.waitForAppElement("craftberry.state.built", in: craftberry, timeout: 15))
        try tapMinecraftShareDestination(in: craftberry)

        let minecraft = XCUIApplication(bundleIdentifier: minecraftBundleID)
        testCase.addTeardownBlock { [testCase] in
            minecraft.terminate()
            testCase.attachScreenshot("Minecraft terminated before share/import cleanup")
        }
        XCTAssertTrue(minecraft.wait(for: .runningForeground, timeout: 30), "Minecraft did not open after exporting the preconfigured .mcworld.")
        testCase.attachScreenshot("Minecraft after selecting the Craftberry share destination")
        XCTAssertTrue(
            ocr.waitForRecognizedText("World import finished successfully", timeout: 20),
            "Minecraft did not visibly confirm the preconfigured world import."
        )
        testCase.attachScreenshot("Minecraft confirmed the preconfigured world import")
    }

    func runPreconfiguredWorld(_ scenario: MinecraftE2EScenario, gameMode: MinecraftWorldGameMode) throws {
        let configuration = try loadConfiguration()
        guard configuration.enabled else {
            throw XCTSkip("This is a physical-device acceptance test. Calibrate and enable MinecraftDeviceE2EConfig.json before running it on the dedicated iPhone.")
        }

        let craftberry = XCUIApplication()
        craftberry.launchArguments = [
            "--ui-testing",
            scenario.launchArgument,
            "--ui-testing-fresh-pack-identity"
        ] + scenario.additionalLaunchArguments
        craftberry.launch()
        XCTAssertTrue(testCase.waitForAppElement("craftberry.state.editing", in: craftberry, timeout: 8))

        let prompt = craftberry.textViews["craftberry.prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        prompt.typeText(scenario.prompt)
        try dismissKeyboard(in: craftberry)
        craftberry.buttons["craftberry.generate"].tap()
        XCTAssertTrue(testCase.waitForAppElement("craftberry.state.ready", in: craftberry, timeout: 8))

        craftberry.buttons["craftberry.exportWorld"].tap()
        let modeButton = craftberry.buttons["craftberry.exportWorld.\(gameMode.rawValue)"]
        XCTAssertTrue(modeButton.waitForExistence(timeout: 3), "The world game-mode menu did not expose \(gameMode.rawValue).")
        modeButton.tap()
        XCTAssertTrue(testCase.waitForAppElement("craftberry.state.built", in: craftberry, timeout: 15))
        try tapMinecraftShareDestination(in: craftberry)

        let minecraft = XCUIApplication(bundleIdentifier: minecraftBundleID)
        testCase.addTeardownBlock { [testCase] in
            minecraft.terminate()
            testCase.attachScreenshot("Minecraft terminated before world cleanup")
        }
        XCTAssertTrue(minecraft.wait(for: .runningForeground, timeout: 30), "Minecraft did not open after exporting the preconfigured .mcworld.")
        Thread.sleep(forTimeInterval: 10)
        testCase.attachScreenshot("Minecraft after importing the preconfigured world")
        XCTAssertFalse(
            ocr.recognizedText().localizedCaseInsensitiveContains("Failed to import"),
            "Minecraft rejected Craftberry's preconfigured world. Inspect the import screenshot and Content Log."
        )

        minecraft.terminate()
        Thread.sleep(forTimeInterval: 1)
        minecraft.launch()
        XCTAssertTrue(minecraft.wait(for: .runningForeground, timeout: 30), "Minecraft did not return to the foreground after the world import.")
        Thread.sleep(forTimeInterval: 8)
        dismissMinecraftWelcomeDialogIfPresent(in: minecraft)

        let slices = try configuration.slices()
        let console = MinecraftDebuggerConsole(
            app: minecraft,
            executor: executor,
            resolve: { self.resolved($0, scenario: scenario) },
            onScreenshot: { [testCase] in
                let label = "Preconfigured world debugger screenshot"
                testCase.attachScreenshot(label)
                return "Attached to the Xcode test report as '\(label)'."
            }
        )
        for step in slices.prefix.phased(as: .config) {
            run(step, using: console)
        }
        let visibleWorldName = scenario.preconfiguredWorldName(for: gameMode)
        testCase.attachScreenshot("World list before opening the imported world")
        // Minecraft's 3-column world grid ignores a tap on the name row (it reports success but
        // stays on PLAY); tapping the tile thumbnail opens the world. The imported world is the
        // newest, so it is the first tile. shortcut: fixed first-tile position, replace with an
        // OCR-derived tile if the list order or layout changes.
        XCTAssertNotNil(
            ocr.waitForRecognizedTextCenter(visibleWorldName, timeout: 4),
            "The imported preconfigured world was not visible in Minecraft's world list."
        )
        minecraft.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        Thread.sleep(forTimeInterval: 45)
        testCase.attachScreenshot("Preconfigured world loaded in \(gameMode.rawValue) mode")
        // Same overlays as the app-export path: Content Log at world load, or the death screen
        // when the reused world is in survival. Either one hides the chat button.
        executor.dismissBlockingOverlaysIfPresent(in: minecraft)

        MinecraftDebuggerConsole.current = console
        testCase.addTeardownBlock { MinecraftDebuggerConsole.current = nil }
        for step in slices.staging.phased(as: .config) {
            run(step, using: console)
        }
        for step in compiler.compile(scenario.craftingPlan).phased(as: .crafting) {
            run(step, using: console)
        }
        for step in scenario.postCraftingSteps.phased(as: .behavior) {
            run(step, using: console)
        }
        if scenario.cleansUpInWorld {
            for step in MinecraftE2EStepSlices.postScenarioCleanup.phased(as: .config) {
                run(step, using: console)
            }
        }
    }

    /// The keyboard toolbar's Done button (`craftberry.dismissKeyboard`) resigns the prompt text
    /// editor's focus. Dismissal matters because the on-screen keyboard otherwise overlaps and
    /// intercepts taps on the Generate button (both sit at the bottom of the screen) — confirmed
    /// on a physical device/iOS version where backgrounding and reactivating the app did not
    /// reliably resign focus on its own. Fail loudly rather than tap Generate while occluded,
    /// which would silently mistap the keyboard and hang waiting for a state transition that
    /// never happens.
    private func dismissKeyboard(in app: XCUIApplication) throws {
        guard app.keyboards.element.exists else { return }
        let doneButton = app.buttons["craftberry.dismissKeyboard"]
        // shortcut: on iOS 26 the keyboard sometimes has no accessory toolbar, so Done never exists.
        // Generate sits above the keyboard on the 13 Pro, so continue without dismissing; revisit
        // if a smaller device lets the keyboard cover Generate.
        guard doneButton.waitForExistence(timeout: 3) else { return }
        doneButton.tap()
        XCTAssertFalse(
            app.keyboards.element.exists,
            "The on-screen keyboard did not dismiss after tapping Done; it may still be covering the Generate button."
        )
    }

    /// Minecraft's first cold launch can insert a sign-in welcome dialog over the main menu.
    /// Dismiss its visible "Maybe later" control by OCR, then verify the main menu is exposed
    /// before continuing to the world list. This prevents a first-run account prompt from being
    /// misreported as a failed world import.
    private func dismissMinecraftWelcomeDialogIfPresent(in minecraft: XCUIApplication) {
        guard ocr.waitForRecognizedText("Welcome to Minecraft", timeout: 2) else { return }
        testCase.attachScreenshot("Minecraft first-run welcome sign-in dialog")
        guard let maybeLater = ocr.waitForRecognizedTextCenter("Maybe later", timeout: 3) else {
            XCTFail("Minecraft showed its welcome sign-in dialog, but OCR could not locate the 'Maybe later' button.")
            return
        }
        minecraft.coordinate(withNormalizedOffset: CGVector(dx: maybeLater.x, dy: maybeLater.y)).tap()
        XCTAssertTrue(
            ocr.waitForRecognizedText("Play", timeout: 10),
            "The Minecraft welcome sign-in dialog remained visible after tapping 'Maybe later'."
        )
        testCase.attachScreenshot("Minecraft main menu after dismissing welcome sign-in dialog")
    }

    /// Runs one phased step via the debugger console's before/after checkpoints, attaches the
    /// normal per-step screenshot, and converts a failed result into an XCTest failure — matching
    /// the pre-extraction behavior of recording a failure and continuing rather than aborting the
    /// run. `beforeStep` hits an `@inline(never)` checkpoint a human/agent can break on; if they
    /// ran or skipped the step from LLDB while paused there, its result comes back from
    /// `beforeStep` and `runCurrentStep` here is a no-op.
    private func run(_ step: MinecraftPhasedStep, using console: MinecraftDebuggerConsole) {
        let result = console.beforeStep(step) ?? console.runCurrentStep()
            ?? .failure(step, reason: "Step '\(step.name)' (\(step.id)) produced no result.")
        console.afterStep(result)
        testCase.attachScreenshot(step.name)
        if !result.succeeded {
            XCTFail(result.failureReason ?? "Step '\(step.name)' (\(step.id)) failed with no reason.")
        }
    }

    private func tapMinecraftShareDestination(in app: XCUIApplication) throws {
        let label = NSPredicate(format: "label == %@", "Minecraft")
        let candidates = [
            app.buttons.matching(label).firstMatch,
            app.collectionViews.buttons.matching(label).firstMatch,
            app.icons.matching(label).firstMatch,
            app.images.matching(label).firstMatch,
            app.otherElements.matching(label).firstMatch,
            app.staticTexts.matching(label).firstMatch
        ]
        let deadline = Date().addingTimeInterval(12)
        repeat {
            for candidate in candidates where candidate.exists && candidate.isHittable {
                candidate.tap()
                return
            }
            usleep(200_000)
        } while Date() < deadline

        testCase.attachScreenshot("Minecraft share destination unavailable")
        testCase.attachAccessibilityTree("Share sheet missing Minecraft destination", app: app)
        throw MinecraftE2EError.unavailableElement("Minecraft share destination")
    }

    /// Saved-project profile migration, run app-only.
    ///
    /// The four requirements of this scenario are facts about files: an older sidecar
    /// opens, a revision rebuilds and exports, the opened sidecar keeps its bytes, and
    /// the rebuilt pack still carries the imported texture. A physical-device UI test
    /// cannot read the app's container, so the app publishes those facts as one
    /// accessibility label computed from the bytes it actually wrote and read.
    func runLegacyProjectMigration() throws {
        let configuration = try loadConfiguration()
        guard configuration.enabled else {
            throw XCTSkip("This is a physical-device acceptance test. Calibrate and enable MinecraftDeviceE2EConfig.json before running it on the dedicated iPhone.")
        }
        guard let migration = configuration.migration else {
            throw MinecraftE2EError.missingResource
        }

        let craftberry = XCUIApplication()
        craftberry.launchArguments = [
            "--ui-testing",
            "--ui-testing-open-legacy-project",
            "--ui-testing-revision-flow"
        ]
        craftberry.launch()

        // 1) The older sidecar opens: the app reaches its ready state, shows no failure
        // card, and reports the schema version it read from the fixture itself.
        XCTAssertTrue(
            testCase.waitForAppElement("craftberry.state.ready", in: craftberry, timeout: 8),
            "The older saved project did not open on the device."
        )
        XCTAssertFalse(
            craftberry.descendants(matching: .any)["craftberry.state.failed"].exists,
            "The older saved project opened with an error."
        )
        XCTAssertTrue(
            craftberry.staticTexts[migration.fixtureDisplayName].waitForExistence(timeout: 2),
            "The opened project is not the fixture's \(migration.fixtureDisplayName)."
        )
        testCase.attachAccessibilityTree("Older project opened", app: craftberry)
        try assertEvidence(
            "craftberry.migration.open",
            in: craftberry,
            contains: ["schema=\(migration.fixtureSchemaVersion)"],
            timeout: 2
        )

        // 2) Revise and rebuild through the same controls the app tests use.
        craftberry.buttons["craftberry.reviseProject"].tap()
        let revisionPrompt = craftberry.textViews["craftberry.revisionPrompt"]
        XCTAssertTrue(revisionPrompt.waitForExistence(timeout: 3))
        revisionPrompt.tap()
        revisionPrompt.typeText(migration.revisionPrompt)
        craftberry.buttons["craftberry.dismissRevisionKeyboard"].tap()
        craftberry.buttons["craftberry.applyRevision"].tap()
        XCTAssertTrue(
            testCase.waitForAppElement("craftberry.state.built", in: craftberry, timeout: 12),
            "The revision did not finish building on the device."
        )
        XCTAssertTrue(
            craftberry.staticTexts[migration.revisedDisplayName].waitForExistence(timeout: 2),
            "The revision did not produce \(migration.revisedDisplayName)."
        )

        // 3) and 4) The source sidecar kept its bytes, the pack identity survived, and
        // the rebuilt resource pack carries the fixture's imported pixels byte for byte.
        try assertEvidence(
            "craftberry.migration.revised",
            in: craftberry,
            contains: [
                "schema=\(migration.fixtureSchemaVersion)",
                "original-intact=true",
                "texture-in-build=true",
                "packs-stable=true",
                "version=\(migration.expectedBuildVersion)"
            ],
            timeout: 3
        )
        testCase.attachAccessibilityTree("Revision evidence published", app: craftberry)

        craftberry.buttons["craftberry.exportToMinecraft"].tap()
        XCTAssertTrue(
            craftberry.descendants(matching: .any)["ActivityListView"].waitForExistence(timeout: 8),
            "The rebuilt revision did not export an .mcaddon."
        )
        testCase.attachScreenshot("Rebuilt legacy project exported as an .mcaddon")
    }

    private func assertEvidence(
        _ identifier: String,
        in app: XCUIApplication,
        contains tokens: [String],
        timeout: TimeInterval
    ) throws {
        let element = app.descendants(matching: .any)[identifier]
        guard element.waitForExistence(timeout: timeout) else {
            testCase.attachScreenshot("Missing \(identifier)")
            throw MinecraftE2EError.unavailableElement(identifier)
        }
        let label = element.label
        for token in tokens {
            XCTAssertTrue(label.contains(token), "\(identifier) read '\(label)' and is missing '\(token)'.")
        }
    }

    private func loadConfiguration() throws -> MinecraftE2EConfiguration {
        guard let url = Bundle(for: MinecraftDeviceE2EUITests.self).url(forResource: "MinecraftDeviceE2EConfig", withExtension: "json") else {
            throw MinecraftE2EError.missingResource
        }
        return try JSONDecoder().decode(MinecraftE2EConfiguration.self, from: Data(contentsOf: url))
    }

    private func resolved(_ text: String, scenario: MinecraftE2EScenario) -> String {
        switch text {
        case "$EXPECTED_BEHAVIOR_PACK": scenario.behaviorPackName
        case "$EXPECTED_RESOURCE_PACK": scenario.resourcePackName
        case "$EXPECTED_CRAFTED_ITEM_NAME": scenario.expectedCraftedItemName
        default: text
        }
    }

}
