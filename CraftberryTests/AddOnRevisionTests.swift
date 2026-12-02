import Foundation
import XCTest
#if canImport(CraftberryCore)
@testable import CraftberryCore
#else
@testable import Craftberry
#endif

final class AddOnRevisionTests: XCTestCase {
    // MARK: - Helpers

    private func testIdentity(suffix: String = "a1b2c3") -> AddOnProjectIdentity {
        AddOnProjectIdentity(
            projectID: UUID(uuidString: "10000000-0000-4000-8000-000000000001")!,
            namespace: "craftberry",
            contentSuffix: suffix,
            packUUIDs: PackUUIDs(
                behaviorHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000001")!,
                behaviorModule: UUID(uuidString: "20000000-0000-4000-8000-000000000002")!,
                resourceHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000003")!,
                resourceModule: UUID(uuidString: "20000000-0000-4000-8000-000000000004")!
            )
        )
    }

    private func makeSwordProject(displayName: String = "Azure Sword", attack: Int = 10, identity: AddOnProjectIdentity? = nil) throws -> AddOnProject {
        try AddOnProject.sword(
            displayName: displayName,
            color: .blue,
            attackBonus: attack,
            durability: 500,
            craftingIngredient: "minecraft:diamond",
            originalPrompt: "prompt \(displayName)",
            identity: identity ?? testIdentity()
        )
    }

    private func makeMaterialProject(material: String = "Azure") throws -> AddOnProject {
        try AddOnProject.materialSwordSet(materialName: material, sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "material \(material)", identity: testIdentity())
    }

    private func projectScratchDirectory() throws -> URL {
        let worktreeRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let scratchRoot = worktreeRoot.appending(path: ".scratch", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: scratchRoot, withIntermediateDirectories: true)
        let directory = scratchRoot.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func settingItemDisplayName(_ name: String, in project: AddOnProject) -> AddOnProject {
        let content = project.content.map { node in
            guard case .item(let item) = node else { return node }
            return AddOnContentNode.item(ItemDefinition(
                id: item.id,
                displayName: name,
                menuCategory: item.menuCategory,
                menuGroup: item.menuGroup,
                traits: item.traits,
                visualResourceID: item.visualResourceID
            ))
        }
        return AddOnProject(
            schemaVersion: project.schemaVersion,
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

    // MARK: - Sidecar round-trip

    func testSidecarRoundTripPreservesIdentityAndContent() throws {
        let project = try makeSwordProject()
        let data = try JSONEncoder().encode(project)
        let decoded = try JSONDecoder().decode(AddOnProject.self, from: data)
        XCTAssertEqual(decoded, project)
        XCTAssertEqual(decoded.id, project.id)
        XCTAssertEqual(decoded.packUUIDs, project.packUUIDs)
        XCTAssertEqual(decoded.buildVersion, VersionTriplet(major: 1, minor: 0, patch: 0))
    }

    func testProjectStoreRoundTripViaFile() throws {
        let project = try makeSwordProject()
        let directory = try projectScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let compiler = BedrockAddOnCompiler()
        _ = try compiler.compile(project: project, profile: .current, outputDirectory: directory)
        let sidecarURL = AddOnProjectStore.sidecarURL(for: project.id, in: directory)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sidecarURL.path))
        let loaded = try AddOnProjectStore.load(from: sidecarURL)
        XCTAssertEqual(loaded, project)
        let loadedByID = try AddOnProjectStore.load(for: project.id, in: directory)
        XCTAssertEqual(loadedByID, project)
    }

    func testLoadProjectMigratesKnownLegacyProfileWithoutRewritingSourceSidecar() throws {
        let project = try makeSwordProject()
        let legacy = AddOnProject(
            schemaVersion: 1,
            id: project.id,
            namespace: project.namespace,
            displayName: project.displayName,
            shortDescription: project.shortDescription,
            packUUIDs: project.packUUIDs,
            buildVersion: project.buildVersion,
            targetProfileID: "bedrock-stable-1.21.80",
            originalPrompt: project.originalPrompt,
            content: project.content
        )
        let directory = try projectScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sidecarURL = directory.appending(path: "legacy-project.json")
        try AddOnProjectStore.save(legacy, to: sidecarURL)
        let originalData = try Data(contentsOf: sidecarURL)

        let migrated = try AddOnRevisionService().loadProject(from: sidecarURL)

        XCTAssertEqual(migrated.schemaVersion, AddOnProject.currentSchemaVersion)
        XCTAssertEqual(migrated.targetProfileID, BedrockContentProfile.current.id)
        XCTAssertEqual(migrated.id, legacy.id)
        XCTAssertEqual(migrated.packUUIDs, legacy.packUUIDs)
        XCTAssertEqual(migrated.content, legacy.content)
        XCTAssertEqual(try Data(contentsOf: sidecarURL), originalData)
    }

    func testMigrationAndRevisionKeepImportedPixelsByteForByteWithStableIdentities() async throws {
        let base = try makeSwordProject()
        let importedPixels = Data((0..<(32 * 32 * 4)).map { UInt8($0 % 251) })
        let withTexture = AddOnProject(
            schemaVersion: 1,
            id: base.id,
            namespace: base.namespace,
            displayName: base.displayName,
            shortDescription: base.shortDescription,
            packUUIDs: base.packUUIDs,
            buildVersion: base.buildVersion,
            targetProfileID: "bedrock-stable-1.21.80",
            originalPrompt: base.originalPrompt,
            content: base.content.map { node in
                guard case .visualResource(let visual) = node, visual.kind == .swordPixelArt else { return node }
                return .visualResource(VisualResource(id: visual.id, kind: visual.kind, color: visual.color, customPixels: importedPixels))
            }
        )
        let directory = try projectScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sidecarURL = directory.appending(path: "legacy-textured.json")
        try AddOnProjectStore.save(withTexture, to: sidecarURL)
        let service = AddOnRevisionService()

        let migrated = try service.loadProject(from: sidecarURL)
        XCTAssertEqual(migrated.visualResources.first { $0.kind == .swordPixelArt }?.customPixels, importedPixels)

        let ephemeralIdentity = AddOnProjectIdentity(
            projectID: UUID(),
            namespace: "generated",
            contentSuffix: "zz99zz",
            packUUIDs: PackUUIDs(behaviorHeader: UUID(), behaviorModule: UUID(), resourceHeader: UUID(), resourceModule: UUID())
        )
        let draft = try makeSwordProject(identity: ephemeralIdentity)
        let result = try await service.reviseWithDraft(
            baseProject: migrated,
            draft: draft,
            newPrompt: "keep the same sword",
            outputDirectory: directory
        )

        XCTAssertEqual(result.project.content.map(\.contentID), migrated.content.map(\.contentID))
        XCTAssertEqual(result.project.visualResources.first { $0.kind == .swordPixelArt }?.customPixels, importedPixels)
    }

    func testFailedLegacyMigrationLeavesOriginalSidecarRecoverable() throws {
        let project = try makeSwordProject()
        let invalidLegacy = AddOnProject(
            schemaVersion: 1,
            id: project.id,
            namespace: project.namespace,
            displayName: project.displayName,
            shortDescription: project.shortDescription,
            packUUIDs: project.packUUIDs,
            buildVersion: project.buildVersion,
            targetProfileID: "bedrock-stable-1.21.80",
            originalPrompt: project.originalPrompt,
            content: project.content + [.item(try XCTUnwrap(project.items.first))]
        )
        let directory = try projectScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sidecarURL = AddOnProjectStore.sidecarURL(for: invalidLegacy.id, in: directory)
        try AddOnProjectStore.save(invalidLegacy, to: sidecarURL)
        let originalData = try Data(contentsOf: sidecarURL)

        XCTAssertThrowsError(try AddOnRevisionService().loadProject(from: sidecarURL))
        XCTAssertEqual(try Data(contentsOf: sidecarURL), originalData)
    }

    func testMigratedLegacyProjectCanBuildARevisionWithTheSameProjectAndPackIdentity() async throws {
        let base = try makeSwordProject()
        let legacy = AddOnProject(
            schemaVersion: 1,
            id: base.id,
            namespace: base.namespace,
            displayName: base.displayName,
            shortDescription: base.shortDescription,
            packUUIDs: base.packUUIDs,
            buildVersion: base.buildVersion,
            targetProfileID: "bedrock-stable-1.21.80",
            originalPrompt: base.originalPrompt,
            content: base.content
        )
        let directory = try projectScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try AddOnProjectStore.save(legacy, to: AddOnProjectStore.sidecarURL(for: legacy.id, in: directory))
        let service = AddOnRevisionService()
        let loaded = try service.loadProject(for: base.id, in: directory)
        let draftIdentity = AddOnProjectIdentity(
            projectID: UUID(),
            namespace: "generated",
            contentSuffix: "zz99zz",
            packUUIDs: PackUUIDs(behaviorHeader: UUID(), behaviorModule: UUID(), resourceHeader: UUID(), resourceModule: UUID())
        )
        let draft = try makeSwordProject(identity: draftIdentity)

        let result = try await service.reviseWithDraft(
            baseProject: loaded,
            draft: draft,
            newPrompt: "rebuild this migrated sword",
            outputDirectory: directory
        )

        XCTAssertEqual(result.project.id, legacy.id)
        XCTAssertEqual(result.project.packUUIDs, legacy.packUUIDs)
        XCTAssertEqual(result.project.buildVersion, legacy.buildVersion.nextPatch())
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.compilationResult.artifact.url.path))
        let saved = try AddOnProjectStore.load(for: legacy.id, in: directory)
        XCTAssertEqual(saved.id, legacy.id)
        XCTAssertEqual(saved.packUUIDs, legacy.packUUIDs)
        XCTAssertEqual(saved.schemaVersion, AddOnProject.currentSchemaVersion)
        XCTAssertEqual(saved.targetProfileID, BedrockContentProfile.current.id)
    }

    // MARK: - Version increment

    func testSidecarLargerThanTheSizeLimitIsRejectedBeforeDecoding() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let sidecarURL = directory.appending(path: "project.json")
        let oversizedBytes = AddOnProjectStore.maximumSidecarBytes + 1
        try Data(count: oversizedBytes).write(to: sidecarURL)

        XCTAssertThrowsError(try AddOnProjectStore.load(from: sidecarURL)) { error in
            guard case AddOnProjectStoreError.sidecarTooLarge(let bytes, let limit) = error else {
                return XCTFail("Expected the size limit to reject the file, got \(error)")
            }
            XCTAssertEqual(bytes, oversizedBytes)
            XCTAssertEqual(limit, AddOnProjectStore.maximumSidecarBytes)
        }
    }

    func testVersionIncrementBumpsPatch() {
        let v = VersionTriplet(major: 1, minor: 0, patch: 0)
        XCTAssertEqual(v.nextPatch(), VersionTriplet(major: 1, minor: 0, patch: 1))
        XCTAssertEqual(VersionTriplet(major: 1, minor: 2, patch: 9).nextPatch(), VersionTriplet(major: 1, minor: 2, patch: 10))
    }

    func testRevisionBumpsVersion() async throws {
        let base = try makeSwordProject()
        let draft = try makeSwordProject(displayName: "Azure Sword", attack: 20)
        let service = AddOnRevisionService()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try await service.reviseWithDraft(baseProject: base, draft: draft, newPrompt: "make it stronger", outputDirectory: directory)
        XCTAssertEqual(result.project.buildVersion, VersionTriplet(major: 1, minor: 0, patch: 1))
        XCTAssertEqual(result.project.id, base.id)
        XCTAssertEqual(result.project.namespace, base.namespace)
        XCTAssertEqual(result.project.packUUIDs, base.packUUIDs)
    }

    func testSuccessiveRevisionsIncrementMonotonically() async throws {
        let base = try makeSwordProject()
        let draft1 = try makeSwordProject(displayName: "Azure Sword", attack: 15)
        let draft2 = try makeSwordProject(displayName: "Azure Sword", attack: 20)
        let service = AddOnRevisionService()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let r1 = try await service.reviseWithDraft(baseProject: base, draft: draft1, newPrompt: "revision 1", outputDirectory: directory)
        let r2 = try await service.reviseWithDraft(baseProject: r1.project, draft: draft2, newPrompt: "revision 2", outputDirectory: directory)
        XCTAssertEqual(r1.project.buildVersion, VersionTriplet(major: 1, minor: 0, patch: 1))
        XCTAssertEqual(r2.project.buildVersion, VersionTriplet(major: 1, minor: 0, patch: 2))
    }

    // MARK: - Identity preservation

    func testRevisionPreservesStableIdentity() async throws {
        let base = try makeSwordProject()
        // Draft generated with a different ephemeral identity must still be rewritten to base identity.
        let ephemeralIdentity = AddOnProjectIdentity(
            projectID: UUID(),
            namespace: "other",
            contentSuffix: "zz99zz",
            packUUIDs: PackUUIDs(
                behaviorHeader: UUID(), behaviorModule: UUID(), resourceHeader: UUID(), resourceModule: UUID()
            )
        )
        let draft = try makeSwordProject(displayName: "Ember Blade", attack: 12, identity: ephemeralIdentity)
        let service = AddOnRevisionService()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try await service.reviseWithDraft(baseProject: base, draft: draft, newPrompt: "ember", outputDirectory: directory)
        XCTAssertEqual(result.project.id, base.id)
        XCTAssertEqual(result.project.namespace, base.namespace)
        XCTAssertEqual(result.project.packUUIDs, base.packUUIDs)
        // Build version bumped, not copied from draft.
        XCTAssertNotEqual(result.project.buildVersion, draft.buildVersion)
    }

    func testRevisionPreservesIdentitiesForSemanticallyUnchangedContent() async throws {
        let base = try makeSwordProject()
        let ephemeralIdentity = AddOnProjectIdentity(
            projectID: UUID(),
            namespace: "generated",
            contentSuffix: "zz99zz",
            packUUIDs: PackUUIDs(behaviorHeader: UUID(), behaviorModule: UUID(), resourceHeader: UUID(), resourceModule: UUID())
        )
        let draft = try makeSwordProject(identity: ephemeralIdentity)
        let directory = try projectScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try await AddOnRevisionService().reviseWithDraft(
            baseProject: base,
            draft: draft,
            newPrompt: "keep the same sword",
            outputDirectory: directory
        )

        XCTAssertTrue(result.changeSummary.isEmpty)
        XCTAssertEqual(result.project.content.map(\.contentID), base.content.map(\.contentID))
        XCTAssertEqual(result.project.items.first?.visualResourceID, base.items.first?.visualResourceID)
        XCTAssertEqual(result.project.recipes.first?.result.item, base.recipes.first?.result.item)
    }

    func testRevisionDoesNotRewriteDisplayTextThatMatchesADraftContentID() async throws {
        let ephemeralIdentity = AddOnProjectIdentity(
            projectID: UUID(),
            namespace: "generated",
            contentSuffix: "zz99zz",
            packUUIDs: PackUUIDs(behaviorHeader: UUID(), behaviorModule: UUID(), resourceHeader: UUID(), resourceModule: UUID())
        )
        let draftWithoutDisplayOverride = try makeSwordProject(identity: ephemeralIdentity)
        let displayName = try XCTUnwrap(draftWithoutDisplayOverride.items.first?.id.rawValue)
        let base = settingItemDisplayName(displayName, in: try makeSwordProject())
        let draft = settingItemDisplayName(displayName, in: draftWithoutDisplayOverride)
        let directory = try projectScratchDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try await AddOnRevisionService().reviseWithDraft(
            baseProject: base,
            draft: draft,
            newPrompt: "keep the same sword",
            outputDirectory: directory
        )

        XCTAssertEqual(result.project.items.first?.displayName, displayName)
        XCTAssertEqual(result.project.content.map(\.contentID), base.content.map(\.contentID))
    }


    func testRevisionFromLegacySwordToCropUsesDraftScriptUUID() async throws {
        let base = try makeSwordProject()
        let draft = try AddOnProject.materialCropSet(
            materialName: "Turnip",
            originalPrompt: "Turnip crop",
            identity: testIdentity()
        )
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try await AddOnRevisionService().reviseWithDraft(
            baseProject: base,
            draft: draft,
            newPrompt: "Turn this sword into a crop",
            outputDirectory: directory
        )

        XCTAssertEqual(result.project.packUUIDs.behaviorHeader, base.packUUIDs.behaviorHeader)
        XCTAssertEqual(result.project.packUUIDs.behaviorModule, base.packUUIDs.behaviorModule)
        XCTAssertEqual(result.project.packUUIDs.resourceHeader, base.packUUIDs.resourceHeader)
        XCTAssertEqual(result.project.packUUIDs.resourceModule, base.packUUIDs.resourceModule)
        XCTAssertEqual(result.project.packUUIDs.behaviorScriptModule, draft.packUUIDs.behaviorScriptModule)
    }


    func testRevisionFromLegacySwordToCropPreservesExistingScriptUUID() async throws {
        let originalBase = try makeSwordProject()
        let existingScriptUUID = UUID(uuidString: "20000000-0000-4000-8000-000000000099")!
        let base = AddOnProject(
            id: originalBase.id,
            namespace: originalBase.namespace,
            displayName: originalBase.displayName,
            packUUIDs: PackUUIDs(
                behaviorHeader: originalBase.packUUIDs.behaviorHeader,
                behaviorModule: originalBase.packUUIDs.behaviorModule,
                resourceHeader: originalBase.packUUIDs.resourceHeader,
                resourceModule: originalBase.packUUIDs.resourceModule,
                behaviorScriptModule: existingScriptUUID
            ),
            buildVersion: originalBase.buildVersion,
            targetProfileID: originalBase.targetProfileID,
            originalPrompt: originalBase.originalPrompt,
            content: originalBase.content
        )
        let draft = try AddOnProject.materialCropSet(
            materialName: "Turnip",
            originalPrompt: "Turnip crop",
            identity: testIdentity()
        )
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try await AddOnRevisionService().reviseWithDraft(
            baseProject: base,
            draft: draft,
            newPrompt: "Turn this sword into a crop",
            outputDirectory: directory
        )

        XCTAssertEqual(result.project.packUUIDs.behaviorScriptModule, existingScriptUUID)
    }

    // MARK: - Change summary

    func testChangeSummaryDetectsAddedAndRemoved() {
        let old: [AddOnContentNode] = [
            .item(ItemDefinition(id: ContentID("a"), displayName: "A", menuCategory: .equipment, menuGroup: "minecraft:itemGroup.name.sword", traits: ItemTraits(), visualResourceID: ContentID("a"))),
            .visualResource(VisualResource(id: ContentID("a"), kind: .swordPixelArt, color: .blue))
        ]
        let new: [AddOnContentNode] = [
            .item(ItemDefinition(id: ContentID("b"), displayName: "B", menuCategory: .equipment, menuGroup: "minecraft:itemGroup.name.sword", traits: ItemTraits(), visualResourceID: ContentID("b"))),
            .visualResource(VisualResource(id: ContentID("b"), kind: .swordPixelArt, color: .red))
        ]
        let summary = ChangeSummary.diff(old: old, new: new)
        XCTAssertEqual(summary.added.count, 2)
        XCTAssertEqual(summary.removed.count, 2)
        XCTAssertTrue(summary.modified.isEmpty)
    }

    func testChangeSummaryDetectsModifiedNode() throws {
        let base = try makeSwordProject(displayName: "Azure Sword", attack: 10)
        let draft = try makeSwordProject(displayName: "Azure Sword", attack: 20)
        // Same ID, different trait -> modified.
        let summary = ChangeSummary.diff(old: base.content, new: draft.content)
        // The item with same ID should appear as modified, not added/removed.
        XCTAssertTrue(summary.added.isEmpty)
        XCTAssertTrue(summary.removed.isEmpty)
        XCTAssertEqual(summary.modified.count, 1)
        XCTAssertEqual(summary.modified.first?.id, ContentID("azure_sword_a1b2c3"))
    }

    func testRevisionPreservesImportedPixelsForTheSameVisualKind() async throws {
        let base = try AddOnProject.materialSwordSet(
            materialName: "Azure",
            sourceItem: "minecraft:diamond",
            sourceCount: 4,
            originalPrompt: "Azure sword",
            identity: testIdentity()
        )
        let importedPixels = Data(repeating: 127, count: 32 * 32 * 4)
        let baseWithTexture = AddOnProject(
            id: base.id,
            namespace: base.namespace,
            displayName: base.displayName,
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
        let draft = try AddOnProject.materialSwordSet(
            materialName: "Azure",
            sourceItem: "minecraft:diamond",
            sourceCount: 4,
            originalPrompt: "Azure sword with a new name",
            identity: testIdentity(suffix: "d4e5f6")
        )
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try await AddOnRevisionService().reviseWithDraft(
            baseProject: baseWithTexture,
            draft: draft,
            newPrompt: "Azure sword with a new name",
            outputDirectory: directory
        )

        XCTAssertEqual(result.project.visualResources.first(where: { $0.kind == .swordPixelArt })?.customPixels, importedPixels)
        let reopenedProject = try AddOnProjectStore.load(from: result.compilationResult.artifact.projectSidecarURL)
        XCTAssertEqual(reopenedProject.visualResources.first(where: { $0.kind == .swordPixelArt })?.customPixels, importedPixels)
        let outer = try ZipArchiveReader.readEntries(at: result.compilationResult.artifact.url)
        let resourcePackEntry = try XCTUnwrap(outer.first { $0.path.hasSuffix("_resources.mcpack") })
        let resources = try ZipArchiveReader.readEntries(data: resourcePackEntry.data)
        let texture = try XCTUnwrap(resources.first { $0.path.hasSuffix("_sword.png") })
        let visual = try XCTUnwrap(result.project.visualResources.first { $0.kind == .swordPixelArt })
        XCTAssertEqual(texture.data, PixelArtTextureRenderer.render(visual))
    }

    func testRevisionDoesNotTransferImportedPixelsWhenBaseHasSameKindSibling() async throws {
        let base = try AddOnProject.materialSwordSet(
            materialName: "Azure",
            sourceItem: "minecraft:diamond",
            sourceCount: 4,
            originalPrompt: "Azure sword",
            identity: testIdentity()
        )
        let importedPixels = Data(repeating: 127, count: 32 * 32 * 4)
        var baseContent = base.content.map { node in
            guard case .visualResource(let visual) = node, visual.kind == .swordPixelArt else { return node }
            return .visualResource(VisualResource(
                id: visual.id,
                kind: visual.kind,
                color: visual.color,
                customPixels: importedPixels
            ))
        }
        baseContent.append(.visualResource(VisualResource(
            id: ContentID("spare_sword_art"),
            kind: .swordPixelArt,
            color: .red
        )))
        let ambiguousBase = AddOnProject(
            id: base.id,
            namespace: base.namespace,
            displayName: base.displayName,
            packUUIDs: base.packUUIDs,
            buildVersion: base.buildVersion,
            targetProfileID: base.targetProfileID,
            originalPrompt: base.originalPrompt,
            content: baseContent
        )
        let draft = try AddOnProject.materialSwordSet(
            materialName: "Azure",
            sourceItem: "minecraft:diamond",
            sourceCount: 4,
            originalPrompt: "Azure sword revision",
            identity: testIdentity(suffix: "d4e5f6")
        )
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try await AddOnRevisionService().reviseWithDraft(
            baseProject: ambiguousBase,
            draft: draft,
            newPrompt: "Azure sword revision",
            outputDirectory: directory
        )

        let revisedSword = try XCTUnwrap(result.project.visualResources.first { $0.kind == .swordPixelArt })
        XCTAssertNil(revisedSword.customPixels, "Imported art must not be guessed across same-kind base resources")
    }

    func testValidatorRejectsMalformedImportedPixelData() throws {
        let base = try makeMaterialProject()
        let invalid = AddOnProject(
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
                    customPixels: Data([1, 2, 3])
                ))
            }
        )

        let report = AddOnProjectValidator.validate(invalid, profile: .current)

        XCTAssertTrue(report.errors.contains { $0.code == "invalid_imported_visual_pixels" })
    }

    func testChangeSummaryForMaterialRenameShowsAddedRemoved() throws {
        let base = try makeMaterialProject(material: "Azure")
        let draft = try makeMaterialProject(material: "Ember")
        let summary = ChangeSummary.diff(old: base.content, new: draft.content)
        // All IDs change when material name changes, so expect all added/removed.
        XCTAssertFalse(summary.added.isEmpty)
        XCTAssertFalse(summary.removed.isEmpty)
        XCTAssertTrue(summary.modified.isEmpty)
        // Added IDs should contain ember, removed should contain azure.
        XCTAssertTrue(summary.added.contains { $0.contentID.rawValue.contains("ember") })
        XCTAssertTrue(summary.removed.contains { $0.contentID.rawValue.contains("azure") })
    }

    // MARK: - No partial write on failure

    func testNoPartialWriteWhenValidationFails() async throws {
        let base = try makeSwordProject()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let compiler = BedrockAddOnCompiler()
        _ = try compiler.compile(project: base, profile: .current, outputDirectory: directory)
        let sidecarURL = AddOnProjectStore.sidecarURL(for: base.id, in: directory)
        let originalData = try Data(contentsOf: sidecarURL)

        // Create an invalid draft: duplicate item IDs.
        let invalidItem = base.items[0]
        let invalidDraft = AddOnProject(
            id: UUID(),
            namespace: "craftberry",
            displayName: "Invalid",
            packUUIDs: testIdentity().packUUIDs,
            buildVersion: VersionTriplet(major: 1, minor: 0, patch: 0),
            targetProfileID: BedrockContentProfile.current.id,
            originalPrompt: "invalid",
            content: base.content + [.item(invalidItem)]
        )
        let service = AddOnRevisionService()

        do {
            _ = try await service.reviseWithDraft(baseProject: base, draft: invalidDraft, newPrompt: "invalid revision", outputDirectory: directory)
            XCTFail("Expected validation failure")
        } catch let error as RevisionError {
            guard case .validationFailed = error else { return XCTFail("Wrong error \(error)") }
        }

        // Sidecar must be unchanged.
        let afterData = try Data(contentsOf: sidecarURL)
        XCTAssertEqual(originalData, afterData)
        // No bumped build directory created.
        let bumped = directory
            .appending(path: base.id.uuidString.lowercased(), directoryHint: .isDirectory)
            .appending(path: "builds/1.0.1", directoryHint: .isDirectory)
        XCTAssertFalse(FileManager.default.fileExists(atPath: bumped.path))
    }

    func testNoPartialWriteWhenCompileFails() async throws {
        let base = try makeSwordProject()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let compiler = BedrockAddOnCompiler()
        _ = try compiler.compile(project: base, profile: .current, outputDirectory: directory)
        let sidecarURL = AddOnProjectStore.sidecarURL(for: base.id, in: directory)
        let originalData = try Data(contentsOf: sidecarURL)

        let draft = try makeSwordProject(displayName: "Azure Sword", attack: 12)
        let failingCompiler = FailingCompiler()
        let service = AddOnRevisionService(compiler: failingCompiler)

        do {
            _ = try await service.reviseWithDraft(baseProject: base, draft: draft, newPrompt: "will fail compile", outputDirectory: directory)
            XCTFail("Expected compile failure")
        } catch {}

        // Original sidecar restored.
        let afterData = try Data(contentsOf: sidecarURL)
        XCTAssertEqual(originalData, afterData)
        let bumped = directory
            .appending(path: base.id.uuidString.lowercased(), directoryHint: .isDirectory)
            .appending(path: "builds/1.0.1", directoryHint: .isDirectory)
        XCTAssertFalse(FileManager.default.fileExists(atPath: bumped.path))
    }

    // MARK: - Fake client flows

    func testReviseWithFakeClientReadyFlow() async throws {
        let base = try makeSwordProject()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        // Seed sidecar via initial compile so revise can load if needed.
        _ = try BedrockAddOnCompiler().compile(project: base, profile: .current, outputDirectory: directory)

        let draft = try AddOnProject.materialSwordSet(materialName: "Ember", sourceItem: "minecraft:diamond", sourceCount: 4, originalPrompt: "ember set", identity: testIdentity(suffix: "zzzzzz"))
        let client = FakeLLMClient(result: .success(ProjectGeneration(outcome: .ready, message: "Ready", project: draft)))
        let service = AddOnRevisionService()
        let result = try await service.revise(baseProject: base, newPrompt: "make ember set", client: client, outputDirectory: directory)
        XCTAssertEqual(result.project.id, base.id)
        XCTAssertEqual(result.project.buildVersion, VersionTriplet(major: 1, minor: 0, patch: 1))
        XCTAssertFalse(result.changeSummary.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.compilationResult.artifact.url.path))
    }

    func testReviseWithFakeClientUnsupportedFlowThrows() async throws {
        let base = try makeSwordProject()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let client = FakeLLMClient(result: .success(ProjectGeneration(outcome: .unsupported, message: "Cannot do that", project: nil)))
        let service = AddOnRevisionService()
        do {
            _ = try await service.revise(baseProject: base, newPrompt: "unsupported", client: client, outputDirectory: directory)
            XCTFail("Expected unsupported error")
        } catch let error as RevisionError {
            XCTAssertEqual(error, .unsupported("Cannot do that"))
        }
        // No write on unsupported.
        let sidecarURL = AddOnProjectStore.sidecarURL(for: base.id, in: directory)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sidecarURL.path))
    }

    func testReviseWithFakeClientFailurePropagates() async throws {
        let base = try makeSwordProject()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let client = FakeLLMClient(result: .failure(TestError.network))
        let service = AddOnRevisionService()
        do {
            _ = try await service.revise(baseProject: base, newPrompt: "will fail", client: client, outputDirectory: directory)
            XCTFail("Expected throw")
        } catch let error as TestError {
            XCTAssertEqual(error, .network)
        }
    }

    func testLoadProjectFromSidecarURL() throws {
        let project = try makeSwordProject()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = try BedrockAddOnCompiler().compile(project: project, profile: .current, outputDirectory: directory)
        let sidecarURL = AddOnProjectStore.sidecarURL(for: project.id, in: directory)
        let loaded = try AddOnProjectStore.load(from: sidecarURL)
        XCTAssertEqual(loaded, project)
    }
    // MARK: - Device migration evidence

    /// The committed schema-1 sidecar the device scenario opens. It ships in the Debug
    /// app bundle (Release excludes it) and the device run opens a copy of it.
    private func committedLegacyFixtureURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Craftberry/Resources/LegacyProjectSchema1.json")
    }

    private func stagedLegacyFixture() throws -> (outputDirectory: URL, sourceURL: URL, sourceData: Data, fixture: AddOnProject) {
        let sourceDirectory = try projectScratchDirectory()
        let outputDirectory = try projectScratchDirectory()
        let sourceURL = sourceDirectory.appending(path: "legacy-project-schema1.json")
        try FileManager.default.copyItem(at: committedLegacyFixtureURL(), to: sourceURL)
        return (outputDirectory, sourceURL, try Data(contentsOf: sourceURL), try AddOnProjectStore.load(from: committedLegacyFixtureURL()))
    }

    func testCommittedLegacyFixtureStillMigratesAndRoundTripsUnchanged() throws {
        let fixtureURL = committedLegacyFixtureURL()
        let fixture = try AddOnProjectStore.load(from: fixtureURL)

        XCTAssertEqual(fixture.schemaVersion, 1, "The device fixture must stay on the oldest accepted schema.")
        XCTAssertEqual(fixture.targetProfileID, "bedrock-stable-1.21.80")
        XCTAssertEqual(fixture.displayName, "Saved Cyan Sword")
        XCTAssertEqual(fixture.visualResources.first { $0.kind == .swordPixelArt }?.customPixels?.count, 32 * 32 * 4)
        // Byte equality keeps the fixture producible by the app's own encoder: a new
        // sidecar field fails here, before the phone run finds it.
        XCTAssertEqual(try BedrockDocumentEncoder.encode(fixture), try Data(contentsOf: fixtureURL))

        let migrated = try AddOnRevisionService().loadProject(from: fixtureURL)
        XCTAssertEqual(migrated.schemaVersion, AddOnProject.currentSchemaVersion)
        XCTAssertEqual(migrated.targetProfileID, BedrockContentProfile.current.id)
        XCTAssertEqual(
            migrated.visualResources.first { $0.kind == .swordPixelArt }?.customPixels,
            fixture.visualResources.first { $0.kind == .swordPixelArt }?.customPixels
        )
    }

    func testMigrationEvidenceProvesSourceIntactAndImportedTextureInRebuiltPack() async throws {
        let staged = try stagedLegacyFixture()
        defer { try? FileManager.default.removeItem(at: staged.outputDirectory) }
        let service = AddOnRevisionService()
        let migrated = try service.loadProject(from: staged.sourceURL)
        let result = try await service.reviseWithDraft(
            baseProject: migrated,
            draft: try makeSwordProject(displayName: "Cyan Test Sword", attack: 20),
            newPrompt: "Increase the sword's damage",
            outputDirectory: staged.outputDirectory
        )

        let evidence = ProjectMigrationEvidence.verify(
            fixture: staged.fixture,
            sourceSidecarURL: staged.sourceURL,
            originalSidecarData: staged.sourceData,
            revisedProject: result.project,
            artifactURL: result.compilationResult.artifact.url
        )

        XCTAssertEqual(evidence.fixtureSchemaVersion, 1)
        XCTAssertTrue(evidence.originalSidecarIntact)
        XCTAssertTrue(evidence.importedTexturePresentInBuild)
        XCTAssertTrue(evidence.packIdentityStable)
        XCTAssertEqual(evidence.buildVersion, "1.0.1")
        XCTAssertEqual(
            evidence.revisionDescription,
            "schema=1 original-intact=true texture-in-build=true packs-stable=true version=1.0.1"
        )
    }

    func testMigrationEvidenceReportsTextureMissingWhenTheBuildDroppedImportedPixels() async throws {
        let staged = try stagedLegacyFixture()
        defer { try? FileManager.default.removeItem(at: staged.outputDirectory) }
        let migrated = try AddOnRevisionService().loadProject(from: staged.sourceURL)
        let stripped = AddOnProject(
            schemaVersion: migrated.schemaVersion,
            id: migrated.id,
            namespace: migrated.namespace,
            displayName: migrated.displayName,
            shortDescription: migrated.shortDescription,
            packUUIDs: migrated.packUUIDs,
            buildVersion: migrated.buildVersion,
            targetProfileID: migrated.targetProfileID,
            originalPrompt: migrated.originalPrompt,
            content: migrated.content.map { node in
                guard case .visualResource(let visual) = node, visual.kind == .swordPixelArt else { return node }
                return .visualResource(VisualResource(id: visual.id, kind: visual.kind, color: visual.color))
            }
        )
        let compiled = try BedrockAddOnCompiler().compile(
            project: stripped,
            profile: .current,
            outputDirectory: staged.outputDirectory
        )

        let evidence = ProjectMigrationEvidence.verify(
            fixture: staged.fixture,
            sourceSidecarURL: staged.sourceURL,
            originalSidecarData: staged.sourceData,
            revisedProject: stripped,
            artifactURL: compiled.artifact.url
        )

        XCTAssertFalse(evidence.importedTexturePresentInBuild)
        XCTAssertTrue(evidence.originalSidecarIntact)
    }

    func testMigrationEvidenceReportsARewrittenSourceSidecarAsNotIntact() throws {
        let staged = try stagedLegacyFixture()
        defer { try? FileManager.default.removeItem(at: staged.outputDirectory) }
        try Data("{}".utf8).write(to: staged.sourceURL)

        let evidence = ProjectMigrationEvidence.verify(
            fixture: staged.fixture,
            sourceSidecarURL: staged.sourceURL,
            originalSidecarData: staged.sourceData,
            revisedProject: staged.fixture,
            artifactURL: staged.outputDirectory.appending(path: "missing.mcaddon")
        )

        XCTAssertFalse(evidence.originalSidecarIntact)
        XCTAssertFalse(evidence.importedTexturePresentInBuild)
    }
}

// MARK: - Test doubles

private enum TestError: LocalizedError, Equatable {
    case network
    var errorDescription: String? { "network" }
}

private enum FakeLLMResult: Sendable {
    case success(ProjectGeneration)
    case failure(TestError)
}

private struct FakeLLMClient: LLMClient {
    let result: FakeLLMResult
    func generateProject(from prompt: String) async throws -> ProjectGeneration {
        switch result {
        case .success(let gen): return gen
        case .failure(let err): throw err
        }
    }
}

private struct FailingCompiler: AddOnCompiling {
    func compile(project: AddOnProject, profile: BedrockContentProfile, outputDirectory: URL) throws -> BedrockCompilationResult {
        throw TestError.network
    }
}
