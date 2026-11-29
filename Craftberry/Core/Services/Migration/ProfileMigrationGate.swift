import Foundation

public enum ProfileMigrationError: LocalizedError, Equatable {
    case incompatibleProfile(expected: String, found: String)
    case unsupportedSchema(Int)
    case migrationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .incompatibleProfile(let expected, let found):
            "Project targets profile \(found), expected \(expected). Migrate before compiling."
        case .unsupportedSchema(let version):
            "Project schema version \(version) is newer than this app supports."
        case .migrationFailed(let detail): "Migration failed: \(detail)"
        }
    }
}

/// Facts a device UI test cannot read for itself: the app process owns the files.
/// The view model publishes this as an accessibility label, computed from the bytes
/// on disk and the built archive rather than from what the app intended to do.
public struct ProjectMigrationEvidence: Equatable, Sendable {
    public let fixtureSchemaVersion: Int
    public let originalSidecarIntact: Bool
    public let importedTexturePresentInBuild: Bool
    public let packIdentityStable: Bool
    public let buildVersion: String

    public init(
        fixtureSchemaVersion: Int,
        originalSidecarIntact: Bool,
        importedTexturePresentInBuild: Bool,
        packIdentityStable: Bool,
        buildVersion: String
    ) {
        self.fixtureSchemaVersion = fixtureSchemaVersion
        self.originalSidecarIntact = originalSidecarIntact
        self.importedTexturePresentInBuild = importedTexturePresentInBuild
        self.packIdentityStable = packIdentityStable
        self.buildVersion = buildVersion
    }

    /// The open-time half of the evidence, published before any revision exists.
    public static func loadDescription(fixtureSchemaVersion: Int) -> String {
        "schema=\(fixtureSchemaVersion)"
    }

    public var revisionDescription: String {
        "schema=\(fixtureSchemaVersion) original-intact=\(originalSidecarIntact) texture-in-build=\(importedTexturePresentInBuild) packs-stable=\(packIdentityStable) version=\(buildVersion)"
    }

    public static func verify(
        fixture: AddOnProject,
        sourceSidecarURL: URL,
        originalSidecarData: Data,
        revisedProject: AddOnProject,
        artifactURL: URL
    ) -> ProjectMigrationEvidence {
        ProjectMigrationEvidence(
            fixtureSchemaVersion: fixture.schemaVersion,
            originalSidecarIntact: (try? Data(contentsOf: sourceSidecarURL)) == originalSidecarData,
            importedTexturePresentInBuild: importedTexturePresent(fixture: fixture, artifactURL: artifactURL),
            packIdentityStable: revisedProject.id == fixture.id && revisedProject.packUUIDs == fixture.packUUIDs,
            buildVersion: revisedProject.buildVersion.components.map(String.init).joined(separator: ".")
        )
    }

    /// The imported art is present when a rebuilt resource pack carries a PNG whose
    /// bytes equal the rendering of the fixture's own pixels. Matching by content
    /// rather than by identifier keeps the check honest: a revision renames items
    /// and visuals, and a stale identifier must not be able to fake a pass.
    private static func importedTexturePresent(fixture: AddOnProject, artifactURL: URL) -> Bool {
        guard let visual = fixture.visualResources.first(where: { $0.kind == .swordPixelArt }),
              visual.customPixels?.count == 32 * 32 * 4,
              let outerEntries = try? ZipArchiveReader.readEntries(at: artifactURL) else { return false }
        let expectedTexture = PixelArtTextureRenderer.render(visual)
        return outerEntries
            .filter { $0.path.hasSuffix("_resources.mcpack") }
            .compactMap { try? ZipArchiveReader.readEntries(data: $0.data) }
            .flatMap { $0 }
            .contains { entry in
                entry.path.hasPrefix("textures/items/")
                    && entry.path.hasSuffix(".png")
                    && entry.data == expectedTexture
            }
    }
}

public struct ProfileMigrationGate: Sendable {
    private static let supportedLegacyProfileIDs: Set<String> = ["bedrock-stable-1.21.80"]

    public let currentProfile: BedrockContentProfile

    public init(currentProfile: BedrockContentProfile = .current) {
        self.currentProfile = currentProfile
    }

    public func requiresMigration(for project: AddOnProject) -> Bool {
        project.targetProfileID != currentProfile.id || project.schemaVersion != AddOnProject.currentSchemaVersion
    }

    public func validate(_ project: AddOnProject) throws {
        guard Self.isKnownSchemaVersion(project.schemaVersion) else {
            throw ProfileMigrationError.unsupportedSchema(project.schemaVersion)
        }
        if project.targetProfileID != currentProfile.id {
            throw ProfileMigrationError.incompatibleProfile(expected: currentProfile.id, found: project.targetProfileID)
        }
        if project.schemaVersion != AddOnProject.currentSchemaVersion {
            throw ProfileMigrationError.incompatibleProfile(
                expected: "schema \(AddOnProject.currentSchemaVersion)",
                found: "schema \(project.schemaVersion)"
            )
        }
        let report = AddOnProjectValidator.validate(project, profile: currentProfile)
        guard report.errors.isEmpty else {
            throw ProfileMigrationError.migrationFailed(report.errors.map(\.message).joined(separator: " "))
        }
    }

    public func migratedProject(_ project: AddOnProject) throws -> AddOnProject {
        guard Self.isKnownSchemaVersion(project.schemaVersion) else {
            throw ProfileMigrationError.unsupportedSchema(project.schemaVersion)
        }
        var migrated = project
        if migrated.schemaVersion != AddOnProject.currentSchemaVersion {
            migrated = try migrated.migratedToCurrentSchema()
        }
        if migrated.targetProfileID != currentProfile.id {
            guard Self.supportedLegacyProfileIDs.contains(migrated.targetProfileID) else {
                throw ProfileMigrationError.incompatibleProfile(expected: currentProfile.id, found: migrated.targetProfileID)
            }
            migrated = AddOnProject(
                schemaVersion: migrated.schemaVersion,
                id: migrated.id,
                namespace: migrated.namespace,
                displayName: migrated.displayName,
                shortDescription: migrated.shortDescription,
                packUUIDs: migrated.packUUIDs,
                buildVersion: migrated.buildVersion,
                targetProfileID: currentProfile.id,
                originalPrompt: migrated.originalPrompt,
                content: migrated.content
            )
        }
        try validate(migrated)
        return migrated
    }

    public func validatedOrMigrated(_ project: AddOnProject) throws -> AddOnProject {
        do {
            try validate(project)
            return project
        } catch {
            return try migratedProject(project)
        }
    }

    private static func isKnownSchemaVersion(_ version: Int) -> Bool {
        version == 1 || version == 2 || version == AddOnProject.currentSchemaVersion
    }
}
