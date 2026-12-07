import Foundation

struct ManifestDocument: Encodable {
    let formatVersion: Int
    let header: Header
    let modules: [Module]
    let dependencies: [Dependency]?

    struct Header: Encodable {
        let name: String
        let description: String
        let uuid: String
        let version: [Int]
        let minimumEngineVersion: [Int]

        enum CodingKeys: String, CodingKey {
            case name, description, uuid, version
            case minimumEngineVersion = "min_engine_version"
        }
    }

    struct Module: Encodable {
        let type: String
        let uuid: String
        let version: [Int]
        let description: String?
        let language: String?
        let entry: String?

        init(type: String, uuid: String, version: [Int], description: String? = nil, language: String? = nil, entry: String? = nil) {
            self.type = type
            self.uuid = uuid
            self.version = version
            self.description = description
            self.language = language
            self.entry = entry
        }
    }

    /// A pack dependency (uuid + array version) or a native script-module dependency
    /// (module_name + string version, e.g. "@minecraft/server" "2.8.0").
    struct Dependency: Encodable {
        var uuid: String?
        var version: Version
        var moduleName: String?

        enum Version: Encodable {
            case pack([Int])
            case module(String)

            func encode(to encoder: Encoder) throws {
                var container = encoder.singleValueContainer()
                switch self {
                case .pack(let components): try container.encode(components)
                case .module(let version): try container.encode(version)
                }
            }
        }

        init(uuid: String, version: [Int]) {
            self.uuid = uuid
            self.version = .pack(version)
        }

        init(moduleName: String, version: String) {
            self.moduleName = moduleName
            self.version = .module(version)
        }

        enum CodingKeys: String, CodingKey {
            case uuid, version
            case moduleName = "module_name"
        }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case header, modules, dependencies
    }
}

struct ItemDocument: Encodable {
    let formatVersion: String
    let item: Item

    struct Item: Encodable {
        let description: Description
        let components: Components
    }

    struct Description: Encodable {
        let identifier: String
        let menuCategory: MenuCategory

        enum CodingKeys: String, CodingKey {
            case identifier
            case menuCategory = "menu_category"
        }
    }

    struct MenuCategory: Encodable {
        let category: String
        let group: String?
    }

    struct Components: Encodable {
        let displayName: DisplayName
        let icon: Icon
        let maximumStackSize: Int
        let handEquipped: HandEquipped?
        let damage: Damage?
        let durability: Durability?
        let wearable: Wearable?
        let food: Food?
        let fuel: Fuel?
        let enchantable: Enchantable?
        let entityPlacer: EntityPlacer?
        let blockPlacer: BlockPlacer?
        let useAnimation: UseAnimation?
        let useModifiers: UseModifiers?
        let tags: Tags?
        let record: Record?

        enum CodingKeys: String, CodingKey {
            case displayName = "minecraft:display_name"
            case icon = "minecraft:icon"
            case maximumStackSize = "minecraft:max_stack_size"
            case handEquipped = "minecraft:hand_equipped"
            case damage = "minecraft:damage"
            case durability = "minecraft:durability"
            case wearable = "minecraft:wearable"
            case food = "minecraft:food"
            case fuel = "minecraft:fuel"
            case enchantable = "minecraft:enchantable"
            case entityPlacer = "minecraft:entity_placer"
            case blockPlacer = "minecraft:block_placer"
            case useAnimation = "minecraft:use_animation"
            case useModifiers = "minecraft:use_modifiers"
            case tags = "minecraft:tags"
            case record = "minecraft:record"
        }
    }

    struct DisplayName: Encodable { let value: String }
    struct Icon: Encodable { let textures: [String: String] }
    struct HandEquipped: Encodable { let value: Bool }
    struct Damage: Encodable { let value: Int }

    struct Wearable: Encodable {
        let slot: String
        let protection: Int
    }

    struct Food: Encodable {
        let nutrition: Int
        let saturationModifier: Double
        let canAlwaysEat: Bool?

        enum CodingKeys: String, CodingKey {
            case nutrition
            case saturationModifier = "saturation_modifier"
            case canAlwaysEat = "can_always_eat"
        }
    }

    struct Enchantable: Encodable { let slot: String; let value: Int }

    struct EntityPlacer: Encodable { let entity: String }

    struct BlockPlacer: Encodable {
        let block: String
        let useOn: [UseOnDescriptor]

        enum CodingKeys: String, CodingKey { case block; case useOn = "use_on" }

        struct UseOnDescriptor: Encodable {
            let name: String
        }
    }

    struct Tags: Encodable { let tags: [String] }

    struct Record: Encodable {
        let comparatorSignal: Int
        let duration: Double
        let soundEvent: String?

        enum CodingKeys: String, CodingKey {
            case comparatorSignal = "comparator_signal"
            case duration
            case soundEvent = "sound_event"
        }
    }

    struct UseAnimation: Encodable { let value: String }

    struct UseModifiers: Encodable {
        let useDuration: Double
        let movementModifier: Double

        enum CodingKeys: String, CodingKey {
            case useDuration = "use_duration"
            case movementModifier = "movement_modifier"
        }
    }

    struct Fuel: Encodable {
        let duration: Double
    }

    struct Durability: Encodable {
        let maximumDurability: Int
        let damageChance: DamageChance

        enum CodingKeys: String, CodingKey {
            case maximumDurability = "max_durability"
            case damageChance = "damage_chance"
        }
    }

    struct DamageChance: Encodable {
        let min: Int
        let max: Int
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case item = "minecraft:item"
    }
}

struct SoundDefinitionsDocument: Encodable {
    let formatVersion: String
    let soundDefinitions: [String: SoundDefinition]

    struct SoundDefinition: Encodable {
        let category: String
        let maxDistance: Double
        let sounds: [Sound]

        func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(category, forKey: .category)
            try values.encode(maxDistance, forKey: .maxDistance)
            try values.encodeNil(forKey: .minDistance)
            try values.encode(sounds, forKey: .sounds)
        }

        enum CodingKeys: String, CodingKey {
            case category
            case maxDistance = "max_distance"
            case minDistance = "min_distance"
            case sounds
        }
    }

    struct Sound: Encodable {
        let name: String
        let stream: Bool
        let volume: Double
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case soundDefinitions = "sound_definitions"
    }
}

struct ShapedRecipeDocument: Encodable {
    let formatVersion: String
    let recipe: Recipe

    struct Recipe: Encodable {
        let description: Description
        let tags: [String]
        let pattern: [String]
        let key: [String: Ingredient]
        let result: Result
        let unlock: [Ingredient]
    }

    struct Description: Encodable { let identifier: String }

    struct Ingredient: Encodable {
        let item: String?
        let tag: String?

        init(item: String) {
            self.item = item
            tag = nil
        }

        init(tag: String) {
            item = nil
            self.tag = tag
        }
    }

    struct Result: Encodable {
        let item: String
        let count: Int
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case recipe = "minecraft:recipe_shaped"
    }
}

struct ShapelessRecipeDocument: Encodable {
    let formatVersion: String
    let recipe: Recipe

    struct Recipe: Encodable {
        let description: ShapedRecipeDocument.Description
        let tags: [String]
        let ingredients: [ShapedRecipeDocument.Ingredient]
        let result: ShapedRecipeDocument.Result
        let unlock: [ShapedRecipeDocument.Ingredient]
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case recipe = "minecraft:recipe_shapeless"
    }
}

struct FurnaceRecipeDocument: Encodable {
    let formatVersion: String
    let recipe: Recipe

    struct Recipe: Encodable {
        let description: ShapedRecipeDocument.Description
        let tags: [String]
        let input: InputValue
        let output: String
        let unlock: [ShapedRecipeDocument.Ingredient]

        enum CodingKeys: String, CodingKey { case description, tags, input, output, unlock }
    }

    enum InputValue: Encodable {
        case item(String)
        case tag(String)

        func encode(to encoder: Encoder) throws {
            switch self {
            case .item(let value):
                var container = encoder.singleValueContainer()
                try container.encode(value)
            case .tag(let value):
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(value, forKey: .tag)
            }
        }

        enum CodingKeys: String, CodingKey { case tag }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case recipe = "minecraft:recipe_furnace"
    }
}

struct SmithingTrimRecipeDocument: Encodable {
    let formatVersion: String
    let recipe: Recipe

    struct Recipe: Encodable {
        let description: ShapedRecipeDocument.Description
        let tags: [String]
        let template: IngredientValue
        let base: IngredientValue
        let addition: IngredientValue

        enum CodingKeys: String, CodingKey { case description, tags, template, base, addition }
    }

    enum IngredientValue: Encodable {
        case item(String)
        case tag(String)

        func encode(to encoder: Encoder) throws {
            switch self {
            case .item(let value):
                var container = encoder.singleValueContainer()
                try container.encode(value)
            case .tag(let value):
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(value, forKey: .tag)
            }
        }

        enum CodingKeys: String, CodingKey { case tag }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case recipe = "minecraft:recipe_smithing_trim"
    }
}

struct SmithingTransformRecipeDocument: Encodable {
    let formatVersion: String
    let recipe: Recipe

    struct Recipe: Encodable {
        let description: ShapedRecipeDocument.Description
        let tags: [String]
        let template: IngredientValue
        let base: IngredientValue
        let addition: IngredientValue
        let result: String

        enum CodingKeys: String, CodingKey { case description, tags, template, base, addition, result }
    }

    enum IngredientValue: Encodable {
        case item(String)
        case tag(String)

        func encode(to encoder: Encoder) throws {
            switch self {
            case .item(let value):
                var container = encoder.singleValueContainer()
                try container.encode(value)
            case .tag(let value):
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(value, forKey: .tag)
            }
        }

        enum CodingKeys: String, CodingKey { case tag }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case recipe = "minecraft:recipe_smithing_transform"
    }
}

struct BrewingMixRecipeDocument: Encodable {
    let formatVersion: String
    let recipe: Recipe

    struct Recipe: Encodable {
        let description: ShapedRecipeDocument.Description
        let tags: [String]
        let input: String
        let reagent: String
        let output: String

        enum CodingKeys: String, CodingKey { case description, tags, input, reagent, output }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case recipe = "minecraft:recipe_brewing_mix"
    }
}

struct BrewingContainerRecipeDocument: Encodable {
    let formatVersion: String
    let recipe: Recipe

    struct Recipe: Encodable {
        let description: ShapedRecipeDocument.Description
        let tags: [String]
        let input: String
        let reagent: String
        let output: String

        enum CodingKeys: String, CodingKey { case description, tags, input, reagent, output }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case recipe = "minecraft:recipe_brewing_container"
    }
}

struct ItemTextureDocument: Encodable {
    let resourcePackName: String
    let textureData: [String: Texture]

    struct Texture: Encodable { let textures: String }

    enum CodingKeys: String, CodingKey {
        case resourcePackName = "resource_pack_name"
        case textureData = "texture_data"
    }
}

struct RenderControllerDocument: Encodable {
    let formatVersion: String
    let renderControllers: [String: RenderController]

    struct RenderController: Encodable {
        let geometry: String
        let materials: [[String: String]]
        let textures: [String]

        enum CodingKeys: String, CodingKey {
            case geometry, materials, textures
        }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case renderControllers = "render_controllers"
    }
}

struct AttachableDocument: Encodable {
    let formatVersion: String
    let attachable: Attachable

    struct Attachable: Encodable {
        let description: Description
    }

    struct Description: Encodable {
        let identifier: String
        let materials: [String: String]
        let textures: [String: String]
        let geometry: [String: String]
        let scripts: Scripts
        let renderControllers: [String]

        enum CodingKeys: String, CodingKey {
            case identifier, materials, textures, geometry, scripts
            case renderControllers = "render_controllers"
        }
    }

    struct Scripts: Encodable {
        let parentSetup: String

        enum CodingKeys: String, CodingKey {
            case parentSetup = "parent_setup"
        }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case attachable = "minecraft:attachable"
    }
}

struct BlockDocument: Encodable {
    let formatVersion: String
    let block: Block

    struct Block: Encodable {
        let description: Description
        let components: Components
        let permutations: [Permutation]?

        struct Permutation: Encodable {
            let condition: String
            let components: PermutationComponents?

            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(condition, forKey: .condition)
                try c.encodeIfPresent(components, forKey: .components)
            }

            enum CodingKeys: String, CodingKey { case condition, components }
        }

        struct PermutationComponents: Encodable {
            let loot: String?
            let materialInstances: [String: MaterialInstance]?

            enum CodingKeys: String, CodingKey {
                case loot = "minecraft:loot"
                case materialInstances = "minecraft:material_instances"
            }
        }
    }

    struct Description: Encodable {
        let identifier: String
        let menuCategory: MenuCategory?
        let states: [String: StateValue]?

        struct StateValue: Encodable {
            let values: RangeValue

            struct RangeValue: Encodable {
                let min: Int
                let max: Int
            }
        }

        enum CodingKeys: String, CodingKey {
            case identifier
            case menuCategory = "menu_category"
            case states
        }
    }

    struct MenuCategory: Encodable {
        let category: String
        let group: String
    }

    struct Components: Encodable {
        let destructibleByMining: DestructibleByMining
        let mapColor: MapColor
        let lightDampening: Int
        let loot: String
        let geometry: String?
        let materialInstances: [String: MaterialInstance]?
        let collisionBox: Bool?
        let placementFilter: PlacementFilter?
        // No `minecraft:tags` and no custom component field. The game rejects both here at this
        // format version: "child 'minecraft:tags' not valid here" (run 46725173143) and, before it,
        // the component in both the pre-1.21.90 array form and the direct-key form.
        // Growth is a script timer instead.

        struct DestructibleByMining: Encodable {
            let secondsToDestroy: Double

            enum CodingKeys: String, CodingKey {
                case secondsToDestroy = "seconds_to_destroy"
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: DynamicCodingKey.self)
            try container.encode(destructibleByMining, forKey: DynamicCodingKey("minecraft:destructible_by_mining"))
            try container.encode(mapColor, forKey: DynamicCodingKey("minecraft:map_color"))
            try container.encode(lightDampening, forKey: DynamicCodingKey("minecraft:light_dampening"))
            try container.encode(loot, forKey: DynamicCodingKey("minecraft:loot"))
            try container.encodeIfPresent(geometry, forKey: DynamicCodingKey("minecraft:geometry"))
            try container.encodeIfPresent(materialInstances, forKey: DynamicCodingKey("minecraft:material_instances"))
            try container.encodeIfPresent(collisionBox, forKey: DynamicCodingKey("minecraft:collision_box"))
            try container.encodeIfPresent(placementFilter, forKey: DynamicCodingKey("minecraft:placement_filter"))
        }

        struct PlacementFilter: Encodable {
            let conditions: [Condition]

            struct Condition: Encodable {
                let allowedFaces: [String]
                let blockFilter: [String]

                enum CodingKeys: String, CodingKey {
                    case allowedFaces = "allowed_faces"
                    case blockFilter = "block_filter"
                }
            }
        }

    }

    private struct DynamicCodingKey: CodingKey {
        let stringValue: String
        let intValue: Int? = nil

        init(_ stringValue: String) { self.stringValue = stringValue }

        init?(stringValue: String) { self.init(stringValue) }

        init?(intValue: Int) { return nil }
    }

    struct MapColor: Encodable {
        let color: String
    }

    struct MaterialInstance: Encodable {
        let texture: String
        let renderMethod: String?

        enum CodingKeys: String, CodingKey { case texture; case renderMethod = "render_method" }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case block = "minecraft:block"
    }
}

struct EntityDocument: Encodable {
    let formatVersion: String
    let entity: Entity
    struct Entity: Encodable {
        let description: Description
        let componentGroups: [String: ComponentGroup]
        let events: [String: Event]
        let components: Components
        enum CodingKeys: String, CodingKey {
            case description
            case componentGroups = "component_groups"
            case events
            case components
        }
    }
    struct Description: Encodable {
        let identifier: String
        let isSpawnable: Bool
        let isSummonable: Bool
        let spawnCategory: String
        enum CodingKeys: String, CodingKey { case identifier; case isSpawnable = "is_spawnable"; case isSummonable = "is_summonable"; case spawnCategory = "spawn_category" }
    }
    struct ComponentGroup: Encodable {
        let isBaby: EmptyComponent?
        let scale: Scale?
        let ageable: Ageable?
        let experienceReward: ExperienceReward?
        let loot: Loot?
        let breedable: Breedable?
        let attack: Attack?
        let movement: Movement?
        let environmentSensor: EnvironmentSensor?
        let tameable: Tameable?
        let isTamed: EmptyComponent?
        let behaviorFollowOwner: BehaviorFollowOwner?
        enum CodingKeys: String, CodingKey { case isBaby = "minecraft:is_baby"; case scale = "minecraft:scale"; case ageable = "minecraft:ageable"; case experienceReward = "minecraft:experience_reward"; case loot = "minecraft:loot"; case breedable = "minecraft:breedable"; case attack = "minecraft:attack"; case movement = "minecraft:movement"; case environmentSensor = "minecraft:environment_sensor"; case tameable = "minecraft:tameable"; case isTamed = "minecraft:is_tamed"; case behaviorFollowOwner = "minecraft:behavior.follow_owner" }

        init(
            isBaby: EmptyComponent?,
            scale: Scale?,
            ageable: Ageable?,
            experienceReward: ExperienceReward?,
            loot: Loot?,
            breedable: Breedable?,
            attack: Attack? = nil,
            movement: Movement? = nil,
            environmentSensor: EnvironmentSensor? = nil,
            tameable: Tameable? = nil,
            isTamed: EmptyComponent? = nil,
            behaviorFollowOwner: BehaviorFollowOwner? = nil
        ) {
            self.isBaby = isBaby
            self.scale = scale
            self.ageable = ageable
            self.experienceReward = experienceReward
            self.loot = loot
            self.breedable = breedable
            self.attack = attack
            self.movement = movement
            self.environmentSensor = environmentSensor
            self.tameable = tameable
            self.isTamed = isTamed
            self.behaviorFollowOwner = behaviorFollowOwner
        }
    }
    struct Event: Encodable {
        let add: ComponentGroupChange?
        let remove: ComponentGroupChange?
    }
    struct ComponentGroupChange: Encodable {
        let componentGroups: [String]
        enum CodingKeys: String, CodingKey { case componentGroups = "component_groups" }
    }
    struct EmptyComponent: Encodable {}
    struct Tameable: Encodable {
        let probability: Double
        let tameItems: String
        let tameEvent: EventTrigger
        enum CodingKeys: String, CodingKey { case probability; case tameItems = "tame_items"; case tameEvent = "tame_event" }
    }
    struct EventTrigger: Encodable { let event: String; let target: String }
    struct BehaviorFollowOwner: Encodable {
        let priority: Int
        let speedMultiplier: Double
        let startDistance: Int
        let stopDistance: Int
        enum CodingKeys: String, CodingKey { case priority; case speedMultiplier = "speed_multiplier"; case startDistance = "start_distance"; case stopDistance = "stop_distance" }
    }
    struct Scale: Encodable { let value: Double }
    struct Boss: Encodable { let hudRange: Int; let shouldDarkenSky: Bool; enum CodingKeys: String, CodingKey { case hudRange = "hud_range"; case shouldDarkenSky = "should_darken_sky" } }
    struct Ageable: Encodable { let duration: Int; let feedItems: [String]; let growUp: GrowUp; enum CodingKeys: String, CodingKey { case duration; case feedItems = "feed_items"; case growUp = "grow_up" } }
    struct GrowUp: Encodable { let event: String; let target: String }
    struct ExperienceReward: Encodable { let onDeath: String; enum CodingKeys: String, CodingKey { case onDeath = "on_death" } }
    struct Loot: Encodable { let table: String }
    struct Breedable: Encodable { let requireTame: Bool; let breedsWith: [String: EmptyComponent]; let breedItems: [String]; enum CodingKeys: String, CodingKey { case requireTame = "require_tame"; case breedsWith = "breeds_with"; case breedItems = "breed_items" } }
    struct Components: Encodable {
        let typeFamily: TypeFamily
        let breathable: Breathable
        let collisionBox: CollisionBox
        let nameable: EmptyComponent
        let health: Health
        let movement: Movement
        let physics: EmptyComponent
        let pushableByEntity: EmptyComponent
        let pushableByBlock: EmptyComponent
        let scale: Scale
        let attack: Attack?
        let behaviorMeleeBoxAttack: BehaviorMeleeBoxAttack?
        let behaviorNearestAttackableTarget: BehaviorNearestAttackableTarget?
        let jumpStatic: EmptyComponent?
        let movementBasic: EmptyComponent?
        let navigationWalk: NavigationWalk?
        let boss: Boss?
        enum CodingKeys: String, CodingKey {
            case typeFamily = "minecraft:type_family"
            case breathable = "minecraft:breathable"
            case collisionBox = "minecraft:collision_box"
            case nameable = "minecraft:nameable"
            case health = "minecraft:health"
            case movement = "minecraft:movement"
            case physics = "minecraft:physics"
            case pushableByEntity = "minecraft:pushable_by_entity"
            case pushableByBlock = "minecraft:pushable_by_block"
            case scale = "minecraft:scale"
            case attack = "minecraft:attack"
            case behaviorMeleeBoxAttack = "minecraft:behavior.melee_box_attack"
            case behaviorNearestAttackableTarget = "minecraft:behavior.nearest_attackable_target"
            case jumpStatic = "minecraft:jump.static"
            case movementBasic = "minecraft:movement.basic"
            case navigationWalk = "minecraft:navigation.walk"
            case boss = "minecraft:boss"
        }
    }
    struct TypeFamily: Encodable { let family: [String] }
    struct Breathable: Encodable { let totalSupply: Int; let suffocateTime: Int; enum CodingKeys: String, CodingKey { case totalSupply = "total_supply"; case suffocateTime = "suffocate_time" } }
    struct CollisionBox: Encodable { let width: Double; let height: Double }
    struct Health: Encodable { let value: Int; let max: Int }
    struct Movement: Encodable { let value: Double }
    struct Attack: Encodable { let damage: Int }
    struct EnvironmentSensor: Encodable { let triggers: [Trigger] }
    struct Trigger: Encodable { let filters: Filter; let event: String }
    struct Filter: Encodable {
        let test: String
        let subject: String
        let `operator`: String
        let value: Int
    }
    struct BehaviorMeleeBoxAttack: Encodable { let trackTarget: Bool; let priority: Int; enum CodingKeys: String, CodingKey { case trackTarget = "track_target"; case priority } }
    struct BehaviorNearestAttackableTarget: Encodable {
        let mustSee: Bool
        let reselectTargets: Bool
        let withinRadius: Int
        let entityTypes: [EntityType]
        let priority: Int

        struct EntityType: Encodable {
            let filters: Filters
            let maxDist: Int
            enum CodingKeys: String, CodingKey { case filters; case maxDist = "max_dist" }
        }

        struct Filters: Encodable {
            let anyOf: [Filter]
            enum CodingKeys: String, CodingKey { case anyOf = "any_of" }
        }

        struct Filter: Encodable {
            let test: String
            let subject: String
            let value: String
        }

        enum CodingKeys: String, CodingKey {
            case mustSee = "must_see"
            case reselectTargets = "reselect_targets"
            case withinRadius = "within_radius"
            case entityTypes = "entity_types"
            case priority
        }
    }
    struct NavigationWalk: Encodable {
        let canPassDoors: Bool
        let canWalk: Bool
        enum CodingKeys: String, CodingKey { case canPassDoors = "can_pass_doors"; case canWalk = "can_walk" }
    }
    enum CodingKeys: String, CodingKey { case formatVersion = "format_version"; case entity = "minecraft:entity" }
}
struct SpawnRuleDocument: Encodable {
    let formatVersion: String
    let spawnRules: SpawnRules
    struct SpawnRules: Encodable { let description: Description; let conditions: [Condition]; enum CodingKeys: String, CodingKey { case description; case conditions } }
    struct Description: Encodable { let identifier: String; let populationControl: String; enum CodingKeys: String, CodingKey { case identifier; case populationControl = "population_control" } }
    struct Condition: Encodable {
        let spawnsOnSurface: EmptyComponent?
        let spawnsUnderground: EmptyComponent?
        let spawnsOnBlockFilter: String?
        let brightnessFilter: BrightnessFilter
        let difficultyFilter: DifficultyFilter?
        let weight: Weight
        let herd: Herd?
        let biomeFilter: BiomeFilter
        enum CodingKeys: String, CodingKey {
            case spawnsOnSurface = "minecraft:spawns_on_surface"
            case spawnsUnderground = "minecraft:spawns_underground"
            case spawnsOnBlockFilter = "minecraft:spawns_on_block_filter"
            case brightnessFilter = "minecraft:brightness_filter"
            case difficultyFilter = "minecraft:difficulty_filter"
            case weight = "minecraft:weight"
            case herd = "minecraft:herd"
            case biomeFilter = "minecraft:biome_filter"
        }
    }
    struct EmptyComponent: Encodable {}
    struct BrightnessFilter: Encodable { let min: Int; let max: Int; let adjustForWeather: Bool; enum CodingKeys: String, CodingKey { case min; case max; case adjustForWeather = "adjust_for_weather" } }
    struct DifficultyFilter: Encodable { let min: String; let max: String }
    struct Weight: Encodable { let `default`: Int; enum CodingKeys: String, CodingKey { case `default` = "default" } }
    struct Herd: Encodable { let minSize: Int; let maxSize: Int; enum CodingKeys: String, CodingKey { case minSize = "min_size"; case maxSize = "max_size" } }
    struct BiomeFilter: Encodable {
        let test: String?
        let `operator`: String?
        let value: String?
        let allOf: [BiomeFilter]?
        enum CodingKeys: String, CodingKey { case test; case `operator`; case value; case allOf = "all_of" }

        init(test: String, operator: String?, value: String) {
            self.test = test
            self.operator = `operator`
            self.value = value
            self.allOf = nil
        }

        init(allOf: [BiomeFilter]) {
            self.test = nil
            self.operator = nil
            self.value = nil
            self.allOf = allOf
        }
    }
    enum CodingKeys: String, CodingKey { case formatVersion = "format_version"; case spawnRules = "minecraft:spawn_rules" }
}
struct ClientEntityDocument: Encodable {
    let formatVersion: String
    let clientEntity: ClientEntity
    struct ClientEntity: Encodable { let description: Description }
    struct Description: Encodable {
        let identifier: String; let materials: [String: String]; let textures: [String: String]; let geometry: [String: String]; let renderControllers: [String]; let spawnEgg: SpawnEgg
        var animations: [String: String]?
        var scripts: Scripts?
        var particleEffects: [String: String]?
        var soundEffects: [String: String]?
        enum CodingKeys: String, CodingKey {
            case identifier; case materials; case textures; case geometry; case animations; case scripts
            case renderControllers = "render_controllers"; case spawnEgg = "spawn_egg"
            case particleEffects = "particle_effects"; case soundEffects = "sound_effects"
        }
    }
    struct Scripts: Encodable { let animate: [String] }
    struct SpawnEgg: Encodable { let texture: String }
    enum CodingKeys: String, CodingKey { case formatVersion = "format_version"; case clientEntity = "minecraft:client_entity" }
}
struct LootTableDocument: Encodable {
    let pools: [Pool]

    struct Pool: Encodable {
        let rolls: Int
        let entries: [Entry]
    }

    struct Entry: Encodable {
        let type: String
        let name: String
        let weight: Int
    }
}

struct TerrainTextureDocument: Encodable {
    let resourcePackName: String
    let textureName: String
    let padding: Int
    let numMipLevels: Int
    let textureData: [String: Texture]

    struct Texture: Encodable {
        let textures: String
    }

    enum CodingKeys: String, CodingKey {
        case resourcePackName = "resource_pack_name"
        case textureName = "texture_name"
        case padding
        case numMipLevels = "num_mip_levels"
        case textureData = "texture_data"
    }
}

struct BlocksDocument: Encodable {
    let entries: [String: Entry]

    struct Entry: Encodable {
        let textures: String
        let sound: String
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicKey.self)
        try container.encode("1.21.40", forKey: DynamicKey("format_version"))
        for (key, entry) in entries.sorted(by: { $0.key < $1.key }) {
            try container.encode(entry, forKey: DynamicKey(key))
        }
    }

    private struct DynamicKey: CodingKey {
        let stringValue: String
        init(_ stringValue: String) { self.stringValue = stringValue }
        init?(stringValue: String) { self.stringValue = stringValue }
        var intValue: Int? { nil }
        init?(intValue: Int) { nil }
    }
}

/// `biomes/<id>.biome.json`, shaped like the pinned `minecraft:plains` biome plus
/// `minecraft:replace_biomes` (stable since 1.21.110, no experiment toggle).
struct BiomeDocument: Encodable {
    let formatVersion: String
    let biome: Biome

    struct Biome: Encodable {
        let description: Description
        let components: Components
    }

    struct Description: Encodable { let identifier: String }

    struct Components: Encodable {
        let climate: Climate
        let overworldHeight: OverworldHeight
        let replaceBiomes: ReplaceBiomes
        let surfaceBuilder: SurfaceBuilder
        let tags: Tags

        enum CodingKeys: String, CodingKey {
            case climate = "minecraft:climate"
            case overworldHeight = "minecraft:overworld_height"
            case replaceBiomes = "minecraft:replace_biomes"
            case surfaceBuilder = "minecraft:surface_builder"
            case tags = "minecraft:tags"
        }
    }

    struct Climate: Encodable {
        let downfall: Double
        let snowAccumulation: [Double]
        let temperature: Double

        enum CodingKeys: String, CodingKey {
            case downfall
            case snowAccumulation = "snow_accumulation"
            case temperature
        }
    }

    struct OverworldHeight: Encodable {
        let noiseType: String
        enum CodingKeys: String, CodingKey { case noiseType = "noise_type" }
    }

    struct ReplaceBiomes: Encodable {
        let replacements: [Replacement]

        struct Replacement: Encodable {
            let dimension: String
            let targets: [String]
            let amount: Double
            let noiseFrequencyScale: Double

            enum CodingKeys: String, CodingKey {
                case dimension, targets, amount
                case noiseFrequencyScale = "noise_frequency_scale"
            }
        }
    }

    struct SurfaceBuilder: Encodable {
        let builder: Builder

        struct Builder: Encodable {
            let type: String
            let seaFloorDepth: Int
            let seaFloorMaterial: String
            let foundationMaterial: String
            let midMaterial: String
            let topMaterial: String
            let seaMaterial: String

            enum CodingKeys: String, CodingKey {
                case type
                case seaFloorDepth = "sea_floor_depth"
                case seaFloorMaterial = "sea_floor_material"
                case foundationMaterial = "foundation_material"
                case midMaterial = "mid_material"
                case topMaterial = "top_material"
                case seaMaterial = "sea_material"
            }
        }
    }

    struct Tags: Encodable { let tags: [String] }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case biome = "minecraft:biome"
    }
}

struct StructureTemplateFeatureDocument: Encodable {
    let formatVersion: String
    let feature: Feature

    struct Feature: Encodable {
        let description: Description
        let structureName: String
        let constraints: Constraints
        let adjustmentRadius: Int?

        struct Description: Encodable { let identifier: String }
        struct Constraints: Encodable {
            let grounded: Empty?
            let unburied: Empty?
            struct Empty: Encodable {}
        }

        enum CodingKeys: String, CodingKey {
            case description
            case structureName = "structure_name"
            case constraints
            case adjustmentRadius = "adjustment_radius"
        }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case feature = "minecraft:structure_template_feature"
    }
}

struct FeatureRuleDocument: Encodable {
    let formatVersion: String
    let rules: Rules

    struct Rules: Encodable {
        let description: Description
        let conditions: Conditions
        let distribution: Distribution

        struct Description: Encodable {
            let identifier: String
            let placesFeature: String
            enum CodingKeys: String, CodingKey {
                case identifier
                case placesFeature = "places_feature"
            }
        }
        struct Conditions: Encodable {
            let placementPass: String
            let biomeFilter: [BiomeFilter]
            struct BiomeFilter: Encodable {
                let test: String
                let `operator`: String
                let value: String
            }
            enum CodingKeys: String, CodingKey {
                case placementPass = "placement_pass"
                case biomeFilter = "minecraft:biome_filter"
            }
        }
        struct Distribution: Encodable {
            let iterations: Int
            let x: DistributionAxis
            let y: DistributionAxis
            let z: DistributionAxis
            struct DistributionAxis: Encodable {
                let distribution: String
                let extent: [Int]
            }
        }
    }

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case rules = "minecraft:feature_rules"
    }
}

enum BedrockDocumentEncoder {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var data = try encoder.encode(value)
        data.append(10)
        return data
    }
}

/// Resource-pack animation that fires one particle effect and one sound at spawn (`animations/*.animation.json`).
struct EffectAnimationDocument: Encodable {
    let formatVersion: String
    let animations: [String: Animation]

    struct Animation: Encodable {
        let loop: Bool
        let animationLength: Double
        let particleEffects: [String: Keyframe]
        let soundEffects: [String: Keyframe]
        enum CodingKeys: String, CodingKey {
            case loop
            case animationLength = "animation_length"
            case particleEffects = "particle_effects"
            case soundEffects = "sound_effects"
        }
    }

    struct Keyframe: Encodable { let effect: String }
    enum CodingKeys: String, CodingKey { case formatVersion = "format_version"; case animations }
}

/// Custom particle emitter (`particles/*.json`), shaped like `lava_particle.json` in Mojang/bedrock-samples.
struct ParticleDocument: Encodable {
    let formatVersion: String
    let particleEffect: ParticleEffect

    struct ParticleEffect: Encodable {
        let description: Description
        let components: Components
    }

    struct Description: Encodable {
        let identifier: String
        let basicRenderParameters: RenderParameters
        enum CodingKeys: String, CodingKey { case identifier; case basicRenderParameters = "basic_render_parameters" }
    }

    struct RenderParameters: Encodable { let material: String; let texture: String }

    struct Components: Encodable {
        let emitterRateInstant: NumParticles
        let emitterLifetimeOnce: EmptyComponent
        let emitterShapePoint: Direction
        let initialSpeed: String
        let lifetime: Lifetime
        let motionDynamic: Motion
        let billboard: Billboard
        let lighting: EmptyComponent
        enum CodingKeys: String, CodingKey {
            case emitterRateInstant = "minecraft:emitter_rate_instant"
            case emitterLifetimeOnce = "minecraft:emitter_lifetime_once"
            case emitterShapePoint = "minecraft:emitter_shape_point"
            case initialSpeed = "minecraft:particle_initial_speed"
            case lifetime = "minecraft:particle_lifetime_expression"
            case motionDynamic = "minecraft:particle_motion_dynamic"
            case billboard = "minecraft:particle_appearance_billboard"
            case lighting = "minecraft:particle_appearance_lighting"
        }
    }

    struct EmptyComponent: Encodable {}
    struct NumParticles: Encodable { let numParticles: Int; enum CodingKeys: String, CodingKey { case numParticles = "num_particles" } }
    struct Direction: Encodable { let direction: [String] }
    struct Lifetime: Encodable { let maxLifetime: String; enum CodingKeys: String, CodingKey { case maxLifetime = "max_lifetime" } }
    struct Motion: Encodable { let linearAcceleration: [Double]; enum CodingKeys: String, CodingKey { case linearAcceleration = "linear_acceleration" } }
    struct Billboard: Encodable {
        let size: [String]
        let facingCameraMode: String
        let uv: UVRect
        enum CodingKeys: String, CodingKey { case size; case facingCameraMode = "facing_camera_mode"; case uv }
    }
    struct UVRect: Encodable {
        let textureWidth: Int; let textureHeight: Int; let uv: [Int]; let uvSize: [Int]
        enum CodingKeys: String, CodingKey { case textureWidth = "texture_width"; case textureHeight = "texture_height"; case uv; case uvSize = "uv_size" }
    }

    enum CodingKeys: String, CodingKey { case formatVersion = "format_version"; case particleEffect = "particle_effect" }
}
