import Foundation
import XCTest
#if canImport(CraftberryCore)
@testable import CraftberryCore
#else
@testable import Craftberry
#endif

final class RideableMountTests: XCTestCase {
    func testMaterialRideableMountSetBuildsBoundedRoute() throws {
        let project = try AddOnProject.materialRideableMountSet(
            materialName: "Azure",
            sourceItem: "minecraft:diamond",
            sourceCount: 4,
            health: 24,
            originalPrompt: "a rideable Azure mount",
            identity: Self.identity()
        )

        let entity = try XCTUnwrap(project.entities.first)
        XCTAssertEqual(project.entities.count, 1)
        XCTAssertEqual(entity.archetype, .rideable)
        XCTAssertEqual(entity.displayName, "Azure Mount")
        XCTAssertEqual(entity.health, 24)
        XCTAssertTrue(project.spawnRules.isEmpty, "The mount fixture is summoned from its egg so acceptance is deterministic.")

        let spawnEgg = try XCTUnwrap(project.items.first { $0.id.rawValue.hasSuffix("_spawn_egg") })
        XCTAssertEqual(spawnEgg.traits.entityPlacer?.entityID, entity.id)
        let loot = try XCTUnwrap(project.entityLootTables.first)
        XCTAssertEqual(loot.entityID, entity.id)
        XCTAssertEqual(loot.item, .vanilla("minecraft:leather"))
        XCTAssertEqual(loot.minCount, 1)
        XCTAssertEqual(loot.maxCount, 1)
        XCTAssertTrue(AddOnProjectValidator.validate(project, profile: .current).isSuccessful)

        let decoded = try JSONDecoder().decode(AddOnProject.self, from: JSONEncoder().encode(project))
        XCTAssertEqual(decoded, project)
    }

    func testCompilerEmitsRideableMountPinnedToDonkeySamples() throws {
        let project = try AddOnProject.materialRideableMountSet(
            materialName: "Redstone",
            color: .red,
            sourceItem: "minecraft:redstone",
            sourceCount: 4,
            health: 24,
            originalPrompt: "a rideable redstone mount",
            identity: Self.identity()
        )
        let firstDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let secondDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer {
            try? FileManager.default.removeItem(at: firstDirectory)
            try? FileManager.default.removeItem(at: secondDirectory)
        }

        let compiler = BedrockAddOnCompiler()
        let first = try compiler.compile(project: project, profile: .current, outputDirectory: firstDirectory)
        let second = try compiler.compile(project: project, profile: .current, outputDirectory: secondDirectory)
        let outer = try ZipArchiveReader.readEntries(at: first.artifact.url)
        let outerAgain = try ZipArchiveReader.readEntries(at: second.artifact.url)
        XCTAssertEqual(outer, outerAgain, "The mount pack must be byte-for-byte deterministic.")

        XCTAssertEqual(
            Set(outer.map(\.path)),
            Set(["redstone_a1b2c3_ingot_behavior.mcpack", "redstone_a1b2c3_ingot_resources.mcpack"])
        )
        let behavior = try pack(named: "redstone_a1b2c3_ingot_behavior.mcpack", in: outer)
        let resources = try pack(named: "redstone_a1b2c3_ingot_resources.mcpack", in: outer)
        XCTAssertFalse(behavior.contains { $0.path.hasPrefix("spawn_rules/") })
        XCTAssertTrue(behavior.contains { $0.path == "loot_tables/entities/redstone_a1b2c3_creature.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/redstone_a1b2c3_spawn_egg.json" })
        XCTAssertTrue(behavior.contains { $0.path == "recipes/redstone_a1b2c3_spawn_egg_recipe.json" })
        XCTAssertTrue(resources.contains { $0.path == "entity/redstone_a1b2c3_creature.entity.json" })
        XCTAssertTrue(resources.contains { $0.path == "textures/entity/redstone_a1b2c3_creature.png" })
        XCTAssertTrue(resources.contains { $0.path == "textures/items/redstone_a1b2c3_spawn_egg.png" })

        let entity = try json(named: "entities/redstone_a1b2c3_creature.json", in: behavior)
        XCTAssertEqual(entity["format_version"] as? String, "1.26.10")
        let body = try XCTUnwrap(entity["minecraft:entity"] as? [String: Any])
        let description = try XCTUnwrap(body["description"] as? [String: Any])
        XCTAssertEqual(description["identifier"] as? String, "craftberry:redstone_a1b2c3_creature")
        XCTAssertEqual(description["is_spawnable"] as? Bool, true)
        XCTAssertEqual(description["is_summonable"] as? Bool, true)
        XCTAssertEqual(description["spawn_category"] as? String, "creature")

        let components = try XCTUnwrap(body["components"] as? [String: Any])
        // Donkey 1.26.30.5 at 921fafb0: minecraft:collision_box 1.4 x 1.6,
        // movement.basic, jump.static, and navigation.walk on a rideable body.
        let collision = try XCTUnwrap(components["minecraft:collision_box"] as? [String: Any])
        XCTAssertEqual(collision["width"] as? Double, 1.4)
        XCTAssertEqual(collision["height"] as? Double, 1.6)
        XCTAssertNotNil(components["minecraft:movement.basic"])
        XCTAssertNotNil(components["minecraft:jump.static"])
        XCTAssertNotNil(components["minecraft:navigation.walk"])
        let family = try XCTUnwrap(components["minecraft:type_family"] as? [String: Any])
        XCTAssertTrue((family["family"] as? [String])?.contains("rideable_mount") == true)

        let groups = try XCTUnwrap(body["component_groups"] as? [String: Any])
        let adult = try XCTUnwrap(groups["redstone_a1b2c3_creature_adult"] as? [String: Any])
        // Pinned to donkey_tamed + donkey_saddled at 921fafb0. The spawned mount is
        // already tame and saddled, so it needs no taming or saddle step before riding.
        XCTAssertNotNil(adult["minecraft:is_tamed"])
        XCTAssertNotNil(adult["minecraft:is_saddled"])
        XCTAssertNotNil(adult["minecraft:input_ground_controlled"])
        XCTAssertNotNil(adult["minecraft:can_power_jump"])
        XCTAssertNotNil(adult["minecraft:behavior.player_ride_tamed"])
        let rideable = try XCTUnwrap(adult["minecraft:rideable"] as? [String: Any])
        XCTAssertEqual(rideable["seat_count"] as? Int, 1)
        XCTAssertEqual(rideable["crouching_skip_interact"] as? Bool, true)
        XCTAssertEqual(rideable["family_types"] as? [String], ["player"])
        XCTAssertEqual(rideable["interact_text"] as? String, "action.interact.ride.horse")
        let seats = try XCTUnwrap(rideable["seats"] as? [[String: Any]])
        XCTAssertEqual(seats.first?["position"] as? [Double], [0.0, 0.925, -0.2])

        let events = try XCTUnwrap(body["events"] as? [String: Any])
        let spawned = try XCTUnwrap(events["minecraft:entity_spawned"] as? [String: Any])
        let spawnedAdd = try XCTUnwrap(spawned["add"] as? [String: Any])
        XCTAssertEqual(spawnedAdd["component_groups"] as? [String], ["redstone_a1b2c3_creature_adult"])

        let loot = try json(named: "loot_tables/entities/redstone_a1b2c3_creature.json", in: behavior)
        let pools = try XCTUnwrap(loot["pools"] as? [[String: Any]])
        let entry = try XCTUnwrap((pools.first?["entries"] as? [[String: Any]])?.first)
        XCTAssertEqual(entry["type"] as? String, "item")
        XCTAssertEqual(entry["name"] as? String, "minecraft:leather")
        XCTAssertEqual(entry["weight"] as? Int, 1)

        let client = try json(named: "entity/redstone_a1b2c3_creature.entity.json", in: resources)
        let clientBody = try XCTUnwrap(client["minecraft:client_entity"] as? [String: Any])
        let clientDescription = try XCTUnwrap(clientBody["description"] as? [String: Any])
        XCTAssertEqual((clientDescription["geometry"] as? [String: String])?["default"], "geometry.pig")
        XCTAssertEqual((clientDescription["spawn_egg"] as? [String: String])?["texture"], "redstone_a1b2c3_spawn_egg")
        let egg = try json(named: "items/redstone_a1b2c3_spawn_egg.json", in: behavior)
        let eggBody = try XCTUnwrap(egg["minecraft:item"] as? [String: Any])
        let eggComponents = try XCTUnwrap(eggBody["components"] as? [String: Any])
        let placer = try XCTUnwrap(eggComponents["minecraft:entity_placer"] as? [String: Any])
        XCTAssertEqual(placer["entity"] as? String, "craftberry:redstone_a1b2c3_creature")
    }

    private func pack(named name: String, in archive: [ZipArchiveEntry]) throws -> [ZipArchiveEntry] {
        try ZipArchiveReader.readEntries(
            data: try XCTUnwrap(archive.first(where: { $0.path == name })?.data)
        )
    }

    private func json(named name: String, in archive: [ZipArchiveEntry]) throws -> [String: Any] {
        let entry = try XCTUnwrap(archive.first(where: { $0.path == name }))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: entry.data) as? [String: Any])
    }

    private static func identity() -> AddOnProjectIdentity {
        AddOnProjectIdentity(
            projectID: UUID(uuidString: "10000000-0000-4000-8000-000000000001")!,
            namespace: "craftberry",
            contentSuffix: "a1b2c3",
            packUUIDs: PackUUIDs(
                behaviorHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000001")!,
                behaviorModule: UUID(uuidString: "20000000-0000-4000-8000-000000000002")!,
                resourceHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000003")!,
                resourceModule: UUID(uuidString: "20000000-0000-4000-8000-000000000004")!
            )
        )
    }
}
