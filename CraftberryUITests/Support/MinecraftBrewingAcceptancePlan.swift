import Foundation

/// Coordinate set for the brewing-stand gameplay check.
///
/// The station UI is not represented in Minecraft's accessibility tree. Leave
/// every point nil until it has been observed on the calibrated iPhone; the
/// plan then stops with a named calibration requirement instead of guessing.
struct MinecraftBrewingAcceptanceLayout {
    var standWorldTap: MinecraftCoordinate?
    var fuelSlot: MinecraftCoordinate?
    var reagentSlot: MinecraftCoordinate?
    var bottleSlot: MinecraftCoordinate?
    var outputSlot: MinecraftCoordinate?
    var closeStand: MinecraftCoordinate?
    var brewingScreenHotbarSlots: [Int: MinecraftCoordinate]

    static let uncalibrated = MinecraftBrewingAcceptanceLayout(
        standWorldTap: nil,
        fuelSlot: nil,
        reagentSlot: nil,
        bottleSlot: nil,
        outputSlot: nil,
        closeStand: nil,
        brewingScreenHotbarSlots: [:]
    )

    /// First measured touch target on the dedicated iPhone 13 Pro.
    /// standWorldTap is the centre of the brewing stand's yellow column in the
    /// staged world view. Run 46206430873 showed the previous value (0.72, 0.47)
    /// landing on the grass right of the stand, so the stand UI never opened; the
    /// stand spans x 0.44...0.57 and y 0.06...0.49 of that run's world view, and
    /// this point is its column between the two arms.
    ///
    /// The station slots and screen hotbar are measured from run 46345503412
    /// (f2ec08a) screenshots and confirmed by that run's placements: the blaze
    /// powder sat in the top-left fuel square, the water bottle in the
    /// bottom-centre bottle square, and the ingot in the top-right reagent
    /// square. The close X is measured from the same panel. The screen hotbar is
    /// the 6-wide cell grid, with slots 7...9 on its second row.
    /// The only inferred value is the hotbar slot after the elixir restore: the
    /// give fills the lowest free slot, which was slot 1 in f2ec08a.
    /// shortcut: panel geometry fixed for the iPhone 13 Pro; re-measure if the
    /// Minecraft UI scale changes.
    static let deviceCalibrated = MinecraftBrewingAcceptanceLayout(
        standWorldTap: MinecraftCoordinate(x: 0.50, y: 0.27),
        fuelSlot: MinecraftCoordinate(x: 0.5885, y: 0.3419),
        reagentSlot: MinecraftCoordinate(x: 0.6878, y: 0.3414),
        bottleSlot: MinecraftCoordinate(x: 0.6862, y: 0.5637),
        outputSlot: MinecraftCoordinate(x: 0.6862, y: 0.5637),
        closeStand: MinecraftCoordinate(x: 0.8640, y: 0.1290),
        brewingScreenHotbarSlots: [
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
    )
}

enum MinecraftBrewingAcceptanceFixture {
    static let materialName = "Craftberry Brewing E2E"
    static let ingotName = "\(materialName) Ingot"
    static let elixirName = "\(materialName) Elixir"
    static let launchArgument = "--ui-testing-brewing-verification-set"
    static let prompt = "Generate the Craftberry Brewing E2E brewing set from redstone"
    static let behaviorPackName = "\(materialName) Behavior"
    static let resourcePackName = "\(materialName) Resources"

    /// The elixir is a vanilla potion override, so the clear/give presence check
    /// names the potion and its swiftness data value. Pack UUIDs still change per run.
    static let elixirIdentifier = "minecraft:potion"
    /// Swiftness (Speed I) is potion data 14 on Bedrock.
    static let elixirPotionData = 14
    static let clearElixirCommand = "/clear @s \(elixirIdentifier)"
    static let regiveElixirCommand = "/give @s \(elixirIdentifier) 1 \(elixirPotionData)"
}

enum MinecraftBrewingAcceptancePlan {
    static func make(layout: MinecraftBrewingAcceptanceLayout = .uncalibrated) -> [MinecraftStep] {
        var steps: [MinecraftStep] = [
            // The craft returns four redstone stacks to the hotbar; they push the
            // potion/blaze/gunpowder gives to slots 6...8. Clear them so the plan's
            // slot 1...4 mapping stays true.
            MinecraftStep(name: "Clear leftover redstone before the brewing gives", action: .chatCommand("/clear @s redstone")),
            MinecraftStep(name: "Place a brewing stand at the prepared station", action: .chatCommand("/setblock 98 80 95 brewing_stand")),
            MinecraftStep(name: "Give the player one swiftness potion", action: .chatCommand("/give @s potion 1 \(MinecraftBrewingAcceptanceFixture.elixirPotionData)")),
            MinecraftStep(name: "Give the player blaze powder for stand fuel", action: .chatCommand("/give @s blaze_powder 1")),
            MinecraftStep(name: "Give the player gunpowder for the splash conversion", action: .chatCommand("/give @s gunpowder 1")),
            calibratedTap(
                "Open the brewing stand for the elixir recipe",
                coordinate: layout.standWorldTap,
                reason: "Calibrate the brewing stand world tap against the visible stand before opening its interface."
            ),
            MinecraftStep(name: "Wait for the elixir brewing stand screen", action: .wait(seconds: 4)),
            // Two-word title: fall back to "Brewing" if Vision splits the title across OCR lines.
            MinecraftStep(name: "Confirm the brewing stand screen is open", action: .assertText("Brewing Stand|Brewing"))
        ]

        steps += elixirSteps(layout: layout)
        steps.append(calibratedTap(
            "Reopen the brewing stand for the splash conversion",
            coordinate: layout.standWorldTap,
            reason: "Calibrate the brewing stand world tap against the visible stand before opening its interface."
        ))
        steps.append(MinecraftStep(name: "Wait for the splash-conversion brewing stand screen", action: .wait(seconds: 4)))
        steps.append(MinecraftStep(name: "Confirm the splash-conversion stand screen is open", action: .assertText("Brewing Stand|Brewing")))
        steps += splashSteps(layout: layout)

        return steps
    }

    private static func elixirSteps(layout: MinecraftBrewingAcceptanceLayout) -> [MinecraftStep] {
        let ingotName = MinecraftBrewingAcceptanceFixture.ingotName
        let elixirName = MinecraftBrewingAcceptanceFixture.elixirName
        return transfer("blaze powder", fromHotbarSlot: 3, to: "the fuel slot", coordinate: layout.fuelSlot, reason: "Calibrate the brewing stand fuel slot.", layout: layout) +
        transfer("swiftness potion", fromHotbarSlot: 2, to: "the bottle slot", coordinate: layout.bottleSlot, reason: "Calibrate one brewing stand bottle slot.", layout: layout) +
        transfer(ingotName, fromHotbarSlot: 1, to: "the reagent slot", coordinate: layout.reagentSlot, reason: "Calibrate the brewing stand reagent slot.", layout: layout) + [
            MinecraftStep(name: "Wait for the \(elixirName) brew to finish", action: .wait(seconds: 25)),
            calibratedTap("Collect the \(elixirName) from the bottle slot", coordinate: layout.outputSlot, reason: "Calibrate the brewing stand output slot before collecting the elixir."),
            MinecraftStep(name: "Wait after collecting the \(elixirName)", action: .wait(seconds: 1)),
            // One tap on a container slot picks the item up; a second tap on an empty
            // hotbar cell puts it in the inventory. Without this the elixir stays held
            // and the close loses it, so the clear finds nothing.
            calibratedTap(
                "Place the collected \(elixirName) in brewing-screen hotbar slot 1",
                coordinate: layout.brewingScreenHotbarSlots[1],
                reason: "Calibrate the brewing-screen hotbar slot 1 tap."
            ),
            MinecraftStep(name: "Wait after moving the \(elixirName) to the hotbar", action: .wait(seconds: 1)),
            calibratedTap("Close the brewing stand after collecting the elixir", coordinate: layout.closeStand, reason: "Calibrate the brewing stand close control before returning to the world."),
            MinecraftStep(name: "Wait after closing the elixir station", action: .wait(seconds: 2)),
            // A tooltip can miss a long custom name, and an empty slot looks the same as a
            // correct one. Clear the potion instead: a successful clear answers
            // "Cleared the inventory ... removing 1 items", not "Removed 1".
            MinecraftStep(name: "Confirm the collected \(elixirName)", action: .chatCommand(MinecraftBrewingAcceptanceFixture.clearElixirCommand)),
            MinecraftStep(name: "Confirm the elixir was collected", action: .assertText("removing 1 item")),
            MinecraftStep(name: "Restore the collected elixir for the splash recipe", action: .chatCommand(MinecraftBrewingAcceptanceFixture.regiveElixirCommand)),
            MinecraftStep(name: "Wait after restoring the elixir", action: .wait(seconds: 1))
        ]
    }

    private static func splashSteps(layout: MinecraftBrewingAcceptanceLayout) -> [MinecraftStep] {
        let elixirName = MinecraftBrewingAcceptanceFixture.elixirName
        return transfer(elixirName, fromHotbarSlot: 1, to: "the bottle slot", coordinate: layout.bottleSlot, reason: "Calibrate one brewing stand bottle slot.", layout: layout) +
        transfer("gunpowder", fromHotbarSlot: 4, to: "the reagent slot", coordinate: layout.reagentSlot, reason: "Calibrate the brewing stand reagent slot.", layout: layout) + [
            MinecraftStep(name: "Wait for the splash conversion to finish", action: .wait(seconds: 25)),
            calibratedTap("Collect the Splash Potion from the bottle slot", coordinate: layout.outputSlot, reason: "Calibrate the brewing stand output slot before collecting the splash potion."),
            MinecraftStep(name: "Wait after collecting the Splash Potion", action: .wait(seconds: 1)),
            // One tap picks the splash up; put it in the hotbar before closing so the
            // close cannot drop it, matching the elixir collection.
            calibratedTap(
                "Place the collected Splash Potion in brewing-screen hotbar slot 1",
                coordinate: layout.brewingScreenHotbarSlots[1],
                reason: "Calibrate the brewing-screen hotbar slot 1 tap."
            ),
            MinecraftStep(name: "Wait after moving the Splash Potion to the hotbar", action: .wait(seconds: 1)),
            calibratedTap("Close the brewing stand after collecting the splash output", coordinate: layout.closeStand, reason: "Calibrate the brewing stand close control before returning to the world."),
            MinecraftStep(name: "Wait after closing the splash station", action: .wait(seconds: 2)),
            hudHotbarTap(1, item: "Splash Potion"),
            MinecraftStep(name: "Wait for the Splash Potion tooltip", action: .wait(seconds: 0.2)),
            MinecraftStep(name: "Confirm the collected Splash Potion", action: .assertText("Splash Potion")),
            MinecraftStep(name: "Wait for the Splash Potion tooltip to fade", action: .wait(seconds: 2))
        ]
    }

    // Six inputs: the item, its hotbar slot, the destination slot, the
    // calibrated coordinate and reason for that one tap, and the layout that
    // supplies the brewing-screen hotbar slot. Grouping them would hide which
    // coordinate each call calibrates.
    // swiftlint:disable:next function_parameter_count
    private static func transfer(
        _ item: String,
        fromHotbarSlot slot: Int,
        to destination: String,
        coordinate: MinecraftCoordinate?,
        reason: String,
        layout: MinecraftBrewingAcceptanceLayout
    ) -> [MinecraftStep] {
        [
            screenHotbarTap(slot, item: item, layout: layout),
            MinecraftStep(name: "Wait after selecting \(item) for \(destination)", action: .wait(seconds: 1)),
            calibratedTap("Place \(item) in \(destination)", coordinate: coordinate, reason: reason),
            MinecraftStep(name: "Wait after placing \(item) in \(destination)", action: .wait(seconds: 1))
        ]
    }

    private static func screenHotbarTap(_ slot: Int, item: String, layout: MinecraftBrewingAcceptanceLayout) -> MinecraftStep {
        calibratedTap(
            "Select \(item) in brewing-screen hotbar slot \(slot)",
            coordinate: layout.brewingScreenHotbarSlots[slot],
            reason: "Calibrate the brewing-screen hotbar slot \(slot) tap."
        )
    }

    private static func hudHotbarTap(_ slot: Int, item: String) -> MinecraftStep {
        let coordinate = MinecraftCalibratedLayout().hudHotbarSlot(slot)
        return MinecraftStep(name: "Select collected \(item) in HUD hotbar slot \(slot)", action: .tap(x: coordinate.x, y: coordinate.y))
    }

    private static func calibratedTap(_ name: String, coordinate: MinecraftCoordinate?, reason: String) -> MinecraftStep {
        guard let coordinate else {
            return MinecraftStep(name: name, action: .calibrationRequired(reason))
        }
        return MinecraftStep(name: name, action: .tap(x: coordinate.x, y: coordinate.y))
    }
}

extension MinecraftE2EScenario {
    static let craftberryBrewingVerification = MinecraftE2EScenario(
        launchArgument: MinecraftBrewingAcceptanceFixture.launchArgument,
        additionalLaunchArguments: ["--ui-testing-stable-brewing-identifier"],
        prompt: MinecraftBrewingAcceptanceFixture.prompt,
        projectName: MinecraftBrewingAcceptanceFixture.materialName,
        expectedCraftedItemName: MinecraftBrewingAcceptanceFixture.elixirName,
        behaviorPackName: MinecraftBrewingAcceptanceFixture.behaviorPackName,
        resourcePackName: MinecraftBrewingAcceptanceFixture.resourcePackName,
        craftingPlan: MinecraftCraftingPlan(
            recipes: [
                .init(
                    outputName: MinecraftBrewingAcceptanceFixture.ingotName,
                    ingredients: [
                        .init(searchText: "redstone", resultColumn: 4, destinations: [.topLeft, .topCenter, .middleLeft, .middleCenter])
                    ],
                    beforePickupVerification: nil,
                    // The hotbar tooltip lives ~300ms and long custom names wrap/truncate in OCR (run 46111531515
                    // showed the item in the hotbar but never read the full name), so match a short prefix.
                    afterPickupVerification: .text("Craftberry"),
                    outputDestination: MinecraftCalibratedLayout().hotbarSlot(1),
                    shouldResetTableAfterPickup: false
                )
            ],
            finalHotbarTap: nil
        ),
        postCraftingSteps: MinecraftBrewingAcceptancePlan.make(layout: .deviceCalibrated)
    )
}
