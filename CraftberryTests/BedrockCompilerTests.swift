import Foundation
import XCTest
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif
#if canImport(CraftberryCore)
@testable import CraftberryCore
#else
@testable import Craftberry
#endif

final class BedrockCompilerTests: XCTestCase {
    func testCompilerRejectsMusicRecordsInTheExperimentsOffStableProfile() throws {
        let project = try AddOnProject.musicRecordSet(
            title: "First Light",
            color: .cyan,
            style: .dreamy,
            originalPrompt: "First Light record",
            identity: makeIdentity()
        )
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        XCTAssertThrowsError(
            try BedrockAddOnCompiler().compile(
                project: project,
                profile: .current,
                outputDirectory: outputDirectory
            )
        ) { error in
            guard case BedrockCompilationError.invalidProject(let report) = error else {
                return XCTFail("Expected the stable profile to reject custom music records, got \(error)")
            }
            XCTAssertTrue(report.errors.contains { $0.code == "unsupported_item_trait" })
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputDirectory.path))
    }

    func testMusicRecordAudioRendererCreatesDistinctEightSecondPCMTracks() {
        let tracks = MusicRecordStyle.allCases.map(MusicRecordAudioRenderer.render(style:))

        XCTAssertEqual(MusicRecordAudioRenderer.duration, 8)
        XCTAssertEqual(tracks.count, 4)
        XCTAssertEqual(Set(tracks).count, tracks.count, "Each supported style should synthesize a distinct original track.")
        for track in tracks {
            XCTAssertEqual(String(decoding: track.prefix(4), as: UTF8.self), "RIFF")
            XCTAssertEqual(String(decoding: track[8..<12], as: UTF8.self), "WAVE")
            XCTAssertEqual(track.count, 44 + Int(MusicRecordAudioRenderer.sampleRate) * 2 * 8)
        }

        let plainID = ContentID("dawn")
        let suffixedID = ContentID("dawn_disc")
        XCTAssertEqual(MusicRecordAudioRenderer.trackIdentifier(for: plainID), "dawn")
        XCTAssertEqual(MusicRecordAudioRenderer.trackIdentifier(for: suffixedID), "dawn_disc")
        XCTAssertNotEqual(
            MusicRecordAudioRenderer.soundEventIdentifier(for: plainID),
            MusicRecordAudioRenderer.soundEventIdentifier(for: suffixedID)
        )
    }

    func testCompilerEmitsImportedInventoryPixelsForSelectedItem() throws {
        let base = try AddOnProject.materialSwordSet(
            materialName: "Azure",
            sourceItem: "minecraft:diamond",
            sourceCount: 4,
            originalPrompt: "Azure sword",
            identity: makeIdentity()
        )
        var importedPixels = Data(capacity: 32 * 32 * 4)
        for index in 0..<(32 * 32) {
            importedPixels.append(contentsOf: [
                UInt8(index % 256),
                UInt8((index * 2) % 256),
                UInt8((index * 5) % 256),
                255
            ])
        }
        let project = AddOnProject(
            id: base.id,
            namespace: base.namespace,
            displayName: base.displayName,
            shortDescription: base.shortDescription,
            packUUIDs: base.packUUIDs,
            buildVersion: base.buildVersion,
            targetProfileID: base.targetProfileID,
            originalPrompt: base.originalPrompt,
            content: base.content.map { node in
                guard case .visualResource(let visual) = node, visual.kind == .swordPixelArt else { return node }
                return .visualResource(VisualResource(
                    id: visual.id,
                    kind: visual.kind,
                    color: visual.color,
                    customPixels: importedPixels
                ))
            }
        )
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let resourcePack = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)
        let texture = try XCTUnwrap(resourcePack.first { $0.path == "textures/items/azure_a1b2c3_sword.png" })
        let visual = try XCTUnwrap(project.visualResources.first { $0.kind == .swordPixelArt })

        XCTAssertEqual(texture.data, PixelArtTextureRenderer.render(visual))
    }

    func testCompilerKeepsPreviousSidecarWhenArchivePublicationFails() throws {
        let project = try AddOnProject.sword(
            displayName: "Azure Sword",
            originalPrompt: "A blue diamond sword",
            identity: makeIdentity()
        )
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let compiler = BedrockAddOnCompiler()
        let initialResult = try compiler.compile(project: project, profile: .current, outputDirectory: directory)
        let previousSidecar = try Data(contentsOf: initialResult.artifact.projectSidecarURL)

        let nextVersion = project.buildVersion.nextPatch()
        let nextBuildDirectory = initialResult.artifact.url
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: nextVersion.components.map(String.init).joined(separator: "."), directoryHint: .isDirectory)
        let blockedArchiveURL = nextBuildDirectory.appending(path: initialResult.artifact.fileName)
        try FileManager.default.createDirectory(at: blockedArchiveURL, withIntermediateDirectories: true)
        let revised = AddOnProject(
            id: project.id,
            namespace: project.namespace,
            displayName: project.displayName,
            shortDescription: project.shortDescription,
            packUUIDs: project.packUUIDs,
            buildVersion: nextVersion,
            targetProfileID: project.targetProfileID,
            originalPrompt: "A revised blue diamond sword",
            content: project.content
        )

        XCTAssertThrowsError(try compiler.compile(project: revised, profile: .current, outputDirectory: directory))
        XCTAssertEqual(try Data(contentsOf: initialResult.artifact.projectSidecarURL), previousSidecar)
    }

    func testCompilerRestoresPreviousArchiveWhenSidecarPublicationFails() throws {
        let project = try makeProject()
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let compiler = BedrockAddOnCompiler()
        let initialResult = try compiler.compile(project: project, profile: .current, outputDirectory: directory)
        let previousArchive = try Data(contentsOf: initialResult.artifact.url)
        let changedPixels = Data(repeating: 0xA5, count: 32 * 32 * 4)
        let changedProject = AddOnProject(
            id: project.id,
            namespace: project.namespace,
            displayName: project.displayName,
            shortDescription: project.shortDescription,
            packUUIDs: project.packUUIDs,
            buildVersion: project.buildVersion,
            targetProfileID: project.targetProfileID,
            originalPrompt: project.originalPrompt,
            content: project.content.map { node in
                guard case .visualResource(let resource) = node, resource.kind == .swordPixelArt else { return node }
                return .visualResource(VisualResource(
                    id: resource.id,
                    kind: resource.kind,
                    color: resource.color,
                    customPixels: changedPixels
                ))
            }
        )
        let expectedDirectory = directory.appending(path: "expected", directoryHint: .isDirectory)
        let expectedResult = try compiler.compile(
            project: changedProject,
            profile: .current,
            outputDirectory: expectedDirectory
        )
        XCTAssertNotEqual(try Data(contentsOf: expectedResult.artifact.url), previousArchive)

        try FileManager.default.removeItem(at: initialResult.artifact.projectSidecarURL)
        try FileManager.default.createDirectory(
            at: initialResult.artifact.projectSidecarURL,
            withIntermediateDirectories: true
        )
        XCTAssertThrowsError(
            try compiler.compile(project: changedProject, profile: .current, outputDirectory: directory)
        )
        XCTAssertEqual(try Data(contentsOf: initialResult.artifact.url), previousArchive)
    }

    func testCompilerEmitsMaterialBrewingSetRecipesAndTextures() throws {
        let project = try AddOnProject.materialBrewingSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "brewing", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)

        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_ingot.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_elixir.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_splash_elixir.json" })
        XCTAssertTrue(behavior.contains { $0.path == "recipes/azure_a1b2c3_ingot_recipe.json" })
        XCTAssertTrue(behavior.contains { $0.path == "recipes/azure_a1b2c3_elixir_brewing_mix_recipe.json" })
        XCTAssertTrue(behavior.contains { $0.path == "recipes/azure_a1b2c3_splash_elixir_recipe.json" })
        // The stand refuses custom items in its bottle slots (run 47426811017), so no container recipe.
        XCTAssertFalse(behavior.contains { $0.path.hasPrefix("recipes/") && $0.path.contains("brewing_container") })

        // Pinned to the vanilla brewing-mix sample shape: tags/input/reagent/output strings.
        let mix = try json(named: "recipes/azure_a1b2c3_elixir_brewing_mix_recipe.json", in: behavior)
        let mixRecipe = try XCTUnwrap(mix["minecraft:recipe_brewing_mix"] as? [String: Any])
        XCTAssertEqual(mixRecipe["tags"] as? [String], ["brewing_stand"])
        // A mix input must name a potion variant, like vanilla brew_awkward_sugar.json. Bare
        // `minecraft:potion` (the container shape) never brewed on device in run 47295247445.
        XCTAssertEqual(mixRecipe["input"] as? String, "minecraft:potion_type:swiftness")
        XCTAssertTrue((mixRecipe["input"] as? String)?.hasPrefix("minecraft:potion_type:") == true)
        XCTAssertEqual(mixRecipe["reagent"] as? String, "craftberry:azure_a1b2c3_ingot")
        XCTAssertEqual(mixRecipe["output"] as? String, "craftberry:azure_a1b2c3_elixir")
        let mixDesc = try XCTUnwrap(mixRecipe["description"] as? [String: Any])
        XCTAssertEqual(mixDesc["identifier"] as? String, "craftberry:azure_a1b2c3_elixir_brewing_mix_recipe")

        let splash = try json(named: "recipes/azure_a1b2c3_splash_elixir_recipe.json", in: behavior)
        XCTAssertNil(splash["minecraft:recipe_brewing_container"])
        let splashRecipe = try XCTUnwrap(splash["minecraft:recipe_shapeless"] as? [String: Any])
        XCTAssertEqual(splashRecipe["tags"] as? [String], ["crafting_table"])
        XCTAssertEqual(
            (splashRecipe["ingredients"] as? [[String: String]])?.compactMap { $0["item"] },
            ["craftberry:azure_a1b2c3_elixir", "minecraft:gunpowder"]
        )
        let splashResult = try XCTUnwrap(splashRecipe["result"] as? [String: Any])
        XCTAssertEqual(splashResult["item"] as? String, "craftberry:azure_a1b2c3_splash_elixir")
        XCTAssertEqual(splashResult["count"] as? Int, 1)
        XCTAssertEqual((splashRecipe["unlock"] as? [[String: String]])?.compactMap { $0["item"] }, ["minecraft:gunpowder"])
        let splashDesc = try XCTUnwrap(splashRecipe["description"] as? [String: Any])
        XCTAssertEqual(splashDesc["identifier"] as? String, "craftberry:azure_a1b2c3_splash_elixir_recipe")

        XCTAssertEqual(mix["format_version"] as? String, "1.20.10")

        let textureMap = try json(named: "textures/item_texture.json", in: resources)
        let textureData = try XCTUnwrap(textureMap["texture_data"] as? [String: Any])
        XCTAssertNotNil(textureData["azure_a1b2c3_ingot"])
        XCTAssertNotNil(textureData["azure_a1b2c3_elixir"])
        XCTAssertNotNil(textureData["azure_a1b2c3_splash_elixir"])
    }

    func testCompilerEmitsScriptedDrinkAndSplashDrinkInOneScript() throws {
        let project = try AddOnProject.materialBrewingSet(materialName: "Azure", originalPrompt: "brewing", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)

        let script = try XCTUnwrap(behavior.first { $0.path == "scripts/main.js" })
        XCTAssertEqual(String(decoding: script.data, as: UTF8.self), """
        // Generated by Craftberry from a reviewed template (@minecraft/server 2.8.0).
        import { system, world } from "@minecraft/server";

        world.afterEvents.itemUse.subscribe((event) => {
          if (event.itemStack.typeId !== "craftberry:azure_a1b2c3_elixir") return;
          const player = event.source;
          if (isRepeatUse(player, event.itemStack.typeId)) return;
          consumeSelectedItem(player, event.itemStack.typeId);
          player.addEffect("regeneration", 1200, { amplifier: 0 });
        });

        world.afterEvents.itemUse.subscribe((event) => {
          if (event.itemStack.typeId !== "craftberry:azure_a1b2c3_splash_elixir") return;
          const player = event.source;
          if (isRepeatUse(player, event.itemStack.typeId)) return;
          consumeSelectedItem(player, event.itemStack.typeId);
          player.dimension.spawnParticle("minecraft:splash_spell_emitter", player.location);
          player.addEffect("speed", 1200, { amplifier: 0 });
          // Query the mob family directly and measure the radius here. The location/maxDistance
          // query plus per-entity matches was harder to diagnose on device; this native family
          // query was verified against the near chicken and the far chicken in run 47743639579.
          const splashRadius = 4;
          for (const entity of player.dimension.getEntities({ families: ["mob"] })) {
            if (entity.id === player.id) continue;
            const dx = entity.location.x - player.location.x;
            const dy = entity.location.y - player.location.y;
            const dz = entity.location.z - player.location.z;
            if (dx * dx + dy * dy + dz * dz > splashRadius * splashRadius) continue;
            try {
              entity.addEffect("speed", 1200, { amplifier: 0 });
            } catch (error) {
              console.warn("Craftberry splash skipped " + entity.typeId + ": " + error);
            }
          }
        });

        const repeatUseWindowTicks = 20;
        const lastUseTicks = new Map();
        function isRepeatUse(player, itemIdentifier) {
          const key = player.id + "|" + itemIdentifier;
          const last = lastUseTicks.get(key);
          lastUseTicks.set(key, system.currentTick);
          return last !== undefined && system.currentTick - last <= repeatUseWindowTicks;
        }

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

        """)

        // The stable module pin only: no beta or experimental module name reaches the manifest.
        let manifest = try json(named: "manifest.json", in: behavior)
        let dependencies = try XCTUnwrap(manifest["dependencies"] as? [[String: Any]])
        XCTAssertEqual(dependencies.last?["module_name"] as? String, "@minecraft/server")
        XCTAssertEqual(dependencies.last?["version"] as? String, "2.8.0")
        let manifestText = String(decoding: try XCTUnwrap(behavior.first { $0.path == "manifest.json" }).data, as: UTF8.self)
        XCTAssertFalse(manifestText.contains("beta"))
        XCTAssertFalse(String(decoding: script.data, as: UTF8.self).contains("beta"))
    }

    func testCompilerKeepsTheCharmAndAddsDrinksInTheSameScript() throws {
        let base = try AddOnProject.materialBrewingSet(materialName: "Azure", originalPrompt: "brewing", identity: makeIdentity())
        let charm = MechanicDefinition(
            id: ContentID("azure_a1b2c3_charm"),
            itemID: ContentID("azure_a1b2c3_ingot"),
            action: MechanicAction(effect: .haste, durationSeconds: 5, amplifier: 1)
        )
        let project = AddOnProject(
            id: base.id,
            namespace: base.namespace,
            displayName: base.displayName,
            packUUIDs: base.packUUIDs,
            buildVersion: base.buildVersion,
            targetProfileID: base.targetProfileID,
            originalPrompt: base.originalPrompt,
            content: base.content + [.mechanic(charm)]
        )
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let script = String(decoding: try XCTUnwrap(behavior.first { $0.path == "scripts/main.js" }.map(\.data)), as: UTF8.self)

        // The charm subscription is unchanged and stays in the same file as both drinks.
        XCTAssertTrue(script.contains("""
        world.afterEvents.itemUse.subscribe((event) => {
          if (event.itemStack.typeId !== "craftberry:azure_a1b2c3_ingot") return;
          const player = event.source;
          player.addEffect("haste", 100, { amplifier: 1 });
        });
        """))
        XCTAssertEqual(script.components(separatedBy: "world.afterEvents.itemUse.subscribe").count - 1, 3)
        XCTAssertEqual(script.components(separatedBy: "function consumeSelectedItem(player, itemIdentifier)").count - 1, 1)
        XCTAssertTrue(script.contains("consumeSelectedItem(player, event.itemStack.typeId);\n  player.addEffect(\"regeneration\""))
        XCTAssertTrue(script.contains("consumeSelectedItem(player, event.itemStack.typeId);\n  player.dimension.spawnParticle"))
    }

    #if canImport(JavaScriptCore)
    /// Runs the generated script against a fake `@minecraft/server`. Holding use repeats
    /// `itemUse` every few ticks; run 47418850529 burned a stack of two in one 2-second hold.
    func testHoldingUseOnADrinkConsumesExactlyOneItem() throws {
        let project = try AddOnProject.materialBrewingSet(materialName: "Azure", originalPrompt: "brewing", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let script = String(decoding: try XCTUnwrap(behavior.first { $0.path == "scripts/main.js" }.map(\.data)), as: UTF8.self)
        let body = script.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasPrefix("import ") }
            .joined(separator: "\n")

        for identifier in ["craftberry:azure_a1b2c3_elixir", "craftberry:azure_a1b2c3_splash_elixir"] {
            let context = try XCTUnwrap(JSContext())
            context.exceptionHandler = { _, exception in XCTFail("Script threw: \(exception?.toString() ?? "unknown")") }
            context.evaluateScript("""
            var handlers = [];
            var system = { currentTick: 0 };
            var world = { afterEvents: { itemUse: { subscribe: function (h) { handlers.push(h); } } } };
            var slots = [{ typeId: "\(identifier)", amount: 2 }];
            var container = {
              getItem: function (i) { var s = slots[i]; return s ? { typeId: s.typeId, amount: s.amount } : undefined; },
              setItem: function (i, s) { slots[i] = s; }
            };
            var player = {
              id: "player-1", selectedSlotIndex: 0, location: {}, effects: 0,
              addEffect: function () { this.effects += 1; },
              getComponent: function (name) { return name === "minecraft:inventory" ? { container: container } : undefined; },
              dimension: { spawnParticle: function () {}, getEntities: function () { return []; } }
            };
            function use(tick) {
              system.currentTick = tick;
              handlers.forEach(function (h) { h({ itemStack: { typeId: "\(identifier)" }, source: player }); });
            }
            """)
            context.evaluateScript(body)
            // One 2-second hold: itemUse every 4 ticks for 40 ticks.
            context.evaluateScript("for (var t = 0; t <= 40; t += 4) { use(t); }")
            XCTAssertEqual(context.evaluateScript("slots[0] ? slots[0].amount : 0").toInt32(), 1, "\(identifier): one hold must consume exactly one item")
            XCTAssertEqual(context.evaluateScript("player.effects").toInt32(), 1, "\(identifier): one hold must apply the effect once")
            // A separate later use still works and takes the last item.
            context.evaluateScript("use(200)")
            XCTAssertTrue(context.evaluateScript("slots[0] === undefined").toBool(), "\(identifier): a second use must consume the last item")
            XCTAssertEqual(context.evaluateScript("player.effects").toInt32(), 2)
        }
    }

    /// Run 47483026261: the near chicken got no splash effect although it stood 2.24 blocks away.
    /// The pen held drops from a killed chicken, and the old loop gave the effect to anything with
    /// a health component with no try, so one bad entity ended the loop before the chicken. The
    /// splash must reach every mob in range whatever else lies there.
    func testSplashReachesTheNearMobPastADroppedItemAndAFailingEntity() throws {
        let project = try AddOnProject.materialBrewingSet(materialName: "Azure", originalPrompt: "brewing", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let script = String(decoding: try XCTUnwrap(behavior.first { $0.path == "scripts/main.js" }.map(\.data)), as: UTF8.self)
        let body = script.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasPrefix("import ") }
            .joined(separator: "\n")

        let context = try XCTUnwrap(JSContext())
        context.exceptionHandler = { _, exception in XCTFail("Script threw: \(exception?.toString() ?? "unknown")") }
        context.evaluateScript("""
        var handlers = [];
        var warnings = [];
        var console = { warn: function (message) { warnings.push(message); } };
        var system = { currentTick: 0 };
        var world = { afterEvents: { itemUse: { subscribe: function (h) { handlers.push(h); } } } };
        function entity(id, typeId, families, location, health, throwsOnEffect) {
          return {
            id: id, typeId: typeId, location: location, families: families, effects: [],
            matches: function (options) {
              return (options.families || []).every(function (f) { return families.indexOf(f) >= 0; });
            },
            getComponent: function (name) { return name === "minecraft:health" && health ? {} : undefined; },
            addEffect: function (effect) {
              if (throwsOnEffect) { throw new Error("InvalidEntityError"); }
              this.effects.push(effect);
            }
          };
        }
        // A dropped item: it has health, as Bedrock item entities do, and refuses effects.
        var item = entity("item-1", "minecraft:item", [], { x: 102, y: 81, z: 95 }, true, true);
        // A mob whose effect call fails for any other reason.
        var broken = entity("mob-broken", "minecraft:zombie", ["zombie", "mob"], { x: 101, y: 80, z: 96 }, true, true);
        var nearChicken = entity("chicken-near", "minecraft:chicken", ["chicken", "mob"], { x: 102.5, y: 81, z: 95.5 }, true, false);
        var farChicken = entity("chicken-far", "minecraft:chicken", ["chicken", "mob"], { x: 106.5, y: 81, z: 95.5 }, true, false);
        var slots = [{ typeId: "craftberry:azure_a1b2c3_splash_elixir", amount: 2 }];
        var container = {
          getItem: function (i) { var s = slots[i]; return s ? { typeId: s.typeId, amount: s.amount } : undefined; },
          setItem: function (i, s) { slots[i] = s; }
        };
        var player = entity("player-1", "minecraft:player", ["player"], { x: 100.5, y: 80, z: 95.5 }, true, false);
        player.selectedSlotIndex = 0;
        player.getComponent = function (name) { return name === "minecraft:inventory" ? { container: container } : {}; };
        var everything = [player, item, broken, nearChicken, farChicken];
        player.dimension = {
          spawnParticle: function () {},
          getEntities: function (options) {
            options = options || {};
            return everything.filter(function (e) {
              return (options.families || []).every(function (f) { return e.families.indexOf(f) >= 0; });
            });
          }
        };
        """)
        context.evaluateScript(body)
        context.evaluateScript("handlers.forEach(function (h) { h({ itemStack: { typeId: \"craftberry:azure_a1b2c3_splash_elixir\" }, source: player }); });")

        XCTAssertEqual(context.evaluateScript("JSON.stringify(nearChicken.effects)").toString(), "[\"speed\"]", "The near mob must get the splash effect.")
        XCTAssertEqual(context.evaluateScript("farChicken.effects.length").toInt32(), 0, "A mob outside the radius must get nothing.")
        XCTAssertEqual(context.evaluateScript("item.effects.length").toInt32(), 0, "A dropped item is not a mob.")
        XCTAssertEqual(context.evaluateScript("JSON.stringify(player.effects)").toString(), "[\"speed\"]", "The player gets the effect once.")
        XCTAssertEqual(context.evaluateScript("warnings.length").toInt32(), 1, "The failing mob is reported, not fatal.")
        XCTAssertTrue(context.evaluateScript("warnings[0]").toString().contains("minecraft:zombie"))
        XCTAssertEqual(context.evaluateScript("slots[0].amount").toInt32(), 1, "One use consumes one splash elixir.")
    }
    #endif


    func testCompilerEmitsMaterialSmithingSetRecipesAndTextures() throws {
        let project = try AddOnProject.materialSmithingSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "smithing", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)

        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_ingot.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_base_blade.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_sword.json" })
        XCTAssertTrue(behavior.contains { $0.path == "recipes/azure_a1b2c3_ingot_recipe.json" })
        XCTAssertTrue(behavior.contains { $0.path == "recipes/azure_a1b2c3_sword_smithing_recipe.json" })
        XCTAssertTrue(behavior.contains { $0.path == "recipes/azure_a1b2c3_trim_recipe.json" })

        // The smithing table refuses an untagged base and returns it to the hotbar, so the item
        // used as a transform base must join the vanilla transformable_items tag.
        let baseBlade = try json(named: "items/azure_a1b2c3_base_blade.json", in: behavior)
        let baseBladeBody = try XCTUnwrap(baseBlade["minecraft:item"] as? [String: Any])
        let baseBladeComponents = try XCTUnwrap(baseBladeBody["components"] as? [String: Any])
        let baseBladeTags = try XCTUnwrap(baseBladeComponents["minecraft:tags"] as? [String: Any])
        XCTAssertEqual(baseBladeTags["tags"] as? [String], ["minecraft:transformable_items"])

        // The trim's material cell accepts only vanilla trim materials, so the generated ingot
        // is not tagged for it and must carry no tags component at all (run 46973433432 showed a
        // minecraft:trim_materials tag did not change the rejection and broke vanilla's recipe).
        let ingotItem = try json(named: "items/azure_a1b2c3_ingot.json", in: behavior)
        let ingotBody = try XCTUnwrap(ingotItem["minecraft:item"] as? [String: Any])
        let ingotComponents = try XCTUnwrap(ingotBody["components"] as? [String: Any])
        XCTAssertNil(ingotComponents["minecraft:tags"])

        // The sword fills no tagged smithing cell, so it must not carry a tags component.
        let swordItem = try json(named: "items/azure_a1b2c3_sword.json", in: behavior)
        let swordBody = try XCTUnwrap(swordItem["minecraft:item"] as? [String: Any])
        let swordComponents = try XCTUnwrap(swordBody["components"] as? [String: Any])
        XCTAssertNil(swordComponents["minecraft:tags"])

        // Pinned to vanilla smithing samples: transform has template/base/addition/result; trim has template/base/addition with tags.
        let transform = try json(named: "recipes/azure_a1b2c3_sword_smithing_recipe.json", in: behavior)
        let transformRecipe = try XCTUnwrap(transform["minecraft:recipe_smithing_transform"] as? [String: Any])
        XCTAssertEqual(transformRecipe["tags"] as? [String], ["smithing_table"])
        XCTAssertEqual(transformRecipe["template"] as? String, "minecraft:netherite_upgrade_smithing_template")
        XCTAssertEqual(transformRecipe["base"] as? String, "craftberry:azure_a1b2c3_base_blade")
        XCTAssertEqual(transformRecipe["addition"] as? String, "minecraft:netherite_ingot")
        XCTAssertEqual(transformRecipe["result"] as? String, "craftberry:azure_a1b2c3_sword")
        let transformDesc = try XCTUnwrap(transformRecipe["description"] as? [String: Any])
        XCTAssertEqual(transformDesc["identifier"] as? String, "craftberry:azure_a1b2c3_sword_smithing_recipe")

        let trim = try json(named: "recipes/azure_a1b2c3_trim_recipe.json", in: behavior)
        let trimRecipe = try XCTUnwrap(trim["minecraft:recipe_smithing_trim"] as? [String: Any])
        XCTAssertEqual(trimRecipe["tags"] as? [String], ["smithing_table"])
        XCTAssertEqual(trimRecipe["template"] as? String, "minecraft:ward_armor_trim_smithing_template")
        XCTAssertEqual((trimRecipe["base"] as? [String: String])?["tag"], "minecraft:trimmable_armors")
        XCTAssertEqual(trimRecipe["addition"] as? String, "minecraft:redstone")
        let trimDesc = try XCTUnwrap(trimRecipe["description"] as? [String: Any])
        XCTAssertEqual(trimDesc["identifier"] as? String, "craftberry:azure_a1b2c3_trim_recipe")

        XCTAssertEqual(transform["format_version"] as? String, "1.20.10")
        XCTAssertEqual(trim["format_version"] as? String, "1.20.10")

        let textureMap = try json(named: "textures/item_texture.json", in: resources)
        let textureData = try XCTUnwrap(textureMap["texture_data"] as? [String: Any])
        XCTAssertNotNil(textureData["azure_a1b2c3_ingot"])
        XCTAssertNotNil(textureData["azure_a1b2c3_base_blade"])
        XCTAssertNotNil(textureData["azure_a1b2c3_sword"])
    }

    func testCompilerEmitsMaterialWeaponSetItemsRecipesTexturesAndLocalization() throws {
        let project = try AddOnProject.materialWeaponSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "weapons", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)

        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_dagger.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_spear.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_hammer.json" })

        let spearItem = try json(named: "items/azure_a1b2c3_spear.json", in: behavior)
        let spearBody = try XCTUnwrap(spearItem["minecraft:item"] as? [String: Any])
        let spearComponents = try XCTUnwrap(spearBody["components"] as? [String: Any])
        // Non-armor items keep their explicit stack size (only armor-slot
        // items omit it for the pre-1.26.30 wearable interaction).
        XCTAssertEqual(spearComponents["minecraft:max_stack_size"] as? Int, 1)

        let spearRecipe = try json(named: "recipes/azure_a1b2c3_spear_recipe.json", in: behavior)
        let shapedRecipe = try XCTUnwrap(spearRecipe["minecraft:recipe_shaped"] as? [String: Any])
        XCTAssertEqual(shapedRecipe["pattern"] as? [String], ["  I", " S ", "S  "])
        XCTAssertEqual((shapedRecipe["result"] as? [String: Any])?["item"] as? String, "craftberry:azure_a1b2c3_spear")
        XCTAssertEqual(shapedRecipe["unlock"] as? [[String: String]], [["item": "craftberry:azure_a1b2c3_ingot"]])

        let textureMap = try json(named: "textures/item_texture.json", in: resources)
        let textureData = try XCTUnwrap(textureMap["texture_data"] as? [String: Any])
        XCTAssertEqual((textureData["azure_a1b2c3_hammer"] as? [String: String])?["textures"], "textures/items/azure_a1b2c3_hammer")
        let hammerTexture = try XCTUnwrap(resources.first { $0.path == "textures/items/azure_a1b2c3_hammer.png" })
        XCTAssertEqual(PNGInspector.dimensions(of: hammerTexture.data), .init(width: 32, height: 32))

        let localization = try XCTUnwrap(resources.first { $0.path == "texts/en_US.lang" })
        XCTAssertTrue(String(decoding: localization.data, as: UTF8.self).contains("item.craftberry:azure_a1b2c3_dagger.name=Azure Dagger\n"))
    }

    func testCompilerEmitsMaterialToolSetItemsRecipesTexturesAndLocalization() throws {
        let project = try AddOnProject.materialToolSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "set", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)

        let ingotItem = try json(named: "items/azure_a1b2c3_ingot.json", in: behavior)
        let ingotBody = try XCTUnwrap(ingotItem["minecraft:item"] as? [String: Any])
        let ingotDescription = try XCTUnwrap(ingotBody["description"] as? [String: Any])
        let ingotMenuCategory = try XCTUnwrap(ingotDescription["menu_category"] as? [String: Any])
        XCTAssertEqual(ingotMenuCategory["category"] as? String, "items")
        XCTAssertNil(ingotMenuCategory["group"])

        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_pickaxe.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_axe.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_shovel.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_hoe.json" })

        let pickaxeRecipe = try json(named: "recipes/azure_a1b2c3_pickaxe_recipe.json", in: behavior)
        let shapedRecipe = try XCTUnwrap(pickaxeRecipe["minecraft:recipe_shaped"] as? [String: Any])
        XCTAssertEqual(shapedRecipe["pattern"] as? [String], ["III", " S ", " S "])
        XCTAssertEqual((shapedRecipe["result"] as? [String: Any])?["item"] as? String, "craftberry:azure_a1b2c3_pickaxe")
        XCTAssertEqual(shapedRecipe["unlock"] as? [[String: String]], [["item": "craftberry:azure_a1b2c3_ingot"]])

        let textureMap = try json(named: "textures/item_texture.json", in: resources)
        let textureData = try XCTUnwrap(textureMap["texture_data"] as? [String: Any])
        XCTAssertEqual((textureData["azure_a1b2c3_hoe"] as? [String: String])?["textures"], "textures/items/azure_a1b2c3_hoe")
        let hoeTexture = try XCTUnwrap(resources.first { $0.path == "textures/items/azure_a1b2c3_hoe.png" })
        XCTAssertEqual(PNGInspector.dimensions(of: hoeTexture.data), .init(width: 32, height: 32))

        let localization = try XCTUnwrap(resources.first { $0.path == "texts/en_US.lang" })
        XCTAssertTrue(String(decoding: localization.data, as: UTF8.self).contains("item.craftberry:azure_a1b2c3_pickaxe.name=Azure Pickaxe\n"))
    }

    func testCompilerEmitsMaterialArmorSetItemsAttachablesLayersAndLocalization() throws {
        let project = try AddOnProject.materialArmorSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "armor", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)

        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_helmet.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_chestplate.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_leggings.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_boots.json" })

        let helmetItem = try json(named: "items/azure_a1b2c3_helmet.json", in: behavior)
        let helmetBody = try XCTUnwrap(helmetItem["minecraft:item"] as? [String: Any])
        let helmetComponents = try XCTUnwrap(helmetBody["components"] as? [String: Any])
        let wearable = try XCTUnwrap(helmetComponents["minecraft:wearable"] as? [String: Any])
        XCTAssertEqual(wearable["slot"] as? String, "slot.armor.head")
        XCTAssertEqual(wearable["protection"] as? Int, 2)
        // Armor pin item format 1.26.60, exactly as the working Bedrock
        // Wiki custom-armor reference: older items silently refuse to
        // equip despite a clean Content Log.
        XCTAssertEqual(helmetItem["format_version"] as? String, "1.26.60")
        // No explicit hand_equipped (the wiki reference omits it).
        XCTAssertNil(helmetComponents["minecraft:hand_equipped"])
        // Explicit stack size 1 alongside wearable, exactly as the
        // working Bedrock Wiki custom-armor reference emits it.
        XCTAssertEqual(helmetComponents["minecraft:max_stack_size"] as? Int, 1)
        let tags = try XCTUnwrap(helmetComponents["minecraft:tags"] as? [String: Any])
        XCTAssertEqual(tags["tags"] as? [String], ["minecraft:is_armor"])

        let bootsRecipe = try json(named: "recipes/azure_a1b2c3_boots_recipe.json", in: behavior)
        let shapedRecipe = try XCTUnwrap(bootsRecipe["minecraft:recipe_shaped"] as? [String: Any])
        XCTAssertEqual(shapedRecipe["pattern"] as? [String], ["I I", "I I"])
        XCTAssertEqual((shapedRecipe["result"] as? [String: Any])?["item"] as? String, "craftberry:azure_a1b2c3_boots")
        XCTAssertEqual(shapedRecipe["unlock"] as? [[String: String]], [["item": "craftberry:azure_a1b2c3_ingot"]])

        // Pinned to Mojang/bedrock-samples resource_pack/attachables/diamond_helmet.json (921fafb0…): built-in
        // vanilla material, geometry, and render controller identifiers; only the texture is ours.
        let attachable = try json(named: "attachables/azure_a1b2c3_helmet.json", in: resources)
        XCTAssertEqual(attachable["format_version"] as? String, "1.8.0")
        let attachableBody = try XCTUnwrap(attachable["minecraft:attachable"] as? [String: Any])
        let description = try XCTUnwrap(attachableBody["description"] as? [String: Any])
        XCTAssertEqual(description["identifier"] as? String, "craftberry:azure_a1b2c3_helmet")
        XCTAssertEqual(description["materials"] as? [String: String], ["default": "armor", "enchanted": "armor_enchanted"])
        XCTAssertEqual((description["textures"] as? [String: String])?["default"], "textures/models/armor/azure_a1b2c3_armor_layer_1")
        XCTAssertEqual((description["textures"] as? [String: String])?["enchanted"], "textures/misc/enchanted_actor_glint")
        XCTAssertEqual(description["geometry"] as? [String: String], ["default": "geometry.humanoid.armor.helmet"])
        XCTAssertEqual((description["scripts"] as? [String: String])?["parent_setup"], "variable.helmet_layer_visible = 0.0;")
        XCTAssertEqual(description["render_controllers"] as? [String], ["controller.render.armor"])

        let leggingsAttachable = try json(named: "attachables/azure_a1b2c3_leggings.json", in: resources)
        let leggingsDescription = try XCTUnwrap((leggingsAttachable["minecraft:attachable"] as? [String: Any])?["description"] as? [String: Any])
        XCTAssertEqual((leggingsDescription["textures"] as? [String: String])?["default"], "textures/models/armor/azure_a1b2c3_armor_layer_2")

        let layerOne = try XCTUnwrap(resources.first { $0.path == "textures/models/armor/azure_a1b2c3_armor_layer_1.png" })
        XCTAssertEqual(PNGInspector.dimensions(of: layerOne.data), .init(width: 64, height: 32))
        let layerTwo = try XCTUnwrap(resources.first { $0.path == "textures/models/armor/azure_a1b2c3_armor_layer_2.png" })
        XCTAssertEqual(PNGInspector.dimensions(of: layerTwo.data), .init(width: 64, height: 32))

        // Armor layers are body textures, not inventory icons — they must not appear in item_texture.json.
        let textureMap = try json(named: "textures/item_texture.json", in: resources)
        let textureData = try XCTUnwrap(textureMap["texture_data"] as? [String: Any])
        XCTAssertNil(textureData["azure_a1b2c3_armor_layer_1"])
        XCTAssertEqual((textureData["azure_a1b2c3_helmet"] as? [String: String])?["textures"], "textures/items/azure_a1b2c3_helmet")
        let helmetIcon = try XCTUnwrap(resources.first { $0.path == "textures/items/azure_a1b2c3_helmet.png" })
        XCTAssertEqual(PNGInspector.dimensions(of: helmetIcon.data), .init(width: 32, height: 32))

        let localization = try XCTUnwrap(resources.first { $0.path == "texts/en_US.lang" })
        XCTAssertTrue(String(decoding: localization.data, as: UTF8.self).contains("item.craftberry:azure_a1b2c3_boots.name=Azure Boots\n"))
    }

    func testCompilerEmitsMaterialSetShapelessAndShapedRecipes() throws {
        let project = try AddOnProject.materialSwordSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "set", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let shapeless = try XCTUnwrap(behavior.first { $0.path == "recipes/azure_a1b2c3_ingot_recipe.json" })
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: shapeless.data) as? [String: Any])
        let recipe = try XCTUnwrap(object["minecraft:recipe_shapeless"] as? [String: Any])
        XCTAssertEqual((recipe["ingredients"] as? [[String: String]])?.count, 4)
        XCTAssertEqual((recipe["result"] as? [String: Any])?["item"] as? String, "craftberry:azure_a1b2c3_ingot")
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_ingot.json" })
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_sword.json" })
        let sword = try json(named: "items/azure_a1b2c3_sword.json", in: behavior)
        let body = try XCTUnwrap(sword["minecraft:item"] as? [String: Any])
        let components = try XCTUnwrap(body["components"] as? [String: Any])
        let enchantable = try XCTUnwrap(components["minecraft:enchantable"] as? [String: Any])
        XCTAssertEqual(enchantable["slot"] as? String, "sword")
        XCTAssertEqual(enchantable["value"] as? Int, 10)
    }
    func testCompilerPersistsProjectSidecarBesideVersionedBuild() throws {
        let project = try makeProject()
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let result = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: outputDirectory
        )

        let projectDirectory = outputDirectory.appending(path: project.id.uuidString.lowercased())
        XCTAssertEqual(result.artifact.projectSidecarURL, projectDirectory.appending(path: "project.json"))
        XCTAssertEqual(
            result.artifact.url,
            projectDirectory
                .appending(path: "builds/1.0.0", directoryHint: .isDirectory)
                .appending(path: "azure_sword_a1b2c3.mcaddon")
        )
        XCTAssertEqual(
            try JSONDecoder().decode(AddOnProject.self, from: Data(contentsOf: result.artifact.projectSidecarURL)),
            project
        )
        XCTAssertTrue(result.report.isSuccessful)
        XCTAssertEqual(result.report.profileID, BedrockContentProfile.current.id)
        XCTAssertTrue(result.report.emittedFiles.contains("azure_sword_a1b2c3_behavior.mcpack"))
        XCTAssertTrue(result.report.emittedFiles.contains("azure_sword_a1b2c3_resources.mcpack"))
    }

    func testCompilerValidatesTheWholeGraphBeforeWritingAnything() throws {
        let project = try makeProject()
        let item = try XCTUnwrap(project.items.first)
        let invalidProject = AddOnProject(
            id: project.id,
            namespace: project.namespace,
            displayName: project.displayName,
            packUUIDs: project.packUUIDs,
            buildVersion: project.buildVersion,
            targetProfileID: project.targetProfileID,
            originalPrompt: project.originalPrompt,
            content: project.content + [.item(item)]
        )
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        XCTAssertThrowsError(
            try BedrockAddOnCompiler().compile(
                project: invalidProject,
                profile: .current,
                outputDirectory: outputDirectory
            )
        ) { error in
            guard case BedrockCompilationError.invalidProject(let report) = error else {
                return XCTFail("Expected an invalid-project report, got \(error)")
            }
            XCTAssertEqual(report.errors.map(\.code), ["duplicate_item_id"])
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputDirectory.path))
    }

    func testCompilerUsesPinnedProfileAndStablePackIdentity() throws {
        let project = try makeProject()
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let result = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: outputDirectory
        )
        let addOn = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behaviorPack = try pack(named: "azure_sword_a1b2c3_behavior.mcpack", in: addOn)
        let resourcePack = try pack(named: "azure_sword_a1b2c3_resources.mcpack", in: addOn)
        let behaviorManifest = try json(named: "manifest.json", in: behaviorPack)
        let resourceManifest = try json(named: "manifest.json", in: resourcePack)

        let behaviorHeader = try XCTUnwrap(behaviorManifest["header"] as? [String: Any])
        let behaviorModules = try XCTUnwrap(behaviorManifest["modules"] as? [[String: Any]])
        let dependencies = try XCTUnwrap(behaviorManifest["dependencies"] as? [[String: Any]])
        let resourceHeader = try XCTUnwrap(resourceManifest["header"] as? [String: Any])
        let resourceModules = try XCTUnwrap(resourceManifest["modules"] as? [[String: Any]])

        XCTAssertEqual(behaviorHeader["min_engine_version"] as? [Int], [1, 26, 30])
        XCTAssertEqual(behaviorHeader["uuid"] as? String, project.packUUIDs.behaviorHeader.uuidString.lowercased())
        XCTAssertEqual(behaviorModules.first?["uuid"] as? String, project.packUUIDs.behaviorModule.uuidString.lowercased())
        XCTAssertEqual(resourceHeader["min_engine_version"] as? [Int], [1, 26, 30])
        XCTAssertEqual(resourceHeader["uuid"] as? String, project.packUUIDs.resourceHeader.uuidString.lowercased())
        XCTAssertEqual(resourceModules.first?["uuid"] as? String, project.packUUIDs.resourceModule.uuidString.lowercased())
        XCTAssertEqual(dependencies.first?["uuid"] as? String, project.packUUIDs.resourceHeader.uuidString.lowercased())
        XCTAssertEqual(dependencies.first?["version"] as? [Int], [1, 0, 0])
    }

    func testCompilerPackagingIsDeterministicForTheSameSemanticProject() throws {
        let project = try makeProject()
        let firstDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let secondDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer {
            try? FileManager.default.removeItem(at: firstDirectory)
            try? FileManager.default.removeItem(at: secondDirectory)
        }

        let first = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: firstDirectory
        )
        let second = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: secondDirectory
        )

        XCTAssertEqual(try Data(contentsOf: first.artifact.url), try Data(contentsOf: second.artifact.url))
    }

    func testOverlongDisplayNameIsRejectedInsteadOfTrappingLevelDatEncoding() throws {
        let validProject = try makeProject()
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let addOn = try BedrockAddOnCompiler().compile(
            project: validProject,
            profile: .current,
            outputDirectory: outputDirectory
        )

        // The world name is displayName plus a mode suffix. One byte past the 16-bit length field
        // used to trap while encoding level.dat.
        let overlongName = String(repeating: "A", count: Int(UInt16.max) + 1)
        let project = AddOnProject(
            id: validProject.id,
            namespace: validProject.namespace,
            displayName: overlongName,
            packUUIDs: validProject.packUUIDs,
            buildVersion: validProject.buildVersion,
            targetProfileID: validProject.targetProfileID,
            originalPrompt: validProject.originalPrompt,
            content: validProject.content
        )

        let report = AddOnProjectValidator.validate(project, profile: .current)
        XCTAssertTrue(
            report.errors.contains { $0.code == "display_name_too_long" },
            "Expected the over-long display name to be reported, got \(report.errors.map(\.code))"
        )

        let existingLevelName = Data([8, 9, 0]) + Data("LevelName".utf8) + Data([5, 0]) + Data("World".utf8)
        let templateEntries = [ZipArchiveEntry(path: "level.dat", data: existingLevelName)]
        for entries in [[], templateEntries] {
            XCTAssertThrowsError(
                try BedrockWorldExporter(templateEntries: entries).compileWorld(
                    project: project,
                    addOn: addOn,
                    gameMode: .creative,
                    outputDirectory: outputDirectory
                )
            ) { error in
                guard case .levelTextTooLong(let field, let bytes)? = error as? BedrockWorldCompilationError else {
                    return XCTFail("Expected a level.dat length issue, got \(error)")
                }
                XCTAssertEqual(field, "LevelName")
                XCTAssertGreaterThan(bytes, Int(UInt16.max))
            }
        }
    }

    func testCompilerCreatesACompositeAddOnWithBothPacks() throws {
        let project = try makeProject()
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let result = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: outputDirectory
        )
        let artifact = result.artifact
        let archive = try ZipArchiveReader.readEntries(at: artifact.url)

        XCTAssertEqual(artifact.identifier.rawValue, "craftberry:azure_sword_a1b2c3")
        XCTAssertEqual(artifact.url.pathExtension, "mcaddon")
        XCTAssertEqual(artifact.fileName, "azure_sword_a1b2c3.mcaddon")
        XCTAssertTrue(FileManager.default.fileExists(atPath: artifact.url.path))
        XCTAssertEqual(Set(archive.map(\.path)), Set(["azure_sword_a1b2c3_behavior.mcpack", "azure_sword_a1b2c3_resources.mcpack"]))
        XCTAssertTrue(archive.allSatisfy { $0.data.starts(with: [0x50, 0x4B, 0x03, 0x04]) })
    }

    func testCompilerCreatesCreativeWorldWithEmbeddedPacksAndModeMetadata() throws {
        let project = try makeProject()
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let addOn = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: outputDirectory
        )
        let world = try BedrockWorldExporter().compileWorld(
            project: project,
            addOn: addOn,
            gameMode: .creative,
            outputDirectory: outputDirectory
        )
        let archive = try ZipArchiveReader.readEntries(at: world.artifact.url)

        XCTAssertEqual(world.artifact.fileName, "azure_sword_a1b2c3_creative.mcworld")
        XCTAssertTrue(archive.contains { $0.path == "level.dat" })
        let currentDatabaseManifest = try XCTUnwrap(archive.first { $0.path == "db/CURRENT" })
        let manifestName = String(decoding: currentDatabaseManifest.data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertTrue(archive.contains { $0.path == "db/\(manifestName)" })
        XCTAssertEqual(String(decoding: try XCTUnwrap(archive.first { $0.path == "levelname.txt" }).data, as: UTF8.self), "Azure Sword (Creative)")
        XCTAssertTrue(archive.contains { $0.path == "behavior_packs/azure_sword_a1b2c3_behavior/manifest.json" })
        XCTAssertTrue(archive.contains { $0.path == "resource_packs/azure_sword_a1b2c3_resources/manifest.json" })

        let behaviorRefs = try XCTUnwrap(try JSONSerialization.jsonObject(
            with: XCTUnwrap(archive.first { $0.path == "world_behavior_packs.json" }).data
        ) as? [[String: Any]])
        XCTAssertEqual(behaviorRefs.first?["pack_id"] as? String, "20000000-0000-4000-8000-000000000001")
        XCTAssertEqual(behaviorRefs.first?["version"] as? [Int], [1, 0, 0])

        let levelData = try XCTUnwrap(archive.first { $0.path == "level.dat" }).data
        XCTAssertEqual(levelData.littleEndianUInt32(at: 0), 10)
        XCTAssertEqual(levelData.littleEndianUInt32(at: 4), UInt32(levelData.count - 8))
        XCTAssertNotNil(levelData.range(of: Data("GameType".utf8)))
        XCTAssertNotNil(levelData.range(of: Data("LevelName".utf8)))
    }

    func testCompilerCreatesSurvivalWorldWithModeSpecificName() throws {
        let project = try makeProject()
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let addOn = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: outputDirectory
        )
        let world = try BedrockWorldExporter().compileWorld(
            project: project,
            addOn: addOn,
            gameMode: .survival,
            outputDirectory: outputDirectory
        )
        let archive = try ZipArchiveReader.readEntries(at: world.artifact.url)

        XCTAssertEqual(world.artifact.fileName, "azure_sword_a1b2c3_survival.mcworld")
        XCTAssertEqual(String(decoding: try XCTUnwrap(archive.first { $0.path == "levelname.txt" }).data, as: UTF8.self), "Azure Sword (Survival)")
    }

    func testWorldExportPersistsBesideOriginalBuildWhenInputIsShareSnapshot() throws {
        let project = try makeProject()
        let outputDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appending(path: ".scratch/tests/world-share-snapshot", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let addOn = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: outputDirectory
        )
        let snapshotDirectory = outputDirectory
            .appending(path: SidecarRetentionService.shareSnapshotsDirectoryName, directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: snapshotDirectory, withIntermediateDirectories: true)
        let snapshotURL = snapshotDirectory.appending(path: addOn.artifact.fileName)
        try FileManager.default.copyItem(at: addOn.artifact.url, to: snapshotURL)
        let snapshotArtifact = BedrockAddOnArtifact(
            url: snapshotURL,
            identifier: addOn.artifact.identifier,
            fileName: addOn.artifact.fileName,
            projectSidecarURL: addOn.artifact.projectSidecarURL
        )
        let snapshotAddOn = BedrockCompilationResult(artifact: snapshotArtifact, report: addOn.report)

        let world = try BedrockWorldExporter().compileWorld(
            project: project,
            addOn: snapshotAddOn,
            gameMode: .survival,
            outputDirectory: outputDirectory
        )
        try FileManager.default.removeItem(at: snapshotDirectory)

        XCTAssertTrue(FileManager.default.fileExists(atPath: world.artifact.url.path))
        XCTAssertEqual(world.artifact.url.deletingLastPathComponent(), addOn.artifact.url.deletingLastPathComponent())
    }

    func testCompilerPreservesProvidedWorldTemplateDatabaseAndIcon() throws {
        let project = try makeProject()
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let addOn = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: outputDirectory
        )
        let templateEntries = [
            ZipArchiveEntry(path: "level.dat", data: Data([1, 2, 3])),
            ZipArchiveEntry(path: "level.dat_old", data: Data([4, 5, 6])),
            ZipArchiveEntry(path: "world_icon.jpeg", data: Data([7, 8, 9])),
            ZipArchiveEntry(path: "db/CURRENT", data: Data("MANIFEST-000002\n".utf8)),
            ZipArchiveEntry(path: "db/MANIFEST-000002", data: Data([10, 11])),
            ZipArchiveEntry(path: "db/000003.log", data: Data([12, 13, 14]))
        ]

        let world = try BedrockWorldExporter(templateEntries: templateEntries).compileWorld(
            project: project,
            addOn: addOn,
            gameMode: .creative,
            outputDirectory: outputDirectory
        )
        let archive = try ZipArchiveReader.readEntries(at: world.artifact.url)

        XCTAssertEqual(archive.first { $0.path == "level.dat" }?.data, Data([1, 2, 3]))
        XCTAssertEqual(archive.first { $0.path == "level.dat_old" }?.data, Data([4, 5, 6]))
        XCTAssertEqual(archive.first { $0.path == "world_icon.jpeg" }?.data, Data([7, 8, 9]))
        XCTAssertEqual(archive.first { $0.path == "db/CURRENT" }?.data, Data("MANIFEST-000002\n".utf8))
        XCTAssertEqual(archive.first { $0.path == "db/MANIFEST-000002" }?.data, Data([10, 11]))
        XCTAssertEqual(archive.first { $0.path == "db/000003.log" }?.data, Data([12, 13, 14]))
    }

    func testCompilerPatchesProvidedWorldTemplateMetadataWithoutReplacingLevelDB() throws {
        let project = try makeProject()
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let addOn = try BedrockAddOnCompiler().compile(
            project: project,
            profile: .current,
            outputDirectory: outputDirectory
        )
        let world = try BedrockWorldExporter(templateEntries: try sourceWorldTemplateEntries()).compileWorld(
            project: project,
            addOn: addOn,
            gameMode: .creative,
            outputDirectory: outputDirectory
        )
        let archive = try ZipArchiveReader.readEntries(at: world.artifact.url)
        let levelData = try XCTUnwrap(archive.first { $0.path == "level.dat" }?.data)
        let gameTypeTag = Data([3, 8, 0]) + Data("GameType".utf8)
        let gameTypeOffset = try XCTUnwrap(levelData.range(of: gameTypeTag)?.upperBound)
        XCTAssertEqual(levelData.littleEndianUInt32(at: gameTypeOffset), 1)

        let levelNameTag = Data([8, 9, 0]) + Data("LevelName".utf8)
        let levelNameOffset = try XCTUnwrap(levelData.range(of: levelNameTag)?.upperBound)
        let levelNameLength = try XCTUnwrap(levelData.littleEndianUInt16(at: levelNameOffset))
        XCTAssertEqual(
            String(decoding: levelData.subdata(in: (levelNameOffset + 2)..<(levelNameOffset + 2 + Int(levelNameLength))), as: UTF8.self),
            "Azure Sword (Creative)"
        )
        for name in ["commandsEnabled", "cheatsEnabled"] {
            let tag = Data([1, UInt8(name.utf8.count), 0]) + Data(name.utf8)
            let valueOffset = try XCTUnwrap(levelData.range(of: tag)?.upperBound)
            XCTAssertEqual(levelData[valueOffset], 1, "Expected (name) to be enabled in the exported world.")
        }
        XCTAssertEqual(levelData.littleEndianUInt32(at: 4), UInt32(levelData.count - 8))
        for templateEntry in try sourceWorldTemplateEntries() where templateEntry.path.hasPrefix("db/") {
            XCTAssertEqual(
                archive.first { $0.path == templateEntry.path }?.data,
                templateEntry.data,
                "Expected the bundled LevelDB entry \(templateEntry.path) to be preserved."
            )
        }
    }

    func testCompilerEmitsItemRecipeAndOriginalPngTexture() throws {
        let outputDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let result = try BedrockAddOnCompiler().compile(
            project: makeProject(),
            profile: .current,
            outputDirectory: outputDirectory
        )
        let archive = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behaviorPack = try pack(named: "azure_sword_a1b2c3_behavior.mcpack", in: archive)
        let resourcePack = try pack(named: "azure_sword_a1b2c3_resources.mcpack", in: archive)

        let item = try XCTUnwrap(behaviorPack.first(where: { $0.path == "items/azure_sword_a1b2c3.json" }))
        XCTAssertTrue(String(decoding: item.data, as: UTF8.self).contains("minecraft:damage"))
        XCTAssertTrue(String(decoding: item.data, as: UTF8.self).contains("\"value\" : 20"))
        let recipe = try XCTUnwrap(behaviorPack.first(where: { $0.path == "recipes/azure_sword_a1b2c3_recipe.json" }))
        let recipeJSON = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: recipe.data) as? [String: Any]
        )
        let shapedRecipe = try XCTUnwrap(recipeJSON["minecraft:recipe_shaped"] as? [String: Any])
        XCTAssertEqual(shapedRecipe["pattern"] as? [String], [" M ", " M ", " S "])
        let unlock = try XCTUnwrap(shapedRecipe["unlock"] as? [[String: String]])
        XCTAssertEqual(unlock, [["item": "minecraft:diamond"]])

        let texture = try XCTUnwrap(resourcePack.first(where: { $0.path == "textures/items/azure_sword_a1b2c3.png" }))
        XCTAssertEqual(Array(texture.data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
        XCTAssertEqual(PNGInspector.dimensions(of: texture.data), .init(width: 32, height: 32))

        let itemJSON = String(decoding: item.data, as: UTF8.self)
        let itemObject = try XCTUnwrap(try JSONSerialization.jsonObject(with: item.data) as? [String: Any])
        let itemBody = try XCTUnwrap(itemObject["minecraft:item"] as? [String: Any])
        let components = try XCTUnwrap(itemBody["components"] as? [String: Any])
        XCTAssertEqual(itemObject["format_version"] as? String, "1.21.100")
        XCTAssertEqual(
            (components["minecraft:hand_equipped"] as? [String: Bool])?["value"],
            true
        )
        XCTAssertTrue(itemJSON.contains("\"textures\" : {"))
        XCTAssertTrue(itemJSON.contains("\"default\" : \"azure_sword_a1b2c3\""))
        XCTAssertTrue(itemJSON.contains("\"value\" : \"item.craftberry:azure_sword_a1b2c3.name\""))
        XCTAssertTrue(itemJSON.contains("\"group\" : \"minecraft:itemGroup.name.sword\""))

        let textureMap = try XCTUnwrap(resourcePack.first(where: { $0.path == "textures/item_texture.json" }))
        let textureMapJSON = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: textureMap.data) as? [String: Any]
        )
        let textureData = try XCTUnwrap(textureMapJSON["texture_data"] as? [String: Any])
        XCTAssertEqual(
            (textureData["azure_sword_a1b2c3"] as? [String: String])?["textures"],
            "textures/items/azure_sword_a1b2c3"
        )
        XCTAssertNil(textureData["craftberry:azure_sword_a1b2c3"])

        let localization = try XCTUnwrap(resourcePack.first(where: { $0.path == "texts/en_US.lang" }))
        XCTAssertEqual(
            String(decoding: localization.data, as: UTF8.self),
            "item.craftberry:azure_sword_a1b2c3.name=Azure Sword\n"
        )

        let languages = try XCTUnwrap(resourcePack.first(where: { $0.path == "texts/languages.json" }))
        let languagesJSON = try XCTUnwrap(try JSONSerialization.jsonObject(with: languages.data) as? [String])
        XCTAssertEqual(languagesJSON, ["en_US"])
    }

    func testCompilerEmitsFoodSaturationAsANumber() throws {
        let project = try AddOnProject.materialConsumableSet(originalPrompt: "food", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let food = try json(named: "items/azure_a1b2c3_food.json", in: behavior)
        let body = try XCTUnwrap(food["minecraft:item"] as? [String: Any])
        let components = try XCTUnwrap(body["components"] as? [String: Any])
        // saturation_modifier must be a JSON number, not a string (confirmed live:
        // a string fails the whole item file and cascades into missing-icon errors).
        let foodComponent = try XCTUnwrap(components["minecraft:food"] as? [String: Any])
        XCTAssertEqual(foodComponent["nutrition"] as? Int, 6)
        XCTAssertEqual(foodComponent["saturation_modifier"] as? Double, 0.6)
        XCTAssertNil(foodComponent["can_always_eat"])
        // The engine warns when minecraft:food has no use_duration (pinned to
        // vanilla apple values from bedrock-samples).
        let animation = try XCTUnwrap(components["minecraft:use_animation"] as? [String: Any])
        XCTAssertEqual(animation["value"] as? String, "eat")
        let modifiers = try XCTUnwrap(components["minecraft:use_modifiers"] as? [String: Any])
        XCTAssertEqual(modifiers["use_duration"] as? Double, 1.6)
        XCTAssertEqual(modifiers["movement_modifier"] as? Double, 0.35)
    }

    func testCompilerEmitsMaterialOreSetWithLootAndBlock() throws {
        let project = try AddOnProject.materialOreSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "ore", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)
        XCTAssertTrue(behavior.contains { $0.path == "blocks/azure_a1b2c3_ore.json" })
        XCTAssertTrue(behavior.contains { $0.path == "loot_tables/blocks/azure_a1b2c3_ore.json" })
        let loot = try json(named: "loot_tables/blocks/azure_a1b2c3_ore.json", in: behavior)
        let pools = try XCTUnwrap(loot["pools"] as? [[String: Any]])
        let entry = try XCTUnwrap((pools.first?["entries"] as? [[String: Any]])?.first)
        XCTAssertEqual(entry["name"] as? String, "craftberry:azure_a1b2c3_ingot")
        let block = try json(named: "blocks/azure_a1b2c3_ore.json", in: behavior)
        let blockBody = try XCTUnwrap(block["minecraft:block"] as? [String: Any])
        let desc = try XCTUnwrap(blockBody["description"] as? [String: Any])
        XCTAssertNil(desc["states"])
        XCTAssertEqual(block["format_version"] as? String, "1.21.100")
        // minecraft:destroy_time does not exist in block format 1.21.100 (confirmed
        // live: the engine rejects the whole block file as "not present in the
        // Schema"); mining time goes in destructible_by_mining.seconds_to_destroy
        // per metadata/json_schemas/server/block/1.21.110/Blocks.json at 921fafb0.
        let components = try XCTUnwrap(blockBody["components"] as? [String: Any])
        XCTAssertNil(components["minecraft:destroy_time"])
        let mining = try XCTUnwrap(components["minecraft:destructible_by_mining"] as? [String: Any])
        XCTAssertEqual(mining["seconds_to_destroy"] as? Double, 3.0)
        let blocksMap = try json(named: "blocks.json", in: resources)
        XCTAssertEqual(blocksMap["format_version"] as? String, "1.21.40")
        let terrain = try json(named: "textures/terrain_texture.json", in: resources)
        XCTAssertNotNil((terrain["texture_data"] as? [String: Any])?["azure_a1b2c3_ore"])
    }

    func testCompilerEmitsMaterialBlockSetLootThatDropsTheBlockItself() throws {
        let project = try AddOnProject.materialBlockSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "block", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let block = try json(named: "blocks/azure_a1b2c3_block.json", in: behavior)
        let components = try XCTUnwrap((block["minecraft:block"] as? [String: Any])?["components"] as? [String: Any])
        // The block's loot component must point at the file that is emitted.
        XCTAssertEqual(components["minecraft:loot"] as? String, "loot_tables/blocks/azure_a1b2c3_block.json")
        let loot = try json(named: "loot_tables/blocks/azure_a1b2c3_block.json", in: behavior)
        let entry = try XCTUnwrap(((loot["pools"] as? [[String: Any]])?.first?["entries"] as? [[String: Any]])?.first)
        XCTAssertEqual(entry["name"] as? String, "craftberry:azure_a1b2c3_block")
    }

    func testCompilerEmitsPlantableGrowingCropWithStageSpecificHarvestAndScript() throws {
        let project = try AddOnProject.materialCropSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "crop", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_seed_behavior.mcpack", in: outer)
        let resources = try pack(named: "azure_a1b2c3_seed_resources.mcpack", in: outer)
        let seed = try json(named: "items/azure_a1b2c3_seed.json", in: behavior)
        let seedBody = try XCTUnwrap(seed["minecraft:item"] as? [String: Any])
        let seedComponents = try XCTUnwrap(seedBody["components"] as? [String: Any])
        let placer = try XCTUnwrap(seedComponents["minecraft:block_placer"] as? [String: Any])
        XCTAssertEqual(placer["block"] as? String, "craftberry:azure_a1b2c3_crop")
        let useOn = try XCTUnwrap(placer["use_on"] as? [[String: Any]])
        XCTAssertEqual(useOn.first?["name"] as? String, "minecraft:farmland")

        let block = try json(named: "blocks/azure_a1b2c3_crop.json", in: behavior)
        let blockBody = try XCTUnwrap(block["minecraft:block"] as? [String: Any])
        let desc = try XCTUnwrap(blockBody["description"] as? [String: Any])
        let states = try XCTUnwrap(desc["states"] as? [String: Any])
        let growthStateKey = "craftberry:growth"
        let cropTextureKey = "cropstage_azure_a1b2c3_crop_0"
        let growth = try XCTUnwrap(states[growthStateKey] as? [String: Any])
        let values = try XCTUnwrap(growth["values"] as? [String: Any])
        XCTAssertEqual(values["min"] as? Int, 0)
        XCTAssertEqual(values["max"] as? Int, 7)
        let perms = try XCTUnwrap(blockBody["permutations"] as? [[String: Any]])
        XCTAssertEqual(perms.count, 8)
        let components = try XCTUnwrap(blockBody["components"] as? [String: Any])
        let placement = try XCTUnwrap(components["minecraft:placement_filter"] as? [String: Any])
        let conditions = try XCTUnwrap(placement["conditions"] as? [[String: Any]])
        XCTAssertEqual(conditions.first?["allowed_faces"] as? [String], ["up"])
        XCTAssertEqual(conditions.first?["block_filter"] as? [String], ["minecraft:farmland"])
        XCTAssertEqual(components["minecraft:geometry"] as? String, "minecraft:geometry.cross")
        XCTAssertEqual(components["minecraft:collision_box"] as? Bool, false)
        // `minecraft:tags` under components is rejected at this format version: the device reported
        // "child 'minecraft:tags' not valid here" for [ "minecraft:crop" ] (run 46725173143).
        XCTAssertNil(components["minecraft:tags"], "A block must not carry minecraft:tags under components.")
        XCTAssertEqual(components["minecraft:loot"] as? String, "loot_tables/crops/azure_a1b2c3_crop/seeds.json")
        try assertBlockDeclaresNoCustomComponent(components: components)
        for (stage, permutation) in perms.enumerated() {
            XCTAssertEqual(permutation["condition"] as? String, "query.block_state('\(growthStateKey)') == \(stage)")
            let permutationComponents = try XCTUnwrap(permutation["components"] as? [String: Any])
            let materialInstances = try XCTUnwrap(permutationComponents["minecraft:material_instances"] as? [String: Any])
            let allFaces = try XCTUnwrap(materialInstances["*"] as? [String: Any])
            XCTAssertEqual(allFaces["texture"] as? String, "cropstage_azure_a1b2c3_crop_\(stage)")
            XCTAssertEqual(allFaces["render_method"] as? String, "alpha_test")
            let expectedLoot = stage == 7 ? "loot_tables/crops/azure_a1b2c3_crop/harvest.json" : nil
            XCTAssertEqual(permutationComponents["minecraft:loot"] as? String, expectedLoot)
        }

        let unripeLoot = try json(named: "loot_tables/crops/azure_a1b2c3_crop/seeds.json", in: behavior)
        let unripePools = try XCTUnwrap(unripeLoot["pools"] as? [[String: Any]])
        let unripeEntry = try XCTUnwrap((unripePools.first?["entries"] as? [[String: Any]])?.first)
        XCTAssertEqual(unripeEntry["name"] as? String, "craftberry:azure_a1b2c3_seed")
        let loot = try json(named: "loot_tables/crops/azure_a1b2c3_crop/harvest.json", in: behavior)
        let pools = try XCTUnwrap(loot["pools"] as? [[String: Any]])
        let harvestItems = pools.compactMap { ($0["entries"] as? [[String: Any]])?.first?["name"] as? String }
        XCTAssertEqual(harvestItems, ["craftberry:azure_a1b2c3_produce", "craftberry:azure_a1b2c3_seed"])

        let manifest = try json(named: "manifest.json", in: behavior)
        let modules = try XCTUnwrap(manifest["modules"] as? [[String: Any]])
        let scriptModule = try XCTUnwrap(modules.first(where: { $0["type"] as? String == "script" }))
        XCTAssertEqual(scriptModule["language"] as? String, "javascript")
        XCTAssertEqual(scriptModule["entry"] as? String, "scripts/craftberry.js")
        let dependencies = try XCTUnwrap(manifest["dependencies"] as? [[String: Any]])
        XCTAssertTrue(dependencies.contains { $0["module_name"] as? String == "@minecraft/server" && $0["version"] as? String == "2.8.0" })
        let scriptEntry = try XCTUnwrap(behavior.first(where: { $0.path == "scripts/craftberry.js" }))
        let script = try XCTUnwrap(String(data: scriptEntry.data, encoding: .utf8))
        // Growth is a timer, not a block component: no component registry call may come back.
        XCTAssertFalse(script.contains("blockComponentRegistry"))
        XCTAssertFalse(script.contains("registerCustomComponent"))
        XCTAssertTrue(script.contains("system.runInterval("))
        XCTAssertTrue(script.contains("const GROWTH_STATE = \"\(growthStateKey)\""))

        // The stage-advance function and the crop table it reads.
        XCTAssertTrue(script.contains("function advanceGrowth(block, stageCount)"))
        XCTAssertTrue(script.contains("block.permutation.getState(GROWTH_STATE)"))
        XCTAssertTrue(script.contains("stage >= stageCount - 1"))
        XCTAssertTrue(script.contains("block.permutation.withState(GROWTH_STATE, stage + 1)"))
        XCTAssertTrue(script.contains("block.setPermutation("))
        // Stages advance on a fixed count, not on chance, so a device run cannot flake.
        XCTAssertTrue(script.contains("runCount % RUNS_PER_STAGE !== 0"))
        XCTAssertFalse(script.contains("Math.random"))
        XCTAssertTrue(script.contains("\"craftberry:azure_a1b2c3_crop\": 8,"))

        let stageTextures = (0..<8).compactMap { stage in
            resources.first { $0.path == "textures/blocks/azure_a1b2c3_crop_stage_\(stage).png" }?.data
        }
        XCTAssertEqual(stageTextures.count, 8)
        XCTAssertEqual(Set(stageTextures.map { $0.base64EncodedString() }).count, 8)
        let terrain = try json(named: "textures/terrain_texture.json", in: resources)
        let terrainData = try XCTUnwrap(terrain["texture_data"] as? [String: Any])
        for stage in 0..<8 {
            XCTAssertNotNil(terrainData["cropstage_azure_a1b2c3_crop_\(stage)"])
        }
        XCTAssertEqual((terrainData[cropTextureKey] as? [String: Any])?["textures"] as? String, "textures/blocks/azure_a1b2c3_crop_stage_0")
        XCTAssertFalse(resources.contains { $0.path.hasPrefix("models/blocks/") })
    }

    /// Pins the only Molang form the pinned block schema allows in a permutation condition:
    /// "For permutation conditions you are limited to using one Molang query: \"query.block_state()\""
    /// (definitions.B.properties.permutations.items.properties.condition.description). The device
    /// rejected the crop block with no reason line while every condition used the short `q.` alias,
    /// and the two block documents that load on that same phone carry no permutations at all.
    func testCropPermutationsUseOnlyTheAllowedMolangQuery() throws {
        let project = try AddOnProject.materialCropSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "crop", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let behavior = try pack(named: "azure_a1b2c3_seed_behavior.mcpack", in: try ZipArchiveReader.readEntries(at: result.artifact.url))
        let blockID = try XCTUnwrap(project.blocks.first?.id.rawValue)
        let block = try json(named: "blocks/\(blockID).json", in: behavior)
        let blockBody = try XCTUnwrap(block["minecraft:block"] as? [String: Any])
        let description = try XCTUnwrap(blockBody["description"] as? [String: Any])
        let states = try XCTUnwrap(description["states"] as? [String: Any])
        let stateKey = try XCTUnwrap(states.keys.first)
        let permutations = try XCTUnwrap(blockBody["permutations"] as? [[String: Any]])
        XCTAssertFalse(permutations.isEmpty, "A crop block must emit one permutation per growth stage.")
        // shortcut: the pattern assumes one equality test against one state, which is all the crop
        // emitter writes; widen it if a condition ever compares more than one state.
        let allowed = "^query\\.block_state\\(\'\(NSRegularExpression.escapedPattern(for: stateKey))\'\\) == [0-9]+$"
        for permutation in permutations {
            let condition = try XCTUnwrap(permutation["condition"] as? String)
            XCTAssertNotNil(
                condition.range(of: allowed, options: .regularExpression),
                "Permutation condition '\(condition)' must be exactly query.block_state('\(stateKey)') == <stage>; the schema allows no other Molang query and no short q. alias."
            )
        }
    }

    func testCropTextureAliasesAndLootTablesDoNotCollideWithBlockAliasesOrLoot() throws {
        let cropProject = try AddOnProject.materialCropSet(materialName: "Azure", sourceItem: "minecraft:diamond", originalPrompt: "crop", identity: makeIdentity())
        let crop = try XCTUnwrap(cropProject.blocks.first)
        let stageZeroID = try XCTUnwrap(crop.growthStageResourceIDs?.first)
        let ordinaryTerrainID = ContentID("ordinary_terrain")
        let ordinaryBlock = BlockDefinition(
            id: ContentID("\(crop.id.rawValue)_seeds"),
            displayName: "Ordinary block",
            destroyTime: 1,
            mapColor: "#5CDBD5",
            terrainResourceID: ordinaryTerrainID
        )
        let ordinaryItem = ItemDefinition(
            id: ordinaryBlock.id,
            displayName: ordinaryBlock.displayName,
            menuCategory: .items,
            menuGroup: nil,
            traits: ItemTraits(),
            visualResourceID: ordinaryBlock.id
        )
        let visualAliasBlock = BlockDefinition(
            id: stageZeroID,
            displayName: "Stage alias block",
            destroyTime: 1,
            mapColor: "#5CDBD5",
            terrainResourceID: ordinaryTerrainID
        )
        let visualAliasItem = ItemDefinition(
            id: stageZeroID,
            displayName: "Stage alias block",
            menuCategory: .items,
            menuGroup: nil,
            traits: ItemTraits(),
            visualResourceID: stageZeroID
        )
        let terrain = VisualResource(id: ordinaryTerrainID, kind: .blockTerrain, color: .blue)
        let project = AddOnProject(
            id: cropProject.id,
            namespace: cropProject.namespace,
            displayName: cropProject.displayName,
            packUUIDs: cropProject.packUUIDs,
            buildVersion: cropProject.buildVersion,
            targetProfileID: cropProject.targetProfileID,
            originalPrompt: cropProject.originalPrompt,
            content: cropProject.content + [
                .item(ordinaryItem), .block(ordinaryBlock), .item(visualAliasItem), .block(visualAliasBlock),
                .visualResource(terrain),
                .visualResource(VisualResource(id: ordinaryBlock.id, kind: .blockPixelArt, color: .blue))
            ]
        )
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_seed_behavior.mcpack", in: outer)
        let resources = try pack(named: "azure_a1b2c3_seed_resources.mcpack", in: outer)
        let cropDocument = try json(named: "blocks/azure_a1b2c3_crop.json", in: behavior)
        let cropBody = try XCTUnwrap(cropDocument["minecraft:block"] as? [String: Any])
        let cropComponents = try XCTUnwrap(cropBody["components"] as? [String: Any])
        XCTAssertEqual(cropComponents["minecraft:loot"] as? String, "loot_tables/crops/azure_a1b2c3_crop/seeds.json")
        let ordinaryLootPath = "loot_tables/blocks/azure_a1b2c3_crop_seeds.json"
        XCTAssertTrue(behavior.contains { $0.path == ordinaryLootPath })
        XCTAssertTrue(behavior.contains { $0.path == "loot_tables/crops/azure_a1b2c3_crop/seeds.json" })
        XCTAssertNotEqual(ordinaryLootPath, cropComponents["minecraft:loot"] as? String)

        let permutations = try XCTUnwrap(cropBody["permutations"] as? [[String: Any]])
        let firstPermutation = try XCTUnwrap(permutations.first?["components"] as? [String: Any])
        let instances = try XCTUnwrap(firstPermutation["minecraft:material_instances"] as? [String: Any])
        let allFaces = try XCTUnwrap(instances["*"] as? [String: Any])
        XCTAssertEqual(allFaces["texture"] as? String, "cropstage_azure_a1b2c3_crop_0")

        let terrainMap = try json(named: "textures/terrain_texture.json", in: resources)
        let textureData = try XCTUnwrap(terrainMap["texture_data"] as? [String: Any])
        XCTAssertEqual((textureData[stageZeroID.rawValue] as? [String: Any])?["textures"] as? String, "textures/blocks/ordinary_terrain")
        XCTAssertEqual((textureData["cropstage_azure_a1b2c3_crop_0"] as? [String: Any])?["textures"] as? String, "textures/blocks/\(stageZeroID.rawValue)")
        XCTAssertEqual((textureData[crop.id.rawValue] as? [String: Any])?["textures"] as? String, "textures/blocks/\(stageZeroID.rawValue)")
    }

    func testNonCropBlocksAlwaysUseBaseTerrainEvenWithMalformedStageResourceLists() throws {
        let source = try AddOnProject.materialOreSet(materialName: "Azure", sourceItem: "minecraft:diamond", originalPrompt: "ore", identity: makeIdentity())
        let block = try XCTUnwrap(source.blocks.first)
        let decoyID = ContentID("decoy_terrain")
        let decoy = VisualResource(id: decoyID, kind: .blockTerrain, color: .red)

        for stageIDs in [[], [decoyID]] {
            var content = source.content.map { node -> AddOnContentNode in
                guard case .block(let value) = node, value.id == block.id else { return node }
                return .block(BlockDefinition(
                    id: value.id,
                    displayName: value.displayName,
                    destroyTime: value.destroyTime,
                    mapColor: value.mapColor,
                    terrainResourceID: value.terrainResourceID,
                    lootDropID: value.lootDropID,
                    growthStages: nil,
                    seedItemID: nil,
                    growthStageResourceIDs: stageIDs
                ))
            }
            if !stageIDs.isEmpty { content.append(.visualResource(decoy)) }
            let project = AddOnProject(
                id: source.id,
                namespace: source.namespace,
                displayName: source.displayName,
                packUUIDs: source.packUUIDs,
                buildVersion: source.buildVersion,
                targetProfileID: source.targetProfileID,
                originalPrompt: source.originalPrompt,
                content: content
            )
            let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            defer { try? FileManager.default.removeItem(at: directory) }
            let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
            let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
            let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)
            XCTAssertTrue(resources.contains { $0.path == "textures/blocks/\(block.terrainResourceID.rawValue).png" })
            XCTAssertFalse(resources.contains { $0.path == "textures/blocks/\(decoyID.rawValue).png" })
            let terrainMap = try json(named: "textures/terrain_texture.json", in: resources)
            let textureData = try XCTUnwrap(terrainMap["texture_data"] as? [String: Any])
            XCTAssertEqual((textureData[block.id.rawValue] as? [String: Any])?["textures"] as? String, "textures/blocks/\(block.terrainResourceID.rawValue)")
        }
    }

    func testCropRuntimeIdentifiersShareBlockScopedStateAndIsolateComponents() throws {
        let first = try AddOnProject.materialCropSet(
            materialName: "Azure",
            originalPrompt: "first crop",
            identity: makeIdentity()
        )
        let second = try AddOnProject.materialCropSet(
            materialName: "Azure",
            originalPrompt: "second crop",
            identity: AddOnProjectIdentity(
                projectID: UUID(uuidString: "10000000-0000-4000-8000-000000000002")!,
                namespace: "craftberry",
                contentSuffix: "d4e5f6",
                packUUIDs: PackUUIDs(
                    behaviorHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000011")!,
                    behaviorModule: UUID(uuidString: "20000000-0000-4000-8000-000000000012")!,
                    resourceHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000013")!,
                    resourceModule: UUID(uuidString: "20000000-0000-4000-8000-000000000014")!,
                    behaviorScriptModule: UUID(uuidString: "20000000-0000-4000-8000-000000000015")!
                )
            )
        )
        let directory = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString,
            directoryHint: .isDirectory
        )
        defer { try? FileManager.default.removeItem(at: directory) }
        let compiler = BedrockAddOnCompiler()
        let firstResult = try compiler.compile(project: first, profile: .current, outputDirectory: directory)
        let secondResult = try compiler.compile(project: second, profile: .current, outputDirectory: directory)

        let runtimeIdentifiers = try [first, second].map { project -> String in
            // Block states are scoped to the block that declares them, so every crop uses the same
            // short `growth` state name (vanilla wheat does) and the script reads that one name.
            " \(project.namespace):growth"
        }.map { $0.trimmingCharacters(in: .whitespaces) }
        XCTAssertEqual(Set(runtimeIdentifiers).count, 1)

        let compiledProjects = [
            (first, firstResult, runtimeIdentifiers[0]),
            (second, secondResult, runtimeIdentifiers[1])
        ]
        for (project, result, identifiers) in compiledProjects {
            let blockID = try XCTUnwrap(project.blocks.first?.id.rawValue)
            let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
            let behavior = try pack(named: "\(project.items[0].id.rawValue)_behavior.mcpack", in: outer)
            let resources = try pack(named: "\(project.items[0].id.rawValue)_resources.mcpack", in: outer)
            let block = try json(named: "blocks/\(blockID).json", in: behavior)
            let blockBody = try XCTUnwrap(block["minecraft:block"] as? [String: Any])
            let description = try XCTUnwrap(blockBody["description"] as? [String: Any])
            let states = try XCTUnwrap(description["states"] as? [String: Any])
            XCTAssertNotNil(states[identifiers])
            let components = try XCTUnwrap(blockBody["components"] as? [String: Any])
            try assertBlockDeclaresNoCustomComponent(components: components)
            // Mojang's pinned 1.21.110 block schema accepts this built-in cross geometry,
            // avoiding generated crop geometry names and paths that could collide.
            XCTAssertEqual(components["minecraft:geometry"] as? String, "minecraft:geometry.cross")
            let permutations = try XCTUnwrap(blockBody["permutations"] as? [[String: Any]])
            XCTAssertTrue(permutations.allSatisfy { ($0["condition"] as? String)?.contains(identifiers) == true })

            let scriptEntry = try XCTUnwrap(behavior.first(where: { $0.path == "scripts/craftberry.js" }))
            let script = try XCTUnwrap(String(data: scriptEntry.data, encoding: .utf8))
            XCTAssertTrue(script.contains("const GROWTH_STATE = \"\(identifiers)\"") || script.contains(identifiers))
            XCTAssertTrue(script.contains("\": 8,"))

            XCTAssertFalse(resources.contains { $0.path.hasPrefix("models/blocks/") })
        }
    }

    func testCompilerEmitsMaterialEntitySetWithSpawnAndLoot() throws {
        let project = try AddOnProject.materialEntitySet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, health: 10, originalPrompt: "entity", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        addTeardownBlock { _ = try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)
        XCTAssertTrue(behavior.contains { $0.path == "entities/azure_a1b2c3_creature.json" })
        XCTAssertTrue(behavior.contains { $0.path == "spawn_rules/azure_a1b2c3_spawn_rule.json" })
        XCTAssertTrue(behavior.contains { $0.path == "loot_tables/entities/azure_a1b2c3_creature.json" })
        XCTAssertTrue(resources.contains { $0.path == "entity/azure_a1b2c3_creature.entity.json" })
        // Entity pinned to chicken 1.26.10
        let entity = try json(named: "entities/azure_a1b2c3_creature.json", in: behavior)
        XCTAssertEqual(entity["format_version"] as? String, "1.26.10")
        let entityBody = try XCTUnwrap(entity["minecraft:entity"] as? [String: Any])
        let desc = try XCTUnwrap(entityBody["description"] as? [String: Any])
        XCTAssertEqual(desc["identifier"] as? String, "craftberry:azure_a1b2c3_creature")
        XCTAssertEqual(desc["is_spawnable"] as? Bool, true)
        XCTAssertEqual(desc["spawn_category"] as? String, "creature")
        let components = try XCTUnwrap(entityBody["components"] as? [String: Any])
        let health = try XCTUnwrap(components["minecraft:health"] as? [String: Any])
        XCTAssertEqual(health["value"] as? Int, 10)
        // Pushability pinned to chicken 1.26.10: the legacy minecraft:pushable was split
        // into pushable_by_entity/pushable_by_block, and the engine rejects the whole
        // entity file when the legacy key is present (confirmed live via Content Log).
        XCTAssertNil(components["minecraft:pushable"])
        XCTAssertNotNil(components["minecraft:pushable_by_entity"] as? [String: Any])
        XCTAssertNotNil(components["minecraft:pushable_by_block"] as? [String: Any])
        // Spawn rule pinned to chicken 1.8.0
        let spawn = try json(named: "spawn_rules/azure_a1b2c3_spawn_rule.json", in: behavior)
        XCTAssertEqual(spawn["format_version"] as? String, "1.8.0")
        let spawnBody = try XCTUnwrap(spawn["minecraft:spawn_rules"] as? [String: Any])
        let spawnDesc = try XCTUnwrap(spawnBody["description"] as? [String: Any])
        XCTAssertEqual(spawnDesc["identifier"] as? String, "craftberry:azure_a1b2c3_creature")
        XCTAssertEqual(spawnDesc["population_control"] as? String, "animal")
        // Loot
        let loot = try json(named: "loot_tables/entities/azure_a1b2c3_creature.json", in: behavior)
        let pools = try XCTUnwrap(loot["pools"] as? [[String: Any]])
        let entry = try XCTUnwrap((pools.first?["entries"] as? [[String: Any]])?.first)
        XCTAssertEqual(entry["name"] as? String, "minecraft:feather")
        // Client entity pinned to 1.10.0 with pig geometry
        let client = try json(named: "entity/azure_a1b2c3_creature.entity.json", in: resources)
        XCTAssertEqual(client["format_version"] as? String, "1.10.0")
        let clientBody = try XCTUnwrap(client["minecraft:client_entity"] as? [String: Any])
        let clientDesc = try XCTUnwrap(clientBody["description"] as? [String: Any])
        XCTAssertEqual(clientDesc["identifier"] as? String, "craftberry:azure_a1b2c3_creature")
        XCTAssertEqual((clientDesc["materials"] as? [String: String])?["default"], "entity_alphatest")
        XCTAssertEqual((clientDesc["geometry"] as? [String: String])?["default"], "geometry.pig")
        XCTAssertEqual((clientDesc["render_controllers"] as? [String])?.first, "controller.render.azure_a1b2c3_creature")
        // Render controller pinned to pig.render_controllers.json minus its saddle texture
        // array: the shared pig controller errors on our single-texture entity (confirmed
        // live via Content Log), so each entity ships its own minimal controller.
        let controller = try json(named: "render_controllers/azure_a1b2c3_creature.render_controllers.json", in: resources)
        XCTAssertEqual(controller["format_version"] as? String, "1.8.0")
        let controllers = try XCTUnwrap(controller["render_controllers"] as? [String: Any])
        let ours = try XCTUnwrap(controllers["controller.render.azure_a1b2c3_creature"] as? [String: Any])
        XCTAssertEqual(ours["geometry"] as? String, "Geometry.default")
        XCTAssertEqual((ours["materials"] as? [[String: String]])?.first?["*"], "Material.default")
        XCTAssertEqual(ours["textures"] as? [String], ["Texture.default"])
        // Entity body texture (pig-UV placeholder in material colors). A missing texture
        // leaves the creature unrenderable, so assert exact bytes, not just presence.
        let bodyTexture = try XCTUnwrap(resources.first { $0.path == "textures/entity/azure_a1b2c3_creature.png" })
        XCTAssertEqual(PNGInspector.dimensions(of: bodyTexture.data), .init(width: 64, height: 32))
        let spawnEgg = try XCTUnwrap(clientDesc["spawn_egg"] as? [String: String])
        XCTAssertEqual(spawnEgg["texture"], "azure_a1b2c3_spawn_egg")
        // Spawn egg item
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_spawn_egg.json" })
        XCTAssertTrue(behavior.contains { $0.path == "recipes/azure_a1b2c3_spawn_egg_recipe.json" })
        let textureMap = try json(named: "textures/item_texture.json", in: resources)
        let textureData = try XCTUnwrap(textureMap["texture_data"] as? [String: Any])
        XCTAssertNotNil(textureData["azure_a1b2c3_spawn_egg"])
        // The egg must place its entity when used; without minecraft:entity_placer it is
        // a plain generic item and tapping a block with it spawns nothing (confirmed live:
        // /testfor found no monster after using the crafted egg).
        let spawnEggItem = try json(named: "items/azure_a1b2c3_spawn_egg.json", in: behavior)
        let spawnEggItemBody = try XCTUnwrap(spawnEggItem["minecraft:item"] as? [String: Any])
        let spawnEggComponents = try XCTUnwrap(spawnEggItemBody["components"] as? [String: Any])
        let placer = try XCTUnwrap(spawnEggComponents["minecraft:entity_placer"] as? [String: Any])
        XCTAssertEqual(placer["entity"] as? String, "craftberry:azure_a1b2c3_creature")
    }

    func testCompilerEmitsPinnedBoneTamingAndFollowOwnerComponents() throws {
        let project = try AddOnProject.materialTameableEntitySet(
            materialName: "Azure",
            sourceItem: "minecraft:diamond",
            sourceCount: 4,
            health: 24,
            originalPrompt: "bone-tamed Azure companion",
            identity: makeIdentity()
        )
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        addTeardownBlock { _ = try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let entity = try json(named: "entities/azure_a1b2c3_creature.json", in: behavior)
        let entityBody = try XCTUnwrap(entity["minecraft:entity"] as? [String: Any])
        let identifier = "craftberry:azure_a1b2c3_creature"
        let wildGroupName = "craftberry:azure_a1b2c3_creature_wild"
        let tamedGroupName = "craftberry:azure_a1b2c3_creature_tamed"
        let tameEventName = "craftberry:azure_a1b2c3_creature_on_tame"

        let components = try XCTUnwrap(entityBody["components"] as? [String: Any])
        let typeFamily = try XCTUnwrap(components["minecraft:type_family"] as? [String: Any])
        XCTAssertTrue((typeFamily["family"] as? [String])?.contains("tameable_companion") == true)
        XCTAssertNotNil(components["minecraft:movement.basic"] as? [String: Any])
        XCTAssertNotNil(components["minecraft:navigation.walk"] as? [String: Any])
        XCTAssertNotNil(components["minecraft:jump.static"] as? [String: Any])

        let groups = try XCTUnwrap(entityBody["component_groups"] as? [String: Any])
        let wild = try XCTUnwrap(groups[wildGroupName] as? [String: Any])
        let tameable = try XCTUnwrap(wild["minecraft:tameable"] as? [String: Any])
        XCTAssertEqual(tameable["probability"] as? Double, 1.0)
        XCTAssertEqual(tameable["tame_items"] as? String, "bone")
        let tameEvent = try XCTUnwrap(tameable["tame_event"] as? [String: String])
        XCTAssertEqual(tameEvent["event"], tameEventName)
        XCTAssertEqual(tameEvent["target"], "self")

        let tamed = try XCTUnwrap(groups[tamedGroupName] as? [String: Any])
        XCTAssertNotNil(tamed["minecraft:is_tamed"] as? [String: Any])
        let follow = try XCTUnwrap(tamed["minecraft:behavior.follow_owner"] as? [String: Any])
        XCTAssertEqual(follow["priority"] as? Int, 6)
        XCTAssertEqual(follow["speed_multiplier"] as? Double, 1.0)
        XCTAssertEqual(follow["start_distance"] as? Int, 10)
        XCTAssertEqual(follow["stop_distance"] as? Int, 2)

        let events = try XCTUnwrap(entityBody["events"] as? [String: Any])
        let spawned = try XCTUnwrap(events["minecraft:entity_spawned"] as? [String: Any])
        let spawnedAdd = try XCTUnwrap(spawned["add"] as? [String: Any])
        XCTAssertEqual(spawnedAdd["component_groups"] as? [String], ["azure_a1b2c3_creature_adult", wildGroupName])
        let onTame = try XCTUnwrap(events[tameEventName] as? [String: Any])
        let removed = try XCTUnwrap(onTame["remove"] as? [String: Any])
        XCTAssertEqual(removed["component_groups"] as? [String], [wildGroupName])
        let added = try XCTUnwrap(onTame["add"] as? [String: Any])
        XCTAssertEqual(added["component_groups"] as? [String], [tamedGroupName])

        XCTAssertEqual((entityBody["description"] as? [String: Any])?["identifier"] as? String, identifier)
    }

    func testCompilerEmitsHostilePlayerTargetingBehaviorPinnedToZombieSample() throws {
        let project = try AddOnProject.materialHostileEntitySet(
            materialName: "Azure",
            sourceItem: "minecraft:diamond",
            sourceCount: 4,
            health: 24,
            originalPrompt: "hostile entity",
            identity: makeIdentity()
        )
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let entity = try json(named: "entities/azure_a1b2c3_creature.json", in: behavior)
        let entityBody = try XCTUnwrap(entity["minecraft:entity"] as? [String: Any])
        let description = try XCTUnwrap(entityBody["description"] as? [String: Any])
        XCTAssertEqual(description["spawn_category"] as? String, "monster")
        let components = try XCTUnwrap(entityBody["components"] as? [String: Any])
        let typeFamily = try XCTUnwrap(components["minecraft:type_family"] as? [String: Any])
        XCTAssertEqual(typeFamily["family"] as? [String], ["azure_a1b2c3_creature", "monster", "mob"])
        let attack = try XCTUnwrap(components["minecraft:attack"] as? [String: Any])
        XCTAssertEqual(attack["damage"] as? Int, 3)
        XCTAssertNotNil(components["minecraft:behavior.melee_box_attack"])
        let target = try XCTUnwrap(components["minecraft:behavior.nearest_attackable_target"] as? [String: Any])
        XCTAssertEqual(target["must_see"] as? Bool, true)
        let entityTypes = try XCTUnwrap(target["entity_types"] as? [[String: Any]])
        let filters = try XCTUnwrap(entityTypes.first?["filters"] as? [String: Any])
        let anyOf = try XCTUnwrap(filters["any_of"] as? [[String: Any]])
        XCTAssertEqual(anyOf.first?["value"] as? String, "player")

        let spawn = try json(named: "spawn_rules/azure_a1b2c3_spawn_rule.json", in: behavior)
        let spawnRules = try XCTUnwrap(spawn["minecraft:spawn_rules"] as? [String: Any])
        let spawnDescription = try XCTUnwrap(spawnRules["description"] as? [String: Any])
        XCTAssertEqual(spawnDescription["identifier"] as? String, "craftberry:azure_a1b2c3_creature")
        XCTAssertEqual(spawnDescription["population_control"] as? String, "monster")
        let conditions = try XCTUnwrap(spawnRules["conditions"] as? [[String: Any]])
        let condition = try XCTUnwrap(conditions.first)
        XCTAssertNotNil(condition["minecraft:spawns_on_surface"] as? [String: Any])
        XCTAssertNotNil(condition["minecraft:spawns_underground"] as? [String: Any])
        XCTAssertNil(condition["minecraft:spawns_on_block_filter"])
        XCTAssertNil(condition["minecraft:herd"])
        let difficulty = try XCTUnwrap(condition["minecraft:difficulty_filter"] as? [String: Any])
        XCTAssertEqual(difficulty["min"] as? String, "easy")
        XCTAssertEqual(difficulty["max"] as? String, "hard")
        let weight = try XCTUnwrap(condition["minecraft:weight"] as? [String: Any])
        XCTAssertEqual(weight["default"] as? Int, 100)
        let biomeFilter = try XCTUnwrap(condition["minecraft:biome_filter"] as? [String: Any])
        let allOf = try XCTUnwrap(biomeFilter["all_of"] as? [[String: Any]])
        XCTAssertEqual(allOf.count, 2)
        XCTAssertEqual(allOf[0]["test"] as? String, "has_biome_tag")
        XCTAssertNil(allOf[0]["operator"])
        XCTAssertEqual(allOf[0]["value"] as? String, "monster")
        XCTAssertEqual(allOf[1]["operator"] as? String, "!=")
        XCTAssertEqual(allOf[1]["value"] as? String, "sulfur_caves")
        let brightness = try XCTUnwrap(condition["minecraft:brightness_filter"] as? [String: Any])
        XCTAssertEqual(brightness["min"] as? Int, 0)
        XCTAssertEqual(brightness["max"] as? Int, 7)
        XCTAssertEqual(brightness["adjust_for_weather"] as? Bool, true)
    }

    func testCompilerEmitsBossPhaseAndRewardUsingPinnedEntityPatterns() throws {
        let project = try AddOnProject.materialBossEntitySet(
            materialName: "Azure",
            sourceItem: "minecraft:diamond",
            sourceCount: 4,
            health: 40,
            originalPrompt: "a two-phase Azure boss",
            identity: makeIdentity()
        )
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        let entity = try json(named: "entities/azure_a1b2c3_creature.json", in: behavior)
        let entityBody = try XCTUnwrap(entity["minecraft:entity"] as? [String: Any])
        let components = try XCTUnwrap(entityBody["components"] as? [String: Any])
        let phaseOneAttack = try XCTUnwrap(components["minecraft:attack"] as? [String: Any])
        XCTAssertEqual(phaseOneAttack["damage"] as? Int, 1)
        let boss = try XCTUnwrap(components["minecraft:boss"] as? [String: Any])
        XCTAssertEqual(boss["hud_range"] as? Int, 55)
        XCTAssertEqual(boss["should_darken_sky"] as? Bool, false)

        let componentGroups = try XCTUnwrap(entityBody["component_groups"] as? [String: Any])
        let phaseOne = try XCTUnwrap(componentGroups["azure_a1b2c3_creature_boss_phase_one"] as? [String: Any])
        let phaseOneSensor = try XCTUnwrap(phaseOne["minecraft:environment_sensor"] as? [String: Any])
        let triggers = try XCTUnwrap(phaseOneSensor["triggers"] as? [[String: Any]])
        let phaseTrigger = try XCTUnwrap(triggers.first)
        let filters = try XCTUnwrap(phaseTrigger["filters"] as? [String: Any])
        XCTAssertEqual(filters["test"] as? String, "actor_health")
        XCTAssertEqual(filters["subject"] as? String, "self")
        XCTAssertEqual(filters["operator"] as? String, "<=")
        XCTAssertEqual(filters["value"] as? Int, 20)
        XCTAssertEqual(phaseTrigger["event"] as? String, "craftberry:azure_a1b2c3_creature_boss_phase_two")

        let phaseTwo = try XCTUnwrap(componentGroups["azure_a1b2c3_creature_boss_phase_two"] as? [String: Any])
        let phaseAttack = try XCTUnwrap(phaseTwo["minecraft:attack"] as? [String: Any])
        XCTAssertEqual(phaseAttack["damage"] as? Int, 12)
        let phaseMovement = try XCTUnwrap(phaseTwo["minecraft:movement"] as? [String: Any])
        XCTAssertEqual(phaseMovement["value"] as? Double, 0.45)
        let phaseScale = try XCTUnwrap(phaseTwo["minecraft:scale"] as? [String: Any])
        XCTAssertEqual(phaseScale["value"] as? Double, 1.25)

        let events = try XCTUnwrap(entityBody["events"] as? [String: Any])
        let spawn = try XCTUnwrap(events["minecraft:entity_spawned"] as? [String: Any])
        let spawnAdd = try XCTUnwrap(spawn["add"] as? [String: Any])
        XCTAssertEqual(
            spawnAdd["component_groups"] as? [String],
            ["azure_a1b2c3_creature_adult", "azure_a1b2c3_creature_boss_phase_one"]
        )
        let adultGroup = try XCTUnwrap(componentGroups["azure_a1b2c3_creature_adult"] as? [String: Any])
        let entityLoot = try XCTUnwrap(adultGroup["minecraft:loot"] as? [String: Any])
        XCTAssertEqual(entityLoot["table"] as? String, "loot_tables/entities/azure_a1b2c3_creature.json")
        let phaseEvent = try XCTUnwrap(events["craftberry:azure_a1b2c3_creature_boss_phase_two"] as? [String: Any])
        let phaseAdd = try XCTUnwrap(phaseEvent["add"] as? [String: Any])
        XCTAssertEqual(phaseAdd["component_groups"] as? [String], ["azure_a1b2c3_creature_boss_phase_two"])
        let phaseRemove = try XCTUnwrap(phaseEvent["remove"] as? [String: Any])
        XCTAssertEqual(phaseRemove["component_groups"] as? [String], ["azure_a1b2c3_creature_boss_phase_one"])

        let loot = try json(named: "loot_tables/entities/azure_a1b2c3_creature.json", in: behavior)
        let pools = try XCTUnwrap(loot["pools"] as? [[String: Any]])
        XCTAssertEqual(pools.first?["rolls"] as? Int, 1)
        let entries = try XCTUnwrap(pools.first?["entries"] as? [[String: Any]])
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?["name"] as? String, "craftberry:azure_a1b2c3_ingot")
        XCTAssertEqual(entries.first?["weight"] as? Int, 1)

        let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)
        let localization = try XCTUnwrap(String(data: XCTUnwrap(resources.first { $0.path == "texts/en_US.lang" }).data, encoding: .utf8))
        XCTAssertTrue(localization.contains("entity.craftberry:azure_a1b2c3_creature.name=Azure Boss"))
    }

    func testCompilerEmitsNamespacedBiomeMatchingPinnedSampleShape() throws {
        let project = try AddOnProject.biomeSet(biomeName: "Crimson Dunes", surface: .redSand, originalPrompt: "biome", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "crimson_dunes_a1b2c3_biome_token_behavior.mcpack", in: outer)
        // One biome per file, file name equals the identifier path (biome overview reference).
        let document = try json(named: "biomes/crimson_dunes_a1b2c3_biome.biome.json", in: behavior)
        // Pinned to bedrock-samples 921fafb0 behavior_pack/biomes/plains.biome.json shapes
        // plus the replace_biomes reference (stable without an experiment since 1.21.110).
        XCTAssertEqual(document["format_version"] as? String, "1.26.30")
        let biome = try XCTUnwrap(document["minecraft:biome"] as? [String: Any])
        XCTAssertEqual((biome["description"] as? [String: Any])?["identifier"] as? String, "craftberry:crimson_dunes_a1b2c3_biome")
        let components = try XCTUnwrap(biome["components"] as? [String: Any])
        XCTAssertEqual(Set(components.keys), ["minecraft:climate", "minecraft:overworld_height", "minecraft:replace_biomes", "minecraft:surface_builder", "minecraft:tags"])
        let replacements = try XCTUnwrap((components["minecraft:replace_biomes"] as? [String: Any])?["replacements"] as? [[String: Any]])
        XCTAssertEqual(replacements.count, 1)
        XCTAssertEqual(replacements[0]["dimension"] as? String, "minecraft:overworld")
        let targets = try XCTUnwrap(replacements[0]["targets"] as? [String])
        XCTAssertEqual(targets, ["minecraft:plains", "minecraft:forest"])
        // Bare names do not resolve in the biome registry (Content Log: "No biome found with name:
        // 'plains'"), and the whole biome document is then dropped. Keep every target namespaced.
        XCTAssertTrue(targets.allSatisfy { $0.contains(":") }, "Every replace_biomes target must be a namespaced biome id: \(targets)")
        XCTAssertEqual(replacements[0]["amount"] as? Double, 0.5)
        XCTAssertEqual(replacements[0]["noise_frequency_scale"] as? Double, 25)
        let builder = try XCTUnwrap((components["minecraft:surface_builder"] as? [String: Any])?["builder"] as? [String: Any])
        XCTAssertEqual(builder["type"] as? String, "minecraft:overworld")
        XCTAssertEqual(builder["top_material"] as? String, "minecraft:red_sand")
        XCTAssertEqual(builder["mid_material"] as? String, "minecraft:red_sand")
        XCTAssertEqual(builder["foundation_material"] as? String, "minecraft:stone")
        XCTAssertEqual(builder["sea_material"] as? String, "minecraft:water")
        XCTAssertEqual(builder["sea_floor_material"] as? String, "minecraft:gravel")
        XCTAssertEqual(builder["sea_floor_depth"] as? Int, 7)
        let climate = try XCTUnwrap(components["minecraft:climate"] as? [String: Any])
        XCTAssertEqual(climate["snow_accumulation"] as? [Double], [0.0, 0.125])
        XCTAssertEqual((components["minecraft:tags"] as? [String: Any])?["tags"] as? [String], ["animal", "monster", "overworld"])
        XCTAssertEqual((components["minecraft:overworld_height"] as? [String: Any])?["noise_type"] as? String, "lowlands")
    }

    func testCharmScriptIsByteIdenticalWhenNoDrinksExist() throws {
        let project = try AddOnProject.materialMechanicSet(materialName: "Azure", condition: .sneaking, effect: .jumpBoost, durationSeconds: 15, amplifier: 2, originalPrompt: "charm", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)

        let script = try XCTUnwrap(behavior.first { $0.path == "scripts/main.js" })
        XCTAssertEqual(String(decoding: script.data, as: UTF8.self), """
        // Generated by Craftberry from a reviewed template (@minecraft/server 2.8.0).
        import { world } from "@minecraft/server";

        world.afterEvents.itemUse.subscribe((event) => {
          if (event.itemStack.typeId !== "craftberry:azure_a1b2c3_charm") return;
          const player = event.source;
          if (!player.isSneaking) return;
          player.addEffect("jump_boost", 300, { amplifier: 2 });
        });

        """)

        // Manifest: stable script module and stable @minecraft/server dependency only.
        let manifest = try json(named: "manifest.json", in: behavior)
        let modules = try XCTUnwrap(manifest["modules"] as? [[String: Any]])
        XCTAssertEqual(modules.count, 2)
        XCTAssertEqual(modules[0]["type"] as? String, "data")
        let scriptModule = modules[1]
        XCTAssertEqual(scriptModule["type"] as? String, "script")
        XCTAssertEqual(scriptModule["language"] as? String, "javascript")
        XCTAssertEqual(scriptModule["entry"] as? String, "scripts/main.js")
        XCTAssertEqual(scriptModule["version"] as? [Int], [1, 0, 0])
        let scriptUUID = try XCTUnwrap(scriptModule["uuid"] as? String)
        XCTAssertEqual(scriptUUID, "df000000-0000-4000-8000-000000000002")
        let usedUUIDs = [project.packUUIDs.behaviorHeader, project.packUUIDs.behaviorModule, project.packUUIDs.resourceHeader, project.packUUIDs.resourceModule].map { $0.uuidString.lowercased() }
        XCTAssertFalse(usedUUIDs.contains(scriptUUID))
        let dependencies = try XCTUnwrap(manifest["dependencies"] as? [[String: Any]])
        XCTAssertEqual(dependencies.count, 2)
        XCTAssertEqual(dependencies[0]["uuid"] as? String, "20000000-0000-4000-8000-000000000003")
        XCTAssertEqual(dependencies[0]["version"] as? [Int], [1, 0, 0])
        XCTAssertEqual(dependencies[1]["module_name"] as? String, "@minecraft/server")
        XCTAssertEqual(dependencies[1]["version"] as? String, "2.8.0")
        XCTAssertNil(dependencies[1]["uuid"])
        let manifestText = String(decoding: try XCTUnwrap(behavior.first { $0.path == "manifest.json" }).data, as: UTF8.self)
        XCTAssertFalse(manifestText.contains("beta"), "Experimental or beta script modules are not allowed in the stable profile.")

        // The charm item and its icon exist; the resource pack manifest gets no script entries.
        XCTAssertTrue(behavior.contains { $0.path == "items/azure_a1b2c3_charm.json" })
        let resources = try pack(named: "azure_a1b2c3_ingot_resources.mcpack", in: outer)
        XCTAssertFalse(resources.contains { $0.path.hasPrefix("scripts/") })
        let resourceManifest = try json(named: "manifest.json", in: resources)
        XCTAssertEqual((resourceManifest["modules"] as? [[String: Any]])?.count, 1)
    }

    func testCompilerEmitsMaterialStructureSetWithHutAndFeature() throws {
        let project = try AddOnProject.materialStructureSet(materialName: "Azure", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "hut", identity: makeIdentity())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let outer = try ZipArchiveReader.readEntries(at: result.artifact.url)
        let behavior = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer)
        XCTAssertTrue(behavior.contains { $0.path == "blocks/azure_a1b2c3_block.json" })
        XCTAssertTrue(behavior.contains { $0.path == "structures/craftberry/azure_a1b2c3_hut.mcstructure" })
        XCTAssertTrue(behavior.contains { $0.path == "features/azure_a1b2c3_hut_feature.json" })
        XCTAssertTrue(behavior.contains { $0.path == "feature_rules/azure_a1b2c3_hut_rule.json" })
        let mc = try XCTUnwrap(behavior.first { $0.path == "structures/craftberry/azure_a1b2c3_hut.mcstructure" })
        XCTAssertGreaterThan(mc.data.count, 80)
        let directory2 = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory2) }
        let result2 = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory2)
        let outer2 = try ZipArchiveReader.readEntries(at: result2.artifact.url)
        let behavior2 = try pack(named: "azure_a1b2c3_ingot_behavior.mcpack", in: outer2)
        let mc2 = try XCTUnwrap(behavior2.first { $0.path == "structures/craftberry/azure_a1b2c3_hut.mcstructure" })
        XCTAssertEqual(mc.data, mc2.data)
        let feature = try json(named: "features/azure_a1b2c3_hut_feature.json", in: behavior)
        let structureFeature = try XCTUnwrap(feature["minecraft:structure_template_feature"] as? [String: Any])
        let desc = try XCTUnwrap(structureFeature["description"] as? [String: Any])
        XCTAssertEqual(desc["identifier"] as? String, "craftberry:azure_a1b2c3_hut_feature")
        XCTAssertEqual(structureFeature["structure_name"] as? String, "craftberry:azure_a1b2c3_hut")
        XCTAssertEqual(structureFeature["adjustment_radius"] as? Int, 0)
        let constraints = try XCTUnwrap(structureFeature["constraints"] as? [String: Any])
        XCTAssertNotNil(constraints["grounded"])
        XCTAssertNotNil(constraints["unburied"])
        XCTAssertEqual(feature["format_version"] as? String, "1.13.0")
        let rule = try json(named: "feature_rules/azure_a1b2c3_hut_rule.json", in: behavior)
        let ruleBody = try XCTUnwrap(rule["minecraft:feature_rules"] as? [String: Any])
        let ruleDesc = try XCTUnwrap(ruleBody["description"] as? [String: Any])
        XCTAssertEqual(ruleDesc["identifier"] as? String, "craftberry:azure_a1b2c3_hut_rule")
        XCTAssertEqual(ruleDesc["places_feature"] as? String, "craftberry:azure_a1b2c3_hut_feature")
        XCTAssertEqual(rule["format_version"] as? String, "1.13.0")
        // Scatter extents require maximum greater than minimum (confirmed live: [0,0]
        // fails the rule with "Bad value for extent"). Minimal valid scatter keeps the
        // hut near its station for locate-based verification.
        let distribution = try XCTUnwrap(ruleBody["distribution"] as? [String: Any])
        for axis in ["x", "y", "z"] {
            let scatter = try XCTUnwrap(distribution[axis] as? [String: Any], "missing \(axis) scatter")
            XCTAssertEqual(scatter["extent"] as? [Int], [0, 1], "invalid \(axis) extent")
        }
    }

    private func makeProject() throws -> AddOnProject {
        try AddOnProject.sword(
            displayName: "Azure Sword",
            color: .blue,
            attackBonus: 20,
            durability: 500,
            craftingIngredient: "minecraft:diamond",
            originalPrompt: "A blue diamond sword",
            identity: AddOnProjectIdentity(
                projectID: UUID(uuidString: "10000000-0000-4000-8000-000000000001")!,
                namespace: "craftberry",
                contentSuffix: "a1b2c3",
                packUUIDs: PackUUIDs(
                    behaviorHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000001")!,
                    behaviorModule: UUID(uuidString: "20000000-0000-4000-8000-000000000002")!,
                    resourceHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000003")!,
                    resourceModule: UUID(uuidString: "20000000-0000-4000-8000-000000000004")!
                )
            ),
            profile: .current
        )
    }

    private func makeIdentity() -> AddOnProjectIdentity {
        AddOnProjectIdentity(
            projectID: UUID(uuidString: "10000000-0000-4000-8000-000000000001")!,
            namespace: "craftberry",
            contentSuffix: "a1b2c3",
            packUUIDs: PackUUIDs(
                behaviorHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000001")!,
                behaviorModule: UUID(uuidString: "20000000-0000-4000-8000-000000000002")!,
                resourceHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000003")!,
                resourceModule: UUID(uuidString: "20000000-0000-4000-8000-000000000004")!,
                behaviorScriptModule: UUID(uuidString: "20000000-0000-4000-8000-000000000005")!
            )
        )
    }

    /// A crop block declares no custom component of any spelling.
    ///
    /// The game rejected this document twice, silently, while the block declared one: as the
    /// pre-1.21.90 `minecraft:custom_components` array ("component is not valid from 1.21.90
    /// onward", run 46580983994) and again as a direct namespaced key ("Block definition parsing
    /// failed", no reason line, run 46586446749). Growth is a script timer now, so the document must
    /// stay free of every non-`minecraft:` component key.
    private func assertBlockDeclaresNoCustomComponent(
        components: [String: Any],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertNil(
            components["minecraft:custom_components"],
            "The crop block must not carry minecraft:custom_components; the game rejected it from 1.21.90 onward.",
            file: file,
            line: line
        )
        XCTAssertNil(
            components["minecraft:tags"],
            "The crop block must not carry minecraft:tags under components; the game rejects it with \"child 'minecraft:tags' not valid here.\" (run 46725173143).",
            file: file,
            line: line
        )
        let customKeys = components.keys.filter { !$0.hasPrefix("minecraft:") }.sorted()
        XCTAssertEqual(
            customKeys,
            [],
            "The crop block must declare only built-in `minecraft:` components; found \(customKeys).",
            file: file,
            line: line
        )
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

    private func sourceWorldTemplateEntries() throws -> [ZipArchiveEntry] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Craftberry/Resources/BedrockWorldTemplate", directoryHint: .isDirectory)
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        return try enumerator.compactMap { item in
            guard let url = item as? URL, !url.hasDirectoryPath else { return nil }
            let path = url.path.replacingOccurrences(of: root.path + "/", with: "")
            return ZipArchiveEntry(path: path, data: try Data(contentsOf: url))
        }.sorted { $0.path < $1.path }
    }
}
