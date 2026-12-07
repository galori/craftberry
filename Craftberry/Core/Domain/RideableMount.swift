import Foundation

extension AddOnProject {
    /// One named ingot plus a spawn egg for a mount that is tame and saddled when it appears.
    /// No natural spawn rule is emitted, so the mount is placed with its egg.
    ///
    /// The ride shape follows Mojang's donkey at bedrock-samples 1.26.30.5
    /// (921fafb05c93abeae56c2f2868cd8f942bdbcc0f): `donkey_tamed` supplies
    /// `minecraft:rideable`, `minecraft:behavior.player_ride_tamed` and the
    /// [0, 0.925, -0.2] rider seat (carried in camel's seats-array shape);
    /// `donkey_saddled` supplies `minecraft:is_saddled`,
    /// `minecraft:input_ground_controlled` and `minecraft:can_power_jump`.
    /// The fixed one-leather drop is the bounded deterministic form of the
    /// horse/donkey loot family.
    public static func materialRideableMountSet(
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
        let material = materialName.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = try materialEntitySet(
            materialName: material,
            color: color,
            sourceItem: sourceItem,
            sourceCount: sourceCount,
            health: health,
            archetype: .rideable,
            shortDescription: shortDescription,
            originalPrompt: originalPrompt,
            identity: identity,
            profile: profile
        )
        let content: [AddOnContentNode] = base.content.compactMap { node in
            switch node {
            case .spawnRule:
                return nil
            case .entity(let entity):
                return .entity(EntityDefinition(
                    id: entity.id,
                    displayName: "\(material) Mount",
                    health: entity.health,
                    movement: entity.movement,
                    scale: entity.scale,
                    spawnEggResourceID: entity.spawnEggResourceID,
                    textureResourceID: entity.textureResourceID,
                    archetype: .rideable,
                    effect: entity.effect
                ))
            case .entityLoot(let loot):
                return .entityLoot(LootDefinition(
                    id: loot.id,
                    entityID: loot.entityID,
                    item: .vanilla("minecraft:leather"),
                    minCount: 1,
                    maxCount: 1
                ))
            default:
                return node
            }
        }
        return AddOnProject(
            id: base.id,
            namespace: base.namespace,
            displayName: base.displayName,
            shortDescription: base.shortDescription,
            packUUIDs: base.packUUIDs,
            buildVersion: base.buildVersion,
            targetProfileID: base.targetProfileID,
            originalPrompt: base.originalPrompt,
            content: content
        )
    }
}
