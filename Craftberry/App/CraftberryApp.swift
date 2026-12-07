#if canImport(SwiftUI)
import SwiftUI
import StoreKit

@main
struct CraftberryApp: App {
    @StateObject private var viewModel: CreationViewModel
    @StateObject private var proModel: ProPurchaseModel
    private let telemetryManager: TelemetryManager
    private let privacyDisclosure: PrivacyDisclosure

    init() {
        let telemetryManager = Self.makeTelemetryManager()
        self.telemetryManager = telemetryManager
        self.privacyDisclosure = Self.makePrivacyDisclosure()
        let baseURL = (Bundle.main.object(forInfoDictionaryKey: "BackendBaseURL") as? String).flatMap(URL.init(string:))
        let credentials = KeychainGenerationCredentialProvider(baseURL: baseURL)
        _viewModel = StateObject(wrappedValue: Self.makeViewModel(telemetryManager: telemetryManager, credentials: credentials))
        _proModel = StateObject(wrappedValue: Self.makeProModel(baseURL: baseURL, credentials: credentials))
    }

    var body: some Scene {
        WindowGroup {
            CreationView(
                viewModel: viewModel,
                proModel: proModel,
                telemetryManager: telemetryManager,
                privacyDisclosure: privacyDisclosure
            )
        }
    }

    private static func makeViewModel(
        telemetryManager: TelemetryManager,
        credentials: KeychainGenerationCredentialProvider
    ) -> CreationViewModel {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            return CreationViewModel.uiTesting(telemetryManager: telemetryManager)
        }
        #endif

        #if DEBUG
        return CreationViewModel(
            apiKey: Bundle.main.object(forInfoDictionaryKey: "OpenAIAPIKey") as? String ?? "",
            telemetryManager: telemetryManager,
            generationConsent: { UserDefaults.standard.bool(forKey: "craftberry.aiConsent.v1") },
            saveGenerationConsent: { UserDefaults.standard.set(true, forKey: "craftberry.aiConsent.v1") }
        )
        #else
        let configuredURL = Bundle.main.object(forInfoDictionaryKey: "BackendBaseURL") as? String
        let backendURL = configuredURL.flatMap { value -> URL? in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.contains("$(") else { return nil }
            return URL(string: trimmed)
        }
        do {
            try DistributableBuildValidator().validateEndpoint(backendURL)
        } catch {
            fatalError("Distributable build configuration is invalid: \(error.localizedDescription)")
        }
        let client = CachingLLMClient(
            wrapping: BackendGenerationClient(
                baseURL: backendURL,
                credentialProvider: credentials
            )
        )
        return CreationViewModel(
            apiKey: "", client: client, telemetryManager: telemetryManager,
            generationConsent: { UserDefaults.standard.bool(forKey: "craftberry.aiConsent.v1") },
            saveGenerationConsent: { UserDefaults.standard.set(true, forKey: "craftberry.aiConsent.v1") }
        )
        #endif
    }

    private static func makeTelemetryManager() -> TelemetryManager {
        TelemetryManager(
            storage: UserDefaultsTelemetryStorage(),
            sink: PersistentTelemetrySink(storage: UserDefaultsTelemetryEventStorage())
        )
    }

    private static func makeProModel(baseURL: URL?, credentials: KeychainGenerationCredentialProvider) -> ProPurchaseModel {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            let service = ProEntitlementService(
                store: UITestingProStore(state: uiTestingEntitlementState),
                freeCraftsRemaining: uiTestingFreeCraftsRemaining
            )
            return ProPurchaseModel(service: service, state: uiTestingEntitlementState)
        }
        return ProPurchaseModel(service: nil)
        #else
        guard let baseURL else { return ProPurchaseModel(service: nil) }
        let backend = BackendEntitlementClient(baseURL: baseURL, credentialProvider: credentials)
        let store = StoreKitProStore(
            productID: "com.craftberry.app.pro.monthly",
            synchronizeTransaction: { signedTransaction in
                try await backend.synchronize(signedTransaction: signedTransaction).isPro
            },
            presentManageSubscriptions: {
                guard let scene = await UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
                try await AppStore.showManageSubscriptions(in: scene)
            }
        )
        return ProPurchaseModel(service: ProEntitlementService(store: store, freeCraftsRemaining: 5))
        #endif
    }

    private static func makePrivacyDisclosure() -> PrivacyDisclosure {
        .current
    }
}

#if DEBUG
private extension CraftberryApp {
    /// UI tests pin the entitlement so the counter and settings screens render without StoreKit.
    static var uiTestingEntitlementState: ProEntitlementState {
        let arguments = ProcessInfo.processInfo.arguments
        if let argument = arguments.first(where: { $0.hasPrefix("--ui-testing-free-crafts=") }),
           let remaining = Int(argument.dropFirst("--ui-testing-free-crafts=".count)) {
            return .free(craftsRemaining: remaining)
        }
        if arguments.contains("--ui-testing-pro") {
            return .pro(renewsOn: Date(timeIntervalSince1970: 1_800_000_000))
        }
        return .free(craftsRemaining: 5)
    }

    static var uiTestingFreeCraftsRemaining: Int {
        if case .free(let remaining) = uiTestingEntitlementState { return remaining }
        return 0
    }
}

/// A StoreKit-free store so a UI test exercises the same entitlement path as release.
private struct UITestingProStore: ProStore {
    let state: ProEntitlementState

    func loadProduct() async throws -> ProProduct {
        ProProduct(
            id: "com.craftberry.app.pro.monthly",
            displayName: "Craftberry Pro",
            displayPrice: "US$0.99",
            isEligibleForIntroOffer: true
        )
    }

    func purchase() async -> ProPurchaseResult { .cancelled }

    func entitlement(freeCraftsRemaining: Int) async -> ProEntitlementState {
        if case .free = state { return .free(craftsRemaining: freeCraftsRemaining) }
        return state
    }

    func entitlementChanges() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }

    func restore(freeCraftsRemaining: Int) async throws -> ProRestoreResult { .nothingToRestore }

    func manageSubscriptions() async throws {}
}
#endif

#if DEBUG
private extension CreationViewModel {
    static func uiTesting(telemetryManager: TelemetryManager) -> CreationViewModel {
        var allowedAI = !ProcessInfo.processInfo.arguments.contains("--ui-testing-consent")
        let viewModel = CreationViewModel(
            apiKey: "",
            compiler: UITestingCompiler(),
            client: UITestingLLMClient(),
            telemetryManager: telemetryManager,
            generationConsent: { allowedAI },
            saveGenerationConsent: { allowedAI = true },
            artifactDirectoryProvider: {
                FileManager.default.temporaryDirectory.appending(
                    path: "CraftberryUITesting",
                    directoryHint: .isDirectory
                )
            }
        )

        if ProcessInfo.processInfo.arguments.contains("--ui-testing-open-project"),
           let project = try? AddOnProject.sword(
               displayName: "Saved Cyan Sword",
               color: .cyan,
               attackBonus: 12,
               durability: 400,
               craftingIngredient: "minecraft:diamond",
               originalPrompt: "A saved cyan sword",
               identity: AddOnProjectIdentity.generate()
           ) {
            let sidecarURL = FileManager.default.temporaryDirectory
                .appending(path: "CraftberryUITestingSidecars/saved-project.json")
            do {
                try AddOnProjectStore.save(project, to: sidecarURL)
                viewModel.openProject(from: sidecarURL)
            } catch {
                viewModel.reportProjectFileError(error)
            }
        }

        if ProcessInfo.processInfo.arguments.contains("--ui-testing-open-legacy-project"),
           let fixtureURL = Bundle.main.url(forResource: "LegacyProjectSchema1", withExtension: "json") {
            let sidecarURL = FileManager.default.temporaryDirectory
                .appending(path: "CraftberryUITestingSidecars/legacy-project-schema1.json")
            do {
                try FileManager.default.createDirectory(
                    at: sidecarURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if FileManager.default.fileExists(atPath: sidecarURL.path) {
                    try FileManager.default.removeItem(at: sidecarURL)
                }
                try FileManager.default.copyItem(at: fixtureURL, to: sidecarURL)
                viewModel.beginMigrationEvidence(fixtureURL: fixtureURL, sourceSidecarURL: sidecarURL)
                viewModel.openProject(from: sidecarURL)
            } catch {
                viewModel.reportProjectFileError(error)
            }
        }

        return viewModel
    }
}

private struct UITestingLLMClient: LLMClient {
    func generateProject(from prompt: String) async throws -> ProjectGeneration {
        try await Task.sleep(nanoseconds: 2_000_000_000)
        let usesEmerald = ProcessInfo.processInfo.arguments.contains("--ui-testing-emerald-sword")
        let usesRedstoneToolSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-tool-set")
        let usesRedstoneWeaponSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-weapon-set")
        let usesRedstoneArmorSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-armor-set")
        let usesRedstoneConsumableSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-consumable-set")
        let usesRedstoneBlockSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-block-set")
        let usesRedstoneSmithingSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-smithing-set")
        let usesRedstoneFurnaceSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-furnace-set")
        let usesRedstoneBrewingSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-brewing-set")
        let usesRedstoneStructureSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-structure-set")
        let usesRedstoneOreSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-ore-set")
        let usesCropGrowth = ProcessInfo.processInfo.arguments.contains("--ui-testing-crop-growth")
        let usesRedstoneCropSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-crop-set")
        let usesRedstoneBossSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-boss-set")
        let usesRedstoneMechanicSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-mechanic-set")
        let usesRedstoneEffectSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-effect-set")
        let usesRedstoneHostileEntitySet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-hostile-entity-set")
        let usesRedstoneTameableEntitySet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-tameable-entity-set")
        let usesRedstoneEnchantableSwordSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-redstone-enchantable-sword-set")
        let usesMusicRecordSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-music-record-set")
        let usesBiomeSet = ProcessInfo.processInfo.arguments.contains("--ui-testing-biome-set")
        let usesFreshPackIdentity = ProcessInfo.processInfo.arguments.contains("--ui-testing-fresh-pack-identity")
        let usesStableFuelIdentifier = ProcessInfo.processInfo.arguments.contains("--ui-testing-stable-fuel-identifier")
        let usesStableBrewingIdentifier = ProcessInfo.processInfo.arguments.contains("--ui-testing-stable-brewing-identifier")
        let usesRevisionFlow = ProcessInfo.processInfo.arguments.contains("--ui-testing-revision-flow")
        let identity: AddOnProjectIdentity
        if usesStableFuelIdentifier {
            let generated = AddOnProjectIdentity.generate(suffixGenerator: { "fueltest" })
            identity = generated
        } else if usesStableBrewingIdentifier {
            // The device plan names the generated drinks by id, so the suffix must be predictable.
            let generated = AddOnProjectIdentity.generate(suffixGenerator: { "brewtest" })
            identity = generated
        } else if usesFreshPackIdentity {
            identity = AddOnProjectIdentity.generate()
        } else {
            identity = fixedUITestingIdentity
        }
        let project: AddOnProject
        if usesMusicRecordSet {
            project = try AddOnProject.musicRecordSet(
                title: "First Light",
                color: .cyan,
                style: .dreamy,
                shortDescription: "A dreamy cyan music record called First Light.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneEffectSet {
            project = try AddOnProject.materialEffectEntitySet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                particle: .burst,
                sound: .chime,
                shortDescription: "A redstone creature that bursts into sparks and chimes when summoned.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesBiomeSet {
            project = try AddOnProject.biomeSet(
                biomeName: "Crimson Dunes",
                surface: .redSand,
                shortDescription: "A red sand biome that replaces part of the plains and forests.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneMechanicSet {
            project = try AddOnProject.materialMechanicSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                condition: .none,
                effect: .speed,
                durationSeconds: 60,
                amplifier: 1,
                shortDescription: "A redstone charm that gives a sixty-second speed boost when used.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneBossSet {
            project = try AddOnProject.materialBossEntitySet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                health: 40,
                shortDescription: "A summoned redstone boss with a health-triggered second phase and a guaranteed ingot drop.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneTameableEntitySet {
            project = try AddOnProject.materialTameableEntitySet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                health: 24,
                shortDescription: "A redstone companion tamed with bone that follows its owner.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneHostileEntitySet {
            project = try AddOnProject.materialHostileEntitySet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                health: 24,
                shortDescription: "A redstone hostile creature with a craftable spawn egg.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneEnchantableSwordSet {
            project = try AddOnProject.materialSwordSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                swordDisplayName: "Redstone Sword",
                attackBonus: 10,
                durability: 500,
                shortDescription: "A redstone ingot kit with a custom enchantable sword.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRevisionFlow && prompt.trimmingCharacters(in: .whitespacesAndNewlines) == "Increase the sword's damage" {
            project = try AddOnProject.sword(
                displayName: "Cyan Test Sword",
                color: .cyan,
                attackBonus: 20,
                durability: 500,
                craftingIngredient: "minecraft:diamond",
                shortDescription: "A stronger cyan test sword.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneOreSet {
            project = try AddOnProject.materialOreSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#B01A14",
                shortDescription: "A redstone ore kit with a custom ingot and ore block.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesCropGrowth {
            project = try AddOnProject.materialCropSet(
                materialName: "Crop Growth",
                color: .green,
                sourceItem: "minecraft:diamond",
                sourceCount: 4,
                shortDescription: "A plantable crop with eight visible growth stages and mature harvest drops.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneCropSet {
            project = try AddOnProject.materialCropSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                shortDescription: "A redstone crop kit with seeds, crop block, and produce.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneBrewingSet {
            project = try AddOnProject.materialBrewingSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                shortDescription: "A redstone brewing kit with a custom ingot and brewing-stand elixir.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneFurnaceSet {
            project = try AddOnProject.materialFurnaceSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                attackBonus: 10,
                durability: 500,
                shortDescription: "A redstone furnace kit with a furnace-smelted ingot and sword.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneStructureSet {
            project = try AddOnProject.materialStructureSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#B01A14",
                shortDescription: "A redstone structure kit with a custom ingot, storage block, and 3x3 hut shelter.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneBlockSet {
            project = try AddOnProject.materialBlockSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                destroyTime: 3.0,
                mapColor: "#B01A14",
                shortDescription: "A redstone block kit with a custom ingot and storage block.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneConsumableSet {
            project = try AddOnProject.materialConsumableSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                nutrition: 6,
                saturationModifier: "0.6",
                canAlwaysEat: false,
                fuelDuration: 12.0,
                shortDescription: "A redstone consumable kit with a custom ingot, food, and fuel.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneArmorSet {
            project = try AddOnProject.materialArmorSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                shortDescription: "A redstone armor kit with a custom ingot and four armor recipes.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneWeaponSet {
            project = try AddOnProject.materialWeaponSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                shortDescription: "A redstone melee kit with a custom ingot and four weapon recipes.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneSmithingSet {
            project = try AddOnProject.materialSmithingSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                attackBonus: 10,
                durability: 500,
                shortDescription: "A redstone smithing kit with a smithing-upgraded sword and armor trim.",
                originalPrompt: prompt,
                identity: identity
            )
        } else if usesRedstoneToolSet {
            project = try AddOnProject.materialToolSet(
                materialName: "Redstone",
                color: .red,
                sourceItem: "minecraft:redstone",
                sourceCount: 4,
                shortDescription: "A redstone tool kit with a custom ingot and five matching tools.",
                originalPrompt: prompt,
                identity: identity
            )
        } else {
            project = try AddOnProject.sword(
                displayName: usesEmerald ? "Emerald Test Sword" : "Cyan Test Sword",
                color: usesEmerald ? .green : .cyan,
                attackBonus: 14,
                durability: 500,
                craftingIngredient: usesEmerald ? "minecraft:emerald" : "minecraft:diamond",
                shortDescription: usesEmerald ? "A test emerald sword with a craftable Bedrock recipe." : "A cyan test sword with a craftable diamond recipe.",
                originalPrompt: prompt,
                identity: identity
            )
        }
        // The pinned crop identity keeps its pack UUIDs and its content ids, and its manifest version
        // must stay 1.0.0. Run 46574294532 shipped 1.0.29933421 and Minecraft silently ignored the pack
        // — no Content Log lines, no block, item or recipe — while e903973's 1.0.0 parsed it (Blocks,
        // Scripting and Texture lines). Stale pinned packs are prevented by the pre-run pinned-UUID
        // sweep in scripts/minecraft-cleanup.sh, not by a version bump, so do not re-add one here.
        return ProjectGeneration(outcome: .ready, message: "Ready", project: project, allowance: uiTestingAllowance)
    }

    /// Lets a UI test prove the counter follows the generation response.
    private var uiTestingAllowance: GenerationAllowance? {
        for argument in ProcessInfo.processInfo.arguments where argument.hasPrefix("--ui-testing-allowance=") {
            guard let remaining = Int(argument.dropFirst("--ui-testing-allowance=".count)) else { continue }
            return GenerationAllowance(freeCraftsRemaining: remaining, isPro: false)
        }
        return nil
    }

    private var fixedUITestingIdentity: AddOnProjectIdentity {
        AddOnProjectIdentity(
            projectID: UUID(uuidString: "10000000-0000-4000-8000-000000000101")!,
            namespace: "craftberry",
            contentSuffix: "uitest",
            packUUIDs: PackUUIDs(
                behaviorHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000101")!,
                behaviorModule: UUID(uuidString: "20000000-0000-4000-8000-000000000102")!,
                resourceHeader: UUID(uuidString: "20000000-0000-4000-8000-000000000103")!,
                resourceModule: UUID(uuidString: "20000000-0000-4000-8000-000000000104")!
            )
        )
    }
}

private struct UITestingCompiler: AddOnCompiling {
    private let compiler = BedrockAddOnCompiler()

    func compile(
        project: AddOnProject,
        profile: BedrockContentProfile,
        outputDirectory: URL
    ) throws -> BedrockCompilationResult {
        Thread.sleep(forTimeInterval: 4.0)
        return try compiler.compile(project: project, profile: profile, outputDirectory: outputDirectory)
    }
}
#endif
#endif
