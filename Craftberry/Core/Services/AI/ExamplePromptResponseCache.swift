import Foundation

/// Pre-computed `ProjectGeneration` values for every `ExamplePromptLibrary` suggestion.
/// Each factory closure builds a fresh `AddOnProject` with the supplied identity so
/// callers get unique pack UUIDs while still avoiding any network call.
enum ExamplePromptResponseCache {
    static func generation(
        for prompt: String,
        identity: AddOnProjectIdentity,
        originalPrompt: String
    ) throws -> ProjectGeneration? {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let project: AddOnProject
        switch trimmed {
        // MARK: - Single swords
        case "A blue sword, 20 damage, crafted from diamonds":
            project = try AddOnProject.sword(
                displayName: "Azure Sword",
                color: .blue,
                attackBonus: 20,
                durability: 500,
                craftingIngredient: "minecraft:diamond",
                shortDescription: "A blue sword with 20 damage, crafted from diamonds.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A purple sword named Starfall, crafted from amethyst":
            project = try AddOnProject.sword(
                displayName: "Starfall",
                color: .purple,
                attackBonus: 10,
                durability: 500,
                craftingIngredient: "minecraft:amethyst_shard",
                shortDescription: "A purple sword named Starfall, crafted from amethyst.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A red sword with 12 damage, crafted from blaze rods":
            project = try AddOnProject.sword(
                displayName: "Ember Sword",
                color: .red,
                attackBonus: 12,
                durability: 500,
                craftingIngredient: "minecraft:blaze_rod",
                shortDescription: "A red sword with 12 damage, crafted from blaze rods.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An emerald sword named Verdant Edge, 900 durability":
            project = try AddOnProject.sword(
                displayName: "Verdant Edge",
                color: .green,
                attackBonus: 10,
                durability: 900,
                craftingIngredient: "minecraft:emerald",
                shortDescription: "An emerald sword named Verdant Edge with 900 durability.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A crackling redstone sword, 15 damage, 400 durability":
            project = try AddOnProject.sword(
                displayName: "Pulse Sword",
                color: .red,
                attackBonus: 15,
                durability: 400,
                craftingIngredient: "minecraft:redstone",
                shortDescription: "A crackling redstone sword with 15 damage.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A deep blue lapis sword named Tidecaller, 11 damage":
            project = try AddOnProject.sword(
                displayName: "Tidecaller",
                color: .blue,
                attackBonus: 11,
                durability: 500,
                craftingIngredient: "minecraft:lapis_lazuli",
                shortDescription: "A deep blue lapis sword named Tidecaller.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite sword named Ashfang with 28 damage":
            project = try AddOnProject.sword(
                displayName: "Ashfang",
                color: .black,
                attackBonus: 28,
                durability: 500,
                craftingIngredient: "minecraft:netherite_ingot",
                shortDescription: "A netherite sword named Ashfang with 28 damage.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A pale quartz sword named Moonsliver, 9 damage":
            project = try AddOnProject.sword(
                displayName: "Moonsliver",
                color: .white,
                attackBonus: 9,
                durability: 500,
                craftingIngredient: "minecraft:quartz",
                shortDescription: "A pale quartz sword named Moonsliver.",
                originalPrompt: originalPrompt,
                identity: identity
            )

        // MARK: - Material sword sets
        case "An enchantable Glacier sword and matching ingot from diamonds":
            project = try AddOnProject.materialSwordSet(
                materialName: "Glacier",
                color: .cyan,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                shortDescription: "A Glacier ingot and enchantable matching sword from diamonds.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An enchantable amethyst Duskshard sword with its matching ingot":
            project = try AddOnProject.materialSwordSet(
                materialName: "Duskshard",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                sourceCount: 4,
                shortDescription: "An amethyst Duskshard ingot and enchantable matching sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An enchantable iron Ironheart sword and matching ingot":
            project = try AddOnProject.materialSwordSet(
                materialName: "Ironheart",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                sourceCount: 4,
                shortDescription: "An Ironheart ingot and enchantable matching sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A Glacier ingot and matching sword, from 4 diamonds":
            project = try AddOnProject.materialSwordSet(
                materialName: "Glacier",
                color: .cyan,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A Glacier ingot and matching sword from diamonds.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A golden Sunforge ingot plus its matching sword":
            project = try AddOnProject.materialSwordSet(
                materialName: "Sunforge",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A golden Sunforge ingot plus its matching sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron Ironheart ingot and sword with 14 damage":
            project = try AddOnProject.materialSwordSet(
                materialName: "Ironheart",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                sourceCount: 4,
                attackBonus: 14,
                durability: 500,
                shortDescription: "An Ironheart ingot and sword with 14 damage.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst Duskshard ingot and its matching sword":
            project = try AddOnProject.materialSwordSet(
                materialName: "Duskshard",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "An amethyst Duskshard ingot and matching sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz ingot named Starlight plus a matching sword":
            project = try AddOnProject.materialSwordSet(
                materialName: "Starlight",
                color: .white,
                sourceItem: "minecraft:quartz",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A quartz Starlight ingot plus a matching sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A Cinder ingot from blaze rods, with an 18 damage sword":
            project = try AddOnProject.materialSwordSet(
                materialName: "Cinder",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                sourceCount: 4,
                attackBonus: 18,
                durability: 500,
                shortDescription: "A Cinder ingot from blaze rods with an 18 damage sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An emerald ingot named Jade with a 750 durability sword":
            project = try AddOnProject.materialSwordSet(
                materialName: "Jade",
                color: .green,
                sourceItem: "minecraft:emerald",
                sourceCount: 4,
                attackBonus: 10,
                durability: 750,
                shortDescription: "An emerald Jade ingot with a 750 durability sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite Voidcore ingot and its matching sword":
            project = try AddOnProject.materialSwordSet(
                materialName: "Voidcore",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A netherite Voidcore ingot and matching sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )

        // MARK: - Tool sets
        case "A redstone tool set: sword, pickaxe, axe, shovel, hoe":
            project = try AddOnProject.materialToolSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A redstone tool set with sword, pickaxe, axe, shovel and hoe.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A diamond tool set named Frostforge for a mining trip":
            project = try AddOnProject.materialToolSet(
                materialName: "Frostforge",
                color: .cyan,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A diamond Frostforge tool set for a mining trip.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold tool set named Harvest with a 600 durability hoe":
            project = try AddOnProject.materialToolSet(
                materialName: "Harvest",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                sourceCount: 4,
                attackBonus: 10,
                durability: 600,
                shortDescription: "A gold Harvest tool set with 600 durability.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A lapis tool set named Deepdelve with a 10 damage sword":
            project = try AddOnProject.materialToolSet(
                materialName: "Deepdelve",
                color: .blue,
                sourceItem: "minecraft:lapis_lazuli",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A lapis Deepdelve tool set with a 10 damage sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron tool set named Toolbox with 800 durability":
            project = try AddOnProject.materialToolSet(
                materialName: "Toolbox",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                sourceCount: 4,
                attackBonus: 10,
                durability: 800,
                shortDescription: "An iron Toolbox tool set with 800 durability.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst tool set named Geode, crafted from 6 shards":
            project = try AddOnProject.materialToolSet(
                materialName: "Geode",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                sourceCount: 6,
                attackBonus: 10,
                durability: 500,
                shortDescription: "An amethyst Geode tool set crafted from 6 shards.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz tool set named Snowline for a snowy build":
            project = try AddOnProject.materialToolSet(
                materialName: "Snowline",
                color: .white,
                sourceItem: "minecraft:quartz",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A quartz Snowline tool set for a snowy build.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite tool set named Starforged, 25 damage sword":
            project = try AddOnProject.materialToolSet(
                materialName: "Starforged",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                sourceCount: 4,
                attackBonus: 25,
                durability: 500,
                shortDescription: "A netherite Starforged tool set with 25 damage sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )

        // MARK: - Weapon sets
        case "An emerald weapon set: sword, dagger, spear, and hammer":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Emerald",
                color: .green,
                sourceItem: "minecraft:emerald",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "An emerald weapon set with sword, dagger, spear and hammer.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A diamond weapon set named Stormbrand, 22 damage":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Stormbrand",
                color: .cyan,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                attackBonus: 22,
                durability: 500,
                shortDescription: "A diamond Stormbrand weapon set with 22 damage.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A lapis weapon set named Tideguard with a long spear":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Tideguard",
                color: .blue,
                sourceItem: "minecraft:lapis_lazuli",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A lapis Tideguard weapon set with a long spear.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite weapon set named Doomforge, 30 damage":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Doomforge",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                sourceCount: 4,
                attackBonus: 30,
                durability: 500,
                shortDescription: "A netherite Doomforge weapon set with 30 damage.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold weapon set named Nightblade with a quick dagger":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Nightblade",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A gold Nightblade weapon set with a quick dagger.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod weapon set named Emberstrike, 19 damage":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Emberstrike",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                sourceCount: 4,
                attackBonus: 19,
                durability: 500,
                shortDescription: "A blaze Emberstrike weapon set with 19 damage.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron weapon set named Guardian, 1200 durability":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Guardian",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                sourceCount: 4,
                attackBonus: 10,
                durability: 1200,
                shortDescription: "An iron Guardian weapon set with 1200 durability.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst weapon set named Prism with a heavy hammer":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Prism",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "An amethyst Prism weapon set with a heavy hammer.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone weapon set named Fuse with a fast dagger":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Fuse",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A redstone Fuse weapon set with a fast dagger.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz weapon set named Featherfall, 8 damage spear":
            project = try AddOnProject.materialWeaponSet(
                materialName: "Featherfall",
                color: .white,
                sourceItem: "minecraft:quartz",
                sourceCount: 4,
                attackBonus: 8,
                durability: 500,
                shortDescription: "A quartz Featherfall weapon set with an 8 damage spear.",
                originalPrompt: originalPrompt,
                identity: identity
            )

        // MARK: - Armor sets
        case "A netherite armor set named Warden, 20 protection":
            project = try AddOnProject.materialArmorSet(
                materialName: "Warden",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                sourceCount: 4,
                protection: 20,
                durability: 500,
                shortDescription: "A netherite Warden armor set with 20 protection.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold armor set from 3 gold ingots, called Radiant":
            project = try AddOnProject.materialArmorSet(
                materialName: "Radiant",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                sourceCount: 3,
                protection: 15,
                durability: 500,
                shortDescription: "A gold Radiant armor set from 3 gold ingots.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A diamond armor set named Bastion, 900 durability":
            project = try AddOnProject.materialArmorSet(
                materialName: "Bastion",
                color: .cyan,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                protection: 15,
                durability: 900,
                shortDescription: "A diamond Bastion armor set with 900 durability.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst armor set named Crystalguard, 16 protection":
            project = try AddOnProject.materialArmorSet(
                materialName: "Crystalguard",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                sourceCount: 4,
                protection: 16,
                durability: 500,
                shortDescription: "An amethyst Crystalguard armor set with 16 protection.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron armor set named Ironclad for early exploring":
            project = try AddOnProject.materialArmorSet(
                materialName: "Ironclad",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                sourceCount: 4,
                protection: 15,
                durability: 500,
                shortDescription: "An iron Ironclad armor set for early exploring.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone armor set named Pulseguard, 12 protection":
            project = try AddOnProject.materialArmorSet(
                materialName: "Pulseguard",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                protection: 12,
                durability: 500,
                shortDescription: "A redstone Pulseguard armor set with 12 protection.",
                originalPrompt: originalPrompt,
                identity: identity
            )

        // MARK: - Consumable sets
        case "A diamond consumable set: ingot, food, and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Diamond",
                color: .cyan,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "A diamond consumable set with ingot, food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An emerald consumable set named Verdant with food and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Verdant",
                color: .green,
                sourceItem: "minecraft:emerald",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "An emerald Verdant consumable set with food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod consumable set named Ember with food and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Ember",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "A blaze Ember consumable set with food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz consumable set named Frostbite, food and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Frostbite",
                color: .white,
                sourceItem: "minecraft:quartz",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "A quartz Frostbite consumable set with food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone consumable set named Pulse, food and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Pulse",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "A redstone Pulse consumable set with food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron consumable set named Ironclad with food and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Ironclad",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "An iron Ironclad consumable set with food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A lapis consumable set named Deepsea, food and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Deepsea",
                color: .blue,
                sourceItem: "minecraft:lapis_lazuli",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "A lapis Deepsea consumable set with food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold consumable set named Gilded with food and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Gilded",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "A gold Gilded consumable set with food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst consumable set named Geode, food and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Geode",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "An amethyst Geode consumable set with food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite consumable set named Warden, food and fuel":
            project = try AddOnProject.materialConsumableSet(
                materialName: "Warden",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "A netherite Warden consumable set with food and fuel.",
                originalPrompt: originalPrompt,
                identity: identity
            )

        // MARK: - Block sets
        case "A diamond block set: Azure ingot plus storage block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Azure",
                color: .cyan,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#5CDBD5",
                shortDescription: "A diamond Azure ingot plus storage block.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An emerald block set named Verdant with ingot and block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Verdant",
                color: .green,
                sourceItem: "minecraft:emerald",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#17C37B",
                shortDescription: "An emerald Verdant ingot and block.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod block set named Ember with ingot and block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Ember",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#F0B12D",
                shortDescription: "A blaze Ember ingot and block.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz block set named Frostbite with ingot and block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Frostbite",
                color: .white,
                sourceItem: "minecraft:quartz",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#E9E2D6",
                shortDescription: "A quartz Frostbite ingot and block.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone block set named Pulse with ingot and block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Pulse",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#B01A14",
                shortDescription: "A redstone Pulse ingot and block.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron block set named Ironclad with ingot and block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Ironclad",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#C2C2C2",
                shortDescription: "An iron Ironclad ingot and block.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A lapis block set named Deepsea with ingot and block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Deepsea",
                color: .blue,
                sourceItem: "minecraft:lapis_lazuli",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#224D85",
                shortDescription: "A lapis Deepsea ingot and block.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold block set named Gilded with ingot and block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Gilded",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#FAEE4D",
                shortDescription: "A gold Gilded ingot and block.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst block set named Geode with ingot and block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Geode",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#8B5FE0",
                shortDescription: "An amethyst Geode ingot and block.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite block set named Warden with ingot and block":
            project = try AddOnProject.materialBlockSet(
                materialName: "Warden",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#443F41",
                shortDescription: "A netherite Warden ingot and block.",
                originalPrompt: originalPrompt,
                identity: identity
            )

        // MARK: - Furnace sets
        case "A diamond furnace set: smelt Azure ingot and forge a sword":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Azure",
                color: .cyan,
                sourceItem: "minecraft:diamond",
                shortDescription: "A diamond furnace set smelting Azure ingot and sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An emerald furnace set named Verdant smelted in a furnace":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Verdant",
                color: .green,
                sourceItem: "minecraft:emerald",
                shortDescription: "An emerald Verdant furnace set smelted in a furnace.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod furnace set named Ember with furnace-smelted ingot":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Ember",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                shortDescription: "A blaze Ember furnace set with furnace-smelted ingot.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz furnace set named Frostbite smelted then forged":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Frostbite",
                color: .white,
                sourceItem: "minecraft:quartz",
                shortDescription: "A quartz Frostbite furnace set smelted then forged.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone furnace set named Pulse with furnace recipe":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Pulse",
                color: .red,
                sourceItem: "minecraft:redstone",
                shortDescription: "A redstone Pulse furnace set with furnace recipe.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron furnace set named Ironclad smelted in furnace":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Ironclad",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                shortDescription: "An iron Ironclad furnace set smelted in furnace.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A lapis furnace set named Deepsea with furnace-smelted ingot":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Deepsea",
                color: .blue,
                sourceItem: "minecraft:lapis_lazuli",
                shortDescription: "A lapis Deepsea furnace set with furnace-smelted ingot.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold furnace set named Gilded smelted sword set":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Gilded",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                shortDescription: "A gold Gilded furnace set smelted sword set.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst furnace set named Geode with furnace ingot":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Geode",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                shortDescription: "An amethyst Geode furnace set with furnace ingot.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite furnace set named Warden smelted ingot plus sword":
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Warden",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                shortDescription: "A netherite Warden furnace set smelted ingot plus sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A diamond smithing set: upgrade Azure sword at the smithing table":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Azure",
                color: .blue,
                sourceItem: "minecraft:diamond",
                shortDescription: "A diamond Azure ingot and smithing upgrade.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An emerald smithing set named Verdant with smithing upgrade":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Verdant",
                color: .green,
                sourceItem: "minecraft:emerald",
                shortDescription: "An emerald Verdant ingot and smithing upgrade.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod smithing set named Ember with armor trim":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Ember",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                shortDescription: "A blaze rod Ember ingot with an armor trim upgrade.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz smithing set named Frostbite with smithing sword":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Frostbite",
                color: .white,
                sourceItem: "minecraft:quartz",
                shortDescription: "A quartz Frostbite ingot and smithing sword.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone smithing set named Pulse upgraded on smithing table":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Pulse",
                color: .red,
                sourceItem: "minecraft:redstone",
                shortDescription: "A redstone Pulse ingot and smithing table upgrade.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron smithing set named Ironclad with smithing trim":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Ironclad",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                shortDescription: "An iron Ironclad ingot with a smithing trim.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A lapis smithing set named Deepsea with smithing upgrade":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Deepsea",
                color: .blue,
                sourceItem: "minecraft:lapis_lazuli",
                shortDescription: "A lapis Deepsea ingot and smithing upgrade.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold smithing set named Gilded smithing table upgrade":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Gilded",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                shortDescription: "A gold Gilded ingot and smithing table upgrade.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst smithing set named Geode with ward trim":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Geode",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                shortDescription: "An amethyst Geode ingot with a ward armor trim.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite smithing set named Warden upgraded via smithing":
            project = try AddOnProject.materialSmithingSet(
                materialName: "Warden",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                shortDescription: "A netherite Warden ingot and smithing upgrade.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A diamond brewing set: brew Azure elixir at the brewing stand":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Azure",
                color: .blue,
                sourceItem: "minecraft:diamond",
                shortDescription: "A diamond Azure elixir brewed at a brewing stand.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An emerald brewing set named Verdant with elixir brewed from ingot":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Verdant",
                color: .green,
                sourceItem: "minecraft:emerald",
                shortDescription: "An emerald Verdant elixir brewed from its ingot.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod brewing set named Ember with brewing-stand elixir":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Ember",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                shortDescription: "A blaze rod Ember elixir brewed at a brewing stand.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz brewing set named Frostbite brewed then splashed":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Frostbite",
                color: .white,
                sourceItem: "minecraft:quartz",
                shortDescription: "A quartz Frostbite elixir that can be brewed then splashed.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone brewing set named Pulse with brewing mix":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Pulse",
                color: .red,
                sourceItem: "minecraft:redstone",
                shortDescription: "A redstone Pulse brewing mix and elixir.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron brewing set named Ironclad brewed at the stand":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Ironclad",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                shortDescription: "An iron Ironclad elixir brewed at a stand.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A lapis brewing set named Deepsea with potion elixir":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Deepsea",
                color: .blue,
                sourceItem: "minecraft:lapis_lazuli",
                shortDescription: "A lapis Deepsea potion elixir brewed at a stand.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold brewing set named Gilded brewed elixir from ingot":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Gilded",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                shortDescription: "A gold Gilded elixir brewed from its ingot.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst brewing set named Geode with brewing mix and container":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Geode",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                shortDescription: "An amethyst Geode brewing mix and container recipes.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite brewing set named Warden brewed elixir splash":
            project = try AddOnProject.materialBrewingSet(
                materialName: "Warden",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                shortDescription: "A netherite Warden elixir with a splash container recipe.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod ore set named Ember with ingot and ore":
            project = try AddOnProject.materialOreSet(
                materialName: "Ember",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#F0B12D",
                shortDescription: "A blaze rod Ember ingot and ore.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz ore set named Frostbite with ingot and ore":
            project = try AddOnProject.materialOreSet(
                materialName: "Frostbite",
                color: .white,
                sourceItem: "minecraft:quartz",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#E9E2D6",
                shortDescription: "A quartz Frostbite ingot and ore.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone ore set named Pulse with ingot and ore":
            project = try AddOnProject.materialOreSet(
                materialName: "Pulse",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#B01A14",
                shortDescription: "A redstone Pulse ingot and ore.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod crop set named Ember with seeds and crop":
            project = try AddOnProject.materialCropSet(
                materialName: "Ember",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                sourceCount: 4,
                shortDescription: "Blaze rod Ember seeds, crop, and produce.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz crop set named Frostbite seeds and harvest":
            project = try AddOnProject.materialCropSet(
                materialName: "Frostbite",
                color: .white,
                sourceItem: "minecraft:quartz",
                sourceCount: 4,
                shortDescription: "Quartz Frostbite seeds, crop, and harvest.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone crop set named Pulse with seeds, crop, and produce":
            project = try AddOnProject.materialCropSet(
                materialName: "Pulse",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                shortDescription: "Redstone Pulse seeds, crop, and produce.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A diamond entity set: Azure ingot plus friendly creature":
            project = try AddOnProject.materialEntitySet(
                materialName: "Azure",
                color: .blue,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                shortDescription: "A diamond Azure ingot and friendly creature.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An emerald entity set named Verdant with a passive creature":
            project = try AddOnProject.materialEntitySet(
                materialName: "Verdant",
                color: .green,
                sourceItem: "minecraft:emerald",
                sourceCount: 4,
                shortDescription: "An emerald Verdant ingot and passive creature.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod entity set named Ember with a gentle creature":
            project = try AddOnProject.materialEntitySet(
                materialName: "Ember",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                sourceCount: 4,
                shortDescription: "A blaze rod Ember ingot and gentle creature.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz entity set named Frostbite with a cute creature":
            project = try AddOnProject.materialEntitySet(
                materialName: "Frostbite",
                color: .white,
                sourceItem: "minecraft:quartz",
                sourceCount: 4,
                shortDescription: "A quartz Frostbite ingot and cute creature.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone entity set named Pulse with a friendly mob":
            project = try AddOnProject.materialEntitySet(
                materialName: "Pulse",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                shortDescription: "A redstone Pulse ingot and friendly mob.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron entity set named Ironclad with a passive creature":
            project = try AddOnProject.materialEntitySet(
                materialName: "Ironclad",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                sourceCount: 4,
                shortDescription: "An iron Ironclad ingot and passive creature.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A lapis entity set named Deepsea with a water-friendly creature":
            project = try AddOnProject.materialEntitySet(
                materialName: "Deepsea",
                color: .blue,
                sourceItem: "minecraft:lapis_lazuli",
                sourceCount: 4,
                shortDescription: "A lapis Deepsea ingot and water-friendly creature.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold entity set named Gilded with a golden creature":
            project = try AddOnProject.materialEntitySet(
                materialName: "Gilded",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                sourceCount: 4,
                shortDescription: "A gold Gilded ingot and golden creature.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst entity set named Geode with a crystal creature":
            project = try AddOnProject.materialEntitySet(
                materialName: "Geode",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                sourceCount: 4,
                shortDescription: "An amethyst Geode ingot and crystal creature.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite entity set named Warden with a sturdy creature":
            project = try AddOnProject.materialEntitySet(
                materialName: "Warden",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                sourceCount: 4,
                shortDescription: "A netherite Warden ingot and sturdy creature.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A diamond hut structure from 4 diamonds, with Azure Block hut":
            project = try AddOnProject.materialStructureSet(
                materialName: "Azure",
                color: .blue,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#5CDBD5",
                shortDescription: "A diamond Azure Block hut built from blocks.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An emerald hut named Verdant with 3x3 shelter structure":
            project = try AddOnProject.materialStructureSet(
                materialName: "Verdant",
                color: .green,
                sourceItem: "minecraft:emerald",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#17C37B",
                shortDescription: "An emerald Verdant shelter structure.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A blaze rod structure hut named Ember with block shelter":
            project = try AddOnProject.materialStructureSet(
                materialName: "Ember",
                color: .orange,
                sourceItem: "minecraft:blaze_rod",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#F0B12D",
                shortDescription: "A blaze rod Ember block shelter.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A quartz hut structure named Frostbite built from blocks":
            project = try AddOnProject.materialStructureSet(
                materialName: "Frostbite",
                color: .white,
                sourceItem: "minecraft:quartz",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#E9E2D6",
                shortDescription: "A quartz Frostbite hut built from blocks.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A redstone hut structure named Pulse with 3x3 hut":
            project = try AddOnProject.materialStructureSet(
                materialName: "Pulse",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#B01A14",
                shortDescription: "A redstone Pulse hut structure.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An iron hut structure named Ironclad with shelter":
            project = try AddOnProject.materialStructureSet(
                materialName: "Ironclad",
                color: .gray,
                sourceItem: "minecraft:iron_ingot",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#C2C2C2",
                shortDescription: "An iron Ironclad shelter structure.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A lapis hut structure named Deepsea with block hut":
            project = try AddOnProject.materialStructureSet(
                materialName: "Deepsea",
                color: .blue,
                sourceItem: "minecraft:lapis_lazuli",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#224D85",
                shortDescription: "A lapis Deepsea block hut.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A gold hut structure named Gilded with 3x3 hut":
            project = try AddOnProject.materialStructureSet(
                materialName: "Gilded",
                color: .gold,
                sourceItem: "minecraft:gold_ingot",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#FAEE4D",
                shortDescription: "A gold Gilded 3x3 hut.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "An amethyst hut structure named Geode with shelter":
            project = try AddOnProject.materialStructureSet(
                materialName: "Geode",
                color: .purple,
                sourceItem: "minecraft:amethyst_shard",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#8B5FE0",
                shortDescription: "An amethyst Geode shelter.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A netherite hut structure named Warden with 3x3 hut":
            project = try AddOnProject.materialStructureSet(
                materialName: "Warden",
                color: .black,
                sourceItem: "minecraft:netherite_ingot",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#443F41",
                shortDescription: "A netherite Warden 3x3 hut.",
                originalPrompt: originalPrompt,
                identity: identity
            )
        case "A diamond ore set: Azure ingot plus ore block":
            project = try AddOnProject.materialOreSet(materialName: "Azure", color: .blue, sourceItem: "minecraft:diamond", sourceCount: 4, destroyTime: 3.0, mapColor: "#8A8A8A", shortDescription: "A diamond Azure ingot plus ore block.", originalPrompt: originalPrompt, identity: identity)
        case "An emerald ore set named Verdant with ingot and ore":
            project = try AddOnProject.materialOreSet(materialName: "Verdant", color: .green, sourceItem: "minecraft:emerald", sourceCount: 4, destroyTime: 3.0, mapColor: "#17C37B", shortDescription: "An emerald Verdant ingot and ore.", originalPrompt: originalPrompt, identity: identity)
        case "A diamond crop set: Azure seeds plus crop and produce":
            project = try AddOnProject.materialCropSet(materialName: "Azure", color: .green, sourceItem: "minecraft:diamond", sourceCount: 4, shortDescription: "A diamond Azure seeds plus crop and produce.", originalPrompt: originalPrompt, identity: identity)
        case "An emerald crop set named Verdant with seeds and crop":
            project = try AddOnProject.materialCropSet(materialName: "Verdant", color: .green, sourceItem: "minecraft:emerald", sourceCount: 4, shortDescription: "An emerald Verdant seeds and crop.", originalPrompt: originalPrompt, identity: identity)
        case "A diamond hostile creature set with a player-attacking Azure mob":
            project = try AddOnProject.materialHostileEntitySet(materialName: "Azure", color: .blue, sourceItem: "minecraft:diamond", sourceCount: 4, health: 20, shortDescription: "A diamond hostile Azure creature that attacks players.", originalPrompt: originalPrompt, identity: identity)
        case "An emerald hostile entity set named Verdant that attacks players":
            project = try AddOnProject.materialHostileEntitySet(materialName: "Verdant", color: .green, sourceItem: "minecraft:emerald", sourceCount: 4, health: 20, shortDescription: "An emerald hostile Verdant creature that attacks players.", originalPrompt: originalPrompt, identity: identity)
        case "A quartz hostile mob set named Frostbite that attacks the player":
            project = try AddOnProject.materialHostileEntitySet(materialName: "Frostbite", color: .white, sourceItem: "minecraft:quartz", sourceCount: 4, health: 20, shortDescription: "A quartz hostile Frostbite creature that attacks players.", originalPrompt: originalPrompt, identity: identity)
        case "A redstone hostile creature set named Pulse with 24 health":
            project = try AddOnProject.materialHostileEntitySet(materialName: "Pulse", color: .red, sourceItem: "minecraft:redstone", sourceCount: 4, health: 24, shortDescription: "A redstone hostile Pulse creature with 24 health.", originalPrompt: originalPrompt, identity: identity)
        case "A redstone boss named Pulse with 40 health and a faster second phase":
            project = try AddOnProject.materialBossEntitySet(materialName: "Pulse", color: .red, sourceItem: "minecraft:redstone", sourceCount: 4, health: 40, shortDescription: "A redstone boss that grows faster and stronger below half health.", originalPrompt: originalPrompt, identity: identity)
        case "An emerald two-phase boss named Verdant that drops its ingot":
            project = try AddOnProject.materialBossEntitySet(materialName: "Verdant", color: .green, sourceItem: "minecraft:emerald", sourceCount: 4, health: 40, shortDescription: "An emerald boss that changes phase below half health and drops a verdant ingot.", originalPrompt: originalPrompt, identity: identity)
        case "A diamond boss encounter that grows stronger below half health":
            project = try AddOnProject.materialBossEntitySet(materialName: "Azure", color: .blue, sourceItem: "minecraft:diamond", sourceCount: 4, health: 40, shortDescription: "A diamond boss that gains size, speed, and attack damage below half health.", originalPrompt: originalPrompt, identity: identity)
        case "A diamond tameable companion, tamed with bone, follows its owner":
            project = try AddOnProject.materialTameableEntitySet(materialName: "Azure", color: .blue, sourceItem: "minecraft:diamond", sourceCount: 4, health: 20, shortDescription: "A diamond Azure companion tamed with bone that follows its owner.", originalPrompt: originalPrompt, identity: identity)
        case "An emerald tameable creature that follows its owner after bone taming":
            project = try AddOnProject.materialTameableEntitySet(materialName: "Verdant", color: .green, sourceItem: "minecraft:emerald", sourceCount: 4, health: 20, shortDescription: "An emerald Verdant companion tamed with bone that follows its owner.", originalPrompt: originalPrompt, identity: identity)
        case "Make a blaze rod tameable companion that follows me when tamed with bone":
            project = try AddOnProject.materialTameableEntitySet(materialName: "Ember", color: .orange, sourceItem: "minecraft:blaze_rod", sourceCount: 4, health: 20, shortDescription: "A blaze rod Ember companion tamed with bone that follows its owner.", originalPrompt: originalPrompt, identity: identity)
        case "Create a quartz tameable pet that follows its owner with bone":
            project = try AddOnProject.materialTameableEntitySet(materialName: "Frostbite", color: .white, sourceItem: "minecraft:quartz", sourceCount: 4, health: 20, shortDescription: "A quartz Frostbite pet tamed with bone that follows its owner.", originalPrompt: originalPrompt, identity: identity)
        case "A diamond rideable mount set with a tame saddled Azure mount":
            project = try AddOnProject.materialRideableMountSet(materialName: "Azure", color: .blue, sourceItem: "minecraft:diamond", sourceCount: 4, health: 24, shortDescription: "A diamond Azure mount that is ready to ride and steer.", originalPrompt: originalPrompt, identity: identity)
        case "An emerald rideable mount named Verdant you can steer":
            project = try AddOnProject.materialRideableMountSet(materialName: "Verdant", color: .green, sourceItem: "minecraft:emerald", sourceCount: 4, health: 24, shortDescription: "An emerald Verdant mount that is ready to ride and steer.", originalPrompt: originalPrompt, identity: identity)
        case "A redstone rideable mount set with a saddled Pulse mount":
            project = try AddOnProject.materialRideableMountSet(materialName: "Pulse", color: .red, sourceItem: "minecraft:redstone", sourceCount: 4, health: 24, shortDescription: "A redstone Pulse mount that is ready to ride and steer.", originalPrompt: originalPrompt, identity: identity)
        case "A quartz rideable mount named Frostbite for riding":
            project = try AddOnProject.materialRideableMountSet(materialName: "Frostbite", color: .white, sourceItem: "minecraft:quartz", sourceCount: 4, health: 24, shortDescription: "A quartz Frostbite mount that is ready to ride and steer.", originalPrompt: originalPrompt, identity: identity)
        case "A redstone sparkle creature Pulse that bursts and chimes when summoned":
            project = try AddOnProject.materialEffectEntitySet(materialName: "Pulse", color: .red, sourceItem: "minecraft:redstone", sourceCount: 4, particle: .burst, sound: .chime, shortDescription: "A redstone creature that bursts into sparks and chimes when summoned.", originalPrompt: originalPrompt, identity: identity)
        case "An emerald fountain creature Verdant that rings a bell when it appears":
            project = try AddOnProject.materialEffectEntitySet(materialName: "Verdant", color: .green, sourceItem: "minecraft:emerald", sourceCount: 4, particle: .fountain, sound: .bell, shortDescription: "An emerald creature that sprays a fountain of sparks and rings a bell when summoned.", originalPrompt: originalPrompt, identity: identity)
        case "A diamond creature named Azure with drifting sparks and a zap sound":
            project = try AddOnProject.materialEffectEntitySet(materialName: "Azure", color: .blue, sourceItem: "minecraft:diamond", sourceCount: 4, particle: .drift, sound: .zap, shortDescription: "A diamond creature that releases drifting sparks and a zap when summoned.", originalPrompt: originalPrompt, identity: identity)
        case "A biome named Crimson Dunes with a red sand surface":
            project = try AddOnProject.biomeSet(biomeName: "Crimson Dunes", surface: .redSand, shortDescription: "A red sand biome named Crimson Dunes.", originalPrompt: originalPrompt, identity: identity)
        case "A snowy biome named Frostveil with a snow block surface":
            project = try AddOnProject.biomeSet(biomeName: "Frostveil", surface: .snow, shortDescription: "A snow-covered biome named Frostveil.", originalPrompt: originalPrompt, identity: identity)
        case "A mycelium biome named Spore Hollow with a purple floor":
            project = try AddOnProject.biomeSet(biomeName: "Spore Hollow", surface: .mycelium, shortDescription: "A mycelium biome named Spore Hollow.", originalPrompt: originalPrompt, identity: identity)
        case "A red sand biome named Ember Flats in plains and forests":
            project = try AddOnProject.biomeSet(biomeName: "Ember Flats", surface: .redSand, shortDescription: "A red sand biome named Ember Flats.", originalPrompt: originalPrompt, identity: identity)
        case "A redstone speed charm named Pulse that lasts 10 seconds":
            project = try AddOnProject.materialMechanicSet(materialName: "Pulse", color: .red, sourceItem: "minecraft:redstone", sourceCount: 4, condition: .none, effect: .speed, durationSeconds: 10, amplifier: 1, shortDescription: "A redstone charm that gives a short burst of speed when used.", originalPrompt: originalPrompt, identity: identity)
        case "An emerald jump charm named Verdant, active while sneaking":
            project = try AddOnProject.materialMechanicSet(materialName: "Verdant", color: .green, sourceItem: "minecraft:emerald", sourceCount: 4, condition: .sneaking, effect: .jumpBoost, durationSeconds: 15, amplifier: 2, shortDescription: "An emerald charm that boosts jumping while the player sneaks.", originalPrompt: originalPrompt, identity: identity)
        case "A blaze rod fire resistance charm named Ember for 30 seconds":
            project = try AddOnProject.materialMechanicSet(materialName: "Ember", color: .orange, sourceItem: "minecraft:blaze_rod", sourceCount: 4, condition: .none, effect: .fireResistance, durationSeconds: 30, amplifier: 0, shortDescription: "A blaze rod charm that protects from fire for 30 seconds.", originalPrompt: originalPrompt, identity: identity)
        case "A diamond night vision charm named Azure for 20 seconds":
            project = try AddOnProject.materialMechanicSet(materialName: "Azure", color: .blue, sourceItem: "minecraft:diamond", sourceCount: 4, condition: .none, effect: .nightVision, durationSeconds: 20, amplifier: 0, shortDescription: "A diamond charm that grants night vision for 20 seconds.", originalPrompt: originalPrompt, identity: identity)
        default:
            return nil
        }
        return ProjectGeneration(outcome: .ready, message: "Ready to build.", project: project)
    }

    static var allCachedPrompts: [String] {
        [
            "A blue sword, 20 damage, crafted from diamonds",
            "A purple sword named Starfall, crafted from amethyst",
            "A red sword with 12 damage, crafted from blaze rods",
            "An emerald sword named Verdant Edge, 900 durability",
            "A crackling redstone sword, 15 damage, 400 durability",
            "A deep blue lapis sword named Tidecaller, 11 damage",
            "A netherite sword named Ashfang with 28 damage",
            "A pale quartz sword named Moonsliver, 9 damage",
            "An enchantable Glacier sword and matching ingot from diamonds",
            "An enchantable amethyst Duskshard sword with its matching ingot",
            "An enchantable iron Ironheart sword and matching ingot",
            "A Glacier ingot and matching sword, from 4 diamonds",
            "A golden Sunforge ingot plus its matching sword",
            "An iron Ironheart ingot and sword with 14 damage",
            "An amethyst Duskshard ingot and its matching sword",
            "A quartz ingot named Starlight plus a matching sword",
            "A Cinder ingot from blaze rods, with an 18 damage sword",
            "An emerald ingot named Jade with a 750 durability sword",
            "A netherite Voidcore ingot and its matching sword",
            "A redstone tool set: sword, pickaxe, axe, shovel, hoe",
            "A diamond tool set named Frostforge for a mining trip",
            "A gold tool set named Harvest with a 600 durability hoe",
            "A lapis tool set named Deepdelve with a 10 damage sword",
            "An iron tool set named Toolbox with 800 durability",
            "An amethyst tool set named Geode, crafted from 6 shards",
            "A quartz tool set named Snowline for a snowy build",
            "A netherite tool set named Starforged, 25 damage sword",
            "An emerald weapon set: sword, dagger, spear, and hammer",
            "A diamond weapon set named Stormbrand, 22 damage",
            "A lapis weapon set named Tideguard with a long spear",
            "A netherite weapon set named Doomforge, 30 damage",
            "A gold weapon set named Nightblade with a quick dagger",
            "A blaze rod weapon set named Emberstrike, 19 damage",
            "An iron weapon set named Guardian, 1200 durability",
            "An amethyst weapon set named Prism with a heavy hammer",
            "A redstone weapon set named Fuse with a fast dagger",
            "A quartz weapon set named Featherfall, 8 damage spear",
            "A netherite armor set named Warden, 20 protection",
            "A gold armor set from 3 gold ingots, called Radiant",
            "A diamond armor set named Bastion, 900 durability",
            "An amethyst armor set named Crystalguard, 16 protection",
            "An iron armor set named Ironclad for early exploring",
            "A redstone armor set named Pulseguard, 12 protection",
            "A diamond consumable set: ingot, food, and fuel",
            "An emerald consumable set named Verdant with food and fuel",
            "A blaze rod consumable set named Ember with food and fuel",
            "A quartz consumable set named Frostbite, food and fuel",
            "A redstone consumable set named Pulse, food and fuel",
            "An iron consumable set named Ironclad with food and fuel",
            "A lapis consumable set named Deepsea, food and fuel",
            "A gold consumable set named Gilded with food and fuel",
            "An amethyst consumable set named Geode, food and fuel",
            "A netherite consumable set named Warden, food and fuel",
            "A diamond block set: Azure ingot plus storage block",
            "An emerald block set named Verdant with ingot and block",
            "A blaze rod block set named Ember with ingot and block",
            "A quartz block set named Frostbite with ingot and block",
            "A redstone block set named Pulse with ingot and block",
            "An iron block set named Ironclad with ingot and block",
            "A lapis block set named Deepsea with ingot and block",
            "A gold block set named Gilded with ingot and block",
            "An amethyst block set named Geode with ingot and block",
            "A netherite block set named Warden with ingot and block",
            "A diamond furnace set: smelt Azure ingot and forge a sword",
            "An emerald furnace set named Verdant smelted in a furnace",
            "A blaze rod furnace set named Ember with furnace-smelted ingot",
            "A quartz furnace set named Frostbite smelted then forged",
            "A redstone furnace set named Pulse with furnace recipe",
            "An iron furnace set named Ironclad smelted in furnace",
            "A lapis furnace set named Deepsea with furnace-smelted ingot",
            "A gold furnace set named Gilded smelted sword set",
            "An amethyst furnace set named Geode with furnace ingot",
            "A netherite furnace set named Warden smelted ingot plus sword",
            "A diamond smithing set: upgrade Azure sword at the smithing table",
            "An emerald smithing set named Verdant with smithing upgrade",
            "A blaze rod smithing set named Ember with armor trim",
            "A quartz smithing set named Frostbite with smithing sword",
            "A redstone smithing set named Pulse upgraded on smithing table",
            "An iron smithing set named Ironclad with smithing trim",
            "A lapis smithing set named Deepsea with smithing upgrade",
            "A gold smithing set named Gilded smithing table upgrade",
            "An amethyst smithing set named Geode with ward trim",
            "A netherite smithing set named Warden upgraded via smithing",
            "A diamond brewing set: brew Azure elixir at the brewing stand",
            "An emerald brewing set named Verdant with elixir brewed from ingot",
            "A blaze rod brewing set named Ember with brewing-stand elixir",
            "A quartz brewing set named Frostbite brewed then splashed",
            "A redstone brewing set named Pulse with brewing mix",
            "An iron brewing set named Ironclad brewed at the stand",
            "A lapis brewing set named Deepsea with potion elixir",
            "A gold brewing set named Gilded brewed elixir from ingot",
            "An amethyst brewing set named Geode with brewing mix and container",
            "A netherite brewing set named Warden brewed elixir splash",
            "A diamond ore set: Azure ingot plus ore block",
            "An emerald ore set named Verdant with ingot and ore",
            "A blaze rod ore set named Ember with ingot and ore",
            "A quartz ore set named Frostbite with ingot and ore",
            "A redstone ore set named Pulse with ingot and ore",
            "A diamond crop set: Azure seeds plus crop and produce",
            "An emerald crop set named Verdant with seeds and crop",
            "A blaze rod crop set named Ember with seeds and crop",
            "A quartz crop set named Frostbite seeds and harvest",
            "A redstone crop set named Pulse with seeds, crop, and produce",
            "A diamond entity set: Azure ingot plus friendly creature",
            "An emerald entity set named Verdant with a passive creature",
            "A blaze rod entity set named Ember with a gentle creature",
            "A quartz entity set named Frostbite with a cute creature",
            "A redstone entity set named Pulse with a friendly mob",
            "An iron entity set named Ironclad with a passive creature",
            "A lapis entity set named Deepsea with a water-friendly creature",
            "A gold entity set named Gilded with a golden creature",
            "An amethyst entity set named Geode with a crystal creature",
            "A netherite entity set named Warden with a sturdy creature",
            "A diamond tameable companion, tamed with bone, follows its owner",
            "An emerald tameable creature that follows its owner after bone taming",
            "Make a blaze rod tameable companion that follows me when tamed with bone",
            "Create a quartz tameable pet that follows its owner with bone",
            "A diamond rideable mount set with a tame saddled Azure mount",
            "An emerald rideable mount named Verdant you can steer",
            "A redstone rideable mount set with a saddled Pulse mount",
            "A quartz rideable mount named Frostbite for riding",
            "A diamond hostile creature set with a player-attacking Azure mob",
            "An emerald hostile entity set named Verdant that attacks players",
            "A quartz hostile mob set named Frostbite that attacks the player",
            "A redstone hostile creature set named Pulse with 24 health",
            "A redstone boss named Pulse with 40 health and a faster second phase",
            "An emerald two-phase boss named Verdant that drops its ingot",
            "A diamond boss encounter that grows stronger below half health",
            "A redstone sparkle creature Pulse that bursts and chimes when summoned",
            "An emerald fountain creature Verdant that rings a bell when it appears",
            "A diamond creature named Azure with drifting sparks and a zap sound",
            "A redstone speed charm named Pulse that lasts 10 seconds",
            "An emerald jump charm named Verdant, active while sneaking",
            "A blaze rod fire resistance charm named Ember for 30 seconds",
            "A diamond night vision charm named Azure for 20 seconds",
            "A diamond hut structure from 4 diamonds, with Azure Block hut",
            "An emerald hut named Verdant with 3x3 shelter structure",
            "A blaze rod structure hut named Ember with block shelter",
            "A quartz hut structure named Frostbite built from blocks",
            "A redstone hut structure named Pulse with 3x3 hut",
            "An iron hut structure named Ironclad with shelter",
            "A lapis hut structure named Deepsea with block hut",
            "A gold hut structure named Gilded with 3x3 hut",
            "An amethyst hut structure named Geode with shelter",
            "A netherite hut structure named Warden with 3x3 hut",
            "A biome named Crimson Dunes with a red sand surface",
            "A snowy biome named Frostveil with a snow block surface",
            "A mycelium biome named Spore Hollow with a purple floor",
            "A red sand biome named Ember Flats in plains and forests",
        ]
    }
}
