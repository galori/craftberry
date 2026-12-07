import Foundation

private struct BedrockAddOnArchive: Sendable {
    public let entries: [ZipArchiveEntry]
}

public struct BedrockAddOnArtifact: Sendable {
    public let url: URL
    public let identifier: BedrockIdentifier
    public let fileName: String
    public let projectSidecarURL: URL
}

public struct BedrockCompilationResult: Sendable {
    public let artifact: BedrockAddOnArtifact
    public let report: CompilationReport
}

public enum BedrockCompilationError: LocalizedError {
    case invalidProject(CompilationReport)

    public var errorDescription: String? {
        switch self {
        case .invalidProject(let report):
            report.errors.first?.message ?? "The add-on project is invalid."
        }
    }
}

public protocol AddOnCompiling: Sendable {
    func compile(
        project: AddOnProject,
        profile: BedrockContentProfile,
        outputDirectory: URL
    ) throws -> BedrockCompilationResult
}

public final class BedrockAddOnCompiler: AddOnCompiling, Sendable {
    private let retentionPruner: any SidecarRetentionPruning

    public init(retentionPruner: any SidecarRetentionPruning = SidecarRetentionService()) {
        self.retentionPruner = retentionPruner
    }

    public func compile(
        project: AddOnProject,
        profile: BedrockContentProfile,
        outputDirectory: URL
    ) throws -> BedrockCompilationResult {
        let project = try project.migratedToCurrentSchema()
        let validationReport = AddOnProjectValidator.validate(project, profile: profile)
        guard validationReport.isSuccessful else {
            throw BedrockCompilationError.invalidProject(validationReport)
        }

        let compiledArchive = try makeArchive(project: project, profile: profile)
        let archiveData = try ZipArchiveWriter.archive(entries: compiledArchive.archive.entries)
        let sidecarData = try BedrockDocumentEncoder.encode(project)
        let primaryItem = try require(
            project.items.first,
            profile: profile,
            code: "missing_required_content",
            path: "content.items",
            message: "An add-on project must contain at least one item."
        )
        let identifier = BedrockIdentifier(rawValue: "\(project.namespace):\(primaryItem.id.rawValue)")

        let projectDirectory = outputDirectory.appending(
            path: project.id.uuidString.lowercased(),
            directoryHint: .isDirectory
        )
        let sidecarURL = projectDirectory.appending(path: "project.json")
        let version = project.buildVersion.components.map(String.init).joined(separator: ".")
        let buildDirectory = projectDirectory.appending(
            path: "builds/\(version)",
            directoryHint: .isDirectory
        )
        let outputURL = buildDirectory.appending(path: "\(identifier.pathComponent).mcaddon")

        let buildCreatedAt = Date()
        let currentBuild = SidecarBuildMetadata(
            projectID: project.id,
            version: project.buildVersion,
            createdAt: buildCreatedAt
        )
        try SidecarBuildAccessCoordinator.shared.withExclusiveAccess {
            try FileManager.default.createDirectory(at: buildDirectory, withIntermediateDirectories: true)
            // Publish the archive first and the canonical sidecar last.
            let previousArchive = FileManager.default.fileExists(atPath: outputURL.path)
                ? try Data(contentsOf: outputURL)
                : nil
            try archiveData.write(to: outputURL, options: .atomic)
            do {
                try sidecarData.write(to: sidecarURL, options: .atomic)
            } catch {
                if let previousArchive {
                    try previousArchive.write(to: outputURL, options: .atomic)
                } else if FileManager.default.fileExists(atPath: outputURL.path) {
                    try FileManager.default.removeItem(at: outputURL)
                }
                throw error
            }
            let createdAtMarker = buildDirectory.appending(path: SidecarRetentionService.createdAtFilename)
            // The artifact is complete. Cleanup metadata and pruning can retry on the next launch/build.
            try? Data(String(buildCreatedAt.timeIntervalSince1970).utf8).write(to: createdAtMarker, options: .atomic)
            _ = try? retentionPruner.prune(
                in: outputDirectory,
                now: buildCreatedAt,
                preserving: [currentBuild]
            )
        }

        let report = CompilationReport(
            profileID: profile.id,
            issues: validationReport.issues,
            emittedFiles: compiledArchive.emittedFiles.sorted()
        )
        return BedrockCompilationResult(
            artifact: BedrockAddOnArtifact(
                url: outputURL,
                identifier: identifier,
                fileName: outputURL.lastPathComponent,
                projectSidecarURL: sidecarURL
            ),
            report: report
        )
    }

    private func makeArchive(
        project: AddOnProject,
        profile: BedrockContentProfile
    ) throws -> (archive: BedrockAddOnArchive, emittedFiles: [String]) {
        let primaryItem = try require(
            project.items.first,
            profile: profile,
            code: "missing_required_content",
            path: "content.items",
            message: "An add-on project must contain at least one item."
        )
        let behaviorPackName = "\(primaryItem.id.rawValue)_behavior"
        let resourcePackName = "\(primaryItem.id.rawValue)_resources"
        let behaviorEntries = try behaviorPackEntries(project: project, profile: profile)
        let resourceEntries = try resourcePackEntries(project: project, profile: profile)
        let outerEntries = [
            ZipArchiveEntry(
                path: "\(behaviorPackName).mcpack",
                data: try ZipArchiveWriter.archive(entries: behaviorEntries)
            ),
            ZipArchiveEntry(
                path: "\(resourcePackName).mcpack",
                data: try ZipArchiveWriter.archive(entries: resourceEntries)
            )
        ]
        let emittedFiles = outerEntries.map(\.path)
            + behaviorEntries.map { "behavior/\($0.path)" }
            + resourceEntries.map { "resources/\($0.path)" }
        return (BedrockAddOnArchive(entries: outerEntries), emittedFiles)
    }

    private func behaviorPackEntries(
        project: AddOnProject,
        profile: BedrockContentProfile
    ) throws -> [ZipArchiveEntry] {
        let version = project.buildVersion.components
        let hasCrops = project.blocks.contains(where: { $0.growthStages != nil })
        let cropTextureAliases = cropStageTextureAliases(for: project)
        var modules = [ManifestDocument.Module(
            type: "data",
            uuid: project.packUUIDs.behaviorModule.uuidString.lowercased(),
            version: version
        )]
        var dependencies = [ManifestDocument.Dependency(
            uuid: project.packUUIDs.resourceHeader.uuidString.lowercased(),
            version: version
        )]
        if hasCrops {
            let scriptUUID = try require(
                project.packUUIDs.behaviorScriptModule,
                profile: profile,
                code: "missing_crop_script_module_uuid",
                path: "packUUIDs.behaviorScriptModule",
                message: "Growing crops require a dedicated behavior script module identifier."
            )
            modules.append(ManifestDocument.Module(
                type: "script",
                uuid: scriptUUID.uuidString.lowercased(),
                version: version,
                description: "Craftberry crop growth behavior",
                language: "javascript",
                entry: "scripts/craftberry.js"
            ))
        }
        let mechanics = project.mechanics.sorted(by: { $0.id.rawValue < $1.id.rawValue })
        let drinks = project.scriptedDrinks.sorted(by: { $0.id.rawValue < $1.id.rawValue })
        if !mechanics.isEmpty || !drinks.isEmpty {
            modules.append(ManifestDocument.Module(
                type: "script",
                uuid: Self.scriptModuleUUID(for: project.packUUIDs).uuidString.lowercased(),
                version: version,
                language: "javascript",
                entry: Self.scriptEntryPath
            ))
        }
        // One @minecraft/server dependency covers every script module in this pack.
        if hasCrops || !mechanics.isEmpty {
            dependencies.append(ManifestDocument.Dependency(moduleName: Self.scriptServerModuleName, version: Self.scriptServerModuleVersion))
        }
        let manifest = ManifestDocument(
            formatVersion: profile.manifestFormatVersion,
            header: ManifestDocument.Header(
                name: "\(project.displayName) Behavior",
                description: "Generated by Craftberry",
                uuid: project.packUUIDs.behaviorHeader.uuidString.lowercased(),
                version: version,
                minimumEngineVersion: profile.minimumEngineVersion.components
            ),
            modules: modules,
            dependencies: dependencies
        )
        let primaryVisual = try primaryVisualResource(project: project, profile: profile)
        var entries = [
            ZipArchiveEntry(path: "manifest.json", data: try BedrockDocumentEncoder.encode(manifest))
        ]
        if !mechanics.isEmpty || !drinks.isEmpty {
            let charm = mechanics.first.map { (mechanic: $0, itemIdentifier: identifier(for: $0.itemID, namespace: project.namespace)) }
            let scriptedDrinks = drinks.map { (drink: $0, itemIdentifier: identifier(for: $0.itemID, namespace: project.namespace)) }
            entries.append(ZipArchiveEntry(path: Self.scriptEntryPath, data: Data(Self.scriptSource(mechanic: charm, drinks: scriptedDrinks).utf8)))
        }
        for block in project.blocks.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            let identifier = identifier(for: block.id, namespace: project.namespace)
            let isCrop = block.growthStages != nil
            let stageTextureAliases = cropTextureAliases[block.id] ?? []
            let cropIdentifiers = block.growthStages.map { _ in
                CropRuntimeIdentifiers(namespace: project.namespace)
            }
            // No block tags: `minecraft:tags` under components is rejected at this format version
            // ("child 'minecraft:tags' not valid here", run 46725173143), and neither the
            // pinned schema nor vanilla requires it here — `minecraft:crop` is not one of the 13
            // known block tags, and nothing reads it. Placement is placement_filter, growth is the
            // script timer, harvest is the loot table.
            // Crop blocks use growth states 0..(stages-1): description.states with a {min,max} range,
            // and one permutation per stage. The pinned block schema states the only Molang form a
            // permutation condition may use: "A Molang expression that evaluates to true or false to
            // determine if this permutation should be used. For permutation conditions you are limited
            // to using one Molang query: \"query.block_state()\"" (definitions.B.properties.permutations
            // .items.properties.condition.description). The short `q.` alias is not that spelling: the
            // device rejected the crop block with no reason line while every condition used `q.`, and
            // blocks without permutations loaded fine. Emit `query.block_state` only.
            let states: [String: BlockDocument.Description.StateValue]? = {
                guard let stages = block.growthStages, let cropIdentifiers else { return nil }
                return [cropIdentifiers.growthStateKey: .init(values: .init(min: 0, max: stages - 1))]
            }()
            let permutations: [BlockDocument.Block.Permutation]? = {
                guard let stages = block.growthStages, let cropIdentifiers else { return nil }
                return (0..<stages).map { stage in
                    let materialInstances = ["*": BlockDocument.MaterialInstance(texture: stageTextureAliases[stage], renderMethod: "alpha_test")]
                    let loot = stage == stages - 1 ? cropLootPath(blockID: block.id, table: .harvest) : nil
                    return .init(
                        condition: "query.block_state('\(cropIdentifiers.growthStateKey)') == \(stage)",
                        components: .init(loot: loot, materialInstances: materialInstances)
                    )
                }
            }()
            let document = BlockDocument(
                formatVersion: profile.blockFormatVersion,
                block: BlockDocument.Block(
                    description: BlockDocument.Description(
                        identifier: identifier,
                        menuCategory: BlockDocument.MenuCategory(category: "construction", group: "minecraft:itemGroup.name.blocks"),
                        states: states
                    ),
                    components: BlockDocument.Components(
                        destructibleByMining: BlockDocument.Components.DestructibleByMining(secondsToDestroy: block.destroyTime),
                        mapColor: BlockDocument.MapColor(color: block.mapColor),
                        lightDampening: isCrop ? 0 : 15,
                        loot: isCrop ? cropLootPath(blockID: block.id, table: .seeds) : "loot_tables/blocks/\(block.id.rawValue).json",
                        geometry: isCrop ? "minecraft:geometry.cross" : nil,
                        materialInstances: isCrop ? ["*": BlockDocument.MaterialInstance(texture: stageTextureAliases[0], renderMethod: "alpha_test")] : nil,
                        collisionBox: isCrop ? false : nil,
                        placementFilter: isCrop ? .init(conditions: [.init(allowedFaces: ["up"], blockFilter: ["minecraft:farmland"])]) : nil
                    ),
                    permutations: permutations
                )
            )
            entries.append(ZipArchiveEntry(path: "blocks/\(block.id.rawValue).json", data: try BedrockDocumentEncoder.encode(document)))
            // Ore loot drops the ingot; immature crop drops its seed and mature crop drops produce plus seed; storage self-drops. No worldgen features emitted:
            // feature placement (features/ + feature_rules/) would require scatter/ore placement configs not yet
            // stable against the pinned 921fafb0 samples without Blockception vendoring, so this slice stays block+loot only.
            let lootName: String = {
                if let dropID = block.lootDropID { return self.identifier(for: dropID, namespace: project.namespace) }
                return identifier
            }()
            if let seedItemID = block.seedItemID, block.growthStages != nil {
                let seedIdentifier = self.identifier(for: seedItemID, namespace: project.namespace)
                let seedLoot = LootTableDocument(pools: [LootTableDocument.Pool(rolls: 1, entries: [LootTableDocument.Entry(type: "item", name: seedIdentifier, weight: 1)])])
                let harvestLoot = LootTableDocument(pools: [
                    LootTableDocument.Pool(rolls: 1, entries: [LootTableDocument.Entry(type: "item", name: lootName, weight: 1)]),
                    LootTableDocument.Pool(rolls: 1, entries: [LootTableDocument.Entry(type: "item", name: seedIdentifier, weight: 1)])
                ])
                entries.append(ZipArchiveEntry(path: cropLootPath(blockID: block.id, table: .seeds), data: try BedrockDocumentEncoder.encode(seedLoot)))
                entries.append(ZipArchiveEntry(path: cropLootPath(blockID: block.id, table: .harvest), data: try BedrockDocumentEncoder.encode(harvestLoot)))
            } else {
                let loot = LootTableDocument(pools: [LootTableDocument.Pool(rolls: 1, entries: [LootTableDocument.Entry(type: "item", name: lootName, weight: 1)])])
                entries.append(ZipArchiveEntry(path: "loot_tables/blocks/\(block.id.rawValue).json", data: try BedrockDocumentEncoder.encode(loot)))
            }
        }
        if project.blocks.contains(where: { $0.growthStages != nil }) {
            entries.append(
                ZipArchiveEntry(
                    path: "scripts/craftberry.js",
                    data: Data(Self.cropGrowthScript(project: project).utf8)
                )
            )
        }
        for entity in project.entities.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            let identifier = identifier(for: entity.id, namespace: project.namespace)
            let adultGroupName = "\(entity.id.rawValue)_adult"
            let babyGroupName = "\(entity.id.rawValue)_baby"
            let bossPhaseOneGroupName = "\(entity.id.rawValue)_boss_phase_one"
            let bossPhaseTwoGroupName = "\(entity.id.rawValue)_boss_phase_two"
            let bossPhaseTwoEventName = "\(project.namespace):\(entity.id.rawValue)_boss_phase_two"
            let isHostile = entity.archetype.isHostile
            let wildGroupName = "\(project.namespace):\(entity.id.rawValue)_wild"
            let tamedGroupName = "\(project.namespace):\(entity.id.rawValue)_tamed"
            let tameEventName = "\(project.namespace):\(entity.id.rawValue)_on_tame"
            let lootTablePath = "loot_tables/entities/\(entity.id.rawValue).json"
            let babyGroup = EntityDocument.ComponentGroup(
                isBaby: EntityDocument.EmptyComponent(),
                scale: EntityDocument.Scale(value: 0.5),
                ageable: EntityDocument.Ageable(
                    duration: 1200,
                    feedItems: ["wheat"],
                    growUp: EntityDocument.GrowUp(event: "minecraft:ageable_grow_up", target: "self")
                ),
                experienceReward: nil,
                loot: nil,
                breedable: nil,
                tameable: nil,
                isTamed: nil,
                behaviorFollowOwner: nil
            )
            let adultGroup = EntityDocument.ComponentGroup(
                isBaby: nil,
                scale: EntityDocument.Scale(value: entity.scale),
                ageable: nil,
                experienceReward: EntityDocument.ExperienceReward(onDeath: "query.last_hit_by_player ? Math.Random(1,3) : 0"),
                loot: EntityDocument.Loot(table: lootTablePath),
                breedable: entity.archetype == .passive
                    ? EntityDocument.Breedable(
                        requireTame: false,
                        breedsWith: [identifier: EntityDocument.EmptyComponent()],
                        breedItems: ["wheat"]
                    )
                    : nil,
                tameable: nil,
                isTamed: nil,
                behaviorFollowOwner: nil
            )
            var componentGroups = [adultGroupName: adultGroup]
            var spawnComponentGroups = [adultGroupName]
            var events = [String: EntityDocument.Event]()
            if entity.archetype == .boss {
                // Pinned to Mojang bedrock-samples 1.26.30.5 at
                // 921fafb05c93abeae56c2f2868cd8f942bdbcc0f: entities/armadillo.json
                // shows minecraft:environment_sensor trigger arrays, actor_health filters, and group events; ender_dragon.json
                // uses minecraft:boss; piglin_brute.json pins grouped attack damage; piglin.json
                // and husk.json show component-group movement and scale overrides.
                // Removing phase one makes this threshold transition fire exactly once.
                componentGroups[bossPhaseOneGroupName] = EntityDocument.ComponentGroup(
                    isBaby: nil,
                    scale: nil,
                    ageable: nil,
                    experienceReward: nil,
                    loot: nil,
                    breedable: nil,
                    environmentSensor: EntityDocument.EnvironmentSensor(triggers: [
                        EntityDocument.Trigger(
                            filters: EntityDocument.Filter(
                                test: "actor_health",
                                subject: "self",
                                operator: "<=",
                                value: entity.health / 2
                            ),
                            event: bossPhaseTwoEventName
                        )
                    ])
                )
                componentGroups[bossPhaseTwoGroupName] = EntityDocument.ComponentGroup(
                    isBaby: nil,
                    scale: EntityDocument.Scale(value: 1.25),
                    ageable: nil,
                    experienceReward: nil,
                    loot: nil,
                    breedable: nil,
                    attack: EntityDocument.Attack(damage: 12),
                    movement: EntityDocument.Movement(value: 0.45)
                )
                spawnComponentGroups.append(bossPhaseOneGroupName)
                events[bossPhaseTwoEventName] = EntityDocument.Event(
                    add: EntityDocument.ComponentGroupChange(componentGroups: [bossPhaseTwoGroupName]),
                    remove: EntityDocument.ComponentGroupChange(componentGroups: [bossPhaseOneGroupName])
                )
            }
            // Bedrock wolf sample at Mojang bedrock-samples commit 921fafb0 uses this tame_event,
            // minecraft:is_tamed, and follow_owner shape. Probability 1.0 keeps the supported bone
            // taming route deterministic for the focused in-game acceptance scenario.
            if entity.archetype == .tameable {
                spawnComponentGroups.append(wildGroupName)
                componentGroups[wildGroupName] = EntityDocument.ComponentGroup(
                    isBaby: nil,
                    scale: nil,
                    ageable: nil,
                    experienceReward: nil,
                    loot: nil,
                    breedable: nil,
                    tameable: EntityDocument.Tameable(
                        probability: 1.0,
                        tameItems: "bone",
                        tameEvent: EntityDocument.EventTrigger(event: tameEventName, target: "self")
                    ),
                    isTamed: nil,
                    behaviorFollowOwner: nil
                )
                componentGroups[tamedGroupName] = EntityDocument.ComponentGroup(
                    isBaby: nil,
                    scale: nil,
                    ageable: nil,
                    experienceReward: nil,
                    loot: nil,
                    breedable: nil,
                    tameable: nil,
                    isTamed: EntityDocument.EmptyComponent(),
                    behaviorFollowOwner: EntityDocument.BehaviorFollowOwner(
                        priority: 6,
                        speedMultiplier: 1.0,
                        startDistance: 10,
                        stopDistance: 2
                    )
                )
            }
            // The pinned cow entity has an entity_spawned event that activates its adult group;
            // ageable grow-up and birth events activate/swap the corresponding passive groups.
            events["minecraft:entity_spawned"] = EntityDocument.Event(
                add: EntityDocument.ComponentGroupChange(componentGroups: spawnComponentGroups),
                remove: nil
            )
            if entity.archetype == .passive {
                componentGroups[babyGroupName] = babyGroup
                events["minecraft:entity_born"] = EntityDocument.Event(
                    add: EntityDocument.ComponentGroupChange(componentGroups: [babyGroupName]),
                    remove: nil
                )
                events["minecraft:ageable_grow_up"] = EntityDocument.Event(
                    add: EntityDocument.ComponentGroupChange(componentGroups: [adultGroupName]),
                    remove: EntityDocument.ComponentGroupChange(componentGroups: [babyGroupName])
                )
            }
            if entity.archetype == .tameable {
                events[tameEventName] = EntityDocument.Event(
                    add: EntityDocument.ComponentGroupChange(componentGroups: [tamedGroupName]),
                    remove: EntityDocument.ComponentGroupChange(componentGroups: [wildGroupName])
                )
            }
            let entityDocument = EntityDocument(
                formatVersion: profile.entityFormatVersion,
                entity: EntityDocument.Entity(
                    description: EntityDocument.Description(
                        identifier: identifier,
                        isSpawnable: true,
                        isSummonable: true,
                        spawnCategory: isHostile ? "monster" : "creature"
                    ),
                    componentGroups: componentGroups,
                    events: events,
                    components: EntityDocument.Components(
                        typeFamily: EntityDocument.TypeFamily(family: [entity.id.rawValue, isHostile ? "monster" : "animal", "mob"] + (entity.archetype == .tameable ? ["tameable_companion"] : [])),
                        breathable: EntityDocument.Breathable(totalSupply: 15, suffocateTime: 0),
                        collisionBox: EntityDocument.CollisionBox(width: 0.6, height: 0.8),
                        nameable: EntityDocument.EmptyComponent(),
                        health: EntityDocument.Health(value: entity.health, max: entity.health),
                        movement: EntityDocument.Movement(value: 0.25),
                        physics: EntityDocument.EmptyComponent(),
                        pushableByEntity: EntityDocument.EmptyComponent(),
                        pushableByBlock: EntityDocument.EmptyComponent(),
                        scale: EntityDocument.Scale(value: entity.scale),
                        attack: isHostile ? EntityDocument.Attack(damage: entity.archetype == .boss ? 1 : 3) : nil,
                        behaviorMeleeBoxAttack: isHostile
                            ? EntityDocument.BehaviorMeleeBoxAttack(trackTarget: true, priority: 3)
                            : nil,
                        behaviorNearestAttackableTarget: isHostile
                            ? EntityDocument.BehaviorNearestAttackableTarget(
                                mustSee: true,
                                reselectTargets: true,
                                withinRadius: 25,
                                entityTypes: [
                                    EntityDocument.BehaviorNearestAttackableTarget.EntityType(
                                        filters: .init(anyOf: [
                                            .init(test: "is_family", subject: "other", value: "player")
                                        ]),
                                        maxDist: 35
                                    )
                                ],
                                priority: 2
                            )
                            : nil,
                        jumpStatic: isHostile || entity.archetype == .tameable ? EntityDocument.EmptyComponent() : nil,
                        movementBasic: isHostile || entity.archetype == .tameable ? EntityDocument.EmptyComponent() : nil,
                        navigationWalk: isHostile || entity.archetype == .tameable
                            ? EntityDocument.NavigationWalk(canPassDoors: true, canWalk: true)
                            : nil,
                        boss: entity.archetype == .boss ? EntityDocument.Boss(hudRange: 55, shouldDarkenSky: false) : nil
                    )
                )
            )
            entries.append(ZipArchiveEntry(path: "entities/\(entity.id.rawValue).json", data: try BedrockDocumentEncoder.encode(entityDocument)))
        }
        for rule in project.spawnRules.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            let entity = try require(
                project.entities.first(where: { $0.id == rule.entityID }),
                profile: profile,
                code: "missing_spawn_rule_entity",
                path: "content.spawnRules.\(rule.id.rawValue).entityID",
                message: "Spawn rule references missing entity \(rule.entityID.rawValue)."
            )
            let identifier = identifier(for: entity.id, namespace: project.namespace)
            let spawnDocument = SpawnRuleDocument(
                formatVersion: profile.spawnRuleFormatVersion,
                spawnRules: SpawnRuleDocument.SpawnRules(
                    description: SpawnRuleDocument.Description(identifier: identifier, populationControl: entity.archetype.isHostile ? "monster" : "animal"),
                    conditions: [
                        SpawnRuleDocument.Condition(
                            spawnsOnSurface: SpawnRuleDocument.EmptyComponent(),
                            spawnsUnderground: entity.archetype.isHostile ? SpawnRuleDocument.EmptyComponent() : nil,
                            spawnsOnBlockFilter: entity.archetype.isHostile ? nil : "minecraft:grass_block",
                            brightnessFilter: SpawnRuleDocument.BrightnessFilter(
                                min: entity.archetype.isHostile ? 0 : 7,
                                max: entity.archetype.isHostile ? 7 : 15,
                                adjustForWeather: entity.archetype.isHostile
                            ),
                            difficultyFilter: entity.archetype.isHostile
                                ? SpawnRuleDocument.DifficultyFilter(min: "easy", max: "hard")
                                : nil,
                            weight: SpawnRuleDocument.Weight(default: entity.archetype.isHostile ? 100 : 10),
                            herd: entity.archetype.isHostile ? nil : SpawnRuleDocument.Herd(minSize: 2, maxSize: 4),
                            biomeFilter: entity.archetype.isHostile
                                ? SpawnRuleDocument.BiomeFilter(allOf: [
                                    .init(test: "has_biome_tag", operator: nil, value: "monster"),
                                    .init(test: "has_biome_tag", operator: "!=", value: "sulfur_caves")
                                ])
                                : SpawnRuleDocument.BiomeFilter(test: "has_biome_tag", operator: "==", value: "animal")
                        )
                    ]
                )
            )
            entries.append(ZipArchiveEntry(path: "spawn_rules/\(rule.id.rawValue).json", data: try BedrockDocumentEncoder.encode(spawnDocument)))
        }
        for loot in project.entityLootTables.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            let entity = try require(
                project.entities.first(where: { $0.id == loot.entityID }),
                profile: profile,
                code: "missing_entity_loot_entity",
                path: "content.entityLootTables.\(loot.id.rawValue).entityID",
                message: "Entity loot references missing entity \(loot.entityID.rawValue)."
            )
            let lootItemName: String = {
                switch loot.item {
                case .vanilla(let id): return id
                case .generated(let contentID): return identifier(for: contentID, namespace: project.namespace)
                case .tag(let tag): return tag
                }
            }()
            let lootDocument = LootTableDocument(
                pools: [
                    LootTableDocument.Pool(
                        rolls: 1,
                        entries: [
                            LootTableDocument.Entry(type: "item", name: lootItemName, weight: 1)
                        ]
                    )
                ]
            )
            entries.append(ZipArchiveEntry(path: "loot_tables/entities/\(entity.id.rawValue).json", data: try BedrockDocumentEncoder.encode(lootDocument)))
        }
        for item in project.items.sorted(by: contentOrder) {
            let identifier = identifier(for: item.id, namespace: project.namespace)
            let document = ItemDocument(
                formatVersion: item.traits.armor == nil ? profile.itemFormatVersion : profile.armorItemFormatVersion,
                item: ItemDocument.Item(
                    description: ItemDocument.Description(
                        identifier: identifier,
                        menuCategory: ItemDocument.MenuCategory(
                            category: item.menuCategory.rawValue,
                            group: item.menuGroup
                        )
                    ),
                    components: ItemDocument.Components(
                        displayName: ItemDocument.DisplayName(value: "item.\(identifier).name"),
                        icon: ItemDocument.Icon(textures: ["default": item.id.rawValue]),
                        maximumStackSize: item.traits.maximumStackSize,
                        handEquipped: item.traits.armor == nil ? ItemDocument.HandEquipped(value: item.traits.handEquipped) : nil,
                        damage: item.traits.combat.map { ItemDocument.Damage(value: $0.attackBonus) },
                        durability: item.traits.durability.map {
                            ItemDocument.Durability(
                                maximumDurability: $0.maximum,
                                damageChance: ItemDocument.DamageChance(min: 100, max: 100)
                            )
                        },
                        wearable: item.traits.armor.map {
                            ItemDocument.Wearable(slot: $0.slot.bedrockSlot, protection: $0.protection)
                        },
                        food: try item.traits.food.map {
                            ItemDocument.Food(
                                nutrition: $0.nutrition,
                                saturationModifier: try require(
                                    Double($0.saturationModifier),
                                    profile: profile,
                                    code: "invalid_food_saturation",
                                    path: "content.items.\(item.id.rawValue).traits.food.saturationModifier",
                                    message: "Food saturation modifier \($0.saturationModifier) is not numeric."
                                ),
                                canAlwaysEat: $0.canAlwaysEat ? true : nil
                            )
                        },
                        fuel: item.traits.fuel.map { ItemDocument.Fuel(duration: $0.duration) },
                        enchantable: item.traits.enchantment.map { ItemDocument.Enchantable(slot: "sword", value: $0.value) },
                        entityPlacer: try item.traits.entityPlacer.map { placer in
                            let entity = try require(
                                project.entities.first(where: { $0.id == placer.entityID }),
                                profile: profile,
                                code: "missing_placer_entity",
                                path: "content.items.\(item.id.rawValue).traits.entityPlacer.entityID",
                                message: "Item references missing entity \(placer.entityID.rawValue) for its entity placer."
                            )
                            return ItemDocument.EntityPlacer(entity: self.identifier(for: entity.id, namespace: project.namespace))
                        },
                        blockPlacer: try item.traits.blockPlacer.map { placer in
                            let block = try require(
                                project.blocks.first(where: { $0.id == placer.blockID }),
                                profile: profile,
                                code: "missing_placer_block",
                                path: "content.items.\(item.id.rawValue).traits.blockPlacer.blockID",
                                message: "Item references missing block \(placer.blockID.rawValue) for its block placer."
                            )
                            return ItemDocument.BlockPlacer(
                                block: self.identifier(for: block.id, namespace: project.namespace),
                                useOn: placer.useOn.map { ItemDocument.BlockPlacer.UseOnDescriptor(name: $0) }
                            )
                        },
                        // Food items require a non-zero use_duration; values pinned to vanilla apple.
                        useAnimation: item.traits.food == nil ? nil : ItemDocument.UseAnimation(value: "eat"),
                        useModifiers: item.traits.food == nil ? nil : ItemDocument.UseModifiers(
                            useDuration: 1.6,
                            movementModifier: 0.35
                        ),
                        tags: itemTags(for: item, in: project),
                        // shortcut: soundEvent omitted on profiles without musicRecord support,
                        // when to upgrade: add to supportedItemTraits once sound_event no longer requires Beta APIs.
                        record: item.traits.musicRecord.map { _ in
                            ItemDocument.Record(
                                comparatorSignal: 12,
                                duration: MusicRecordAudioRenderer.duration,
                                soundEvent: profile.supportedItemTraits.contains(.musicRecord)
                                    ? MusicRecordAudioRenderer.soundEventIdentifier(for: item.id)
                                    : nil
                            )
                        }
                    )
                )
            )
            entries.append(
                ZipArchiveEntry(
                    path: "items/\(item.id.rawValue).json",
                    data: try BedrockDocumentEncoder.encode(document)
                )
            )
        }
        for recipe in project.recipes.sorted(by: recipeOrder) {
            let resultIdentifier = try resultIdentifier(
                for: recipe.result.item,
                namespace: project.namespace,
                profile: profile,
                path: "content.recipes.\(recipe.id.rawValue).result"
            )
            var key: [String: ShapedRecipeDocument.Ingredient] = [:]
            for (symbol, reference) in recipe.ingredients {
                key[symbol] = try ingredient(
                    for: reference,
                    namespace: project.namespace,
                    profile: profile,
                    path: "content.recipes.\(recipe.id.rawValue).ingredients.\(symbol)"
                )
            }
            let unlock = try recipe.unlock.enumerated().map { index, reference in
                try ingredient(
                    for: reference,
                    namespace: project.namespace,
                    profile: profile,
                    path: "content.recipes.\(recipe.id.rawValue).unlock.\(index)"
                )
            }
            let document = ShapedRecipeDocument(
                formatVersion: profile.recipeFormatVersion,
                recipe: ShapedRecipeDocument.Recipe(
                    description: ShapedRecipeDocument.Description(
                        identifier: identifier(for: recipe.id, namespace: project.namespace)
                    ),
                    tags: recipe.tags,
                    pattern: recipe.pattern,
                    key: key,
                    result: ShapedRecipeDocument.Result(item: resultIdentifier, count: recipe.result.count),
                    unlock: unlock
                )
            )
            entries.append(
                ZipArchiveEntry(
                    path: "recipes/\(recipe.id.rawValue).json",
                    data: try BedrockDocumentEncoder.encode(document)
                )
            )
        }
        for recipe in project.shapelessRecipes.sorted(by: shapelessRecipeOrder) {
            let resultIdentifier = try resultIdentifier(for: recipe.result.item, namespace: project.namespace, profile: profile, path: "content.recipes.\(recipe.id.rawValue).result")
            let ingredients = try recipe.ingredients.enumerated().map { index, reference in
                try ingredient(for: reference, namespace: project.namespace, profile: profile, path: "content.recipes.\(recipe.id.rawValue).ingredients.\(index)")
            }
            let unlock = try recipe.unlock.enumerated().map { index, reference in
                try ingredient(for: reference, namespace: project.namespace, profile: profile, path: "content.recipes.\(recipe.id.rawValue).unlock.\(index)")
            }
            let document = ShapelessRecipeDocument(formatVersion: profile.recipeFormatVersion, recipe: .init(description: .init(identifier: identifier(for: recipe.id, namespace: project.namespace)), tags: recipe.tags, ingredients: ingredients, result: .init(item: resultIdentifier, count: recipe.result.count), unlock: unlock))
            entries.append(ZipArchiveEntry(path: "recipes/\(recipe.id.rawValue).json", data: try BedrockDocumentEncoder.encode(document)))
        }
        for recipe in project.furnaceRecipes.sorted(by: furnaceRecipeOrder) {
            let resultIdentifier = try resultIdentifier(for: recipe.result.item, namespace: project.namespace, profile: profile, path: "content.recipes.\(recipe.id.rawValue).result")
            let furnaceInput: FurnaceRecipeDocument.InputValue = {
                switch recipe.input {
                case .vanilla(let identifier): return .item(identifier)
                case .generated(let id): return .item(identifier(for: id, namespace: project.namespace))
                case .tag(let identifier): return .tag(identifier)
                }
            }()
            let unlock = try recipe.unlock.enumerated().map { index, reference in
                try ingredient(for: reference, namespace: project.namespace, profile: profile, path: "content.recipes.\(recipe.id.rawValue).unlock.\(index)")
            }
            let document = FurnaceRecipeDocument(
                formatVersion: profile.recipeFormatVersion,
                recipe: FurnaceRecipeDocument.Recipe(
                    description: ShapedRecipeDocument.Description(identifier: identifier(for: recipe.id, namespace: project.namespace)),
                    tags: recipe.tags,
                    input: furnaceInput,
                    output: resultIdentifier,
                    unlock: unlock
                )
            )
            entries.append(ZipArchiveEntry(path: "recipes/\(recipe.id.rawValue).json", data: try BedrockDocumentEncoder.encode(document)))
        }
        for recipe in project.smithingTrimRecipes.sorted(by: smithingTrimRecipeOrder) {
            let document = SmithingTrimRecipeDocument(
                formatVersion: profile.recipeFormatVersion,
                recipe: SmithingTrimRecipeDocument.Recipe(
                    description: ShapedRecipeDocument.Description(identifier: identifier(for: recipe.id, namespace: project.namespace)),
                    tags: recipe.tags,
                    template: smithingIngredient(for: recipe.template, namespace: project.namespace),
                    base: smithingIngredient(for: recipe.base, namespace: project.namespace),
                    addition: smithingIngredient(for: recipe.addition, namespace: project.namespace)
                )
            )
            entries.append(ZipArchiveEntry(path: "recipes/\(recipe.id.rawValue).json", data: try BedrockDocumentEncoder.encode(document)))
        }
        for recipe in project.smithingTransformRecipes.sorted(by: smithingTransformRecipeOrder) {
            let resultIdentifier = try resultIdentifier(for: recipe.result.item, namespace: project.namespace, profile: profile, path: "content.recipes.\(recipe.id.rawValue).result")
            // Preserve the full template/base/addition/result shape from Mojang's pinned transform sample.
            let document = SmithingTransformRecipeDocument(
                formatVersion: profile.recipeFormatVersion,
                recipe: SmithingTransformRecipeDocument.Recipe(
                    description: ShapedRecipeDocument.Description(identifier: identifier(for: recipe.id, namespace: project.namespace)),
                    tags: recipe.tags,
                    template: smithingTransformIngredient(for: recipe.template, namespace: project.namespace),
                    base: smithingTransformIngredient(for: recipe.base, namespace: project.namespace),
                    addition: smithingTransformIngredient(for: recipe.addition, namespace: project.namespace),
                    result: resultIdentifier
                )
            )
            entries.append(ZipArchiveEntry(path: "recipes/\(recipe.id.rawValue).json", data: try BedrockDocumentEncoder.encode(document)))
        }
        for recipe in project.brewingMixRecipes.sorted(by: brewingMixRecipeOrder) {
            let inputString = try brewingString(for: recipe.input, namespace: project.namespace)
            let reagentString = try brewingString(for: recipe.reagent, namespace: project.namespace)
            let outputString = try brewingString(for: recipe.output, namespace: project.namespace)
            let document = BrewingMixRecipeDocument(
                formatVersion: profile.recipeFormatVersion,
                recipe: BrewingMixRecipeDocument.Recipe(
                    description: ShapedRecipeDocument.Description(identifier: identifier(for: recipe.id, namespace: project.namespace)),
                    tags: recipe.tags,
                    input: inputString,
                    reagent: reagentString,
                    output: outputString
                )
            )
            entries.append(ZipArchiveEntry(path: "recipes/\(recipe.id.rawValue).json", data: try BedrockDocumentEncoder.encode(document)))
        }
        for recipe in project.brewingContainerRecipes.sorted(by: brewingContainerRecipeOrder) {
            let inputString = try brewingString(for: recipe.input, namespace: project.namespace)
            let reagentString = try brewingString(for: recipe.reagent, namespace: project.namespace)
            let outputString = try brewingString(for: recipe.output, namespace: project.namespace)
            let document = BrewingContainerRecipeDocument(
                formatVersion: profile.recipeFormatVersion,
                recipe: BrewingContainerRecipeDocument.Recipe(
                    description: ShapedRecipeDocument.Description(identifier: identifier(for: recipe.id, namespace: project.namespace)),
                    tags: recipe.tags,
                    input: inputString,
                    reagent: reagentString,
                    output: outputString
                )
            )
            entries.append(ZipArchiveEntry(path: "recipes/\(recipe.id.rawValue).json", data: try BedrockDocumentEncoder.encode(document)))
        }
        for structure in project.structures.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            let structureIdentifier = identifier(for: structure.id, namespace: project.namespace)
            let blockIdentifier = identifier(for: structure.blockID, namespace: project.namespace)
            let mcData = try MCStructureEncoder.encodeHut(blockIdentifier: blockIdentifier, size: structure.size)
            // The first subfolder under structures/ defines the namespace: a file placed
            // directly in structures/ registers as mystructure:<name>, so namespaced
            // references like craftberry:<name> would fail to resolve (confirmed live).
            entries.append(ZipArchiveEntry(path: "structures/\(project.namespace)/\(structure.id.rawValue).mcstructure", data: mcData))

            let featureIdentifier = "\(structureIdentifier)_feature"
            let featureDocument = StructureTemplateFeatureDocument(
                formatVersion: "1.13.0",
                feature: .init(
                    description: .init(identifier: featureIdentifier),
                    structureName: structureIdentifier,
                    constraints: .init(grounded: .init(), unburied: .init()),
                    adjustmentRadius: 0
                )
            )
            entries.append(ZipArchiveEntry(path: "features/\(structure.id.rawValue)_feature.json", data: try BedrockDocumentEncoder.encode(featureDocument)))

            let ruleIdentifier = "\(structureIdentifier)_rule"
            let ruleDocument = FeatureRuleDocument(
                formatVersion: "1.13.0",
                rules: .init(
                    description: .init(identifier: ruleIdentifier, placesFeature: featureIdentifier),
                    conditions: .init(
                        placementPass: "surface_pass",
                        biomeFilter: [.init(test: "has_biome_tag", operator: "==", value: "plains")]
                    ),
                    distribution: .init(
                        iterations: 1,
                        x: .init(distribution: "uniform", extent: [0, 1]),
                        y: .init(distribution: "uniform", extent: [0, 1]),
                        z: .init(distribution: "uniform", extent: [0, 1])
                    )
                )
            )
            entries.append(ZipArchiveEntry(path: "feature_rules/\(structure.id.rawValue)_rule.json", data: try BedrockDocumentEncoder.encode(ruleDocument)))
        }
        for biome in project.biomes.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            // shortcut: fixed replacement of plains/forest (targets are namespaced biome ids, as in
            // Microsoft's crystal_caverns sample), climate and height; only the surface varies.
            // Widen when a second biome trait ships.
            let document = BiomeDocument(
                formatVersion: "1.26.30",
                biome: .init(
                    description: .init(identifier: identifier(for: biome.id, namespace: project.namespace)),
                    components: .init(
                        climate: .init(downfall: 0.4, snowAccumulation: [0.0, 0.125], temperature: 0.8),
                        overworldHeight: .init(noiseType: "lowlands"),
                        replaceBiomes: .init(replacements: [.init(
                            dimension: "minecraft:overworld",
                            targets: ["minecraft:plains", "minecraft:forest"],
                            amount: 0.5,
                            noiseFrequencyScale: 25
                        )]),
                        surfaceBuilder: .init(builder: .init(
                            type: "minecraft:overworld",
                            seaFloorDepth: 7,
                            seaFloorMaterial: "minecraft:gravel",
                            foundationMaterial: "minecraft:stone",
                            midMaterial: biome.surface.blockIdentifier,
                            topMaterial: biome.surface.blockIdentifier,
                            seaMaterial: "minecraft:water"
                        )),
                        tags: .init(tags: ["animal", "monster", "overworld"])
                    )
                )
            )
            entries.append(ZipArchiveEntry(path: "biomes/\(biome.id.rawValue).biome.json", data: try BedrockDocumentEncoder.encode(document)))
        }
        entries.append(
            ZipArchiveEntry(path: "pack_icon.png", data: PixelArtTextureRenderer.render(primaryVisual, pixelScale: 4))
        )
        return entries
    }

    // Stable Script API pin. Microsoft's 1.26.30 release notes ship @minecraft/server 2.8.0 as the
    // stable module (2.9.0 is beta only). Never emit a beta version or an experimental module.
    static let scriptServerModuleName = "@minecraft/server"
    static let scriptServerModuleVersion = "2.8.0"
    static let scriptEntryPath = "scripts/main.js"

    /// The script module needs its own UUID; derive it from the behavior module UUID so builds stay deterministic.
    static func scriptModuleUUID(for uuids: PackUUIDs) -> UUID {
        var bytes = uuids.behaviorModule.uuid
        bytes.0 ^= 0xFF
        return UUID(uuid: bytes)
    }

    /// The reviewed template. Only validated enum raw values, integers, and generated item
    /// identifiers are interpolated; nothing from the model reaches this string as free text.
    /// A project with no scripted drinks produces exactly the charm script it produced before
    /// drinks existed.
    static func scriptSource(
        mechanic: (mechanic: MechanicDefinition, itemIdentifier: String)?,
        drinks: [(drink: ScriptedDrinkDefinition, itemIdentifier: String)]
    ) -> String {
        var source = "// Generated by Craftberry from a reviewed template (@minecraft/server \(scriptServerModuleVersion)).\n"
        // Drinks need `system.currentTick` for the repeat-use guard; a charm-only script keeps its old import.
        let imports = drinks.isEmpty ? "world" : "system, world"
        source += "import { \(imports) } from \"@minecraft/server\";\n\n"
        var subscriptions: [String] = []
        if let mechanic {
            subscriptions.append(charmSubscription(for: mechanic.mechanic, itemIdentifier: mechanic.itemIdentifier))
        }
        for entry in drinks {
            subscriptions.append(drinkSubscription(for: entry.drink, itemIdentifier: entry.itemIdentifier))
        }
        source += subscriptions.joined(separator: "\n")
        if !drinks.isEmpty {
            source += "\n" + repeatUseGuardFunction + "\n" + consumeSelectedItemFunction
        }
        return source
    }

    private static func charmSubscription(for mechanic: MechanicDefinition, itemIdentifier: String) -> String {
        let guardLine: String
        switch mechanic.condition {
        case .none: guardLine = ""
        case .sneaking: guardLine = "  if (!player.isSneaking) return;\n"
        }
        let action = mechanic.action
        return """
        world.afterEvents.itemUse.subscribe((event) => {
          if (event.itemStack.typeId !== "\(itemIdentifier)") return;
          const player = event.source;
        \(guardLine)  player.addEffect("\(action.effect.rawValue)", \(action.durationSeconds * 20), { amplifier: \(action.amplifier) });
        });

        """
    }

    private static func drinkSubscription(for drink: ScriptedDrinkDefinition, itemIdentifier: String) -> String {
        let action = drink.action
        let effectLine = "  player.addEffect(\"\(action.effect.rawValue)\", \(action.durationSeconds * 20), { amplifier: \(action.amplifier) });"
        switch drink.delivery {
        case .drink:
            return """
            world.afterEvents.itemUse.subscribe((event) => {
              if (event.itemStack.typeId !== "\(itemIdentifier)") return;
              const player = event.source;
              if (isRepeatUse(player, event.itemStack.typeId)) return;
              consumeSelectedItem(player, event.itemStack.typeId);
            \(effectLine)
            });

            """
        case .splash:
            return """
            world.afterEvents.itemUse.subscribe((event) => {
              if (event.itemStack.typeId !== "\(itemIdentifier)") return;
              const player = event.source;
              if (isRepeatUse(player, event.itemStack.typeId)) return;
              consumeSelectedItem(player, event.itemStack.typeId);
              player.dimension.spawnParticle("minecraft:splash_spell_emitter", player.location);
            \(effectLine)
              // Query the mob family directly and measure the radius here. The location/maxDistance
              // query plus per-entity matches was harder to diagnose on device; this native family
              // query was verified against the near chicken and the far chicken in run 47743639579.
              const splashRadius = \(drink.splashRadius);
              for (const entity of player.dimension.getEntities({ families: ["mob"] })) {
                if (entity.id === player.id) continue;
                const dx = entity.location.x - player.location.x;
                const dy = entity.location.y - player.location.y;
                const dz = entity.location.z - player.location.z;
                if (dx * dx + dy * dy + dz * dz > splashRadius * splashRadius) continue;
                try {
                  entity.addEffect("\(action.effect.rawValue)", \(action.durationSeconds * 20), { amplifier: \(action.amplifier) });
                } catch (error) {
                  console.warn("Craftberry splash skipped " + entity.typeId + ": " + error);
                }
              }
            });

            """
        }
    }

    /// One continuous use is one drink. Holding use on an item with no use time repeats
    /// `itemUse` every few ticks (run 47418850529 burned a stack of two in one 2-second hold),
    /// so a use within the window of the previous one only extends the window and is ignored.
    private static let repeatUseGuardFunction = """
    const repeatUseWindowTicks = 20;
    const lastUseTicks = new Map();
    function isRepeatUse(player, itemIdentifier) {
      const key = player.id + "|" + itemIdentifier;
      const last = lastUseTicks.get(key);
      lastUseTicks.set(key, system.currentTick);
      return last !== undefined && system.currentTick - last <= repeatUseWindowTicks;
    }

    """

    /// Removes one item from the player's selected hotbar slot, clearing the slot at one.
    private static let consumeSelectedItemFunction = """
    function consumeSelectedItem(player, itemIdentifier) {
      const inventory = player.getComponent("minecraft:inventory");
      const stack = inventory && inventory.container.getItem(player.selectedSlotIndex);
      if (!stack || stack.typeId !== itemIdentifier) return;
      if (stack.amount > 1) {
        stack.amount -= 1;
        inventory.container.setItem(player.selectedSlotIndex, stack);
      } else {
        inventory.container.setItem(player.selectedSlotIndex, undefined);
      }
    }

    """

    private func resourcePackEntries(
        project: AddOnProject,
        profile: BedrockContentProfile
    ) throws -> [ZipArchiveEntry] {
        let version = project.buildVersion.components
        let resourcePackDisplayName = "\(project.displayName) Resources"
        let cropTextureAliases = cropStageTextureAliases(for: project)
        let manifest = ManifestDocument(
            formatVersion: profile.manifestFormatVersion,
            header: ManifestDocument.Header(
                name: resourcePackDisplayName,
                description: "Generated by Craftberry",
                uuid: project.packUUIDs.resourceHeader.uuidString.lowercased(),
                version: version,
                minimumEngineVersion: profile.minimumEngineVersion.components
            ),
            modules: [ManifestDocument.Module(
                type: "resources",
                uuid: project.packUUIDs.resourceModule.uuidString.lowercased(),
                version: version
            )],
            dependencies: nil
        )
        var textureData: [String: ItemTextureDocument.Texture] = [:]
        var entries = [
            ZipArchiveEntry(path: "manifest.json", data: try BedrockDocumentEncoder.encode(manifest))
        ]
        var localizationLines: [String] = []
        for item in project.items.sorted(by: contentOrder) {
            let visual = try require(
                project.visualResources.first(where: { $0.id == item.visualResourceID }),
                profile: profile,
                code: "missing_visual_resource",
                path: "content.items.\(item.id.rawValue).visualResourceID",
                message: "Item \(item.id.rawValue) references a missing visual resource."
            )
            textureData[item.id.rawValue] = ItemTextureDocument.Texture(
                textures: "textures/items/\(item.id.rawValue)"
            )
            entries.append(
                ZipArchiveEntry(
                    path: "textures/items/\(item.id.rawValue).png",
                    data: PixelArtTextureRenderer.render(visual)
                )
            )
            localizationLines.append(
                "item.\(identifier(for: item.id, namespace: project.namespace)).name=\(item.displayName)"
            )
            if let armor = item.traits.armor {
                let attachable = AttachableDocument(
                    formatVersion: "1.8.0",
                    attachable: AttachableDocument.Attachable(
                        description: AttachableDocument.Description(
                            identifier: identifier(for: item.id, namespace: project.namespace),
                            materials: ["default": "armor", "enchanted": "armor_enchanted"],
                            textures: [
                                "default": "textures/models/armor/\(armor.layerResourceID.rawValue)",
                                "enchanted": "textures/misc/enchanted_actor_glint"
                            ],
                            geometry: ["default": armor.slot.geometry],
                            scripts: AttachableDocument.Scripts(parentSetup: "\(armor.slot.layerVariable) = 0.0;"),
                            renderControllers: ["controller.render.armor"]
                        )
                    )
                )
                entries.append(
                    ZipArchiveEntry(
                        path: "attachables/\(item.id.rawValue).json",
                        data: try BedrockDocumentEncoder.encode(attachable)
                    )
                )
            }
        }
        let musicRecords = project.items.filter { $0.traits.musicRecord != nil }
        if !musicRecords.isEmpty && profile.supportedItemTraits.contains(.musicRecord) {
            var soundDefinitions: [String: SoundDefinitionsDocument.SoundDefinition] = [:]
            for item in musicRecords.sorted(by: contentOrder) {
                let record = try require(
                    item.traits.musicRecord,
                    profile: profile,
                    code: "missing_music_record_style",
                    path: "content.items.\(item.id.rawValue).traits.musicRecord",
                    message: "Music record \(item.id.rawValue) is missing its track style."
                )
                let track = MusicRecordAudioRenderer.trackIdentifier(for: item.id)
                let soundEvent = MusicRecordAudioRenderer.soundEventIdentifier(for: item.id)
                soundDefinitions[soundEvent] = SoundDefinitionsDocument.SoundDefinition(
                    category: "record",
                    maxDistance: 64,
                    sounds: [SoundDefinitionsDocument.Sound(
                        name: "sounds/music/craftberry/\(track)",
                        stream: true,
                        volume: 0.5
                    )]
                )
                entries.append(ZipArchiveEntry(
                    path: "sounds/music/craftberry/\(track).wav",
                    data: MusicRecordAudioRenderer.render(style: record.style)
                ))
            }
            let definitions = SoundDefinitionsDocument(formatVersion: "1.20.20", soundDefinitions: soundDefinitions)
            entries.append(ZipArchiveEntry(
                path: "sounds/sound_definitions.json",
                data: try BedrockDocumentEncoder.encode(definitions)
            ))
        }
        for layer in project.visualResources.filter({ $0.kind == .armorLayerOne || $0.kind == .armorLayerTwo }).sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            entries.append(
                ZipArchiveEntry(
                    path: "textures/models/armor/\(layer.id.rawValue).png",
                    data: PixelArtTextureRenderer.render(layer)
                )
            )
        }
        // Block terrain tiles (16×16) — distinct from the 32×32 block-item sprites emitted above.
        for block in project.blocks.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            let stageResources = terrainResourceIDs(for: block)
            for terrainID in stageResources {
                guard let terrain = project.visualResources.first(where: { $0.id == terrainID }) else { continue }
                entries.append(
                    ZipArchiveEntry(
                        path: "textures/blocks/\(terrainID.rawValue).png",
                        data: PixelArtTextureRenderer.render(terrain)
                    )
                )
            }
        }
        if !project.blocks.isEmpty {
            var terrainData: [String: TerrainTextureDocument.Texture] = [:]
            for block in project.blocks.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
                let stageResources = terrainResourceIDs(for: block)
                if block.growthStages != nil {
                    let aliases = cropTextureAliases[block.id] ?? []
                    for (stage, terrainID) in stageResources.enumerated() {
                        terrainData[aliases[stage]] = TerrainTextureDocument.Texture(textures: "textures/blocks/\(terrainID.rawValue)")
                    }
                    terrainData[block.id.rawValue] = TerrainTextureDocument.Texture(textures: "textures/blocks/\(stageResources[0].rawValue)")
                } else {
                    terrainData[block.id.rawValue] = TerrainTextureDocument.Texture(textures: "textures/blocks/\(block.terrainResourceID.rawValue)")
                }
            }
            let terrainTexture = TerrainTextureDocument(
                resourcePackName: resourcePackDisplayName,
                textureName: "atlas.terrain",
                padding: 8,
                numMipLevels: 4,
                textureData: terrainData
            )
            entries.append(ZipArchiveEntry(path: "textures/terrain_texture.json", data: try BedrockDocumentEncoder.encode(terrainTexture)))
            var blockEntries: [String: BlocksDocument.Entry] = [:]
            for block in project.blocks.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
                let identifier = identifier(for: block.id, namespace: project.namespace)
                blockEntries[identifier] = BlocksDocument.Entry(textures: block.id.rawValue, sound: "stone")
            }
            let blocksDocument = BlocksDocument(entries: blockEntries)
            entries.append(ZipArchiveEntry(path: "blocks.json", data: try BedrockDocumentEncoder.encode(blocksDocument)))
        }
        var effectSoundDefinitions: [String: SoundDefinitionsDocument.SoundDefinition] = [:]
        for entity in project.entities.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            let identifier = identifier(for: entity.id, namespace: project.namespace)
            let spawnEggTextureName = entity.spawnEggResourceID.rawValue
            let controllerID = "controller.render.\(entity.id.rawValue)"
            let clientEntity = ClientEntityDocument(
                formatVersion: profile.clientEntityFormatVersion,
                clientEntity: ClientEntityDocument.ClientEntity(
                    description: ClientEntityDocument.Description(
                        identifier: identifier,
                        materials: ["default": "entity_alphatest"],
                        textures: ["default": "textures/entity/\(entity.id.rawValue)"],
                        geometry: ["default": "geometry.pig"],
                        renderControllers: [controllerID],
                        spawnEgg: ClientEntityDocument.SpawnEgg(texture: spawnEggTextureName),
                        animations: entity.effect.map { _ in ["spawn_effect": EntityEffectAssets.animationIdentifier(for: entity.id)] },
                        scripts: entity.effect.map { _ in ClientEntityDocument.Scripts(animate: ["spawn_effect"]) },
                        particleEffects: entity.effect.map { _ in ["spawn_burst": EntityEffectAssets.particleIdentifier(for: entity.id, namespace: project.namespace)] },
                        soundEffects: entity.effect.map { _ in ["spawn_sound": EntityEffectAssets.soundEvent(for: entity.id)] }
                    )
                )
            )
            entries.append(
                ZipArchiveEntry(
                    path: "entity/\(entity.id.rawValue).entity.json",
                    data: try BedrockDocumentEncoder.encode(clientEntity)
                )
            )
            let renderController = RenderControllerDocument(
                formatVersion: "1.8.0",
                renderControllers: [controllerID: RenderControllerDocument.RenderController(
                    geometry: "Geometry.default",
                    materials: [["*": "Material.default"]],
                    textures: ["Texture.default"]
                )]
            )
            entries.append(
                ZipArchiveEntry(
                    path: "render_controllers/\(entity.id.rawValue).render_controllers.json",
                    data: try BedrockDocumentEncoder.encode(renderController)
                )
            )
            let bodyTexture = try require(
                project.visualResources.first { $0.id == entity.textureResourceID },
                profile: profile,
                code: "missing_entity_texture_resource",
                path: "content.entities.\(entity.id.rawValue).textureResourceID",
                message: "Entity references missing body texture visual resource \(entity.textureResourceID.rawValue)."
            )
            entries.append(
                ZipArchiveEntry(
                    path: "textures/entity/\(entity.id.rawValue).png",
                    data: PixelArtTextureRenderer.render(bodyTexture)
                )
            )
            if let effect = entity.effect {
                // Custom resource-pack sound events and particles need no experiments; only the
                // `minecraft:record` item component's sound_event needs Beta APIs (see music records).
                entries.append(ZipArchiveEntry(
                    path: "particles/\(entity.id.rawValue).particle.json",
                    data: try BedrockDocumentEncoder.encode(EntityEffectAssets.particleDocument(for: entity.id, namespace: project.namespace, style: effect.particle))
                ))
                entries.append(ZipArchiveEntry(
                    path: "\(EntityEffectAssets.particleTexturePath(for: entity.id)).png",
                    data: EntityEffectAssets.renderParticleTexture(color: bodyTexture.color)
                ))
                entries.append(ZipArchiveEntry(
                    path: "animations/\(entity.id.rawValue).animation.json",
                    data: try BedrockDocumentEncoder.encode(EffectAnimationDocument(
                        formatVersion: "1.8.0",
                        animations: [EntityEffectAssets.animationIdentifier(for: entity.id): EffectAnimationDocument.Animation(
                            loop: false,
                            animationLength: 1,
                            particleEffects: ["0.0": EffectAnimationDocument.Keyframe(effect: "spawn_burst")],
                            soundEffects: ["0.0": EffectAnimationDocument.Keyframe(effect: "spawn_sound")]
                        )]
                    ))
                ))
                entries.append(ZipArchiveEntry(
                    path: "\(EntityEffectAssets.soundPath(for: entity.id)).wav",
                    data: EntityEffectAssets.renderSound(effect.sound)
                ))
                effectSoundDefinitions[EntityEffectAssets.soundEvent(for: entity.id)] = SoundDefinitionsDocument.SoundDefinition(
                    category: "neutral",
                    maxDistance: 32,
                    sounds: [SoundDefinitionsDocument.Sound(name: EntityEffectAssets.soundPath(for: entity.id), stream: false, volume: 1)]
                )
            }
            localizationLines.append("entity.\(identifier).name=\(entity.displayName)")
            localizationLines.append("item.spawn_egg.entity.\(identifier).name=\(entity.displayName) Spawn Egg")
        }
        if !effectSoundDefinitions.isEmpty {
            // shortcut: shares sounds/sound_definitions.json with music records; merge the two if
            // music records ever return to the stable profile.
            entries.append(ZipArchiveEntry(
                path: "sounds/sound_definitions.json",
                data: try BedrockDocumentEncoder.encode(SoundDefinitionsDocument(formatVersion: "1.20.20", soundDefinitions: effectSoundDefinitions))
            ))
        }
        let textureMap = ItemTextureDocument(
            resourcePackName: resourcePackDisplayName,
            textureData: textureData
        )
        entries.append(
            ZipArchiveEntry(
                path: "textures/item_texture.json",
                data: try BedrockDocumentEncoder.encode(textureMap)
            )
        )
        entries.append(
            ZipArchiveEntry(path: "texts/languages.json", data: try BedrockDocumentEncoder.encode(["en_US"]))
        )
        entries.append(
            ZipArchiveEntry(
                path: "texts/en_US.lang",
                data: Data((localizationLines.joined(separator: "\n") + "\n").utf8)
            )
        )
        entries.append(
            ZipArchiveEntry(
                path: "pack_icon.png",
                data: PixelArtTextureRenderer.render(try primaryVisualResource(project: project, profile: profile), pixelScale: 4)
            )
        )
        return entries
    }

    private func primaryVisualResource(
        project: AddOnProject,
        profile: BedrockContentProfile
    ) throws -> VisualResource {
        let item = try require(
            project.items.sorted(by: contentOrder).first,
            profile: profile,
            code: "missing_required_content",
            path: "content.items",
            message: "An add-on project must contain at least one item."
        )
        return try require(
            project.visualResources.first(where: { $0.id == item.visualResourceID }),
            profile: profile,
            code: "missing_visual_resource",
            path: "content.items.\(item.id.rawValue).visualResourceID",
            message: "Item \(item.id.rawValue) references a missing visual resource."
        )
    }

    private func ingredient(
        for reference: ContentReference,
        namespace: String,
        profile: BedrockContentProfile,
        path: String
    ) throws -> ShapedRecipeDocument.Ingredient {
        switch reference {
        case .vanilla(let identifier):
            return ShapedRecipeDocument.Ingredient(item: identifier)
        case .tag(let identifier):
            return ShapedRecipeDocument.Ingredient(tag: identifier)
        case .generated(let id):
            return ShapedRecipeDocument.Ingredient(item: self.identifier(for: id, namespace: namespace))
        }
    }

    private func resultIdentifier(
        for reference: ContentReference,
        namespace: String,
        profile: BedrockContentProfile,
        path: String
    ) throws -> String {
        switch reference {
        case .vanilla(let identifier): identifier
        case .generated(let id): self.identifier(for: id, namespace: namespace)
        case .tag:
            throw BedrockCompilationError.invalidProject(
                CompilationReport(
                    profileID: profile.id,
                    issues: [CompilationIssue(
                        severity: .error,
                        code: "tag_result_unsupported",
                        path: path,
                        message: "A recipe result cannot be a tag."
                    )]
                )
            )
        }
    }

    private func identifier(for id: ContentID, namespace: String) -> String {
        "\(namespace):\(id.rawValue)"
    }

    private func require<T>(
        _ value: T?,
        profile: BedrockContentProfile,
        code: String,
        path: String,
        message: String
    ) throws -> T {
        guard let value else {
            throw BedrockCompilationError.invalidProject(
                CompilationReport(
                    profileID: profile.id,
                    issues: [CompilationIssue(severity: .error, code: code, path: path, message: message)]
                )
            )
        }
        return value
    }

    /// Bedrock's smithing table filters each cell to items that carry the matching vanilla tag,
    /// and an untagged generated item is refused by the cell and returned to the hotbar. Run
    /// 46822739846 offered an untagged generated base blade and the base cell stayed empty; run
    /// 46832237195 passed once the item carried minecraft:transformable_items. The trim material
    /// cell is different: run 46973433432 added minecraft:trim_materials to the generated ingot
    /// and the Content Log still said the ingredient "should be a valid trim material, but
    /// isn't". The tag also made vanilla's smithing_armor_trim recipe enumerate the ingot and
    /// fail at load. That cell accepts only Bedrock's fixed list of vanilla trim materials, so
    /// the validator rejects a generated trim addition and only a transform base takes a tag.
    private func itemTags(for item: ItemDefinition, in project: AddOnProject) -> ItemDocument.Tags? {
        var tags: [String] = []
        if item.traits.armor != nil { tags.append("minecraft:is_armor") }
        if project.smithingTransformRecipes.contains(where: { $0.base == .generated(item.id) }) {
            tags.append("minecraft:transformable_items")
        }
        return tags.isEmpty ? nil : ItemDocument.Tags(tags: tags)
    }

    private func contentOrder(_ lhs: ItemDefinition, _ rhs: ItemDefinition) -> Bool {
        lhs.id.rawValue < rhs.id.rawValue
    }

    private func recipeOrder(_ lhs: ShapedRecipeDefinition, _ rhs: ShapedRecipeDefinition) -> Bool {
        lhs.id.rawValue < rhs.id.rawValue
    }

    private func shapelessRecipeOrder(_ lhs: ShapelessRecipeDefinition, _ rhs: ShapelessRecipeDefinition) -> Bool {
        lhs.id.rawValue < rhs.id.rawValue
    }

    private func brewingMixRecipeOrder(_ lhs: BrewingMixRecipeDefinition, _ rhs: BrewingMixRecipeDefinition) -> Bool {
        lhs.id.rawValue < rhs.id.rawValue
    }

    private func brewingContainerRecipeOrder(_ lhs: BrewingContainerRecipeDefinition, _ rhs: BrewingContainerRecipeDefinition) -> Bool {
        lhs.id.rawValue < rhs.id.rawValue
    }

    private func furnaceRecipeOrder(_ lhs: FurnaceRecipeDefinition, _ rhs: FurnaceRecipeDefinition) -> Bool {
        lhs.id.rawValue < rhs.id.rawValue
    }

    private func smithingTrimRecipeOrder(_ lhs: SmithingTrimRecipeDefinition, _ rhs: SmithingTrimRecipeDefinition) -> Bool {
        lhs.id.rawValue < rhs.id.rawValue
    }

    private func smithingTransformRecipeOrder(_ lhs: SmithingTransformRecipeDefinition, _ rhs: SmithingTransformRecipeDefinition) -> Bool {
        lhs.id.rawValue < rhs.id.rawValue
    }

    private func brewingString(for reference: ContentReference, namespace: String) throws -> String {
        switch reference {
        case .vanilla(let identifier): return identifier
        case .generated(let id): return identifier(for: id, namespace: namespace)
        case .tag(let identifier): return identifier
        }
    }

    private func smithingIngredient(for reference: ContentReference, namespace: String) -> SmithingTrimRecipeDocument.IngredientValue {
        switch reference {
        case .vanilla(let identifier): .item(identifier)
        case .generated(let id): .item(identifier(for: id, namespace: namespace))
        case .tag(let identifier): .tag(identifier)
        }
    }

    private func smithingTransformIngredient(for reference: ContentReference, namespace: String) -> SmithingTransformRecipeDocument.IngredientValue {
        switch reference {
        case .vanilla(let identifier): .item(identifier)
        case .generated(let id): .item(identifier(for: id, namespace: namespace))
        case .tag(let identifier): .tag(identifier)
        }
    }

    private struct CropRuntimeIdentifiers {
        let growthStateKey: String

        init(namespace: String) {
            // A block state name is resolved by Molang, commands and the script from the block's own
            // definition, so it needs no per-block path and stays short like vanilla's `growth`.
            growthStateKey = "\(namespace):growth"
        }
    }

    private enum CropLootTable: String {
        case seeds
        case harvest
    }

    private func cropLootPath(blockID: ContentID, table: CropLootTable) -> String {
        "loot_tables/crops/\(blockID.rawValue)/\(table.rawValue).json"
    }

    private func terrainResourceIDs(for block: BlockDefinition) -> [ContentID] {
        guard block.growthStages != nil else { return [block.terrainResourceID] }
        return block.growthStageResourceIDs ?? [block.terrainResourceID]
    }

    private func cropStageTextureAliases(for project: AddOnProject) -> [ContentID: [String]] {
        let blockAliases = Set(project.blocks.map { $0.id.rawValue })
        var allocatedAliases = blockAliases
        var result: [ContentID: [String]] = [:]
        for block in project.blocks.filter({ $0.growthStages != nil }).sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            guard let stageCount = block.growthStages else { continue }
            let aliases = (0..<stageCount).map { stage -> String in
                let base = "cropstage_\(block.id.rawValue)_\(stage)"
                var candidate = base
                var suffix = 1
                while allocatedAliases.contains(candidate) {
                    candidate = "\(base)_\(suffix)"
                    suffix += 1
                }
                allocatedAliases.insert(candidate)
                return candidate
            }
            result[block.id] = aliases
        }
        return result
    }

    /// Advances every crop's growth state on a timer.
    ///
    /// This replaces a block custom component: the game rejected the crop block document with no
    /// reason line while the block declared one, in both the pre-1.21.90 array form and the
    /// direct-key form (runs 46580983994, 46586446749). A timer using only stable `@minecraft/server`
    /// 2.8.0 calls needs nothing the game has to resolve through the component registry.
    ///
    /// `system.runInterval` at 20 ticks is the interval: the stable module has no block tick that is
    /// not a custom component, and one second is short enough for a visible stage change and long
    /// enough that a 13x13x7 scan per player stays cheap. Stages advance every other run, so a crop
    /// matures in 14 seconds.
    private static func cropGrowthScript(project: AddOnProject) -> String {
        let crops = project.blocks
            .filter { $0.growthStages != nil }
            .sorted(by: { $0.id.rawValue < $1.id.rawValue })
            .map { block in "  \"\(project.namespace):\(block.id.rawValue)\": \(block.growthStages ?? 1)," }
            .joined(separator: "\n")
        let stateKey = CropRuntimeIdentifiers(namespace: project.namespace).growthStateKey
        return """
        import { system, world } from "@minecraft/server";

        // Growth runs here, not in a block component: the game rejected the crop block document while
        // the block declared one, so the block carries only states and permutations and this timer
        // advances them. shortcut: a crop advances only while a player is within SCAN_RADIUS, which
        // keeps the scan inside loaded chunks; move to a block tick if one ever ships without a
        // component registry entry.
        const GROWTH_STATE = "\(stateKey)";
        const CROPS = {
        \(crops)
        };
        const SCAN_RADIUS = 6;
        const SCAN_HEIGHT = 3;
        const TICKS_PER_RUN = 20;
        const RUNS_PER_STAGE = 2;
        let runCount = 0;

        function advanceGrowth(block, stageCount) {
          const stage = block.permutation.getState(GROWTH_STATE);
          if (typeof stage !== "number" || stage >= stageCount - 1) {
            return;
          }
          block.setPermutation(block.permutation.withState(GROWTH_STATE, stage + 1));
        }

        system.runInterval(() => {
          runCount += 1;
          // shortcut: one stage every two seconds, deterministic so a device run cannot flake on
          // chance; replace with a random tick if the crop ever ships to players.
          if (runCount % RUNS_PER_STAGE !== 0) {
            return;
          }
          for (const player of world.getAllPlayers()) {
            const dimension = player.dimension;
            const origin = player.location;
            const centerX = Math.floor(origin.x);
            const centerY = Math.floor(origin.y);
            const centerZ = Math.floor(origin.z);
            for (let dx = -SCAN_RADIUS; dx <= SCAN_RADIUS; dx++) {
              for (let dz = -SCAN_RADIUS; dz <= SCAN_RADIUS; dz++) {
                for (let dy = -SCAN_HEIGHT; dy <= SCAN_HEIGHT; dy++) {
                  let block;
                  try {
                    block = dimension.getBlock({ x: centerX + dx, y: centerY + dy, z: centerZ + dz });
                  } catch {
                    continue;
                  }
                  if (block === undefined) {
                    continue;
                  }
                  const stageCount = CROPS[block.typeId];
                  if (stageCount === undefined) {
                    continue;
                  }
                  advanceGrowth(block, stageCount);
                }
              }
            }
          }
        }, TICKS_PER_RUN);
        """
    }
}

public enum BedrockWorldGameMode: String, CaseIterable, Codable, Sendable {
    case creative
    case survival

    var levelDatValue: Int32 {
        switch self {
        case .creative: 1
        case .survival: 0
        }
    }
}

public struct BedrockWorldArtifact: Sendable {
    public let url: URL
    public let identifier: BedrockIdentifier
    public let fileName: String
    public let gameMode: BedrockWorldGameMode
    public let projectSidecarURL: URL

    public init(
        url: URL,
        identifier: BedrockIdentifier,
        fileName: String,
        gameMode: BedrockWorldGameMode,
        projectSidecarURL: URL
    ) {
        self.url = url
        self.identifier = identifier
        self.fileName = fileName
        self.gameMode = gameMode
        self.projectSidecarURL = projectSidecarURL
    }
}

public struct BedrockWorldCompilationResult: Sendable {
    public let artifact: BedrockWorldArtifact
    public let report: CompilationReport

    public init(artifact: BedrockWorldArtifact, report: CompilationReport) {
        self.artifact = artifact
        self.report = report
    }
}

public protocol AddOnWorldExporting: Sendable {
    func compileWorld(
        project: AddOnProject,
        addOn: BedrockCompilationResult,
        gameMode: BedrockWorldGameMode,
        outputDirectory: URL
    ) throws -> BedrockWorldCompilationResult
}

public enum BedrockWorldCompilationError: LocalizedError {
    case missingPack(String)
    case malformedPackManifest(String)
    case levelTextTooLong(field: String, bytes: Int)

    public var errorDescription: String? {
        switch self {
        case .missingPack(let name): "The compiled add-on is missing its \(name) pack."
        case .malformedPackManifest(let name): "The compiled \(name) pack manifest is invalid."
        case .levelTextTooLong(let field, let bytes):
            "The world's \(field) is \(bytes) bytes long. Bedrock stores it in a 16-bit length field, so it must be \(UInt16.max) bytes or fewer."
        }
    }
}

public final class BedrockWorldExporter: AddOnWorldExporting, Sendable {
    private let templateEntries: [ZipArchiveEntry]

    public init(templateEntries: [ZipArchiveEntry]? = nil) {
        self.templateEntries = templateEntries ?? Self.loadBundledTemplateEntries()
    }

    public func compileWorld(
        project: AddOnProject,
        addOn: BedrockCompilationResult,
        gameMode: BedrockWorldGameMode,
        outputDirectory: URL
    ) throws -> BedrockWorldCompilationResult {
        try SidecarBuildAccessCoordinator.shared.withExclusiveAccess {
            try compileWorldUnderLock(project: project, addOn: addOn, gameMode: gameMode, outputDirectory: outputDirectory)
        }
    }

    private func compileWorldUnderLock(
        project: AddOnProject,
        addOn: BedrockCompilationResult,
        gameMode: BedrockWorldGameMode,
        outputDirectory: URL
    ) throws -> BedrockWorldCompilationResult {
        let outerArchive = try ZipArchiveReader.readEntries(at: addOn.artifact.url)
        let behaviorArchive = try requirePack(named: "behavior", in: outerArchive)
        let resourceArchive = try requirePack(named: "resource", in: outerArchive)
        let behavior = try unpack(behaviorArchive)
        let resource = try unpack(resourceArchive)
        let behaviorManifest = try manifest(from: behavior, name: "behavior")
        let resourceManifest = try manifest(from: resource, name: "resource")

        let worldName = "\(project.displayName) (\(gameMode.rawValue.capitalized))"
        let templateLevelData = templateEntries.first { $0.path == "level.dat" }?.data
        let levelData: Data
        if let templateLevelData {
            levelData = try patchLevelDat(templateLevelData, worldName: worldName, gameMode: gameMode)
        } else {
            levelData = try makeLevelDat(
                project: project,
                profileVersion: addOn.report.profileID,
                gameMode: gameMode,
                worldName: worldName
            )
        }
        var worldEntries = [
            ZipArchiveEntry(path: "level.dat", data: levelData),
            ZipArchiveEntry(path: "levelname.txt", data: Data(worldName.utf8)),
            ZipArchiveEntry(path: "world_behavior_packs.json", data: try packReferencesJSON(manifest: behaviorManifest)),
            ZipArchiveEntry(path: "world_resource_packs.json", data: try packReferencesJSON(manifest: resourceManifest))
        ]
        if let levelDataOld = templateEntries.first(where: { $0.path == "level.dat_old" })?.data {
            worldEntries.append(ZipArchiveEntry(
                path: "level.dat_old",
                data: try patchLevelDat(levelDataOld, worldName: worldName, gameMode: gameMode)
            ))
        }
        worldEntries += templateEntries.filter { $0.path == "world_icon.jpeg" || $0.path.hasPrefix("db/") }
        worldEntries += behavior.map { ZipArchiveEntry(path: "behavior_packs/\(packDirectoryName(for: behaviorArchive.path))/\($0.path)", data: $0.data) }
            + resource.map { ZipArchiveEntry(path: "resource_packs/\(packDirectoryName(for: resourceArchive.path))/\($0.path)", data: $0.data) }
        if !worldEntries.contains(where: { $0.path == "db/CURRENT" }) {
            worldEntries += makeDatabaseEntries()
        }

        let archiveData = try ZipArchiveWriter.archive(entries: worldEntries)
        let version = project.buildVersion.components.map(String.init).joined(separator: ".")
        let worldDirectory = outputDirectory
            .appending(path: project.id.uuidString.lowercased(), directoryHint: .isDirectory)
            .appending(path: "builds/\(version)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: worldDirectory, withIntermediateDirectories: true)
        let addOnBaseName = URL(fileURLWithPath: addOn.artifact.fileName)
            .deletingPathExtension()
            .lastPathComponent
        let worldURL = worldDirectory.appending(path: "\(addOnBaseName)_\(gameMode.rawValue).mcworld")
        try archiveData.write(to: worldURL, options: .atomic)

        return BedrockWorldCompilationResult(
            artifact: BedrockWorldArtifact(
                url: worldURL,
                identifier: addOn.artifact.identifier,
                fileName: worldURL.lastPathComponent,
                gameMode: gameMode,
                projectSidecarURL: addOn.artifact.projectSidecarURL
            ),
            report: CompilationReport(
                profileID: addOn.report.profileID,
                issues: addOn.report.issues,
                emittedFiles: addOn.report.emittedFiles + worldEntries.map(\.path).sorted()
            )
        )
    }

    private func requirePack(named kind: String, in archive: [ZipArchiveEntry]) throws -> ZipArchiveEntry {
        let suffix = kind == "resource" ? "_resources.mcpack" : "_behavior.mcpack"
        guard let pack = archive.first(where: { $0.path.hasSuffix(suffix) }) else {
            throw BedrockWorldCompilationError.missingPack(kind)
        }
        return pack
    }

    private func unpack(_ archive: ZipArchiveEntry) throws -> [ZipArchiveEntry] {
        try ZipArchiveReader.readEntries(data: archive.data)
    }

    private func manifest(from entries: [ZipArchiveEntry], name: String) throws -> PackManifest {
        guard let manifestEntry = entries.first(where: { $0.path == "manifest.json" }),
              let object = try JSONSerialization.jsonObject(with: manifestEntry.data) as? [String: Any],
              let header = object["header"] as? [String: Any],
              let uuid = header["uuid"] as? String
        else {
            throw BedrockWorldCompilationError.malformedPackManifest(name)
        }
        let version: [Int]?
        if let values = header["version"] as? [Int] {
            version = values
        } else if let values = header["version"] as? [NSNumber] {
            version = values.map { $0.intValue }
        } else {
            version = nil
        }
        guard let version else {
            throw BedrockWorldCompilationError.malformedPackManifest(name)
        }
        return PackManifest(uuid: uuid, version: version)
    }

    private func packReferencesJSON(manifest: PackManifest) throws -> Data {
        try JSONSerialization.data(withJSONObject: [["pack_id": manifest.uuid, "version": manifest.version]], options: [.sortedKeys])
    }

    private func packDirectoryName(for packPath: String) -> String {
        String(packPath.dropLast(".mcpack".count))
    }

    private static func loadBundledTemplateEntries() -> [ZipArchiveEntry] {
        guard let root = Bundle.main.url(forResource: "BedrockWorldTemplate", withExtension: nil),
              let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        return enumerator.compactMap { item in
            guard let url = item as? URL, !url.hasDirectoryPath,
                  let data = try? Data(contentsOf: url) else {
                return nil
            }
            let rootComponents = root.standardizedFileURL.pathComponents
            let fileComponents = url.standardizedFileURL.pathComponents
            guard fileComponents.count > rootComponents.count else { return nil }
            let path = fileComponents.dropFirst(rootComponents.count).joined(separator: "/")
            return ZipArchiveEntry(path: path, data: data)
        }
        .sorted { $0.path < $1.path }
    }

    private func patchLevelDat(
        _ data: Data,
        worldName: String,
        gameMode: BedrockWorldGameMode
    ) throws -> Data {
        var patched = data
        patched = try replaceNBTString(named: "LevelName", with: worldName, in: patched)
        patched = replaceNBTInt(named: "GameType", with: Int32(gameMode.levelDatValue), in: patched)
        patched = replaceNBTByte(
            named: "hasBeenLoadedInCreative",
            with: gameMode == .creative ? 1 : 0,
            in: patched
        )
        // The template is an add-on playground. Keep commands available so the generated world
        // can be staged and inspected immediately after import, without requiring the user to
        // enable cheats and recreate the world before using the bundled packs.
        patched = replaceNBTByte(named: "commandsEnabled", with: 1, in: patched)
        patched = replaceNBTByte(named: "cheatsEnabled", with: 1, in: patched)
        guard patched.count >= 8 else { return patched }
        var size = Data()
        size.appendLittleEndian(UInt32(patched.count - 8))
        patched.replaceSubrange(4..<8, with: size)
        return patched
    }

    private func replaceNBTString(named name: String, with value: String, in data: Data) throws -> Data {
        let prefix = nbtTagPrefix(type: 8, name: name)
        guard let range = data.range(of: prefix),
              let valueLength = data.littleEndianUInt16(at: range.upperBound) else {
            return data
        }
        let valueStart = range.upperBound + 2
        let valueEnd = valueStart + Int(valueLength)
        guard valueEnd <= data.count else { return data }
        let valueData = Data(value.utf8)
        var replacement = Data()
        replacement.appendLittleEndian(try checkedNBTStringLength(bytes: valueData.count, field: name))
        replacement.append(valueData)
        var patched = data
        patched.replaceSubrange(range.upperBound..<valueEnd, with: replacement)
        return patched
    }

    private func replaceNBTInt(named name: String, with value: Int32, in data: Data) -> Data {
        let prefix = nbtTagPrefix(type: 3, name: name)
        guard let range = data.range(of: prefix), range.upperBound + 4 <= data.count else {
            return data
        }
        var replacement = Data()
        replacement.appendLittleEndian(UInt32(bitPattern: value))
        var patched = data
        patched.replaceSubrange(range.upperBound..<(range.upperBound + 4), with: replacement)
        return patched
    }

    private func replaceNBTByte(named name: String, with value: UInt8, in data: Data) -> Data {
        let prefix = nbtTagPrefix(type: 1, name: name)
        guard let range = data.range(of: prefix), range.upperBound < data.count else {
            return data
        }
        var patched = data
        patched.replaceSubrange(range.upperBound..<(range.upperBound + 1), with: [value])
        return patched
    }

    private func nbtTagPrefix(type: UInt8, name: String) -> Data {
        var prefix = Data([type])
        prefix.appendLittleEndian(UInt16(name.utf8.count))
        prefix.append(Data(name.utf8))
        return prefix
    }

    private func makeDatabaseEntries() -> [ZipArchiveEntry] {
        var versionEdit = Data()
        versionEdit.append(1)
        appendVarint(UInt64("leveldb.BytewiseComparator".utf8.count), to: &versionEdit)
        versionEdit.append(contentsOf: Data("leveldb.BytewiseComparator".utf8))
        versionEdit.append(3)
        appendVarint(2, to: &versionEdit)
        versionEdit.append(4)
        appendVarint(0, to: &versionEdit)

        var manifest = Data()
        manifest.appendLittleEndian(maskedCRC32C(Data([1]) + versionEdit))
        manifest.appendLittleEndian(UInt16(versionEdit.count))
        manifest.append(1)
        manifest.append(versionEdit)

        return [
            ZipArchiveEntry(path: "db/CURRENT", data: Data("MANIFEST-000001\n".utf8)),
            ZipArchiveEntry(path: "db/MANIFEST-000001", data: manifest),
            ZipArchiveEntry(path: "db/000001.log", data: Data())
        ]
    }

    private func appendVarint(_ value: UInt64, to data: inout Data) {
        var value = value
        while value >= 0x80 {
            data.append(UInt8(value) | 0x80)
            value >>= 7
        }
        data.append(UInt8(value))
    }

    private func maskedCRC32C(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = crc & 1 == 1 ? (crc >> 1) ^ 0x82F6_3B78 : crc >> 1
            }
        }
        crc ^= 0xFFFF_FFFF
        return ((crc >> 15) | (crc << 17)) &+ 0xA282_EAD8
    }

    private func makeLevelDat(
        project: AddOnProject,
        profileVersion: String,
        gameMode: BedrockWorldGameMode,
        worldName: String
    ) throws -> Data {
        let version = profileVersion.split(separator: "-").last?.split(separator: ".").compactMap { Int($0) } ?? [1, 26, 30]
        let gameVersion = Array((version + [0, 0, 0]).prefix(5))
        let seedPart = Checksum.crc32(Data(project.id.uuidString.utf8))
        let seed = Int64(bitPattern: UInt64(seedPart) << 32 | UInt64(seedPart ^ 0xA5A5_A5A5))
        let versionString = version.map(String.init).joined(separator: ".")

        var nbt = Data()
        nbt.append(10)
        nbt.appendLittleEndian(UInt16(0))
        try nbt.appendNBTString("BiomeOverride", "minecraft:plains")
        nbt.appendNBTByte("CenterMapsToOrigin", 0)
        nbt.appendNBTByte("ConfirmedPlatformLockedContent", 0)
        nbt.appendNBTInt("Difficulty", 1)
        try nbt.appendNBTString("FlatWorldLayers", "{\"biome_id\":1,\"block_layers\":[{\"block_name\":\"minecraft:bedrock\",\"count\":1},{\"block_name\":\"minecraft:dirt\",\"count\":2},{\"block_name\":\"minecraft:grass_block\",\"count\":1}],\"encoding_version\":6,\"preset_id\":\"ClassicFlat\",\"world_version\":\"version.post_1_18\"}")
        nbt.appendNBTByte("ForceGameType", 0)
        nbt.appendNBTInt("GameType", gameMode.levelDatValue)
        nbt.appendNBTByte("HasUncompleteWorldFileOnDisk", 0)
        try nbt.appendNBTString("InventoryVersion", versionString)
        nbt.appendNBTByte("IsHardcore", 0)
        nbt.appendNBTByte("LANBroadcast", 0)
        nbt.appendNBTByte("LANBroadcastIntent", 0)
        nbt.appendNBTInt("LimitedWorldOriginX", 0)
        nbt.appendNBTInt("LimitedWorldOriginY", 64)
        nbt.appendNBTInt("LimitedWorldOriginZ", 0)
        nbt.appendNBTInt("NetherScale", 8)
        nbt.appendNBTInt("NetworkVersion", 2168)
        nbt.appendNBTInt("Platform", 2)
        nbt.appendNBTInt("PlatformBroadcastIntent", 2)
        nbt.appendNBTByte("PlayerHasDied", 0)
        nbt.appendNBTByte("SpawnV1Villagers", 0)
        nbt.appendNBTInt("WorldVersion", 1)
        nbt.appendNBTInt("XBLBroadcastIntent", 2)
        nbt.appendNBTInt("Generator", 1)
        nbt.appendNBTInt("SpawnX", 0)
        nbt.appendNBTInt("SpawnY", 64)
        nbt.appendNBTInt("SpawnZ", 0)
        try nbt.appendNBTString("LevelName", worldName)
        nbt.appendNBTLong("RandomSeed", seed)
        nbt.appendNBTLong("LastPlayed", 0)
        nbt.appendNBTLong("Time", 0)
        nbt.appendNBTInt("StorageVersion", 10)
        try nbt.appendNBTString("baseGameVersion", versionString)
        nbt.appendNBTListInt("lastOpenedWithVersion", gameVersion)
        nbt.appendNBTListInt("MinimumCompatibleClientVersion", gameVersion)
        nbt.appendNBTByte("hasBeenLoadedInCreative", gameMode == .creative ? 1 : 0)
        nbt.appendNBTByte("hasLockedBehaviorPack", 1)
        nbt.appendNBTByte("hasLockedResourcePack", 1)
        nbt.appendNBTByte("spawnMobs", 1)
        nbt.appendNBTByte("texturePacksRequired", 0)
        nbt.appendNBTByte("MultiplayerGame", 0)
        nbt.appendNBTByte("MultiplayerGameIntent", 0)
        nbt.append(0)

        var output = Data()
        output.appendLittleEndian(UInt32(10))
        output.appendLittleEndian(UInt32(nbt.count))
        output.append(nbt)
        return output
    }
}

private struct PackManifest {
    let uuid: String
    let version: [Int]
}

private func checkedNBTStringLength(bytes: Int, field: String) throws -> UInt16 {
    guard bytes <= Int(UInt16.max) else {
        throw BedrockWorldCompilationError.levelTextTooLong(field: field, bytes: bytes)
    }
    return UInt16(bytes)
}

private extension Data {
    mutating func appendNBTName(_ name: String) {
        let data = Data(name.utf8)
        appendLittleEndian(UInt16(data.count))
        append(data)
    }

    mutating func appendNBTInt(_ name: String, _ value: Int32) {
        append(3)
        appendNBTName(name)
        appendLittleEndian(UInt32(bitPattern: value))
    }

    mutating func appendNBTByte(_ name: String, _ value: UInt8) {
        append(1)
        appendNBTName(name)
        append(value)
    }

    mutating func appendNBTLong(_ name: String, _ value: Int64) {
        append(4)
        appendNBTName(name)
        let raw = UInt64(bitPattern: value)
        appendLittleEndian(UInt32(truncatingIfNeeded: raw))
        appendLittleEndian(UInt32(truncatingIfNeeded: raw >> 32))
    }

    mutating func appendNBTString(_ name: String, _ value: String) throws {
        append(8)
        appendNBTName(name)
        let data = Data(value.utf8)
        appendLittleEndian(try checkedNBTStringLength(bytes: data.count, field: name))
        append(data)
    }

    mutating func appendNBTListInt(_ name: String, _ values: [Int]) {
        append(9)
        appendNBTName(name)
        append(3)
        appendLittleEndian(UInt32(values.count))
        for value in values {
            appendLittleEndian(UInt32(bitPattern: Int32(value)))
        }
    }
}
