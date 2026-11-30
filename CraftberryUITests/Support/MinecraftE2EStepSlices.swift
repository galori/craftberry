import Foundation

/// Partitioning of the flat `MinecraftDeviceE2EConfig.json` step list into
/// reusable-world slices.
///
/// The JSON itself stays a single flat array so calibrated coordinates keep
/// working. Slicing is derived from sentinel step names so a reordering in the
/// JSON fails loudly (the slice init throws) rather than silently skipping
/// wrong steps.
///
/// Layout (as of 2026-08-09, 70 steps):
/// - `prefix` (0..<2): "Open the world list..." + "Wait for the world list to finish rendering"
///   — always runs, needed to reach the world list for OCR detection.
/// - `creation` (2..<35): "Tap Create new world" … "Wait for the world list" (after Save & Quit)
///   — skipped when the `craftberry test` world already exists.
/// - `activation` (35..<63): "Open the craftberry test world edit screen" … "Wait for the craftberry test world to finish loading"
///   — always runs (activates the freshly-imported packs).
/// - `staging` (63..<end): "Teleport ..." … "Confirm the crafting table interface is open"
///   — always runs, idempotent staging for the crafting plan.
///
/// Changing the shape of the JSON without updating sentinels is a hard error.
struct MinecraftE2EStepSlices {
    let prefix: [MinecraftStep]
    let creation: [MinecraftStep]
    let activation: [MinecraftStep]
    let staging: [MinecraftStep]

    static let prefixEndSentinel = "Wait for the world list to finish rendering"
    static let creationEndSentinel = "Wait for the world list"
    static let activationEndSentinel = "Wait for the craftberry test world to finish loading"
    /// The prefix tap that opens the world list, replayed when a first-run dialog swallowed it.
    static let worldListOpenSentinel = "Open the world list from Minecraft's main menu"
    /// The activation wait that proves the edit screen is up, and so can be title-checked.
    static let activationWorldSettingsSentinel = "Wait for craftberry test world settings"

    // `creationEndSentinel` ("Wait for the world list") is distinct from
    // `prefixEndSentinel` ("Wait for the world list to finish rendering").
    // The short name only appears once — after "Save and quit to the world list".
    static func make(from steps: [MinecraftStep]) throws -> MinecraftE2EStepSlices {
        guard let prefixEnd = steps.firstIndex(where: { $0.name == prefixEndSentinel }) else {
            throw MinecraftE2EError.missingResource
        }
        guard let creationEnd = steps.firstIndex(where: { $0.name == creationEndSentinel }) else {
            throw MinecraftE2EError.missingResource
        }
        guard let activationEnd = steps.firstIndex(where: { $0.name == activationEndSentinel }) else {
            throw MinecraftE2EError.missingResource
        }
        // prefixEnd < creationEnd < activationEnd must hold; otherwise the JSON was reordered.
        guard prefixEnd < creationEnd, creationEnd < activationEnd else {
            throw MinecraftE2EError.missingResource
        }

        let prefix = Array(steps[0...prefixEnd])
        let creation = Array(steps[(prefixEnd + 1)...creationEnd])
        let activation = Array(steps[(creationEnd + 1)...activationEnd])
        let staging = Array(steps[(activationEnd + 1)..<steps.count])

        // Structural sanity: staging must end at the crafting-table boundary.
        guard let last = staging.last, last.name == "Confirm the crafting table interface is open" else {
            throw MinecraftE2EError.missingResource
        }

        return MinecraftE2EStepSlices(prefix: prefix, creation: creation, activation: activation, staging: staging)
    }

    /// The prefix tap that opens the world list, replayed only when a first-run dialog swallowed it.
    var worldListOpenStep: MinecraftStep? {
        prefix.first { $0.name == Self.worldListOpenSentinel }
    }

    /// Ordered config steps for a run, given whether the world already exists.
    func configSteps(reusingWorld: Bool) -> [MinecraftStep] {
        if reusingWorld {
            return prefix + activation + staging
        } else {
            return prefix + creation + activation + staging
        }
    }

    /// Chat-command steps that leave the world clean for the next run.
    /// Run after crafting verification, before Minecraft is terminated so the
    /// next scenario starts with an empty inventory. The `crafting_table` left
    /// at 98 80 95 is intentionally preserved — `/setblock crafting_table` is
    /// idempotent and the next run re-places it anyway.
    static var postScenarioCleanup: [MinecraftStep] {
        [
            MinecraftStep(name: "Clear player inventory for next scenario", action: .chatCommand("/clear @s")),
            MinecraftStep(name: "Wait after clearing inventory", action: .wait(seconds: 2)),
            MinecraftStep(name: "Clear crafting table for next scenario", action: .chatCommand("/setblock 98 80 95 air")),
            MinecraftStep(name: "Wait after clearing crafting table", action: .wait(seconds: 1)),
            MinecraftStep(name: "Replace crafting table for next scenario", action: .chatCommand("/setblock 98 80 95 crafting_table")),
            MinecraftStep(name: "Wait after replacing crafting table", action: .wait(seconds: 1))
        ]
    }
}



/// What the world list says about the one world this harness owns.
///
/// Run 46339932577 matched any title containing "craftberry": a leftover "Craftberry Brewing E2E"
/// world was listed first, the run opened it, and that world's two packs with the same shapeless
/// recipe produced the other pack's ingot, so the redstone assertion failed for an unrelated
/// reason. Only the exact title may be reused, and a leftover is reported instead of opened.
struct MinecraftWorldTitleMatcher {
    /// The title the creation steps give the reusable world: " craftberry test" is appended to the
    /// new-world name field in MinecraftDeviceE2EConfig.json, and this is how OCR reads the title
    /// on the world list (run 46339932577).
    static let expectedTitle = "craftberry test"
    /// What a leftover world from another Craftberry run shares with the expected title.
    static let craftberryToken = "craftberry"

    /// Trims, collapses runs of whitespace and lowercases, so OCR spacing and capitalization do
    /// not decide a match.
    static func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    /// Each non-empty OCR line as a normalized candidate title.
    static func titles(in recognizedText: String) -> [String] {
        recognizedText
            .split(whereSeparator: \.isNewline)
            .map { normalized(String($0)) }
            .filter { !$0.isEmpty }
    }

    /// True only for a line that IS the expected title: `craftberry test two` and the leftover
    /// `Craftberry Brewing E2E` both contain the token but are not this world.
    static func hasExactMatch(in recognizedText: String) -> Bool {
        titles(in: recognizedText).contains(expectedTitle)
    }

    /// Titles that look like a Craftberry world without being this one.
    static func nearMisses(in recognizedText: String) -> [String] {
        titles(in: recognizedText).filter { $0.contains(craftberryToken) && $0 != expectedTitle }
    }

    /// Decides from every page of the world list read so far.
    static func decide(pages: [String]) -> MinecraftWorldReuseDecision {
        if pages.contains(where: { hasExactMatch(in: $0) }) { return .reuse }
        var found: [String] = []
        for title in pages.flatMap({ nearMisses(in: $0) }) where !found.contains(title) {
            found.append(title)
        }
        return found.isEmpty ? .create : .unexpectedTitles(expected: expectedTitle, found: found)
    }
}

enum MinecraftWorldReuseDecision: Equatable {
    /// The exact world is on the list: reuse it.
    case reuse
    /// No Craftberry world at all: create one.
    case create
    /// Only look-alike worlds are listed: refuse to open one of them.
    case unexpectedTitles(expected: String, found: [String])
}

/// Host-side hint that the `craftberry test` world already exists, set by
/// `scripts/ios-device.sh` / `scripts/minecraft-calibrate.sh` via the
/// environment after an AFC `status` probe. Also readable inside XCTest via
/// `ProcessInfo.processInfo.environment`.
enum MinecraftWorldReuseFlag {
    static let environmentKey = "CRAFTBERRY_E2E_REUSE_WORLD"
    static let calibrationEnvironmentKey = "MINECRAFT_CALIBRATION_REUSE_WORLD"

    static func shouldReuseWorld() -> Bool {
        let env = ProcessInfo.processInfo.environment
        let raw = env[environmentKey] ?? env[calibrationEnvironmentKey]
        return raw == "1" || raw?.lowercased() == "true" || raw == "YES"
    }
}

extension MinecraftE2EConfiguration {
    func slices() throws -> MinecraftE2EStepSlices {
        try MinecraftE2EStepSlices.make(from: steps)
    }
}
