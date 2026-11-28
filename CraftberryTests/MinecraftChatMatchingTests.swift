import XCTest
@testable import MinecraftChatMatching

final class MinecraftChatMatchingTests: XCTestCase {
    /// Run 46124610130: the skill reply wraps at Minecraft's chat width, and the whole-screen,
    /// per-line substring check never saw the phrase that was plainly on screen.
    func testAReplyWrappedOntoTwoLinesStillMatches() {
        let screen = [
            line("Position: 98, 81, 95", top: 0.148),
            line("Days played: 1", top: 0.201),
            line("Noor has 1 items that match the", top: 0.234),
            line("criteria", top: 0.286)
        ]

        let match = MinecraftChatMatching.newestMatch(
            for: ["1 items that match the criteria"],
            in: screen,
            baseline: []
        )

        XCTAssertEqual(match?.text, "Noor has 1 items that match the criteria")
        XCTAssertEqual(match?.lineCount, 2)
        XCTAssertEqual(match?.bottom ?? 0, 0.326, accuracy: 0.0001)
    }

    /// The same line, still on screen from an earlier `/clear`, must not satisfy a later step whose
    /// own command never produced it.
    func testAnOlderIdenticalReplyDoesNotSatisfyALaterStep() {
        let screen = [
            line("Position: 98, 81, 95", top: 0.148),
            line("Noor has 1 items that match the", top: 0.234),
            line("criteria", top: 0.286)
        ]

        XCTAssertNil(
            MinecraftChatMatching.newestMatch(
                for: ["1 items that match the criteria"],
                in: screen,
                baseline: screen
            )
        )
    }

    /// A second identical reply appends below the first, so the newest copy is the one the step is
    /// waiting for.
    func testTheNewestRepeatedReplyWins() {
        let baseline = [
            line("Noor has 1 items that match the", top: 0.20),
            line("criteria", top: 0.25)
        ]
        let screen = baseline + [
            line("Noor has 1 items that match the", top: 0.40),
            line("criteria", top: 0.45)
        ]

        let match = MinecraftChatMatching.newestMatch(
            for: ["1 items that match the criteria"],
            in: screen,
            baseline: baseline
        )

        XCTAssertEqual(match?.bottom ?? 0, 0.49, accuracy: 0.0001)
        XCTAssertEqual(match?.lineCount, 2)
    }

    /// A different reply must still fail the assertion.
    func testAWrongReplyDoesNotMatch() {
        let screen = [
            line("Noor has 0 items that match the", top: 0.80),
            line("criteria", top: 0.85)
        ]
        XCTAssertNil(
            MinecraftChatMatching.newestMatch(
                for: ["has 1 items that match the criteria"],
                in: screen,
                baseline: []
            )
        )
    }

    /// A match above the pre-command text is stale even when more screen text arrived after it.
    func testAMatchAboveTheBaselineIsStaleEvenWhenNewTextArrived() {
        let baseline = [
            line("Noor has 1 items that match the", top: 0.20),
            line("criteria", top: 0.25)
        ]
        let screen = baseline + [
            line("Something else entirely", top: 0.30)
        ]

        XCTAssertNil(
            MinecraftChatMatching.newestMatch(
                for: ["1 items that match the criteria"],
                in: screen,
                baseline: baseline
            )
        )
    }

    /// `|`-separated alternatives match whichever phrase the screen carries.
    func testAlternativesMatchThePhraseThatIsPresent() {
        let screen = [line("Successfully found the block at 98,81,95.", top: 0.30)]

        let match = MinecraftChatMatching.newestMatch(
            for: ["matched", "Successfully"],
            in: screen,
            baseline: []
        )

        XCTAssertEqual(match?.text, "Successfully found the block at 98,81,95.")
    }

    private func line(_ text: String, top: CGFloat) -> MinecraftOCRLine {
        MinecraftOCRLine(text: text, top: top, bottom: top + 0.04)
    }
}
