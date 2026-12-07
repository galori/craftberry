import CoreImage
import Foundation
import ImageIO
import Vision
import XCTest

struct MinecraftOCRInspector {
    /// Both landscape orientations, then both portrait ones.
    ///
    /// Minecraft renders landscape inside the device's portrait screen buffer, and which of the two
    /// landscape orientations it settles in varies between runs: confirmed live on two otherwise
    /// identical runs, where the second captured every in-world frame rotated 180° from the first
    /// and so every OCR assertion missed text that was plainly on screen. Taps are unaffected
    /// because XCUITest normalizes those to the interface orientation — only the raw screenshot
    /// buffer flips — which is what makes the failure so confusing: the run drives the UI correctly
    /// and then fails to read the result.
    let orientations: [CGImagePropertyOrientation] = [.left, .right, .up, .down]

    /// Vision has hung inside a single `perform` on device runs, leaving the test waiting forever
    /// for a reply that was already on screen. Each orientation gets this long; a timeout returns
    /// no text for that orientation, and the caller's normal retry/failure path takes over.
    var recognitionTimeout: TimeInterval = 2
    /// Injectable so a regression test can prove a stuck Vision call cannot hang the test runner.
    var recognize: (CGImage, CGImagePropertyOrientation, VNRecognizeTextRequest) throws -> Void = { image, orientation, request in
        try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])
    }

    private final class OCRRecognitionOutcome: @unchecked Sendable {
        var succeeded = false
        var error: Error?
    }

    /// Accurate recognition has stopped responding partway through long runs on the test phone.
    /// Once that happens every later accurate request fails, so the rest of the run uses fast mode.
    private final class OCRRecognitionState: @unchecked Sendable {
        static let shared = OCRRecognitionState()
        private let lock = NSLock()
        private var fast = false

        var useFast: Bool {
            lock.lock()
            defer { lock.unlock() }
            return fast
        }

        func markFast() {
            lock.lock()
            fast = true
            lock.unlock()
        }

        func reset() {
            lock.lock()
            fast = false
            lock.unlock()
        }
    }

    /// Bounded so a stuck Vision call cannot spawn an unbounded number of blocked workers.
    private static let recognitionQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.craftberry.minecraft-ocr"
        queue.maxConcurrentOperationCount = 4
        return queue
    }()

    func recognizedText() -> String {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else {
            XCTFail("Could not create a CGImage for Minecraft OCR")
            return ""
        }
        return recognizedText(in: image)
    }

    func resetRecognitionState() {
        OCRRecognitionState.shared.reset()
    }

    /// One screenshot for a present/absent check. Overlay guards call this instead of polling:
    /// an absent overlay must not run four full OCR sweeps for the whole timeout.
    func hasText(_ expected: String) -> Bool {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else {
            XCTFail("Could not create a CGImage for Minecraft OCR")
            return false
        }
        return orientations.contains { orientation in
            guard let lines = recognizedOCRLineStates(in: image, orientation: orientation) else {
                return false
            }
            return lines.contains { $0.text.localizedCaseInsensitiveContains(expected) }
        }
    }

    func recognizedText(in image: CGImage) -> String {
        orientations.flatMap { recognizedLines(in: image, orientation: $0) }.joined(separator: "\n")
    }

    /// The world list's text in the screenshot buffer's own frame, which is the only frame whose
    /// boxes map back to the interface without another unknown rotation. Read in `.up`: Vision's
    /// boxes then keep the buffer's coordinates.
    func worldListBufferLines() -> [MinecraftBufferLine] {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else {
            XCTFail("Could not create a CGImage for Minecraft OCR")
            return []
        }
        return worldListBufferLines(in: image)
    }

    func worldListBufferLines(in image: CGImage) -> [MinecraftBufferLine] {
        guard let request = recognizedRequest(image: image, orientation: .up) else { return [] }
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox
            return MinecraftBufferLine(
                text: text,
                minX: box.minX,
                maxX: box.maxX,
                minY: box.minY,
                maxY: box.maxY
            )
        }
    }

    /// Reads Minecraft's Edit World screen once: every orientation's text, plus the "World name"
    /// field's value from the two landscape orientations, which are the only ones whose line order
    /// keeps the value beside its label on this screen.
    func editWorldScreenReading() -> MinecraftEditWorldScreenReading {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else {
            XCTFail("Could not create a CGImage for Minecraft OCR")
            return MinecraftEditWorldScreenReading()
        }
        return editWorldScreenReading(in: image)
    }

    func editWorldScreenReading(in image: CGImage) -> MinecraftEditWorldScreenReading {
        let groups = orientations.map { (orientation: $0, lines: recognizedLines(in: image, orientation: $0)) }
        var reading = MinecraftEditWorldScreenReading()
        reading.lines = groups.flatMap(\.lines)
        for group in groups where group.orientation == .left || group.orientation == .right {
            var lines = group.lines
            // Both landscape orientations show the same screen; the 180° one reads its lines
            // bottom to top, so flip it before looking for the line after the label.
            if group.orientation == .right { lines.reverse() }
            if let worldName = MinecraftWorldTitleMatcher.worldNameFieldValue(in: lines) {
                reading.worldNames.append(worldName)
            }
        }
        return reading
    }

    func waitForRecognizedText(_ expected: String, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let image = XCUIScreen.main.screenshot().image.cgImage, contains(expected, in: image) {
                return true
            }
            usleep(150_000)
        } while Date() < deadline
        return false
    }

    func waitForRecognizedTextCenter(_ expected: String, timeout: TimeInterval) -> CGPoint? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let image = XCUIScreen.main.screenshot().image.cgImage,
               let center = recognizedTextCenter(expected, in: image) {
                return center
            }
            usleep(150_000)
        } while Date() < deadline
        return nil
    }

    /// The total budget one `assertText` chat check may spend. It polls a fresh screenshot on
    /// every attempt and accepts a match only when two consecutive attempts read it, so a line
    /// still being drawn cannot pass. 12s is roughly three times the old 3s single check, which
    /// is what a render-then-settle wait costs on the dedicated iPhone 13 Pro.
    static let chatTextBudget: TimeInterval = 12

    /// What the screen's text looked like before a command was sent, per screenshot orientation.
    /// Handed back to `waitForChatText` so the following assertion can require its text to be new.
    struct ChatBaseline {
        let linesByOrientation: [CGImagePropertyOrientation: [MinecraftOCRLine]]
        /// When the screen was read. Minecraft clears a chat line from the fading HUD about 15s
        /// after it arrives (run 46203583071: the reply was still read 14s after it rendered and
        /// gone in the next screenshot), so a copy this baseline saw cannot still be on screen
        /// once that window has passed.
        let capturedAt: Date

        static let chatHUDLifetime: TimeInterval = 20

        /// No command preceded the assertion, so every occurrence counts and the window is moot.
        static let empty = ChatBaseline(linesByOrientation: [:], capturedAt: .distantPast)
    }

    /// True once the pre-command copy of a chat line must have faded out of the HUD.
    static func baselineHasExpired(_ baseline: ChatBaseline) -> Bool {
        Date().timeIntervalSince(baseline.capturedAt) > ChatBaseline.chatHUDLifetime
    }

    /// Reads every orientation before a chat command is sent. Minecraft keeps older chat lines on
    /// screen, so this is the watermark that stops a repeated reply from satisfying a later step.
    ///
    /// Returns nil when no screenshot could be captured after three tries. Callers must not read
    /// that as "the screen was empty": an unreadable baseline cannot prove that a later match is
    /// new, so it must be kept distinct from `empty`.
    func chatTextBaseline() -> ChatBaseline? {
        for _ in 0..<3 {
            if let image = XCUIScreen.main.screenshot().image.cgImage {
                return chatTextBaseline(in: image)
            }
            usleep(100_000)
        }
        return nil
    }

    /// Reads one image for the baseline. Returns nil when any orientation could not be read, so
    /// an OCR timeout is never mistaken for a screen with no old chat to exclude.
    func chatTextBaseline(in image: CGImage) -> ChatBaseline? {
        var lines: [CGImagePropertyOrientation: [MinecraftOCRLine]] = [:]
        for orientation in orientations {
            guard let recognized = recognizedOCRLineStates(in: image, orientation: orientation) else {
                return nil
            }
            lines[orientation] = recognized
        }
        return ChatBaseline(linesByOrientation: lines, capturedAt: Date())
    }

    /// What a chat assertion saw. `newestReply` is the newest text that appeared after the
    /// command, kept so a miss can quote Minecraft's actual answer instead of only complaining
    /// that OCR did not find the expected phrase.
    struct ChatTextResult {
        let matched: Bool
        let newestReply: String?
        /// The matched reply and the lines below it (the locate coordinates live there). The
        /// locate step reads its position from here, so it needs no second OCR pass after the
        /// chat line fades.
        let recognizedText: String?
    }

    /// Waits for `expected` to appear in text that is new since `baseline`.
    ///
    /// Each attempt takes a fresh screenshot and re-runs OCR; nothing is cached between attempts.
    /// An attempt that finds the phrase is not trusted on its own: the next attempt re-reads the
    /// same orientation and the match must still be there, so OCR never decides on a chat line
    /// that is still rendering. Every attempt's recognized text is printed when the budget runs
    /// out, so the next miss is diagnosable from the CI log without a new run.
    func waitForChatText(
        _ expected: [String],
        baseline: ChatBaseline,
        timeout: TimeInterval = chatTextBudget
    ) -> ChatTextResult {
        guard !expected.isEmpty else { return ChatTextResult(matched: true, newestReply: nil, recognizedText: nil) }
        let deadline = Date().addingTimeInterval(timeout)
        var previousMatch: (orientation: CGImagePropertyOrientation, bottom: CGFloat)?
        var attempts: [String] = []
        var newestReply: String?
        var matchedLinesText: String?

        repeat {
            guard let image = XCUIScreen.main.screenshot().image.cgImage else {
                attempts.append("screenshot unavailable")
                usleep(150_000)
                continue
            }
            // Once a match is seen, only re-read the orientation that produced it; on a miss,
            // sweep all four again so a run whose buffer flipped orientation still recovers.
            let order = previousMatch.map { [$0.orientation] } ?? orientations
            var attemptText: [String] = []
            var match: (orientation: CGImagePropertyOrientation, bottom: CGFloat)?
            let baselineExpired = Self.baselineHasExpired(baseline)

            for orientation in order {
                guard let lines = recognizedOCRLineStates(in: image, orientation: orientation) else {
                    attemptText.append("\(orientationLabel(orientation)):\nOCR unavailable")
                    continue
                }
                attemptText.append("\(orientationLabel(orientation)):\n" + lines.map(\.text).joined(separator: "\n"))
                if newestReply == nil,
                   let reply = Self.newestLines(in: lines, baseline: baseline.linesByOrientation[orientation] ?? []) {
                    newestReply = reply
                }
                if let found = MinecraftChatMatching.newestMatch(
                    for: expected,
                    in: lines,
                    baseline: baseline.linesByOrientation[orientation] ?? [],
                    baselineExpired: baselineExpired
                ) {
                    match = (orientation, found.bottom)
                    // From the matched reply to the bottom of the screen: that keeps the reply's
                    // following lines (the coordinates) and drops older chat above it.
                    if let last = lines.lastIndex(where: { $0.bottom == found.bottom }) {
                        let start = max(lines.startIndex, last - found.lineCount + 1)
                        matchedLinesText = lines[start...].map(\.text).joined(separator: "\n")
                    }
                    break
                }
            }
            attempts.append(attemptText.joined(separator: "\n"))

            if let match, let previousMatch, previousMatch.orientation == match.orientation {
                return ChatTextResult(matched: true, newestReply: newestReply, recognizedText: matchedLinesText)
            }
            previousMatch = match
            usleep(150_000)
        } while Date() < deadline

        let wanted = expected.joined(separator: " | ")
        for (index, attempt) in attempts.enumerated() {
            print("[MinecraftE2E] chat OCR attempt \(index + 1)/\(attempts.count) for '\(wanted)':\n\(String(attempt.prefix(2_000)))")
        }
        return ChatTextResult(matched: false, newestReply: newestReply, recognizedText: nil)
    }

    /// Waits for a locate reply below `baseline` and returns the newest text that reports a
    /// distance. The reply must read the same distance twice, so a half-drawn number is not used.
    func waitForLocateReply(baseline: ChatBaseline, timeout: TimeInterval = chatTextBudget) -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        var previous: (text: String, distance: Int)?
        repeat {
            guard let image = XCUIScreen.main.screenshot().image.cgImage else {
                usleep(150_000)
                continue
            }
            let expired = Self.baselineHasExpired(baseline)
            var found: (text: String, distance: Int)?
            for orientation in orientations {
                guard let lines = recognizedOCRLineStates(in: image, orientation: orientation) else {
                    continue
                }
                let baselineLines = baseline.linesByOrientation[orientation] ?? []
                let baselineBottom = baselineLines.map(\.bottom).max()
                let newLines = lines.filter { line in
                    if expired { return true }
                    guard let baselineBottom else { return true }
                    return line.bottom > baselineBottom + MinecraftChatMatching.baselineTolerance
                }
                let text = newLines.map(\.text).joined(separator: " ")
                if let distance = MinecraftLocateOutput.distance(in: text) {
                    found = (text, distance)
                    break
                }
            }
            if let found, found.distance == previous?.distance { return found.text }
            previous = found
            usleep(150_000)
        } while Date() < deadline
        return nil
    }

    /// The bottom-most lines that were not on screen before the command, joined for a failure
    /// reason. Diagnostic only: it never widens what the assertion accepts.
    private static func newestLines(in lines: [MinecraftOCRLine], baseline: [MinecraftOCRLine]) -> String? {
        let before = Set(baseline.map(\.text))
        let added = lines.filter { !before.contains($0.text) }.suffix(6)
        guard !added.isEmpty else { return nil }
        return String(added.map(\.text).joined(separator: " ").prefix(400))
    }

    private func orientationLabel(_ orientation: CGImagePropertyOrientation) -> String {
        switch orientation {
        case .left: "left"
        case .right: "right"
        case .up: "up"
        case .down: "down"
        case .upMirrored, .downMirrored, .leftMirrored, .rightMirrored: "mirrored"
        @unknown default: "unknown"
        }
    }

    private func recognizedTextCenter(_ expected: String, in image: CGImage) -> CGPoint? {
        for orientation in orientations {
            guard let request = recognizedRequest(image: image, orientation: orientation) else {
                continue
            }
            let candidates = (request.results ?? []).compactMap { observation -> (String, CGRect)? in
                guard let text = observation.topCandidates(1).first?.string else { return nil }
                return (text, observation.boundingBox)
            }
            if let boundingBox = Self.bottommostBoundingBox(matching: expected, among: candidates) {
                return CGPoint(x: boundingBox.midX, y: 1 - boundingBox.midY)
            }
        }
        return nil
    }

    static func bottommostBoundingBox(
        matching expected: String,
        among candidates: [(text: String, boundingBox: CGRect)]
    ) -> CGRect? {
        candidates
            .filter { $0.text.localizedCaseInsensitiveContains(expected) }
            .max { first, second in
                (1 - first.boundingBox.midY) < (1 - second.boundingBox.midY)
            }?
            .boundingBox
    }

    /// Stops at the first orientation that matches rather than recognizing all four every time.
    /// Some of the text this waits on is transient — an item-name tooltip fades after about a
    /// second — so a full four-orientation pass per poll would risk spending the tooltip's whole
    /// lifetime inside a single poll of Vision.
    /// Chat lines wrap mid-message (run 46124610130: "has 1 items that match the" +
    /// "criteria"), and Vision returns each visual line separately, so join with a
    /// space: joining with newline breaks every multi-word assert that wraps.
    private func contains(_ expected: String, in image: CGImage) -> Bool {
        orientations.contains { orientation in
            recognizedLines(in: image, orientation: orientation)
                .joined(separator: " ")
                .localizedCaseInsensitiveContains(expected)
        }
    }

    private func recognizedLines(in image: CGImage, orientation: CGImagePropertyOrientation) -> [String] {
        (recognizedOCRLineStates(in: image, orientation: orientation) ?? []).map(\.text)
    }

    private func recognizedOCRLineStates(in image: CGImage, orientation: CGImagePropertyOrientation) -> [MinecraftOCRLine]? {
        guard let request = recognizedRequest(image: image, orientation: orientation) else { return nil }
        return (request.results ?? [])
            .compactMap { observation -> MinecraftOCRLine? in
                guard let text = observation.topCandidates(1).first?.string else { return nil }
                return MinecraftOCRLine(text: text, boundingBox: observation.boundingBox)
            }
            .sorted { $0.top < $1.top }
    }

    /// One recognition request with the current level. Accurate mode stops responding partway
    /// through long runs on the test phone, so the first failure falls back to fast mode for the
    /// rest of the process. Fast mode keeps the same text checks; it is not a skipped assertion.
    private func recognizedRequest(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) -> VNRecognizeTextRequest? {
        let useFast = OCRRecognitionState.shared.useFast
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = useFast ? .fast : .accurate
        request.usesLanguageCorrection = !useFast
        if performRecognition(request, image: image, orientation: orientation) {
            return request
        }
        guard !useFast else { return nil }

        OCRRecognitionState.shared.markFast()
        print("[MinecraftOCR] accurate recognition unavailable; using fast mode")
        let fastRequest = VNRecognizeTextRequest()
        fastRequest.recognitionLevel = .fast
        fastRequest.usesLanguageCorrection = false
        return performRecognition(fastRequest, image: image, orientation: orientation) ? fastRequest : nil
    }

    /// Runs Vision off the test's main thread with a bounded wait. A timeout cannot prove the
    /// screen was empty, so callers that need proof return nil/failure rather than treating it
    /// as a clean read.
    private func performRecognition(
        _ request: VNRecognizeTextRequest,
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) -> Bool {
        let recognize = self.recognize
        let outcome = OCRRecognitionOutcome()
        let semaphore = DispatchSemaphore(value: 0)
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak operation] in
            defer { semaphore.signal() }
            guard let operation, !operation.isCancelled else { return }
            autoreleasepool {
                do {
                    try recognize(image, orientation, request)
                    outcome.succeeded = true
                } catch {
                    outcome.error = error
                }
            }
        }
        Self.recognitionQueue.addOperation(operation)
        if semaphore.wait(timeout: .now() + recognitionTimeout) == .timedOut {
            operation.cancel()
            print("[MinecraftOCR] Vision recognition timed out after \(recognitionTimeout)s (\(orientationLabel(orientation)))")
            return false
        }
        if let error = outcome.error {
            XCTFail("Minecraft OCR failed: \(error)")
            return false
        }
        return outcome.succeeded
    }
}

/// Reads Minecraft's launch screen until it is safe to tap: the first-run sign-in dialog and the
/// world list are the only two states that matter.
///
/// A fresh install can show "Welcome to Minecraft!" about 13s after the app comes forward, so the
/// old launch sleep of 8s plus a 2s check looked too early and the following tap landed on the
/// dialog (run 46339510291: dialog at 48s, no world list at 56s). Polling instead of sleeping a
/// fixed window keeps a run whose launch shows no dialog at one screen read, because the world
/// list is the other clear state and stops the wait at once.
struct MinecraftWelcomeDialogWatch {
    static let dialogMarker = "Welcome to Minecraft"
    static let maybeLaterMarker = "Maybe later"
    /// Present on the world list and not on the main menu, so it proves the dialog cannot block
    /// the next tap any more.
    static let worldListMarker = "Create new world"
    /// Long enough for a slow first launch, and about twice the observed 13s dialog delay.
    static let deadline: TimeInterval = 22
    static let pollInterval: TimeInterval = 0.5

    enum Observation: Equatable {
        case welcomeDialog
        case worldList
        /// Neither: still loading, or between screens.
        case unclear
    }

    static func observe(_ recognizedText: String) -> Observation {
        if recognizedText.localizedCaseInsensitiveContains(dialogMarker) { return .welcomeDialog }
        if recognizedText.localizedCaseInsensitiveContains(worldListMarker) { return .worldList }
        return .unclear
    }

    /// Polls the screen until it shows the dialog or the world list, or `timeout` passes.
    /// Returns `.unclear` only when the whole window was spent on neither state.
    static func await(
        timeout: TimeInterval = deadline,
        pollInterval: TimeInterval = MinecraftWelcomeDialogWatch.pollInterval,
        now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        sleep: (TimeInterval) -> Void = { usleep(useconds_t(($0 * 1_000_000).rounded())) },
        readScreen: () -> String
    ) -> Observation {
        let start = now()
        repeat {
            let observation = observe(readScreen())
            if observation != .unclear { return observation }
            sleep(pollInterval)
        } while now() - start < timeout
        return .unclear
    }
}

struct MinecraftPixelInspector {
    /// Minecraft renders landscape inside the device's portrait screenshot buffer. Normalize the
    /// raw buffer before sampling calibrated interface coordinates. Only the two landscape
    /// orientations are plausible in-game; the portrait views map calibrated regions onto
    /// unrelated transposed patches (live: hotbar red leaking into an empty-cell region),
    /// which would false-pass absence checks.
    private let orientations: [CGImagePropertyOrientation] = [.left, .right]

    func matches(_ expectation: MinecraftPixelExpectation) -> Bool {
        guard let count = count(expectation) else { return false }
        return decide(count: count, for: expectation)
    }

    /// The matched-pixel count for logging what a pixel step actually saw. Nil
    /// when no screenshot could be captured, or when the buffer could not be put
    /// into the landscape view the calibrated regions are written in. Only
    /// tagless synthetic images fall back to trying both landscape orientations.
    /// Max-across-rotations must never feed absence checks: a transposed
    /// view of red-hotbar UI reads hundreds of red pixels for an empty
    /// slot and would false-fail every absence (confirmed live).
    func count(_ expectation: MinecraftPixelExpectation) -> Int? {
        // Each sample's screenshot, turned copy and bitmap are released before the next one:
        // the burst takes ten back to back with only `Thread.sleep` between them, which never
        // drains the autorelease pool, so without this they all stay alive until the step ends.
        let sampled: Int? = autoreleasepool {
            guard let image = XCUIScreen.main.screenshot().image.cgImage else { return nil }
            return count(expectation, inPortraitBuffer: image)
        }
        guard let count = sampled else { return nil }
        print(
            "[MinecraftE2E] pixel region \(regionDescription(expectation)) "
                + "sampled \(Self.liveLandscapeOrientation.rawValue) matched=\(count)"
        )
        return count
    }

    /// Counts a portrait screenshot buffer through the same landscape view a live sample uses.
    /// Nil when the turn does not produce a landscape image: a region is reported in landscape
    /// coordinates, so a still-portrait buffer would sample a transposed patch and report it
    /// under the calibrated rectangle.
    func count(
        _ expectation: MinecraftPixelExpectation,
        inPortraitBuffer image: CGImage,
        orientation: CGImagePropertyOrientation = MinecraftPixelInspector.liveLandscapeOrientation
    ) -> Int? {
        guard let oriented = orientedImage(image, orientation: orientation),
              oriented.width > oriented.height else { return nil }
        let (xRange, yRange) = region(for: expectation)
        return pixelCount(
            in: oriented,
            xRange: xRange,
            yRange: yRange,
            cyan: isCyan(expectation),
            itemContrast: isItemContrast(expectation),
            redSand: isRedSand(expectation),
            brown: isBrown(expectation)
        )
    }

    private func regionDescription(_ expectation: MinecraftPixelExpectation) -> String {
        let (xRange, yRange) = region(for: expectation)
        return "x \(xRange.lowerBound)...\(xRange.upperBound) y \(yRange.lowerBound)...\(yRange.upperBound)"
    }

    func count(_ expectation: MinecraftPixelExpectation, in image: CGImage) -> Int {
        let (xRange, yRange) = region(for: expectation)
        let cyan = isCyan(expectation)
        let brown = isBrown(expectation)
        return orientations.compactMap { orientation in
            orientedImage(image, orientation: orientation).map {
                pixelCount(
                    in: $0,
                    xRange: xRange,
                    yRange: yRange,
                    cyan: cyan,
                    itemContrast: isItemContrast(expectation),
                    redSand: isRedSand(expectation),
                    brown: brown
                )
            }
        }.max() ?? 0
    }

    private func isCyan(_ expectation: MinecraftPixelExpectation) -> Bool {
        if case .cyanCluster = expectation { return true }
        return false
    }

    private func isRedSand(_ expectation: MinecraftPixelExpectation) -> Bool {
        if case .redSandCluster = expectation { return true }
        return false
    }

    private func isItemContrast(_ expectation: MinecraftPixelExpectation) -> Bool {
        switch expectation {
        case .itemContrastCluster, .itemContrastAbsent:
            true
        default:
            false
        }
    }

    private func isBrown(_ expectation: MinecraftPixelExpectation) -> Bool {
        switch expectation {
        case .brownCluster, .brownAbsent:
            true
        default:
            false
        }
    }

    func matches(_ expectation: MinecraftPixelExpectation, in image: CGImage) -> Bool {
        decide(count: count(expectation, in: image), for: expectation)
    }

    private func decide(count: Int, for expectation: MinecraftPixelExpectation) -> Bool {
        switch expectation {
        case .redstonePickaxeOutput, .redCluster, .cyanCluster, .redSandCluster, .itemContrastCluster, .brownCluster:
            return count >= minimumCount(for: expectation)
        case .redAbsent, .itemContrastAbsent, .brownAbsent:
            return count <= maximumCount(for: expectation)
        }
    }

    /// Picks the landscape view the calibrated regions and taps are written in.
    ///
    /// The buffer is always portrait with the game turned inside it, and its own orientation tag
    /// cannot be trusted for a live game: run 46425512285's baseline read 7,926 red pixels in a
    /// rectangle while the exported frame of the same instant holds 918 in this view and 17,913 in
    /// the transposed one, so the tag was making the sampler read a different patch of the screen
    /// than the one the step reported.
    ///
    /// This is the 90° counter-clockwise turn, fixed by the suite's own live calibration: the
    /// Content Log close button sits at buffer (1102, 2385) of 1170x2532 and at tappable landscape
    /// (0.94, 0.06). Taps do not depend on it, so a rig mounted the other way needs this flipped
    /// together with every pixel region; the sampler prints the orientation it used, so that shows
    /// up as a wrong count rather than a silent pass.
    static let liveLandscapeOrientation: CGImagePropertyOrientation = .left

    private func region(for expectation: MinecraftPixelExpectation) -> (ClosedRange<CGFloat>, ClosedRange<CGFloat>) {
        switch expectation {
        case .redstonePickaxeOutput:
            return (0.67...0.73, 0.65...0.76)
        case .redCluster(let xRange, let yRange, _):
            return (xRange, yRange)
        case .redAbsent(let xRange, let yRange, _):
            return (xRange, yRange)
        case .cyanCluster(let xRange, let yRange, _):
            return (xRange, yRange)
        case .redSandCluster(let xRange, let yRange, _):
            return (xRange, yRange)
        case .itemContrastCluster(let xRange, let yRange, _):
            return (xRange, yRange)
        case .itemContrastAbsent(let xRange, let yRange, _):
            return (xRange, yRange)
        case .brownCluster(let xRange, let yRange, _):
            return (xRange, yRange)
        case .brownAbsent(let xRange, let yRange, _):
            return (xRange, yRange)
        }
    }

    func minimumCount(for expectation: MinecraftPixelExpectation) -> Int {
        switch expectation {
        case .redstonePickaxeOutput:
            return 20
        case .redCluster(_, _, let minimumCount):
            return minimumCount
        case .cyanCluster(_, _, let minimumCount):
            return minimumCount
        case .redSandCluster(_, _, let minimumCount):
            return minimumCount
        case .itemContrastCluster(_, _, let minimumCount):
            return minimumCount
        case .brownCluster(_, _, let minimumCount):
            return minimumCount
        case .redAbsent, .itemContrastAbsent, .brownAbsent:
            return 0
        }
    }

    func maximumCount(for expectation: MinecraftPixelExpectation) -> Int {
        switch expectation {
        case .redstonePickaxeOutput:
            return Int.max
        case .redCluster:
            return Int.max
        case .cyanCluster:
            return Int.max
        case .redSandCluster:
            return Int.max
        case .itemContrastCluster:
            return Int.max
        case .brownCluster:
            return Int.max
        case .redAbsent(_, _, let maximumCount), .itemContrastAbsent(_, _, let maximumCount), .brownAbsent(_, _, let maximumCount):
            return maximumCount
        }
    }

    /// One render context for every turn. A `CIContext` is expensive and caches render resources;
    /// a new one per sample is what run 47455327128 built ten of in four seconds before CoreImage
    /// reported "CIRenderDestination ... requires a valid data argument" on the burst samples.
    static let renderContext = CIContext()

    private func orientedImage(_ image: CGImage, orientation: CGImagePropertyOrientation) -> CGImage? {
        let ciImage = CIImage(cgImage: image).oriented(forExifOrientation: Int32(orientation.rawValue))
        return Self.renderContext.createCGImage(ciImage, from: ciImage.extent)
    }

    /// Red sand's top face reads orange-red with almost no blue. Dirt, grass and logs fail the
    /// red-to-green ratio, so a plains or forest surface does not count.
    static func isRedSand(red: Int, green: Int, blue: Int) -> Bool {
        red > 110 && red * 10 > green * 16 && green > blue * 2
    }

    private func redPixelCount(in image: CGImage, xRange: ClosedRange<CGFloat>, yRange: ClosedRange<CGFloat>) -> Int {
        pixelCount(in: image, xRange: xRange, yRange: yRange, cyan: false, itemContrast: false, brown: false)
    }

    // swiftlint:disable:next function_parameter_count
    private func pixelCount(
        in image: CGImage,
        xRange: ClosedRange<CGFloat>,
        yRange: ClosedRange<CGFloat>,
        cyan: Bool,
        itemContrast: Bool,
        redSand: Bool = false,
        brown: Bool
    ) -> Int {
        let width = image.width
        let height = image.height
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return 0 }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let pixels = context.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) else { return 0 }

        let pixelXRange = Int(CGFloat(width) * xRange.lowerBound)..<Int(CGFloat(width) * xRange.upperBound)
        let pixelYRange = Int(CGFloat(height) * yRange.lowerBound)..<Int(CGFloat(height) * yRange.upperBound)
        var matchedPixels = 0
        for y in pixelYRange {
            for x in pixelXRange {
                let offset = ((y * width) + x) * 4
                let red = Int(pixels[offset])
                let green = Int(pixels[offset + 1])
                let blue = Int(pixels[offset + 2])
                if redSand {
                    if Self.isRedSand(red: red, green: green, blue: blue) { matchedPixels += 1 }
                } else if itemContrast {
                    let brightest = max(red, green, blue)
                    let darkest = min(red, green, blue)
                    if brightest > 205 || darkest < 72 { matchedPixels += 1 }
                } else if brown {
                    // Hunger drumstick fill has substantial green; pure-red
                    // health hearts must not be counted as hunger pixels.
                    if red > 110, green * 3 > red, green < red, blue * 2 < red { matchedPixels += 1 }
                } else if cyan {
                    if blue > 140, blue > red * 2, green > red * 2 { matchedPixels += 1 }
                } else if red > green * 2, red > blue * 2 {
                    // Colour dominance only. An absolute brightness floor made the result depend on
                    // the room's light level: run 46425512285's effect scene renders the pack's own
                    // red (220,58,58) at (137,36,36), three below the 140 gate this used to apply,
                    // so a screen 57% covered in that red scored zero.
                    matchedPixels += 1
                }
            }
        }
        return matchedPixels
    }
}

/// What a sampled one-shot effect did in the rectangle it was measured in.
enum MinecraftPixelBurstOutcome: Equatable {
    case passed
    case neverRose(baselineMax: Int, peak: Int, needed: Int)
    case neverFell(baselineMax: Int, tail: Int, ceiling: Int)

    var isPass: Bool { self == .passed }

    func failureReason(stepName: String) -> String? {
        switch self {
        case .passed:
            return nil
        case .neverRose(let baselineMax, let peak, let needed):
            return "The red pixel burst never rose after \(stepName): its peak was \(peak) against this rectangle's own pre-tap noise of \(baselineMax), which needs \(needed)."
        case .neverFell(let baselineMax, let tail, let ceiling):
            return "Red pixels stayed up after \(stepName): the last sample read \(tail) against a pre-tap noise of \(baselineMax) and had to fall to \(ceiling) or below, so this rectangle holds a permanent red object rather than a burst that faded."
        }
    }
}

/// Decides a one-shot effect from a series of pixel counts, kept free of XCTest so it can be
/// tested with synthetic series.
///
/// No scenario uses it today: the effect scenario asserts game state (`/testfor` on the generated
/// creature's own family id) and keeps the burst as review evidence, because two phone runs showed a
/// fixed rectangle here cannot tell a burst from the red already in the scene. It stays for a rig
/// that can measure one.
///
/// One sample is the wrong instrument: the effect lives 1-2 s while a single frame can land in a
/// gap, and an absolute count says nothing about a rectangle that already holds red. So the peak
/// must clear the rectangle's own pre-tap noise by a margin that scales with it, and the last
/// sample must come back down: a rise that never falls is a permanent object (the spawned creature
/// standing in the rectangle), not a burst.
enum MinecraftPixelBurst {
    /// How far a burst must lift the count above the rectangle's own noise.
    static func margin(baselineMax: Int, minimumIncrease: Int) -> Int {
        max(minimumIncrease, baselineMax / 2)
    }

    static func requiredPeak(baselineMax: Int, minimumIncrease: Int) -> Int {
        baselineMax + margin(baselineMax: baselineMax, minimumIncrease: minimumIncrease)
    }

    /// Samples are in capture order, one per interval, covering the whole life of the effect.
    static func evaluate(
        samples: [Int],
        baselineMax: Int,
        minimumIncrease: Int
    ) -> MinecraftPixelBurstOutcome {
        let needed = requiredPeak(baselineMax: baselineMax, minimumIncrease: minimumIncrease)
        let peak = samples.max() ?? 0
        guard peak >= needed else {
            return .neverRose(baselineMax: baselineMax, peak: peak, needed: needed)
        }
        let ceiling = baselineMax + margin(baselineMax: baselineMax, minimumIncrease: minimumIncrease) / 2
        let tail = samples.last ?? peak
        guard tail <= ceiling else {
            return .neverFell(baselineMax: baselineMax, tail: tail, ceiling: ceiling)
        }
        return .passed
    }
}
