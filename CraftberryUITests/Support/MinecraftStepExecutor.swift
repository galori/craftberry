import XCTest

enum MinecraftE2EPhase: String {
    case config
    case crafting
    case behavior
}

/// A `MinecraftStep` paired with a stable, run-local ID such as `config:12` or `crafting:4`.
///
/// The ID is derived from the step's position within its phase rather than stored in the source
/// JSON/compiler output, so a debugger console or remote controller can address "the step after
/// this one" across turns without the array-index churn that comes from editing steps upstream.
struct MinecraftPhasedStep: Equatable {
    let id: String
    let name: String
    let action: MinecraftStep.Action
}

extension Array where Element == MinecraftStep {
    func phased(as phase: MinecraftE2EPhase) -> [MinecraftPhasedStep] {
        enumerated().map { index, step in
            MinecraftPhasedStep(id: "\(phase.rawValue):\(index + 1)", name: step.name, action: step.action)
        }
    }
}

struct MinecraftStepResult {
    let step: MinecraftPhasedStep
    let succeeded: Bool
    let failureReason: String?

    static func success(_ step: MinecraftPhasedStep) -> MinecraftStepResult {
        MinecraftStepResult(step: step, succeeded: true, failureReason: nil)
    }

    static func failure(_ step: MinecraftPhasedStep, reason: String) -> MinecraftStepResult {
        MinecraftStepResult(step: step, succeeded: false, failureReason: reason)
    }
}

/// Executes a single step's gestures, keyboard input, commands, OCR, or pixel checks against a live
/// Minecraft app and reports what happened as a `MinecraftStepResult`.
///
/// Kept independent of `XCTestCase` — it never calls `XCTAssert`/`XCTFail` itself — so the same
/// executor can back both the production harness (which converts a failed result into an XCTest
/// failure) and an interactive controller that wants to know a step failed without ending the run.
final class MinecraftStepExecutor {
    /// The baseline is the maximum of a few samples taken before the effect, and the burst is
    /// sampled across its whole life: one frame can miss a 1-2 s effect in either direction.
    private static let baselineSampleCount = 3
    private static let baselineSampleInterval: TimeInterval = 0.15

    private enum ChatCommandLayout {
        static let chatButton = CGVector(dx: 0.5, dy: 0.0325)
        static let commandInput = CGVector(dx: 0.495, dy: 0.935)
        static let submit = CGVector(dx: 0.9275, dy: 0.434)
        // Close (X) control of Minecraft's Content Log History dialog, top-right of the screen.
        // Calibrated from device screenshots where the dialog covered the HUD (crop e5b5865,
        // biome 10dbae4, crop ace5b0b): the X sits at buffer (1102, 2385) of 1170x2532, which maps
        // to landscape (0.94, 0.06) under the same rotation the chat button uses.
        static let contentLogCloseButton = CGVector(dx: 0.94, dy: 0.06)
        static let maximumChatOpenAttempts = 3
        static let maximumInputFocusAttempts = 2
    }

    private enum DeathScreenLayout {
        // RESPAWN is the upper of the death screen's two buttons, centred across the screen.
        // Measured from run 46198036212 (redstone, 5722177): its centre sits at buffer (371, 1269)
        // of 1170x2532, which maps to landscape (0.50, 0.68) under the rotation the chat button
        // uses. "Game menu" sits below it at landscape y 0.79.
        static let respawnButton = CGVector(dx: 0.50, dy: 0.68)
    }

    private let commandKeyboard: MinecraftCommandKeyboard
    private let ocr: MinecraftOCRInspector
    private let pixels: MinecraftPixelInspector
    private let onIntermediateScreenshot: (String) -> Void
    private let wait: (TimeInterval) -> Void
    private let tap: (XCUIApplication, CGVector) -> Void
    private let press: (XCUIApplication, CGVector, TimeInterval) -> Void
    private let recognizedText: (String, TimeInterval) -> Bool
    private let recognizedTextCenter: (String, TimeInterval) -> CGPoint?
    private let chatScreenDetector: (TimeInterval) -> Bool
    private var pixelBaselines: [String: Int] = [:]

    /// A baseline captured before the last chat command, or why there is none. `nil` means no
    /// command preceded the assertion, which keeps dialogs and tooltips matching the whole screen.
    private enum PendingChatBaseline {
        case captured(MinecraftOCRInspector.ChatBaseline)
        /// The command went out but the screen could not be read first. An assertion cannot then
        /// tell a reply from an older line, so it fails instead of matching everything on screen.
        case unreadable
    }

    private var pendingChatBaseline: PendingChatBaseline?

    /// The screen text the last successful chat assertion matched. The locate step reads its
    /// coordinates from here; a second OCR pass can miss the reply once the chat line fades.
    private var matchedChatText: String?

    init(
        commandKeyboard: MinecraftCommandKeyboard = MinecraftCommandKeyboard(),
        ocr: MinecraftOCRInspector = MinecraftOCRInspector(),
        pixels: MinecraftPixelInspector = MinecraftPixelInspector(),
        onIntermediateScreenshot: @escaping (String) -> Void = { _ in },
        wait: @escaping (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) },
        tap: @escaping (XCUIApplication, CGVector) -> Void = { app, offset in
            app.coordinate(withNormalizedOffset: offset).tap()
        },
        press: ((XCUIApplication, CGVector, TimeInterval) -> Void)? = nil,
        recognizedText: ((String, TimeInterval) -> Bool)? = nil,
        recognizedTextCenter: ((String, TimeInterval) -> CGPoint?)? = nil,
        chatScreenDetector: ((TimeInterval) -> Bool)? = nil
    ) {
        self.commandKeyboard = commandKeyboard
        self.ocr = ocr
        self.pixels = pixels
        self.onIntermediateScreenshot = onIntermediateScreenshot
        self.wait = wait
        self.tap = tap
        self.press = press ?? { app, offset, seconds in
            app.coordinate(withNormalizedOffset: offset).press(forDuration: seconds)
        }
        let resolvedTextDetector = recognizedText ?? { expected, timeout in
            ocr.waitForRecognizedText(expected, timeout: timeout)
        }
        self.recognizedText = resolvedTextDetector
        self.recognizedTextCenter = recognizedTextCenter ?? { expected, timeout in
            ocr.waitForRecognizedTextCenter(expected, timeout: timeout)
        }
        let resolvedOCR = ocr
        self.chatScreenDetector = chatScreenDetector ?? { timeout in
            // The chat header shows either the classic "Chat and Commands" title or a
            // "My Position" coordinates/sharing variant (observed live on iPhone 13 Pro);
            // the input bar below behaves identically in both, so accept either.
            resolvedOCR.waitForRecognizedText("Chat and Commands", timeout: timeout)
                || resolvedOCR.waitForRecognizedText("My Position", timeout: timeout)
        }
    }

    func execute(_ step: MinecraftPhasedStep, in minecraft: XCUIApplication, resolve: (String) -> String) -> MinecraftStepResult {
        // A gesture moves the screen on; a baseline taken before a command no longer describes
        // what is under the assertion. Waits and pixel reads leave the HUD alone, so the command
        // reply is still the new text after them.
        switch step.action {
        case .wait, .assertText, .assertPixels, .chatCommand:
            break
        default:
            pendingChatBaseline = nil
        }

        switch step.action {
        case .wait(let seconds):
            Thread.sleep(forTimeInterval: seconds)
            return .success(step)
        case .tap(let x, let y):
            minecraft.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            return .success(step)
        case .pressAndHold(let x, let y, let seconds):
            press(minecraft, CGVector(dx: x, dy: y), seconds)
            return .success(step)
        case .tapIfText(let x, let y, let rawExpected):
            let expected = resolve(rawExpected)
            let alternatives = expected
                .split(separator: "|")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if alternatives.contains(where: { recognizedText($0, 1) }) {
                tap(minecraft, CGVector(dx: x, dy: y))
            }
            return .success(step)
        case .tapTextRow(let x, let rawExpected):
            let expected = resolve(rawExpected)
            guard let center = recognizedTextCenter(expected, 4) else {
                return .failure(step, reason: "OCR could not locate the row containing '\(expected)'.")
            }
            tap(minecraft, CGVector(dx: x, dy: center.y))
            return .success(step)
        case .tapTextRowWithContext(let x, let rawTitle, let rawContext):
            let title = resolve(rawTitle)
            let context = resolve(rawContext)
            guard let center = ocr.waitForRecognizedTextRowCenter(title: title, context: context, timeout: 4) else {
                return .failure(
                    step,
                    reason: "OCR could not locate a single world row containing both '\(title)' and '\(context)'."
                )
            }
            tap(minecraft, CGVector(dx: x, dy: center.y))
            return .success(step)
        case .tapUntilText(let x, let y, let fallbackX, let fallbackY, let rawExpected):
            let expected = resolve(rawExpected)
            let candidates = [
                CGVector(dx: x, dy: y),
                CGVector(dx: fallbackX, dy: fallbackY)
            ]
            for (index, offset) in candidates.enumerated() {
                tap(minecraft, offset)
                wait(1)
                if recognizedText(expected, 2) {
                    return .success(step)
                }
                if index < candidates.count - 1 {
                    wait(1)
                }
            }
            return .failure(
                step,
                reason: "OCR did not find '\(expected)' after either calibrated layout tap for \(step.name)."
            )
        case .drag(let x, let y, let endX, let endY):
            let start = minecraft.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
            let end = minecraft.coordinate(withNormalizedOffset: CGVector(dx: endX, dy: endY))
            // A fast synthesized flick (a plain press-then-drag) reads to Minecraft's custom UI
            // engine as a swipe-to-go-back gesture on some screens (confirmed live: it silently
            // bounced the Edit World pack-settings screen back to the world list instead of
            // scrolling). Slow velocity plus a brief hold at the end makes it land as a deliberate
            // scroll instead.
            start.press(forDuration: 0.2, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            return .success(step)
        case .swipeUp:
            minecraft.swipeUp()
            return .success(step)
        case .typeText(let text):
            minecraft.typeText(text)
            return .success(step)
        case .keyboardText(let text):
            for character in text {
                minecraft.keyboardKey(String(character)).tap()
            }
            minecraft.buttons["Done"].tap()
            return .success(step)
        case .numericKeyboardText(let text):
            let numericPlane = minecraft.keyboardKey("numbers")
            guard numericPlane.waitForExistence(timeout: 3) else {
                return .failure(step, reason: "Could not find the keyboard's numeric-plane switch, so \(step.name) would type into the letters plane.")
            }
            numericPlane.tap()
            for character in text {
                minecraft.keyboardKey(String(character)).tap()
            }
            minecraft.buttons["Done"].tap()
            return .success(step)
        case .chatCommand(let text):
            return sendChatCommand(text, in: minecraft, step: step)
        case .assertText(let rawExpected):
            let expected = resolve(rawExpected)
            // Allow `|`-separated alternatives for dialogs that vary by Minecraft version/state
            // (e.g. UI labels that differ across Minecraft releases).
            let alternatives = expected.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            let candidates = alternatives.isEmpty ? [expected] : alternatives
            let baseline: MinecraftOCRInspector.ChatBaseline
            switch pendingChatBaseline {
            case .captured(let captured):
                baseline = captured
            case .unreadable:
                // Keep the marker so a retry of this step still refuses to guess.
                return .failure(step, reason: "The screen could not be read before the command that \(step.name) checks, so its reply cannot be told apart from older chat text.")
            case nil:
                baseline = .empty
            }
            let chatCheck = ocr.waitForChatText(candidates, baseline: baseline)
            guard chatCheck.matched else {
                let observed = chatCheck.newestReply.map { " New chat text: \"\($0)\"." } ?? ""
                // Keep the baseline on failure: the calibration controller can re-run this step, and
                // the retry must stay scoped to the same command rather than fall back to the
                // whole screen.
                return .failure(step, reason: "OCR did not find '\(expected)' after \(step.name).\(observed) Recalibrate this step if Minecraft's UI changed.")
            }
            pendingChatBaseline = nil
            matchedChatText = chatCheck.recognizedText
            return .success(step)
        case .assertPixels(let expectation):
            let count = pixels.count(expectation) ?? -1
            print("[MinecraftE2E] \(step.name): pixel assert saw matched=\(count) for \(expectation)")
            guard pixels.matches(expectation) else {
                onIntermediateScreenshot("\(step.name) - pixel assert failed state")
                return .failure(step, reason: "The expected pixel cluster was not visible after \(step.name) (matched=\(count)).")
            }
            return .success(step)
        case .recordPixelBaseline(let id, let expectation):
            // Several samples, kept as the maximum: one frame can catch a shadow, a fade or a
            // one-off highlight, and that count becomes the noise every later rise is measured
            // against.
            var counts: [Int] = []
            for index in 0..<Self.baselineSampleCount {
                if index > 0 { wait(Self.baselineSampleInterval) }
                guard let count = pixels.count(expectation) else {
                    return .failure(step, reason: "Could not capture a screenshot for pixel baseline '\(id)' before \(step.name).")
                }
                counts.append(count)
            }
            let baselineMax = counts.max() ?? 0
            pixelBaselines[id] = baselineMax
            print("[MinecraftE2E] \(step.name): pixel baseline '\(id)' samples \(counts) max=\(baselineMax) for \(expectation)")
            return .success(step)
        case .assertPixelBurst(let id, let expectation, let minimumIncrease, let sampleInterval, let sampleDuration):
            guard let baselineMax = pixelBaselines[id] else {
                return .failure(step, reason: "No pixel baseline '\(id)' was recorded before \(step.name).")
            }
            // Sample across the effect's whole life: a burst appears and fades inside 1-2 s, so a
            // single frame can miss it in either direction.
            // shortcut: a screenshot costs tens of milliseconds, so the window stretches past
            // sampleDuration; that only adds tail samples, which the fall check benefits from.
            let sampleCount = max(2, Int((sampleDuration / sampleInterval).rounded(.down)))
            var samples: [Int] = []
            for index in 0..<sampleCount {
                if index > 0 { wait(sampleInterval) }
                guard let count = pixels.count(expectation) else {
                    return .failure(step, reason: "Could not capture a screenshot for the burst samples of \(step.name).")
                }
                samples.append(count)
            }
            let outcome = MinecraftPixelBurst.evaluate(
                samples: samples,
                baselineMax: baselineMax,
                minimumIncrease: minimumIncrease
            )
            print(
                "[MinecraftE2E] \(step.name): burst samples \(samples) baseline=\(baselineMax) "
                    + "need \(MinecraftPixelBurst.requiredPeak(baselineMax: baselineMax, minimumIncrease: minimumIncrease)) -> \(outcome)"
            )
            guard outcome.isPass else {
                onIntermediateScreenshot("\(step.name) - pixel burst failed state")
                return .failure(step, reason: outcome.failureReason(stepName: step.name) ?? "The red pixel burst was not visible after \(step.name).")
            }
            return .success(step)
        case .tapUntilPixels(let x, let y, let fallbackX, let fallbackY, let expectation):
            // The pixels are checked before each tap: when the item is
            // already in place no tap fires (a redundant tap would pick it
            // back up onto the cursor). Retries recover taps the engine
            // silently ignores; persistent absence still fails loudly.
            let candidates = [
                CGVector(dx: x, dy: y),
                CGVector(dx: fallbackX, dy: fallbackY)
            ]
            for (index, offset) in candidates.enumerated() {
                let count = pixels.count(expectation) ?? -1
                print("[MinecraftE2E] \(step.name): pixel check \(index + 1) saw matched=\(count) for \(expectation)")
                if pixels.matches(expectation) {
                    return .success(step)
                }
                // Instant taps: a press-and-hold reads as inspect, not
                // actuation, on inventory slots (confirmed live: holds
                // never move items while taps do).
                tap(minecraft, offset)
                wait(1)
                if index < candidates.count - 1 {
                    wait(1)
                }
            }
            let finalCount = pixels.count(expectation) ?? -1
            print("[MinecraftE2E] \(step.name): final pixel check saw matched=\(finalCount) for \(expectation)")
            guard pixels.matches(expectation) else {
                onIntermediateScreenshot("\(step.name) - pixel check failed state")
                return .failure(step, reason: "The expected pixel cluster was not visible after \(step.name) (matched=\(finalCount)).")
            }
            return .success(step)
        case .teleportToLocatedBiome:
            // Prefer the reply the identity assertion just matched: a second screen read can miss
            // the chat line once it starts to fade. Standalone calibration still falls back to OCR.
            guard let target = MinecraftLocateOutput.coordinates(in: matchedChatText ?? ocr.recognizedText()) else {
                onIntermediateScreenshot("\(step.name) - locate output not readable")
                return .failure(step, reason: "OCR could not read the coordinates from the /locate biome result for \(step.name).")
            }
            return sendChatCommand("/tp @s \(target.x) 150 \(target.z) 0 90", in: minecraft, step: step)
        case .visitLocatedBiome(let locateCommand, let maximumBlocks, let maximumHops):
            // The landing step does not assert the biome id: at this font size OCR reads "crimson"
            // as "orinson" and "biome" as "bione" (run 46467891422). The earlier locate proves
            // the id; this step proves the distance. Read the landing reply the locate just
            // produced, scoped by its baseline, and require both a position and a distance.
            let firstReply: String
            if let matched = matchedChatText {
                firstReply = matched
            } else if let pending = pendingChatBaseline {
                guard case .captured(let baseline) = pending else {
                    return .failure(step, reason: "The screen could not be read before the landing locate, so the reply cannot be told apart from older chat text.")
                }
                guard let reply = ocr.waitForLocateReply(baseline: baseline) else {
                    return .failure(step, reason: "The /locate biome reply from the landing position had no readable distance.")
                }
                firstReply = reply
            } else {
                firstReply = ocr.recognizedText()
            }
            guard let firstDistance = MinecraftLocateOutput.distance(in: firstReply),
                  var target = MinecraftLocateOutput.coordinates(in: firstReply) else {
                return .failure(step, reason: "The /locate biome reply before the visit had no readable position or distance, so the biome visit cannot start.")
            }
            var distance = firstDistance
            var previousDistance: Int?
            var hopsTaken = 0
            print("[MinecraftE2E] biome visit: start at (\(target.x), \(target.z)), \(distance) blocks away")
            while true {
                switch MinecraftBiomeVisit.decide(
                    distance: distance,
                    previousDistance: previousDistance,
                    hopsTaken: hopsTaken,
                    maximumBlocks: maximumBlocks,
                    maximumHops: maximumHops
                ) {
                case .arrived(let arrivedAt):
                    print("[MinecraftE2E] biome visit: arrived, \(arrivedAt) blocks away after \(hopsTaken) hop(s)")
                    return .success(step)
                case .noProgress(let hop, let previous, let current):
                    return .failure(
                        step,
                        reason: "Biome visit hop \(hop) did not reduce the distance (from \(previous) to \(current) blocks), so the teleport is not converging."
                    )
                case .exhausted(let hops, let current):
                    return .failure(
                        step,
                        reason: "The player is still \(current) blocks from the biome after \(hops) hops (limit \(maximumHops))."
                    )
                case .hop(let nextHop):
                    previousDistance = distance
                    hopsTaken = nextHop
                    print("[MinecraftE2E] biome visit hop \(nextHop): teleport to (\(target.x), 150, \(target.z)) from \(distance) blocks away")
                    let teleport = sendChatCommand("/tp @s \(target.x) 150 \(target.z) 0 90", in: minecraft, step: step)
                    guard teleport.succeeded else { return teleport }
                    wait(12)
                    let locate = sendChatCommand(locateCommand, in: minecraft, step: step)
                    guard locate.succeeded else { return locate }
                    guard let pendingBaseline = pendingChatBaseline,
                          case .captured(let baseline) = pendingBaseline else {
                        return .failure(step, reason: "The screen could not be read before the locate after hop \(nextHop), so the new distance cannot be told apart from the previous reply.")
                    }
                    guard let nextReply = ocr.waitForLocateReply(baseline: baseline),
                          let nextDistance = MinecraftLocateOutput.distance(in: nextReply),
                          let nextTarget = MinecraftLocateOutput.coordinates(in: nextReply) else {
                        return .failure(step, reason: "The /locate biome reply after hop \(nextHop) had no readable distance or position.")
                    }
                    distance = nextDistance
                    target = nextTarget
                    print("[MinecraftE2E] biome visit hop \(nextHop): located (\(target.x), \(target.z)), \(distance) blocks away")
                }
            }
        case .calibrationRequired(let reason):
            return .failure(step, reason: reason)
        }
    }

    private func sendChatCommand(_ text: String, in minecraft: XCUIApplication, step: MinecraftPhasedStep) -> MinecraftStepResult {
        // A new command invalidates the text the previous assertion matched.
        matchedChatText = nil
        // A Content Log dialog, or the death screen, covers the HUD and the chat lines, so it has to
        // go before the baseline is read: otherwise a reply it hides would look new once it is
        // dismissed.
        dismissBlockingOverlaysIfPresent(in: minecraft)
        // Read the chat log before the command goes out. The next `assertText` must find its text
        // in what appeared after this, so an identical line left by an earlier command cannot
        // satisfy it.
        pendingChatBaseline = ocr.chatTextBaseline().map(PendingChatBaseline.captured) ?? .unreadable

        guard openChatCommandsScreen(in: minecraft) else {
            return .failure(
                step,
                reason: "Minecraft's Chat and Commands screen did not open after \(ChatCommandLayout.maximumChatOpenAttempts) attempts, so the command was not sent."
            )
        }

        // The command keyboard drives raw key elements, so a missing keyboard here would fail deep
        // inside key lookup with no indication of which tap missed. Check it up front instead.
        var keyboardAppeared = false
        for attempt in 1...ChatCommandLayout.maximumInputFocusAttempts {
            tap(minecraft, ChatCommandLayout.commandInput)
            wait(2)
            onIntermediateScreenshot("Chat screen after focusing the command input field (attempt \(attempt))")
            if minecraft.keyboards.element.waitForExistence(timeout: 5) {
                keyboardAppeared = true
                break
            }
        }
        guard keyboardAppeared else {
            return .failure(step, reason: "The on-screen keyboard did not appear after focusing Minecraft's chat input, so the command could not be typed.")
        }
        // Per-key taps rather than typeText: Minecraft's chat field is custom-drawn and never reports
        // keyboard focus to the accessibility layer, so typeText fails with "Neither element nor any
        // descendant has keyboard focus" even while the software keyboard is plainly up.
        commandKeyboard.type(text, in: minecraft)
        wait(1)
        onIntermediateScreenshot("Chat input after typing the command")
        tap(minecraft, ChatCommandLayout.submit)
        wait(2)
        return .success(step)
    }

    private func openChatCommandsScreen(in minecraft: XCUIApplication) -> Bool {
        dismissBlockingOverlaysIfPresent(in: minecraft)
        for attempt in 1...ChatCommandLayout.maximumChatOpenAttempts {
            tap(minecraft, ChatCommandLayout.chatButton)
            wait(2)
            onIntermediateScreenshot("Chat screen after tapping the chat button (attempt \(attempt))")
            if chatScreenDetector(1) {
                return true
            }
            if attempt < ChatCommandLayout.maximumChatOpenAttempts {
                wait(1)
                // A command that logs a content error can pop the Content Log mid-run, and a mob
                // can kill a survival player between commands, so re-check after every missed
                // open rather than only once before the first attempt.
                dismissBlockingOverlaysIfPresent(in: minecraft)
            }
        }
        return false
    }

    /// Clears the screens Minecraft can draw over the whole HUD between a world loading and the
    /// next chat command. Each one covers the chat button, so every open attempt taps nothing and
    /// the command never runs. Both are seen on device: a pack's Content Log History at world load,
    /// and the death screen when a reused world is left in survival.
    func dismissBlockingOverlaysIfPresent(in minecraft: XCUIApplication) {
        dismissContentLogIfPresent(in: minecraft)
        dismissDeathScreenIfPresent(in: minecraft)
    }

    /// Dismisses Minecraft's Content Log History dialog when a pack logs content errors at world
    /// load. The dialog covers the whole HUD (including the chat button), so the first chat
    /// command after loading a world with pack errors fails all open attempts unless it is closed.
    /// Seen covering the HUD at world-load on crop (e5b5865), biome (10dbae4) and crop (ace5b0b)
    /// with the world fully rendered behind it — not a loading, keyboard-focus or missed-tap problem.
    private func dismissContentLogIfPresent(in minecraft: XCUIApplication) {
        guard recognizedText("Content Log", 2) else { return }
        onIntermediateScreenshot("Content Log dialog covering the HUD - dismissing it")
        tap(minecraft, ChatCommandLayout.contentLogCloseButton)
        wait(1)
        onIntermediateScreenshot("HUD after dismissing the Content Log dialog")
    }

    /// Dismisses the death screen left by survival damage. Run 46198036212 reused a "craftberry
    /// test" world left in survival: a zombie killed the player during the 45s world-load wait, and
    /// all three chat-open taps landed on the death screen instead of the chat button. Respawn is
    /// the only path back to the HUD; the scenario's own `/tp` and gamemode steps recover position.
    private func dismissDeathScreenIfPresent(in minecraft: XCUIApplication) {
        // Guard on the title only: "Respawn" is a common word and a false positive would tap the
        // world mid-run, while "You Died" is unique to this screen. The check is bounded at 1s
        // because it runs before every chat command and the title is the largest text on screen.
        guard recognizedText("You Died", 1) else { return }
        onIntermediateScreenshot("Death screen covering the HUD - respawning")
        tap(minecraft, DeathScreenLayout.respawnButton)
        wait(2)
        onIntermediateScreenshot("HUD after respawning")
    }
}
