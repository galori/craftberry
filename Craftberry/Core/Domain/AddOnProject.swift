import CryptoKit
import Foundation

public struct ContentID: RawRepresentable, Codable, Equatable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }
}

public struct PackUUIDs: Codable, Equatable, Sendable {
    public let behaviorHeader: UUID
    public let behaviorModule: UUID
    public let resourceHeader: UUID
    public let resourceModule: UUID
    public let behaviorScriptModule: UUID?

    public init(behaviorHeader: UUID, behaviorModule: UUID, resourceHeader: UUID, resourceModule: UUID, behaviorScriptModule: UUID? = nil) {
        self.behaviorHeader = behaviorHeader
        self.behaviorModule = behaviorModule
        self.resourceHeader = resourceHeader
        self.resourceModule = resourceModule
        self.behaviorScriptModule = behaviorScriptModule
    }

    public func addingDeterministicBehaviorScriptModule() -> PackUUIDs {
        guard behaviorScriptModule == nil else { return self }
        let identity = [behaviorHeader, behaviorModule, resourceHeader, resourceModule]
            .map { $0.uuidString.lowercased() }
            .joined(separator: ":")
        var bytes = Array(SHA256.hash(data: Data("craftberry-script-module-v1:\(identity)".utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x80
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        let stableUUID = UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
        return PackUUIDs(
            behaviorHeader: behaviorHeader,
            behaviorModule: behaviorModule,
            resourceHeader: resourceHeader,
            resourceModule: resourceModule,
            behaviorScriptModule: stableUUID
        )
    }
}

public struct AddOnProjectIdentity: Codable, Equatable, Sendable {
    public let projectID: UUID
    public let namespace: String
    public let contentSuffix: String
    public let packUUIDs: PackUUIDs

    public init(projectID: UUID, namespace: String, contentSuffix: String, packUUIDs: PackUUIDs) {
        self.projectID = projectID
        self.namespace = namespace
        self.contentSuffix = contentSuffix
        self.packUUIDs = packUUIDs
    }

    public static func generate(
        namespace: String = "craftberry",
        suffixGenerator: @Sendable () -> String = { String(UUID().uuidString.prefix(6)).lowercased() },
        uuidGenerator: @Sendable () -> UUID = { UUID() }
    ) -> AddOnProjectIdentity {
        AddOnProjectIdentity(
            projectID: uuidGenerator(),
            namespace: namespace,
            contentSuffix: suffixGenerator(),
            packUUIDs: PackUUIDs(
                behaviorHeader: uuidGenerator(),
                behaviorModule: uuidGenerator(),
                resourceHeader: uuidGenerator(),
                resourceModule: uuidGenerator(),
                behaviorScriptModule: uuidGenerator()
            )
        )
    }
}

public enum ContentReference: Codable, Equatable, Hashable, Sendable {
    case vanilla(String)
    case tag(String)
    case generated(ContentID)

    private enum CodingKeys: String, CodingKey { case kind, value }
    private enum Kind: String, Codable { case vanilla, tag, generated }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(Kind.self, forKey: .kind) {
        case .vanilla: self = .vanilla(try values.decode(String.self, forKey: .value))
        case .tag: self = .tag(try values.decode(String.self, forKey: .value))
        case .generated: self = .generated(try values.decode(ContentID.self, forKey: .value))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .vanilla(let identifier):
            try values.encode(Kind.vanilla, forKey: .kind)
            try values.encode(identifier, forKey: .value)
        case .tag(let identifier):
            try values.encode(Kind.tag, forKey: .kind)
            try values.encode(identifier, forKey: .value)
        case .generated(let id):
            try values.encode(Kind.generated, forKey: .kind)
            try values.encode(id, forKey: .value)
        }
    }
}

public struct CombatTrait: Codable, Equatable, Sendable {
    public let attackBonus: Int

    public init(attackBonus: Int) {
        self.attackBonus = attackBonus
    }
}

public struct DurabilityTrait: Codable, Equatable, Sendable {
    public let maximum: Int

    public init(maximum: Int) {
        self.maximum = maximum
    }
}

public enum ArmorSlot: String, Codable, Equatable, Sendable, CaseIterable {
    case head, chest, legs, feet

    public var bedrockSlot: String {
        switch self {
        case .head: "slot.armor.head"
        case .chest: "slot.armor.chest"
        case .legs: "slot.armor.legs"
        case .feet: "slot.armor.feet"
        }
    }

    public var geometry: String {
        switch self {
        case .head: "geometry.humanoid.armor.helmet"
        case .chest: "geometry.humanoid.armor.chestplate"
        case .legs: "geometry.humanoid.armor.leggings"
        case .feet: "geometry.humanoid.armor.boots"
        }
    }

    public var layerVariable: String {
        switch self {
        case .head: "variable.helmet_layer_visible"
        case .chest: "variable.chest_layer_visible"
        case .legs: "variable.leg_layer_visible"
        case .feet: "variable.boot_layer_visible"
        }
    }

    /// Mirrors vanilla: leggings sample the second armor-layer texture; every other slot samples the first.
    public var usesSecondLayer: Bool { self == .legs }
}

public struct ArmorTrait: Codable, Equatable, Sendable {
    public let slot: ArmorSlot
    public let protection: Int
    public let layerResourceID: ContentID

    public init(slot: ArmorSlot, protection: Int, layerResourceID: ContentID) {
        self.slot = slot
        self.protection = protection
        self.layerResourceID = layerResourceID
    }
}

public struct FoodTrait: Codable, Equatable, Sendable {
    public let nutrition: Int
    public let saturationModifier: String
    public let canAlwaysEat: Bool

    public init(nutrition: Int, saturationModifier: String = "0.6", canAlwaysEat: Bool = false) {
        self.nutrition = nutrition
        self.saturationModifier = saturationModifier
        self.canAlwaysEat = canAlwaysEat
    }

    public var saturationValue: Double? { Double(saturationModifier) }
}

public struct FuelTrait: Codable, Equatable, Sendable {
    public let duration: Double

    public init(duration: Double) {
        self.duration = duration
    }
}

public struct EnchantmentTrait: Codable, Equatable, Sendable {
    public let value: Int

    public init(value: Int) { self.value = value }
}

public struct EntityPlacerTrait: Codable, Equatable, Sendable {
    public let entityID: ContentID

    public init(entityID: ContentID) {
        self.entityID = entityID
    }
}

public struct BlockPlacerTrait: Codable, Equatable, Sendable {
    public let blockID: ContentID
    public let useOn: [String]

    public init(blockID: ContentID, useOn: [String] = ["minecraft:farmland"]) {
        self.blockID = blockID
        self.useOn = useOn
    }
}

public struct ItemTraits: Codable, Equatable, Sendable {
    public let combat: CombatTrait?
    public let durability: DurabilityTrait?
    public let handEquipped: Bool
    public let maximumStackSize: Int
    public let armor: ArmorTrait?
    public let food: FoodTrait?
    public let fuel: FuelTrait?
    public let enchantment: EnchantmentTrait?
    public let entityPlacer: EntityPlacerTrait?
    public let musicRecord: MusicRecordTrait?
    public let blockPlacer: BlockPlacerTrait?

    public init(
        combat: CombatTrait? = nil,
        durability: DurabilityTrait? = nil,
        handEquipped: Bool = false,
        maximumStackSize: Int = 64,
        armor: ArmorTrait? = nil,
        food: FoodTrait? = nil,
        fuel: FuelTrait? = nil,
        enchantment: EnchantmentTrait? = nil,
        entityPlacer: EntityPlacerTrait? = nil,
        musicRecord: MusicRecordTrait? = nil,
        blockPlacer: BlockPlacerTrait? = nil
    ) {
        self.combat = combat
        self.durability = durability
        self.handEquipped = handEquipped
        self.maximumStackSize = maximumStackSize
        self.armor = armor
        self.food = food
        self.fuel = fuel
        self.enchantment = enchantment
        self.entityPlacer = entityPlacer
        self.musicRecord = musicRecord
        self.blockPlacer = blockPlacer
    }
}

public enum ItemMenuCategory: String, Codable, Sendable {
    case equipment
    case items
}

public struct ItemDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let displayName: String
    public let menuCategory: ItemMenuCategory
    /// Optional because Bedrock's generic item category is valid without a group.
    /// Only assign a group whose namespaced key is confirmed by the pinned samples.
    public let menuGroup: String?
    public let traits: ItemTraits
    public let visualResourceID: ContentID

    public init(
        id: ContentID,
        displayName: String,
        menuCategory: ItemMenuCategory,
        menuGroup: String?,
        traits: ItemTraits,
        visualResourceID: ContentID
    ) {
        self.id = id
        self.displayName = displayName
        self.menuCategory = menuCategory
        self.menuGroup = menuGroup
        self.traits = traits
        self.visualResourceID = visualResourceID
    }
}

public struct RecipeResult: Codable, Equatable, Sendable {
    public let item: ContentReference
    public let count: Int

    public init(item: ContentReference, count: Int) {
        self.item = item
        self.count = count
    }
}

public struct ShapedRecipeDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let tags: [String]
    public let pattern: [String]
    public let ingredients: [String: ContentReference]
    public let result: RecipeResult
    public let unlock: [ContentReference]

    public init(
        id: ContentID,
        tags: [String],
        pattern: [String],
        ingredients: [String: ContentReference],
        result: RecipeResult,
        unlock: [ContentReference]
    ) {
        self.id = id
        self.tags = tags
        self.pattern = pattern
        self.ingredients = ingredients
        self.result = result
        self.unlock = unlock
    }
}

public struct ShapelessRecipeDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let tags: [String]
    public let ingredients: [ContentReference]
    public let result: RecipeResult
    public let unlock: [ContentReference]

    public init(id: ContentID, tags: [String], ingredients: [ContentReference], result: RecipeResult, unlock: [ContentReference]) {
        self.id = id
        self.tags = tags
        self.ingredients = ingredients
        self.result = result
        self.unlock = unlock
    }
}

public struct FurnaceRecipeDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let tags: [String]
    public let input: ContentReference
    public let result: RecipeResult
    public let unlock: [ContentReference]

    public init(id: ContentID, tags: [String], input: ContentReference, result: RecipeResult, unlock: [ContentReference]) {
        self.id = id
        self.tags = tags
        self.input = input
        self.result = result
        self.unlock = unlock
    }
}

public struct SmithingTrimRecipeDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let tags: [String]
    public let template: ContentReference
    public let base: ContentReference
    public let addition: ContentReference

    public init(id: ContentID, tags: [String], template: ContentReference, base: ContentReference, addition: ContentReference) {
        self.id = id
        self.tags = tags
        self.template = template
        self.base = base
        self.addition = addition
    }
}

public struct SmithingTransformRecipeDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let tags: [String]
    public let template: ContentReference
    public let base: ContentReference
    public let addition: ContentReference
    public let result: RecipeResult

    public init(id: ContentID, tags: [String], template: ContentReference, base: ContentReference, addition: ContentReference, result: RecipeResult) {
        self.id = id
        self.tags = tags
        self.template = template
        self.base = base
        self.addition = addition
        self.result = result
    }
}

public struct BrewingMixRecipeDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let tags: [String]
    public let input: ContentReference
    public let reagent: ContentReference
    public let output: ContentReference

    public init(id: ContentID, tags: [String], input: ContentReference, reagent: ContentReference, output: ContentReference) {
        self.id = id
        self.tags = tags
        self.input = input
        self.reagent = reagent
        self.output = output
    }
}

public struct BrewingContainerRecipeDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let tags: [String]
    public let input: ContentReference
    public let reagent: ContentReference
    public let output: ContentReference

    public init(id: ContentID, tags: [String], input: ContentReference, reagent: ContentReference, output: ContentReference) {
        self.id = id
        self.tags = tags
        self.input = input
        self.reagent = reagent
        self.output = output
    }
}

public enum VisualResourceKind: String, Codable, Sendable, CaseIterable, Hashable {
    case swordPixelArt
    case ingotPixelArt
    case pickaxePixelArt
    case axePixelArt
    case shovelPixelArt
    case hoePixelArt
    case daggerPixelArt
    case spearPixelArt
    case hammerPixelArt
    case helmetPixelArt
    case chestplatePixelArt
    case leggingsPixelArt
    case bootsPixelArt
    case armorLayerOne
    case armorLayerTwo
    case foodPixelArt
    case fuelPixelArt
    case charmPixelArt
    case blockPixelArt
    case blockTerrain
    case elixirPixelArt
    case seedPixelArt
    case cropTerrain
    case orePixelArt
    case oreTerrain
    case entityPixelArt
    case entityTexture
    case musicDiscPixelArt

    public var supportsImportedPixels: Bool {
        switch self {
        case .armorLayerOne, .armorLayerTwo, .blockTerrain, .cropTerrain, .oreTerrain, .entityTexture:
            false
        default:
            true
        }
    }
}

public struct BlockDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let displayName: String
    public let destroyTime: Double
    public let mapColor: String
    public let terrainResourceID: ContentID
    public let lootDropID: ContentID?
    public let growthStages: Int?
    public let seedItemID: ContentID?
    public let growthStageResourceIDs: [ContentID]?

    public init(
        id: ContentID,
        displayName: String,
        destroyTime: Double,
        mapColor: String,
        terrainResourceID: ContentID,
        lootDropID: ContentID? = nil,
        growthStages: Int? = nil,
        seedItemID: ContentID? = nil,
        growthStageResourceIDs: [ContentID]? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.destroyTime = destroyTime
        self.mapColor = mapColor
        self.terrainResourceID = terrainResourceID
        self.lootDropID = lootDropID
        self.growthStages = growthStages
        self.seedItemID = seedItemID
        self.growthStageResourceIDs = growthStageResourceIDs
    }

    private enum CodingKeys: String, CodingKey { case id, displayName, destroyTime, mapColor, terrainResourceID, lootDropID, growthStages, seedItemID, growthStageResourceIDs }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(ContentID.self, forKey: .id)
        self.displayName = try c.decode(String.self, forKey: .displayName)
        self.destroyTime = try c.decode(Double.self, forKey: .destroyTime)
        self.mapColor = try c.decode(String.self, forKey: .mapColor)
        self.terrainResourceID = try c.decode(ContentID.self, forKey: .terrainResourceID)
        self.lootDropID = try c.decodeIfPresent(ContentID.self, forKey: .lootDropID)
        self.growthStages = try c.decodeIfPresent(Int.self, forKey: .growthStages)
        self.seedItemID = try c.decodeIfPresent(ContentID.self, forKey: .seedItemID)
        self.growthStageResourceIDs = try c.decodeIfPresent([ContentID].self, forKey: .growthStageResourceIDs)
    }
}

public enum EntityArchetype: String, Codable, Equatable, Sendable {
    case passive
    case hostile
    case boss
    case tameable

    var isHostile: Bool { self == .hostile || self == .boss }
}

public struct EntityDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let displayName: String
    public let health: Int
    public let movement: Double
    public let scale: Double
    public let spawnEggResourceID: ContentID
    public let textureResourceID: ContentID
    public let archetype: EntityArchetype
    public let effect: EntityEffectTrait?

    public init(id: ContentID, displayName: String, health: Int, movement: Double, scale: Double, spawnEggResourceID: ContentID, textureResourceID: ContentID, archetype: EntityArchetype = .passive, effect: EntityEffectTrait? = nil) {
        self.id = id
        self.displayName = displayName
        self.health = health
        self.movement = movement
        self.scale = scale
        self.spawnEggResourceID = spawnEggResourceID
        self.textureResourceID = textureResourceID
        self.archetype = archetype
        self.effect = effect
    }

    private enum CodingKeys: String, CodingKey { case id, displayName, health, movement, scale, spawnEggResourceID, textureResourceID, archetype, effect }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let id = try values.decode(ContentID.self, forKey: .id)
        self.init(
            id: id,
            displayName: try values.decode(String.self, forKey: .displayName),
            health: try values.decode(Int.self, forKey: .health),
            movement: try values.decode(Double.self, forKey: .movement),
            scale: try values.decode(Double.self, forKey: .scale),
            spawnEggResourceID: try values.decode(ContentID.self, forKey: .spawnEggResourceID),
            textureResourceID: try values.decodeIfPresent(ContentID.self, forKey: .textureResourceID) ?? id,
            archetype: try values.decodeIfPresent(EntityArchetype.self, forKey: .archetype) ?? .passive,
            effect: try values.decodeIfPresent(EntityEffectTrait.self, forKey: .effect)
        )
    }
}
public struct SpawnDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let entityID: ContentID
    public init(id: ContentID, entityID: ContentID) { self.id = id; self.entityID = entityID }
}
public struct LootDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let entityID: ContentID
    public let item: ContentReference
    public let minCount: Int
    public let maxCount: Int
    public init(id: ContentID, entityID: ContentID, item: ContentReference, minCount: Int, maxCount: Int) {
        self.id = id; self.entityID = entityID; self.item = item; self.minCount = minCount; self.maxCount = maxCount
    }
}
public struct StructureDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let displayName: String
    public let size: [Int]
    public let blockID: ContentID

    public init(id: ContentID, displayName: String, size: [Int] = [3, 3, 3], blockID: ContentID) {
        self.id = id
        self.displayName = displayName
        self.size = size
        self.blockID = blockID
    }
}

/// Typed, closed vocabulary for scripted mechanics. The model chooses values from these enums;
/// Swift validates them and fills a reviewed Script API template. No model text reaches JavaScript.
public enum MechanicEvent: String, Codable, Equatable, Sendable, CaseIterable {
    case useItem
}

public enum MechanicCondition: String, Codable, Equatable, Sendable, CaseIterable {
    case none
    case sneaking
}

public enum MechanicEffect: String, Codable, Equatable, Sendable, CaseIterable {
    case speed
    case jumpBoost = "jump_boost"
    case regeneration
    case nightVision = "night_vision"
    case haste
    case fireResistance = "fire_resistance"
}

public struct MechanicAction: Codable, Equatable, Sendable {
    public static let durationSeconds = 5...60
    public static let amplifiers = 0...4

    public let effect: MechanicEffect
    public let durationSeconds: Int
    public let amplifier: Int

    public init(effect: MechanicEffect, durationSeconds: Int, amplifier: Int) {
        self.effect = effect
        self.durationSeconds = durationSeconds
        self.amplifier = amplifier
    }
}

public struct MechanicDefinition: Codable, Equatable, Sendable {
    public let id: ContentID
    public let itemID: ContentID
    public let event: MechanicEvent
    public let condition: MechanicCondition
    public let action: MechanicAction

    public init(id: ContentID, itemID: ContentID, event: MechanicEvent = .useItem, condition: MechanicCondition = .none, action: MechanicAction) {
        self.id = id
        self.itemID = itemID
        self.event = event
        self.condition = condition
        self.action = action
    }
}

/// How a scripted brewed drink delivers its effect. A drink targets only the user; a splash
/// targets living entities around the user. The engine's potion component is deliberately not
/// used: overriding `minecraft:potion` renames every potion in the add-on.
public enum ScriptedDrinkDelivery: String, Codable, Equatable, Sendable, CaseIterable {
    case drink
    case splash
}

public struct ScriptedDrinkDefinition: Codable, Equatable, Sendable {
    /// Vanilla splash potions reach four blocks; keep the scripted burst in a small reviewed range.
    public static let splashRadii = 1...8

    public let id: ContentID
    public let itemID: ContentID
    public let action: MechanicAction
    public let delivery: ScriptedDrinkDelivery
    public let splashRadius: Int

    public init(id: ContentID, itemID: ContentID, action: MechanicAction, delivery: ScriptedDrinkDelivery, splashRadius: Int = 4) {
        self.id = id
        self.itemID = itemID
        self.action = action
        self.delivery = delivery
        self.splashRadius = splashRadius
    }
}

public struct VisualResource: Codable, Equatable, Sendable {
    public let id: ContentID
    public let kind: VisualResourceKind
    public let color: PixelArtColor
    public let customPixels: Data?
    public let growthStage: Int?
    public let growthStageCount: Int?

    public init(id: ContentID, kind: VisualResourceKind, color: PixelArtColor, customPixels: Data? = nil, growthStage: Int? = nil, growthStageCount: Int? = nil) {
        self.id = id
        self.kind = kind
        self.color = color
        self.customPixels = customPixels
        self.growthStage = growthStage
        self.growthStageCount = growthStageCount
    }
}

public enum AddOnContentNode: Codable, Equatable, Sendable {
    case item(ItemDefinition)
    case block(BlockDefinition)
    case structure(StructureDefinition)
    case biome(BiomeDefinition)
    case mechanic(MechanicDefinition)
    case scriptedDrink(ScriptedDrinkDefinition)
    case entity(EntityDefinition)
    case spawnRule(SpawnDefinition)
    case entityLoot(LootDefinition)
    case shapedRecipe(ShapedRecipeDefinition)
    case shapelessRecipe(ShapelessRecipeDefinition)
    case furnaceRecipe(FurnaceRecipeDefinition)
    case smithingTrimRecipe(SmithingTrimRecipeDefinition)
    case smithingTransformRecipe(SmithingTransformRecipeDefinition)
    case brewingMixRecipe(BrewingMixRecipeDefinition)
    case brewingContainerRecipe(BrewingContainerRecipeDefinition)
    case visualResource(VisualResource)

    private enum CodingKeys: String, CodingKey { case type, value }
    private enum Kind: String, Codable { case item, block, structure, biome, mechanic, scriptedDrink, entity, spawnRule, entityLoot, shapedRecipe, shapelessRecipe, furnaceRecipe, smithingTrimRecipe, smithingTransformRecipe, brewingMixRecipe, brewingContainerRecipe, visualResource }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(Kind.self, forKey: .type) {
        case .item: self = .item(try values.decode(ItemDefinition.self, forKey: .value))
        case .block: self = .block(try values.decode(BlockDefinition.self, forKey: .value))
        case .structure: self = .structure(try values.decode(StructureDefinition.self, forKey: .value))
        case .biome: self = .biome(try values.decode(BiomeDefinition.self, forKey: .value))
        case .mechanic: self = .mechanic(try values.decode(MechanicDefinition.self, forKey: .value))
        case .scriptedDrink: self = .scriptedDrink(try values.decode(ScriptedDrinkDefinition.self, forKey: .value))
        case .entity: self = .entity(try values.decode(EntityDefinition.self, forKey: .value))
        case .spawnRule: self = .spawnRule(try values.decode(SpawnDefinition.self, forKey: .value))
        case .entityLoot: self = .entityLoot(try values.decode(LootDefinition.self, forKey: .value))
        case .shapedRecipe: self = .shapedRecipe(try values.decode(ShapedRecipeDefinition.self, forKey: .value))
        case .shapelessRecipe: self = .shapelessRecipe(try values.decode(ShapelessRecipeDefinition.self, forKey: .value))
        case .furnaceRecipe: self = .furnaceRecipe(try values.decode(FurnaceRecipeDefinition.self, forKey: .value))
        case .smithingTrimRecipe: self = .smithingTrimRecipe(try values.decode(SmithingTrimRecipeDefinition.self, forKey: .value))
        case .smithingTransformRecipe: self = .smithingTransformRecipe(try values.decode(SmithingTransformRecipeDefinition.self, forKey: .value))
        case .brewingMixRecipe: self = .brewingMixRecipe(try values.decode(BrewingMixRecipeDefinition.self, forKey: .value))
        case .brewingContainerRecipe: self = .brewingContainerRecipe(try values.decode(BrewingContainerRecipeDefinition.self, forKey: .value))
        case .visualResource: self = .visualResource(try values.decode(VisualResource.self, forKey: .value))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .item(let item):
            try values.encode(Kind.item, forKey: .type)
            try values.encode(item, forKey: .value)
        case .block(let block):
            try values.encode(Kind.block, forKey: .type)
            try values.encode(block, forKey: .value)
        case .structure(let structure):
            try values.encode(Kind.structure, forKey: .type)
            try values.encode(structure, forKey: .value)
        case .biome(let biome):
            try values.encode(Kind.biome, forKey: .type)
            try values.encode(biome, forKey: .value)
        case .mechanic(let mechanic):
            try values.encode(Kind.mechanic, forKey: .type)
            try values.encode(mechanic, forKey: .value)
        case .scriptedDrink(let drink):
            try values.encode(Kind.scriptedDrink, forKey: .type)
            try values.encode(drink, forKey: .value)
        case .entity(let entity):
            try values.encode(Kind.entity, forKey: .type)
            try values.encode(entity, forKey: .value)
        case .spawnRule(let rule):
            try values.encode(Kind.spawnRule, forKey: .type)
            try values.encode(rule, forKey: .value)
        case .entityLoot(let loot):
            try values.encode(Kind.entityLoot, forKey: .type)
            try values.encode(loot, forKey: .value)
        case .shapedRecipe(let recipe):
            try values.encode(Kind.shapedRecipe, forKey: .type)
            try values.encode(recipe, forKey: .value)
        case .shapelessRecipe(let recipe):
            try values.encode(Kind.shapelessRecipe, forKey: .type)
            try values.encode(recipe, forKey: .value)
        case .furnaceRecipe(let recipe):
            try values.encode(Kind.furnaceRecipe, forKey: .type)
            try values.encode(recipe, forKey: .value)
        case .smithingTrimRecipe(let recipe):
            try values.encode(Kind.smithingTrimRecipe, forKey: .type)
            try values.encode(recipe, forKey: .value)
        case .smithingTransformRecipe(let recipe):
            try values.encode(Kind.smithingTransformRecipe, forKey: .type)
            try values.encode(recipe, forKey: .value)
        case .brewingMixRecipe(let recipe):
            try values.encode(Kind.brewingMixRecipe, forKey: .type)
            try values.encode(recipe, forKey: .value)
        case .brewingContainerRecipe(let recipe):
            try values.encode(Kind.brewingContainerRecipe, forKey: .type)
            try values.encode(recipe, forKey: .value)
        case .visualResource(let resource):
            try values.encode(Kind.visualResource, forKey: .type)
            try values.encode(resource, forKey: .value)
        }
    }
}

public struct AddOnProject: Codable, Equatable, Sendable, Identifiable {
    public static let currentSchemaVersion = 4

    public let schemaVersion: Int
    public let id: UUID
    public let namespace: String
    public let displayName: String
    public let shortDescription: String
    public let packUUIDs: PackUUIDs
    public let buildVersion: VersionTriplet
    public let targetProfileID: String
    public let originalPrompt: String
    public let content: [AddOnContentNode]

    public init(
        schemaVersion: Int = AddOnProject.currentSchemaVersion,
        id: UUID,
        namespace: String,
        displayName: String,
        shortDescription: String? = nil,
        packUUIDs: PackUUIDs,
        buildVersion: VersionTriplet,
        targetProfileID: String,
        originalPrompt: String,
        content: [AddOnContentNode]
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.namespace = namespace
        self.displayName = displayName
        self.shortDescription = Self.normalizedShortDescription(shortDescription, displayName: displayName, content: content)
        self.packUUIDs = packUUIDs
        self.buildVersion = buildVersion
        self.targetProfileID = targetProfileID
        self.originalPrompt = originalPrompt
        self.content = content
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, namespace, displayName, shortDescription, packUUIDs, buildVersion, targetProfileID, originalPrompt, content
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let schemaVersion = try values.decode(Int.self, forKey: .schemaVersion)
        let displayName = try values.decode(String.self, forKey: .displayName)
        let content = try values.decode([AddOnContentNode].self, forKey: .content)
        self.init(
            schemaVersion: schemaVersion,
            id: try values.decode(UUID.self, forKey: .id),
            namespace: try values.decode(String.self, forKey: .namespace),
            displayName: displayName,
            shortDescription: try values.decodeIfPresent(String.self, forKey: .shortDescription),
            packUUIDs: try values.decode(PackUUIDs.self, forKey: .packUUIDs),
            buildVersion: try values.decode(VersionTriplet.self, forKey: .buildVersion),
            targetProfileID: try values.decode(String.self, forKey: .targetProfileID),
            originalPrompt: try values.decode(String.self, forKey: .originalPrompt),
            content: content
        )
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(schemaVersion, forKey: .schemaVersion)
        try values.encode(id, forKey: .id)
        try values.encode(namespace, forKey: .namespace)
        try values.encode(displayName, forKey: .displayName)
        try values.encode(shortDescription, forKey: .shortDescription)
        try values.encode(packUUIDs, forKey: .packUUIDs)
        try values.encode(buildVersion, forKey: .buildVersion)
        try values.encode(targetProfileID, forKey: .targetProfileID)
        try values.encode(originalPrompt, forKey: .originalPrompt)
        try values.encode(content, forKey: .content)
    }

    public var items: [ItemDefinition] {
        content.compactMap { if case .item(let item) = $0 { item } else { nil } }
    }

    public var recipes: [ShapedRecipeDefinition] {
        content.compactMap { if case .shapedRecipe(let recipe) = $0 { recipe } else { nil } }
    }

    public var shapelessRecipes: [ShapelessRecipeDefinition] {
        content.compactMap { if case .shapelessRecipe(let recipe) = $0 { recipe } else { nil } }
    }

    public var furnaceRecipes: [FurnaceRecipeDefinition] {
        content.compactMap { if case .furnaceRecipe(let recipe) = $0 { recipe } else { nil } }
    }

    public var smithingTrimRecipes: [SmithingTrimRecipeDefinition] {
        content.compactMap { if case .smithingTrimRecipe(let recipe) = $0 { recipe } else { nil } }
    }

    public var smithingTransformRecipes: [SmithingTransformRecipeDefinition] {
        content.compactMap { if case .smithingTransformRecipe(let recipe) = $0 { recipe } else { nil } }
    }

    public var brewingMixRecipes: [BrewingMixRecipeDefinition] {
        content.compactMap { if case .brewingMixRecipe(let recipe) = $0 { recipe } else { nil } }
    }

    public var brewingContainerRecipes: [BrewingContainerRecipeDefinition] {
        content.compactMap { if case .brewingContainerRecipe(let recipe) = $0 { recipe } else { nil } }
    }

    public var allRecipeIDs: [ContentID] { recipes.map(\.id) + shapelessRecipes.map(\.id) + furnaceRecipes.map(\.id) + smithingTrimRecipes.map(\.id) + smithingTransformRecipes.map(\.id) + brewingMixRecipes.map(\.id) + brewingContainerRecipes.map(\.id) }

    public var blocks: [BlockDefinition] {
        content.compactMap { if case .block(let block) = $0 { block } else { nil } }
    }
    public var structures: [StructureDefinition] {
        content.compactMap { if case .structure(let structure) = $0 { structure } else { nil } }
    }

    public var biomes: [BiomeDefinition] {
        content.compactMap { if case .biome(let biome) = $0 { biome } else { nil } }
    }

    public var mechanics: [MechanicDefinition] {
        content.compactMap { if case .mechanic(let mechanic) = $0 { mechanic } else { nil } }
    }

    public var scriptedDrinks: [ScriptedDrinkDefinition] {
        content.compactMap { if case .scriptedDrink(let drink) = $0 { drink } else { nil } }
    }

    public var entities: [EntityDefinition] {
        content.compactMap { if case .entity(let entity) = $0 { entity } else { nil } }
    }
    public var spawnRules: [SpawnDefinition] {
        content.compactMap { if case .spawnRule(let rule) = $0 { rule } else { nil } }
    }
    public var entityLootTables: [LootDefinition] {
        content.compactMap { if case .entityLoot(let loot) = $0 { loot } else { nil } }
    }
    public var visualResources: [VisualResource] {
        content.compactMap { if case .visualResource(let resource) = $0 { resource } else { nil } }
    }

    public func migratedToCurrentSchema() throws -> AddOnProject {
        guard schemaVersion <= Self.currentSchemaVersion else { throw AddOnProjectError.unsupportedProjectSchema(schemaVersion) }
        guard schemaVersion != Self.currentSchemaVersion else { return self }
        let migratedContent = Self.migrateLegacyCropContent(content)
        let needsCropScript = migratedContent.contains { node in
            if case .block(let block) = node { return block.growthStages != nil }
            return false
        }
        let migratedUUIDs = needsCropScript ? packUUIDs.addingDeterministicBehaviorScriptModule() : packUUIDs
        return AddOnProject(schemaVersion: Self.currentSchemaVersion, id: id, namespace: namespace, displayName: displayName, shortDescription: shortDescription, packUUIDs: migratedUUIDs, buildVersion: buildVersion, targetProfileID: targetProfileID, originalPrompt: originalPrompt, content: migratedContent)
    }

    private static func migrateLegacyCropContent(_ content: [AddOnContentNode]) -> [AddOnContentNode] {
        let originalBlocks = content.compactMap { if case .block(let block) = $0 { block } else { nil } }
        let originalItems = content.compactMap { if case .item(let item) = $0 { item } else { nil } }
        let originalVisuals = content.compactMap { if case .visualResource(let visual) = $0 { visual } else { nil } }
        let visualsByID = Dictionary(grouping: originalVisuals, by: \.id)
        let nonCropTerrainIDs = Set(originalBlocks.filter { $0.growthStages == nil }.map(\.terrainResourceID))
        let terrainReferenceCounts = Dictionary(grouping: originalBlocks, by: \.terrainResourceID).mapValues(\.count)
        let reservedVisualIDs = Set(originalVisuals.map(\.id))
        var allocatedVisualIDs: Set<ContentID> = []
        var replacementBlocks: [ContentID: BlockDefinition] = [:]
        var replacementVisuals: [ContentID: VisualResource] = [:]
        var seedToCrop: [ContentID: ContentID] = [:]

        let recipeOutputs = Set(content.compactMap { node -> ContentID? in
            let resultItem: ContentReference?
            switch node {
            case .shapedRecipe(let recipe): resultItem = recipe.result.item
            case .shapelessRecipe(let recipe): resultItem = recipe.result.item
            case .furnaceRecipe(let recipe): resultItem = recipe.result.item
            case .smithingTransformRecipe(let recipe): resultItem = recipe.result.item
            case .brewingMixRecipe(let recipe): resultItem = recipe.output
            case .brewingContainerRecipe(let recipe): resultItem = recipe.output
            default: resultItem = nil
            }
            guard let resultItem, case .generated(let itemID) = resultItem else { return nil }
            return itemID
        })

        for block in originalBlocks where block.growthStages != nil {
            guard let stageCount = block.growthStages, (2...16).contains(stageCount) else { continue }
            let seedID: ContentID?
            if let explicitSeedID = block.seedItemID {
                seedID = originalItems.contains(where: { $0.id == explicitSeedID }) ? explicitSeedID : nil
            } else {
                let conventionalSeedID: ContentID? = block.id.rawValue.hasSuffix("_crop")
                    ? ContentID(String(block.id.rawValue.dropLast("_crop".count)) + "_seed")
                    : nil
                if let conventionalSeedID, originalItems.contains(where: { $0.id == conventionalSeedID }) {
                    seedID = conventionalSeedID
                } else {
                    let recipeLinkedSeeds = originalItems.filter { item in
                        guard recipeOutputs.contains(item.id), item.id != block.lootDropID,
                              let visual = visualsByID[item.visualResourceID], visual.count == 1 else { return false }
                        return visual[0].kind == .seedPixelArt
                    }.map(\.id)
                    seedID = recipeLinkedSeeds.count == 1 ? recipeLinkedSeeds[0] : nil
                }
            }
            let existingResourceIDs = block.growthStageResourceIDs
            let baseVisual = visualsByID[block.terrainResourceID]?.first
            let sharedBase = (terrainReferenceCounts[block.terrainResourceID] ?? 0) > 1
            var resourceIDs: [ContentID] = []
            for stage in 0..<stageCount {
                let explicitID = existingResourceIDs.flatMap { $0.indices.contains(stage) ? $0[stage] : nil }
                let candidate: ContentID?
                let explicitIDIsSafe: Bool = {
                    guard let explicitID,
                          !nonCropTerrainIDs.contains(explicitID),
                          !allocatedVisualIDs.contains(explicitID) else { return false }
                    guard let existing = visualsByID[explicitID] else { return true }
                    return existing.allSatisfy { $0.kind == .cropTerrain }
                }()
                if let explicitID, explicitIDIsSafe, stage != 0 || explicitID != block.terrainResourceID || !sharedBase {
                    candidate = explicitID
                } else if stage == 0,
                          !sharedBase,
                          !nonCropTerrainIDs.contains(block.terrainResourceID),
                          !allocatedVisualIDs.contains(block.terrainResourceID) {
                    candidate = block.terrainResourceID
                } else {
                    candidate = nil
                }

                let resourceID = candidate ?? Self.allocateCropStageResourceID(
                    blockID: block.id,
                    stage: stage,
                    reservedVisualIDs: reservedVisualIDs,
                    allocatedVisualIDs: &allocatedVisualIDs
                )
                allocatedVisualIDs.insert(resourceID)
                resourceIDs.append(resourceID)
                replacementVisuals[resourceID] = VisualResource(
                    id: resourceID,
                    kind: .cropTerrain,
                    color: baseVisual?.color ?? .green,
                    growthStage: stage,
                    growthStageCount: stageCount
                )
            }
            replacementBlocks[block.id] = BlockDefinition(
                id: block.id,
                displayName: block.displayName,
                destroyTime: block.destroyTime,
                mapColor: block.mapColor,
                terrainResourceID: resourceIDs[0],
                lootDropID: block.lootDropID,
                growthStages: block.growthStages,
                seedItemID: seedID,
                growthStageResourceIDs: resourceIDs
            )
            if let seedID { seedToCrop[seedID] = block.id }
        }

        var result: [AddOnContentNode] = []
        for node in content {
            switch node {
            case .block(let block):
                result.append(.block(replacementBlocks[block.id] ?? block))
            case .item(let item):
                if let cropID = seedToCrop[item.id], item.traits.blockPlacer == nil {
                    let traits = ItemTraits(
                        combat: item.traits.combat,
                        durability: item.traits.durability,
                        handEquipped: item.traits.handEquipped,
                        maximumStackSize: item.traits.maximumStackSize,
                        armor: item.traits.armor,
                        food: item.traits.food,
                        fuel: item.traits.fuel,
                        enchantment: item.traits.enchantment,
                        entityPlacer: item.traits.entityPlacer,
                        blockPlacer: BlockPlacerTrait(blockID: cropID)
                    )
                    result.append(.item(ItemDefinition(id: item.id, displayName: item.displayName, menuCategory: item.menuCategory, menuGroup: item.menuGroup, traits: traits, visualResourceID: item.visualResourceID)))
                } else {
                    result.append(node)
                }
            case .visualResource(let resource):
                result.append(.visualResource(replacementVisuals[resource.id] ?? resource))
            default:
                result.append(node)
            }
        }

        let existingVisualIDs = Set(result.compactMap { node -> ContentID? in
            if case .visualResource(let visual) = node { return visual.id }
            return nil
        })
        for visual in replacementVisuals.values where !existingVisualIDs.contains(visual.id) {
            result.append(.visualResource(visual))
        }
        return result
    }

    private static func allocateCropStageResourceID(
        blockID: ContentID,
        stage: Int,
        reservedVisualIDs: Set<ContentID>,
        allocatedVisualIDs: inout Set<ContentID>
    ) -> ContentID {
        let base = "\(blockID.rawValue)_stage_\(stage)"
        var candidate = ContentID(base)
        var suffix = 1
        while reservedVisualIDs.contains(candidate) || allocatedVisualIDs.contains(candidate) {
            candidate = ContentID("\(base)_migration_\(suffix)")
            suffix += 1
        }
        return candidate
    }

    public static func sword(
        displayName: String,
        color: PixelArtColor = .blue,
        attackBonus: Int = 10,
        durability: Int = 500,
        craftingIngredient: String = "minecraft:diamond",
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard trimmedName.count <= 32 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...30).contains(attackBonus) else { throw AddOnProjectError.invalidAttackBonus }
        guard (50...2_000).contains(durability) else { throw AddOnProjectError.invalidDurability }
        guard profile.vanillaItemIdentifiers.contains(craftingIngredient) else {
            throw AddOnProjectError.unsupportedVanillaItem(craftingIngredient)
        }
        let contentID = ContentID(
            BedrockIdentifier.make(displayName: trimmedName, suffix: identity.contentSuffix).pathComponent
        )
        let item = ItemDefinition(
            id: contentID,
            displayName: trimmedName,
            menuCategory: .equipment,
            menuGroup: "minecraft:itemGroup.name.sword",
            traits: ItemTraits(
                combat: CombatTrait(attackBonus: attackBonus),
                durability: DurabilityTrait(maximum: durability),
                handEquipped: true,
                maximumStackSize: 1
            ),
            visualResourceID: contentID
        )
        let recipe = ShapedRecipeDefinition(
            id: ContentID("\(contentID.rawValue)_recipe"),
            tags: ["crafting_table"],
            pattern: [" M ", " M ", " S "],
            ingredients: [
                "M": .vanilla(craftingIngredient),
                "S": .vanilla("minecraft:stick")
            ],
            result: RecipeResult(item: .generated(contentID), count: 1),
            unlock: [.vanilla(craftingIngredient)]
        )
        let visual = VisualResource(id: contentID, kind: .swordPixelArt, color: color)
        return AddOnProject(
            id: identity.projectID,
            namespace: identity.namespace,
            displayName: trimmedName,
            shortDescription: shortDescription,
            packUUIDs: identity.packUUIDs,
            buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0),
            targetProfileID: profile.id,
            originalPrompt: originalPrompt,
            content: [.item(item), .shapedRecipe(recipe), .visualResource(visual)]
        )
    }

    public static func materialSwordSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        swordDisplayName: String? = nil,
        attackBonus: Int = 10,
        durability: Int = 500,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (1...30).contains(attackBonus) else { throw AddOnProjectError.invalidAttackBonus }
        guard (50...2_000).contains(durability) else { throw AddOnProjectError.invalidDurability }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }
        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let swordID = ContentID("\(stem)_sword")
        let ingot = ItemDefinition(id: ingotID, displayName: "\(material) Ingot", menuCategory: .items, menuGroup: nil, traits: ItemTraits(), visualResourceID: ingotID)
        let sword = ItemDefinition(id: swordID, displayName: swordDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "\(material) Sword", menuCategory: .equipment, menuGroup: "minecraft:itemGroup.name.sword", traits: ItemTraits(combat: CombatTrait(attackBonus: attackBonus), durability: DurabilityTrait(maximum: durability), handEquipped: true, maximumStackSize: 1, enchantment: EnchantmentTrait(value: 10)), visualResourceID: swordID)
        let ingotRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_ingot_recipe"), tags: ["crafting_table"], ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount), result: RecipeResult(item: .generated(ingotID), count: 1), unlock: [.vanilla(sourceItem)])
        let swordRecipe = ShapedRecipeDefinition(id: ContentID("\(stem)_sword_recipe"), tags: ["crafting_table"], pattern: [" I ", " I ", " S "], ingredients: ["I": .generated(ingotID), "S": .vanilla("minecraft:stick")], result: RecipeResult(item: .generated(swordID), count: 1), unlock: [.generated(ingotID)])
        return AddOnProject(id: identity.projectID, namespace: identity.namespace, displayName: material, shortDescription: shortDescription, packUUIDs: identity.packUUIDs, buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0), targetProfileID: profile.id, originalPrompt: originalPrompt, content: [.item(ingot), .item(sword), .shapelessRecipe(ingotRecipe), .shapedRecipe(swordRecipe), .visualResource(VisualResource(id: ingotID, kind: .ingotPixelArt, color: color)), .visualResource(VisualResource(id: swordID, kind: .swordPixelArt, color: color))])
    }

    public static func materialToolSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        attackBonus: Int = 10,
        durability: Int = 500,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (1...30).contains(attackBonus) else { throw AddOnProjectError.invalidAttackBonus }
        guard (50...2_000).contains(durability) else { throw AddOnProjectError.invalidDurability }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let ingot = ItemDefinition(
            id: ingotID,
            displayName: "\(material) Ingot",
            menuCategory: .items,
            menuGroup: nil,
            traits: ItemTraits(),
            visualResourceID: ingotID
        )
        let toolSpecs: [MaterialToolSpec] = [
            MaterialToolSpec(suffix: "sword", displayName: "\(material) Sword", menuGroup: "minecraft:itemGroup.name.sword", visualKind: .swordPixelArt, pattern: [" I ", " I ", " S "], attackBonus: attackBonus),
            MaterialToolSpec(suffix: "pickaxe", displayName: "\(material) Pickaxe", menuGroup: "minecraft:itemGroup.name.pickaxe", visualKind: .pickaxePixelArt, pattern: ["III", " S ", " S "], attackBonus: max(1, attackBonus - 4)),
            MaterialToolSpec(suffix: "axe", displayName: "\(material) Axe", menuGroup: "minecraft:itemGroup.name.axe", visualKind: .axePixelArt, pattern: ["II ", "IS ", " S "], attackBonus: max(1, attackBonus - 2)),
            MaterialToolSpec(suffix: "shovel", displayName: "\(material) Shovel", menuGroup: "minecraft:itemGroup.name.shovel", visualKind: .shovelPixelArt, pattern: [" I ", " S ", " S "], attackBonus: max(1, attackBonus - 5)),
            MaterialToolSpec(suffix: "hoe", displayName: "\(material) Hoe", menuGroup: "minecraft:itemGroup.name.hoe", visualKind: .hoePixelArt, pattern: ["II ", " S ", " S "], attackBonus: max(1, attackBonus - 7))
        ]
        let tools = toolSpecs.map { spec in
            let id = ContentID("\(stem)_\(spec.suffix)")
            return ItemDefinition(
                id: id,
                displayName: spec.displayName,
                menuCategory: .equipment,
                menuGroup: spec.menuGroup,
                traits: ItemTraits(
                    combat: CombatTrait(attackBonus: spec.attackBonus),
                    durability: DurabilityTrait(maximum: durability),
                    handEquipped: true,
                    maximumStackSize: 1
                ),
                visualResourceID: id
            )
        }
        let ingotRecipe = ShapelessRecipeDefinition(
            id: ContentID("\(stem)_ingot_recipe"),
            tags: ["crafting_table"],
            ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount),
            result: RecipeResult(item: .generated(ingotID), count: 1),
            unlock: [.vanilla(sourceItem)]
        )
        let toolRecipes = zip(toolSpecs, tools).map { spec, item in
            ShapedRecipeDefinition(
                id: ContentID("\(item.id.rawValue)_recipe"),
                tags: ["crafting_table"],
                pattern: spec.pattern,
                ingredients: ["I": .generated(ingotID), "S": .vanilla("minecraft:stick")],
                result: RecipeResult(item: .generated(item.id), count: 1),
                unlock: [.generated(ingotID)]
            )
        }
        let visuals = [VisualResource(id: ingotID, kind: .ingotPixelArt, color: color)] + zip(toolSpecs, tools).map { spec, item in
            VisualResource(id: item.id, kind: spec.visualKind, color: color)
        }
        return AddOnProject(
            id: identity.projectID,
            namespace: identity.namespace,
            displayName: material,
            shortDescription: shortDescription,
            packUUIDs: identity.packUUIDs,
            buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0),
            targetProfileID: profile.id,
            originalPrompt: originalPrompt,
            content: [.item(ingot)] + tools.map(AddOnContentNode.item) + [.shapelessRecipe(ingotRecipe)] + toolRecipes.map(AddOnContentNode.shapedRecipe) + visuals.map(AddOnContentNode.visualResource)
        )
    }

    public static func materialWeaponSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        attackBonus: Int = 10,
        durability: Int = 500,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (1...30).contains(attackBonus) else { throw AddOnProjectError.invalidAttackBonus }
        guard (50...2_000).contains(durability) else { throw AddOnProjectError.invalidDurability }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let ingot = ItemDefinition(
            id: ingotID,
            displayName: "\(material) Ingot",
            menuCategory: .items,
            menuGroup: nil,
            traits: ItemTraits(),
            visualResourceID: ingotID
        )
        let weaponSpecs: [MaterialWeaponSpec] = [
            MaterialWeaponSpec(suffix: "sword", displayName: "\(material) Sword", menuGroup: "minecraft:itemGroup.name.sword", visualKind: .swordPixelArt, pattern: [" I ", " I ", " S "], attackBonus: attackBonus),
            MaterialWeaponSpec(suffix: "dagger", displayName: "\(material) Dagger", menuGroup: "minecraft:itemGroup.name.sword", visualKind: .daggerPixelArt, pattern: [" I ", " S "], attackBonus: max(1, attackBonus - 3)),
            MaterialWeaponSpec(suffix: "spear", displayName: "\(material) Spear", menuGroup: "minecraft:itemGroup.name.sword", visualKind: .spearPixelArt, pattern: ["  I", " S ", "S  "], attackBonus: max(1, attackBonus - 1)),
            MaterialWeaponSpec(suffix: "hammer", displayName: "\(material) Hammer", menuGroup: "minecraft:itemGroup.name.sword", visualKind: .hammerPixelArt, pattern: ["III", " S ", " S "], attackBonus: min(30, attackBonus + 3))
        ]
        let weapons = weaponSpecs.map { spec in
            let id = ContentID("\(stem)_\(spec.suffix)")
            return ItemDefinition(
                id: id,
                displayName: spec.displayName,
                menuCategory: .equipment,
                menuGroup: spec.menuGroup,
                traits: ItemTraits(
                    combat: CombatTrait(attackBonus: spec.attackBonus),
                    durability: DurabilityTrait(maximum: durability),
                    handEquipped: true,
                    maximumStackSize: 1
                ),
                visualResourceID: id
            )
        }
        let ingotRecipe = ShapelessRecipeDefinition(
            id: ContentID("\(stem)_ingot_recipe"),
            tags: ["crafting_table"],
            ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount),
            result: RecipeResult(item: .generated(ingotID), count: 1),
            unlock: [.vanilla(sourceItem)]
        )
        let weaponRecipes = zip(weaponSpecs, weapons).map { spec, item in
            ShapedRecipeDefinition(
                id: ContentID("\(item.id.rawValue)_recipe"),
                tags: ["crafting_table"],
                pattern: spec.pattern,
                ingredients: ["I": .generated(ingotID), "S": .vanilla("minecraft:stick")],
                result: RecipeResult(item: .generated(item.id), count: 1),
                unlock: [.generated(ingotID)]
            )
        }
        let visuals = [VisualResource(id: ingotID, kind: .ingotPixelArt, color: color)] + zip(weaponSpecs, weapons).map { spec, item in
            VisualResource(id: item.id, kind: spec.visualKind, color: color)
        }
        return AddOnProject(
            id: identity.projectID,
            namespace: identity.namespace,
            displayName: material,
            shortDescription: shortDescription,
            packUUIDs: identity.packUUIDs,
            buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0),
            targetProfileID: profile.id,
            originalPrompt: originalPrompt,
            content: [.item(ingot)] + weapons.map(AddOnContentNode.item) + [.shapelessRecipe(ingotRecipe)] + weaponRecipes.map(AddOnContentNode.shapedRecipe) + visuals.map(AddOnContentNode.visualResource)
        )
    }

    public static func materialArmorSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        protection: Int = 15,
        durability: Int = 500,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (4...20).contains(protection) else { throw AddOnProjectError.invalidArmorProtection }
        guard (50...2_000).contains(durability) else { throw AddOnProjectError.invalidDurability }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let ingot = ItemDefinition(
            id: ingotID,
            displayName: "\(material) Ingot",
            menuCategory: .items,
            menuGroup: nil,
            traits: ItemTraits(),
            visualResourceID: ingotID
        )

        // Distributes the requested total protection across pieces using vanilla's ratio
        // (helmet 3 : chestplate 8 : leggings 6 : boots 3, out of a total of 20).
        func distributedProtection(_ ratio: Int) -> Int {
            max(0, Int((Double(protection) * Double(ratio) / 20).rounded()))
        }

        let layerOneID = ContentID("\(stem)_armor_layer_1")
        let layerTwoID = ContentID("\(stem)_armor_layer_2")

        let armorSpecs: [MaterialArmorSpec] = [
            MaterialArmorSpec(suffix: "helmet", displayName: "\(material) Helmet", menuGroup: "minecraft:itemGroup.name.helmet", visualKind: .helmetPixelArt, pattern: ["III", "I I"], slot: .head, protection: distributedProtection(3), layerResourceID: layerOneID),
            MaterialArmorSpec(suffix: "chestplate", displayName: "\(material) Chestplate", menuGroup: "minecraft:itemGroup.name.chestplate", visualKind: .chestplatePixelArt, pattern: ["I I", "III", "III"], slot: .chest, protection: distributedProtection(8), layerResourceID: layerOneID),
            MaterialArmorSpec(suffix: "leggings", displayName: "\(material) Leggings", menuGroup: "minecraft:itemGroup.name.leggings", visualKind: .leggingsPixelArt, pattern: ["III", "I I", "I I"], slot: .legs, protection: distributedProtection(6), layerResourceID: layerTwoID),
            MaterialArmorSpec(suffix: "boots", displayName: "\(material) Boots", menuGroup: "minecraft:itemGroup.name.boots", visualKind: .bootsPixelArt, pattern: ["I I", "I I"], slot: .feet, protection: distributedProtection(3), layerResourceID: layerOneID)
        ]
        let armorPieces = armorSpecs.map { spec in
            let id = ContentID("\(stem)_\(spec.suffix)")
            return ItemDefinition(
                id: id,
                displayName: spec.displayName,
                menuCategory: .equipment,
                menuGroup: spec.menuGroup,
                traits: ItemTraits(
                    durability: DurabilityTrait(maximum: durability),
                    handEquipped: false,
                    maximumStackSize: 1,
                    armor: ArmorTrait(slot: spec.slot, protection: spec.protection, layerResourceID: spec.layerResourceID)
                ),
                visualResourceID: id
            )
        }
        let ingotRecipe = ShapelessRecipeDefinition(
            id: ContentID("\(stem)_ingot_recipe"),
            tags: ["crafting_table"],
            ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount),
            result: RecipeResult(item: .generated(ingotID), count: 1),
            unlock: [.vanilla(sourceItem)]
        )
        let armorRecipes = zip(armorSpecs, armorPieces).map { spec, item in
            ShapedRecipeDefinition(
                id: ContentID("\(item.id.rawValue)_recipe"),
                tags: ["crafting_table"],
                pattern: spec.pattern,
                ingredients: ["I": .generated(ingotID)],
                result: RecipeResult(item: .generated(item.id), count: 1),
                unlock: [.generated(ingotID)]
            )
        }
        let iconVisuals = [VisualResource(id: ingotID, kind: .ingotPixelArt, color: color)] + zip(armorSpecs, armorPieces).map { spec, item in
            VisualResource(id: item.id, kind: spec.visualKind, color: color)
        }
        let layerVisuals = [
            VisualResource(id: layerOneID, kind: .armorLayerOne, color: color),
            VisualResource(id: layerTwoID, kind: .armorLayerTwo, color: color)
        ]
        return AddOnProject(
            id: identity.projectID,
            namespace: identity.namespace,
            displayName: material,
            shortDescription: shortDescription,
            packUUIDs: identity.packUUIDs,
            buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0),
            targetProfileID: profile.id,
            originalPrompt: originalPrompt,
            content: [.item(ingot)] + armorPieces.map(AddOnContentNode.item) + [.shapelessRecipe(ingotRecipe)] + armorRecipes.map(AddOnContentNode.shapedRecipe) + (iconVisuals + layerVisuals).map(AddOnContentNode.visualResource)
        )
    }

    private static func normalizedShortDescription(_ description: String?, displayName: String, content: [AddOnContentNode]) -> String {
        let trimmed = description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty {
            return String(trimmed.prefix(180))
        }
        let itemCount = content.reduce(0) { count, node in
            if case .item = node { count + 1 } else { count }
        }
        if itemCount > 1 {
            return "\(displayName) adds \(itemCount) custom items with matching crafting recipes."
        }
        return "\(displayName) adds a custom craftable item for Minecraft Bedrock."
    }
}

private extension String { var nonEmpty: String? { isEmpty ? nil : self } }

private struct MaterialToolSpec {
    let suffix: String
    let displayName: String
    let menuGroup: String
    let visualKind: VisualResourceKind
    let pattern: [String]
    let attackBonus: Int
}

private struct MaterialWeaponSpec {
    let suffix: String
    let displayName: String
    let menuGroup: String
    let visualKind: VisualResourceKind
    let pattern: [String]
    let attackBonus: Int
}

private struct MaterialArmorSpec {
    let suffix: String
    let displayName: String
    let menuGroup: String
    let visualKind: VisualResourceKind
    let pattern: [String]
    let slot: ArmorSlot
    let protection: Int
    let layerResourceID: ContentID
}

private struct MaterialConsumableSpec {
    let suffix: String
    let displayName: String
    let menuGroup: String
    let visualKind: VisualResourceKind
    let pattern: [String]
}

extension AddOnProject {
    public static func materialBlockSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        destroyTime: Double = 3.0,
        mapColor: String = "#5CDBD5",
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (0.5...10.0).contains(destroyTime) else { throw AddOnProjectError.invalidBlockDestroyTime }
        guard BlockMapColor.allowedHexValues.contains(mapColor) else { throw AddOnProjectError.invalidBlockMapColor }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let blockID = ContentID("\(stem)_block")
        let terrainID = ContentID("\(stem)_block_terrain")
        let ingot = ItemDefinition(id: ingotID, displayName: "\(material) Ingot", menuCategory: .items, menuGroup: nil, traits: ItemTraits(), visualResourceID: ingotID)
        let blockItem = ItemDefinition(id: blockID, displayName: "\(material) Block", menuCategory: .items, menuGroup: nil, traits: ItemTraits(maximumStackSize: 64), visualResourceID: blockID)
        let block = BlockDefinition(id: blockID, displayName: "\(material) Block", destroyTime: destroyTime, mapColor: mapColor, terrainResourceID: terrainID)
        let ingotRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_ingot_recipe"), tags: ["crafting_table"], ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount), result: RecipeResult(item: .generated(ingotID), count: 1), unlock: [.vanilla(sourceItem)])
        let blockRecipe = ShapedRecipeDefinition(id: ContentID("\(stem)_block_recipe"), tags: ["crafting_table"], pattern: ["III", "III", "III"], ingredients: ["I": .generated(ingotID)], result: RecipeResult(item: .generated(blockID), count: 1), unlock: [.generated(ingotID)])
        let deconstructRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_block_deconstruct_recipe"), tags: ["crafting_table"], ingredients: [.generated(blockID)], result: RecipeResult(item: .generated(ingotID), count: 9), unlock: [.generated(blockID)])
        let visuals = [
            VisualResource(id: ingotID, kind: .ingotPixelArt, color: color),
            VisualResource(id: blockID, kind: .blockPixelArt, color: color),
            VisualResource(id: terrainID, kind: .blockTerrain, color: color)
        ]
        return AddOnProject(id: identity.projectID, namespace: identity.namespace, displayName: material, shortDescription: shortDescription, packUUIDs: identity.packUUIDs, buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0), targetProfileID: profile.id, originalPrompt: originalPrompt, content: [.item(ingot), .item(blockItem), .block(block), .shapelessRecipe(ingotRecipe), .shapedRecipe(blockRecipe), .shapelessRecipe(deconstructRecipe)] + visuals.map(AddOnContentNode.visualResource))
    }

    public static func materialConsumableSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        nutrition: Int = 6,
        saturationModifier: String = "0.6",
        canAlwaysEat: Bool = false,
        fuelDuration: Double = 12.0,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (1...20).contains(nutrition) else { throw AddOnProjectError.invalidNutrition }
        guard let saturation = Double(saturationModifier), (0.1...5.0).contains(saturation) else {
            throw AddOnProjectError.invalidSaturation
        }
        guard (1.0...200.0).contains(fuelDuration) else { throw AddOnProjectError.invalidFuelDuration }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let foodID = ContentID("\(stem)_food")
        let fuelID = ContentID("\(stem)_fuel")
        let ingot = ItemDefinition(
            id: ingotID,
            displayName: "\(material) Ingot",
            menuCategory: .items,
            menuGroup: nil,
            traits: ItemTraits(),
            visualResourceID: ingotID
        )
        let food = ItemDefinition(
            id: foodID,
            displayName: "\(material) Food",
            menuCategory: .items,
            menuGroup: nil,
            traits: ItemTraits(
                maximumStackSize: 64,
                food: FoodTrait(nutrition: nutrition, saturationModifier: saturationModifier, canAlwaysEat: canAlwaysEat)
            ),
            visualResourceID: foodID
        )
        let fuel = ItemDefinition(
            id: fuelID,
            displayName: "\(material) Fuel",
            menuCategory: .items,
            menuGroup: nil,
            traits: ItemTraits(
                maximumStackSize: 64,
                fuel: FuelTrait(duration: fuelDuration)
            ),
            visualResourceID: fuelID
        )
        let ingotRecipe = ShapelessRecipeDefinition(
            id: ContentID("\(stem)_ingot_recipe"),
            tags: ["crafting_table"],
            ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount),
            result: RecipeResult(item: .generated(ingotID), count: 1),
            unlock: [.vanilla(sourceItem)]
        )
        let foodRecipe = ShapedRecipeDefinition(
            id: ContentID("\(stem)_food_recipe"),
            tags: ["crafting_table"],
            pattern: ["III", "I I"],
            ingredients: ["I": .generated(ingotID)],
            result: RecipeResult(item: .generated(foodID), count: 4),
            unlock: [.generated(ingotID)]
        )
        let fuelRecipe = ShapedRecipeDefinition(
            id: ContentID("\(stem)_fuel_recipe"),
            tags: ["crafting_table"],
            pattern: ["II", "II"],
            ingredients: ["I": .generated(ingotID)],
            result: RecipeResult(item: .generated(fuelID), count: 4),
            unlock: [.generated(ingotID)]
        )
        let visuals = [
            VisualResource(id: ingotID, kind: .ingotPixelArt, color: color),
            VisualResource(id: foodID, kind: .foodPixelArt, color: color),
            VisualResource(id: fuelID, kind: .fuelPixelArt, color: color)
        ]
        return AddOnProject(
            id: identity.projectID,
            namespace: identity.namespace,
            displayName: material,
            shortDescription: shortDescription,
            packUUIDs: identity.packUUIDs,
            buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0),
            targetProfileID: profile.id,
            originalPrompt: originalPrompt,
            content: [.item(ingot), .item(food), .item(fuel), .shapelessRecipe(ingotRecipe), .shapedRecipe(foodRecipe), .shapedRecipe(fuelRecipe)] + visuals.map(AddOnContentNode.visualResource)
        )
    }

    public static func materialFurnaceSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        attackBonus: Int = 10,
        durability: Int = 500,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...30).contains(attackBonus) else { throw AddOnProjectError.invalidAttackBonus }
        guard (50...2_000).contains(durability) else { throw AddOnProjectError.invalidDurability }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let swordID = ContentID("\(stem)_sword")
        let ingot = ItemDefinition(id: ingotID, displayName: "\(material) Ingot", menuCategory: .items, menuGroup: nil, traits: ItemTraits(), visualResourceID: ingotID)
        let sword = ItemDefinition(id: swordID, displayName: "\(material) Sword", menuCategory: .equipment, menuGroup: "minecraft:itemGroup.name.sword", traits: ItemTraits(combat: CombatTrait(attackBonus: attackBonus), durability: DurabilityTrait(maximum: durability), handEquipped: true, maximumStackSize: 1), visualResourceID: swordID)
        let furnaceRecipe = FurnaceRecipeDefinition(id: ContentID("\(stem)_ingot_furnace_recipe"), tags: ["furnace"], input: .vanilla(sourceItem), result: RecipeResult(item: .generated(ingotID), count: 1), unlock: [.vanilla(sourceItem)])
        let swordRecipe = ShapedRecipeDefinition(id: ContentID("\(stem)_sword_recipe"), tags: ["crafting_table"], pattern: [" I ", " I ", " S "], ingredients: ["I": .generated(ingotID), "S": .vanilla("minecraft:stick")], result: RecipeResult(item: .generated(swordID), count: 1), unlock: [.generated(ingotID)])
        let visuals = [
            VisualResource(id: ingotID, kind: .ingotPixelArt, color: color),
            VisualResource(id: swordID, kind: .swordPixelArt, color: color)
        ]
        return AddOnProject(id: identity.projectID, namespace: identity.namespace, displayName: material, shortDescription: shortDescription, packUUIDs: identity.packUUIDs, buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0), targetProfileID: profile.id, originalPrompt: originalPrompt, content: [.item(ingot), .item(sword), .furnaceRecipe(furnaceRecipe), .shapedRecipe(swordRecipe)] + visuals.map(AddOnContentNode.visualResource))
    }

    public static func materialSmithingSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        attackBonus: Int = 10,
        durability: Int = 500,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (1...30).contains(attackBonus) else { throw AddOnProjectError.invalidAttackBonus }
        guard (50...2_000).contains(durability) else { throw AddOnProjectError.invalidDurability }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let swordID = ContentID("\(stem)_sword")
        let baseBladeID = ContentID("\(stem)_base_blade")
        let ingot = ItemDefinition(id: ingotID, displayName: "\(material) Ingot", menuCategory: .items, menuGroup: nil, traits: ItemTraits(), visualResourceID: ingotID)
        let baseBlade = ItemDefinition(id: baseBladeID, displayName: "\(material) Base Blade", menuCategory: .equipment, menuGroup: "minecraft:itemGroup.name.sword", traits: ItemTraits(durability: DurabilityTrait(maximum: durability), handEquipped: true, maximumStackSize: 1), visualResourceID: baseBladeID)
        let sword = ItemDefinition(id: swordID, displayName: "\(material) Sword", menuCategory: .equipment, menuGroup: "minecraft:itemGroup.name.sword", traits: ItemTraits(combat: CombatTrait(attackBonus: attackBonus), durability: DurabilityTrait(maximum: durability), handEquipped: true, maximumStackSize: 1), visualResourceID: swordID)
        let ingotRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_ingot_recipe"), tags: ["crafting_table"], ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount), result: RecipeResult(item: .generated(ingotID), count: 1), unlock: [.vanilla(sourceItem)])
        // The transform pair is a generated base blade plus a vanilla material. A generated item
        // cannot be the material: the engine requires minecraft:transform_materials on it and
        // only vanilla items carry that tag (run 46810408444: "addition item must have the
        // 'minecraft:transform_materials' tag", and the whole recipe never loaded). A generated
        // base is accepted once the compiler tags it minecraft:transformable_items (run
        // 46822739846 was refused untagged; run 46832237195 passed with the tag).
        let smithingTransformRecipe = SmithingTransformRecipeDefinition(
            id: ContentID("\(stem)_sword_smithing_recipe"),
            tags: ["smithing_table"],
            template: .vanilla("minecraft:netherite_upgrade_smithing_template"),
            base: .generated(baseBladeID),
            addition: .vanilla("minecraft:netherite_ingot"),
            result: RecipeResult(item: .generated(swordID), count: 1)
        )
        let smithingTrimRecipe = SmithingTrimRecipeDefinition(
            id: ContentID("\(stem)_trim_recipe"),
            tags: ["smithing_table"],
            template: .vanilla("minecraft:ward_armor_trim_smithing_template"),
            base: .tag("minecraft:trimmable_armors"),
            // The trim's material cell accepts only Bedrock's fixed list of vanilla trim
            // materials, redstone among them. A generated ingot is never on that list and the
            // recipe fails to load (run 46973433432), so the set trims with vanilla redstone.
            addition: .vanilla("minecraft:redstone")
        )
        let visuals = [
            VisualResource(id: ingotID, kind: .ingotPixelArt, color: color),
            VisualResource(id: baseBladeID, kind: .swordPixelArt, color: .silver),
            VisualResource(id: swordID, kind: .swordPixelArt, color: color)
        ]
        return AddOnProject(
            id: identity.projectID,
            namespace: identity.namespace,
            displayName: material,
            shortDescription: shortDescription,
            packUUIDs: identity.packUUIDs,
            buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0),
            targetProfileID: profile.id,
            originalPrompt: originalPrompt,
            content: [.item(ingot), .item(baseBlade), .item(sword), .shapelessRecipe(ingotRecipe), .smithingTransformRecipe(smithingTransformRecipe), .smithingTrimRecipe(smithingTrimRecipe)] + visuals.map(AddOnContentNode.visualResource)
        )
    }

    public static func materialBrewingSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let elixirID = ContentID("\(stem)_elixir")
        let splashElixirID = ContentID("\(stem)_splash_elixir")
        let ingot = ItemDefinition(id: ingotID, displayName: "\(material) Ingot", menuCategory: .items, menuGroup: nil, traits: ItemTraits(), visualResourceID: ingotID)
        let elixir = ItemDefinition(id: elixirID, displayName: "\(material) Elixir", menuCategory: .items, menuGroup: nil, traits: ItemTraits(maximumStackSize: 16), visualResourceID: elixirID)
        let splashElixir = ItemDefinition(id: splashElixirID, displayName: "\(material) Splash Elixir", menuCategory: .items, menuGroup: nil, traits: ItemTraits(maximumStackSize: 16), visualResourceID: splashElixirID)
        let ingotRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_ingot_recipe"), tags: ["crafting_table"], ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount), result: RecipeResult(item: .generated(ingotID), count: 1), unlock: [.vanilla(sourceItem)])
        let brewingMixRecipe = BrewingMixRecipeDefinition(
            id: ContentID("\(stem)_elixir_brewing_mix_recipe"),
            tags: ["brewing_stand"],
            // A brewing-mix input names one potion variant, as every vanilla brew_* mix does
            // (`minecraft:potion_type:awkward` in brew_awkward_sugar.json). Bare `minecraft:potion`
            // is the container-recipe shape; run 47295247445 showed the stand would not brew it
            // with a Potion of Swiftness in the bottle slot.
            input: .vanilla("minecraft:potion_type:swiftness"),
            reagent: .generated(ingotID),
            output: .generated(elixirID)
        )
        // The splash is crafted, not brewed: a brewing stand's bottle slots take only real potions,
        // and run 47426811017 showed the stand refuse the custom elixir (bottle boxes empty, the
        // elixir still in the hotbar) while gunpowder went into the reagent box.
        let splashElixirRecipe = ShapelessRecipeDefinition(
            id: ContentID("\(stem)_splash_elixir_recipe"),
            tags: ["crafting_table"],
            ingredients: [.generated(elixirID), .vanilla("minecraft:gunpowder")],
            result: RecipeResult(item: .generated(splashElixirID), count: 1),
            unlock: [.vanilla("minecraft:gunpowder")]
        )
        // Scripted, not engine potions: each drink is an ordinary generated item whose effect is
        // applied by scripts/main.js. Regeneration shows vanilla heart particles; speed visibly
        // moves every affected creature. Sixty seconds is the validated maximum, chosen so the
        // device effect probe (`/effect @s clear`, a ~25 s chat round trip) still sees the effect.
        let drink = ScriptedDrinkDefinition(
            id: ContentID("\(stem)_elixir_drink"),
            itemID: elixirID,
            action: MechanicAction(effect: .regeneration, durationSeconds: 60, amplifier: 0),
            delivery: .drink
        )
        let splashDrink = ScriptedDrinkDefinition(
            id: ContentID("\(stem)_splash_elixir_drink"),
            itemID: splashElixirID,
            action: MechanicAction(effect: .speed, durationSeconds: 60, amplifier: 0),
            delivery: .splash,
            splashRadius: 4
        )
        let visuals = [
            VisualResource(id: ingotID, kind: .ingotPixelArt, color: color),
            VisualResource(id: elixirID, kind: .elixirPixelArt, color: color),
            VisualResource(id: splashElixirID, kind: .elixirPixelArt, color: color)
        ]
        return AddOnProject(id: identity.projectID, namespace: identity.namespace, displayName: material, shortDescription: shortDescription, packUUIDs: identity.packUUIDs, buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0), targetProfileID: profile.id, originalPrompt: originalPrompt, content: [.item(ingot), .item(elixir), .item(splashElixir), .shapelessRecipe(ingotRecipe), .brewingMixRecipe(brewingMixRecipe), .shapelessRecipe(splashElixirRecipe), .scriptedDrink(drink), .scriptedDrink(splashDrink)] + visuals.map(AddOnContentNode.visualResource))
    }

    public static func materialOreSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        destroyTime: Double = 3.0,
        mapColor: String = "#8A8A8A",
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (0.5...10.0).contains(destroyTime) else { throw AddOnProjectError.invalidBlockDestroyTime }
        guard BlockMapColor.allowedHexValues.contains(mapColor) else { throw AddOnProjectError.invalidBlockMapColor }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }
        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let oreID = ContentID("\(stem)_ore")
        let terrainID = ContentID("\(stem)_ore_terrain")
        let ingot = ItemDefinition(id: ingotID, displayName: "\(material) Ingot", menuCategory: .items, menuGroup: nil, traits: ItemTraits(), visualResourceID: ingotID)
        let oreItem = ItemDefinition(id: oreID, displayName: "\(material) Ore", menuCategory: .items, menuGroup: nil, traits: ItemTraits(maximumStackSize: 64), visualResourceID: oreID)
        let oreBlock = BlockDefinition(id: oreID, displayName: "\(material) Ore", destroyTime: destroyTime, mapColor: mapColor, terrainResourceID: terrainID, lootDropID: ingotID, growthStages: nil)
        let ingotRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_ingot_recipe"), tags: ["crafting_table"], ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount), result: RecipeResult(item: .generated(ingotID), count: 1), unlock: [.vanilla(sourceItem)])
        let oreRecipe = ShapedRecipeDefinition(id: ContentID("\(stem)_ore_recipe"), tags: ["crafting_table"], pattern: ["III", "III", "III"], ingredients: ["I": .generated(ingotID)], result: RecipeResult(item: .generated(oreID), count: 1), unlock: [.generated(ingotID)])
        let visuals = [
            VisualResource(id: ingotID, kind: .ingotPixelArt, color: color),
            VisualResource(id: oreID, kind: .orePixelArt, color: color),
            VisualResource(id: terrainID, kind: .oreTerrain, color: color)
        ]
        return AddOnProject(id: identity.projectID, namespace: identity.namespace, displayName: material, shortDescription: shortDescription, packUUIDs: identity.packUUIDs, buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0), targetProfileID: profile.id, originalPrompt: originalPrompt, content: [.item(ingot), .item(oreItem), .block(oreBlock), .shapelessRecipe(ingotRecipe), .shapedRecipe(oreRecipe)] + visuals.map(AddOnContentNode.visualResource))
    }

    public static func materialCropSet(
        materialName: String = "Azure",
        color: PixelArtColor = .green,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }
        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let seedID = ContentID("\(stem)_seed")
        let cropID = ContentID("\(stem)_crop")
        let produceID = ContentID("\(stem)_produce")
        let packUUIDs = identity.packUUIDs.addingDeterministicBehaviorScriptModule()
        let stageResourceIDs = (0..<8).map { ContentID("\(cropID.rawValue)_stage_\($0)") }
        let seed = ItemDefinition(id: seedID, displayName: "\(material) Seeds", menuCategory: .items, menuGroup: nil, traits: ItemTraits(blockPlacer: BlockPlacerTrait(blockID: cropID)), visualResourceID: seedID)
        let produce = ItemDefinition(id: produceID, displayName: "\(material) Produce", menuCategory: .items, menuGroup: nil, traits: ItemTraits(food: FoodTrait(nutrition: 4, saturationModifier: "0.6")), visualResourceID: produceID)
        // No item may claim the block's identifier: with both present, the device Content Log reports
        // "Block couldn't be found in the registry", so the state selector, the seed's block placer and
        // the harvest loot all resolve against nothing. The block provides its own item form.
        let cropBlock = BlockDefinition(id: cropID, displayName: "\(material) Crop", destroyTime: 0.5, mapColor: "#5CDBD5", terrainResourceID: stageResourceIDs[0], lootDropID: produceID, growthStages: stageResourceIDs.count, seedItemID: seedID, growthStageResourceIDs: stageResourceIDs)
        let seedRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_seed_recipe"), tags: ["crafting_table"], ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount), result: RecipeResult(item: .generated(seedID), count: 4), unlock: [.vanilla(sourceItem)])
        let visuals = [
            VisualResource(id: seedID, kind: .seedPixelArt, color: color),
            VisualResource(id: produceID, kind: .foodPixelArt, color: color),
            VisualResource(id: cropID, kind: .blockPixelArt, color: color)
        ] + stageResourceIDs.enumerated().map { stage, id in
            VisualResource(id: id, kind: .cropTerrain, color: color, growthStage: stage, growthStageCount: stageResourceIDs.count)
        }
        return AddOnProject(id: identity.projectID, namespace: identity.namespace, displayName: material, shortDescription: shortDescription, packUUIDs: packUUIDs, buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0), targetProfileID: profile.id, originalPrompt: originalPrompt, content: [.item(seed), .item(produce), .block(cropBlock), .shapelessRecipe(seedRecipe)] + visuals.map(AddOnContentNode.visualResource))
    }

    public static func materialEntitySet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        health: Int? = nil,
        archetype: EntityArchetype = .passive,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let resolvedHealth = health ?? (archetype == .boss ? 40 : 10)
        if archetype == .boss {
            return try materialBossEntitySet(
                materialName: materialName,
                color: color,
                sourceItem: sourceItem,
                sourceCount: sourceCount,
                health: resolvedHealth,
                shortDescription: shortDescription,
                originalPrompt: originalPrompt,
                identity: identity,
                profile: profile
            )
        }
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (4...40).contains(resolvedHealth) else { throw AddOnProjectError.invalidEntityHealth }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let entityID = ContentID("\(stem)_creature")
        let spawnEggID = ContentID("\(stem)_spawn_egg")
        let ingot = ItemDefinition(id: ingotID, displayName: "\(material) Ingot", menuCategory: .items, menuGroup: nil, traits: ItemTraits(), visualResourceID: ingotID)
        let spawnEgg = ItemDefinition(id: spawnEggID, displayName: "\(material) Spawn Egg", menuCategory: .items, menuGroup: nil, traits: ItemTraits(maximumStackSize: 16, entityPlacer: EntityPlacerTrait(entityID: entityID)), visualResourceID: spawnEggID)
        let entity = EntityDefinition(id: entityID, displayName: "\(material) Creature", health: resolvedHealth, movement: 0.25, scale: 1.0, spawnEggResourceID: spawnEggID, textureResourceID: entityID, archetype: archetype)
        let spawnRule = SpawnDefinition(id: ContentID("\(stem)_spawn_rule"), entityID: entityID)
        let loot = LootDefinition(id: ContentID("\(stem)_loot"), entityID: entityID, item: .vanilla("minecraft:feather"), minCount: 0, maxCount: 2)
        let ingotRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_ingot_recipe"), tags: ["crafting_table"], ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount), result: RecipeResult(item: .generated(ingotID), count: 1), unlock: [.vanilla(sourceItem)])
        let spawnEggRecipe = ShapedRecipeDefinition(id: ContentID("\(stem)_spawn_egg_recipe"), tags: ["crafting_table"], pattern: [" I ", "IEI", " I "], ingredients: ["I": .generated(ingotID), "E": .vanilla("minecraft:egg")], result: RecipeResult(item: .generated(spawnEggID), count: 1), unlock: [.generated(ingotID)])
        let visuals = [
            VisualResource(id: ingotID, kind: .ingotPixelArt, color: color),
            VisualResource(id: spawnEggID, kind: .entityPixelArt, color: color),
            VisualResource(id: entityID, kind: .entityTexture, color: color)
        ]
        return AddOnProject(id: identity.projectID, namespace: identity.namespace, displayName: material, shortDescription: shortDescription, packUUIDs: identity.packUUIDs, buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0), targetProfileID: profile.id, originalPrompt: originalPrompt, content: [.item(ingot), .item(spawnEgg), .entity(entity), .spawnRule(spawnRule), .entityLoot(loot), .shapelessRecipe(ingotRecipe), .shapedRecipe(spawnEggRecipe)] + visuals.map(AddOnContentNode.visualResource))
    }

    public static func materialHostileEntitySet(
        materialName: String = "Azure",
        color: PixelArtColor = .red,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        health: Int = 20,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        try materialEntitySet(
            materialName: materialName,
            color: color,
            sourceItem: sourceItem,
            sourceCount: sourceCount,
            health: health,
            archetype: .hostile,
            shortDescription: shortDescription,
            originalPrompt: originalPrompt,
            identity: identity,
            profile: profile
        )
    }

    public static func materialBossEntitySet(
        materialName: String = "Azure",
        color: PixelArtColor = .red,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        health: Int = 40,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        guard (20...40).contains(health) else { throw AddOnProjectError.invalidBossHealth }
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = try materialEntitySet(
            materialName: material,
            color: color,
            sourceItem: sourceItem,
            sourceCount: sourceCount,
            health: health,
            archetype: .hostile,
            shortDescription: shortDescription,
            originalPrompt: originalPrompt,
            identity: identity,
            profile: profile
        )
        let ingotID = ContentID("\(BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent)_ingot")
        let bossEntity = project.entities[0]
        let content = project.content.compactMap { node -> AddOnContentNode? in
            switch node {
            case .spawnRule:
                return nil
            case .entity(let entity) where entity.id == bossEntity.id:
                return .entity(EntityDefinition(
                    id: entity.id,
                    displayName: "\(material) Boss",
                    health: entity.health,
                    movement: entity.movement,
                    scale: entity.scale,
                    spawnEggResourceID: entity.spawnEggResourceID,
                    textureResourceID: entity.textureResourceID,
                    archetype: .boss
                ))
            case .entityLoot(let loot):
                return .entityLoot(LootDefinition(
                    id: loot.id,
                    entityID: loot.entityID,
                    item: .generated(ingotID),
                    minCount: 1,
                    maxCount: 1
                ))
            default:
                return node
            }
        }
        return AddOnProject(
            id: project.id,
            namespace: project.namespace,
            displayName: project.displayName,
            shortDescription: project.shortDescription,
            packUUIDs: project.packUUIDs,
            buildVersion: project.buildVersion,
            targetProfileID: project.targetProfileID,
            originalPrompt: project.originalPrompt,
            content: content
        )
    }

    public static func materialTameableEntitySet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        health: Int = 20,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        try materialEntitySet(
            materialName: materialName,
            color: color,
            sourceItem: sourceItem,
            sourceCount: sourceCount,
            health: health,
            archetype: .tameable,
            shortDescription: shortDescription,
            originalPrompt: originalPrompt,
            identity: identity,
            profile: profile
        )
    }

    public static func materialMechanicSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        condition: MechanicCondition = .none,
        effect: MechanicEffect = .speed,
        durationSeconds: Int = 10,
        amplifier: Int = 1,
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard MechanicAction.durationSeconds.contains(durationSeconds) else { throw AddOnProjectError.invalidMechanicDuration }
        guard MechanicAction.amplifiers.contains(amplifier) else { throw AddOnProjectError.invalidMechanicAmplifier }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let charmID = ContentID("\(stem)_charm")
        let ingot = ItemDefinition(id: ingotID, displayName: "\(material) Ingot", menuCategory: .items, menuGroup: nil, traits: ItemTraits(), visualResourceID: ingotID)
        let charm = ItemDefinition(id: charmID, displayName: "\(material) Charm", menuCategory: .items, menuGroup: nil, traits: ItemTraits(maximumStackSize: 1), visualResourceID: charmID)
        let ingotRecipe = ShapelessRecipeDefinition(
            id: ContentID("\(stem)_ingot_recipe"),
            tags: ["crafting_table"],
            ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount),
            result: RecipeResult(item: .generated(ingotID), count: 1),
            unlock: [.vanilla(sourceItem)]
        )
        let charmRecipe = ShapedRecipeDefinition(
            id: ContentID("\(stem)_charm_recipe"),
            tags: ["crafting_table"],
            pattern: ["II", "II"],
            ingredients: ["I": .generated(ingotID)],
            result: RecipeResult(item: .generated(charmID), count: 1),
            unlock: [.generated(ingotID)]
        )
        let mechanic = MechanicDefinition(
            id: ContentID("\(stem)_mechanic"),
            itemID: charmID,
            condition: condition,
            action: MechanicAction(effect: effect, durationSeconds: durationSeconds, amplifier: amplifier)
        )
        let visuals = [
            VisualResource(id: ingotID, kind: .ingotPixelArt, color: color),
            VisualResource(id: charmID, kind: .charmPixelArt, color: color)
        ]
        return AddOnProject(
            id: identity.projectID,
            namespace: identity.namespace,
            displayName: material,
            shortDescription: shortDescription,
            packUUIDs: identity.packUUIDs,
            buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0),
            targetProfileID: profile.id,
            originalPrompt: originalPrompt,
            content: [.item(ingot), .item(charm), .shapelessRecipe(ingotRecipe), .shapedRecipe(charmRecipe), .mechanic(mechanic)] + visuals.map(AddOnContentNode.visualResource)
        )
    }

    public static func materialStructureSet(
        materialName: String = "Azure",
        color: PixelArtColor = .blue,
        sourceItem: String = "minecraft:diamond",
        sourceCount: Int = 4,
        destroyTime: Double = 3.0,
        mapColor: String = "#5CDBD5",
        shortDescription: String? = nil,
        originalPrompt: String,
        identity: AddOnProjectIdentity = .generate(),
        profile: BedrockContentProfile = .current
    ) throws -> AddOnProject {
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AddOnProjectError.emptyDisplayName }
        guard material.count <= 24 else { throw AddOnProjectError.displayNameTooLong }
        guard (1...9).contains(sourceCount) else { throw AddOnProjectError.invalidIngredientCount }
        guard (0.5...10.0).contains(destroyTime) else { throw AddOnProjectError.invalidBlockDestroyTime }
        guard BlockMapColor.allowedHexValues.contains(mapColor) else { throw AddOnProjectError.invalidBlockMapColor }
        guard profile.materialSourceIdentifiers.contains(sourceItem) else { throw AddOnProjectError.unsupportedVanillaItem(sourceItem) }

        let stem = BedrockIdentifier.make(displayName: material, suffix: identity.contentSuffix).pathComponent
        let ingotID = ContentID("\(stem)_ingot")
        let blockID = ContentID("\(stem)_block")
        let terrainID = ContentID("\(stem)_block_terrain")
        let structureID = ContentID("\(stem)_hut")
        let ingot = ItemDefinition(id: ingotID, displayName: "\(material) Ingot", menuCategory: .items, menuGroup: nil, traits: ItemTraits(), visualResourceID: ingotID)
        let blockItem = ItemDefinition(id: blockID, displayName: "\(material) Block", menuCategory: .items, menuGroup: nil, traits: ItemTraits(maximumStackSize: 64), visualResourceID: blockID)
        let block = BlockDefinition(id: blockID, displayName: "\(material) Block", destroyTime: destroyTime, mapColor: mapColor, terrainResourceID: terrainID)
        let structure = StructureDefinition(id: structureID, displayName: "\(material) Hut", size: [3, 3, 3], blockID: blockID)
        let ingotRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_ingot_recipe"), tags: ["crafting_table"], ingredients: Array(repeating: .vanilla(sourceItem), count: sourceCount), result: RecipeResult(item: .generated(ingotID), count: 1), unlock: [.vanilla(sourceItem)])
        let blockRecipe = ShapedRecipeDefinition(id: ContentID("\(stem)_block_recipe"), tags: ["crafting_table"], pattern: ["III", "III", "III"], ingredients: ["I": .generated(ingotID)], result: RecipeResult(item: .generated(blockID), count: 1), unlock: [.generated(ingotID)])
        let deconstructRecipe = ShapelessRecipeDefinition(id: ContentID("\(stem)_block_deconstruct_recipe"), tags: ["crafting_table"], ingredients: [.generated(blockID)], result: RecipeResult(item: .generated(ingotID), count: 9), unlock: [.generated(blockID)])
        let visuals = [
            VisualResource(id: ingotID, kind: .ingotPixelArt, color: color),
            VisualResource(id: blockID, kind: .blockPixelArt, color: color),
            VisualResource(id: terrainID, kind: .blockTerrain, color: color)
        ]
        return AddOnProject(id: identity.projectID, namespace: identity.namespace, displayName: material, shortDescription: shortDescription, packUUIDs: identity.packUUIDs, buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0), targetProfileID: profile.id, originalPrompt: originalPrompt, content: [.item(ingot), .item(blockItem), .block(block), .structure(structure), .shapelessRecipe(ingotRecipe), .shapedRecipe(blockRecipe), .shapelessRecipe(deconstructRecipe)] + visuals.map(AddOnContentNode.visualResource))
    }

}

public enum AddOnProjectError: LocalizedError, Equatable {
    case emptyDisplayName
    case displayNameTooLong
    case invalidAttackBonus
    case invalidDurability
    case invalidIngredientCount
    case invalidArmorProtection
    case invalidNutrition
    case invalidSaturation
    case invalidFuelDuration
    case invalidBlockDestroyTime
    case invalidBlockMapColor
    case invalidEntityHealth
    case invalidBossHealth
    case invalidMechanicDuration
    case invalidMechanicAmplifier
    case unsupportedProjectSchema(Int)
    case unsupportedVanillaItem(String)

    public var errorDescription: String? {
        switch self {
        case .emptyDisplayName: "Give your item a name."
        case .displayNameTooLong: "Item names must be 32 characters or fewer."
        case .invalidAttackBonus: "Attack bonus must be between 1 and 30."
        case .invalidDurability: "Durability must be between 50 and 2,000."
        case .invalidIngredientCount: "Material recipes need between 1 and 9 source items."
        case .invalidArmorProtection: "Armor set protection must be between 4 and 20."
        case .invalidNutrition: "Food nutrition must be between 1 and 20."
        case .invalidSaturation: "Food saturation modifier must be between 0.1 and 5.0."
        case .invalidFuelDuration: "Fuel duration must be between 1.0 and 200.0."
        case .invalidBlockDestroyTime: "Block destroy time must be between 0.5 and 10.0."
        case .invalidBlockMapColor: "Block map color must be a supported vanilla palette hex."
        case .invalidEntityHealth: "Entity health must be between 4 and 40."
        case .invalidBossHealth: "Boss health must be between 20 and 40."
        case .invalidMechanicDuration: "Mechanic effect duration must be between 5 and 60 seconds."
        case .invalidMechanicAmplifier: "Mechanic effect amplifier must be between 0 and 4."
        case .unsupportedProjectSchema(let version): "Project schema version \(version) is newer than this app supports."
        case .unsupportedVanillaItem(let identifier):
            "The active Bedrock profile does not support \(identifier)."
        }
    }
}
