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

    func recognizedText() -> String {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else {
            XCTFail("Could not create a CGImage for Minecraft OCR")
            return ""
        }
        return recognizedText(in: image)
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
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        do {
            try VNImageRequestHandler(cgImage: image, orientation: .up).perform([request])
        } catch {
            XCTFail("Minecraft OCR failed: \(error)")
            return []
        }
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

    /// Locates a text row only when its title and context label appear near each
    /// other. Imported-world rows can render the mode on a separate line, so a
    /// full concatenated-string match would either miss the row or match a
    /// same-named world in another mode.
    func waitForRecognizedTextRowCenter(title: String, context: String, timeout: TimeInterval) -> CGPoint? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            guard let image = XCUIScreen.main.screenshot().image.cgImage else {
                usleep(150_000)
                continue
            }
            for orientation in orientations {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                do {
                    try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])
                } catch {
                    XCTFail("Minecraft OCR failed: \(error)")
                    return nil
                }
                let candidates = (request.results ?? []).compactMap { observation -> (text: String, boundingBox: CGRect)? in
                    guard let text = observation.topCandidates(1).first?.string else { return nil }
                    return (text, observation.boundingBox)
                }
                if let box = Self.matchingRowBoundingBox(title: title, context: context, among: candidates) {
                    return CGPoint(x: box.midX, y: 1 - box.midY)
                }
            }
            usleep(150_000)
        } while Date() < deadline
        return nil
    }

    static func matchingRowBoundingBox(
        title: String,
        context: String,
        among candidates: [(text: String, boundingBox: CGRect)]
    ) -> CGRect? {
        let titleCandidates = candidates.filter { $0.text.localizedCaseInsensitiveContains(title) }
        let contextCandidates = candidates.filter { candidate in
            candidate.text
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .contains { $0.localizedCaseInsensitiveCompare(context) == .orderedSame }
        }

        return titleCandidates
            .flatMap { titleCandidate in
                contextCandidates.compactMap { contextCandidate -> (box: CGRect, distance: CGFloat)? in
                    let verticalDistance = abs(titleCandidate.boundingBox.midY - contextCandidate.boundingBox.midY)
                    let horizontalDistance = abs(titleCandidate.boundingBox.midX - contextCandidate.boundingBox.midX)
                    guard verticalDistance <= 0.12, horizontalDistance <= 0.45 else { return nil }
                    return (titleCandidate.boundingBox, verticalDistance + horizontalDistance * 0.1)
                }
            }
            .min { $0.distance < $1.distance }?
            .box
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
                var lines: [CGImagePropertyOrientation: [MinecraftOCRLine]] = [:]
                for orientation in orientations {
                    lines[orientation] = recognizedOCRLineStates(in: image, orientation: orientation)
                }
                return ChatBaseline(linesByOrientation: lines, capturedAt: Date())
            }
            usleep(100_000)
        }
        return nil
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
    ) -> Bool {
        guard !expected.isEmpty else { return true }
        let deadline = Date().addingTimeInterval(timeout)
        var previousMatch: (orientation: CGImagePropertyOrientation, bottom: CGFloat)?
        var attempts: [String] = []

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
                let lines = recognizedOCRLineStates(in: image, orientation: orientation)
                attemptText.append("\(orientationLabel(orientation)):\n" + lines.map(\.text).joined(separator: "\n"))
                if let found = MinecraftChatMatching.newestMatch(
                    for: expected,
                    in: lines,
                    baseline: baseline.linesByOrientation[orientation] ?? [],
                    baselineExpired: baselineExpired
                ) {
                    match = (orientation, found.bottom)
                    break
                }
            }
            attempts.append(attemptText.joined(separator: "\n"))

            if let match, let previousMatch, previousMatch.orientation == match.orientation {
                return true
            }
            previousMatch = match
            usleep(150_000)
        } while Date() < deadline

        let wanted = expected.joined(separator: " | ")
        for (index, attempt) in attempts.enumerated() {
            print("[MinecraftE2E] chat OCR attempt \(index + 1)/\(attempts.count) for '\(wanted)':\n\(String(attempt.prefix(2_000)))")
        }
        return false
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
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            do {
                try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])
            } catch {
                XCTFail("Minecraft OCR failed: \(error)")
                return nil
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
        recognizedOCRLineStates(in: image, orientation: orientation).map(\.text)
    }

    private func recognizedOCRLineStates(in image: CGImage, orientation: CGImagePropertyOrientation) -> [MinecraftOCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        do {
            try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])
        } catch {
            XCTFail("Minecraft OCR failed: \(error)")
            return []
        }
        return (request.results ?? [])
            .compactMap { observation -> MinecraftOCRLine? in
                guard let text = observation.topCandidates(1).first?.string else { return nil }
                return MinecraftOCRLine(text: text, boundingBox: observation.boundingBox)
            }
            .sorted { $0.top < $1.top }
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
    /// when no screenshot could be captured. Live screenshots honor their
    /// own orientation tag (a single deterministic view); only tagless
    /// synthetic images fall back to trying both landscape orientations.
    /// Max-across-rotations must never feed absence checks: a transposed
    /// view of red-hotbar UI reads hundreds of red pixels for an empty
    /// slot and would false-fail every absence (confirmed live).
    func count(_ expectation: MinecraftPixelExpectation) -> Int? {
        let screenshot = XCUIScreen.main.screenshot().image
        guard let image = screenshot.cgImage else { return nil }
        if let orientation = pixelOrientation(for: screenshot.imageOrientation) {
            guard let oriented = orientedImage(image, orientation: orientation) else { return nil }
            let (xRange, yRange) = region(for: expectation)
            return pixelCount(
                in: oriented,
                xRange: xRange,
                yRange: yRange,
                cyan: isCyan(expectation),
                itemContrast: isItemContrast(expectation),
                brown: isBrown(expectation)
            )
        }
        return count(expectation, in: image)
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
                    brown: brown
                )
            }
        }.max() ?? 0
    }

    private func isCyan(_ expectation: MinecraftPixelExpectation) -> Bool {
        if case .cyanCluster = expectation { return true }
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
        case .redstonePickaxeOutput, .redCluster, .cyanCluster, .itemContrastCluster, .brownCluster:
            return count >= minimumCount(for: expectation)
        case .redAbsent, .itemContrastAbsent, .brownAbsent:
            return count <= maximumCount(for: expectation)
        }
    }

    private func pixelOrientation(for imageOrientation: UIImage.Orientation) -> CGImagePropertyOrientation? {
        switch imageOrientation {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored, .downMirrored, .leftMirrored, .rightMirrored: nil
        @unknown default: nil
        }
    }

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
        case .itemContrastCluster:
            return Int.max
        case .brownCluster:
            return Int.max
        case .redAbsent(_, _, let maximumCount), .itemContrastAbsent(_, _, let maximumCount), .brownAbsent(_, _, let maximumCount):
            return maximumCount
        }
    }

    private func orientedImage(_ image: CGImage, orientation: CGImagePropertyOrientation) -> CGImage? {
        let ciImage = CIImage(cgImage: image).oriented(forExifOrientation: Int32(orientation.rawValue))
        return CIContext().createCGImage(ciImage, from: ciImage.extent)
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
                if itemContrast {
                    let brightest = max(red, green, blue)
                    let darkest = min(red, green, blue)
                    if brightest > 205 || darkest < 72 { matchedPixels += 1 }
                } else if brown {
                    // Hunger drumstick fill has substantial green; pure-red
                    // health hearts must not be counted as hunger pixels.
                    if red > 110, green * 3 > red, green < red, blue * 2 < red { matchedPixels += 1 }
                } else if cyan {
                    if blue > 140, blue > red * 2, green > red * 2 { matchedPixels += 1 }
                } else if red > 140, red > green * 2, red > blue * 2 {
                    matchedPixels += 1
                }
            }
        }
        return matchedPixels
    }
}
