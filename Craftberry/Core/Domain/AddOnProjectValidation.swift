import Foundation

public enum CompilationIssueSeverity: String, Codable, Equatable, Sendable {
    case warning
    case error
}

public struct CompilationIssue: Codable, Equatable, Sendable {
    public let severity: CompilationIssueSeverity
    public let code: String
    public let path: String
    public let message: String

    public init(severity: CompilationIssueSeverity, code: String, path: String, message: String) {
        self.severity = severity
        self.code = code
        self.path = path
        self.message = message
    }
}

public struct CompilationReport: Codable, Equatable, Sendable {
    public let profileID: String
    public let issues: [CompilationIssue]
    public let emittedFiles: [String]

    public init(profileID: String, issues: [CompilationIssue] = [], emittedFiles: [String] = []) {
        self.profileID = profileID
        self.issues = issues
        self.emittedFiles = emittedFiles
    }

    public var errors: [CompilationIssue] { issues.filter { $0.severity == .error } }
    public var warnings: [CompilationIssue] { issues.filter { $0.severity == .warning } }
    public var isSuccessful: Bool { errors.isEmpty }
}

public enum AddOnProjectValidator {
    /// Matches the limit the project factories enforce for a display name.
    public static let maximumDisplayNameLength = 32
    /// Comfortably above the longest identifier the generators produce (about 54), far below the
    /// 65535-byte limit of the ZIP entry and NBT fields the identifier is written into.
    public static let maximumContentIDLength = 64

    public static func validate(_ project: AddOnProject, profile: BedrockContentProfile) -> CompilationReport {
        var issues: [CompilationIssue] = []
        if project.schemaVersion != 1 && project.schemaVersion != 2 && project.schemaVersion != 3 && project.schemaVersion != AddOnProject.currentSchemaVersion {
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: "unsupported_project_schema_version",
                    path: "schemaVersion",
                    message: "Project schema version \(project.schemaVersion) requires an explicit migration."
                )
            )
        }
        if project.targetProfileID != profile.id {
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: "incompatible_profile",
                    path: "targetProfileID",
                    message: "Project targets \(project.targetProfileID), not \(profile.id); migrate it before compiling."
                )
            )
        }
        if !isValidIdentifierSegment(project.namespace) {
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: "invalid_namespace",
                    path: "namespace",
                    message: "Namespaces may contain only lowercase ASCII letters, numbers, underscores, hyphens, and periods."
                )
            )
        }
        if project.displayName.count > maximumDisplayNameLength {
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: "display_name_too_long",
                    path: "displayName",
                    message: "Project names must be \(maximumDisplayNameLength) characters or fewer."
                )
            )
        }
        appendDuplicateUUIDIssue(project.packUUIDs, to: &issues)
        if project.blocks.contains(where: { $0.growthStages != nil }), project.packUUIDs.behaviorScriptModule == nil {
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: "missing_crop_script_module_uuid",
                    path: "packUUIDs.behaviorScriptModule",
                    message: "Growing crops require a dedicated behavior script module identifier."
                )
            )
        }
        appendDuplicateIssues(
            values: project.items.map(\.id),
            code: "duplicate_item_id",
            path: "content.items",
            noun: "item",
            to: &issues
        )
        appendDuplicateIssues(
            values: project.allRecipeIDs,
            code: "duplicate_recipe_id",
            path: "content.recipes",
            noun: "recipe",
            to: &issues
        )
        appendDuplicateIssues(
            values: project.visualResources.map(\.id),
            code: "duplicate_visual_resource_id",
            path: "content.visualResources",
            noun: "visual resource",
            to: &issues
        )
        for visual in project.visualResources {
            guard let pixels = visual.customPixels else { continue }
            if !visual.kind.supportsImportedPixels {
                issues.append(CompilationIssue(
                    severity: .error,
                    code: "unsupported_imported_visual_kind",
                    path: "content.visualResources.\(visual.id.rawValue).customPixels",
                    message: "Imported pixel art is supported only for inventory icons."
                ))
            }
            if pixels.count != 32 * 32 * 4 {
                issues.append(CompilationIssue(
                    severity: .error,
                    code: "invalid_imported_visual_pixels",
                    path: "content.visualResources.\(visual.id.rawValue).customPixels",
                    message: "Imported inventory icons must contain exactly 32 by 32 RGBA pixels."
                ))
            }
        }
        appendDuplicateIssues(
            values: project.blocks.map(\.id),
            code: "duplicate_block_id",
            path: "content.blocks",
            noun: "block",
            to: &issues
        )
        appendDuplicateIssues(
            values: project.entities.map(\.id),
            code: "duplicate_entity_id",
            path: "content.entities",
            noun: "entity",
            to: &issues
        )
        appendDuplicateIssues(
            values: project.spawnRules.map(\.id),
            code: "duplicate_spawn_rule_id",
            path: "content.spawnRules",
            noun: "spawn rule",
            to: &issues
        )
        appendDuplicateIssues(
            values: project.entityLootTables.map(\.id),
            code: "duplicate_entity_loot_id",
            path: "content.entityLootTables",
            noun: "entity loot",
            to: &issues
        )
        let itemIDs = Set(project.items.map(\.id))
        let visualResourceIDs = Set(project.visualResources.map(\.id))
        let visualResourceKinds = project.visualResources.reduce(into: [ContentID: VisualResourceKind]()) { kinds, resource in
            kinds[resource.id] = resource.kind
        }
        validateContentIDs(project, issues: &issues)
        let entityIDs = Set(project.entities.map(\.id))
        for entity in project.entities {
            let path = "content.entities.\(entity.id.rawValue)"
            if !(4...40).contains(entity.health) {
                issues.append(CompilationIssue(severity: .error, code: "invalid_entity_health", path: "\(path).health", message: "Entity health must be between 4 and 40."))
            }
            if !visualResourceIDs.contains(entity.spawnEggResourceID) {
                issues.append(CompilationIssue(severity: .error, code: "missing_entity_spawn_egg_resource", path: "\(path).spawnEggResourceID", message: "Entity references missing spawn egg visual resource \(entity.spawnEggResourceID.rawValue)."))
            } else if visualResourceKinds[entity.spawnEggResourceID] != .entityPixelArt {
                issues.append(CompilationIssue(severity: .error, code: "invalid_entity_spawn_egg_resource", path: "\(path).spawnEggResourceID", message: "Entity spawn egg resource \(entity.spawnEggResourceID.rawValue) must be a entityPixelArt visual."))
            }
            if !visualResourceIDs.contains(entity.textureResourceID) {
                issues.append(CompilationIssue(severity: .error, code: "missing_entity_texture_resource", path: "\(path).textureResourceID", message: "Entity references missing body texture visual resource \(entity.textureResourceID.rawValue)."))
            } else if visualResourceKinds[entity.textureResourceID] != .entityTexture {
                issues.append(CompilationIssue(severity: .error, code: "invalid_entity_texture_resource", path: "\(path).textureResourceID", message: "Entity body texture resource \(entity.textureResourceID.rawValue) must be a entityTexture visual."))
            }
            if entity.displayName.contains("\n") || entity.displayName.contains("\r") {
                issues.append(CompilationIssue(severity: .error, code: "invalid_localization_value", path: "\(path).displayName", message: "Entity display names cannot contain line breaks."))
            }
        }
        for rule in project.spawnRules {
            let path = "content.spawnRules.\(rule.id.rawValue)"
            if !entityIDs.contains(rule.entityID) {
                issues.append(CompilationIssue(severity: .error, code: "missing_spawn_rule_entity", path: "\(path).entityID", message: "Spawn rule references missing entity \(rule.entityID.rawValue)."))
            }
        }
        for loot in project.entityLootTables {
            let path = "content.entityLootTables.\(loot.id.rawValue)"
            if !entityIDs.contains(loot.entityID) {
                issues.append(CompilationIssue(severity: .error, code: "missing_entity_loot_entity", path: "\(path).entityID", message: "Entity loot references missing entity \(loot.entityID.rawValue)."))
            }
        }
        for block in project.blocks {
            let blockPath = "content.blocks.\(block.id.rawValue)"
            if !(0.5...10.0).contains(block.destroyTime) {
                issues.append(CompilationIssue(severity: .error, code: "invalid_block_destroy_time", path: "\(blockPath).destroyTime", message: "Block destroy times must be between 0.5 and 10.0."))
            }
            if !BlockMapColor.allowedHexValues.contains(block.mapColor) {
                issues.append(CompilationIssue(severity: .error, code: "invalid_block_map_color", path: "\(blockPath).mapColor", message: "Block map colors must be a supported vanilla palette value."))
            }
            if !visualResourceIDs.contains(block.terrainResourceID) {
                issues.append(CompilationIssue(severity: .error, code: "missing_block_terrain_resource", path: "\(blockPath).terrainResourceID", message: "Block references missing terrain visual resource \(block.terrainResourceID.rawValue)."))
            } else {
                let kind = visualResourceKinds[block.terrainResourceID]
                let allowed: Set<VisualResourceKind> = [.blockTerrain, .oreTerrain, .cropTerrain]
                if kind == nil || !allowed.contains(kind!) {
                    issues.append(CompilationIssue(severity: .error, code: "invalid_block_terrain_resource", path: "\(blockPath).terrainResourceID", message: "Block terrain resource \(block.terrainResourceID.rawValue) must be a terrain visual."))
                }
            }
            if let stages = block.growthStages, !(2...16).contains(stages) {
                issues.append(CompilationIssue(severity: .error, code: "invalid_block_growth_stages", path: "\(blockPath).growthStages", message: "Crop growth stages must be between 2 and 16."))
            }
            if let stages = block.growthStages {
                if let seedItemID = block.seedItemID {
                    if !itemIDs.contains(seedItemID) {
                        issues.append(CompilationIssue(severity: .error, code: "missing_crop_seed_item", path: "\(blockPath).seedItemID", message: "Crop references missing seed item \(seedItemID.rawValue)."))
                    } else if let placer = project.items.first(where: { $0.id == seedItemID })?.traits.blockPlacer {
                        if placer.blockID != block.id {
                            issues.append(CompilationIssue(severity: .error, code: "invalid_crop_seed_placer", path: "content.items.\(seedItemID.rawValue).traits.blockPlacer.blockID", message: "Crop seed must place its matching crop block."))
                        } else if !placer.useOn.contains("minecraft:farmland") {
                            issues.append(CompilationIssue(severity: .error, code: "crop_seed_requires_farmland", path: "content.items.\(seedItemID.rawValue).traits.blockPlacer.useOn", message: "Crop seeds must be usable on minecraft:farmland."))
                        }
                    } else {
                        issues.append(CompilationIssue(severity: .error, code: "missing_crop_seed_placer", path: "content.items.\(seedItemID.rawValue).traits.blockPlacer", message: "Crop seed must have a block placer that places its crop on farmland."))
                    }
                } else {
                    issues.append(CompilationIssue(severity: .error, code: "missing_crop_seed_item", path: "\(blockPath).seedItemID", message: "Growing crops must identify the seed item used to plant them."))
                }
                if let stageResourceIDs = block.growthStageResourceIDs {
                    if stageResourceIDs.count != stages {
                        issues.append(CompilationIssue(severity: .error, code: "invalid_crop_growth_resources", path: "\(blockPath).growthStageResourceIDs", message: "Growing crops must provide one terrain visual for each growth stage."))
                    }
                    for (stage, resourceID) in stageResourceIDs.enumerated() {
                        guard let resource = project.visualResources.first(where: { $0.id == resourceID }) else {
                            issues.append(CompilationIssue(severity: .error, code: "missing_crop_growth_resource", path: "\(blockPath).growthStageResourceIDs[\(stage)]", message: "Crop growth stage \(stage) references missing visual resource \(resourceID.rawValue)."))
                            continue
                        }
                        if resource.kind != .cropTerrain || resource.growthStage != stage || resource.growthStageCount != stages {
                            issues.append(CompilationIssue(severity: .error, code: "invalid_crop_growth_resource", path: "\(blockPath).growthStageResourceIDs[\(stage)]", message: "Each crop growth resource must be a crop terrain visual marked for its matching stage."))
                        }
                    }
                } else {
                    issues.append(CompilationIssue(severity: .error, code: "missing_crop_growth_resources", path: "\(blockPath).growthStageResourceIDs", message: "Growing crops must provide a distinct terrain visual for every stage."))
                }
            }
            if let loot = block.lootDropID, !itemIDs.contains(loot) {
                issues.append(CompilationIssue(severity: .error, code: "missing_block_loot_item", path: "\(blockPath).lootDropID", message: "Block loot target \(loot.rawValue) must be a generated item."))
            }
        }
        let blockIDs = Set(project.blocks.map(\.id))
        if project.structures.count > 1 {
            issues.append(CompilationIssue(severity: .error, code: "too_many_structures", path: "content.structures", message: "This profile supports at most one structure per add-on."))
        }
        for structure in project.structures {
            let structurePath = "content.structures.\(structure.id.rawValue)"
            if structure.displayName.contains("\n") || structure.displayName.contains("\r") {
                issues.append(CompilationIssue(severity: .error, code: "invalid_localization_value", path: "\(structurePath).displayName", message: "Structure display names cannot contain line breaks."))
            }
            if structure.size != [3, 3, 3] {
                issues.append(CompilationIssue(severity: .error, code: "invalid_structure_size", path: "\(structurePath).size", message: "Structures must be exactly 3×3×3 in this profile."))
            }
            if !blockIDs.contains(structure.blockID) {
                issues.append(CompilationIssue(severity: .error, code: "missing_structure_block", path: "\(structurePath).blockID", message: "Structure references missing block \(structure.blockID.rawValue)."))
            }
            if structure.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                issues.append(CompilationIssue(severity: .error, code: "invalid_structure_display_name", path: "\(structurePath).displayName", message: "Structure display names cannot be empty."))
            }
        }
        if project.biomes.count > 1 {
            issues.append(CompilationIssue(severity: .error, code: "too_many_biomes", path: "content.biomes", message: "This profile supports at most one biome per add-on."))
        }
        for biome in project.biomes where biome.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(CompilationIssue(severity: .error, code: "invalid_biome_display_name", path: "content.biomes.\(biome.id.rawValue).displayName", message: "Biome display names cannot be empty."))
        }
        if project.mechanics.count > 1 {
            issues.append(CompilationIssue(severity: .error, code: "too_many_mechanics", path: "content.mechanics", message: "This profile supports at most one scripted mechanic per add-on."))
        }
        for mechanic in project.mechanics {
            let mechanicPath = "content.mechanics.\(mechanic.id.rawValue)"
            if !itemIDs.contains(mechanic.itemID) {
                issues.append(CompilationIssue(severity: .error, code: "missing_mechanic_item", path: "\(mechanicPath).itemID", message: "Mechanic references missing item \(mechanic.itemID.rawValue)."))
            }
            if !MechanicAction.durationSeconds.contains(mechanic.action.durationSeconds) {
                issues.append(CompilationIssue(severity: .error, code: "invalid_mechanic_duration", path: "\(mechanicPath).action.durationSeconds", message: "Mechanic effect duration must be between 5 and 60 seconds."))
            }
            if !MechanicAction.amplifiers.contains(mechanic.action.amplifier) {
                issues.append(CompilationIssue(severity: .error, code: "invalid_mechanic_amplifier", path: "\(mechanicPath).action.amplifier", message: "Mechanic effect amplifier must be between 0 and 4."))
            }
        }
        appendDuplicateIssues(
            values: project.scriptedDrinks.map(\.id),
            code: "duplicate_scripted_drink_id",
            path: "content.scriptedDrinks",
            noun: "scripted drink",
            to: &issues
        )
        for drink in project.scriptedDrinks {
            let drinkPath = "content.scriptedDrinks.\(drink.id.rawValue)"
            if !itemIDs.contains(drink.itemID) {
                issues.append(CompilationIssue(severity: .error, code: "missing_scripted_drink_item", path: "\(drinkPath).itemID", message: "Scripted drink references missing item \(drink.itemID.rawValue)."))
            }
            if !MechanicAction.durationSeconds.contains(drink.action.durationSeconds) {
                issues.append(CompilationIssue(severity: .error, code: "invalid_scripted_drink_duration", path: "\(drinkPath).action.durationSeconds", message: "Scripted drink effect duration must be between 5 and 60 seconds."))
            }
            if !MechanicAction.amplifiers.contains(drink.action.amplifier) {
                issues.append(CompilationIssue(severity: .error, code: "invalid_scripted_drink_amplifier", path: "\(drinkPath).action.amplifier", message: "Scripted drink effect amplifier must be between 0 and 4."))
            }
            if !ScriptedDrinkDefinition.splashRadii.contains(drink.splashRadius) {
                issues.append(CompilationIssue(severity: .error, code: "invalid_splash_radius", path: "\(drinkPath).splashRadius", message: "Splash radius must be between 1 and 8 blocks."))
            }
        }
        for item in project.items {
            let itemPath = "content.items.\(item.id.rawValue)"
            if item.displayName.contains("\n") || item.displayName.contains("\r") {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "invalid_localization_value",
                        path: "\(itemPath).displayName",
                        message: "Item display names cannot contain line breaks."
                    )
                )
            }
            if let menuGroup = item.menuGroup, !menuGroup.hasPrefix("minecraft:") {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "invalid_menu_group",
                        path: "\(itemPath).menuGroup",
                        message: "Item menu groups must use a namespace-prefixed identifier."
                    )
                )
            }
            if !visualResourceIDs.contains(item.visualResourceID) {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "missing_visual_resource",
                        path: "\(itemPath).visualResourceID",
                        message: "Item references missing visual resource \(item.visualResourceID.rawValue)."
                    )
                )
            }
            if let combat = item.traits.combat, !(1...30).contains(combat.attackBonus) {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "invalid_attack_bonus",
                        path: "\(itemPath).traits.combat.attackBonus",
                        message: "Item attack bonuses must be between 1 and 30."
                    )
                )
            }
            if item.traits.combat != nil, !profile.supportedItemTraits.contains(.combat) {
                appendUnsupportedTrait(.combat, itemPath: itemPath, profile: profile, issues: &issues)
            }
            if let durability = item.traits.durability, durability.maximum < 1 {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "invalid_durability",
                        path: "\(itemPath).traits.durability.maximum",
                        message: "Item durability must be at least 1."
                    )
                )
            }
            if item.traits.durability != nil, !profile.supportedItemTraits.contains(.durability) {
                appendUnsupportedTrait(.durability, itemPath: itemPath, profile: profile, issues: &issues)
            }
            if let enchantment = item.traits.enchantment {
                if enchantment.value < 0 || item.menuGroup != "minecraft:itemGroup.name.sword" {
                    issues.append(CompilationIssue(severity: .error, code: "invalid_enchantment", path: "\(itemPath).traits.enchantment", message: "Sword enchantability must be nonnegative and apply to a sword."))
                }
                if !profile.supportedItemTraits.contains(.enchantment) {
                    appendUnsupportedTrait(.enchantment, itemPath: itemPath, profile: profile, issues: &issues)
                }
            }
            if item.traits.handEquipped, !profile.supportedItemTraits.contains(.handEquipped) {
                appendUnsupportedTrait(.handEquipped, itemPath: itemPath, profile: profile, issues: &issues)
            }
            if let armor = item.traits.armor {
                if !(0...20).contains(armor.protection) {
                    issues.append(
                        CompilationIssue(
                            severity: .error,
                            code: "invalid_armor_protection",
                            path: "\(itemPath).traits.armor.protection",
                            message: "Armor protection must be between 0 and 20."
                        )
                    )
                }
                let layerKind = visualResourceKinds[armor.layerResourceID]
                if layerKind != .armorLayerOne && layerKind != .armorLayerTwo {
                    issues.append(
                        CompilationIssue(
                            severity: .error,
                            code: "missing_armor_layer_resource",
                            path: "\(itemPath).traits.armor.layerResourceID",
                            message: "Armor item references missing or invalid armor layer resource \(armor.layerResourceID.rawValue)."
                        )
                    )
                }
                if !profile.supportedItemTraits.contains(.armor) {
                    appendUnsupportedTrait(.armor, itemPath: itemPath, profile: profile, issues: &issues)
                }
            }
            if let food = item.traits.food {
                if !(1...20).contains(food.nutrition) {
                    issues.append(
                        CompilationIssue(
                            severity: .error,
                            code: "invalid_food_nutrition",
                            path: "\(itemPath).traits.food.nutrition",
                            message: "Food nutrition must be between 1 and 20."
                        )
                    )
                }
                if let value = Double(food.saturationModifier), !(0.1...5.0).contains(value) {
                    issues.append(
                        CompilationIssue(
                            severity: .error,
                            code: "invalid_food_saturation",
                            path: "\(itemPath).traits.food.saturationModifier",
                            message: "Food saturation modifiers must be between 0.1 and 5.0."
                        )
                    )
                } else if Double(food.saturationModifier) == nil {
                    issues.append(
                        CompilationIssue(
                            severity: .error,
                            code: "invalid_food_saturation",
                            path: "\(itemPath).traits.food.saturationModifier",
                            message: "Food saturation modifiers must be a numeric string."
                        )
                    )
                }
                if !profile.supportedItemTraits.contains(.food) {
                    appendUnsupportedTrait(.food, itemPath: itemPath, profile: profile, issues: &issues)
                }
            }
            if let fuel = item.traits.fuel {
                if !(1.0...200.0).contains(fuel.duration) {
                    issues.append(
                        CompilationIssue(
                            severity: .error,
                            code: "invalid_fuel_duration",
                            path: "\(itemPath).traits.fuel.duration",
                            message: "Fuel durations must be between 1.0 and 200.0."
                        )
                    )
                }
                if !profile.supportedItemTraits.contains(.fuel) {
                    appendUnsupportedTrait(.fuel, itemPath: itemPath, profile: profile, issues: &issues)
                }
            }
            if let placer = item.traits.entityPlacer {
                if !entityIDs.contains(placer.entityID) {
                    issues.append(
                        CompilationIssue(
                            severity: .error,
                            code: "missing_placer_entity",
                            path: "\(itemPath).traits.entityPlacer.entityID",
                            message: "Item references missing entity \(placer.entityID.rawValue) for its entity placer."
                        )
                    )
                }
                if !profile.supportedItemTraits.contains(.entityPlacer) {
                    appendUnsupportedTrait(.entityPlacer, itemPath: itemPath, profile: profile, issues: &issues)
                }
            }
            if item.traits.musicRecord != nil {
                if !profile.supportedItemTraits.contains(.musicRecord) {
                    appendUnsupportedTrait(.musicRecord, itemPath: itemPath, profile: profile, issues: &issues)
                }
                if item.traits.maximumStackSize != 1 {
                    issues.append(CompilationIssue(
                        severity: .error,
                        code: "invalid_music_record_stack_size",
                        path: "\(itemPath).traits.maximumStackSize",
                        message: "Music records must have a maximum stack size of one."
                    ))
                }
                let hasConflictingTrait = item.traits.combat != nil
                    || item.traits.durability != nil
                    || item.traits.handEquipped
                    || item.traits.armor != nil
                    || item.traits.food != nil
                    || item.traits.fuel != nil
                    || item.traits.enchantment != nil
                    || item.traits.entityPlacer != nil
                if hasConflictingTrait {
                    issues.append(CompilationIssue(
                        severity: .error,
                        code: "invalid_music_record_traits",
                        path: "\(itemPath).traits",
                        message: "Music records cannot combine with equipment, food, fuel, enchantment, or entity-placer traits."
                    ))
                }
                if visualResourceIDs.contains(item.visualResourceID), visualResourceKinds[item.visualResourceID] != .musicDiscPixelArt {
                    issues.append(CompilationIssue(
                        severity: .error,
                        code: "invalid_music_record_visual",
                        path: "\(itemPath).visualResourceID",
                        message: "Music records require a musicDiscPixelArt visual resource."
                    ))
                }
            }
            if !(1...64).contains(item.traits.maximumStackSize) {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "invalid_stack_size",
                        path: "\(itemPath).traits.maximumStackSize",
                        message: "Item stack sizes must be between 1 and 64."
                    )
                )
            }
        }
        for recipe in project.recipes {
            let recipePath = "content.recipes.\(recipe.id.rawValue)"
            if recipe.pattern.isEmpty || recipe.pattern.count > 3 {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "recipe_pattern_height",
                        path: "\(recipePath).pattern",
                        message: "Shaped recipes require one through three rows."
                    )
                )
            }
            if recipe.pattern.contains(where: { $0.count > 3 }) {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "recipe_pattern_width",
                        path: "\(recipePath).pattern",
                        message: "Shaped recipe rows may contain at most three columns."
                    )
                )
            }
            if !(1...64).contains(recipe.result.count) {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "recipe_result_count",
                        path: "\(recipePath).result.count",
                        message: "Recipe result counts must be between 1 and 64."
                    )
                )
            }
            if recipe.unlock.isEmpty {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "recipe_unlock_required",
                        path: "\(recipePath).unlock",
                        message: "Recipes in this profile require at least one unlock condition."
                    )
                )
            }
            let usedSymbols = Set(recipe.pattern.flatMap { $0.filter { !$0.isWhitespace }.map(String.init) })
            for symbol in usedSymbols.subtracting(recipe.ingredients.keys).sorted() {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "undefined_recipe_symbol",
                        path: "\(recipePath).pattern",
                        message: "Recipe pattern uses key \(symbol), but no ingredient defines it."
                    )
                )
            }
            for symbol in Set(recipe.ingredients.keys).subtracting(usedSymbols).sorted() {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "unused_recipe_symbol",
                        path: "\(recipePath).ingredients.\(symbol)",
                        message: "Recipe key \(symbol) is not used in its pattern."
                    )
                )
            }
            validate(
                recipe.result.item,
                path: "\(recipePath).result",
                itemIDs: itemIDs,
                profile: profile,
                issues: &issues
            )
            for (symbol, reference) in recipe.ingredients.sorted(by: { $0.key < $1.key }) {
                validate(
                    reference,
                    path: "content.recipes.\(recipe.id.rawValue).ingredients.\(symbol)",
                    itemIDs: itemIDs,
                    profile: profile,
                    issues: &issues
                )
            }
            for (index, reference) in recipe.unlock.enumerated() {
                validate(
                    reference,
                    path: "content.recipes.\(recipe.id.rawValue).unlock.\(index)",
                    itemIDs: itemIDs,
                    profile: profile,
                    issues: &issues
                )
            }
        }
        for recipe in project.shapelessRecipes {
            let recipePath = "content.recipes.\(recipe.id.rawValue)"
            if !(1...9).contains(recipe.ingredients.count) {
                issues.append(CompilationIssue(severity: .error, code: "shapeless_recipe_ingredient_count", path: "\(recipePath).ingredients", message: "Shapeless recipes require one through nine ingredients."))
            }
            validateRecipeResult(recipe.result, recipePath: recipePath, itemIDs: itemIDs, profile: profile, issues: &issues)
            validateUnlock(recipe.unlock, recipePath: recipePath, itemIDs: itemIDs, profile: profile, issues: &issues)
            for (index, reference) in recipe.ingredients.enumerated() {
                validate(reference, path: "\(recipePath).ingredients.\(index)", itemIDs: itemIDs, profile: profile, issues: &issues)
            }
        }
        for recipe in project.furnaceRecipes {
            let recipePath = "content.recipes.\(recipe.id.rawValue)"
            if recipe.tags.isEmpty {
                issues.append(CompilationIssue(severity: .error, code: "furnace_recipe_tags_required", path: "\(recipePath).tags", message: "Furnace recipes require at least one tag."))
            }
            if recipe.tags.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                issues.append(CompilationIssue(severity: .error, code: "furnace_recipe_tag_empty", path: "\(recipePath).tags", message: "Furnace recipe tags cannot be empty."))
            }
            validateRecipeResult(recipe.result, recipePath: recipePath, itemIDs: itemIDs, profile: profile, issues: &issues)
            validateUnlock(recipe.unlock, recipePath: recipePath, itemIDs: itemIDs, profile: profile, issues: &issues)
            validate(recipe.input, path: "\(recipePath).input", itemIDs: itemIDs, profile: profile, issues: &issues)
        }
        for recipe in project.brewingMixRecipes {
            let recipePath = "content.recipes.\(recipe.id.rawValue)"
            if recipe.tags.isEmpty {
                issues.append(CompilationIssue(severity: .error, code: "brewing_recipe_tags_required", path: "\(recipePath).tags", message: "Brewing recipes require at least one tag."))
            }
            if recipe.tags.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                issues.append(CompilationIssue(severity: .error, code: "brewing_recipe_tag_empty", path: "\(recipePath).tags", message: "Brewing recipe tags cannot be empty."))
            }
            validate(recipe.input, path: "\(recipePath).input", itemIDs: itemIDs, profile: profile, issues: &issues)
            validate(recipe.reagent, path: "\(recipePath).reagent", itemIDs: itemIDs, profile: profile, issues: &issues)
            validate(recipe.output, path: "\(recipePath).output", itemIDs: itemIDs, profile: profile, issues: &issues)
        }
        for recipe in project.brewingContainerRecipes {
            let recipePath = "content.recipes.\(recipe.id.rawValue)"
            if recipe.tags.isEmpty {
                issues.append(CompilationIssue(severity: .error, code: "brewing_recipe_tags_required", path: "\(recipePath).tags", message: "Brewing recipes require at least one tag."))
            }
            if recipe.tags.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                issues.append(CompilationIssue(severity: .error, code: "brewing_recipe_tag_empty", path: "\(recipePath).tags", message: "Brewing recipe tags cannot be empty."))
            }
            validate(recipe.input, path: "\(recipePath).input", itemIDs: itemIDs, profile: profile, issues: &issues)
            validate(recipe.reagent, path: "\(recipePath).reagent", itemIDs: itemIDs, profile: profile, issues: &issues)
            validate(recipe.output, path: "\(recipePath).output", itemIDs: itemIDs, profile: profile, issues: &issues)
        }
        for recipe in project.smithingTrimRecipes {
            let recipePath = "content.recipes.\(recipe.id.rawValue)"
            if recipe.tags.isEmpty {
                issues.append(CompilationIssue(severity: .error, code: "smithing_recipe_tags_required", path: "\(recipePath).tags", message: "Smithing recipes require at least one tag."))
            }
            if recipe.tags.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                issues.append(CompilationIssue(severity: .error, code: "smithing_recipe_tag_empty", path: "\(recipePath).tags", message: "Smithing recipe tags cannot be empty."))
            }
            validate(recipe.template, path: "\(recipePath).template", itemIDs: itemIDs, profile: profile, issues: &issues)
            validate(recipe.base, path: "\(recipePath).base", itemIDs: itemIDs, profile: profile, issues: &issues)
            // Bedrock's trim material cell accepts only its fixed list of vanilla trim
            // materials. A generated addition loads as an error at pack load (run 46973433432:
            // "should be a valid trim material, but isn't") and can make vanilla's
            // smithing_armor_trim recipe fail too, so reject it at compile time.
            if case .generated = recipe.addition {
                issues.append(CompilationIssue(
                    severity: .error,
                    code: "smithing_trim_material_must_be_vanilla",
                    path: "\(recipePath).addition",
                    message: "Armor trim materials must be a vanilla trim material; a generated item cannot be used."
                ))
            }
            validate(recipe.addition, path: "\(recipePath).addition", itemIDs: itemIDs, profile: profile, issues: &issues)
        }
        for recipe in project.smithingTransformRecipes {
            let recipePath = "content.recipes.\(recipe.id.rawValue)"
            if recipe.tags.isEmpty {
                issues.append(CompilationIssue(severity: .error, code: "smithing_recipe_tags_required", path: "\(recipePath).tags", message: "Smithing recipes require at least one tag."))
            }
            if recipe.tags.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                issues.append(CompilationIssue(severity: .error, code: "smithing_recipe_tag_empty", path: "\(recipePath).tags", message: "Smithing recipe tags cannot be empty."))
            }
            validateRecipeResult(recipe.result, recipePath: recipePath, itemIDs: itemIDs, profile: profile, issues: &issues)
            validate(recipe.template, path: "\(recipePath).template", itemIDs: itemIDs, profile: profile, issues: &issues)
            validate(recipe.base, path: "\(recipePath).base", itemIDs: itemIDs, profile: profile, issues: &issues)
            validate(recipe.addition, path: "\(recipePath).addition", itemIDs: itemIDs, profile: profile, issues: &issues)
        }
        if hasRecipeDependencyCycle(project.recipes, project.shapelessRecipes, project.furnaceRecipes, project.smithingTransformRecipes, project.brewingMixRecipes) {
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: "recipe_dependency_cycle",
                    path: "content.recipes",
                    message: "Generated item recipes contain a dependency cycle."
                )
            )
        }
        return CompilationReport(profileID: profile.id, issues: issues)
    }

    private static func hasRecipeDependencyCycle(_ recipes: [ShapedRecipeDefinition], _ shapelessRecipes: [ShapelessRecipeDefinition], _ furnaceRecipes: [FurnaceRecipeDefinition], _ smithingTransformRecipes: [SmithingTransformRecipeDefinition] = [], _ brewingMixRecipes: [BrewingMixRecipeDefinition] = []) -> Bool {
        var dependencies: [ContentID: Set<ContentID>] = [:]
        for recipe in recipes {
            guard case .generated(let resultID) = recipe.result.item else { continue }
            let generatedIngredients = recipe.ingredients.values.reduce(into: Set<ContentID>()) { ids, reference in
                if case .generated(let id) = reference { ids.insert(id) }
            }
            dependencies[resultID, default: []].formUnion(generatedIngredients)
        }
        for recipe in shapelessRecipes {
            guard case .generated(let resultID) = recipe.result.item else { continue }
            // Storage-block deconstruction (1 block → 9 ingot) is an intentional inverse of the 9-ingot → 1-block compression.
            // Exclude the 1→9 shapeless pair from cycle detection to allow the conventional round-trip.
            if recipe.result.count == 9, recipe.ingredients.count == 1 { continue }
            let generatedIngredients = recipe.ingredients.reduce(into: Set<ContentID>()) { ids, reference in
                if case .generated(let id) = reference { ids.insert(id) }
            }
            dependencies[resultID, default: []].formUnion(generatedIngredients)
        }
        for recipe in furnaceRecipes {
            guard case .generated(let resultID) = recipe.result.item else { continue }
            var generatedIngredients = Set<ContentID>()
            if case .generated(let id) = recipe.input { generatedIngredients.insert(id) }
            dependencies[resultID, default: []].formUnion(generatedIngredients)
        }
        for recipe in smithingTransformRecipes {
            guard case .generated(let resultID) = recipe.result.item else { continue }
            var generatedIngredients = Set<ContentID>()
            for ref in [recipe.template, recipe.base, recipe.addition] {
                if case .generated(let id) = ref { generatedIngredients.insert(id) }
            }
            dependencies[resultID, default: []].formUnion(generatedIngredients)
        }
        for recipe in brewingMixRecipes {
            guard case .generated(let resultID) = recipe.output else { continue }
            var generatedIngredients = Set<ContentID>()
            for ref in [recipe.input, recipe.reagent] {
                if case .generated(let id) = ref { generatedIngredients.insert(id) }
            }
            dependencies[resultID, default: []].formUnion(generatedIngredients)
        }

        var visiting = Set<ContentID>()
        var visited = Set<ContentID>()

        func visit(_ id: ContentID) -> Bool {
            if visiting.contains(id) { return true }
            if visited.contains(id) { return false }
            visiting.insert(id)
            for dependency in dependencies[id, default: []] where visit(dependency) {
                return true
            }
            visiting.remove(id)
            visited.insert(id)
            return false
        }

        return dependencies.keys.sorted { $0.rawValue < $1.rawValue }.contains(where: visit)
    }

    private static func validateRecipeResult(_ result: RecipeResult, recipePath: String, itemIDs: Set<ContentID>, profile: BedrockContentProfile, issues: inout [CompilationIssue]) {
        if !(1...64).contains(result.count) {
            issues.append(CompilationIssue(severity: .error, code: "recipe_result_count", path: "\(recipePath).result.count", message: "Recipe result counts must be between 1 and 64."))
        }
        validate(result.item, path: "\(recipePath).result", itemIDs: itemIDs, profile: profile, issues: &issues)
    }

    private static func validateUnlock(_ unlock: [ContentReference], recipePath: String, itemIDs: Set<ContentID>, profile: BedrockContentProfile, issues: inout [CompilationIssue]) {
        if unlock.isEmpty { issues.append(CompilationIssue(severity: .error, code: "recipe_unlock_required", path: "\(recipePath).unlock", message: "Recipes in this profile require at least one unlock condition.")) }
        for (index, reference) in unlock.enumerated() { validate(reference, path: "\(recipePath).unlock.\(index)", itemIDs: itemIDs, profile: profile, issues: &issues) }
    }

    private static func validate(
        _ reference: ContentReference,
        path: String,
        itemIDs: Set<ContentID>,
        profile: BedrockContentProfile,
        issues: inout [CompilationIssue]
    ) {
        switch reference {
        case .generated(let id) where !itemIDs.contains(id):
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: "missing_generated_reference",
                    path: path,
                    message: "Reference points to missing generated item \(id.rawValue)."
                )
            )
        case .vanilla(let identifier) where !profile.vanillaItemIdentifiers.contains(identifier):
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: "unsupported_vanilla_reference",
                    path: path,
                    message: "Vanilla item \(identifier) is not in profile \(profile.id)."
                )
            )
        case .tag(let identifier) where !profile.vanillaItemTags.contains(identifier):
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: "unsupported_vanilla_tag",
                    path: path,
                    message: "Vanilla tag \(identifier) is not in profile \(profile.id)."
                )
            )
        default:
            break
        }
    }

    private static func appendDuplicateIssues(
        values: [ContentID],
        code: String,
        path: String,
        noun: String,
        to issues: inout [CompilationIssue]
    ) {
        var seen = Set<ContentID>()
        for value in values where !seen.insert(value).inserted {
            issues.append(
                CompilationIssue(
                    severity: .error,
                    code: code,
                    path: path,
                    message: "Duplicate \(noun) identifier: \(value.rawValue)."
                )
            )
        }
    }

    private static func appendDuplicateUUIDIssue(
        _ packUUIDs: PackUUIDs,
        to issues: inout [CompilationIssue]
    ) {
        let values = [
            packUUIDs.behaviorHeader,
            packUUIDs.behaviorModule,
            packUUIDs.resourceHeader,
            packUUIDs.resourceModule
        ] + (packUUIDs.behaviorScriptModule.map { [$0] } ?? [])
        guard Set(values).count != values.count else { return }
        issues.append(
            CompilationIssue(
                severity: .error,
                code: "duplicate_pack_uuid",
                path: "packUUIDs",
                message: "Every pack header and module must have a distinct UUID."
            )
        )
    }

    private static func validateContentIDs(
        _ project: AddOnProject,
        issues: inout [CompilationIssue]
    ) {
        // Every node kind, taken from the same source the compiler emits from, so a new kind cannot be
        // skipped here.
        for node in project.content {
            let id = node.contentID
            let path = "content.\(node.contentCollectionName).\(id.rawValue).id"
            if !isValidIdentifierSegment(id.rawValue) {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "invalid_content_id",
                        path: path,
                        message: "Content identifiers may contain only lowercase ASCII letters, numbers, underscores, hyphens, and periods."
                    )
                )
            } else if id.rawValue.count > maximumContentIDLength {
                issues.append(
                    CompilationIssue(
                        severity: .error,
                        code: "content_id_too_long",
                        path: path,
                        message: "Content identifiers must be \(maximumContentIDLength) characters or fewer."
                    )
                )
            }
        }
    }

    private static func isValidIdentifierSegment(_ value: String) -> Bool {
        guard !value.isEmpty else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 97...122, 48...57, 95:
                true
            case 45, 46:
                true
            default:
                false
            }
        }
    }

    private static func isValidNamespacedIdentifier(_ value: String) -> Bool {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        return parts.count == 2 && parts.allSatisfy { isValidIdentifierSegment(String($0)) }
    }

    private static func appendUnsupportedTrait(
        _ trait: ItemTraitKind,
        itemPath: String,
        profile: BedrockContentProfile,
        issues: inout [CompilationIssue]
    ) {
        issues.append(
            CompilationIssue(
                severity: .error,
                code: "unsupported_item_trait",
                path: "\(itemPath).traits.\(trait.rawValue)",
                message: "Profile \(profile.id) does not support the \(trait.rawValue) item trait."
            )
        )
    }
}
