import CoreGraphics
import ImageIO
import XCTest

final class MinecraftE2ESupportTests: XCTestCase {
    func testWorldTitleIncludesTheScenarioGameMode() {
        XCTAssertEqual(MinecraftWorldGameMode.survival.worldTitle(projectName: "Redstone"), "Redstone (Survival)")
        XCTAssertEqual(MinecraftWorldGameMode.creative.worldTitle(projectName: "Azure"), "Azure (Creative)")
    }

    func testMusicRecordAcceptanceCraftsPlaysAndEjectsTheDisc() throws {
        let scenario = MinecraftE2EScenario.musicRecord

        XCTAssertEqual(scenario.launchArgument, "--ui-testing-music-record-set")
        XCTAssertEqual(scenario.expectedCraftedItemName, "First Light")
        XCTAssertEqual(scenario.craftingPlan.recipes.count, 1)
        XCTAssertEqual(scenario.craftingPlan.recipes[0].ingredients.map(\.searchText), ["diamond", "redstone"])
        XCTAssertEqual(scenario.craftingPlan.recipes[0].ingredients[0].destinations.count, 8)
        XCTAssertEqual(scenario.craftingPlan.recipes[0].ingredients[1].destinations, [.middleCenter])
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Now Playing") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .chatCommand("/testfor @e[type=item]") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Found") })
        XCTAssertEqual(scenario.postCraftingSteps.filter { $0.name.contains("jukebox") && $0.action == .tap(x: 0.5075, y: 0.265) }.count, 2)
    }

    func testHostileAcceptanceScenarioUsesAHostileFixtureAndSurvivalDamageAssertion() throws {
        let scenario = MinecraftE2EScenario.redstoneHostileEntitySet

        XCTAssertEqual(scenario.launchArgument, "--ui-testing-redstone-hostile-entity-set")
        XCTAssertEqual(scenario.expectedCraftedItemName, "Redstone Spawn Egg")
        XCTAssertEqual(scenario.craftingPlan.recipes[0].ingredients[0].destinations, [.topCenter, .middleLeft, .middleRight, .bottomCenter])
        XCTAssertEqual(scenario.craftingPlan.recipes[0].ingredients[1].searchText, "egg")
        XCTAssertEqual(scenario.craftingPlan.recipes[0].ingredients[1].destinations, [.middleCenter])
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .chatCommand("/gamemode survival @s") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("You died") })
        XCTAssertFalse(scenario.postCraftingSteps.contains { $0.action == .chatCommand("/damage @s 3") })
        let commands = scenario.postCraftingSteps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }
        XCTAssertTrue(commands.contains("/time set day"))
        XCTAssertTrue(commands.contains("/gamerule domobspawning false"))
        XCTAssertTrue(commands.contains("/kill @e[family=monster]"))
        XCTAssertTrue(commands.contains("/testfor @e[family=monster]"))
        XCTAssertTrue(commands.allSatisfy { $0 == $0.lowercased() }, "Chat commands must stay on the calibrated lowercase keyboard plane.")
        // The spawn check runs in Creative, where the new mob stays peaceful: checking
        // beside an actively mauling creature breaks chat input (confirmed live: the
        // testfor chat never got its keyboard while knockback threw the player
        // around). Survival starts only after the spawn is confirmed.
        let names = scenario.postCraftingSteps.map(\.name)
        let useEgg = try XCTUnwrap(names.firstIndex { $0.contains("Use the spawn egg") })
        let confirmSpawn = try XCTUnwrap(names.firstIndex { $0.contains("Confirm a hostile creature spawned") })
        let enterSurvival = try XCTUnwrap(names.firstIndex { $0.contains("Enter Survival for the damage check") })
        let verifyDamage = try XCTUnwrap(names.firstIndex { $0.contains("zero health") })
        XCTAssertLessThan(useEgg, confirmSpawn)
        XCTAssertLessThan(confirmSpawn, enterSurvival)
        XCTAssertLessThan(enterSurvival, verifyDamage)
    }

    func testPassiveAcceptanceScenarioExercisesEggSpawnPeacefulBehaviorAndLoot() throws {
        let scenario = MinecraftE2EScenario.redstonePassiveEntitySet

        XCTAssertEqual(scenario.launchArgument, "--ui-testing-redstone-passive-entity-set")
        XCTAssertEqual(scenario.expectedCraftedItemName, "Redstone Spawn Egg")
        XCTAssertEqual(scenario.craftingPlan.recipes.map(\.outputName), ["Redstone Spawn Egg"])
        let commands = scenario.postCraftingSteps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }
        let scopedCreatureQuery = "/testfor @e[family=redstone_fueltest_creature, r=12]"
        XCTAssertTrue(commands.contains(scopedCreatureQuery))
        XCTAssertTrue(commands.contains("/testfor @e[family=animal]"))
        XCTAssertTrue(commands.contains("/testfor @e[family=monster]"))
        XCTAssertTrue(commands.contains("/gamemode survival @s"))
        XCTAssertTrue(commands.contains("/testfor @a[m=survival]"))
        XCTAssertTrue(commands.contains("/damage @e[family=redstone_fueltest_creature, r=12, c=1] 100 entity_attack entity @s"))
        XCTAssertEqual(commands.filter { $0 == scopedCreatureQuery }.count, 4, "The clean-arena check, the spawn check and the two existence checks around the loot kill each query the scoped family.")
        XCTAssertFalse(commands.contains("/testfor @e[family=redstone_fueltest_creature]"), "An unscoped creature query counts a straggler in an unloaded chunk, and the loot check must not see it.")
        XCTAssertFalse(commands.contains("/damage @e[family=redstone_fueltest_creature, c=1] 100 entity_attack entity @s"), "The damage must be scoped too, or it can kill a straggler outside the arena.")
        XCTAssertTrue(commands.contains("/clear @s minecraft:feather 0 0"))
        XCTAssertFalse(commands.contains("/testfor @e[type=item]"), "The loot check must verify the item ID and count.")
        XCTAssertTrue(commands.allSatisfy { $0 == $0.lowercased() }, "Passive scenario chat commands must stay on the calibrated lowercase keyboard plane.")
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("No targets") })
        // Bedrock's clear-count reply has no "has" prefix (observed on device); the shorter
        // string also still matches if a prefix ever appears, since OCR matching is substring.
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("1 items that match the criteria") })

        let names = scenario.postCraftingSteps.map(\.name)
        let useEgg = try XCTUnwrap(names.firstIndex { $0.contains("Use the spawn egg") })
        let confirmSpawn = try XCTUnwrap(names.firstIndex { $0.contains("Confirm the egg spawned one creature") })
        let cleanArena = try XCTUnwrap(names.firstIndex { $0.contains("arena holds no creature before the egg") })
        let confirmAliveBeforeKill = try XCTUnwrap(names.firstIndex { $0.contains("at least one creature is alive") })
        let enterSurvival = try XCTUnwrap(names.firstIndex { $0.contains("Enter Survival") })
        let confirmAlive = try XCTUnwrap(names.firstIndex { $0.contains("not attacked to death") })
        let defeat = try XCTUnwrap(names.firstIndex { $0.contains("Defeat the creature") })
        let querySecond = try XCTUnwrap(names.firstIndex { $0.contains("Query for a second surviving creature") })
        let confirmNoSecond = try XCTUnwrap(names.firstIndex { $0.contains("Confirm no second creature survived") })
        let confirmLoot = try XCTUnwrap(names.firstIndex { $0.contains("exactly one feather") })
        XCTAssertLessThan(useEgg, confirmSpawn)
        XCTAssertLessThan(cleanArena, useEgg)
        XCTAssertLessThan(confirmSpawn, enterSurvival)
        XCTAssertLessThan(enterSurvival, confirmAlive)
        XCTAssertLessThan(confirmAlive, confirmAliveBeforeKill)
        XCTAssertLessThan(confirmAliveBeforeKill, defeat)
        XCTAssertLessThan(defeat, querySecond)
        XCTAssertLessThan(querySecond, confirmNoSecond)
        XCTAssertLessThan(confirmNoSecond, confirmLoot)
    }

    /// The loot check proves "exactly one creature" without a count command: `Found` before the
    /// kill, then the no-target reply after it. These are the only three verdicts the game can
    /// print, and the second and third must fail the scenario's own assertion. Run 46490839110
    /// failed the feather count with two creatures alive, which this check now reports directly.
    func testPassiveLootCheckAcceptsOneCreatureAndRejectsTwoOrNone() throws {
        let steps = MinecraftE2EScenario.redstonePassiveEntitySet.postCraftingSteps
        let atLeastOne = try XCTUnwrap(steps.first { $0.name == "Confirm the passive creature is still alive" })
        let noSecond = try XCTUnwrap(steps.first { $0.name == "Confirm no second creature survived the kill" })
        XCTAssertEqual(atLeastOne.action, .assertText("Found"))
        XCTAssertEqual(noSecond.action, .assertText("No targets"))

        // Real edit line from a device run; the wrapped name line follows it.
        let found = chatLine("Found Redstone Creature,", top: 0.234)
        let foundName = chatLine("Redstone Creature", top: 0.286)
        // Only the `No targets` prefix is pinned from device runs, so the rest of this line is
        // illustrative and never asserted on.
        let noTargets = chatLine("No targets matched the selector.", top: 0.34)
        let baseline = [found, foundName]

        // Exactly one creature: Found before the kill, no targets after it. Both checks pass.
        XCTAssertNotNil(verdict(atLeastOne, screen: baseline, baseline: []), "One creature must satisfy the at-least-one check.")
        XCTAssertNotNil(verdict(noSecond, screen: baseline + [noTargets], baseline: baseline), "A kill that empties the family must satisfy the no-second check.")

        // Two creatures: the second query answers Found again, so the check must fail.
        let secondCreature = chatLine("Found Redstone Creature,", top: 0.34)
        XCTAssertNil(verdict(noSecond, screen: baseline + [secondCreature], baseline: baseline), "A surviving second creature must fail the no-second check.")

        // None spawned: the first query answers no targets, so the at-least-one check must fail.
        XCTAssertNil(verdict(atLeastOne, screen: [noTargets], baseline: []), "No creature at all must fail the at-least-one check.")
    }

    /// The loot counts are scoped to the arena the egg can reach. Run 46514015555 found a second
    /// creature with an unscoped query: it was a straggler outside the loaded set that the family
    /// kill could not reach, not a second egg spawn. A creature inside the radius still fails.
    func testScopedCreatureChecksIgnoreAStragglerButNotASecondCreatureInRange() throws {
        let steps = MinecraftE2EScenario.redstonePassiveEntitySet.postCraftingSteps
        let cleanArena = try XCTUnwrap(steps.first { $0.name == "Confirm no creature is left in the egg's arena" })
        let noSecond = try XCTUnwrap(steps.first { $0.name == "Confirm no second creature survived the kill" })
        XCTAssertEqual(cleanArena.action, .assertText("No targets"))
        XCTAssertEqual(noSecond.action, .assertText("No targets"))

        let twoInRange = chatLine("Found Redstone Creature, Redstone Creature", top: 0.234)
        let noTargets = chatLine("No targets matched selector.", top: 0.34)

        // A scoped reply that still finds creatures inside the radius fails both checks, even when
        // it names two of them: one egg may leave one creature, never two.
        XCTAssertNil(verdict(cleanArena, screen: [twoInRange], baseline: []), "A creature left in the arena must fail the pre-egg check.")
        XCTAssertNil(verdict(noSecond, screen: [twoInRange], baseline: []), "A creature left in the arena must fail the post-kill check.")

        // A scoped no-target reply passes on its own: a straggler outside the radius cannot appear
        // in it, so the check reads a clean arena.
        XCTAssertNotNil(verdict(cleanArena, screen: [noTargets], baseline: []), "A clean arena must pass the pre-egg check.")
        XCTAssertNotNil(verdict(noSecond, screen: [noTargets], baseline: []), "A clean arena must pass the post-kill check.")

        // And an older unscoped Found line still on screen does not veto the new scoped reply.
        let earlierFound = chatLine("Found Redstone Creature, Redstone Creature", top: 0.10)
        XCTAssertNotNil(
            verdict(noSecond, screen: [earlierFound, noTargets], baseline: [earlierFound]),
            "The scoped reply is the answer that counts, not a leftover line from an earlier query."
        )
    }

    private func verdict(_ step: MinecraftStep, screen: [MinecraftOCRLine], baseline: [MinecraftOCRLine]) -> MinecraftChatMatch? {
        guard case .assertText(let text) = step.action else { return nil }
        return MinecraftChatMatching.newestMatch(for: [text], in: screen, baseline: baseline)
    }

    private func chatLine(_ text: String, top: CGFloat) -> MinecraftOCRLine {
        MinecraftOCRLine(text: text, top: top, bottom: top + 0.05)
    }

    func testBossAcceptanceScenarioExercisesPhaseTransitionAndReward() throws {
        let scenario = MinecraftE2EScenario.redstoneBossEntitySet

        XCTAssertEqual(scenario.launchArgument, "--ui-testing-redstone-boss-set")
        XCTAssertEqual(scenario.expectedCraftedItemName, "Redstone Spawn Egg")
        XCTAssertEqual(scenario.craftingPlan.recipes.map(\.outputName), ["Redstone Spawn Egg"])
        let commands = scenario.postCraftingSteps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }
        XCTAssertTrue(commands.contains("/testfor @e[family=monster]"))
        XCTAssertTrue(commands.contains("/damage @e[family=monster] 21 magic"))
        XCTAssertTrue(commands.contains("/gamemode survival @s"))
        XCTAssertTrue(commands.contains("/damage @e[family=monster] 100 entity_attack entity @s"))
        XCTAssertTrue(commands.contains("/kill @e[type=item]"))
        XCTAssertTrue(commands.contains("/clear @s craftberry:redstone_fueltest_ingot"))
        XCTAssertTrue(commands.contains("/tp @s @e[type=item]"))
        XCTAssertTrue(commands.contains("/clear @s craftberry:redstone_fueltest_ingot 0 0"))
        XCTAssertFalse(commands.contains("/testfor @e[type=item]"), "The reward check must verify the generated ingot ID and item count.")
        XCTAssertTrue(commands.allSatisfy { $0 == $0.lowercased() }, "Boss scenario chat commands must stay on the calibrated lowercase keyboard plane.")
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Redstone Boss") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("You died") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("has 1 items that match the criteria") })

        let names = scenario.postCraftingSteps.map(\.name)
        let confirmSpawn = try XCTUnwrap(names.firstIndex { $0.contains("Confirm exactly one hostile boss spawned") })
        let triggerPhase = try XCTUnwrap(names.firstIndex { $0.contains("below half health") })
        let enterSurvival = try XCTUnwrap(names.firstIndex { $0.contains("Enter Survival") })
        let confirmDeath = try XCTUnwrap(names.firstIndex { $0.contains("Verify the phase-two attack") })
        let clearRewardInventory = try XCTUnwrap(names.firstIndex { $0.contains("Remove any earlier generated ingot") })
        let clearRewardBaseline = try XCTUnwrap(names.firstIndex { $0.contains("Clear item drops before defeating the boss") })
        let spawnReward = try XCTUnwrap(names.firstIndex { $0.contains("Defeat the boss with player-attributed damage") })
        let collectReward = try XCTUnwrap(names.firstIndex { $0.contains("Collect the isolated boss reward") })
        let countReward = try XCTUnwrap(names.firstIndex { $0.contains("Count the generated redstone ingot") })
        let confirmReward = try XCTUnwrap(names.firstIndex { $0.contains("Confirm exactly one generated redstone ingot") })
        XCTAssertLessThan(confirmSpawn, triggerPhase)
        XCTAssertLessThan(triggerPhase, enterSurvival)
        XCTAssertLessThan(enterSurvival, confirmDeath)
        XCTAssertLessThan(confirmDeath, spawnReward)
        XCTAssertLessThan(clearRewardInventory, spawnReward)
        XCTAssertLessThan(clearRewardBaseline, spawnReward)
        XCTAssertLessThan(spawnReward, confirmReward)
        XCTAssertLessThan(spawnReward, collectReward)
        XCTAssertLessThan(collectReward, countReward)
        XCTAssertLessThan(countReward, confirmReward)
    }

    func testEffectScenarioProvesTheCreatureExistsAndKeepsTheBurstAsEvidence() throws {
        let scenario = MinecraftE2EScenario.redstoneEffectEntitySet
        XCTAssertEqual(scenario.launchArgument, "--ui-testing-redstone-effect-set")
        let steps = scenario.postCraftingSteps
        let names = steps.map(\.name)
        let spawn = try XCTUnwrap(names.firstIndex { $0.contains("Use the spawn egg") })
        let query = try XCTUnwrap(names.firstIndex { $0.contains("Query for the spawned effect creature") })
        let confirm = try XCTUnwrap(names.firstIndex { $0.contains("Confirm the effect creature spawned") })
        XCTAssertLessThan(spawn, query)
        XCTAssertEqual(confirm, query + 1, "The count assertion must read the testfor reply, not older chat.")

        // The pass condition is game state: an entity whose own generated family id is the selector.
        XCTAssertEqual(steps[query].action, .chatCommand("/testfor @e[family=redstone_fueltest_creature]"))
        XCTAssertEqual(steps[confirm].action, .assertText("Found"))

        // The burst and the chime are evidence for a human: a screenshot of the spawn moment and the
        // sound event, and no assertion on either. Runs 46425512285 and 46440863443 could not pass a
        // pixel burst assert on the phone, so it is not the pass condition here.
        XCTAssertTrue(steps.contains { $0.name.contains("burst is evidence, not asserted") })
        XCTAssertTrue(steps.contains { $0.name.contains("sound for a listener (evidence, not asserted)") })
        XCTAssertFalse(steps.contains {
            if case .assertPixelBurst = $0.action { return true }
            if case .recordPixelBaseline = $0.action { return true }
            return false
        }, "The effect scenario must not gate on pixels: a phone run cannot pass that assert.")

        let commands = steps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }
        XCTAssertTrue(commands.allSatisfy { $0 == $0.lowercased() }, "Effect scenario chat commands must stay on the calibrated lowercase keyboard plane.")
        XCTAssertTrue(commands.contains("/playsound craftberry.redstone_fueltest_creature.effect @s"))
    }

    func testBiomeAcceptanceScenarioLocatesThenVisitsThenChecksDistance() throws {
        let scenario = MinecraftE2EScenario.customBiome
        let names = scenario.postCraftingSteps.map(\.name)
        let locate = try XCTUnwrap(names.firstIndex { $0.contains("Locate the generated biome") })
        let identity = try XCTUnwrap(names.firstIndex { $0.contains("located biome identity") })
        let teleport = try XCTUnwrap(names.firstIndex { $0.contains("Teleport above the located biome") })
        let locateAgain = try XCTUnwrap(names.firstIndex { $0.contains("Locate the biome from the landing position") })
        let distance = try XCTUnwrap(names.firstIndex { $0.contains("Hop to the biome until within 50 blocks") })
        XCTAssertLessThan(locate, identity)
        XCTAssertLessThan(identity, teleport)
        XCTAssertLessThan(teleport, locateAgain)
        // The landing step must not re-assert the id: OCR cannot read it at this font size.
        XCTAssertEqual(locateAgain + 1, distance)
        XCTAssertEqual(scenario.craftingPlan.recipes.count, 0)
        guard case .chatCommand(let command) = scenario.postCraftingSteps[locate].action else { return XCTFail("Expected a locate command") }
        XCTAssertEqual(command, "/locate biome craftberry:crimson_dunes_fueltest_biome")
        XCTAssertEqual(command, command.lowercased())
        guard case .chatCommand(let secondCommand) = scenario.postCraftingSteps[locateAgain].action else { return XCTFail("Expected a second locate command") }
        XCTAssertEqual(secondCommand, command)
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .teleportToLocatedBiome })
        XCTAssertTrue(
            scenario.postCraftingSteps.contains {
                $0.action == .visitLocatedBiome(locateCommand: command, maximumBlocks: 50, maximumHops: 3)
            }
        )
        XCTAssertFalse(
            scenario.postCraftingSteps.contains { if case .assertPixels = $0.action { return true } else { return false } },
            "The landing proof is the game's locate distance, not the shade of the ground."
        )
    }

    func testLocateOutputParsesTheReplyDistance() {
        XCTAssertEqual(MinecraftLocateOutput.distance(in: "The nearest craftberry:x is at block -1596, 63, -1537 (2353 blocks away)"), 2353)
        XCTAssertEqual(MinecraftLocateOutput.distance(in: "The nearest x is at block 1, 63, 2 (1 block away)"), 1)
        XCTAssertEqual(MinecraftLocateOutput.distance(in: "The nearest x is at block 1, 63, 2 (12 blocks\naway"), 12)
        XCTAssertNil(MinecraftLocateOutput.distance(in: "Could not find a biome of type x within reasonable distance"))
    }

    /// Run 46476046414: OCR put angle quotes around the distance instead of parentheses. The words
    /// and integers are the same, so the delimiter must not matter.
    func testCoordinatesIgnoreTheDelimitersOCRChooses() {
        let angle = "The nearest craftberryorinson_- dunes_fueltest_bione is at block -1692, 68, -1697 ‹186 blocks away»"
        XCTAssertEqual(MinecraftLocateOutput.coordinates(in: angle)?.x, -1692)
        XCTAssertEqual(MinecraftLocateOutput.coordinates(in: angle)?.z, -1697)
        XCTAssertEqual(MinecraftLocateOutput.distance(in: angle), 186)

        // Run 46409653280: the earlier reply's "(" before the distance, with no closing bracket.
        let earlier = "The nearest craftberry:x is at block -1596, 63, -1537 (2353 blocks away"
        XCTAssertEqual(MinecraftLocateOutput.coordinates(in: earlier)?.x, -1596)
        XCTAssertEqual(MinecraftLocateOutput.coordinates(in: earlier)?.z, -1537)
        XCTAssertEqual(MinecraftLocateOutput.distance(in: earlier), 2353)

        // OCR wrapped "away" onto its own line.
        let wrapped = "The nearest craftberry:x is at block -1596, 63, -1537 (2353 blocks\naway"
        XCTAssertEqual(MinecraftLocateOutput.coordinates(in: wrapped)?.z, -1537)
        XCTAssertEqual(MinecraftLocateOutput.distance(in: wrapped), 2353)
    }

    /// Run 46467891422: at the landing font size OCR read the id as
    /// "craftberryorinson_- dunes_fueltest_bione". The landing proof is the position and distance.
    func testLandingReplyWithAGarbledIDStillYieldsPositionAndDistance() {
        let reply = "The nearest craftberryorinson_- dunes_fueltest_bione is at block -1692, 68, -1697 (186 blocks away)"
        XCTAssertEqual(MinecraftLocateOutput.distance(in: reply), 186)
        let position = MinecraftLocateOutput.coordinates(in: reply)
        XCTAssertEqual(position?.x, -1692)
        XCTAssertEqual(position?.z, -1697)
    }

    /// Repeated device runs stalled at the first screen read of a chat command, with xcodebuild
    /// idle waiting on the phone. A Vision call must not be able to hang the test runner, and a
    /// timed-out baseline must not become "no old chat".
    func testStuckOCRCallTimesOutWithoutBecomingAnEmptyBaseline() throws {
        var ocr = MinecraftOCRInspector()
        ocr.resetRecognitionState()
        defer { ocr.resetRecognitionState() }
        ocr.recognitionTimeout = 0.05
        ocr.recognize = { _, _, _ in usleep(500_000) }
        let context = CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        let image = try XCTUnwrap(context?.makeImage())
        let start = Date()
        XCTAssertEqual(ocr.recognizedText(in: image), "")
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.9, "Four 0.05 s timeouts must stay bounded.")
        XCTAssertNil(ocr.chatTextBaseline(in: image), "A timed-out baseline is unreadable, not empty.")
    }

    /// An error reply has neither a position nor a distance, so it can never pass the landing step.
    func testAnErrorReplyHasNoPositionOrDistance() {
        let reply = "Could not find a biome of type craftberry:crimson_dunes_fueltest_biome within reasonable distance"
        XCTAssertNil(MinecraftLocateOutput.distance(in: reply))
        XCTAssertNil(MinecraftLocateOutput.coordinates(in: reply))
    }

    func testBiomeVisitConvergesInOneHop() {
        XCTAssertEqual(visitDecision(distance: 186, previous: nil, hops: 0), .hop(nextHop: 1))
        XCTAssertEqual(visitDecision(distance: 12, previous: 186, hops: 1), .arrived(distance: 12))
    }

    func testBiomeVisitFailsAfterThreeHopsWhenStillFar() {
        XCTAssertEqual(visitDecision(distance: 2353, previous: nil, hops: 0), .hop(nextHop: 1))
        XCTAssertEqual(visitDecision(distance: 2100, previous: 2353, hops: 1), .hop(nextHop: 2))
        XCTAssertEqual(visitDecision(distance: 1900, previous: 2100, hops: 2), .hop(nextHop: 3))
        XCTAssertEqual(visitDecision(distance: 1800, previous: 1900, hops: 3), .exhausted(hops: 3, distance: 1800))
    }

    func testABiomeVisitHopThatDoesNotReduceTheDistanceFails() {
        XCTAssertEqual(visitDecision(distance: 2353, previous: nil, hops: 0), .hop(nextHop: 1))
        XCTAssertEqual(
            visitDecision(distance: 2353, previous: 2353, hops: 1),
            .noProgress(hop: 1, previousDistance: 2353, distance: 2353)
        )
        XCTAssertEqual(
            visitDecision(distance: 2400, previous: 2353, hops: 1),
            .noProgress(hop: 1, previousDistance: 2353, distance: 2400)
        )
    }

    private func visitDecision(distance: Int, previous: Int?, hops: Int) -> MinecraftBiomeVisitDecision {
        MinecraftBiomeVisit.decide(
            distance: distance,
            previousDistance: previous,
            hopsTaken: hops,
            maximumBlocks: 50,
            maximumHops: 3
        )
    }

    func testLocateOutputParsesBedrockCoordinates() {
        // Live reply from run 46434064017: the position is not parenthesised and follows "block".
        let live = MinecraftLocateOutput.coordinates(in: "The nearest craftberry:x is at block -1596, 63, -1537 (2353 blocks away")
        XCTAssertEqual(live?.x, -1596)
        XCTAssertEqual(live?.z, -1537)
        // Mixed signs must keep each sign on its own axis.
        let mixed = MinecraftLocateOutput.coordinates(in: "The nearest x is at block -1596, -63, 1537 (2353 blocks away)")
        XCTAssertEqual(mixed?.x, -1596)
        XCTAssertEqual(mixed?.z, 1537)
        // The older parenthesised shape still parses.
        let old = MinecraftLocateOutput.coordinates(in: "The nearest craftberry:x is at (-1234, ~, 567) (1300 blocks away)")
        XCTAssertEqual(old?.x, -1234)
        XCTAssertEqual(old?.z, 567)
        let withY = MinecraftLocateOutput.coordinates(in: "The nearest x is at (10, 64, -20) (30 blocks away)")
        XCTAssertEqual(withY?.x, 10)
        XCTAssertEqual(withY?.z, -20)
        XCTAssertNil(MinecraftLocateOutput.coordinates(in: "Could not find a biome of type x within reasonable distance"))
        // The coordinate group's closing paren is missing. Punctuation is ignored, and z is the
        // third field's integer (567), never the distance (1300).
        let missingParen = MinecraftLocateOutput.coordinates(in: "The nearest craftberry:x is at (-1234, ~, 567 (1300 blocks away)")
        XCTAssertEqual(missingParen?.x, -1234)
        XCTAssertEqual(missingParen?.z, 567)
        // A reply with no position must fail loudly instead of inventing one.
        XCTAssertNil(MinecraftLocateOutput.coordinates(in: "The nearest craftberry:x is at block soon"))
        XCTAssertNil(MinecraftLocateOutput.coordinates(in: "The nearest craftberry:x is at block 12, 63 (2 blocks away)"))
    }

    func testRedSandPixelRuleMatchesRedSandButNotDirtOrGrass() {
        XCTAssertTrue(MinecraftPixelInspector.isRedSand(red: 190, green: 102, blue: 32))
        XCTAssertTrue(MinecraftPixelInspector.isRedSand(red: 133, green: 71, blue: 22))
        XCTAssertFalse(MinecraftPixelInspector.isRedSand(red: 134, green: 96, blue: 67))
        XCTAssertFalse(MinecraftPixelInspector.isRedSand(red: 95, green: 159, blue: 53))
    }

    func testMechanicAcceptanceScenarioUsesCharmAndObservesEffectAndExpiry() throws {
        let scenario = MinecraftE2EScenario.redstoneMechanicSet

        XCTAssertEqual(scenario.launchArgument, "--ui-testing-redstone-mechanic-set")
        XCTAssertEqual(scenario.expectedCraftedItemName, "Redstone Charm")
        XCTAssertEqual(scenario.craftingPlan.recipes.map(\.outputName), ["Redstone Charm"])
        let commands = scenario.postCraftingSteps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }
        XCTAssertEqual(commands.filter { $0 == "/effect @s clear" }.count, 3)
        XCTAssertTrue(commands.allSatisfy { $0 == $0.lowercased() }, "Mechanic scenario chat commands must stay on the calibrated lowercase keyboard plane.")
        let names = scenario.postCraftingSteps.map(\.name)
        let clear = try XCTUnwrap(names.firstIndex { $0.contains("Clear the canopy") })
        let look = try XCTUnwrap(names.firstIndex { $0.contains("open sky") })
        let before = try XCTUnwrap(names.firstIndex { $0.contains("no effect is active before use") })
        let uses = names.indices.filter { names[$0].contains("Use the charm in the air") }
        XCTAssertEqual(uses.count, 2, "Two charm presses: the engine silently ignores some synthesized gestures.")
        let applied = try XCTUnwrap(names.firstIndex { $0.contains("applied an effect") })
        let reapplies = names.indices.filter { names[$0].contains("Re-apply the charm") }
        XCTAssertEqual(reapplies.count, 2, "The effect probe clears the effect, so expiry needs a re-applied effect with the same retry.")
        let wait = try XCTUnwrap(names.firstIndex { $0.contains("Wait past the sixty-second") })
        let expired = try XCTUnwrap(names.firstIndex { $0.contains("effect expired") })
        // A plain tap in air only swings the item; itemUse needs a press-and-hold.
        // The canopy clear must run before looking up: screenshots showed the old
        // pitch facing leaves, and the ~25s chat probe outlasted the old 20s effect.
        for index in uses + reapplies {
            guard case .pressAndHold = scenario.postCraftingSteps[index].action else {
                return XCTFail("Using the charm must be a press-and-hold, not a tap.")
            }
        }
        XCTAssertLessThan(clear, look)
        XCTAssertLessThan(look, before)
        XCTAssertLessThan(before, uses.min()!)
        XCTAssertLessThan(uses.max()!, applied)
        XCTAssertLessThan(applied, reapplies.min()!)
        XCTAssertLessThan(reapplies.max()!, wait)
        XCTAssertLessThan(wait, expired)
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Took all effects") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .wait(seconds: 65) })
    }

    func testBrewingAcceptancePlanBrewsCollectsAndProvesScriptedDrinks() throws {
        let scenario = MinecraftE2EScenario.redstoneBrewingSet
        let splashScenario = MinecraftE2EScenario.redstoneBrewingSplash
        let fixture = MinecraftBrewingScriptedFixture.self
        // The proof is split across two scenarios so neither outlives the test runner (runs
        // 47448926278, 47455327128 and 47462915144 lost it 30-35 minutes in). Every check below
        // reads both halves in order, so nothing was dropped by the split.
        let drinkHalf = scenario.postCraftingSteps
        let splashHalf = splashScenario.postCraftingSteps
        let steps = drinkHalf + splashHalf
        XCTAssertEqual(drinkHalf.last?.name, "Confirm the generated splash elixir loads and was collected")
        XCTAssertFalse(drinkHalf.contains { $0.name == "Use the splash elixir beside the creatures" })
        XCTAssertFalse(splashHalf.contains { $0.name.contains("brew") })
        XCTAssertEqual(splashScenario.launchArgument, scenario.launchArgument)
        XCTAssertEqual(splashScenario.additionalLaunchArguments, scenario.additionalLaunchArguments)
        XCTAssertTrue(splashScenario.craftingPlan.recipes.isEmpty)
        XCTAssertEqual(splashHalf.first?.name, "Close the staged crafting table")
        let commands = steps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }

        XCTAssertEqual(scenario.launchArgument, "--ui-testing-redstone-brewing-set")
        XCTAssertEqual(scenario.additionalLaunchArguments, ["--ui-testing-stable-brewing-identifier"])
        // The existing brew-and-collect proof keeps the ingot craft; the plan only adds to it.
        XCTAssertEqual(scenario.craftingPlan.recipes.map(\.outputName), ["Redstone Ingot"])
        XCTAssertFalse(steps.contains { if case .calibrationRequired = $0.action { true } else { false } })

        for expected in [
            "/clear @s redstone",
            fixture.clearIngots,
            fixture.giveIngot,
            "/setblock 98 80 95 brewing_stand",
            "/give @s potion 1 14",
            "/give @s blaze_powder 1",
            "/give @s gunpowder 1",
            "/setblock 98 80 95 crafting_table",
            "/effect @s clear",
            fixture.countElixir,
            fixture.countIngot,
            fixture.countSplashElixir,
            "/give @s \(fixture.elixirIdentifier) 2",
            "/give @s \(fixture.splashElixirIdentifier) 1",
            "/fill 101 80 94 103 82 96 barrier hollow",
            "/summon chicken 102 81 95",
            "/fill 105 80 94 107 82 96 barrier hollow",
            "/summon chicken 106 81 95",
            "/tag @e[type=chicken,c=1] add near",
            "/tag @e[type=chicken,c=-1] add far",
            "/testfor @e[type=chicken,x=106,y=81,z=95,r=2]",
            "/effect @e[tag=near] clear",
            "/effect @e[tag=far] clear"
        ] {
            XCTAssertTrue(commands.contains(expected), "The brewing plan lost the command '\(expected)'.")
        }
        XCTAssertTrue(commands.allSatisfy { $0 == $0.lowercased() }, "The brewing plan commands must stay on the lowercase keyboard plane.")

        let names = steps.map(\.name)
        let waitForBrew = try XCTUnwrap(names.firstIndex(of: "Wait for the \(fixture.elixirName) brew to finish"))
        let collectElixir = try XCTUnwrap(names.firstIndex(of: "Collect the \(fixture.elixirName) from the bottle slot"))
        let countIngot = try XCTUnwrap(names.firstIndex(of: "Count the redstone ingot after the brew"))
        let confirmIngotConsumed = try XCTUnwrap(names.firstIndex(of: "Confirm the ingot was consumed by the brew"))
        let confirmCollected = try XCTUnwrap(names.firstIndex(of: "Confirm exactly one brewed \(fixture.elixirName)"))
        let useDrink = try XCTUnwrap(names.firstIndex { $0.contains("Use the drink elixir in the air") })
        let probeDrink = try XCTUnwrap(names.firstIndex(of: "Probe for the drink effect"))
        let confirmDrinkEffect = try XCTUnwrap(names.firstIndex(of: "Confirm the drink applied an effect to the player"))
        let confirmConsumed = try XCTUnwrap(names.firstIndex(of: "Confirm the used elixir was consumed"))
        let confirmStackOfTwo = try XCTUnwrap(names.firstIndex(of: "Confirm two elixirs before the exact-one check"))
        let useFromStack = try XCTUnwrap(names.firstIndex(of: "Use one elixir from the stack of two"))
        let confirmExactOne = try XCTUnwrap(names.firstIndex(of: "Confirm the elixir stack dropped by exactly one"))
        // The splash is crafted at a crafting table; the stand refuses custom items (run 47426811017).
        let waitForSplash = try XCTUnwrap(names.firstIndex(of: "Wait for the \(fixture.splashElixirName) crafting output"))
        let collectSplash = try XCTUnwrap(names.firstIndex(of: "Take the \(fixture.splashElixirName) from the crafting output"))
        XCTAssertFalse(names.contains { $0.contains("splash-conversion") || $0.contains("Splash Elixir from the bottle slot") })
        let confirmSplashCollected = try XCTUnwrap(names.firstIndex(of: "Confirm the generated splash elixir loads and was collected"))
        let useSplash = try XCTUnwrap(names.firstIndex(of: "Use the splash elixir beside the creatures"))
        let evidence = try XCTUnwrap(names.firstIndex(of: "Splash particle evidence (not a pass gate)"))
        let insideTag = try XCTUnwrap(names.firstIndex(of: "Tag the inside creature for the effect probe"))
        let outsideTag = try XCTUnwrap(names.firstIndex(of: "Tag the outside creature for the effect probe"))
        let insideProbe = try XCTUnwrap(names.firstIndex(of: "Probe the creature inside the four-block radius"))
        let confirmInside = try XCTUnwrap(names.firstIndex(of: "Confirm the inside creature received the splash effect"))
        let outsideProbe = try XCTUnwrap(names.firstIndex(of: "Probe the creature outside the four-block radius"))
        let confirmOutside = try XCTUnwrap(names.firstIndex(of: "Confirm the outside creature received no splash effect"))
        let confirmSplashCount = try XCTUnwrap(names.firstIndex(of: "Confirm the splash charge dropped by exactly one"))

        XCTAssertLessThan(waitForBrew, collectElixir)
        XCTAssertLessThan(collectElixir, countIngot)
        XCTAssertLessThan(countIngot, confirmIngotConsumed)
        XCTAssertLessThan(confirmIngotConsumed, confirmCollected)
        XCTAssertLessThan(confirmCollected, useDrink)
        XCTAssertLessThan(useDrink, probeDrink)
        XCTAssertLessThan(probeDrink, confirmDrinkEffect)
        XCTAssertLessThan(confirmDrinkEffect, confirmConsumed)
        XCTAssertLessThan(confirmConsumed, confirmStackOfTwo)
        XCTAssertLessThan(confirmStackOfTwo, useFromStack)
        XCTAssertLessThan(useFromStack, confirmExactOne)
        XCTAssertLessThan(confirmExactOne, waitForSplash)
        XCTAssertLessThan(waitForSplash, collectSplash)
        XCTAssertLessThan(collectSplash, confirmSplashCollected)
        XCTAssertLessThan(confirmSplashCollected, useSplash)
        XCTAssertLessThan(insideTag, useSplash)
        XCTAssertLessThan(outsideTag, useSplash)
        XCTAssertLessThan(useSplash, evidence)
        XCTAssertLessThan(evidence, insideProbe)
        XCTAssertLessThan(insideProbe, confirmInside)
        XCTAssertLessThan(confirmInside, outsideProbe)
        XCTAssertLessThan(outsideProbe, confirmOutside)
        XCTAssertLessThan(confirmOutside, confirmSplashCount)

        let asserts = steps.compactMap { step -> String? in
            guard case .assertText(let text) = step.action else { return nil }
            return text
        }
        for expected in [
            "do not have any",
            "Took all effects",
            "no items to remove",
            "has 1 it",
            "has 2 items that match the criteria",
            "Couldn't take any effects",
            "Found"
        ] {
            XCTAssertTrue(asserts.contains(expected), "The brewing plan lost the strict assert '\(expected)'.")
        }
    }

    /// Run 47471593593: the game replied "has 2" (its screenshot shows the 2) but OCR read the 2 as
    /// "&". The splash half proves "exactly two" with replies that read reliably instead: take one
    /// (fails on zero), count "has 1" (exactly one remained), then give it back.
    func testSplashHalfProvesExactlyTwoWithoutReadingTheDigitTwo() throws {
        let fixture = MinecraftBrewingScriptedFixture.self
        let steps = MinecraftE2EScenario.redstoneBrewingSplash.postCraftingSteps
        let start = try XCTUnwrap(steps.firstIndex { $0.name == "Take one splash elixir to prove there are two" })
        let expected: [(String, MinecraftStep.Action)] = [
            ("Take one splash elixir to prove there are two", .chatCommand("/clear @s craftberry:redstone_brewtest_splash_elixir 0 1")),
            ("Confirm one splash elixir was taken", .assertText("removing 1 it")),
            ("Count the splash elixirs left after taking one", .chatCommand("/clear @s craftberry:redstone_brewtest_splash_elixir 0 0")),
            ("Confirm exactly one splash elixir remained", .assertText("has 1 it")),
            ("Give the taken splash elixir back", .chatCommand("/give @s craftberry:redstone_brewtest_splash_elixir 1 0")),
            ("Confirm two splash elixirs before the exact-one check", .assertText("You have been given"))
        ]
        XCTAssertGreaterThanOrEqual(steps.count, start + expected.count)
        for (offset, step) in expected.enumerated() {
            XCTAssertEqual(steps[start + offset].name, step.0)
            XCTAssertEqual(steps[start + offset].action, step.1)
        }
        XCTAssertEqual(fixture.splashElixirIdentifier, "craftberry:redstone_brewtest_splash_elixir")
        XCTAssertEqual(steps[start - 1].action, .chatCommand("/give @s \(fixture.splashElixirIdentifier) 1"))
        XCTAssertFalse(steps.contains { $0.action == .assertText("has 2 items that match the criteria") })
        XCTAssertFalse(steps.contains { if case .chatCommand(let text) = $0.action { text.contains("{") } else { false } })
        // Everything after is unchanged: the use, the evidence shot, both creature checks and the final count.
        let names = steps.map(\.name)
        let restore = start + expected.count - 1
        for later in [
            "Use the splash elixir beside the creatures",
            "Splash particle evidence (not a pass gate)",
            "Confirm the inside creature received the splash effect",
            "Confirm the outside creature received no splash effect",
            "Confirm the splash charge dropped by exactly one"
        ] {
            XCTAssertGreaterThan(try XCTUnwrap(names.firstIndex(of: later)), restore)
        }
        XCTAssertEqual(steps.last?.action, .assertText("has 1 it"))
    }

    /// The coordinate probes took about 87 s to type, so the 60 s effect expired before the probe
    /// sent even though the script had applied it. Tag the near and far chicken before use, then
    /// clear effects through the short tag selectors; near/far still proves the radius, and a
    /// script that wrongly affects the far chicken makes its probe answer "Took all effects".
    func testSplashEffectProbesUseTaggedTargetsSoTheEffectCannotExpireFirst() throws {
        let steps = MinecraftE2EScenario.redstoneBrewingSplash.postCraftingSteps
        let names = steps.map(\.name)
        let use = try XCTUnwrap(names.firstIndex(of: "Use the splash elixir beside the creatures"))
        for (tag, probe) in [("near", "Probe the creature inside the four-block radius"), ("far", "Probe the creature outside the four-block radius")] {
            let tagStep = try XCTUnwrap(names.firstIndex(of: tag == "near" ? "Tag the inside creature for the effect probe" : "Tag the outside creature for the effect probe"))
            XCTAssertLessThan(tagStep, use, "The \(tag) tag must be applied before the splash starts the effect clock.")
            let probeStep = steps[try XCTUnwrap(names.firstIndex(of: probe))]
            guard case .chatCommand(let command) = probeStep.action else {
                return XCTFail("\(probe) must be a chat command.")
            }
            XCTAssertEqual(command, "/effect @e[tag=\(tag)] clear")
            XCTAssertLessThan(command.count, 30, "A long probe outlives the 60 s effect.")
        }
        XCTAssertFalse(steps.contains { step in
            if case .chatCommand(let command) = step.action {
                return command.hasPrefix("/effect @e[type=chicken,x=") && command.hasSuffix(" clear")
            }
            return false
        }, "Coordinate probes cannot send inside the effect window.")
    }

    func testBrewingReagentTapTargetsTheTopRightIngredientBox() {
        // Run 47160706053's frames, turned to landscape with the inspector's `.left`,
        // put the reagent box top-right at (0.6878, 0.3414); (0.529, 0.565) is bare
        // background and (0.585, 0.34) is the fuel box.
        let steps = MinecraftE2EScenario.redstoneBrewingSet.postCraftingSteps
        func tapUntilPixels(named name: String) -> (x: CGFloat, y: CGFloat, fallbackX: CGFloat, fallbackY: CGFloat, expectation: MinecraftPixelExpectation)? {
            guard case .tapUntilPixels(let x, let y, let fallbackX, let fallbackY, let expectation) = steps.first(where: { $0.name == name })?.action else { return nil }
            return (x, y, fallbackX, fallbackY, expectation)
        }
        // The pickup stays a single attempt: a retry tap cannot tell a successful lift
        // from a miss (a lifted ingot renders on the cursor at the tap point,
        // indistinguishable from resting), so a retry after a lift would drop the ingot
        // straight back and read exactly like a miss. Without it the failure frame
        // disambiguates for free: slot still full means the pickup never lifted,
        // slot empty with an empty box means the place taps never landed.
        assertTap(named: "Select redstone ingot in brewing-screen hotbar slot 2", in: steps, x: 0.2251, y: 0.2568)
        assertTap(named: "Place redstone ingot in the reagent slot", in: steps, x: 0.6878, y: 0.3414)
        guard let place = tapUntilPixels(named: "Place redstone ingot in the reagent slot (verify)") else {
            XCTFail("The reagent place must be a verified tap-until-placed step.")
            return
        }
        XCTAssertEqual(place.x, 0.6878, accuracy: 0.001)
        XCTAssertEqual(place.y, 0.3414, accuracy: 0.001)
        XCTAssertEqual(place.fallbackX, place.x, accuracy: 0.001)
        XCTAssertEqual(place.fallbackY, place.y, accuracy: 0.001)
        guard case .redCluster = place.expectation else { return XCTFail("The place must assert the reagent box filled.") }
        let names = steps.map(\.name)
        guard let fade = names.firstIndex(of: "Wait for the pickup tooltip to fade"),
              let placeIndex = names.firstIndex(of: "Place redstone ingot in the reagent slot"),
              let verifyIndex = names.firstIndex(of: "Place redstone ingot in the reagent slot (verify)"),
              let pickup = names.firstIndex(of: "Select redstone ingot in brewing-screen hotbar slot 2"),
              let dirtGive = names.firstIndex(of: "Give the player one dirt block to hold brewing-screen hotbar slot 1"),
              let dirtClear = names.firstIndex(of: "Clear the dirt spacer from brewing-screen hotbar slot 1"),
              fade < placeIndex, placeIndex < verifyIndex, dirtGive < pickup, placeIndex < dirtClear
        else { return XCTFail("A tooltip fade wait must precede the reagent place tap, and the dirt spacer must bracket the transfer.") }
        assertTap(named: "Place blaze powder in the fuel slot", in: steps, x: 0.5885, y: 0.3419)
        assertTap(named: "Place swiftness potion in the bottle slot", in: steps, x: 0.6862, y: 0.5637)
        assertTap(named: "Select swiftness potion in brewing-screen hotbar slot 3", in: steps, x: 0.2804, y: 0.2568)
        assertTap(named: "Select blaze powder in brewing-screen hotbar slot 4", in: steps, x: 0.3357, y: 0.2568)
        // The reagent tap must sit outside the fuel box. A stand box spans about 0.063 x 0.135
        // in tap space, and (0.585, 0.34) was 0.003 from the fuel tap (0.5885, 0.3419), which
        // lights the fuel meter -- the same box, so a reagent tap there feeds the fuel slot.
        XCTAssertGreaterThan(abs(place.x - 0.5885), 0.063)
    }

    func testBrewingAcceptanceRadiusBracketsTheScriptFourBlocks() {
        let fixture = MinecraftBrewingScriptedFixture.self
        let origin = fixture.splashOrigin

        func distance(_ point: (x: Int, y: Int, z: Int)) -> Double {
            let dx = Double(point.x - origin.x)
            let dy = Double(point.y - origin.y)
            let dz = Double(point.z - origin.z)
            return (dx * dx + dy * dy + dz * dz).squareRoot()
        }

        XCTAssertLessThanOrEqual(distance(fixture.insideCreature), Double(fixture.scriptSplashRadius))
        XCTAssertGreaterThan(distance(fixture.outsideCreature), Double(fixture.scriptSplashRadius))
    }

    /// Run 47476236987's screen recording showed the blue swirls are the player's own 60 s
    /// speed-effect particles, flickering 0-250k pixels frame to frame, so no rise-and-fall can be
    /// read from them. The splash half gates on the effect radius instead (near creature affected,
    /// far creature not) and keeps a plain screenshot of the particles as review evidence.
    func testSplashHalfGatesOnTheEffectRadiusNotOnParticlePixels() throws {
        let fixture = MinecraftBrewingScriptedFixture.self
        let steps = MinecraftE2EScenario.redstoneBrewingSplash.postCraftingSteps
        XCTAssertFalse(steps.contains { step in
            switch step.action {
            case .recordPixelBaseline, .assertPixelBurst, .assertPixels, .tapUntilPixels: return true
            default: return false
            }
        }, "The splash half must not gate on particle pixels.")

        let names = steps.map(\.name)
        let use = try XCTUnwrap(names.firstIndex(of: "Use the splash elixir beside the creatures"))
        let evidence = try XCTUnwrap(names.firstIndex(of: "Splash particle evidence (not a pass gate)"))
        XCTAssertEqual(evidence, use + 1)
        guard case .wait = steps[evidence].action else {
            return XCTFail("The particle evidence step must only leave a screenshot, never assert.")
        }

        let inside = fixture.insideCreature
        let outside = fixture.outsideCreature
        let radiusProof: [(String, MinecraftStep.Action)] = [
            ("Probe the creature inside the four-block radius", .chatCommand("/effect @e[type=chicken,x=\(inside.x),y=\(inside.y),z=\(inside.z),r=2] clear")),
            ("Confirm the inside creature received the splash effect", .assertText("Took all effects")),
            ("Probe the creature outside the four-block radius", .chatCommand("/effect @e[type=chicken,x=\(outside.x),y=\(outside.y),z=\(outside.z),r=2] clear")),
            ("Confirm the outside creature received no splash effect", .assertText("Couldn't take any effects")),
            ("Count the splash elixirs after use", .chatCommand(fixture.countSplashElixir)),
            ("Confirm the splash charge dropped by exactly one", .assertText("has 1 it"))
        ]
        XCTAssertEqual(steps.count, evidence + 1 + radiusProof.count)
        for (offset, step) in radiusProof.enumerated() {
            XCTAssertEqual(steps[evidence + 1 + offset].name, step.0)
            XCTAssertEqual(steps[evidence + 1 + offset].action, step.1)
        }
    }

    func testBrewingAcceptanceSuccessAssertsCannotMatchFailureReplies() {
        let success = "Took all effects"
        let failure = "Couldn't take any effects from Chicken as they do not have any"
        XCTAssertFalse(failure.localizedCaseInsensitiveContains(success))
        XCTAssertFalse("Could not clear the inventory of Player, no items to remove".localizedCaseInsensitiveContains("has 1 it"))
        XCTAssertFalse("has 0 items that match the criteria".localizedCaseInsensitiveContains("has 1 it"))
        XCTAssertFalse("has 2 items that match the criteria".localizedCaseInsensitiveContains("has 1 it"))
    }

    func testEnchantTableOpenRetriesAcrossTheTableBody() {
        let steps = MinecraftE2EScenario.redstoneEnchantableSwordSet.postCraftingSteps
        // A single tap point misses the table's narrow upper body on some runs, so the
        // open step retries lower on the base and confirms via OCR before continuing.
        XCTAssertTrue(steps.contains {
            if case .tapUntilText(let x, let y, let fallbackX, let fallbackY, let expected) = $0.action {
                return x == 0.5075 && y == 0.265 && fallbackX == 0.5075 && fallbackY == 0.38 && expected == "Enchant"
            }
            return false
        })
    }

    func testTameableAcceptanceScenarioUsesBoneAndVerifiesFollowOwner() throws {
        let scenario = MinecraftE2EScenario.redstoneTameableEntitySet

        XCTAssertEqual(scenario.launchArgument, "--ui-testing-redstone-tameable-entity-set")
        XCTAssertEqual(scenario.expectedCraftedItemName, "Redstone Spawn Egg")
        XCTAssertEqual(scenario.craftingPlan.recipes[0].ingredients[0].destinations, [.topCenter, .middleLeft, .middleRight, .bottomCenter])
        XCTAssertEqual(scenario.craftingPlan.recipes[0].ingredients[1].searchText, "egg")
        XCTAssertEqual(scenario.craftingPlan.recipes[0].ingredients[1].destinations, [.middleCenter])

        let commands = scenario.postCraftingSteps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }
        XCTAssertTrue(commands.contains("/replaceitem entity @s slot.hotbar 0 bone 1"))
        XCTAssertFalse(commands.contains("/give @s bone 1"), "Giving a bone does not replace the occupied spawn-egg hotbar slot.")
        XCTAssertTrue(commands.contains("/testfor @e[family=tameable_companion,r=5]"))
        // The follow probe reuses /testfor's "Found": MinecraftChatMatching only accepts an
        // occurrence new since the pre-command baseline, so the spawn step's "Found" cannot pass it.
        XCTAssertTrue(commands.contains("/testfor @e[family=tameable_companion,r=6]"))
        XCTAssertTrue(commands.contains("/tp @e[family=tameable_companion] 98 81 95"))
        XCTAssertTrue(commands.contains("/tp @s 100 80 95 90 0"), "The tame aim must be level so the companion sits on the game's Tame button row.")
        XCTAssertTrue(commands.contains("/tp @s 112 80 95 90 0"), "The owner must face the companion so the follow is visible in the assertion screenshot.")
        XCTAssertTrue(commands.contains("/fill 98 79 94 114 79 96 stone"))
        XCTAssertTrue(commands.contains("/fill 98 80 94 114 81 96 air"), "Run 46204877882 buried the owner at 112 80 95 in a hillside; the walkable air above the floor is what lets a tamed companion follow.")
        XCTAssertTrue(commands.allSatisfy { $0 == $0.lowercased() }, "Tameable commands must stay on the calibrated lowercase keyboard plane.")

        let names = scenario.postCraftingSteps.map(\.name)
        let confirmSpawn = try XCTUnwrap(names.firstIndex { $0.contains("Confirm a tameable companion spawned") })
        let giveBone = try XCTUnwrap(names.firstIndex { $0.contains("Replace the spawn-egg slot with a bone") })
        let selectBone = try XCTUnwrap(names.firstIndex { $0.contains("Select the bone") })
        let reAim = try XCTUnwrap(names.firstIndex { $0.contains("Return to the calibrated tame position") })
        let bringCompanion = try XCTUnwrap(names.firstIndex { $0.contains("Bring the companion back to the calibrated tame spot") })
        let tapCompanion = try XCTUnwrap(names.firstIndex { $0.contains("Tap the companion so Minecraft offers") })
        let tame = try XCTUnwrap(names.firstIndex { $0.contains("Tame the spawned companion") })
        let clearPath = try XCTUnwrap(names.firstIndex { $0.contains("Clear the air above the path") })
        let pedestal = try XCTUnwrap(names.firstIndex { $0.contains("Place a solid, non-interactable spawn-egg target block") })
        XCTAssertLessThan(clearPath, pedestal, "The air carve must run before the pedestal is placed, or it removes the block the spawn egg is used on.")
        let moveOwner = try XCTUnwrap(names.firstIndex { $0.contains("Move the owner beyond") })
        let queryNearOwner = try XCTUnwrap(names.firstIndex { $0.contains("Query for the companion near") })
        let confirmFollow = try XCTUnwrap(names.firstIndex { $0.contains("Confirm the companion followed") })
        XCTAssertLessThan(confirmSpawn, giveBone)
        XCTAssertLessThan(giveBone, tame)
        XCTAssertLessThan(giveBone, selectBone)
        XCTAssertLessThan(selectBone, tame)
        XCTAssertLessThan(selectBone, reAim)
        XCTAssertLessThan(reAim, bringCompanion)
        XCTAssertLessThan(bringCompanion, tapCompanion)
        XCTAssertLessThan(tapCompanion, tame)
        XCTAssertLessThan(tame, moveOwner)
        XCTAssertLessThan(moveOwner, queryNearOwner)
        XCTAssertLessThan(queryNearOwner, confirmFollow)
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Found") })
        // The follow reply is the one this scenario already reads from /testfor; live run 46200412032
        // showed /time query under `execute if entity` answers "Execute subcommand if entity test
        // failed." when the companion is out of range, so the asserted time text never printed.
        XCTAssertEqual(scenario.postCraftingSteps[confirmFollow].action, .assertText("Found"))
        // Run 46204877882: the tap at the screen centre never pressed the "Tame" action button that
        // Minecraft draws over a tameable mob, so the companion stayed wild and the follow probe
        // matched nothing. The step must press the game's own labelled button. Run 46573824051: that
        // button is only drawn once the companion is tapped, so the tap stays as the step before it.
        XCTAssertEqual(scenario.postCraftingSteps[tame].action, .tapTextRow(x: 0.5, text: "Tame"))
        XCTAssertEqual(scenario.postCraftingSteps[tapCompanion].action, .tap(x: 0.5, y: 0.5))
        XCTAssertLessThan(pedestal, tame)
    }

    func testPostCraftingStepsUseTheirOwnStablePhase() {
        let steps = MinecraftE2EScenario.redstoneHostileEntitySet.postCraftingSteps
        let phased = steps.phased(as: .behavior)

        XCTAssertEqual(phased.first?.id, "behavior:1")
        XCTAssertEqual(phased.last?.id, "behavior:\(steps.count)")
        XCTAssertTrue(phased.first?.name.contains("daytime") == true)
    }

    func testEnchantScenarioEnchantsThroughTheTableInterface() throws {
        let scenario = MinecraftE2EScenario.redstoneEnchantableSwordSet

        XCTAssertEqual(scenario.launchArgument, "--ui-testing-redstone-enchantable-sword-set")
        XCTAssertEqual(scenario.expectedCraftedItemName, "Redstone Sword")
        XCTAssertEqual(scenario.craftingPlan.recipes.map(\.outputName), ["Redstone Ingot", "Redstone Sword"])
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .chatCommand("/setblock 98 80 95 enchanting_table") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Enchant") })
        let commands = scenario.postCraftingSteps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }
        XCTAssertTrue(commands.allSatisfy { $0 == $0.lowercased() }, "Enchanting setup commands must stay on the calibrated lowercase keyboard plane.")
        XCTAssertFalse(scenario.postCraftingSteps.contains { step in
            if case .calibrationRequired = step.action { return true }
            return false
        }, "The scenario must verify an applied enchantment, not stop at calibration.")
        // Table inventory cells ignore every synthesized gesture while dialog buttons
        // respond (confirmed live across tap, double-tap, hold, and drag probes), so the
        // scenario verifies enchantability through /enchant on the held sword instead:
        // the engine rejects unenchantable targets, and sharpness specifically matches
        // the sword slot our compiler emits.
        let names = scenario.postCraftingSteps.map(\.name)
        let selectSword = try XCTUnwrap(names.firstIndex { $0.contains("Select the crafted Redstone Sword") })
        let confirmTooltip = try XCTUnwrap(names.firstIndex { $0.contains("Confirm the Redstone Sword tooltip") })
        let enchant = try XCTUnwrap(names.firstIndex { $0.contains("Enchant the held sword with sharpness") })
        let confirmApplied = try XCTUnwrap(names.firstIndex { $0.contains("Confirm the enchantment applied") })
        XCTAssertLessThan(selectSword, confirmTooltip)
        XCTAssertLessThan(confirmTooltip, enchant)
        XCTAssertLessThan(enchant, confirmApplied)
        XCTAssertTrue(commands.contains("/enchant @s sharpness"))
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Enchanting succeeded") })
    }

    func testConsumableScenarioEatsFoodInSurvivalAfterCrafting() throws {
        let scenario = MinecraftE2EScenario.redstoneConsumableSet

        XCTAssertEqual(scenario.launchArgument, "--ui-testing-redstone-consumable-set")
        XCTAssertEqual(scenario.expectedCraftedItemName, "Redstone Food")
        XCTAssertEqual(scenario.craftingPlan.recipes.map(\.outputName), ["Redstone Ingot", "Redstone Food"])
        // The fixture food has canAlwaysEat false, so the player must be
        // hungry: drain first, prove the bar empty, eat, prove it restored.
        // Hunger restoration is the eating proof — the engine only restores
        // drumsticks when Survival consumption actually happens.
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .chatCommand("/gamemode survival @s") })
        XCTAssertTrue(scenario.postCraftingSteps.contains {
            if case .chatCommand(let command) = $0.action { return command.hasPrefix("/effect @s hunger") }
            return false
        })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .chatCommand("/effect @s clear") })
        XCTAssertTrue(scenario.postCraftingSteps.contains {
            if case .pressAndHold = $0.action { return true }
            return false
        })
        XCTAssertTrue(scenario.postCraftingSteps.contains {
            if case .assertPixels(.brownAbsent) = $0.action { return true }
            return false
        })
        XCTAssertTrue(scenario.postCraftingSteps.contains {
            if case .assertPixels(.brownCluster) = $0.action { return true }
            return false
        })
        let commands = scenario.postCraftingSteps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }
        XCTAssertTrue(commands.contains("/difficulty normal"), "Peaceful locks hunger full, which would make eating impossible.")
        XCTAssertTrue(commands.allSatisfy { $0 == $0.lowercased() }, "Eating setup commands must stay on the calibrated lowercase keyboard plane.")
        let names = scenario.postCraftingSteps.map(\.name)
        let enterSurvival = try XCTUnwrap(names.firstIndex { $0.contains("Enter Survival") })
        let drain = try XCTUnwrap(names.firstIndex { $0.contains("Drain hunger") })
        let confirmEmpty = try XCTUnwrap(names.firstIndex { $0.contains("hunger bar is empty") })
        let selectFood = try XCTUnwrap(names.firstIndex { $0.contains("Select the crafted Redstone Food") })
        let eat = try XCTUnwrap(names.firstIndex { $0.contains("Eat the held Redstone Food") })
        let confirmRestored = try XCTUnwrap(names.firstIndex { $0.contains("hunger restored") })
        XCTAssertLessThan(enterSurvival, drain)
        XCTAssertLessThan(drain, confirmEmpty)
        XCTAssertLessThan(confirmEmpty, selectFood)
        XCTAssertLessThan(selectFood, eat)
        XCTAssertLessThan(eat, confirmRestored)
    }

    func testFoodRecipeRequiresVisibleOutputBeforePickup() throws {
        let recipe = try XCTUnwrap(MinecraftE2EScenario.redstoneConsumableSet.craftingPlan.recipes.last)
        guard case .pixels(.redCluster) = recipe.beforePickupVerification else {
            return XCTFail("An empty ingredient search must fail before the runner taps the food output.")
        }
    }

    /// Run 46386631215 caught the crafted ingot's tooltip in all four orientations and Vision read
    /// it as "Fiedstone Ingot": at this size the pixel font's capital R loses its leg, the same
    /// misread the boots recipe records. The assert carries the suffix word, so a craft that
    /// produced nothing still leaves no tooltip to match.
    func testIngotPickupAssertsTheSuffixWordNotTheMisreadMaterial() throws {
        let recipe = try XCTUnwrap(MinecraftE2EScenario.redstoneToolSet.craftingPlan.recipes.first)
        XCTAssertEqual(recipe.outputName, "Redstone Ingot")
        XCTAssertEqual(recipe.afterPickupVerification, .text("Ingot"))
    }

    /// Run 48467776600 read the crafted egg tooltip as "Redstone Spaun Egg" and mount run
    /// 47946639087 read the material as "Fiedstone". Only those two misreads are accepted:
    /// a wrong item, an empty reply, or a genuine failure reply must still fail.
    func testSpawnEggTooltipAcceptsKnownOCRVariantsButStaysStrict() {
        let spaun = chatLine("Redstone Spaun Egg", top: 0.30)
        XCTAssertNotNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: [spaun], baseline: []),
            "Spaun must count as Spawn."
        )
        let both = chatLine("Crafting All items Fiedstone Spaun Egg", top: 0.30)
        XCTAssertNotNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: [both], baseline: []),
            "Both misreads together must still satisfy the Spawn tooltip check."
        )
        XCTAssertNotNil(
            MinecraftChatMatching.newestMatch(for: ["Redstone Spawn Egg"], in: [both], baseline: []),
            "Both misreads together must still satisfy the full egg name."
        )
        let sword = chatLine("Redstone Sword", top: 0.30)
        XCTAssertNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: [sword], baseline: []),
            "A wrong item must still fail."
        )
        XCTAssertNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: [], baseline: []),
            "An empty reply must still fail."
        )
        XCTAssertNil(
            MinecraftChatMatching.newestMatch(for: ["Redstone Spawn Egg"], in: [sword], baseline: []),
            "A wrong full name must still fail."
        )
        let baseline = [chatLine("old chat line", top: 0.10)]
        let failure = baseline + [chatLine("Syntax error: could not find Spawn Egg", top: 0.30)]
        XCTAssertNil(
            MinecraftChatMatching.newestMatch(for: ["Spawn"], in: failure, baseline: baseline),
            "A genuine failure reply must still fail even when it echoes the item."
        )
    }

    func testSmithingScenarioUpgradesSwordAndAppliesAVisibleArmorTrim() throws {
        let scenario = MinecraftSmithingScenarioFactory.redstoneSmithingSet(layout: testSmithingLayout)
        let commands = scenario.postCraftingSteps.compactMap { step -> String? in
            guard case .chatCommand(let command) = step.action else { return nil }
            return command
        }

        XCTAssertEqual(scenario.expectedCraftedItemName, "Redstone Ingot")
        XCTAssertEqual(scenario.craftingPlan.recipes.map(\.outputName), ["Redstone Ingot"])
        // The stable suffix pins the generated base blade and sword to known ids, so the setup
        // can give the blade and the flow can count the sword by name.
        XCTAssertEqual(scenario.additionalLaunchArguments, ["--ui-testing-stable-fuel-identifier"])
        XCTAssertEqual(commands, [
            "/setblock 98 80 95 air",
            "/setblock 98 80 95 smithing_table",
            "/clear @s minecraft:redstone",
            "/give @s minecraft:stone",
            "/give @s minecraft:stick",
            "/give @s craftberry:redstone_fueltest_base_blade",
            "/give @s minecraft:netherite_ingot",
            "/give @s minecraft:iron_chestplate",
            "/give @s minecraft:redstone 1",
            "/give @s minecraft:ward_armor_trim_smithing_template",
            "/give @s minecraft:netherite_upgrade_smithing_template",
            "/clear @s craftberry:redstone_fueltest_sword 0 0"
        ])

        let names = scenario.postCraftingSteps.map(\.name)
        let confirmStation = try XCTUnwrap(names.firstIndex(of: "Confirm smithing table interface"))
        let confirmSword = try XCTUnwrap(names.firstIndex(of: "Confirm Redstone Sword in smithing result slot"))
        let confirmSwordTooltip = try XCTUnwrap(names.firstIndex(of: "Confirm selected Redstone Sword tooltip"))
        let confirmSwordCount = try XCTUnwrap(names.firstIndex(of: "Confirm exactly one generated sword"))
        let confirmTrim = try XCTUnwrap(names.firstIndex(of: "Confirm redstone-trimmed chestplate in smithing result slot"))
        let confirmTrimTooltip = try XCTUnwrap(names.firstIndex(of: "Confirm selected trimmed Iron Chestplate tooltip"))
        XCTAssertLessThan(confirmStation, confirmSword)
        XCTAssertLessThan(confirmSword, confirmSwordTooltip)
        // The game-side count proves the generated sword exists after the visual checks.
        XCTAssertLessThan(confirmSwordTooltip, confirmSwordCount)
        XCTAssertLessThan(confirmSwordCount, confirmTrim)
        XCTAssertLessThan(confirmTrim, confirmTrimTooltip)

        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Upgrade Gear|Smithing Table") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Redstone Sword") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("Iron Chestplate") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { $0.action == .assertText("has 1 items that match the criteria") })
        XCTAssertTrue(scenario.postCraftingSteps.contains { step in
            if case .assertPixels(.redCluster) = step.action { return true }
            return false
        }, "The smithing flow should use pixel evidence to confirm the red result/trim is visible.")
        let layout = testSmithingLayout
        let templateSlot = try XCTUnwrap(layout.templateSlot)
        let baseSlot = try XCTUnwrap(layout.baseSlot)
        let additionSlot = try XCTUnwrap(layout.additionSlot)
        let resultSlot = try XCTUnwrap(layout.resultSlot)
        assertTap(named: "Place the netherite ingot in the smithing material slot", in: scenario.postCraftingSteps, x: additionSlot.x, y: additionSlot.y)
        assertTap(named: "Place the redstone dust in the smithing material slot", in: scenario.postCraftingSteps, x: additionSlot.x, y: additionSlot.y)
        assertTap(named: "Place the template for Redstone Sword", in: scenario.postCraftingSteps, x: templateSlot.x, y: templateSlot.y)
        assertTap(named: "Place the base item for Redstone Sword", in: scenario.postCraftingSteps, x: baseSlot.x, y: baseSlot.y)
        assertTap(named: "Collect Redstone Sword from the smithing result slot", in: scenario.postCraftingSteps, x: resultSlot.x, y: resultSlot.y)
        assertTap(named: "Place the template for Iron Chestplate", in: scenario.postCraftingSteps, x: templateSlot.x, y: templateSlot.y)
        assertTap(named: "Place the base item for Iron Chestplate", in: scenario.postCraftingSteps, x: baseSlot.x, y: baseSlot.y)
        assertTap(named: "Collect Iron Chestplate from the smithing result slot", in: scenario.postCraftingSteps, x: resultSlot.x, y: resultSlot.y)
        // The material cell rejects an item offered before the template, so the flow must
        // fill template, base, then material (runs 46123470566 and 46128451816).
        let swordNames = scenario.postCraftingSteps.map(\.name)
        let placeTemplate = try XCTUnwrap(swordNames.firstIndex(of: "Place the template for Redstone Sword"))
        let placeBase = try XCTUnwrap(swordNames.firstIndex(of: "Place the base item for Redstone Sword"))
        let placeMaterial = try XCTUnwrap(swordNames.firstIndex(of: "Place the netherite ingot in the smithing material slot"))
        XCTAssertLessThan(placeTemplate, placeBase)
        XCTAssertLessThan(placeBase, placeMaterial)
        // A cell that returns its item must fail by name at that cell, not at the result slot.
        for check in [
            "Confirm the smithing template cell holds the template for Redstone Sword",
            "Confirm the smithing base cell holds the base item for Redstone Sword",
            "Confirm the smithing material cell holds the netherite ingot for Redstone Sword"
        ] {
            XCTAssertTrue(swordNames.contains(check), "Missing smithing cell check: \(check)")
        }
        let swordResult = try XCTUnwrap(scenario.postCraftingSteps.first { $0.name == "Confirm Redstone Sword in smithing result slot" })
        let trimResult = try XCTUnwrap(scenario.postCraftingSteps.first { $0.name == "Confirm redstone-trimmed chestplate in smithing result slot" })
        XCTAssertEqual(swordResult.action, .assertPixels(.redCluster(
            xRange: (resultSlot.x - 0.018)...(resultSlot.x + 0.018),
            yRange: (resultSlot.y - 0.034)...(resultSlot.y + 0.034),
            minimumCount: 4
        )))
        XCTAssertEqual(trimResult.action, .assertPixels(.redCluster(
            xRange: (resultSlot.x - 0.018)...(resultSlot.x + 0.018),
            yRange: (resultSlot.y - 0.034)...(resultSlot.y + 0.034),
            minimumCount: 2
        )))
        let swordHUD = try XCTUnwrap(scenario.postCraftingSteps.first { $0.name == "Confirm Redstone Sword is visible in its hotbar slot" })
        let trimHUD = try XCTUnwrap(scenario.postCraftingSteps.first { $0.name == "Confirm redstone trim appears on the chestplate hotbar item" })
        XCTAssertEqual(swordHUD.action, .assertPixels(.redCluster(
            xRange: (layout.swordResultHUDSlot.x - 0.02)...(layout.swordResultHUDSlot.x + 0.02),
            yRange: (layout.swordResultHUDSlot.y - 0.05)...(layout.swordResultHUDSlot.y + 0.05),
            minimumCount: 4
        )))
        XCTAssertEqual(trimHUD.action, .assertPixels(.redCluster(
            xRange: (layout.trimResultHUDSlot.x - 0.02)...(layout.trimResultHUDSlot.x + 0.02),
            yRange: (layout.trimResultHUDSlot.y - 0.05)...(layout.trimResultHUDSlot.y + 0.05),
            minimumCount: 2
        )))
        XCTAssertFalse(scenario.postCraftingSteps.contains { step in
            if case .calibrationRequired = step.action { return true }
            return false
        }, "A fully calibrated layout must execute both smithing operations.")
    }

    func testDefaultSmithingLayoutUsesMeasuredPanelCells() throws {
        let steps = MinecraftE2EScenario.redstoneSmithingSet.postCraftingSteps
        XCTAssertFalse(steps.contains { step in
            if case .calibrationRequired = step.action { return true }
            return false
        }, "The default smithing layout is measured, so it must not stop at a calibration step.")
        let layout = MinecraftSmithingLayout.measured
        let addition = try XCTUnwrap(layout.additionSlot)
        let base = try XCTUnwrap(layout.baseSlot)
        let template = try XCTUnwrap(layout.templateSlot)
        let result = try XCTUnwrap(layout.resultSlot)
        let calibrated = MinecraftCalibratedLayout()
        XCTAssertEqual(addition.x, base.x, accuracy: 0.001)
        XCTAssertEqual(base.x, template.x, accuracy: 0.001)
        XCTAssertTrue(template.y < base.y && base.y < addition.y,
                      "Bedrock stacks the inputs template, equipment, material: landscape y must run template < base < addition.")
        XCTAssertEqual(result.x, 0.6987, accuracy: 0.002)
        XCTAssertEqual(result.y, 0.3992, accuracy: 0.002)
        // The transform's base and material are the generated blade (slot 4) and the vanilla
        // netherite ingot (slot 5); the trim's material is vanilla redstone dust (slot 7).
        XCTAssertEqual(layout.swordBaseHotbarSlot, calibrated.hotbarSlot(4))
        XCTAssertEqual(layout.swordMaterialHotbarSlot, calibrated.hotbarSlot(5))
        XCTAssertEqual(layout.trimMaterialHotbarSlot, calibrated.hotbarSlot(7))
        // A taken result lands in the lowest free slot: slot 4 for the transform (slots 4 and 5
        // emptied) and slot 5 for the trim (slot 5 was already empty, and slots 6, 7 and 8 empty
        // with the chestplate and material placed).
        XCTAssertEqual(layout.swordResultHUDSlot, calibrated.hudHotbarSlot(4))
        XCTAssertEqual(layout.trimResultHUDSlot, calibrated.hudHotbarSlot(5))
        assertTap(named: "Place the netherite ingot in the smithing material slot", in: steps, x: addition.x, y: addition.y)
        assertTap(named: "Place the redstone dust in the smithing material slot", in: steps, x: addition.x, y: addition.y)
    }

    private var testSmithingLayout: MinecraftSmithingLayout {
        // Synthetic slot centres exercise action ordering only. The device scenario remains
        // uncalibrated until the root agent measures the live smithing panel on the iPhone.
        let calibrated = MinecraftCalibratedLayout()
        return MinecraftSmithingLayout(
            smithingTableBlock: MinecraftCoordinate(x: 0.50, y: 0.26),
            templateSlot: MinecraftCoordinate(x: 0.40, y: 0.34),
            baseSlot: MinecraftCoordinate(x: 0.50, y: 0.34),
            additionSlot: MinecraftCoordinate(x: 0.60, y: 0.34),
            resultSlot: MinecraftCoordinate(x: 0.78, y: 0.34),
            closeButton: calibrated.closeCraftingTable,
            trimMaterialHotbarSlot: calibrated.hotbarSlot(7),
            swordBaseHotbarSlot: calibrated.hotbarSlot(4),
            swordMaterialHotbarSlot: calibrated.hotbarSlot(5),
            swordResultHUDSlot: calibrated.hudHotbarSlot(4),
            swordTemplateHotbarSlot: calibrated.hotbarSlot(9),
            trimBaseHotbarSlot: calibrated.hotbarSlot(6),
            trimResultHUDSlot: calibrated.hudHotbarSlot(5),
            trimTemplateHotbarSlot: calibrated.hotbarSlot(8)
        )
    }

    /// Run 47730912272: after the 13 Pro's iOS update the send arrow box moved from landscape
    /// y 478-538 to y 430-490 of 1170, so the old submit tap (y 508) landed on the keyboard and
    /// every command stayed unsent. The tap must sit inside both measured boxes, so a phone on
    /// either layout still sends. x stays on the box (2251-2346 plus its right border to 2351).
    func testChatSubmitTapLandsInsideTheOldAndNewSendArrowBoxes() {
        let submit = MinecraftStepExecutor.ChatCommandLayout.submit
        let y = submit.dy * 1170
        let x = submit.dx * 2532
        let boxes: [(name: String, top: CGFloat, bottom: CGFloat)] = [
            ("run 47426811017 (before the iOS update)", 478, 538),
            ("run 47730912272 (after the iOS update)", 430, 490)
        ]
        for box in boxes {
            XCTAssertGreaterThanOrEqual(y, box.top, "The submit tap is above the send box of \(box.name).")
            XCTAssertLessThanOrEqual(y, box.bottom, "The submit tap is below the send box of \(box.name).")
        }
        XCTAssertGreaterThanOrEqual(x, 2251)
        XCTAssertLessThanOrEqual(x, 2351)
    }

    func testCalibrationRequiredStepFailsWithAnExplicitCalibrationReason() {
        let executor = MinecraftStepExecutor()
        let step = MinecraftPhasedStep(
            id: "behavior:1",
            name: "Calibrate enchanting slot taps",
            action: .calibrationRequired("Enchanting screen slot taps are not calibrated.")
        )

        let result = executor.execute(step, in: XCUIApplication(), resolve: { $0 })

        XCTAssertFalse(result.succeeded)
        XCTAssertEqual(result.failureReason, "Enchanting screen slot taps are not calibrated.")
    }

    func testTypedJSONDecodingMapsLegacyActions() throws {
        let data = Data(#"""
        [
          {"name":"Tap", "action":"tap", "x":0.1, "y":0.2},
          {"name":"Optional tap", "action":"tapIfText", "x":0.5, "y":0.7, "text":"Using Add-Ons"},
          {"name":"Text row", "action":"tapTextRow", "x":0.9, "text":"Emerald Behavior"},
          {"name":"Drag", "action":"drag", "x":0.7, "y":0.85, "endX":0.7, "endY":0.25},
          {"name":"Key", "action":"keyText", "text":"emerald"},
          {"name":"Command", "action":"chatCommand", "text":"/tp @s 1 2 3"},
          {"name":"OCR", "action":"ocr", "text":"Crafting"},
          {"name":"Pixels", "action":"redstonePickaxeOutput"},
          {"name":"Layout-aware tab", "action":"tapUntilText", "x":0.5, "y":0.167, "fallbackX":0.5, "fallbackY":0.31, "text":"Redstone Behavior"}
        ]
        """#.utf8)

        let steps = try JSONDecoder().decode([MinecraftStep].self, from: data)

        XCTAssertEqual(steps[0].action, .tap(x: 0.1, y: 0.2))
        XCTAssertEqual(steps[1].action, .tapIfText(x: 0.5, y: 0.7, text: "Using Add-Ons"))
        XCTAssertEqual(steps[2].action, .tapTextRow(x: 0.9, text: "Emerald Behavior"))
        XCTAssertEqual(steps[3].action, .drag(x: 0.7, y: 0.85, endX: 0.7, endY: 0.25))
        XCTAssertEqual(steps[4].action, .keyboardText("emerald"))
        XCTAssertEqual(steps[5].action, .chatCommand("/tp @s 1 2 3"))
        XCTAssertEqual(steps[6].action, .assertText("Crafting"))
        XCTAssertEqual(steps[7].action, .assertPixels(.redstonePickaxeOutput))
        XCTAssertEqual(
            steps[8].action,
            .tapUntilText(x: 0.5, y: 0.167, fallbackX: 0.5, fallbackY: 0.31, text: "Redstone Behavior")
        )
    }

    func testOptionalTextTapOnlyTapsWhenExpectedTextIsVisible() {
        var tappedOffsets: [CGVector] = []
        var textIsVisible = false
        let executor = MinecraftStepExecutor(
            wait: { _ in },
            tap: { _, offset in tappedOffsets.append(offset) },
            recognizedText: { _, _ in textIsVisible }
        )
        let step = MinecraftPhasedStep(
            id: "config:1",
            name: "Accept modal",
            action: .tapIfText(x: 0.5, y: 0.703, text: "Using Add-Ons")
        )

        XCTAssertTrue(executor.execute(step, in: XCUIApplication(), resolve: { $0 }).succeeded)
        XCTAssertTrue(tappedOffsets.isEmpty)

        textIsVisible = true
        XCTAssertTrue(executor.execute(step, in: XCUIApplication(), resolve: { $0 }).succeeded)
        XCTAssertEqual(tappedOffsets, [CGVector(dx: 0.5, dy: 0.703)])
    }

    /// Run 46198036212 reused a "craftberry test" world left in survival. A zombie killed the
    /// player during the 45s world-load wait, the death screen covered the HUD, and all three
    /// chat-open taps missed, so the first staging command never ran.
    func testBlockingOverlayDismissRespawnsOnTheDeathScreen() {
        var tappedOffsets: [CGVector] = []
        let executor = MinecraftStepExecutor(
            wait: { _ in },
            tap: { _, offset in tappedOffsets.append(offset) },
            recognizedText: { expected, _ in expected == "You Died" }
        )

        executor.dismissBlockingOverlaysIfPresent(in: XCUIApplication())

        XCTAssertEqual(tappedOffsets.count, 1)
        XCTAssertEqual(tappedOffsets[0].dx, 0.50, accuracy: 0.001)
        XCTAssertEqual(tappedOffsets[0].dy, 0.68, accuracy: 0.001)
    }

    /// A healthy HUD must not be tapped: a stray tap here would hit the world or the chat button
    /// while no dialog is up.
    func testBlockingOverlayDismissLeavesAClearHudAlone() {
        var tappedOffsets: [CGVector] = []
        let executor = MinecraftStepExecutor(
            wait: { _ in },
            tap: { _, offset in tappedOffsets.append(offset) },
            recognizedText: { _, _ in false }
        )

        executor.dismissBlockingOverlaysIfPresent(in: XCUIApplication())

        XCTAssertTrue(tappedOffsets.isEmpty)
    }

    /// Overlay guards run before every chat command. They must take one screenshot each, not
    /// poll an absent overlay for seconds and spend hundreds of Vision calls per scenario.
    func testBlockingOverlayChecksReadOnceInsteadOfPolling() {
        var timeouts: [TimeInterval] = []
        let executor = MinecraftStepExecutor(
            wait: { _ in },
            recognizedText: { _, timeout in
                timeouts.append(timeout)
                return false
            }
        )

        executor.dismissBlockingOverlaysIfPresent(in: XCUIApplication())

        XCTAssertEqual(timeouts, [0, 0])
    }

    func testTextRowTapUsesTheRecognizedRowAndConfiguredButtonColumn() {
        var tappedOffsets: [CGVector] = []
        let executor = MinecraftStepExecutor(
            wait: { _ in },
            tap: { _, offset in tappedOffsets.append(offset) },
            recognizedTextCenter: { expected, _ in
                XCTAssertEqual(expected, "Emerald Behavior")
                return CGPoint(x: 0.54, y: 0.69)
            }
        )
        let step = MinecraftPhasedStep(
            id: "config:1",
            name: "Activate imported pack",
            action: .tapTextRow(x: 0.915, text: "Emerald Behavior")
        )

        let result = executor.execute(step, in: XCUIApplication(), resolve: { $0 })

        XCTAssertTrue(result.succeeded)
        XCTAssertEqual(tappedOffsets, [CGVector(dx: 0.915, dy: 0.69)])
    }

    func testTextRowRecognitionChoosesBottommostDuplicatePackName() throws {
        let candidates = [
            (text: "Redstone Behavior", boundingBox: CGRect(x: 0.4, y: 0.65, width: 0.3, height: 0.1)),
            (text: "Emerald Behavior", boundingBox: CGRect(x: 0.4, y: 0.45, width: 0.3, height: 0.1)),
            (text: "Redstone Behavior", boundingBox: CGRect(x: 0.4, y: 0.15, width: 0.3, height: 0.1))
        ]

        let selected = try XCTUnwrap(
            MinecraftOCRInspector.bottommostBoundingBox(matching: "Redstone Behavior", among: candidates)
        )

        XCTAssertEqual(1 - selected.midY, 0.8, accuracy: 0.001)
    }

    func testPreconfiguredWorldSelectionUsesTheFullGameModeQualifiedName() throws {
        let scenario = MinecraftE2EScenario.redstoneConsumableSet
        let creativeName = scenario.preconfiguredWorldName(for: .creative)
        let candidates = [
            (text: "Redstone (Creative)", boundingBox: CGRect(x: 0.1, y: 0.2, width: 0.8, height: 0.1)),
            (text: "Redstone (Survival)", boundingBox: CGRect(x: 0.1, y: 0.7, width: 0.8, height: 0.1))
        ]

        XCTAssertEqual(creativeName, "Redstone (Creative)")
        let selected = try XCTUnwrap(
            MinecraftOCRInspector.bottommostBoundingBox(matching: creativeName, among: candidates)
        )

        XCTAssertEqual(selected, candidates[0].boundingBox)
        XCTAssertNotEqual(creativeName, scenario.preconfiguredWorldName(for: .survival))
    }

    func testMalformedPayloadIsRejected() {
        let data = Data(#"{"name":"Broken tap","action":"tap","x":0.1}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(MinecraftStep.self, from: data))
    }

    func testDeviceConfigurationEndsAtCraftingTableBoundary() throws {
        let configuration = try loadConfiguration()

        XCTAssertEqual(configuration.steps.last?.name, "Confirm the crafting table interface is open")
        XCTAssertNil(configuration.steps.first { step in
            step.name.localizedCaseInsensitiveContains("emerald")
                || step.name.localizedCaseInsensitiveContains("redstone ingot")
                || step.name.localizedCaseInsensitiveContains("crafted sword")
        })
    }

    func testDeviceConfigurationClearsInventoryBeforeCrafting() throws {
        let configuration = try loadConfiguration()

        guard let clearIndex = configuration.steps.firstIndex(where: {
            $0.action == .chatCommand("/clear @s")
        }) else {
            return XCTFail("The device staging flow must clear the reused world's player inventory before crafting.")
        }
        let craftingTableIndex = try XCTUnwrap(configuration.steps.firstIndex {
            $0.name == "Open the crafting table directly in front of the player"
        })
        XCTAssertLessThan(clearIndex, craftingTableIndex)
    }

    /// The migration scenario asserts these values, so a fixture or prompt edit that
    /// leaves the config behind fails here on the Mac instead of on the phone.
    func testMigrationSliceNamesTheLegacyFixtureAndItsRevision() throws {
        let migration = try XCTUnwrap(try loadConfiguration().migration)

        XCTAssertEqual(migration.fixtureDisplayName, "Saved Cyan Sword")
        XCTAssertEqual(migration.fixtureSchemaVersion, 1)
        XCTAssertEqual(migration.revisedDisplayName, "Cyan Test Sword")
        XCTAssertEqual(migration.revisionPrompt, "Increase the sword's damage")
        XCTAssertEqual(migration.expectedBuildVersion, "1.0.1")
    }

    /// Run 46193972112 reused a world that had been left in survival: the crafting table showed the
    /// recipe book instead of the creative item list the placement steps are calibrated for, so the
    /// grid held a Redstone Torch recipe and the player was killed by a creeper before any output.
    func testDeviceConfigurationForcesCreativeModeBeforeCrafting() throws {
        let configuration = try loadConfiguration()

        guard let creativeIndex = configuration.steps.firstIndex(where: {
            $0.action == .chatCommand("/gamemode creative")
        }) else {
            return XCTFail("The device staging flow must switch the reused world to creative mode before crafting.")
        }
        let craftingTableIndex = try XCTUnwrap(configuration.steps.firstIndex {
            $0.name == "Open the crafting table directly in front of the player"
        })
        XCTAssertLessThan(creativeIndex, craftingTableIndex)
    }

    /// The Available tab shares the Behavior Packs tab strip with Active, so both taps use the same
    /// calibrated row. Run 46172761786 measured the strip at y 0.127...0.211 and the first pack row
    /// at y 0.244...0.385: the old y 0.376 tapped the active pack's row and never switched tabs.
    func testAvailableBehaviorPackTabRequiresAnActivateControl() throws {
        let configuration = try loadConfiguration()
        let step = try XCTUnwrap(configuration.steps.first { $0.name == "Open Available Behavior Packs" })

        XCTAssertEqual(
            step.action,
            .tapUntilText(x: 0.8, y: 0.19, fallbackX: 0.8, fallbackY: 0.31, text: "Activate")
        )
    }

    func testCalibratedLayoutKeepsCreativeResultColumnsAndNamedCraftingSlots() {
        let layout = MinecraftCalibratedLayout()

        XCTAssertEqual(layout.creativeResult(column: 1).x, 0.143, accuracy: 0.001)
        XCTAssertEqual(layout.creativeResult(column: 3).x, 0.253, accuracy: 0.001)
        XCTAssertEqual(layout.creativeResult(column: 4).x, 0.308, accuracy: 0.001)

        let expected: [(MinecraftCraftingSlot, CGFloat, CGFloat)] = [
            (.topLeft, 0.654, 0.160), (.topCenter, 0.709, 0.160), (.topRight, 0.764, 0.160),
            (.middleLeft, 0.654, 0.280), (.middleCenter, 0.709, 0.280), (.middleRight, 0.764, 0.280),
            (.bottomLeft, 0.654, 0.400), (.bottomCenter, 0.709, 0.400), (.bottomRight, 0.764, 0.400)
        ]
        for (slot, x, y) in expected {
            XCTAssertEqual(layout.craftingSlot(slot).x, x, accuracy: 0.001)
            XCTAssertEqual(layout.craftingSlot(slot).y, y, accuracy: 0.001)
        }
    }

    func testEmeraldPlanPreservesIngredientOrderAndFinalEquip() {
        let steps = MinecraftCraftingPlanCompiler().compile(MinecraftE2EScenario.emeraldSword.craftingPlan)
        let names = steps.map(\.name)

        XCTAssertLessThan(names.firstIndex(of: "Type emerald search")!, names.firstIndex(of: "Type stick search")!)
        assertTap(named: "Place emerald in top-center recipe slot", in: steps, x: 0.709, y: 0.160)
        assertTap(named: "Place emerald in middle-center recipe slot", in: steps, x: 0.709, y: 0.280)
        assertTap(named: "Place stick in bottom-center recipe slot", in: steps, x: 0.709, y: 0.400)
        XCTAssertLessThan(names.firstIndex(of: "Take Emerald Test Sword output")!, names.firstIndex(of: "Confirm crafted Emerald Test Sword")!)
        XCTAssertEqual(steps.last?.name, "Select crafted Emerald Test Sword in the HUD hotbar")
    }

    func testRedstonePlanResetsBetweenRecipesAndVerifiesPixelsBeforePickup() {
        let steps = MinecraftCraftingPlanCompiler().compile(MinecraftE2EScenario.redstoneToolSet.craftingPlan)
        let names = steps.map(\.name)

        assertTap(named: "Pick first redstone ingot stack", in: steps, x: 0.143, y: 0.25)
        assertTap(named: "Place redstone ingot in top-right recipe slot", in: steps, x: 0.764, y: 0.160)
        assertTap(named: "Place stick in bottom-center recipe slot", in: steps, x: 0.709, y: 0.400)

        let resetIndex = names.firstIndex(of: "Close crafting table to return recipe inputs")!
        XCTAssertEqual(names[resetIndex + 1], "Wait for leftover recipe inputs to return to inventory")
        XCTAssertEqual(names[resetIndex + 2], "Reopen crafting table for the next recipe")
        XCTAssertEqual(names[resetIndex + 4], "Confirm crafting table reopened for the next recipe")
        XCTAssertLessThan(
            names.firstIndex(of: "Clear redstone ingot search")!,
            names.firstIndex(of: "Type redstone ingot search")!
        )

        XCTAssertLessThan(
            names.firstIndex(of: "Confirm Redstone Pickaxe output is visible")!,
            names.firstIndex(of: "Take Redstone Pickaxe output")!
        )
        XCTAssertEqual(steps.last?.name, "Wait for the creative HUD")
    }

    func testArmorPlanVerifiesBootsPickupWithTapUntilPixels() {
        let steps = MinecraftCraftingPlanCompiler().compile(MinecraftE2EScenario.redstoneArmorSet.craftingPlan)
        let names = steps.map(\.name)

        let takeIndex = names.firstIndex(of: "Take Redstone Boots output")!
        let placeIndex = names.firstIndex(of: "Place Redstone Boots and confirm")!
        XCTAssertLessThan(takeIndex, placeIndex)
        guard case .tapUntilPixels(let x, let y, let fallbackX, let fallbackY, let expectation) = steps[placeIndex].action else {
            XCTFail("Expected tapUntilPixels step after the boots take")
            return
        }
        XCTAssertEqual(x, 0.555, accuracy: 0.001)
        XCTAssertEqual(y, 0.8701, accuracy: 0.001)
        XCTAssertEqual(fallbackX, 0.555, accuracy: 0.001)
        XCTAssertEqual(fallbackY, 0.8701, accuracy: 0.001)
        guard case .redCluster = expectation else {
            XCTFail("Expected redCluster pixel expectation for the boots")
            return
        }
        XCTAssertFalse(names.contains(where: { $0.contains("Confirm crafted Redstone Boots") }))
    }

    func testArmorPlanConfirmsEachIngredientPlacementWithPixels() {
        let steps = MinecraftCraftingPlanCompiler().compile(MinecraftE2EScenario.redstoneArmorSet.craftingPlan)
        let confirms = steps.filter { $0.name.hasPrefix("Confirm redstone ingot in") }

        XCTAssertEqual(confirms.count, 4)
        for step in confirms {
            guard case .tapUntilPixels = step.action else {
                XCTFail("Expected tapUntilPixels for \(step.name)")
                return
            }
        }
    }

    func testCommandKeyboardPlanningCoversLettersNumbersSymbolsSpacesAndDeadKeys() {
        let events = MinecraftCommandKeyboard().events(for: "/tp @s 100 80 95_~^")

        XCTAssertTrue(events.contains(.key("numbers")))
        XCTAssertTrue(events.contains(.key("/")))
        XCTAssertTrue(events.contains(.key("t")))
        XCTAssertTrue(events.contains(.key("p")))
        XCTAssertTrue(events.contains(.key("space")))
        XCTAssertTrue(events.contains(.key("@")))
        XCTAssertTrue(events.contains(.key("1")))
        XCTAssertTrue(events.contains(.coordinate(0.1435, 0.7165)))
        XCTAssertTrue(events.contains(.coordinate(0.376, 0.7165)))
        XCTAssertTrue(events.contains(.coordinate(0.6225, 0.630)))

        let tableEvents = MinecraftCommandKeyboard().events(for: "crafting_table")
        let underscoreIndex = tableEvents.firstIndex(of: .coordinate(0.1435, 0.7165))!
        XCTAssertEqual(tableEvents[underscoreIndex + 2], .key("letters"))
    }

    func testCommandKeyboardPlanningCoversBracketsAndEqualsOnSecondSymbolsPlane() {
        let events = MinecraftCommandKeyboard().events(for: "/kill @e[family=monster]")

        XCTAssertTrue(events.contains(.coordinate(0.1435, 0.630)), "Expected '[' on the #+= top row.")
        XCTAssertTrue(events.contains(.coordinate(0.2233, 0.630)), "Expected ']' on the #+= top row.")
        XCTAssertTrue(events.contains(.coordinate(0.8620, 0.630)), "Expected '=' on the #+= top row.")

        // Brackets must route through the symbols plane, not the numbers-plane key lookup.
        let bracketIndex = events.firstIndex(of: .coordinate(0.1435, 0.630))!
        XCTAssertTrue(events[..<bracketIndex].contains(.coordinate(0.1435, 0.8117)), "Reaching '[' must tap the #+= plane switch.")
    }

    func testCommandKeyboardPlanningTapsColonByCoordinateOnNumbersPlane() {
        let events = MinecraftCommandKeyboard().events(for: "craftberry:redstone")

        let colonIndex = events.firstIndex(of: .coordinate(0.30, 0.7165))!
        XCTAssertFalse(events.contains(.key(":")), "The accessibility key lookup dropped ':' on device.")
        XCTAssertTrue(events[..<colonIndex].contains(.key("numbers")))
        XCTAssertEqual(events[colonIndex + 2], .key("letters"))
    }

    func testCommandKeyboardReturnsFromSymbolsToNumbersViaPlaneToggleNotMoreKey() {
        // On the #+= plane the bottom-left "more" key is ABC (letters); only the shift-slot 123 key reaches numbers.
        let events = MinecraftCommandKeyboard().events(for: "r=5")
        let equalsIndex = events.firstIndex(of: .coordinate(0.8620, 0.630))!
        let afterEquals = Array(events[(equalsIndex + 1)...])
        XCTAssertFalse(afterEquals.contains(.key("numbers")), "'more' on the symbols plane switches to letters.")
        XCTAssertTrue(afterEquals.contains(.coordinate(0.1435, 0.8117)), "Expected the 123 key in the shift slot.")
    }

    func testPhasedStepsGetStableRunLocalIDsStartingAtOnePerPhase() {
        let steps = [
            MinecraftStep(name: "First", action: .wait(seconds: 1)),
            MinecraftStep(name: "Second", action: .swipeUp),
            MinecraftStep(name: "Third", action: .typeText("hi"))
        ]

        let configSteps = steps.phased(as: .config)
        let craftingSteps = steps.phased(as: .crafting)

        XCTAssertEqual(configSteps.map(\.id), ["config:1", "config:2", "config:3"])
        XCTAssertEqual(craftingSteps.map(\.id), ["crafting:1", "crafting:2", "crafting:3"])
        XCTAssertEqual(configSteps.map(\.name), steps.map(\.name))
        XCTAssertEqual(configSteps.map(\.action), steps.map(\.action))
    }

    func testStepResultCarriesFailureReasonOnlyWhenFailed() {
        let step = MinecraftPhasedStep(id: "config:1", name: "Tap something", action: .swipeUp)

        let success = MinecraftStepResult.success(step)
        XCTAssertTrue(success.succeeded)
        XCTAssertNil(success.failureReason)

        let failure = MinecraftStepResult.failure(step, reason: "did not land")
        XCTAssertFalse(failure.succeeded)
        XCTAssertEqual(failure.failureReason, "did not land")
    }

    func testExecutorRunsAWaitStepWithoutRequiringAnyAppInteraction() {
        let executor = MinecraftStepExecutor()
        let step = MinecraftPhasedStep(id: "config:1", name: "Brief wait", action: .wait(seconds: 0))

        let result = executor.execute(step, in: XCUIApplication(), resolve: { $0 })

        XCTAssertTrue(result.succeeded)
        XCTAssertEqual(result.step, step)
    }

    func testChatCommandRetriesOpeningChatBeforeTouchingTheCommandInput() {
        var tappedOffsets: [CGVector] = []
        var detectorCalls = 0
        var screenshots: [String] = []
        let executor = MinecraftStepExecutor(
            onIntermediateScreenshot: { screenshots.append($0) },
            wait: { _ in },
            tap: { _, offset in tappedOffsets.append(offset) },
            chatScreenDetector: { _ in
                detectorCalls += 1
                return false
            }
        )
        let step = MinecraftPhasedStep(id: "config:1", name: "Clear inventory", action: .chatCommand("/clear @s"))

        let result = executor.execute(step, in: XCUIApplication(), resolve: { $0 })

        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(result.failureReason?.contains("Chat and Commands") == true)
        XCTAssertEqual(detectorCalls, 3)
        XCTAssertEqual(tappedOffsets.count, 3)
        XCTAssertTrue(tappedOffsets.allSatisfy { $0.dx == 0.5 && $0.dy == 0.0325 })
        XCTAssertEqual(screenshots.count, 3)
        XCTAssertTrue(screenshots.allSatisfy { $0.contains("tapping the chat button") })
    }

    func testLayoutAwarePackTabTapUsesFallbackOnlyWhenExactPackTextIsAbsent() {
        var tappedOffsets: [CGVector] = []
        var recognitionAttempts = 0
        let executor = MinecraftStepExecutor(
            wait: { _ in },
            tap: { _, offset in tappedOffsets.append(offset) },
            recognizedText: { expected, _ in
                XCTAssertEqual(expected, "Redstone Behavior")
                recognitionAttempts += 1
                return recognitionAttempts == 2
            }
        )
        let step = MinecraftPhasedStep(
            id: "config:1",
            name: "Open Active Behavior Packs",
            action: .tapUntilText(x: 0.505, y: 0.167, fallbackX: 0.505, fallbackY: 0.31, text: "Redstone Behavior")
        )

        let result = executor.execute(step, in: XCUIApplication(), resolve: { $0 })

        XCTAssertTrue(result.succeeded)
        XCTAssertEqual(recognitionAttempts, 2)
        XCTAssertEqual(tappedOffsets.count, 2)
        XCTAssertEqual(tappedOffsets[0].dy, 0.167, accuracy: 0.001)
        XCTAssertEqual(tappedOffsets[1].dy, 0.31, accuracy: 0.001)
    }

    func testDebuggerConsoleRunCurrentStepExecutesOnceAndPreventsDuplicateExecution() {
        let console = makeDebuggerConsole()
        let step = MinecraftPhasedStep(id: "config:1", name: "Wait", action: .wait(seconds: 0))

        XCTAssertNil(console.beforeStep(step), "Nothing ran the step during the checkpoint, so the harness should be told to run it itself.")
        XCTAssertFalse(console.isCurrentStepExecuted)

        let first = console.runCurrentStep()
        XCTAssertEqual(first?.succeeded, true)
        XCTAssertTrue(console.isCurrentStepExecuted)

        XCTAssertNil(console.runCurrentStep(), "Running an already-executed step again must be a no-op.")
    }

    func testDebuggerConsoleSkipCurrentStepMarksExecutedWithoutRunningIt() {
        let console = makeDebuggerConsole()
        let step = MinecraftPhasedStep(id: "config:1", name: "Long wait", action: .wait(seconds: 999))
        _ = console.beforeStep(step)

        console.skipCurrentStep()

        XCTAssertTrue(console.isCurrentStepExecuted)
        XCTAssertEqual(console.lastResult?.succeeded, true)
        XCTAssertNil(console.runCurrentStep(), "A skipped step must not also run.")
    }

    func testDebuggerConsoleResetsExecutionStateForEachNewStep() {
        let console = makeDebuggerConsole()
        let first = MinecraftPhasedStep(id: "config:1", name: "First", action: .wait(seconds: 0))
        _ = console.beforeStep(first)
        console.skipCurrentStep()
        XCTAssertTrue(console.isCurrentStepExecuted)

        let second = MinecraftPhasedStep(id: "config:2", name: "Second", action: .wait(seconds: 0))
        XCTAssertNil(console.beforeStep(second), "A fresh step must not inherit the previous step's executed state.")
        XCTAssertEqual(console.currentStep?.id, second.id)
        XCTAssertFalse(console.isCurrentStepExecuted)
    }

    func testExecutorPressAndHoldPressesForTheRequestedDuration() {
        var presses: [(offset: CGVector, seconds: TimeInterval)] = []
        let executor = MinecraftStepExecutor(
            press: { _, offset, seconds in presses.append((offset, seconds)) }
        )
        let step = MinecraftPhasedStep(id: "behavior:1", name: "Eat the held food", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 6))

        let result = executor.execute(step, in: XCUIApplication(), resolve: { $0 })

        XCTAssertTrue(result.succeeded)
        XCTAssertEqual(presses.count, 1)
        XCTAssertEqual(presses.first?.offset.dx ?? -1, 0.5, accuracy: 0.001)
        XCTAssertEqual(presses.first?.offset.dy ?? -1, 0.4, accuracy: 0.001)
        XCTAssertEqual(presses.first?.seconds ?? -1, 6, accuracy: 0.001)
    }

    func testDebuggerConsoleAdHocWaitDoesNotAdvanceTheCurrentStep() {
        let console = makeDebuggerConsole()
        let step = MinecraftPhasedStep(id: "config:1", name: "Wait", action: .wait(seconds: 0))
        _ = console.beforeStep(step)

        console.wait(0)

        XCTAssertFalse(console.isCurrentStepExecuted, "An arbitrary console command must not mark the planned step as executed.")
        XCTAssertNotNil(console.runCurrentStep(), "The planned step must still be runnable after an ad hoc command.")
    }

    func testDebuggerConsolePressAndHoldRunsAdHocWithoutMarkingStepExecuted() {
        var presses: [(offset: CGVector, seconds: TimeInterval)] = []
        let console = MinecraftDebuggerConsole(
            app: XCUIApplication(),
            executor: MinecraftStepExecutor(press: { _, offset, seconds in presses.append((offset, seconds)) }),
            resolve: { $0 },
            onScreenshot: { "" }
        )
        let step = MinecraftPhasedStep(id: "behavior:1", name: "Eat", action: .wait(seconds: 0))
        _ = console.beforeStep(step)

        let result = console.pressAndHold(0.5, 0.4, 6)

        XCTAssertTrue(result.succeeded)
        XCTAssertEqual(presses.count, 1)
        XCTAssertFalse(console.isCurrentStepExecuted, "An ad hoc press-and-hold must not mark the planned step as executed.")
        XCTAssertNotNil(console.runCurrentStep(), "The planned step must still be runnable after an ad hoc command.")
    }

    private func makeDebuggerConsole() -> MinecraftDebuggerConsole {
        MinecraftDebuggerConsole(
            app: XCUIApplication(),
            executor: MinecraftStepExecutor(),
            resolve: { $0 },
            onScreenshot: { "" }
        )
    }

    private func makeTestSteps(count: Int) -> [MinecraftPhasedStep] {
        (1...count).map { i in
            let phase = i <= 3 ? "config" : "crafting"
            return MinecraftPhasedStep(id: "\(phase):\(i)", name: "Step \(i)", action: .wait(seconds: 0))
        }
    }

    private func makeController(
        steps: [MinecraftPhasedStep],
        failOnIds: Set<String> = [],
        screenshot: String? = "fake_base64",
        ocr: String? = "fake ocr"
    ) -> MinecraftCalibrationController {
        MinecraftCalibrationController(
            scenarioId: "--ui-testing-test",
            allSteps: steps,
            executePlanned: { step in
                if failOnIds.contains(step.id) || failOnIds.contains(step.name) {
                    return .failure(step, reason: "injected failure for \(step.id)")
                }
                return .success(step)
            },
            executeAdHoc: { action in
                let adHoc = MinecraftPhasedStep(id: "calibration:adhoc", name: "Ad hoc", action: action)
                if failOnIds.contains("adHoc") {
                    return .failure(adHoc, reason: "ad hoc failure")
                }
                return .success(adHoc)
            },
            screenshotBase64Provider: { screenshot },
            recognizedTextProvider: { ocr }
        )
    }

    // MARK: - Calibration protocol

    func testCalibrationProtocolCodingRoundTrips() throws {
        let request = MinecraftCalibrationRequest(command: "tap", target: "config:12", x: 0.5, y: 0.443, text: "hello", seconds: 1.5, ocr: true)
        let data = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(MinecraftCalibrationRequest.self, from: data)
        XCTAssertEqual(request, decoded)

        let response = MinecraftCalibrationResponse(
            success: true,
            scenario: "--ui-testing-emerald-sword",
            phase: "config",
            cursor: "config:3",
            completedCount: 2,
            totalCount: 10,
            currentStep: MinecraftCalibrationStepInfo(id: "config:3", name: "Tap", action: "tap(0.5, 0.443)"),
            nextStep: MinecraftCalibrationStepInfo(id: "config:4", name: "Wait", action: "wait(2.0)"),
            lastResult: MinecraftCalibrationResultInfo(stepId: "config:2", stepName: "Prev", succeeded: true),
            steps: [MinecraftCalibrationStepInfo(id: "config:1", name: "First", action: "wait(1.0)")],
            screenshotBase64: "abc123",
            recognizedText: "hello"
        )
        let rData = try JSONEncoder().encode(response)
        let rDecoded = try JSONDecoder().decode(MinecraftCalibrationResponse.self, from: rData)
        XCTAssertEqual(response, rDecoded)
    }

    func testCalibrationCursorAdvancementOnSuccess() {
        let steps = makeTestSteps(count: 4)
        let controller = makeController(steps: steps)

        XCTAssertEqual(controller.cursor, 0)
        XCTAssertEqual(controller.handle(MinecraftCalibrationRequest(command: "status")).cursor, "config:1")

        let first = controller.handle(MinecraftCalibrationRequest(command: "step"))
        XCTAssertTrue(first.success)
        XCTAssertEqual(controller.cursor, 1)
        XCTAssertEqual(first.cursor, "config:2")
        XCTAssertEqual(first.completedCount, 1)

        let second = controller.handle(MinecraftCalibrationRequest(command: "step"))
        XCTAssertTrue(second.success)
        XCTAssertEqual(controller.cursor, 2)
    }

    func testCalibrationFailureRetention() {
        let steps = makeTestSteps(count: 3)
        // Make second step fail
        let controller = makeController(steps: steps, failOnIds: ["config:2"])

        let first = controller.handle(MinecraftCalibrationRequest(command: "step"))
        XCTAssertTrue(first.success)
        XCTAssertEqual(controller.cursor, 1)

        let failed = controller.handle(MinecraftCalibrationRequest(command: "step"))
        XCTAssertFalse(failed.success)
        XCTAssertEqual(controller.cursor, 1, "Failed step must not advance cursor")
        XCTAssertEqual(failed.error, "injected failure for config:2")

        // Retry still fails and cursor stays
        let retry = controller.handle(MinecraftCalibrationRequest(command: "step"))
        XCTAssertFalse(retry.success)
        XCTAssertEqual(controller.cursor, 1)
    }

    func testCalibrationRunUntilStopsBeforeTarget() {
        let steps = makeTestSteps(count: 5)
        let controller = makeController(steps: steps)

        let result = controller.handle(MinecraftCalibrationRequest(command: "run_until", target: "crafting:4"))
        XCTAssertTrue(result.success)
        // Should run config:1, config:2, config:3 and stop before crafting:4 (index 3)
        XCTAssertEqual(controller.cursor, 3)
        XCTAssertEqual(result.cursor, "crafting:4")
    }

    func testCalibrationRunUntilStopsImmediatelyOnFailure() {
        let steps = makeTestSteps(count: 5)
        let controller = makeController(steps: steps, failOnIds: ["config:2"])

        let result = controller.handle(MinecraftCalibrationRequest(command: "run_until", target: "crafting:5"))
        XCTAssertFalse(result.success)
        // Ran config:1 successfully, then config:2 failed and stopped
        XCTAssertEqual(controller.cursor, 1)
        XCTAssertEqual(result.error, "injected failure for config:2")
    }

    func testCalibrationRunUntilByName() {
        let steps = makeTestSteps(count: 4)
        let controller = makeController(steps: steps)

        let result = controller.handle(MinecraftCalibrationRequest(command: "run_until", target: "Step 3"))
        XCTAssertTrue(result.success)
        XCTAssertEqual(controller.cursor, 2)
    }

    func testCalibrationArbitraryActionsNeverAdvanceCursor() {
        let steps = makeTestSteps(count: 3)
        let controller = makeController(steps: steps)
        let startCursor = controller.cursor

        let tap = controller.handle(MinecraftCalibrationRequest(command: "tap", x: 0.5, y: 0.443))
        XCTAssertTrue(tap.success)
        XCTAssertEqual(controller.cursor, startCursor)

        let drag = controller.handle(MinecraftCalibrationRequest(command: "drag", x: 0.1, y: 0.2, endX: 0.3, endY: 0.4))
        XCTAssertTrue(drag.success)
        XCTAssertEqual(controller.cursor, startCursor)

        let chat = controller.handle(MinecraftCalibrationRequest(command: "chat_command", text: "/tp @s 1 2 3"))
        XCTAssertTrue(chat.success)
        XCTAssertEqual(controller.cursor, startCursor)

        let kb = controller.handle(MinecraftCalibrationRequest(command: "keyboard_text", text: "emerald"))
        XCTAssertTrue(kb.success)
        XCTAssertEqual(controller.cursor, startCursor)

        let wait = controller.handle(MinecraftCalibrationRequest(command: "wait", seconds: 0.01))
        XCTAssertTrue(wait.success)
        XCTAssertEqual(controller.cursor, startCursor)
    }

    func testCalibrationPressAndHoldNeverAdvancesCursor() {
        let steps = makeTestSteps(count: 3)
        let controller = makeController(steps: steps)
        let startCursor = controller.cursor

        let hold = controller.handle(MinecraftCalibrationRequest(command: "press_and_hold", x: 0.5, y: 0.4, seconds: 6))
        XCTAssertTrue(hold.success)
        XCTAssertEqual(controller.cursor, startCursor)

        let kebab = controller.handle(MinecraftCalibrationRequest(command: "press-and-hold", x: 0.5, y: 0.4, seconds: 6))
        XCTAssertTrue(kebab.success)
        XCTAssertEqual(controller.cursor, startCursor)
    }

    func testCalibrationPressAndHoldRequiresCoordinatesAndDuration() {
        let controller = makeController(steps: makeTestSteps(count: 1))

        XCTAssertFalse(controller.handle(MinecraftCalibrationRequest(command: "press_and_hold", y: 0.4, seconds: 6)).success)
        XCTAssertFalse(controller.handle(MinecraftCalibrationRequest(command: "press_and_hold", x: 0.5, seconds: 6)).success)
        XCTAssertFalse(controller.handle(MinecraftCalibrationRequest(command: "press_and_hold", x: 0.5, y: 0.4)).success)
    }

    func testCalibrationMarkCompleteAdvancesWithoutExecuting() {
        let steps = makeTestSteps(count: 3)
        // Even if this step would fail, mark_complete should succeed and advance
        let controller = makeController(steps: steps, failOnIds: ["config:1"])

        let result = controller.handle(MinecraftCalibrationRequest(command: "mark_complete"))
        XCTAssertTrue(result.success)
        XCTAssertEqual(controller.cursor, 1)
        XCTAssertEqual(result.lastResult?.succeeded, true)
        XCTAssertEqual(result.cursor, "config:2")
    }

    func testCalibrationSelectStepMovesCursorOnly() {
        let steps = makeTestSteps(count: 5)
        let controller = makeController(steps: steps)

        // Advance two steps
        _ = controller.handle(MinecraftCalibrationRequest(command: "step"))
        _ = controller.handle(MinecraftCalibrationRequest(command: "step"))
        XCTAssertEqual(controller.cursor, 2)

        // Jump back
        let back = controller.handle(MinecraftCalibrationRequest(command: "select_step", target: "config:1"))
        XCTAssertTrue(back.success)
        XCTAssertEqual(controller.cursor, 0)
        XCTAssertEqual(back.cursor, "config:1")

        // Jump forward by name
        let forward = controller.handle(MinecraftCalibrationRequest(command: "select_step", target: "Step 5"))
        XCTAssertTrue(forward.success)
        XCTAssertEqual(controller.cursor, 4)
    }

    func testCalibrationSelectStepDoesNotRestoreUIState() {
        // Verifies explicit contract: select-step changes only cursor.
        let steps = makeTestSteps(count: 5)
        let controller = makeController(steps: steps)
        _ = controller.handle(MinecraftCalibrationRequest(command: "step"))
        let before = controller.cursor
        _ = controller.handle(MinecraftCalibrationRequest(command: "select_step", target: "crafting:4"))
        XCTAssertNotEqual(controller.cursor, before)
        // No execution should have happened; lastResult still reflects the earlier step
        XCTAssertEqual(controller.lastResult?.step.id, "config:1")
    }

    func testCalibrationReconnectSafeState() {
        // Controller state persists across multiple handle calls (simulating reconnects)
        let steps = makeTestSteps(count: 4)
        let controller = makeController(steps: steps)

        _ = controller.handle(MinecraftCalibrationRequest(command: "step"))
        _ = controller.handle(MinecraftCalibrationRequest(command: "tap", x: 0.1, y: 0.1))
        XCTAssertEqual(controller.cursor, 1, "Ad hoc tap must not change cursor")

        // New "connection" - same controller instance - sees updated cursor
        let status = controller.handle(MinecraftCalibrationRequest(command: "status"))
        XCTAssertEqual(status.cursor, "config:2")
        XCTAssertEqual(status.completedCount, 1)

        _ = controller.handle(MinecraftCalibrationRequest(command: "step"))
        XCTAssertEqual(controller.cursor, 2)
    }

    func testCalibrationMalformedJSONAndUnknownCommandReturnError() {
        // Malformed handling is server-level, but controller also returns error for unknown command
        let steps = makeTestSteps(count: 2)
        let controller = makeController(steps: steps)

        let unknown = controller.handle(MinecraftCalibrationRequest(command: "bogus"))
        XCTAssertFalse(unknown.success)
        XCTAssertNotNil(unknown.error)

        let missingTarget = controller.handle(MinecraftCalibrationRequest(command: "run_until"))
        XCTAssertFalse(missingTarget.success)

        let unknownStep = controller.handle(MinecraftCalibrationRequest(command: "select_step", target: "does-not-exist"))
        XCTAssertFalse(unknownStep.success)
    }

    func testCalibrationListStepsReturnsAllPhasedIds() {
        let steps = makeTestSteps(count: 5)
        let controller = makeController(steps: steps)
        let resp = controller.handle(MinecraftCalibrationRequest(command: "list_steps"))
        XCTAssertTrue(resp.success)
        XCTAssertEqual(resp.steps?.count, 5)
        XCTAssertEqual(resp.steps?.first?.id, "config:1")
        XCTAssertEqual(resp.steps?.last?.id, "crafting:5")
    }

    func testPixelExpectationMatchesSyntheticPositiveAndNegativeImages() throws {
        let inspector = MinecraftPixelInspector()
        let expectation = MinecraftPixelExpectation.redCluster(xRange: 0.2...0.3, yRange: 0.2...0.3, minimumCount: 4)

        XCTAssertTrue(inspector.matches(expectation, in: try syntheticImage(redCluster: true)))
        XCTAssertFalse(inspector.matches(expectation, in: try syntheticImage(redCluster: false)))
    }

    /// Run 46425512285's effect scene lights the pack's own red (220,58,58) down to (137,36,36) —
    /// three below the absolute 140 gate the sampler used to apply — so a screen that was 57% that
    /// red scored zero. Colour dominance must not depend on the room's light level.
    func testRedClusterCountsDarkRedThatTheOldBrightnessGateMissed() throws {
        let inspector = MinecraftPixelInspector()
        let expectation = MinecraftPixelExpectation.redCluster(xRange: 0.2...0.3, yRange: 0.2...0.3, minimumCount: 4)
        let dimRed = try syntheticImage(
            width: 20,
            height: 20,
            redRect: CGRect(x: 13, y: 4, width: 3, height: 3),
            rectColor: (137, 36, 36)
        )

        XCTAssertTrue(inspector.matches(expectation, in: dimRed))
        XCTAssertFalse(inspector.matches(expectation, in: try syntheticImage(redCluster: false)))
    }

    /// A live sample must read the rectangle the step reports, in the landscape view the taps use.
    /// Run 46425512285's baseline frame reads 918 red pixels in that view against 17,913 transposed,
    /// so the sampler is pinned to the calibrated turn rather than to the buffer's own tag.
    func testLivePixelSamplerReadsTheCalibratedLandscapeRectangle() throws {
        let inspector = MinecraftPixelInspector()
        let expectation = MinecraftPixelExpectation.redCluster(xRange: 0.2...0.3, yRange: 0.2...0.3, minimumCount: 4)
        // The region's centre is landscape (0.25, 0.25) of an 80x40 view; in a 40x80 portrait buffer
        // the counter-clockwise turn puts that point at (30, 20).
        let portraitBuffer = try syntheticImage(
            width: 40,
            height: 80,
            redRect: CGRect(x: 28, y: 18, width: 4, height: 4)
        )

        XCTAssertEqual(inspector.count(expectation, inPortraitBuffer: portraitBuffer), 16)
        XCTAssertNil(inspector.count(expectation, inPortraitBuffer: portraitBuffer, orientation: .up))
    }

    /// Run 47455327128 lost its splash burst on sample 7: each sample built a new CIContext and
    /// CoreImage then got no buffer to render into. Every turn must share one render context, and
    /// a burst's worth of back-to-back samples must keep reading the same count.
    func testPixelSamplerSharesOneRenderContextAcrossBurstSamples() throws {
        XCTAssertTrue(MinecraftPixelInspector.renderContext === MinecraftPixelInspector.renderContext)
        let inspector = MinecraftPixelInspector()
        let expectation = MinecraftPixelExpectation.redCluster(xRange: 0.2...0.3, yRange: 0.2...0.3, minimumCount: 4)
        let portraitBuffer = try syntheticImage(width: 40, height: 80, redRect: CGRect(x: 28, y: 18, width: 4, height: 4))
        let counts = (0..<20).map { _ in inspector.count(expectation, inPortraitBuffer: portraitBuffer) }
        XCTAssertEqual(counts, Array(repeating: 16, count: 20))
    }

    func testPixelBurstNeedsARiseAboveNoiseAndAFallBack() {
        // A quiet rectangle: 150 pixels of margin.
        XCTAssertEqual(MinecraftPixelBurst.requiredPeak(baselineMax: 0, minimumIncrease: 150), 150)
        // A busy rectangle: the margin scales with its own noise, so one stray particle cannot pass it.
        XCTAssertEqual(MinecraftPixelBurst.requiredPeak(baselineMax: 1000, minimumIncrease: 150), 1500)

        XCTAssertEqual(
            MinecraftPixelBurst.evaluate(samples: [98, 104, 101, 99], baselineMax: 100, minimumIncrease: 150),
            .neverRose(baselineMax: 100, peak: 104, needed: 250)
        )
        XCTAssertEqual(
            MinecraftPixelBurst.evaluate(samples: [100, 900, 1200, 400, 110], baselineMax: 100, minimumIncrease: 150),
            .passed
        )
        XCTAssertEqual(
            MinecraftPixelBurst.evaluate(samples: [100, 4000, 4100, 4050], baselineMax: 100, minimumIncrease: 150),
            .neverFell(baselineMax: 100, tail: 4050, ceiling: 175)
        )
    }

    func testRedAbsentExpectationInvertsSyntheticImages() throws {
        let inspector = MinecraftPixelInspector()
        let expectation = MinecraftPixelExpectation.redAbsent(xRange: 0.2...0.3, yRange: 0.2...0.3, maximumCount: 2)

        XCTAssertFalse(inspector.matches(expectation, in: try syntheticImage(redCluster: true)))
        XCTAssertTrue(inspector.matches(expectation, in: try syntheticImage(redCluster: false)))
    }

    func testItemContrastExpectationsRecognizeItemAndEmptySlot() throws {
        let inspector = MinecraftPixelInspector()
        let item = MinecraftPixelExpectation.itemContrastCluster(
            xRange: 0.2...0.3,
            yRange: 0.2...0.3,
            minimumCount: 4
        )
        let empty = MinecraftPixelExpectation.itemContrastAbsent(
            xRange: 0.2...0.3,
            yRange: 0.2...0.3,
            maximumCount: 2
        )
        let brightItem = try syntheticImage(
            width: 20,
            height: 20,
            brightRect: CGRect(x: 13, y: 4, width: 3, height: 3)
        )
        let emptySlot = try syntheticImage(width: 20, height: 20)

        XCTAssertTrue(inspector.matches(item, in: brightItem))
        XCTAssertFalse(inspector.matches(item, in: emptySlot))
        XCTAssertFalse(inspector.matches(empty, in: brightItem))
        XCTAssertTrue(inspector.matches(empty, in: emptySlot))
    }

    func testBrownClusterPixelExpectationMatchesSyntheticImages() throws {
        let inspector = MinecraftPixelInspector()
        let expectation = MinecraftPixelExpectation.brownCluster(xRange: 0.2...0.3, yRange: 0.2...0.3, minimumCount: 4)

        XCTAssertTrue(inspector.matches(expectation, in: try syntheticImage(brownCluster: true)))
        XCTAssertFalse(inspector.matches(expectation, in: try syntheticImage(brownCluster: false)))
    }

    func testBrownAbsentExpectationInvertsSyntheticImages() throws {
        let inspector = MinecraftPixelInspector()
        let expectation = MinecraftPixelExpectation.brownAbsent(xRange: 0.2...0.3, yRange: 0.2...0.3, maximumCount: 2)

        XCTAssertFalse(inspector.matches(expectation, in: try syntheticImage(brownCluster: true)))
        XCTAssertTrue(inspector.matches(expectation, in: try syntheticImage(brownCluster: false)))
    }

    func testBrownClusterIgnoresPureRedClusters() throws {
        // Health hearts are pure red; they must not read as hunger drumsticks.
        let inspector = MinecraftPixelInspector()
        let expectation = MinecraftPixelExpectation.brownCluster(xRange: 0.2...0.3, yRange: 0.2...0.3, minimumCount: 4)

        XCTAssertFalse(inspector.matches(expectation, in: try syntheticImage(redCluster: true)))
    }

    func testRedstonePickaxePixelExpectationMatchesOutputCluster() throws {
        let inspector = MinecraftPixelInspector()
        let image = try syntheticImage(
            width: 100,
            height: 100,
            redRect: CGRect(x: 23, y: 67, width: 11, height: 6)
        )

        XCTAssertTrue(inspector.matches(.redstonePickaxeOutput, in: image))
    }

    private func assertTap(named name: String, in steps: [MinecraftStep], x: CGFloat, y: CGFloat) {
        guard case .tap(let actualX, let actualY) = steps.first(where: { $0.name == name })?.action else {
            XCTFail("Expected tap step named \(name)")
            return
        }
        XCTAssertEqual(actualX, x, accuracy: 0.001)
        XCTAssertEqual(actualY, y, accuracy: 0.001)
    }

    private func loadConfiguration() throws -> MinecraftE2EConfiguration {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "MinecraftDeviceE2EConfig", withExtension: "json"))
        return try JSONDecoder().decode(MinecraftE2EConfiguration.self, from: Data(contentsOf: url))
    }

    // MARK: - Reusable world title matching

    func testWorldReusePrefersTheExactTitleOverANearMissListedFirst() {
        // Run 46339932577's world list: the leftover world was listed above the exact one.
        let page = """
        PLAY
        Worlds
        Create new world
        Craftberry Brewing E2E
        craftberry test
        11/28/26
        """

        XCTAssertEqual(MinecraftWorldTitleMatcher.decide(pages: [page]), .reuse)
        XCTAssertTrue(MinecraftWorldTitleMatcher.hasExactMatch(in: page))
        XCTAssertEqual(MinecraftWorldTitleMatcher.nearMisses(in: page), ["craftberry brewing e2e"])
    }

    func testWorldReuseRefusesToOpenALeftoverWorldWhenTheExactTitleIsAbsent() {
        let page = "PLAY\nWorlds\nCraftberry Brewing E2E\nCraftberry Brewing E2E"

        XCTAssertEqual(
            MinecraftWorldTitleMatcher.decide(pages: [page]),
            .unexpectedTitles(expected: "craftberry test", found: ["craftberry brewing e2e"]),
            "A look-alike world must be reported, never opened."
        )
    }

    func testWorldReuseCreatesWhenNoCraftberryWorldIsListed() {
        XCTAssertEqual(MinecraftWorldTitleMatcher.decide(pages: ["PLAY\nWorlds\nAzure (Survival)"]), .create)
        XCTAssertEqual(MinecraftWorldTitleMatcher.decide(pages: ["", "PLAY\nWorlds"]), .create)
        XCTAssertEqual(MinecraftWorldTitleMatcher.nearMisses(in: "PLAY\nWorlds"), [])
    }

    func testExactWorldTitleMatchIgnoresCaseAndSpacingOnly() {
        XCTAssertTrue(MinecraftWorldTitleMatcher.hasExactMatch(in: "Craftberry   TEST"))
        XCTAssertTrue(MinecraftWorldTitleMatcher.hasExactMatch(in: "  craftberry test  "))
        XCTAssertFalse(MinecraftWorldTitleMatcher.hasExactMatch(in: "craftberry test two"))
        XCTAssertFalse(MinecraftWorldTitleMatcher.hasExactMatch(in: "craftberry brewing e2e"))
    }

    // MARK: - World list tile selection

    /// The calibrated edit tap from MinecraftDeviceE2EConfig.json: it opens the first column's tile.
    private let calibratedEditTap = CGPoint(x: 0.3125, y: 0.724)

    /// A buffer-frame line for a title spanning `[left, left + width]` in interface x, as run
    /// 46379268015's world list recorded it (titles left-aligned at 0.070 / 0.370 / 0.669).
    private func bufferTitle(_ title: String, left: CGFloat, width: CGFloat = 0.2) -> MinecraftBufferLine {
        MinecraftBufferLine(
            text: title,
            minX: 0.242,
            maxX: 0.258,
            minY: 1 - (left + width),
            maxY: 1 - left
        )
    }

    /// Asserts the selection picked `title` at `tapX`, within one screen pixel of the measured tile.
    private func assertSelectedTile(
        _ selection: MinecraftWorldTileSelection,
        title expectedTitle: String,
        tapX expectedX: CGFloat,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard case .tile(let tile) = selection else {
            return XCTFail("\(message) — got \(selection)", file: file, line: line)
        }
        XCTAssertEqual(tile.title, expectedTitle, message, file: file, line: line)
        XCTAssertEqual(tile.editTapPoint.x, expectedX, accuracy: 0.001, message, file: file, line: line)
        XCTAssertEqual(tile.editTapPoint.y, 0.724, accuracy: 0.0001, message, file: file, line: line)
    }

    /// The same tile as a 180°-rotated capture would record it.
    private func flippedBufferTitle(_ title: String, left: CGFloat, width: CGFloat = 0.2) -> MinecraftBufferLine {
        MinecraftBufferLine(
            text: title,
            minX: 0.742,
            maxX: 0.758,
            minY: left,
            maxY: left + width
        )
    }

    func testWorldTileSelectionFindsTheTargetInTheFirstColumn() {
        let lines = [
            bufferTitle("craftberry test", left: 0.070),
            bufferTitle("Azure (Survival)", left: 0.370)
        ]

        assertSelectedTile(
            MinecraftWorldTitleMatcher.selectWorldTile(from: lines, calibratedEditTap: calibratedEditTap),
            title: "craftberry test",
            tapX: 0.070 + MinecraftWorldTitleMatcher.editButtonOffsetX,
            "A first-column target is tapped at the calibrated tile's own x."
        )
    }

    func testWorldTileSelectionFindsTheTargetInTheThirdColumn() {
        let lines = [
            bufferTitle("Crimson Dunes (Creative)", left: 0.070),
            bufferTitle("Azure (Survival)", left: 0.370),
            bufferTitle("craftberry test", left: 0.669)
        ]

        assertSelectedTile(
            MinecraftWorldTitleMatcher.selectWorldTile(from: lines, calibratedEditTap: calibratedEditTap),
            title: "craftberry test",
            tapX: 0.669 + MinecraftWorldTitleMatcher.editButtonOffsetX,
            "The third tile is tapped at its own measured x, not the calibrated first-column x."
        )
    }

    func testWorldTileSelectionSkipsALookAlikeListedFirst() {
        let lines = [
            bufferTitle("Craftberry Brewing E2E", left: 0.070),
            bufferTitle("craftberry test", left: 0.370)
        ]

        assertSelectedTile(
            MinecraftWorldTitleMatcher.selectWorldTile(from: lines, calibratedEditTap: calibratedEditTap),
            title: "craftberry test",
            tapX: 0.370 + MinecraftWorldTitleMatcher.editButtonOffsetX,
            "A look-alike listed first must never be chosen."
        )
    }

    func testWorldTileSelectionNamesEveryTitleWhenTheTargetIsAbsent() {
        let lines = [
            bufferTitle("Craftberry Brewing E2E", left: 0.070),
            bufferTitle("Azure (Survival)", left: 0.370),
            bufferTitle("Crimson Dunes (Creativ..", left: 0.669)
        ]

        XCTAssertEqual(
            MinecraftWorldTitleMatcher.selectWorldTile(from: lines, calibratedEditTap: calibratedEditTap),
            .missing(
                expected: "craftberry test",
                found: ["Craftberry Brewing E2E", "Azure (Survival)", "Crimson Dunes (Creativ.."]
            )
        )
    }

    func testWorldTileSelectionFollowsAReorderedList() {
        // The list re-sorts by last played, so the same tile can move between two reads.
        let targetFirst = [
            bufferTitle("craftberry test", left: 0.070),
            bufferTitle("Crimson Dunes (Creative)", left: 0.370)
        ]
        let targetSecond = [
            bufferTitle("Crimson Dunes (Creative)", left: 0.070),
            bufferTitle("craftberry test", left: 0.370)
        ]

        assertSelectedTile(
            MinecraftWorldTitleMatcher.selectWorldTile(from: targetFirst, calibratedEditTap: calibratedEditTap),
            title: "craftberry test",
            tapX: 0.070 + MinecraftWorldTitleMatcher.editButtonOffsetX,
            "The first read taps the target's first-column x."
        )
        assertSelectedTile(
            MinecraftWorldTitleMatcher.selectWorldTile(from: targetSecond, calibratedEditTap: calibratedEditTap),
            title: "craftberry test",
            tapX: 0.370 + MinecraftWorldTitleMatcher.editButtonOffsetX,
            "The tap follows the target's own position in the latest read."
        )
    }

    func testWorldTileSelectionHandlesA180DegreeBufferCapture() {
        let lines = [
            flippedBufferTitle("Crimson Dunes (Creative)", left: 0.072),
            flippedBufferTitle("Azure (Survival)", left: 0.372),
            flippedBufferTitle("craftberry test", left: 0.671)
        ]

        assertSelectedTile(
            MinecraftWorldTitleMatcher.selectWorldTile(from: lines, calibratedEditTap: calibratedEditTap),
            title: "craftberry test",
            tapX: 0.671 + MinecraftWorldTitleMatcher.editButtonOffsetX,
            "A flipped capture still selects the tile by title, at its own x."
        )
    }

    func testWorldListTitlesIgnoreTheScreensOwnLabels() {
        // The exact lines run 46379268015's world-list screenshot produced in the buffer frame.
        let lines = [
            "PLAY", "Worlds (107", "Realms", "Servers", "Create new world",
            "Creative", "Crimson Dunes (Creativ...", "11/29/26",
            "Survival", "Azure (Survival)", "11/28/26",
            "Creative", "craftberry test", "11/23/26"
        ].map { text in
            MinecraftBufferLine(text: text, minX: 0.242, maxX: 0.258, minY: 0.7, maxY: 0.9)
        }

        XCTAssertEqual(
            MinecraftWorldTitleMatcher.worldListReading(from: lines, calibratedEditTap: calibratedEditTap).titles,
            ["Crimson Dunes (Creativ...", "Azure (Survival)", "craftberry test"]
        )
    }

    // MARK: - Edit World title verification

    func testOpenedWorldIsVerifiedByTheWorldNameField() {
        // Run 46379268015's Edit World screen: the calibrated first-row tap opened a leftover world.
        let reading = MinecraftEditWorldScreenReading(
            lines: ["EDIT WORLD", "World name", "Crimson Dunes (Creative)", "Game mode", "Creative"],
            worldNames: ["Crimson Dunes (Creative)"]
        )

        XCTAssertEqual(
            MinecraftWorldTitleMatcher.openedWorldVerdict(reading),
            .other(expected: "craftberry test", found: ["Crimson Dunes (Creative)"]),
            "The refusal must name both titles."
        )
    }

    func testOpenedWorldAcceptsTheExpectedTitleFromTheNameField() {
        let reading = MinecraftEditWorldScreenReading(
            lines: ["EDIT WORLD", "World name", "Craftberry   TEST"],
            worldNames: ["Craftberry   TEST"]
        )

        XCTAssertEqual(MinecraftWorldTitleMatcher.openedWorldVerdict(reading), .expected)
    }

    func testOpenedWorldAcceptsTheExpectedTitleAnywhereOnTheSettingsScreen() {
        // The field read can fail on one rotation while the title itself is still readable.
        let reading = MinecraftEditWorldScreenReading(
            lines: ["EDIT WORLD", "Game mode", "craftberry test", "Creative"],
            worldNames: []
        )

        XCTAssertEqual(MinecraftWorldTitleMatcher.openedWorldVerdict(reading), .expected)
    }

    func testOpenedWorldRefusesALookAlikeNameInTheField() {
        let reading = MinecraftEditWorldScreenReading(
            lines: ["World name", "Craftberry Brewing E2E"],
            worldNames: ["Craftberry Brewing E2E"]
        )

        XCTAssertEqual(
            MinecraftWorldTitleMatcher.openedWorldVerdict(reading),
            .other(expected: "craftberry test", found: ["Craftberry Brewing E2E"]),
            "A look-alike world name must still be refused and named."
        )
    }

    func testUnreadableWorldNameFieldIsReportedWithoutAName() {
        let reading = MinecraftEditWorldScreenReading(lines: ["EDIT WORLD", "General"], worldNames: [])

        XCTAssertEqual(
            MinecraftWorldTitleMatcher.openedWorldVerdict(reading),
            .other(expected: "craftberry test", found: [])
        )
    }

    func testWorldNameFieldValueIsTheLineAfterItsLabel() {
        XCTAssertEqual(
            MinecraftWorldTitleMatcher.worldNameFieldValue(
                in: ["EDIT WORLD", "World name", "Crimson Dunes (Creative)", "Game mode"]
            ),
            "Crimson Dunes (Creative)"
        )
        XCTAssertEqual(
            MinecraftWorldTitleMatcher.worldNameFieldValue(
                in: ["EDIT WORLD", "WORLD   NAME", "craftberry test"]
            ),
            "craftberry test"
        )
        XCTAssertNil(MinecraftWorldTitleMatcher.worldNameFieldValue(in: ["EDIT WORLD", "Game mode"]))
        XCTAssertNil(MinecraftWorldTitleMatcher.worldNameFieldValue(in: ["World name"]))
        XCTAssertNil(MinecraftWorldTitleMatcher.worldNameFieldValue(in: ["World name", "   "]))
    }

    // MARK: - First-run welcome dialog timing

    func testWelcomeDialogWatchCatchesADialogThatAppearsAfterTheOldTwoSecondWindow() {
        // The old check was an 8s sleep plus a 2s wait, and run 46339510291 saw the dialog at ~13s.
        var elapsed: TimeInterval = 0
        var reads = 0
        let observation = MinecraftWelcomeDialogWatch.await(
            timeout: 22,
            pollInterval: 1,
            now: { elapsed },
            sleep: { elapsed += $0 },
            readScreen: {
                defer { reads += 1 }
                return reads < 13 ? "" : "Welcome to Minecraft!\nSign in\nMaybe later"
            }
        )

        XCTAssertEqual(observation, .welcomeDialog)
        XCTAssertGreaterThan(elapsed, 2, "A 2s window misses a dialog that appears this late.")
        XCTAssertLessThan(elapsed, 22, "The dialog must be picked up before the whole window passes.")
    }

    func testWelcomeDialogWatchReturnsAtOnceWhenTheWorldListIsUp() {
        // Passing runs have no dialog: the wait must cost one screen read, not the whole window.
        var elapsed: TimeInterval = 0
        var reads = 0
        let observation = MinecraftWelcomeDialogWatch.await(
            timeout: 22,
            pollInterval: 1,
            now: { elapsed },
            sleep: { elapsed += $0 },
            readScreen: {
                reads += 1
                return "PLAY\nWorlds\nCreate new world\ncraftberry test"
            }
        )

        XCTAssertEqual(observation, .worldList)
        XCTAssertEqual(reads, 1)
        XCTAssertEqual(elapsed, 0)
    }

    func testWelcomeDialogWatchSpendsTheWholeWindowOnlyOnAnUnclearScreen() {
        var elapsed: TimeInterval = 0
        let observation = MinecraftWelcomeDialogWatch.await(
            timeout: 22,
            pollInterval: 1,
            now: { elapsed },
            sleep: { elapsed += $0 },
            readScreen: { "PLAY\nLoading" }
        )

        XCTAssertEqual(observation, .unclear)
        XCTAssertGreaterThanOrEqual(elapsed, 22)
    }

    private func syntheticImage(redCluster: Bool) throws -> CGImage {
        // The blob sits where a .left (90° CCW) normalization moves it into
        // the 0.2...0.3 expectation window, mirroring a portrait device
        // buffer holding landscape content.
        try syntheticImage(
            width: 20,
            height: 20,
            redRect: redCluster ? CGRect(x: 13, y: 4, width: 3, height: 3) : nil
        )
    }

    private func syntheticImage(brownCluster: Bool) throws -> CGImage {
        try syntheticImage(
            width: 20,
            height: 20,
            redRect: brownCluster ? CGRect(x: 13, y: 4, width: 3, height: 3) : nil,
            rectColor: (170, 95, 35)
        )
    }

    private func syntheticImage(
        width: Int,
        height: Int,
        redRect: CGRect? = nil,
        brightRect: CGRect? = nil,
        rectColor: (UInt8, UInt8, UInt8) = (255, 20, 20)
    ) throws -> CGImage {
        var bytes = Array(repeating: UInt8(0), count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let offset = ((y * width) + x) * 4
                if redRect?.contains(CGPoint(x: x, y: y)) == true {
                    bytes[offset] = rectColor.0
                    bytes[offset + 1] = rectColor.1
                    bytes[offset + 2] = rectColor.2
                } else if brightRect?.contains(CGPoint(x: x, y: y)) == true {
                    bytes[offset] = 240
                    bytes[offset + 1] = 240
                    bytes[offset + 2] = 240
                } else {
                    bytes[offset] = 128
                    bytes[offset + 1] = 128
                    bytes[offset + 2] = 128
                }
                bytes[offset + 3] = 255
            }
        }
        let provider = try XCTUnwrap(CGDataProvider(data: Data(bytes) as CFData))
        return try XCTUnwrap(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
    }
}
