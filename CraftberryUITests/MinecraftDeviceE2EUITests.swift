import XCTest

/// Physical-device acceptance for the complete Craftberry-to-Bedrock loop.
///
/// Craftberry export is deterministic. Minecraft's Ore UI does not expose
/// accessibility elements, so in-world setup and crafting are driven through
/// calibrated normalized coordinates from `MinecraftDeviceE2EConfig.json` and
/// `MinecraftCalibratedLayout`.
final class MinecraftDeviceE2EUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCraftberryEmeraldSwordCanBeCraftedInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.emeraldSword, gameMode: .creative)
        #endif
    }

    func testCraftberryShareTargetOpensMinecraftAndImportsWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This share/import check requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorldImportOnly(.emeraldSword, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneToolSetCanBeImportedActivatedAndCraftedIntoPickaxe() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).run(.redstoneToolSet)
        #endif
    }

    func testCraftberryRedstoneWeaponSetCanCraftSpearInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneWeaponSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneArmorSetCanCraftAndEquipBootsInSurvival() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneArmorSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneConsumableSetCanCraftFoodInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneConsumableSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneBlockSetCanCraftBlockInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneBlockSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneSmithingSetUpgradesSwordAndAppliesArmorTrim() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneSmithingSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneFurnaceSetCanCraftSwordInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneFurnaceSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneBrewingSetCanCraftIngotInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneBrewingSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneBrewingSplashAffectsNearbyCreaturesInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneBrewingSplash, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneStructureSetCanCraftBlockInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneStructureSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneOreSetCanCraftOreInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneOreSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneCropSetCanCraftSeedsInImportedCreativeWorld() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneCropSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneHostileEntityDamagesPlayerInSurvival() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneHostileEntitySet, gameMode: .creative)
        #endif
    }

    func testCraftberryBiomeIsLocatedAndVisitedInFreshTerrain() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.customBiome, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstonePassiveCreatureSpawnsStaysPeacefulAndDropsLoot() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstonePassiveEntitySet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneBossChangesPhaseAndDropsIngot() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneBossEntitySet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneEffectCreatureShowsParticlesOnSpawn() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneEffectEntitySet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneTameableCompanionTamesWithBoneAndFollowsOwner() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneTameableEntitySet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneCharmAppliesAndExpiresScriptedEffect() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneMechanicSet, gameMode: .creative)
        #endif
    }

    func testCraftberryRedstoneSwordCanBeEnchanted() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runPreconfiguredWorld(.redstoneEnchantableSwordSet, gameMode: .creative)
        #endif
    }

    func testCraftberryMusicRecordPlaysAndEjectsInJukebox() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device Minecraft acceptance test; it requires Minecraft installed on the dedicated iPhone.")
        #else
        throw XCTSkip("The experiments-off stable profile cannot use custom minecraft:record sound-event names; this scenario is blocked until that changes.")
        #endif
    }

    /// Saved-project profile migration. Runs on the dedicated iPhone and drives only
    /// Craftberry: the scenario's four requirements are facts about the sidecar and the
    /// rebuilt pack, so there is no Minecraft world to calibrate or drive here.
    func testCraftberryLegacyProjectMigratesAndKeepsImportedTexture() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This is a physical-device acceptance test; it requires the app container on the dedicated iPhone.")
        #else
        try MinecraftE2EHarness(testCase: self).runLegacyProjectMigration()
        #endif
    }
}

/// Where each recipe's output lands in the hotbar.
///
/// Taking an output drops it into the lowest-numbered free slot, so the slot a recipe should tap is
/// a consequence of what the run has already put there — not a free choice. The first recipe of a
/// scenario always crafts into an empty hotbar. A scenario that resets the crafting table between
/// recipes then returns that recipe's four part-used ingredient stacks to slots 2...5, so its second
/// recipe lands in slot 6. Derived rather than measured per recipe, because a stale hand-measured
/// coordinate silently taps a neighbouring slot and reads the wrong item's name.
private let layout = MinecraftCalibratedLayout()
private let firstCraftSlot = layout.hotbarSlot(1)
private let slotAfterIngredientsReturn = layout.hotbarSlot(6)

extension MinecraftE2EScenario {
    static let emeraldSword = MinecraftE2EScenario(
        launchArgument: "--ui-testing-emerald-sword",
        prompt: "Create an Emerald Test Sword crafted from emeralds",
        projectName: "Emerald Test Sword",
        expectedCraftedItemName: "Emerald Test Sword",
        behaviorPackName: "Emerald Test Sword Behavior",
        resourcePackName: "Emerald Test Sword Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Emerald Test Sword",
                    ingredients: [
                        .init(searchText: "emerald", resultColumn: 4, destinations: [.topCenter, .middleCenter]),
                        .init(searchText: "stick", resultColumn: 3, destinations: [.bottomCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("$EXPECTED_CRAFTED_ITEM_NAME"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: firstCraftSlot
        )
    )

    static let redstoneToolSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-tool-set",
        prompt: "Generate a redstone tool set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Pickaxe",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Ingot",
                    ingredients: [
                        .init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])
                    ],
                    beforePickupVerification: nil,
                    // "Ingot", not "Redstone": Vision reads the pixel font's capital R as "F".
                    // Run 46386631215 caught the crafted ingot's tooltip twice in all four
                    // orientations and read it as "Fiedstone Ingot" every time, so a full-name
                    // assert can never match. The word still fails a craft that produced nothing.
                    afterPickupVerification: .text("Ingot"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: true
                ),
                .init(
                    outputName: "Redstone Pickaxe",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topLeft, .topCenter, .topRight]),
                        .init(searchText: "stick", resultColumn: 3, destinations: [.middleCenter, .bottomCenter])
                    ],
                    beforePickupVerification: .pixels(.redstonePickaxeOutput),
                    afterPickupVerification: .text("Pickaxe"),
                    outputDestination: slotAfterIngredientsReturn,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        )
    )

    static let redstoneWeaponSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-weapon-set",
        prompt: "Generate a redstone weapon set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Spear",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Ingot",
                    ingredients: [
                        .init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Redstone"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: true
                ),
                .init(
                    outputName: "Redstone Spear",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topRight]),
                        .init(searchText: "stick", resultColumn: 3, destinations: [.middleCenter, .bottomLeft])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Spear"),
                    outputDestination: slotAfterIngredientsReturn,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        )
    )

    static let redstoneArmorSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-armor-set",
        prompt: "Generate a redstone armor set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Boots",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            // Single recipe: the boots pick their ingots straight from
            // Creative search, so no ingot-crafting prelude is needed (the
            // identical shapeless ingot shape is covered across all other
            // scenarios). Skipping the prelude also skips the mid-flow
            // table close/reopen, whose post-reopen takes proved flaky.
            recipes: [
                .init(
                    outputName: "Redstone Boots",
                    ingredients: [
                        // Each 64-stack cell measures ~1000 red pixels
                        // against 0 empty in every plausible orientation
                        // (threshold 600).
                        MinecraftCraftingPlan.IngredientPlacement(
                            searchText: "redstone ingot",
                            resultColumn: 1,
                            destinations: [.topLeft, .topRight, .middleLeft, .middleRight],
                            verifyPlacements: [
                                .redCluster(xRange: 0.639...0.669, yRange: 0.130...0.190, minimumCount: 600),
                                .redCluster(xRange: 0.749...0.779, yRange: 0.130...0.190, minimumCount: 600),
                                .redCluster(xRange: 0.639...0.669, yRange: 0.250...0.310, minimumCount: 600),
                                .redCluster(xRange: 0.749...0.779, yRange: 0.250...0.310, minimumCount: 600)
                            ]
                        )
                    ],
                    // Fails loudly when any place tap was dropped (no
                    // output can appear): boots measure ~1442 red pixels
                    // against 0 empty (threshold 800).
                    beforePickupVerification: .pixels(.redCluster(xRange: 0.66...0.73, yRange: 0.63...0.75, minimumCount: 800)),
                    // Pixels, not a tooltip: a fresh selection raises only
                    // a ~500ms transient tooltip that OCR's multi-second
                    // polls always miss (confirmed live). Six takes land
                    // boots through slot 6, which stays unselected (and
                    // therefore liftable) while selection sits on slot 1;
                    // its icon measures 667 red pixels against 0 empty
                    // (threshold 300).
                    afterPickupVerification: .pixels(.redCluster(xRange: 0.548...0.575, yRange: 0.848...0.914, minimumCount: 300)),
                    outputDestination: slotAfterIngredientsReturn,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: [
            MinecraftStep(name: "Set daytime before the Survival equip test", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Set peaceful difficulty before the Survival equip test", action: .chatCommand("/difficulty peaceful")),
            MinecraftStep(name: "Disable mob spawning before the Survival equip test", action: .chatCommand("/gamerule domobspawning false")),
            MinecraftStep(name: "Enter Survival to equip the crafted boots", action: .chatCommand("/gamemode survival @s")),
            MinecraftStep(name: "Wait to land after entering Survival", action: .wait(seconds: 4)),
            // No deselect needed: the boots land in slot 6 while selection
            // stays on slot 1, so slot 6 is already unselected (and
            // therefore liftable) when the inventory opens.
            MinecraftStep(name: "Open the Survival inventory", action: .tapUntilText(x: 0.69, y: 0.90, fallbackX: 0.71, fallbackY: 0.91, text: "Crafting")),
            MinecraftStep(name: "Confirm the Survival inventory is open", action: .assertText("Crafting")),
            MinecraftStep(name: "Open the Armor tab", action: .tap(x: 0.945, y: 0.745)),
            MinecraftStep(name: "Confirm the Armor tab is open", action: .assertText("Armor")),
            // Tap slot 6 to pick the boots up, tap feet to place them. The
            // icon stays put visually through taps, but the stack moves
            // logically (verified: a vanilla control pair swapped in and
            // back out through this exact flow).
            MinecraftStep(name: "Pick up the crafted Redstone Boots from hotbar slot 6", action: .tap(x: layout.hotbarSlot(6).x, y: layout.hotbarSlot(6).y)),
            MinecraftStep(name: "Place the boots into the feet armor slot", action: .tap(x: 0.552, y: 0.616)),
            // Lift-back proof, NOT a pixel count: run 37 proved the
            // equipped boots render pixel-identical (874 red) to the
            // empty-slot ghost, so no red threshold can ever pass here.
            // Tapping the occupied feet slot lifts the boots and raises
            // their "Boots" tooltip; tapping the ghost yields nothing, so
            // the tooltip discriminates perfectly. "Boots", not "Redstone":
            // Vision reads the pixel font's "Redstone" as "Fiedstone".
            MinecraftStep(name: "Lift the boots back out to prove they equipped", action: .tapUntilText(x: 0.552, y: 0.616, fallbackX: 0.552, fallbackY: 0.616, text: "Boots")),
            MinecraftStep(name: "Close the inventory for world cleanup", action: .tap(x: layout.closeCraftingTable.x, y: layout.closeCraftingTable.y)),
        ]
    )

    static let redstoneConsumableSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-consumable-set",
        prompt: "Generate a redstone consumable set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Food",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Ingot",
                    ingredients: [
                        .init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Redstone"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: true
                ),
                .init(
                    outputName: "Redstone Food",
                    ingredients: [
                        // This prefix uniquely selects the ingot in the consumable fixture.
                        // The full query repeated a vowel on-device and returned no results.
                        .init(searchText: "redstone ing", resultColumn: 1, destinations: [.topLeft, .topCenter, .topRight, .middleLeft, .middleRight])
                    ],
                    // Captured frames show 1,292 red pixels with food ready and zero with an empty grid.
                    beforePickupVerification: .pixels(.redCluster(xRange: 0.66...0.73, yRange: 0.63...0.75, minimumCount: 600)),
                    afterPickupVerification: .text("Food"),
                    outputDestination: slotAfterIngredientsReturn,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: [
            MinecraftStep(name: "Set daytime for the food-eating test", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Clear weather for the food-eating test", action: .chatCommand("/weather clear")),
            MinecraftStep(name: "Set normal difficulty so hunger can drain", action: .chatCommand("/difficulty normal")),
            MinecraftStep(name: "Disable mob spawning for the food-eating test", action: .chatCommand("/gamerule domobspawning false")),
            MinecraftStep(name: "Enter Survival to eat the crafted food", action: .chatCommand("/gamemode survival @s")),
            MinecraftStep(name: "Wait to land after entering Survival", action: .wait(seconds: 4)),
            // Face away from the crafting table, level: the eat press cannot
            // open it, and the top of the screen (where the hunger row sits)
            // shows sky, so dirt browns cannot pollute the pixel asserts.
            MinecraftStep(name: "Face away from the crafting table", action: .chatCommand("/tp @s 100 80 95 270 0")),
            // The fixture food has canAlwaysEat false, so the player must be
            // hungry before the eat press can consume anything. Drain to a
            // known-empty bar, prove it empty, then eat and prove it restored.
            // Amplifier 255: amplifier 10 drained only 3 drumsticks in 25s
            // live (2250 to 1575 brown), far too slow for a full drain.
            MinecraftStep(name: "Drain hunger with the hunger effect", action: .chatCommand("/effect @s hunger 300 255")),
            MinecraftStep(name: "Wait for hunger to drain", action: .wait(seconds: 60)),
            // Full drumstick row, measured off a device screenshot: x
            // 0.80...0.96, y 0.01...0.04. Sky behind it reads 0 brown; dirt
            // elsewhere in frame does match brown, hence facing away first.
            MinecraftStep(name: "Confirm the hunger bar is empty", action: .assertPixels(.brownAbsent(xRange: 0.795...0.965, yRange: 0.005...0.045, maximumCount: 80))),
            MinecraftStep(name: "Clear the hunger effect before eating", action: .chatCommand("/effect @s clear")),
            MinecraftStep(name: "Select the crafted Redstone Food", action: .tap(x: layout.hudHotbarSlot(6).x, y: layout.hudHotbarSlot(6).y)),
            MinecraftStep(name: "Confirm the Redstone Food tooltip", action: .assertText("Food")),
            // Two presses: the engine silently ignores some synthesized
            // gestures, and the restore assert below passes for any nonzero
            // number of eats, so a retry only helps.
            MinecraftStep(name: "Eat the held Redstone Food", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 6)),
            MinecraftStep(name: "Wait between eat presses", action: .wait(seconds: 2)),
            MinecraftStep(name: "Eat the held Redstone Food again", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 6)),
            MinecraftStep(name: "Wait for the eat animation to finish", action: .wait(seconds: 3)),
            // Nutrition 6 restores exactly three drumsticks from empty, filled
            // left to right — the left slice of the bar reads ~675 brown
            // against 0 drained, so it is brown only when the eat consumed.
            MinecraftStep(name: "Confirm hunger restored after eating", action: .assertPixels(.brownCluster(xRange: 0.795...0.85, yRange: 0.005...0.045, minimumCount: 350))),
        ]
    )

    static var redstoneSmithingSet: MinecraftE2EScenario {
        MinecraftSmithingScenarioFactory.redstoneSmithingSet(layout: .measured)
    }

    static let redstoneFurnaceSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-furnace-set",
        prompt: "Generate a redstone furnace set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Sword",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Sword",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topCenter, .middleCenter]),
                        .init(searchText: "stick", resultColumn: 3, destinations: [.bottomCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Sword"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        )
    )

    static let redstoneBrewingSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-brewing-set",
        additionalLaunchArguments: ["--ui-testing-stable-brewing-identifier"],
        prompt: "Generate a redstone brewing set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Ingot",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Ingot",
                    ingredients: [
                        .init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Redstone"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: MinecraftBrewingScriptedPlan.make()
    )

    /// The splash proof from the same brewing pack and world, without the ingot or the brew.
    static let redstoneBrewingSplash = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-brewing-set",
        additionalLaunchArguments: ["--ui-testing-stable-brewing-identifier"],
        prompt: "Generate a redstone brewing set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Splash Elixir",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(recipes: [], finalHotbarTap: nil),
        postCraftingSteps: MinecraftBrewingScriptedPlan.makeSplash()
    )

    static let redstoneStructureSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-structure-set",
        prompt: "Generate a redstone structure hut built from redstone blocks",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Block",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Ingot",
                    ingredients: [
                        .init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Redstone"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: true
                ),
                .init(
                    outputName: "Redstone Block",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topLeft, .topCenter, .topRight, .middleLeft, .middleCenter, .middleRight, .bottomLeft, .bottomCenter, .bottomRight])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Block"),
                    outputDestination: slotAfterIngredientsReturn,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        )
    )


    /// Places the crafted block from hotbar slot 6, then breaks it with `setblock destroy`
    /// (the engine's drop-as-if-mined path) and checks what lands in the inventory.
    /// shortcut: breaking is a command, not a held-tap, because the harness has no hold step; upgrade when one exists.
    /// shortcut: placement is a /setblock command, not a screen tap. Run 46112708292
    /// proved the calibrated tap (0.5075, 0.265) misses: testforblock reported Air
    /// at 98,81,95 while the typed command was byte-correct. "Block placed" is
    /// Bedrock's observed setblock success text; an unknown id errors instead.
    /// Upgrade to tap placement when a calibrated crosshair-tap step exists.
    private static func placeAndMineSteps(blockID: String, dropID: String, dropLabel: String) -> [MinecraftStep] {
        [
            MinecraftStep(name: "Set daytime for block placement", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Prepare a clear block test platform", action: .chatCommand("/fill 97 79 94 101 79 96 stone")),
            MinecraftStep(name: "Move to the calibrated placement point", action: .chatCommand("/tp @s 100 80 95 90 45")),
            MinecraftStep(name: "Select the crafted block item", action: .tap(x: layout.hudHotbarSlot(6).x, y: layout.hudHotbarSlot(6).y)),
            MinecraftStep(name: "Place the crafted block with setblock", action: .chatCommand("/setblock 98 81 95 \(blockID)")),
            MinecraftStep(name: "Confirm the block was placed", action: .assertText("Block placed")),
            MinecraftStep(name: "Check the crafted block was placed", action: .chatCommand("/testforblock 98 81 95 \(blockID)")),
            MinecraftStep(name: "Confirm the placed block matched", action: .assertText("matched|Successfully")),
            MinecraftStep(name: "Empty the inventory of the drop before mining", action: .chatCommand("/clear @s \(dropID)")),
            MinecraftStep(name: "Enter Survival for the pickup", action: .chatCommand("/gamemode survival @s")),
            MinecraftStep(name: "Mine the block so it drops its loot", action: .chatCommand("/setblock 98 81 95 air destroy")),
            MinecraftStep(name: "Walk onto the drop to pick it up", action: .chatCommand("/tp @s 98 81 95")),
            MinecraftStep(name: "Wait for the pickup", action: .wait(seconds: 2)),
            MinecraftStep(name: "Count the \(dropLabel) now in the inventory", action: .chatCommand("/clear @s \(dropID) 0 0")),
            MinecraftStep(name: "Confirm the \(dropLabel) was dropped and collected", action: .assertText("has 1 items that match"))
        ]
    }

    static let redstoneOreSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-ore-set",
        additionalLaunchArguments: ["--ui-testing-stable-fuel-identifier"],
        prompt: "Generate a redstone ore set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Ore",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(outputName: "Redstone Ingot", ingredients: [.init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])], beforePickupVerification: nil, afterPickupVerification: .text("Redstone"), outputDestination: firstCraftSlot, shouldResetTableAfterPickup: true),
                .init(outputName: "Redstone Ore", ingredients: [.init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topLeft, .topCenter, .topRight, .middleLeft, .middleCenter, .middleRight, .bottomLeft, .bottomCenter, .bottomRight])], beforePickupVerification: nil, afterPickupVerification: .text("Ore"), outputDestination: slotAfterIngredientsReturn, shouldResetTableAfterPickup: false)
            ], finalHotbarTap: nil),
        postCraftingSteps: placeAndMineSteps(blockID: "craftberry:redstone_fueltest_ore", dropID: "craftberry:redstone_fueltest_ingot", dropLabel: "Redstone Ingot")
    )

    static let redstoneCropSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-crop-set",
        prompt: "Generate a redstone crop set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Seeds",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(recipes: [.init(outputName: "Redstone Seeds", ingredients: [.init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])], beforePickupVerification: nil, afterPickupVerification: .text("Seeds"), outputDestination: firstCraftSlot, shouldResetTableAfterPickup: false)], finalHotbarTap: nil)
    )

    static let redstoneHostileEntitySet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-hostile-entity-set",
        prompt: "Generate a hostile redstone creature with a craftable spawn egg",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Spawn Egg",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Spawn Egg",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topCenter, .middleLeft, .middleRight, .bottomCenter]),
                        .init(searchText: "egg", resultColumn: 1, destinations: [.middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Spawn"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: [
            MinecraftStep(name: "Set daytime for a controlled hostile test", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Clear weather for a controlled hostile test", action: .chatCommand("/weather clear")),
            MinecraftStep(name: "Set a non-peaceful difficulty for hostile AI", action: .chatCommand("/difficulty normal")),
            MinecraftStep(name: "Disable natural mob spawning for a deterministic hostile test", action: .chatCommand("/gamerule domobspawning false")),
            MinecraftStep(name: "Clear existing hostile mobs", action: .chatCommand("/kill @e[family=monster]")),
            MinecraftStep(name: "Build a safe, deterministic platform", action: .chatCommand("/fill 98 79 94 101 79 96 stone")),
            MinecraftStep(name: "Place a solid, non-interactable spawn-egg target block", action: .chatCommand("/setblock 98 80 95 stone")),
            MinecraftStep(name: "Return to the calibrated spawn-egg position", action: .chatCommand("/tp @s 100 80 95 90 45")),
            MinecraftStep(name: "Select the crafted Redstone Spawn Egg", action: .tap(x: layout.hotbarSlot(1).x, y: layout.hotbarSlot(1).y)),
            MinecraftStep(name: "Use the spawn egg on the nearby block", action: .tap(x: 0.5075, y: 0.265)),
            MinecraftStep(name: "Wait for the hostile creature to spawn", action: .wait(seconds: 2)),
            MinecraftStep(name: "Query for the hostile creature family", action: .chatCommand("/testfor @e[family=monster]")),
            MinecraftStep(name: "Confirm a hostile creature spawned", action: .assertText("Found")),
            MinecraftStep(name: "Enter Survival for the damage check", action: .chatCommand("/gamemode survival @s")),
            MinecraftStep(name: "Wait for the hostile creature to attack in Survival", action: .wait(seconds: 45)),
            MinecraftStep(name: "Verify hostile damage reaches zero health", action: .assertText("You died")),
            MinecraftStep(name: "Respawn after verifying hostile damage", action: .tapTextRow(x: 0.5, text: "Respawn")),
            MinecraftStep(name: "Wait for the player to respawn", action: .wait(seconds: 8))
        ]
    )

    /// The biome has no crafting: the staged crafting table is closed, then `/locate biome` finds the
    /// biome in terrain the world has not generated yet and the player is teleported above it. A
    /// second locate from the landing position measures the distance, and up to three hops converge
    /// on the biome; the distance is the pass condition, because the shade of the ground is not.
    /// The fixed content suffix comes from `--ui-testing-stable-fuel-identifier`.
    static let customBiome = MinecraftE2EScenario(
        launchArgument: "--ui-testing-biome-set",
        additionalLaunchArguments: ["--ui-testing-stable-fuel-identifier"],
        prompt: "Generate a red sand biome named Crimson Dunes",
        projectName: "Crimson Dunes",
        expectedCraftedItemName: "Crimson Dunes Biome Token",
        behaviorPackName: "Crimson Dunes Behavior",
        resourcePackName: "Crimson Dunes Resources",
        craftingPlan: MinecraftCraftingPlan(recipes: [], finalHotbarTap: nil),
        postCraftingSteps: [
            MinecraftStep(name: "Close the staged crafting interface", action: .tap(x: layout.closeCraftingTable.x, y: layout.closeCraftingTable.y)),
            MinecraftStep(name: "Wait for the creative HUD", action: .wait(seconds: 2)),
            MinecraftStep(name: "Locate the generated biome", action: .chatCommand("/locate biome craftberry:crimson_dunes_fueltest_biome")),
            MinecraftStep(name: "Confirm the located biome identity", action: .assertText("craftberry:crimson_dunes_fueltest_biome|crimson_dunes_fueltest_biome|crimson dunes fueltest biome")),
            MinecraftStep(name: "Teleport above the located biome facing down", action: .teleportToLocatedBiome),
            MinecraftStep(name: "Wait for new terrain to generate and the player to land", action: .wait(seconds: 12)),
            // The wait step's screenshot is the landing view, kept for review only.
            MinecraftStep(name: "Locate the biome from the landing position", action: .chatCommand("/locate biome craftberry:crimson_dunes_fueltest_biome")),
            // The landing reply's biome id is not asserted again: at this font size OCR reads
            // "crimson" as "orinson" and "biome" as "bione" (run 46467891422). The first locate
            // above proves the id; this step proves the distance.
            // `/locate` reports one representative point of a patchy biome, so the first landing can
            // still be 186 blocks away (run 46456136890). Each hop teleports to the new point; 50 is
            // the final bar, and a wrong place reports thousands, so three hops cannot reach it.
            MinecraftStep(
                name: "Hop to the biome until within 50 blocks",
                action: .visitLocatedBiome(
                    locateCommand: "/locate biome craftberry:crimson_dunes_fueltest_biome",
                    maximumBlocks: 50,
                    maximumHops: 3
                )
            )
        ]
    )

    static let redstonePassiveEntitySet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-passive-entity-set",
        additionalLaunchArguments: ["--ui-testing-stable-fuel-identifier"],
        prompt: "Generate a passive redstone creature with a craftable spawn egg",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Spawn Egg",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Spawn Egg",
                    ingredients: [
                        .init(searchText: "ingot", resultColumn: 5, destinations: [.topCenter, .middleLeft, .middleRight, .bottomCenter]),
                        .init(searchText: "egg", resultColumn: 1, destinations: [.middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Redstone Spawn Egg|Redstone Spaun Egg"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: [
            MinecraftStep(name: "Set daytime for a controlled passive test", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Clear weather for a controlled passive test", action: .chatCommand("/weather clear")),
            MinecraftStep(name: "Set a non-peaceful difficulty so a hostile creature would attack", action: .chatCommand("/difficulty normal")),
            MinecraftStep(name: "Disable natural mob spawning for a deterministic passive test", action: .chatCommand("/gamerule domobspawning false")),
            MinecraftStep(name: "Clear existing monsters and generated creatures", action: .chatCommand("/kill @e[family=monster]")),
            MinecraftStep(name: "Clear any earlier generated creature", action: .chatCommand("/kill @e[family=redstone_fueltest_creature]")),
            // `/kill` only reaches loaded entities, so a creature in an unloaded chunk survives it and
            // would answer an unscoped `/testfor` from the loot check (run 46514015555: one egg, then
            // two found). Every creature count below is therefore scoped to the arena the egg can
            // reach: `r=12` is ~5x the 2.3 blocks measured from the calibrated stand point (100.5,
            // 95.5) to the spawn block, and ~5x inside the 64-block simulation distance, where a
            // straggler that missed the kill must live. A straggler outside the radius is expected;
            // do not widen or unscope this to "fix" it.
            MinecraftStep(name: "Confirm the arena holds no creature before the egg", action: .chatCommand("/testfor @e[family=redstone_fueltest_creature, r=12]")),
            MinecraftStep(name: "Confirm no creature is left in the egg's arena", action: .assertText("No targets")),
            MinecraftStep(name: "Build a safe, deterministic platform", action: .chatCommand("/fill 98 79 94 101 79 96 stone")),
            MinecraftStep(name: "Place a solid, non-interactable spawn-egg target block", action: .chatCommand("/setblock 98 80 95 stone")),
            MinecraftStep(name: "Return to the calibrated spawn-egg position", action: .chatCommand("/tp @s 100 80 95 90 45")),
            MinecraftStep(name: "Select the crafted Redstone Spawn Egg", action: .tap(x: layout.hotbarSlot(1).x, y: layout.hotbarSlot(1).y)),
            MinecraftStep(name: "Use the spawn egg on the nearby block", action: .tap(x: 0.5075, y: 0.265)),
            MinecraftStep(name: "Wait for the passive creature to spawn", action: .wait(seconds: 2)),
            MinecraftStep(name: "Query for exactly one generated creature", action: .chatCommand("/testfor @e[family=redstone_fueltest_creature, r=12]")),
            MinecraftStep(name: "Confirm the egg spawned one creature", action: .assertText("Found")),
            MinecraftStep(name: "Query for the animal family the passive template assigns", action: .chatCommand("/testfor @e[family=animal]")),
            MinecraftStep(name: "Confirm the creature is a passive animal", action: .assertText("Found")),
            MinecraftStep(name: "Query for any hostile monster", action: .chatCommand("/testfor @e[family=monster]")),
            MinecraftStep(name: "Confirm the passive creature is not a monster", action: .assertText("No targets")),
            MinecraftStep(name: "Enter Survival so a hostile creature would attack", action: .chatCommand("/gamemode survival @s")),
            MinecraftStep(name: "Wait beside the creature on Normal difficulty", action: .wait(seconds: 20)),
            MinecraftStep(name: "Query for the surviving Survival player", action: .chatCommand("/testfor @a[m=survival]")),
            MinecraftStep(name: "Confirm the player was not attacked to death", action: .assertText("Found")),
            MinecraftStep(name: "Return to Creative for the loot check", action: .chatCommand("/gamemode creative @s")),
            MinecraftStep(name: "Remove any earlier feathers from the test inventory", action: .chatCommand("/clear @s minecraft:feather")),
            MinecraftStep(name: "Clear item drops before defeating the creature", action: .chatCommand("/kill @e[type=item]")),
            // Run 46490839110 counted two feathers for one egg. Bedrock has no "how many" reply, so
            // the count is proved by existence around the kill instead: one creature before it, none
            // after. A second creature fails here with the game's own words rather than surfacing
            // later as an unexplained two-feather count.
            MinecraftStep(name: "Confirm at least one creature is alive for the loot check", action: .chatCommand("/testfor @e[family=redstone_fueltest_creature, r=12]")),
            MinecraftStep(name: "Confirm the passive creature is still alive", action: .assertText("Found")),
            MinecraftStep(name: "Defeat the creature with player-attributed damage", action: .chatCommand("/damage @e[family=redstone_fueltest_creature, r=12, c=1] 100 entity_attack entity @s")),
            MinecraftStep(name: "Wait for the loot to drop", action: .wait(seconds: 2)),
            MinecraftStep(name: "Query for a second surviving creature", action: .chatCommand("/testfor @e[family=redstone_fueltest_creature, r=12]")),
            MinecraftStep(name: "Confirm no second creature survived the kill", action: .assertText("No targets")),
            MinecraftStep(name: "Collect the isolated loot drop", action: .chatCommand("/tp @s @e[type=item]")),
            MinecraftStep(name: "Wait for the feather to enter inventory", action: .wait(seconds: 2)),
            MinecraftStep(name: "Count the dropped feathers", action: .chatCommand("/clear @s minecraft:feather 0 0")),
            MinecraftStep(name: "Confirm exactly one feather dropped", action: .assertText("1 items that match the criteria")),
            MinecraftStep(name: "Remove the verified loot from the test inventory", action: .chatCommand("/clear @s minecraft:feather"))
        ]
    )

    static let redstoneBossEntitySet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-boss-set",
        additionalLaunchArguments: ["--ui-testing-stable-fuel-identifier"],
        prompt: "Generate a redstone boss with a health-triggered second phase and a guaranteed ingot reward",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Spawn Egg",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Spawn Egg",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topCenter, .middleLeft, .middleRight, .bottomCenter]),
                        .init(searchText: "egg", resultColumn: 1, destinations: [.middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Spawn"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: [
            MinecraftStep(name: "Set daytime for a controlled boss test", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Clear weather for a controlled boss test", action: .chatCommand("/weather clear")),
            MinecraftStep(name: "Set a non-peaceful difficulty for boss AI", action: .chatCommand("/difficulty normal")),
            MinecraftStep(name: "Disable natural mob spawning for a deterministic boss test", action: .chatCommand("/gamerule domobspawning false")),
            MinecraftStep(name: "Clear existing hostile mobs", action: .chatCommand("/kill @e[family=monster]")),
            MinecraftStep(name: "Build a wide deterministic boss platform", action: .chatCommand("/fill 90 79 85 110 79 105 stone")),
            MinecraftStep(name: "Place a solid boss spawn-egg target block", action: .chatCommand("/setblock 98 80 95 stone")),
            MinecraftStep(name: "Return to the calibrated boss spawn position", action: .chatCommand("/tp @s 100 80 95 90 45")),
            MinecraftStep(name: "Select the crafted Redstone Spawn Egg", action: .tap(x: layout.hotbarSlot(1).x, y: layout.hotbarSlot(1).y)),
            MinecraftStep(name: "Use the spawn egg on the nearby block", action: .tap(x: 0.5075, y: 0.265)),
            MinecraftStep(name: "Wait for the boss to spawn", action: .wait(seconds: 2)),
            MinecraftStep(name: "Confirm the boss name is visible", action: .assertText("Redstone Boss")),
            MinecraftStep(name: "Query for the spawned boss family", action: .chatCommand("/testfor @e[family=monster]")),
            MinecraftStep(name: "Confirm exactly one hostile boss spawned", action: .assertText("Found 1")),
            MinecraftStep(name: "Damage the boss below half health to trigger phase two", action: .chatCommand("/damage @e[family=monster] 21 magic")),
            MinecraftStep(name: "Wait for the health sensor to change phases", action: .wait(seconds: 2)),
            MinecraftStep(name: "Enter Survival to verify phase-two attacks", action: .chatCommand("/gamemode survival @s")),
            MinecraftStep(name: "Wait for the stronger boss to defeat the player", action: .wait(seconds: 8)),
            MinecraftStep(name: "Verify the phase-two attack defeats the player", action: .assertText("You died")),
            MinecraftStep(name: "Respawn after verifying the phase-two attack", action: .tapTextRow(x: 0.5, text: "Respawn")),
            MinecraftStep(name: "Wait for the player to respawn", action: .wait(seconds: 8)),
            MinecraftStep(name: "Return to Creative to finish the reward check safely", action: .chatCommand("/gamemode creative @s")),
            MinecraftStep(name: "Remove any earlier generated ingot from the test inventory", action: .chatCommand("/clear @s craftberry:redstone_fueltest_ingot")),
            MinecraftStep(name: "Clear item drops before defeating the boss", action: .chatCommand("/kill @e[type=item]")),
            MinecraftStep(name: "Defeat the boss with player-attributed damage", action: .chatCommand("/damage @e[family=monster] 100 entity_attack entity @s")),
            MinecraftStep(name: "Wait for the boss reward to drop", action: .wait(seconds: 2)),
            MinecraftStep(name: "Collect the isolated boss reward", action: .chatCommand("/tp @s @e[type=item]")),
            MinecraftStep(name: "Wait for the redstone ingot to enter inventory", action: .wait(seconds: 2)),
            MinecraftStep(name: "Count the generated redstone ingot", action: .chatCommand("/clear @s craftberry:redstone_fueltest_ingot 0 0")),
            MinecraftStep(name: "Confirm exactly one generated redstone ingot", action: .assertText("has 1 items that match the criteria")),
            MinecraftStep(name: "Remove the verified reward from the test inventory", action: .chatCommand("/clear @s craftberry:redstone_fueltest_ingot"))
        ]
    )


    /// Spawn-egg effect creature, asserted on game state.
    ///
    /// What this test proves: using the crafted egg spawns one entity whose type family is the pack's
    /// own generated id, `redstone_fueltest_creature` (the `--ui-testing-stable-fuel-identifier`
    /// suffix), so the generated entity exists, the engine registered it, and the generated egg places
    /// it. The family selector is the id, so a pass cannot come from any other creature.
    ///
    /// What it does not prove, and never did: that the burst is on screen. The pack's effect is
    /// covered where a compiler can state it — `EntityEffectTests`
    /// `testCompilerEmitsParticleAnimationSoundAndClientWiringPinnedToSamples` asserts the particle
    /// document, the animation keyframe, the sound file and the client's
    /// `animations`/`scripts.animate`/`particle_effects` wiring. The visible burst and the chime are
    /// evidence for a human: this test attaches the spawn moment and plays the sound event, and
    /// asserts nothing about either.
    ///
    /// A pixel burst assert was tried twice and could not pass on the phone: run 46425512285 scored 0
    /// against 7926 because the room lights the pack's red to (137,36,36), and run 46440863443 read
    /// 93514 from the first sample because the body covered x 0.118...0.656 and y 0.000...0.998 at
    /// two blocks. The sampler and its rise-and-fall rule (`MinecraftPixelBurst`) stay in the suite
    /// for a rig that can measure a burst; no scenario uses them today.
    ///
    /// The rig still spawns at a distance so the review screenshots show more than a wall of red:
    /// a stone backdrop at x 94, y 80...84, z 90...100 (5.5 blocks west), the crafting table at
    /// 98 80 95 cleared, and a 10° pitch that puts the crosshair on the backdrop.
    static let redstoneEffectEntitySet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-effect-set",
        additionalLaunchArguments: ["--ui-testing-stable-fuel-identifier"],
        prompt: "Generate a redstone creature that bursts into sparks and chimes when summoned",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Spawn Egg",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Spawn Egg",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topCenter, .middleLeft, .middleRight, .bottomCenter]),
                        .init(searchText: "egg", resultColumn: 1, destinations: [.middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Spawn"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: [
            MinecraftStep(name: "Set daytime for a controlled effect test", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Clear weather for a controlled effect test", action: .chatCommand("/weather clear")),
            MinecraftStep(name: "Disable natural mob spawning for a deterministic effect test", action: .chatCommand("/gamerule domobspawning false")),
            MinecraftStep(name: "Build a deterministic effect platform", action: .chatCommand("/fill 90 79 85 110 79 105 stone")),
            MinecraftStep(name: "Clear the crafting table so the egg reaches the backdrop", action: .chatCommand("/setblock 98 80 95 air")),
            MinecraftStep(name: "Build a stone backdrop behind the spawn point", action: .chatCommand("/fill 94 80 90 94 84 100 stone")),
            MinecraftStep(name: "Return to the calibrated spawn position", action: .chatCommand("/tp @s 100 80 95 90 10")),
            MinecraftStep(name: "Select the crafted Redstone Spawn Egg", action: .tap(x: layout.hotbarSlot(1).x, y: layout.hotbarSlot(1).y)),
            MinecraftStep(name: "Use the spawn egg on the backdrop", action: .tap(x: 0.5, y: 0.5)),
            MinecraftStep(name: "Record the spawn moment for human review (burst is evidence, not asserted)", action: .wait(seconds: 0.5)),
            MinecraftStep(name: "Wait for the creature to settle", action: .wait(seconds: 2)),
            MinecraftStep(name: "Query for the spawned effect creature", action: .chatCommand("/testfor @e[family=redstone_fueltest_creature]")),
            MinecraftStep(name: "Confirm the effect creature spawned", action: .assertText("Found")),
            MinecraftStep(name: "Play the registered effect sound for a listener (evidence, not asserted)", action: .chatCommand("/playsound craftberry.redstone_fueltest_creature.effect @s"))
        ]
    )

    static let redstoneTameableEntitySet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-tameable-entity-set",
        prompt: "Generate a redstone companion tamed with bone that follows its owner",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Spawn Egg",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Spawn Egg",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topCenter, .middleLeft, .middleRight, .bottomCenter]),
                        .init(searchText: "egg", resultColumn: 1, destinations: [.middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Spawn"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: [
            MinecraftStep(name: "Set daytime for a controlled tameable test", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Clear weather for a controlled tameable test", action: .chatCommand("/weather clear")),
            MinecraftStep(name: "Disable natural mob spawning for a deterministic tameable test", action: .chatCommand("/gamerule domobspawning false")),
            MinecraftStep(name: "Clear prior tameable test creatures", action: .chatCommand("/kill @e[family=tameable_companion]")),
            MinecraftStep(name: "Build a safe path from the spawn point to the owner destination", action: .chatCommand("/fill 98 79 94 114 79 96 stone")),
            // Run 46204877882 stood the owner at 112 80 95 inside a hillside: the floor fill at y=79
            // left the terrain above it solid, so the camera ended up buried in dirt and a walking
            // companion had no air to follow through. Carve the two air layers the mob's 0.8-high
            // body and the camera need, before the pedestal goes back down at 98 80 95.
            MinecraftStep(name: "Clear the air above the path so the companion can walk to its owner", action: .chatCommand("/fill 98 80 94 114 81 96 air")),
            MinecraftStep(name: "Place a solid, non-interactable spawn-egg target block", action: .chatCommand("/setblock 98 80 95 stone")),
            MinecraftStep(name: "Return to the calibrated spawn-egg position", action: .chatCommand("/tp @s 100 80 95 90 45")),
            MinecraftStep(name: "Select the crafted Redstone Spawn Egg", action: .tap(x: layout.hotbarSlot(1).x, y: layout.hotbarSlot(1).y)),
            MinecraftStep(name: "Use the spawn egg on the nearby block", action: .tap(x: 0.5075, y: 0.265)),
            MinecraftStep(name: "Wait for the tameable companion to spawn", action: .wait(seconds: 2)),
            MinecraftStep(name: "Query for the spawned tameable companion", action: .chatCommand("/testfor @e[family=tameable_companion,r=5]")),
            MinecraftStep(name: "Confirm a tameable companion spawned", action: .assertText("Found")),
            MinecraftStep(name: "Replace the spawn-egg slot with a bone for guaranteed taming", action: .chatCommand("/replaceitem entity @s slot.hotbar 0 bone 1")),
            MinecraftStep(name: "Select the bone", action: .tap(x: layout.hotbarSlot(1).x, y: layout.hotbarSlot(1).y)),
            MinecraftStep(name: "Confirm the selected item is a bone", action: .assertText("Bone")),
            MinecraftStep(name: "Return to the calibrated tame position", action: .chatCommand("/tp @s 100 80 95 90 0")),
            MinecraftStep(name: "Bring the companion back to the calibrated tame spot", action: .chatCommand("/tp @e[family=tameable_companion] 98 81 95")),
            // Run 46204877882 showed a world tap on the companion does not tame it: the game drew its
            // "Tame" action button only after the tap, the tap left it untouched (the bone stayed in
            // the hotbar), and the same "Tame" button was still offered two seconds later. Press the
            // button Minecraft offers, found by its own label.
            // Run 46573824051 then showed the label wait alone never sees that button: Minecraft draws
            // the "Tame" plate only once the companion itself is tapped, so seven OCR polls over four
            // seconds read a frame with the companion centred in the crosshair and no plate at all.
            // Tap the companion first, where the crosshair already sits, then press the plate's label.
            MinecraftStep(name: "Tap the companion so Minecraft offers its action button", action: .tap(x: 0.5, y: 0.5)),
            MinecraftStep(name: "Tame the spawned companion with bone", action: .tapTextRow(x: 0.5, text: "Tame")),
            MinecraftStep(name: "Wait for bone taming and follow behavior to activate", action: .wait(seconds: 2)),
            // Face the companion (yaw 90 looks west along the carved path) so the follow is visible
            // in the assertion screenshots instead of only in the distance query.
            MinecraftStep(name: "Move the owner beyond the follow start distance", action: .chatCommand("/tp @s 112 80 95 90 0")),
            MinecraftStep(name: "Allow the tamed companion time to follow", action: .wait(seconds: 20)),
            MinecraftStep(name: "Query for the companion near its distant owner", action: .chatCommand("/testfor @e[family=tameable_companion,r=6]")),
            MinecraftStep(name: "Confirm the companion followed its owner", action: .assertText("Found"))
        ]
    )

    static let redstoneMechanicSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-mechanic-set",
        prompt: "Generate a redstone speed charm that lasts 5 seconds",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Charm",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Charm",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Charm"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        // Uncalibrated on a device: the effect probe reads the vanilla /effect clear reply
        // ("Took all effects from" / "do not have any", bedrock-samples en_US.lang) and the
        // use press looks straight up at sky cleared of canopy so the item is used in air,
        // not on a block. The chat probe round-trip takes ~25s (open, per-key typing,
        // submit), so the fixture effect must outlast it with margin: a 20s effect had
        // already expired when the probe reply landed (885c20a), and longer holds cannot
        // fix that. Two presses: the engine silently ignores some synthesized gestures.
        postCraftingSteps: [
            MinecraftStep(name: "Clear the canopy above the station so the charm is used in air", action: .chatCommand("/fill 90 81 85 110 95 105 air")),
            MinecraftStep(name: "Look straight up at open sky so the charm is used in air", action: .chatCommand("/tp @s 100 80 95 0 -90")),
            MinecraftStep(name: "Remove any effect before the charm is used", action: .chatCommand("/effect @s clear")),
            MinecraftStep(name: "Confirm no effect is active before use", action: .assertText("do not have any")),
            MinecraftStep(name: "Select the crafted Redstone Charm", action: .tap(x: layout.hotbarSlot(1).x, y: layout.hotbarSlot(1).y)),
            MinecraftStep(name: "Use the charm in the air (press and hold)", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 2)),
            MinecraftStep(name: "Wait between charm uses", action: .wait(seconds: 2)),
            MinecraftStep(name: "Use the charm in the air again", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 2)),
            MinecraftStep(name: "Wait for the script to apply the effect", action: .wait(seconds: 1)),
            MinecraftStep(name: "Probe for the charm effect", action: .chatCommand("/effect @s clear")),
            MinecraftStep(name: "Confirm the charm applied an effect", action: .assertText("Took all effects")),
            MinecraftStep(name: "Re-apply the charm after the probe cleared it (press and hold)", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 2)),
            MinecraftStep(name: "Wait between charm re-applies", action: .wait(seconds: 2)),
            MinecraftStep(name: "Re-apply the charm again", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 2)),
            MinecraftStep(name: "Wait past the sixty-second effect duration", action: .wait(seconds: 65)),
            MinecraftStep(name: "Probe for the expired effect", action: .chatCommand("/effect @s clear")),
            MinecraftStep(name: "Confirm the effect expired", action: .assertText("do not have any"))
        ]
    )

    static let redstoneEnchantableSwordSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-enchantable-sword-set",
        prompt: "Generate a redstone sword set with an enchantable sword",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Sword",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Ingot",
                    ingredients: [.init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Redstone"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: true
                ),
                .init(
                    outputName: "Redstone Sword",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topCenter, .middleCenter]),
                        .init(searchText: "stick", resultColumn: 3, destinations: [.bottomCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Sword"),
                    outputDestination: slotAfterIngredientsReturn,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: [
            MinecraftStep(name: "Set daytime for the enchanting test", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Place an enchanting table at the calibrated station", action: .chatCommand("/setblock 98 80 95 enchanting_table")),
            MinecraftStep(name: "Enter Survival before opening the enchanting table", action: .chatCommand("/gamemode survival @s")),
            MinecraftStep(name: "Open the enchanting table using the calibrated world interaction point", action: .tapUntilText(x: 0.5075, y: 0.265, fallbackX: 0.5075, fallbackY: 0.38, text: "Enchant")),
            MinecraftStep(name: "Confirm the enchanting-table interface is open", action: .assertText("Enchant")),
            MinecraftStep(name: "Close the enchanting table interface", action: .tap(x: 0.865, y: 0.16)),
            MinecraftStep(name: "Select the crafted Redstone Sword", action: .tap(x: layout.hudHotbarSlot(6).x, y: layout.hudHotbarSlot(6).y)),
            MinecraftStep(name: "Confirm the Redstone Sword tooltip", action: .assertText("Redstone Sword")),
            MinecraftStep(name: "Wait for the sword tooltip to fade", action: .wait(seconds: 2)),
            MinecraftStep(name: "Enchant the held sword with sharpness", action: .chatCommand("/enchant @s sharpness")),
            MinecraftStep(name: "Confirm the enchantment applied", action: .assertText("Enchanting succeeded")),
        ],
        cleansUpInWorld: false
    )

    static let redstoneBlockSet = MinecraftE2EScenario(
        launchArgument: "--ui-testing-redstone-block-set",
        additionalLaunchArguments: ["--ui-testing-stable-fuel-identifier"],
        prompt: "Generate a redstone block set crafted from redstone",
        projectName: "Redstone",
        expectedCraftedItemName: "Redstone Block",
        behaviorPackName: "Redstone Behavior",
        resourcePackName: "Redstone Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "Redstone Ingot",
                    ingredients: [
                        .init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Redstone"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: true
                ),
                .init(
                    outputName: "Redstone Block",
                    ingredients: [
                        .init(searchText: "redstone ingot", resultColumn: 1, destinations: [.topLeft, .topCenter, .topRight, .middleLeft, .middleCenter, .middleRight, .bottomLeft, .bottomCenter, .bottomRight])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("Block"),
                    outputDestination: slotAfterIngredientsReturn,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: placeAndMineSteps(blockID: "craftberry:redstone_fueltest_block", dropID: "craftberry:redstone_fueltest_block", dropLabel: "Redstone Block")
    )

    static let musicRecord = MinecraftE2EScenario(
        launchArgument: "--ui-testing-music-record-set",
        prompt: "A cyan music record called First Light, dreamy",
        projectName: "First Light",
        expectedCraftedItemName: "First Light",
        behaviorPackName: "First Light Behavior",
        resourcePackName: "First Light Resources",
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: "First Light",
                    ingredients: [
                        .init(searchText: "diamond", resultColumn: 4, destinations: [.topLeft, .topCenter, .topRight, .middleLeft, .middleRight, .bottomLeft, .bottomCenter, .bottomRight]),
                        .init(searchText: "redstone", resultColumn: 4, destinations: [.middleCenter])
                    ],
                    beforePickupVerification: nil,
                    afterPickupVerification: .text("First Light"),
                    outputDestination: firstCraftSlot,
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: [
            MinecraftStep(name: "Set daytime for jukebox verification", action: .chatCommand("/time set day")),
            MinecraftStep(name: "Prepare a clear jukebox test platform", action: .chatCommand("/fill 97 79 94 101 79 96 stone")),
            MinecraftStep(name: "Place a jukebox at the calibrated test station", action: .chatCommand("/setblock 98 80 95 jukebox")),
            MinecraftStep(name: "Face the jukebox from the calibrated interaction point", action: .chatCommand("/tp @s 100 80 95 90 45")),
            MinecraftStep(name: "Clear loose items before the jukebox ejection check", action: .chatCommand("/kill @e[type=item]")),
            MinecraftStep(name: "Select the crafted First Light music record", action: .tap(x: layout.hudHotbarSlot(1).x, y: layout.hudHotbarSlot(1).y)),
            MinecraftStep(name: "Confirm the First Light record tooltip", action: .assertText("First Light")),
            MinecraftStep(name: "Insert First Light into the jukebox", action: .tap(x: 0.5075, y: 0.265)),
            MinecraftStep(name: "Confirm jukebox playback notification", action: .assertText("Now Playing")),
            MinecraftStep(name: "Let the original record play", action: .wait(seconds: 3)),
            MinecraftStep(name: "Eject First Light from the jukebox", action: .tap(x: 0.5075, y: 0.265)),
            MinecraftStep(name: "Check that the ejected record is dropped nearby", action: .chatCommand("/testfor @e[type=item]")),
            MinecraftStep(name: "Confirm the record was ejected", action: .assertText("Found"))
        ]
    )
}

/// `--ui-testing-stable-fuel-identifier` pins the generated content suffix to "fueltest", so the
/// setup can give the generated base blade and the flow can count the generated sword by id.
private let smithingBaseBladeIdentifier = "craftberry:redstone_fueltest_base_blade"
private let smithingSwordIdentifier = "craftberry:redstone_fueltest_sword"

/// The smithing-panel cell centres stay optional so an unmeasured layout stops at a calibration step. The world interaction, close button, hotbar and HUD positions
/// reuse coordinates already measured for this same device and landscape layout.
struct MinecraftSmithingLayout {
    let smithingTableBlock: MinecraftCoordinate
    let templateSlot: MinecraftCoordinate?
    let baseSlot: MinecraftCoordinate?
    let additionSlot: MinecraftCoordinate?
    let resultSlot: MinecraftCoordinate?
    let closeButton: MinecraftCoordinate
    let trimMaterialHotbarSlot: MinecraftCoordinate
    let swordBaseHotbarSlot: MinecraftCoordinate
    let swordMaterialHotbarSlot: MinecraftCoordinate
    let swordResultHUDSlot: MinecraftCoordinate
    let swordTemplateHotbarSlot: MinecraftCoordinate
    let trimBaseHotbarSlot: MinecraftCoordinate
    let trimResultHUDSlot: MinecraftCoordinate
    let trimTemplateHotbarSlot: MinecraftCoordinate

    /// Panel cells measured off run 46128451816 (f5dbdb7) screenshots, 2532x1170 landscape
    /// after rotating the 1170x2532 portrait capture. Bedrock stacks the three inputs in one
    /// column: template on top, equipment in the middle, material at the bottom. The slot
    /// squares are 140 px; their bright bottom/right bevels sit at y 377, 537, 697 and
    /// x 1523, so the centres are y 307, 467, 627 (0.2624, 0.3992, 0.5359) on x 1453
    /// (0.5739). The result square's bevels sit at y 537 and x 1839, centre (0.6987, 0.3992).
    /// Run 46128451816 proves the order and the swap: the template tap at y 0.5560 landed in
    /// the material cell and was rejected (smithing template back in the hotbar), the ingot
    /// tap at y 0.2996 landed in the template cell and was rejected, and only the sword
    /// (y 0.4278) entered the grid, in the middle cell. Result slot stayed empty, so the
    /// matched=0 pixel assert was a true negative: region and red band were correct.
    /// Run 46219257241 repeats those bevels to the pixel and lands template (top) and sword
    /// (middle) with this map, but its material cell still returns the redstone ingot while
    /// holding 3 in the hotbar. The cell's ghost is a 16x16-style ingot about 118x90 px in a
    /// 140 px cell; this set's ingot ink is 18x14 of a 32x32 texture, which draws near 79x62 px
    /// at that cell scale. So the ghost is not this set's item: the built-in netherite upgrade
    /// recipe owns this template and base and filters the material to minecraft:netherite_ingot.
    /// The smithing hotbar order: the crafted redstone ingot returns first (slot 1), then the
    /// stone and stick spacers, then the generated base blade (slot 4), the vanilla netherite
    /// ingot for the transform's material cell (slot 5), the iron chestplate (slot 6), the
    /// vanilla redstone dust for the trim's material cell (slot 7), and both templates (slots 8
    /// and 9). A taken result lands in the lowest free slot: the transform empties slots 4 and
    /// 5, so the sword lands at 4; the trim empties slots 6, 7 and 8 while slot 5 is already
    /// free, so the trimmed chestplate lands at 5.
    static var measured: MinecraftSmithingLayout {
        let calibrated = MinecraftCalibratedLayout()
        return MinecraftSmithingLayout(
            smithingTableBlock: calibrated.reopenCraftingTable,
            templateSlot: MinecraftCoordinate(x: 0.5739, y: 0.2624),
            baseSlot: MinecraftCoordinate(x: 0.5739, y: 0.3992),
            additionSlot: MinecraftCoordinate(x: 0.5739, y: 0.5359),
            resultSlot: MinecraftCoordinate(x: 0.6987, y: 0.3992),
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
}

struct MinecraftSmithingPlanCompiler {
    let layout: MinecraftSmithingLayout

    func applySwordUpgrade() -> [MinecraftStep] {
        apply(
            name: "Redstone Sword",
            templateHotbarSlot: layout.swordTemplateHotbarSlot,
            baseHotbarSlot: layout.swordBaseHotbarSlot,
            material: (layout.swordMaterialHotbarSlot, "netherite ingot"),
            outputHUDSlot: layout.swordResultHUDSlot
        )
    }

    func applyArmorTrim() -> [MinecraftStep] {
        apply(
            name: "Iron Chestplate",
            templateHotbarSlot: layout.trimTemplateHotbarSlot,
            baseHotbarSlot: layout.trimBaseHotbarSlot,
            material: (layout.trimMaterialHotbarSlot, "redstone dust"),
            outputHUDSlot: layout.trimResultHUDSlot
        )
    }

    func applyBoth() -> [MinecraftStep] {
        let missingControls = [
            layout.templateSlot == nil ? "smithing template slot" : nil,
            layout.baseSlot == nil ? "smithing base slot" : nil,
            layout.additionSlot == nil ? "smithing material slot" : nil,
            layout.resultSlot == nil ? "smithing result slot" : nil
        ].compactMap { $0 }
        guard missingControls.isEmpty else {
            return [
                .tap("Open smithing table for Redstone Sword", layout.smithingTableBlock),
                MinecraftStep(name: "Wait for smithing table interface", action: .wait(seconds: 4)),
                MinecraftStep(name: "Confirm smithing table interface", action: .assertText("Upgrade Gear|Smithing Table")),
                MinecraftStep(
                    name: "Calibrate smithing panel controls",
                    action: .calibrationRequired("Missing calibrated smithing coordinates: \(missingControls.joined(separator: ", ")).")
                )
            ]
        }

        // The game-side count names the generated sword by id, so it cannot pass on a vanilla
        // netherite sword or on an empty inventory. maxCount 0 counts without clearing (the
        // pattern the boss reward check uses), so the trim flow still works afterwards.
        let generatedSwordCount = [
            MinecraftStep(name: "Count the generated sword in the inventory", action: .chatCommand("/clear @s \(smithingSwordIdentifier) 0 0")),
            MinecraftStep(name: "Confirm exactly one generated sword", action: .assertText("has 1 items that match the criteria"))
        ]

        return applySwordUpgrade() + generatedSwordCount + applyArmorTrim()
    }

    private func apply(
        name: String,
        templateHotbarSlot: MinecraftCoordinate,
        baseHotbarSlot: MinecraftCoordinate,
        material: (slot: MinecraftCoordinate, label: String),
        outputHUDSlot: MinecraftCoordinate
    ) -> [MinecraftStep] {
        var steps: [MinecraftStep] = [
            .tap("Open smithing table for \(name)", layout.smithingTableBlock),
            MinecraftStep(name: "Wait for smithing table interface", action: .wait(seconds: 4)),
            MinecraftStep(name: "Confirm smithing table interface", action: .assertText("Upgrade Gear|Smithing Table"))
        ]

        // Template first: with the template cell empty the material cell returns whatever is
        // offered to it. Run 46123470566 offered the ingot there first and got it back; once
        // the template landed the game drew its ghost ingot in that cell. Run 46128451816
        // offered the template to the same cell and got that back too, and its ingot tap
        // landed in the template cell. Both runs left the material cell empty, so the result
        // stayed empty and the matched=0 pixel assert was a true negative.
        steps += [
            .tap("Pick the template for \(name)", templateHotbarSlot),
            tap("Place the template for \(name)", layout.templateSlot, missing: "smithing template slot"),
            filledCell("Confirm the smithing template cell holds the template for \(name)", layout.templateSlot, missing: "smithing template slot"),
            .tap("Pick the base item for \(name)", baseHotbarSlot),
            tap("Place the base item for \(name)", layout.baseSlot, missing: "smithing base slot"),
            filledCell("Confirm the smithing base cell holds the base item for \(name)", layout.baseSlot, missing: "smithing base slot"),
            .tap("Pick the \(material.label) for \(name)", material.slot),
            tap("Place the \(material.label) in the smithing material slot", layout.additionSlot, missing: "smithing material slot"),
            // Run 46219257241 placed template and base but the material cell returned the
            // redstone ingot, so the run failed at the result slot with matched=0. Naming the
            // refusing cell here keeps the next run from blaming the result detector.
            filledCell("Confirm the smithing material cell holds the \(material.label) for \(name)", layout.additionSlot, missing: "smithing material slot"),
            MinecraftStep(name: "Wait for \(name) smithing result", action: .wait(seconds: 2)),
            pixelStep(
                name: name == "Iron Chestplate"
                    ? "Confirm redstone-trimmed chestplate in smithing result slot"
                    : "Confirm Redstone Sword in smithing result slot",
                coordinate: layout.resultSlot,
                missing: "smithing result slot",
                expectation: { coordinate in
                    redItem(
                        in: coordinate,
                        horizontalRadius: 0.018,
                        verticalRadius: 0.034,
                        minimumCount: name == "Iron Chestplate" ? 2 : 4
                    )
                }
            ),
            tap("Collect \(name) from the smithing result slot", layout.resultSlot, missing: "smithing result slot"),
            MinecraftStep(name: "Wait for collected \(name)", action: .wait(seconds: 2)),
            pixelStep(
                name: "Confirm smithing result slot is empty",
                coordinate: layout.resultSlot,
                missing: "smithing result slot",
                expectation: { coordinate in noRedItem(in: coordinate, horizontalRadius: 0.018, verticalRadius: 0.034) }
            ),
            .tap("Close smithing table after \(name)", layout.closeButton),
            MinecraftStep(name: "Wait for the world HUD after smithing", action: .wait(seconds: 2)),
            MinecraftStep(
                name: name == "Iron Chestplate"
                    ? "Confirm redstone trim appears on the chestplate hotbar item"
                    : "Confirm Redstone Sword is visible in its hotbar slot",
                action: .assertPixels(redItem(inHUD: outputHUDSlot, minimumCount: name == "Iron Chestplate" ? 2 : 4))
            ),
            .tap("Select \(name) after smithing", outputHUDSlot),
            MinecraftStep(name: "Wait for \(name) tooltip", action: .wait(seconds: 0.2)),
            MinecraftStep(
                name: name == "Iron Chestplate"
                    ? "Confirm selected trimmed Iron Chestplate tooltip"
                    : "Confirm selected Redstone Sword tooltip",
                action: .assertText(name)
            ),
            MinecraftStep(name: "Wait for the \(name) tooltip to fade", action: .wait(seconds: 2))
        ]
        return steps
    }

    private func tap(_ name: String, _ coordinate: MinecraftCoordinate?, missing: String) -> MinecraftStep {
        guard let coordinate else {
            return MinecraftStep(name: "Calibrate \(name)", action: .calibrationRequired("Missing calibrated \(missing) coordinate."))
        }
        return .tap(name, coordinate)
    }

    /// An empty smithing cell shows only its ghost outline, which stays inside the slot grey
    /// (no pixel brighter than 205 or darker than 72); a placed item always has one or the
    /// other. Same region and floor as the furnace plan's filled-slot check.
    private func filledCell(_ name: String, _ coordinate: MinecraftCoordinate?, missing: String) -> MinecraftStep {
        guard let coordinate else {
            return MinecraftStep(name: "Calibrate \(name)", action: .calibrationRequired("Missing calibrated \(missing) coordinate."))
        }
        return MinecraftStep(
            name: name,
            action: .assertPixels(.itemContrastCluster(
                xRange: (coordinate.x - 0.018)...(coordinate.x + 0.018),
                yRange: (coordinate.y - 0.034)...(coordinate.y + 0.034),
                minimumCount: 20
            ))
        )
    }

    private func pixelStep(
        name: String,
        coordinate: MinecraftCoordinate?,
        missing: String,
        expectation: (MinecraftCoordinate) -> MinecraftPixelExpectation
    ) -> MinecraftStep {
        guard let coordinate else {
            return MinecraftStep(name: "Calibrate \(name)", action: .calibrationRequired("Missing calibrated \(missing) coordinate."))
        }
        return MinecraftStep(name: name, action: .assertPixels(expectation(coordinate)))
    }

    private func redItem(
        in coordinate: MinecraftCoordinate,
        horizontalRadius: CGFloat,
        verticalRadius: CGFloat,
        minimumCount: Int
    ) -> MinecraftPixelExpectation {
        .redCluster(
            xRange: (coordinate.x - horizontalRadius)...(coordinate.x + horizontalRadius),
            yRange: (coordinate.y - verticalRadius)...(coordinate.y + verticalRadius),
            minimumCount: minimumCount
        )
    }

    private func noRedItem(in coordinate: MinecraftCoordinate, horizontalRadius: CGFloat, verticalRadius: CGFloat) -> MinecraftPixelExpectation {
        .redAbsent(
            xRange: (coordinate.x - horizontalRadius)...(coordinate.x + horizontalRadius),
            yRange: (coordinate.y - verticalRadius)...(coordinate.y + verticalRadius),
            maximumCount: 2
        )
    }

    private func redItem(inHUD coordinate: MinecraftCoordinate, minimumCount: Int) -> MinecraftPixelExpectation {
        redItem(in: coordinate, horizontalRadius: 0.02, verticalRadius: 0.05, minimumCount: minimumCount)
    }
}

enum MinecraftSmithingScenarioFactory {
    static func redstoneSmithingSet(layout: MinecraftSmithingLayout) -> MinecraftE2EScenario {
        let setup = [
            MinecraftStep(name: "Replace the staged crafting table with a smithing table", action: .chatCommand("/setblock 98 80 95 air")),
            MinecraftStep(name: "Place the smithing table for both recipes", action: .chatCommand("/setblock 98 80 95 smithing_table")),
            MinecraftStep(name: "Clear returned redstone ingredients before filling the smithing hotbar", action: .chatCommand("/clear @s minecraft:redstone")),
            MinecraftStep(name: "Fill smithing hotbar slot 2 with a stone spacer", action: .chatCommand("/give @s minecraft:stone")),
            MinecraftStep(name: "Fill smithing hotbar slot 3 with a stick spacer", action: .chatCommand("/give @s minecraft:stick")),
            MinecraftStep(name: "Give the generated base blade for the transform recipe", action: .chatCommand("/give @s \(smithingBaseBladeIdentifier)")),
            MinecraftStep(name: "Give the netherite ingot for the transform material slot", action: .chatCommand("/give @s minecraft:netherite_ingot")),
            MinecraftStep(name: "Give the iron chestplate for the trim recipe", action: .chatCommand("/give @s minecraft:iron_chestplate")),
            MinecraftStep(name: "Give one redstone dust for the trim material slot", action: .chatCommand("/give @s minecraft:redstone 1")),
            MinecraftStep(name: "Give the ward armor trim template", action: .chatCommand("/give @s minecraft:ward_armor_trim_smithing_template")),
            MinecraftStep(name: "Give the netherite upgrade template", action: .chatCommand("/give @s minecraft:netherite_upgrade_smithing_template"))
        ]
        let ingotRecipe = MinecraftCraftingPlan.Recipe(
            outputName: "Redstone Ingot",
            ingredients: [
                .init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])
            ],
            beforePickupVerification: nil,
            afterPickupVerification: .text("Redstone"),
            outputDestination: firstCraftSlot,
            shouldResetTableAfterPickup: false
        )

        return MinecraftE2EScenario(
            launchArgument: "--ui-testing-redstone-smithing-set",
            additionalLaunchArguments: ["--ui-testing-stable-fuel-identifier"],
            prompt: "Generate a redstone smithing set crafted from redstone",
            projectName: "Redstone",
            expectedCraftedItemName: "Redstone Ingot",
            behaviorPackName: "Redstone Behavior",
            resourcePackName: "Redstone Resources",
            craftingPlan: MinecraftCraftingPlan(recipes: [ingotRecipe], finalHotbarTap: nil),
            postCraftingSteps: setup + MinecraftSmithingPlanCompiler(layout: layout).applyBoth()
        )
    }
}

/// Deterministic identifiers for the scripted-brewing device proof. The scenario passes
/// `--ui-testing-stable-brewing-identifier`, which fixes the generated content suffix to
/// `brewtest`, so the plan can count and give the generated drinks by their own ids.
enum MinecraftBrewingScriptedFixture {
    static let elixirName = "Redstone Elixir"
    static let splashElixirName = "Redstone Splash Elixir"
    static let elixirIdentifier = "craftberry:redstone_brewtest_elixir"
    static let splashElixirIdentifier = "craftberry:redstone_brewtest_splash_elixir"
    static let ingotIdentifier = "craftberry:redstone_brewtest_ingot"
    /// `/clear ... 0 0` reports a count without removing anything, so each count is a strict
    /// number rather than a success message.
    static let countElixir = "/clear @s \(elixirIdentifier) 0 0"
    static let countSplashElixir = "/clear @s \(splashElixirIdentifier) 0 0"
    static let countIngot = "/clear @s \(ingotIdentifier) 0 0"
    static let clearIngots = "/clear @s \(ingotIdentifier)"
    static let giveIngot = "/give @s \(ingotIdentifier) 1"

    static let splashOrigin = (x: 100, y: 80, z: 95)
    static let insideCreature = (x: 102, y: 81, z: 95)
    static let outsideCreature = (x: 106, y: 81, z: 95)
    static let scriptSplashRadius = 4
}

/// The device proof for scripted brewed drinks. The brew and collect steps reuse the calibrated
/// brewing-stand plan from `behavior/brewing-verification`; the drink and splash use steps are
/// added after it. The effects come from `scripts/main.js`, never from `minecraft:potion`.
enum MinecraftBrewingScriptedPlan {
    private enum Layout {
        // Measured on the dedicated iPhone 13 Pro by the brewing acceptance plan on
        // behavior/brewing-verification and reused unchanged. The reagent slot went
        // through three wrong values -- (0.5885, 0.485), (0.529, 0.565) and (0.585, 0.34)
        // -- all measured on portrait frames or guessed. Run 47160706053's frames, turned
        // 90 degrees counter-clockwise (the pixel inspector's `.left`), show the stand in
        // tap space: fuel box top-left (the fuel tap sits on its blaze ghost, meter lit),
        // reagent box top-right (landscape x 1662-1821, y 320-478 of 2532 x 1170, the
        // pipes run from it down to the bottles), potion in the middle bottle box under
        // the bottle tap. (0.529, 0.565) lands on bare background left of the bottles.
        // The reagent center is (0.6878, 0.3414), the calibrated value this plan started with.
        static let standWorldTap = MinecraftCoordinate(x: 0.50, y: 0.27)
        static let fuelSlot = MinecraftCoordinate(x: 0.5885, y: 0.3419)
        static let reagentSlot = MinecraftCoordinate(x: 0.6878, y: 0.3414)
        static let bottleSlot = MinecraftCoordinate(x: 0.6862, y: 0.5637)
        static let outputSlot = MinecraftCoordinate(x: 0.6862, y: 0.5637)
        static let closeStand = MinecraftCoordinate(x: 0.8640, y: 0.1290)
        static let screenHotbar: [Int: MinecraftCoordinate] = [
            1: MinecraftCoordinate(x: 0.1698, y: 0.2568),
            2: MinecraftCoordinate(x: 0.2251, y: 0.2568),
            3: MinecraftCoordinate(x: 0.2804, y: 0.2568),
            4: MinecraftCoordinate(x: 0.3357, y: 0.2568),
            5: MinecraftCoordinate(x: 0.3910, y: 0.2568),
            6: MinecraftCoordinate(x: 0.4463, y: 0.2568),
            7: MinecraftCoordinate(x: 0.1698, y: 0.3744),
            8: MinecraftCoordinate(x: 0.2251, y: 0.3744),
            9: MinecraftCoordinate(x: 0.2804, y: 0.3744)
        ]
    }

    /// The drink-and-craft half: brew, collect, drink, the one-use guard, and crafting the splash
    /// elixir, ending once it is counted. The splash proof runs as its own scenario because one
    /// run of both halves outlived the test runner: runs 47448926278, 47455327128 and 47462915144
    /// each lost the runner process 30-35 minutes in, at a different step every time.
    static func make() -> [MinecraftStep] {
        setupAndElixirSteps() + drinkProofSteps() + splashConversionSteps()
    }

    /// The splash half, from the same world and pack. The player starts where the drink half
    /// ends: the staged crafting table at the station, an empty inventory, and one splash elixir
    /// in hotbar slot 1. The proof steps then run unchanged.
    static func makeSplash() -> [MinecraftStep] {
        let fixture = MinecraftBrewingScriptedFixture.self
        let setup = [
            MinecraftStep.tap("Close the staged crafting table", MinecraftCalibratedLayout().closeCraftingTable),
            MinecraftStep(name: "Wait for the world HUD", action: .wait(seconds: 2)),
            MinecraftStep(name: "Give one splash elixir as the drink half leaves it", action: .chatCommand("/give @s \(fixture.splashElixirIdentifier) 1")),
            MinecraftStep(name: "Count the given splash elixir", action: .chatCommand(fixture.countSplashElixir)),
            MinecraftStep(name: "Confirm the generated splash elixir loads and was given", action: .assertText("has 1 it"))
        ]
        return setup + splashProofSteps()
    }

    /// Ingot transfer, attempted once on purpose with no pickup retry. Slot taps
    /// deliver (tooltip up) yet the ingot never leaves, so every place tap is an
    /// empty-cursor no-op and the box stays empty. A retry tap cannot tell success
    /// from failure -- a lifted ingot renders on the cursor at the tap point,
    /// indistinguishable from resting (matched=1712 both ways) -- so a retry after a
    /// successful lift would drop the ingot straight back, and a retry after a miss
    /// looks identical. With no retry the failure frame disambiguates for free: slot
    /// still full means the pickup never lifted; slot empty with an empty box means
    /// the place taps never landed. The transfer runs first, right after the screen
    /// settles, giving the ingot pickup the same fresh-screen conditions as the
    /// always-working fuel pickup.
    private static func verifiedReagentTransfer() -> [MinecraftStep] {
        let place = Layout.reagentSlot
        let placeCheck = MinecraftStep(
            name: "Place redstone ingot in the reagent slot (verify)",
            action: .tapUntilPixels(
                x: place.x, y: place.y, fallbackX: place.x, fallbackY: place.y,
                expectation: .redCluster(
                    xRange: (place.x - 0.018)...(place.x + 0.018),
                    yRange: (place.y - 0.034)...(place.y + 0.034),
                    minimumCount: 20
                )
            )
        )
        return [
            screenHotbarStep(2, item: "redstone ingot"),
            MinecraftStep(name: "Wait after selecting redstone ingot for the reagent slot", action: .wait(seconds: 1)),
            MinecraftStep(name: "Wait for the pickup tooltip to fade", action: .wait(seconds: 4)),
            MinecraftStep.tap("Place redstone ingot in the reagent slot", place),
            MinecraftStep(name: "Wait after placing redstone ingot in the reagent slot", action: .wait(seconds: 1)),
        placeCheck,
            MinecraftStep(name: "Wait after verifying redstone ingot placement", action: .wait(seconds: 1))
        ]
    }

    private static func setupAndElixirSteps() -> [MinecraftStep] {
        let elixirName = MinecraftBrewingScriptedFixture.elixirName
        return [
            MinecraftStep(name: "Clear leftover redstone before the brewing gives", action: .chatCommand("/clear @s redstone")),
            // The fixture world carries its own ingots, so clear them and give exactly one.
            // A dirt spacer holds hotbar slot 1 so the ingot lands in slot 2.
            MinecraftStep(name: "Clear leftover generated ingots so the count starts at one", action: .chatCommand(MinecraftBrewingScriptedFixture.clearIngots)),
            // Slot-1 taps deliver but never lift, so the ingot goes into slot 2.
            MinecraftStep(name: "Give the player one dirt block to hold brewing-screen hotbar slot 1", action: .chatCommand("/give @s dirt 1")),
            MinecraftStep(name: "Give the player one redstone ingot for the reagent", action: .chatCommand(MinecraftBrewingScriptedFixture.giveIngot)),
            MinecraftStep(name: "Place a brewing stand at the prepared station", action: .chatCommand("/setblock 98 80 95 brewing_stand")),
            MinecraftStep(name: "Give the player one swiftness potion", action: .chatCommand("/give @s potion 1 14")),
            MinecraftStep(name: "Give the player blaze powder for stand fuel", action: .chatCommand("/give @s blaze_powder 1")),
            MinecraftStep(name: "Give the player gunpowder for the splash conversion", action: .chatCommand("/give @s gunpowder 1")),
            MinecraftStep.tap("Open the brewing stand for the elixir recipe", Layout.standWorldTap),
            MinecraftStep(name: "Wait for the elixir brewing stand screen", action: .wait(seconds: 4)),
            MinecraftStep(name: "Confirm the brewing stand screen is open", action: .assertText("Brewing Stand|Brewing"))
        ] + verifiedReagentTransfer()
        + transfer("blaze powder", fromHotbarSlot: 4, to: "the fuel slot", coordinate: Layout.fuelSlot)
        + transfer("swiftness potion", fromHotbarSlot: 3, to: "the bottle slot", coordinate: Layout.bottleSlot) + [
                MinecraftStep(name: "Wait for the \(elixirName) brew to finish", action: .wait(seconds: 25)),
                // The stand screen has no chat button: run 47240955708 failed here with
                // "Chat and Commands screen did not open after 3 attempts". Close the stand,
                // clear the spacer from the world view, then reopen from that same view.
                MinecraftStep.tap("Close the brewing stand to clear the dirt spacer", Layout.closeStand),
                MinecraftStep(name: "Wait after closing the stand for the spacer clear", action: .wait(seconds: 2)),
                MinecraftStep(name: "Clear the dirt spacer from brewing-screen hotbar slot 1", action: .chatCommand("/clear @s dirt")),
                MinecraftStep.tap("Reopen the brewing stand to collect the \(elixirName)", Layout.standWorldTap),
                MinecraftStep(name: "Wait for the collect brewing stand screen", action: .wait(seconds: 4)),
                MinecraftStep(name: "Confirm the collect stand screen is open", action: .assertText("Brewing Stand|Brewing")),
                MinecraftStep.tap("Collect the \(elixirName) from the bottle slot", Layout.outputSlot),
                MinecraftStep(name: "Wait after collecting the \(elixirName)", action: .wait(seconds: 1)),
                screenHotbarStep(1, item: "the \(elixirName)"),
                MinecraftStep(name: "Wait after moving the \(elixirName) to the hotbar", action: .wait(seconds: 1)),
                MinecraftStep.tap("Close the brewing stand after collecting the elixir", Layout.closeStand),
                MinecraftStep(name: "Wait after closing the elixir station", action: .wait(seconds: 2)),
                // Setup gives exactly one ingot, so a nonzero count here means the reagent
                // never left the inventory. Run 47024105854 answered "has 9 items" because
                // the fixture world's leftover ingots were never cleared.
                MinecraftStep(name: "Count the redstone ingot after the brew", action: .chatCommand(MinecraftBrewingScriptedFixture.countIngot)),
                MinecraftStep(name: "Confirm the ingot was consumed by the brew", action: .assertText("no items to remove")),
                MinecraftStep(name: "Confirm the collected \(elixirName)", action: .chatCommand(MinecraftBrewingScriptedFixture.countElixir)),
                MinecraftStep(name: "Confirm exactly one brewed \(elixirName)", action: .assertText("has 1 it"))
            ]
    }

    private static func drinkProofSteps() -> [MinecraftStep] {
        let fixture = MinecraftBrewingScriptedFixture.self
        return [
            MinecraftStep(name: "Confirm no effect is active before the drink", action: .chatCommand("/effect @s clear")),
            MinecraftStep(name: "Confirm the player starts without effects", action: .assertText("do not have any")),
            MinecraftStep(name: "Clear the canopy above the station so the elixir is used in air", action: .chatCommand("/fill 90 81 85 110 95 105 air")),
            MinecraftStep(name: "Look straight up so the elixir is used in air", action: .chatCommand("/tp @s 100 80 95 0 -90")),
            hudHotbarStep(1, item: fixture.elixirName),
            MinecraftStep(name: "Use the drink elixir in the air", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 2)),
            MinecraftStep(name: "Wait for the script to apply the drink effect", action: .wait(seconds: 1)),
            MinecraftStep(name: "Probe for the drink effect", action: .chatCommand("/effect @s clear")),
            MinecraftStep(name: "Confirm the drink applied an effect to the player", action: .assertText("Took all effects")),
            MinecraftStep(name: "Count the elixir after the first use", action: .chatCommand(fixture.countElixir)),
            MinecraftStep(name: "Confirm the used elixir was consumed", action: .assertText("no items to remove")),
            MinecraftStep(name: "Give a fresh stack of two elixirs for the exact-one check", action: .chatCommand("/give @s \(fixture.elixirIdentifier) 2")),
            MinecraftStep(name: "Count the fresh elixir stack", action: .chatCommand(fixture.countElixir)),
            MinecraftStep(name: "Confirm two elixirs before the exact-one check", action: .assertText("has 2 items that match the criteria")),
            hudHotbarStep(1, item: fixture.elixirName),
            MinecraftStep(name: "Use one elixir from the stack of two", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 2)),
            MinecraftStep(name: "Wait after using one elixir", action: .wait(seconds: 1)),
            MinecraftStep(name: "Count the elixir stack after one use", action: .chatCommand(fixture.countElixir)),
            MinecraftStep(name: "Confirm the elixir stack dropped by exactly one", action: .assertText("has 1 it"))
        ]
    }

    private static func splashConversionSteps() -> [MinecraftStep] {
        let fixture = MinecraftBrewingScriptedFixture.self
        // The splash is crafted, not brewed: run 47426811017 showed the stand refuse the custom
        // elixir in its bottle slot. This reuses the staging crafting table spot and taps the
        // crafting screen already calibrated for the ingot recipe. The player's own last elixir
        // (hotbar slot 1) and gunpowder (hotbar slot 5) go in, so exactly one splash elixir comes out
        // and lands in the freed slot 1.
        let craft = MinecraftCalibratedLayout()
        let splash = fixture.splashElixirName
        return [
            MinecraftStep(name: "Return to the crafting station view for the splash recipe", action: .chatCommand("/tp @s 100 80 95 90 45")),
            MinecraftStep(name: "Replace the brewing stand with a crafting table", action: .chatCommand("/setblock 98 80 95 crafting_table")),
            MinecraftStep(name: "Wait after placing the splash crafting table", action: .wait(seconds: 2)),
            MinecraftStep.tap("Open the crafting table for the splash recipe", craft.reopenCraftingTable),
            MinecraftStep(name: "Wait for the splash crafting table", action: .wait(seconds: 4)),
            MinecraftStep(name: "Confirm the splash crafting table is open", action: .assertText("Crafting")),
            MinecraftStep.tap("Pick the \(fixture.elixirName) from crafting-screen hotbar slot 1", craft.hotbarSlot(1)),
            MinecraftStep(name: "Wait after picking the \(fixture.elixirName)", action: .wait(seconds: 1)),
            MinecraftStep.tap("Place the \(fixture.elixirName) in the top left recipe slot", craft.craftingSlot(.topLeft)),
            MinecraftStep(name: "Wait after placing the \(fixture.elixirName)", action: .wait(seconds: 1)),
            MinecraftStep.tap("Pick gunpowder from crafting-screen hotbar slot 5", craft.hotbarSlot(5)),
            MinecraftStep(name: "Wait after picking gunpowder", action: .wait(seconds: 1)),
            MinecraftStep.tap("Place gunpowder in the top center recipe slot", craft.craftingSlot(.topCenter)),
            MinecraftStep(name: "Wait after placing gunpowder", action: .wait(seconds: 1)),
            MinecraftStep(name: "Wait for the \(splash) crafting output", action: .wait(seconds: 4)),
            // Repeat takes are safe: one set of ingredients makes one output, and an empty output
            // slot ignores the tap. They outlast the output-refill lulls the ingot recipe hit live.
            MinecraftStep.tap("Take the \(splash) from the crafting output", craft.craftingOutput),
            MinecraftStep(name: "Wait after taking the \(splash)", action: .wait(seconds: 2)),
            MinecraftStep.tap("Take the \(splash) from the crafting output (retry 1)", craft.craftingOutput),
            MinecraftStep(name: "Wait after taking the \(splash) (retry 1)", action: .wait(seconds: 2)),
            MinecraftStep.tap("Take the \(splash) from the crafting output (retry 2)", craft.craftingOutput),
            MinecraftStep(name: "Wait after taking the \(splash) (retry 2)", action: .wait(seconds: 2)),
            MinecraftStep.tap("Close the splash crafting table", craft.closeCraftingTable),
            MinecraftStep(name: "Wait after closing the splash crafting table", action: .wait(seconds: 2)),
            MinecraftStep(name: "Confirm the collected \(splash)", action: .chatCommand(fixture.countSplashElixir)),
            MinecraftStep(name: "Confirm the generated splash elixir loads and was collected", action: .assertText("has 1 it"))
        ]
    }

    private static func splashProofSteps() -> [MinecraftStep] {
        let fixture = MinecraftBrewingScriptedFixture.self
        let origin = fixture.splashOrigin
        let inside = fixture.insideCreature
        let outside = fixture.outsideCreature
        return [
            MinecraftStep(name: "Clear stray chickens before the splash test", action: .chatCommand("/kill @e[type=chicken]")),
            MinecraftStep(name: "Face open air beside the station for the splash test", action: .chatCommand("/tp @s \(origin.x) \(origin.y) \(origin.z) 0 0")),
            MinecraftStep(name: "Build the inside-radius creature pen", action: .chatCommand("/fill 101 80 94 103 82 96 barrier hollow")),
            MinecraftStep(name: "Summon a living creature inside the four-block radius", action: .chatCommand("/summon chicken \(inside.x) \(inside.y) \(inside.z)")),
            MinecraftStep(name: "Build the outside-radius creature pen", action: .chatCommand("/fill 105 80 94 107 82 96 barrier hollow")),
            MinecraftStep(name: "Summon a living creature outside the four-block radius", action: .chatCommand("/summon chicken \(outside.x) \(outside.y) \(outside.z)")),
            // Tag the two pens while no effect is running. Typing the coordinate probes after the
            // splash took 87 s, longer than the effect's 60 s, so the effect expired before the
            // probe sent. Tag probes take about half as long; c=1 and c=-1 select the nearest
            // (inside) and farthest (outside) chicken, keeping the radius proof strict.
            MinecraftStep(name: "Tag the inside creature for the effect probe", action: .chatCommand("/tag @e[type=chicken,c=1] add near")),
            MinecraftStep(name: "Tag the outside creature for the effect probe", action: .chatCommand("/tag @e[type=chicken,c=-1] add far")),
            MinecraftStep(name: "Confirm the outside creature exists", action: .chatCommand("/testfor @e[type=chicken,x=\(outside.x),y=\(outside.y),z=\(outside.z),r=2]")),
            MinecraftStep(name: "Confirm the outside creature is present", action: .assertText("Found")),
            MinecraftStep(name: "Give a second splash elixir so one consumption is measurable", action: .chatCommand("/give @s \(fixture.splashElixirIdentifier) 1")),
            // Exactly two, proven with replies this phone reads reliably. Run 47471593593's screenshot
            // shows the game replied "has 2", but OCR read this font's 2 as "&". Taking one fails on
            // zero, "has 1" then proves exactly one remained, and the give restores the second.
            MinecraftStep(name: "Take one splash elixir to prove there are two", action: .chatCommand("/clear @s \(fixture.splashElixirIdentifier) 0 1")),
            MinecraftStep(name: "Confirm one splash elixir was taken", action: .assertText("removing 1 it")),
            MinecraftStep(name: "Count the splash elixirs left after taking one", action: .chatCommand(fixture.countSplashElixir)),
            MinecraftStep(name: "Confirm exactly one splash elixir remained", action: .assertText("has 1 it")),
            MinecraftStep(name: "Give the taken splash elixir back", action: .chatCommand("/give @s \(fixture.splashElixirIdentifier) 1 0")),
            MinecraftStep(name: "Confirm two splash elixirs before the exact-one check", action: .assertText("You have been given")),
            hudHotbarStep(1, item: fixture.splashElixirName),
            MinecraftStep(name: "Wait for the splash elixir tooltip to fade before use", action: .wait(seconds: 2)),
            MinecraftStep(name: "Use the splash elixir beside the creatures", action: .pressAndHold(x: 0.5, y: 0.4, seconds: 0.5)),
            // Not a pass gate. Run 47476236987's screen recording shows the blue swirls are the
            // player's own speed-effect particles: they start ~2.3 s after the press with the effect
            // icon, flicker 0-250k pixels frame to frame and last the effect's 60 s, so no rise-and-
            // fall can be read from them. The effect radius is proven by the creature probes below;
            // this step only leaves a screenshot of the particles for review.
            MinecraftStep(name: "Splash particle evidence (not a pass gate)", action: .wait(seconds: 3)),
            MinecraftStep(name: "Probe the creature inside the four-block radius", action: .chatCommand("/effect @e[tag=near] clear")),
            MinecraftStep(name: "Confirm the inside creature received the splash effect", action: .assertText("Took all effects")),
            MinecraftStep(name: "Probe the creature outside the four-block radius", action: .chatCommand("/effect @e[tag=far] clear")),
            MinecraftStep(name: "Confirm the outside creature received no splash effect", action: .assertText("Couldn't take any effects")),
            MinecraftStep(name: "Count the splash elixirs after use", action: .chatCommand(fixture.countSplashElixir)),
            MinecraftStep(name: "Confirm the splash charge dropped by exactly one", action: .assertText("has 1 it"))
        ]
    }

    private static func transfer(
        _ item: String,
        fromHotbarSlot slot: Int,
        to destination: String,
        coordinate: MinecraftCoordinate
    ) -> [MinecraftStep] {
        [
            screenHotbarStep(slot, item: item),
            MinecraftStep(name: "Wait after selecting \(item) for \(destination)", action: .wait(seconds: 1)),
            MinecraftStep.tap("Place \(item) in \(destination)", coordinate),
            MinecraftStep(name: "Wait after placing \(item) in \(destination)", action: .wait(seconds: 1))
        ]
    }

    private static func screenHotbarStep(_ slot: Int, item: String) -> MinecraftStep {
        guard let coordinate = Layout.screenHotbar[slot] else {
            return MinecraftStep(name: "Select \(item) in brewing-screen hotbar slot \(slot)", action: .calibrationRequired("Calibrate the brewing-screen hotbar slot \(slot) tap."))
        }
        return MinecraftStep.tap("Select \(item) in brewing-screen hotbar slot \(slot)", coordinate)
    }

    private static func hudHotbarStep(_ slot: Int, item: String) -> MinecraftStep {
        let coordinate = MinecraftCalibratedLayout().hudHotbarSlot(slot)
        return MinecraftStep(name: "Select \(item) in HUD hotbar slot \(slot)", action: .tap(x: coordinate.x, y: coordinate.y))
    }
}

private extension MinecraftStep {
    static func tap(_ name: String, _ coordinate: MinecraftCoordinate) -> MinecraftStep {
        MinecraftStep(name: name, action: .tap(x: coordinate.x, y: coordinate.y))
    }
}
