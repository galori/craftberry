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
    /// The activation tap that opens the expected world's edit screen. Its coordinates are the first
    /// tile's, so the harness replaces that tap with the tile it measured for the expected title.
    static let editWorldSentinel = "Open the craftberry test world edit screen"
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



/// One line of Minecraft's screen as OCR read it in the screenshot buffer's own frame: Vision's
/// normalized box with a bottom-left origin. The buffer is the portrait frame Minecraft draws a
/// landscape UI into, so a world-list tile's column position is a buffer Y value.
struct MinecraftBufferLine: Equatable {
    let text: String
    let minX: CGFloat
    let maxX: CGFloat
    let minY: CGFloat
    let maxY: CGFloat

    /// The line's centre in the buffer frame, top-down.
    var midX: CGFloat { (minX + maxX) / 2 }
    var midY: CGFloat { (minY + maxY) / 2 }
}

/// One tile of Minecraft's world list: its exact title and the point that opens that tile's edit
/// screen.
struct MinecraftWorldListTile: Equatable {
    let title: String
    let editTapPoint: CGPoint
}

enum MinecraftWorldTileSelection: Equatable {
    case tile(MinecraftWorldListTile)
    /// No tile carries the expected title: every title the list showed, so the refusal can name them.
    case missing(expected: String, found: [String])
}

/// One read of Minecraft's world list, in interface coordinates.
struct MinecraftWorldListReading: Equatable {
    var tiles: [MinecraftWorldListTile] = []
    /// Every title the list showed, in OCR order, with the case and spacing it was read in.
    var titles: [String] = []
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

extension MinecraftWorldTitleMatcher {
    /// Minecraft's world grid: the edit pencil sits this far right of the tile's title (titles are
    /// left-aligned in their tile). Measured on run 46379268015's world-list screenshot, where the
    /// pencils read at x 0.310 / 0.610 / 0.910 for title left edges 0.070 / 0.370 / 0.669, and
    /// confirmed by the calibrated first-column tap at x 0.3125, which opened that tile's edit
    /// screen. The tile row's vertical position comes from the calibrated tap, which is the same for
    /// every tile in the row.
    static let editButtonOffsetX: CGFloat = 0.2405

    /// Labels that are part of the world-list screen rather than a tile title. Only used to list the
    /// titles a list showed; the tile choice itself matches the expected title exactly.
    private static let worldListChrome: Set<String> = [
        "play", "worlds", "realms", "servers", "social", "settings", "marketplace",
        "create new world", "creative", "survival", "adventure", "spectator", "hardcore"
    ]

    static func isWorldListChrome(_ normalizedLine: String) -> Bool {
        if worldListChrome.contains(normalizedLine) { return true }
        // The header and the tile labels carry counters and dates OCR splits unpredictably, e.g.
        // "worlds (107", "11/29/26".
        if normalizedLine.hasPrefix("worlds") || normalizedLine.hasPrefix("play ") { return true }
        return normalizedLine.range(of: #"^[0-9]{1,2}/[0-9]{1,2}/[0-9]{2,4}$"#, options: .regularExpression) != nil
    }

    /// How far a line may sit from the calibrated edit tap's height and still belong to the tile
    /// row. Chrome such as the header, the mode labels and bare words OCR mangles ("nealms" for
    /// Realms) sits well outside this band on the screens seen so far.
    static let tileRowBand: CGFloat = 0.08

    /// One candidate title, before the row band decides whether it is on the tile row.
    private struct WorldListCandidate {
        let title: String
        let left: CGFloat
        let y: CGFloat
    }

    /// What one buffer-frame read of the world list showed, converted to interface coordinates: the
    /// tiles with the point that opens each tile's edit screen, and every title the list carried.
    ///
    /// The buffer can be captured 180° around, which mirrors the tile row, so both mappings to
    /// interface coordinates are computed and the one whose leftmost tile sits nearest the
    /// calibrated first-column edit tap is kept.
    ///
    /// shortcut: assumes one row of tiles, as every device run has shown; a wrapped second row needs
    /// each row's own y measured instead of the calibrated tap's.
    static func worldListReading(
        from lines: [MinecraftBufferLine],
        calibratedEditTap: CGPoint
    ) -> MinecraftWorldListReading {
        let candidates = lines.filter { line in
            let title = normalized(line.text)
            return !title.isEmpty && (!isWorldListChrome(title) || title.contains(craftberryToken))
        }
        guard !candidates.isEmpty else { return MinecraftWorldListReading() }

        func mapped(upright: Bool) -> [WorldListCandidate] {
            candidates.map { line in
                // Buffer → interface, upright: interface x runs along the buffer's y axis, and the
                // buffer's x axis becomes the interface y axis, mirrored. A 180° capture mirrors
                // both back.
                WorldListCandidate(
                    title: line.text.trimmingCharacters(in: .whitespaces),
                    left: upright ? 1 - line.maxY : line.minY,
                    y: upright ? 1 - line.midX : line.midX
                )
            }
            .filter { abs($0.y - calibratedEditTap.y) <= tileRowBand }
        }
        let upright = mapped(upright: true)
        let flipped = mapped(upright: false)
        func anchorDistance(_ rows: [WorldListCandidate]) -> CGFloat {
            abs(((rows.map(\.left).min() ?? 0) + editButtonOffsetX) - calibratedEditTap.x)
        }
        let chosen = anchorDistance(upright) <= anchorDistance(flipped) ? upright : flipped
        return MinecraftWorldListReading(
            tiles: chosen.map { row in
                MinecraftWorldListTile(
                    title: row.title,
                    editTapPoint: CGPoint(x: row.left + editButtonOffsetX, y: calibratedEditTap.y)
                )
            },
            titles: chosen.map(\.title)
        )
    }

    /// Chooses the tile carrying the expected title exactly, or reports every title the list showed.
    static func selectWorldTile(
        expectedTitle: String = MinecraftWorldTitleMatcher.expectedTitle,
        from lines: [MinecraftBufferLine],
        calibratedEditTap: CGPoint
    ) -> MinecraftWorldTileSelection {
        let reading = worldListReading(from: lines, calibratedEditTap: calibratedEditTap)
        if let tile = reading.tiles.first(where: { normalized($0.title) == expectedTitle }) {
            return .tile(tile)
        }
        return .missing(expected: expectedTitle, found: reading.titles)
    }
}

/// What Minecraft's Edit World screen says about the world it is editing.
///
/// The screen names its world in a "World name" field, so that field is the on-screen identity to
/// check before the pack-activation steps run. Run 46379268015 showed the field reading
/// "Crimson Dunes (Creative)" — a leftover prepared world sitting in the list's first row, which is
/// the row the calibrated edit tap opens. The previous check looked only for a title containing
/// "craftberry", so it refused without ever naming that world: true, but undiagnosable.
struct MinecraftEditWorldScreenReading: Equatable {
    /// Every recognized line of the screen, in every orientation. The expected title anywhere in
    /// here still proves the right world: the field is the only world text on this screen.
    var lines: [String] = []
    /// The "World name" field's value from each landscape orientation that shows it, in try order.
    /// Portrait orientations are left out because their rotation scrambles which line sits beside
    /// the label (run 46379268015: `.up` read "Feaceful" as the line after the label).
    var worldNames: [String] = []
}

enum MinecraftOpenedWorldVerdict: Equatable {
    case expected
    /// The world that is open, as its "World name" field read it. Every distinct reading is kept:
    /// one screenshot orientation can mangle what another reads cleanly, and both name the world.
    case other(expected: String, found: [String])
}

extension MinecraftWorldTitleMatcher {
    /// The label of the field that names the world being edited.
    static let worldNameLabel = "world name"

    /// The value of a "World name" field: the line right after its label. Callers pass each
    /// orientation's lines in reading order, so a reversed (180°) screenshot has been flipped
    /// first.
    static func worldNameFieldValue(in lines: [String]) -> String? {
        guard let label = lines.firstIndex(where: { normalized($0) == worldNameLabel }),
              label + 1 < lines.count else { return nil }
        let value = lines[label + 1].trimmingCharacters(in: .whitespaces)
        return normalized(value).isEmpty ? nil : value
    }

    /// Decides from one read of the Edit World screen whether the world being edited is the
    /// expected one, and names the world it saw when it is not.
    static func openedWorldVerdict(
        _ reading: MinecraftEditWorldScreenReading,
        expectedTitle: String = MinecraftWorldTitleMatcher.expectedTitle
    ) -> MinecraftOpenedWorldVerdict {
        if reading.worldNames.contains(where: { normalized($0) == expectedTitle }) { return .expected }
        if reading.lines.contains(where: { normalized($0) == expectedTitle }) { return .expected }
        var found: [String] = []
        for name in reading.worldNames where !found.contains(name) {
            found.append(name)
        }
        return .other(expected: expectedTitle, found: found)
    }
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
