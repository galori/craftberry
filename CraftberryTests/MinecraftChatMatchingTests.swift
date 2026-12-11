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

    /// Run 46203583071: the same `/testfor` reply text arrived twice, and the first copy had
    /// already faded from the chat HUD, so the second landed in the same slot. The baseline's
    /// copy cannot still be on screen once the HUD's lifetime has passed, so it must not veto
    /// the reply that is plainly there now.
    func testAnIdenticalReplyInTheSameSlotMatchesOnceTheBaselineCopyHasFaded() {
        let screen = [
            line("Position: 100, 80, 95", top: 0.148),
            line("Days played: 1", top: 0.201),
            line("Found Redstone Creature,", top: 0.234),
            line("Redstone Creature", top: 0.286)
        ]

        XCTAssertNil(
            MinecraftChatMatching.newestMatch(for: ["Found"], in: screen, baseline: screen),
            "A copy the baseline read at the same height is the same line while the HUD still shows it."
        )
        XCTAssertEqual(
            MinecraftChatMatching.newestMatch(
                for: ["Found"],
                in: screen,
                baseline: screen,
                baselineExpired: true
            )?.text,
            "Found Redstone Creature,"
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

    /// Run 46434064017: the `/locate biome` reply wrapped, OCR turned the colon into a space and
    /// mixed the id's underscores and hyphens. All three expected spellings must accept it.
    func testALocatedBiomeReplyMatchesAcrossOCRSeparators() {
        let screen = [
            line("Position: 100, 80, 95", top: 0.148),
            line("Days played: 0", top: 0.20),
            line("The nearest craftberry crimson_", top: 0.234),
            line("dunes-fueltest_biome is at block", top: 0.286),
            line("-1596, 63, -1537 (2353 blocks", top: 0.338),
            line("away", top: 0.39)
        ]

        let match = MinecraftChatMatching.newestMatch(
            for: [
                "craftberry:crimson_dunes_fueltest_biome",
                "crimson_dunes_fueltest_biome",
                "crimson dunes fueltest biome"
            ],
            in: screen,
            baseline: []
        )

        XCTAssertEqual(match?.lineCount, 2)
        XCTAssertEqual(match?.text, "The nearest craftberry crimson_ dunes-fueltest_biome is at block")
    }

    /// A reply that names a different biome must still fail.
    func testALocatedReplyForADifferentBiomeDoesNotMatch() {
        let screen = [
            line("The nearest craftberry crimson_", top: 0.234),
            line("dunes-fueltest_biome is at block", top: 0.286),
            line("-1596, 63, -1537 (2353 blocks", top: 0.338)
        ]

        XCTAssertNil(
            MinecraftChatMatching.newestMatch(
                for: [
                    "craftberry:azure_dunes_fueltest_biome",
                    "azure_dunes_fueltest_biome",
                    "azure dunes fueltest biome"
                ],
                in: screen,
                baseline: []
            )
        )
    }

    /// Run 46409653280: the syntax error echoes the rejected id, so the id alone must not match.
    func testASyntaxErrorThatEchoesTheIDDoesNotMatch() {
        let baseline = [
            line("Position: 100, 80, 95", top: 0.148),
            line("Days played: 0", top: 0.20)
        ]
        let screen = baseline + [
            line("Syntax error: Unexpected \"craftb-", top: 0.234),
            line("erry:crimson_dunes_fueltest_biom-", top: 0.286),
            line("e\", at \"ate biome >>craftberry:crim-", top: 0.338),
            line("son_dunes_fueltest_biome<<\"", top: 0.39)
        ]

        XCTAssertNil(
            MinecraftChatMatching.newestMatch(
                for: ["craftberry:crimson_dunes_fueltest_biome", "crimson_dunes_fueltest_biome"],
                in: screen,
                baseline: baseline
            )
        )
    }

    func testACouldNotFindReplyDoesNotMatch() {
        let baseline = [
            line("Position: 100, 80, 95", top: 0.148),
            line("Days played: 0", top: 0.20)
        ]
        let screen = baseline + [line("Could not find a biome of that type.", top: 0.30)]

        XCTAssertNil(
            MinecraftChatMatching.newestMatch(
                for: ["craftberry:crimson_dunes_fueltest_biome", "crimson_dunes_fueltest_biome"],
                in: screen,
                baseline: baseline
            )
        )
    }

    /// An error still on screen from the previous command must not veto a new reply below it.
    func testAStaleSyntaxErrorAboveTheBaselineDoesNotBlockANewReply() {
        let baseline = [
            line("Syntax error: Unexpected \"craftb-", top: 0.20),
            line("erry:crimson_dunes_fueltest_biom-", top: 0.25),
            line("e\", at \"ate biome >>craftberry:crim-", top: 0.30),
            line("son_dunes_fueltest_biome<<\"", top: 0.35)
        ]
        let screen = baseline + [
            line("The nearest craftberry crimson_", top: 0.50),
            line("dunes-fueltest_biome is at block", top: 0.55)
        ]

        XCTAssertEqual(
            MinecraftChatMatching.newestMatch(
                for: ["craftberry:crimson_dunes_fueltest_biome"],
                in: screen,
                baseline: baseline
            )?.lineCount,
            2
        )
    }

    /// Run 47471593593: the game replied "Noor has 2 items that match the" / "criteria" (the step's
    /// own screenshot shows the 2), but OCR read this font's 2 as "&" in the upright view. The
    /// matcher must not turn that into a pass, and must still refuse a wrong count, so the splash
    /// count is proven by taking one, counting "has 1" and giving it back instead of reading a 2.
    func testAMisreadTwoAndAWrongCountDoNotMatchHasTwo() {
        let expected = ["has 2 items that match the criteria"]
        func screen(_ reply: String) -> [MinecraftOCRLine] {
            [
                line("Position: 100, 80, 95", top: 0.148),
                line("Days played: 0", top: 0.201),
                line(reply, top: 0.234),
                line("criteria", top: 0.286)
            ]
        }

        XCTAssertNil(MinecraftChatMatching.newestMatch(for: expected, in: screen("Noor has & items that match the"), baseline: []))
        XCTAssertNil(MinecraftChatMatching.newestMatch(for: expected, in: screen("Noor has 1 items that match the"), baseline: []))
        let match = MinecraftChatMatching.newestMatch(for: expected, in: screen("Noor has 2 items that match the"), baseline: [])
        XCTAssertEqual(match?.text, "Noor has 2 items that match the criteria")
        XCTAssertEqual(match?.lineCount, 2)
    }

    /// Run 47735303265: the game replied "removing 1 items" but OCR read "items" as "itens" or
    /// "iters" every time. The take-one check matches "removing 1 it", which still refuses a wrong
    /// count or an empty clear.
    func testTakeOneCheckToleratesMisreadItemsButNotAWrongCount() {
        let expected = ["removing 1 it"]
        func screen(_ reply: String) -> [MinecraftOCRLine] {
            [line("Cleared the inventory of Noor.", top: 0.234), line(reply, top: 0.286)]
        }
        for misread in ["removing 1 items", "removing 1 itens", "removing 1 iters"] {
            XCTAssertNotNil(MinecraftChatMatching.newestMatch(for: expected, in: screen(misread), baseline: []), misread)
        }
        XCTAssertNil(MinecraftChatMatching.newestMatch(for: expected, in: screen("removing 2 items"), baseline: []))
        XCTAssertNil(MinecraftChatMatching.newestMatch(
            for: expected,
            in: [line("Could not clear the inventory of Noor, no items to remove", top: 0.234)],
            baseline: []
        ))
    }

    /// Run 47754129118: the game replied "has 1 items that match the criteria" but OCR read
    /// "has 1 itens". The brewing count checks match "has 1 it", which still refuses 0, 2 or 10.
    func testCountCheckToleratesMisreadItemsButNotAWrongCount() {
        let expected = ["has 1 it"]
        func screen(_ reply: String) -> [MinecraftOCRLine] {
            [line("Position: 100, 80, 95", top: 0.234), line(reply, top: 0.286)]
        }
        for misread in ["Noor has 1 items that match the criteria", "Noor has 1 itens that match the criteria", "Noor has 1 iters that match the"] {
            XCTAssertNotNil(MinecraftChatMatching.newestMatch(for: expected, in: screen(misread), baseline: []), misread)
        }
        for wrong in ["Noor has 0 items that match the criteria", "Noor has 2 items that match the criteria", "Noor has 10 items that match the criteria"] {
            XCTAssertNil(MinecraftChatMatching.newestMatch(for: expected, in: screen(wrong), baseline: []), wrong)
        }
        XCTAssertNil(MinecraftChatMatching.newestMatch(
            for: expected,
            in: [line("Could not clear the inventory of Noor, no items to remove", top: 0.234)],
            baseline: []
        ))
    }

    /// Run 48467776600 read the crafted egg tooltip as "Redstone Spaun Egg" and mount run
    /// 47946639087 read the material as "Fiedstone". Only those two misreads are accepted:
    /// a wrong item, an empty reply, or a genuine failure reply must still fail.
    func testSpawnEggTooltipAcceptsKnownOCRVariantsButStaysStrict() {
        let spaun = [line("Redstone Spaun Egg", top: 0.30)]
        XCTAssertNotNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: spaun, baseline: []),
            "Spaun must count as Spawn."
        )
        let both = [line("Crafting All items Fiedstone Spaun Egg", top: 0.30)]
        XCTAssertNotNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: both, baseline: []),
            "Both misreads together must still satisfy the Spawn tooltip check."
        )
        XCTAssertNotNil(
            MinecraftChatMatching.newestMatch(for: ["Redstone Spawn Egg"], in: both, baseline: []),
            "Both misreads together must still satisfy the full egg name."
        )
        XCTAssertNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: [line("Redstone Sword", top: 0.30)], baseline: []),
            "A wrong item must still fail."
        )
        XCTAssertNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: [], baseline: []),
            "An empty reply must still fail."
        )
        XCTAssertNil(
            MinecraftChatMatching.newestMatch(
                for: ["Redstone Spawn Egg"],
                in: [line("Redstone Sword", top: 0.30)],
                baseline: []
            ),
            "A wrong full name must still fail."
        )
        let baseline = [line("old chat line", top: 0.10)]
        let failure = baseline + [line("Syntax error: could not find Spawn Egg", top: 0.30)]
        XCTAssertNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: failure, baseline: baseline),
            "A genuine failure reply must still fail even when it echoes the item."
        )
    }

    private func line(_ text: String, top: CGFloat) -> MinecraftOCRLine {
        MinecraftOCRLine(text: text, top: top, bottom: top + 0.04)
    }
}
