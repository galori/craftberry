#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import UniformTypeIdentifiers
#if canImport(CraftberryCore)
import CraftberryCore
#endif

struct CreationView: View {
    @ObservedObject var viewModel: CreationViewModel
    @ObservedObject var proModel: ProPurchaseModel
    let telemetryManager: TelemetryManager
    let privacyDisclosure: PrivacyDisclosure
    @State private var presentedSheet: PresentedSheet?
    @State private var shareSnapshotURL: URL?
    @State private var isProjectImporterPresented = false
    @State private var isTextureImporterPresented = false
    @State private var textureImportResourceID: ContentID?
    @State private var revisionPrompt = ""
    @State private var suggestions = ExamplePromptLibrary.selection()
    @FocusState private var isPromptFocused: Bool
    @FocusState private var isRevisionPromptFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                Color.craftberryBackground.ignoresSafeArea()

                VStack(spacing: 0) {
                    appHeader
                    content
                    if isEditing {
                        composer
                    }
                }
            }
            .sheet(item: $presentedSheet, onDismiss: cleanupShareSnapshot) { sheet in
                switch sheet {
                case .share(let item):
                    ActivitySheet(url: item.url, onCompletion: cleanupShareSnapshot)
                case .revision(let project, _):
                    revisionSheet(for: project)
                case .privacy:
                    PrivacySettingsSheet(disclosure: privacyDisclosure, telemetryManager: telemetryManager)
                case .pro:
                    ProPurchaseView(model: proModel)
                case .settings:
                    SettingsView(proModel: proModel)
                case .consent:
                    aiConsentSheet
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isPromptFocused = false }
                        .accessibilityIdentifier("craftberry.dismissKeyboard")
                }
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: viewModel.subscriptionRequestID) { _, requestID in
            if requestID != nil { presentedSheet = .pro(UUID()) }
        }
        .onChange(of: viewModel.generationAllowance) { _, allowance in
            guard let allowance else { return }
            Task { await proModel.applyAllowance(allowance) }
        }
        .onChange(of: viewModel.consentRequestID) { _, requestID in
            if requestID != nil { presentedSheet = .consent(UUID()) }
        }
        .fileImporter(isPresented: $isProjectImporterPresented, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let sidecarURL):
                let hasSecurityScope = sidecarURL.startAccessingSecurityScopedResource()
                defer {
                    if hasSecurityScope { sidecarURL.stopAccessingSecurityScopedResource() }
                }
                viewModel.openProject(from: sidecarURL)
            case .failure(let error):
                guard (error as NSError).code != NSUserCancelledError else { return }
                viewModel.reportProjectFileError(error)
            }
        }
        .fileImporter(isPresented: $isTextureImporterPresented, allowedContentTypes: [.png]) { result in
            switch result {
            case .success(let imageURL):
                let hasSecurityScope = imageURL.startAccessingSecurityScopedResource()
                defer {
                    if hasSecurityScope { imageURL.stopAccessingSecurityScopedResource() }
                }
                do {
                    guard let textureImportResourceID else { throw PixelArtTextureImportError.invalidPNG }
                    let data = try PixelArtTextureImporter.readPNGData(from: imageURL)
                    Task { await viewModel.importTexture(fromPNG: data, visualResourceID: textureImportResourceID) }
                } catch {
                    viewModel.reportTextureImportError(error)
                }
            case .failure(let error):
                guard (error as NSError).code != NSUserCancelledError else { return }
                viewModel.reportTextureImportError(error)
            }
        }
        .alert(
            "File issue",
            isPresented: Binding(
                get: { viewModel.projectFileError != nil },
                set: { if !$0 { viewModel.clearProjectFileError() } }
            )
        ) {
            Button("OK", role: .cancel) { viewModel.clearProjectFileError() }
        } message: {
            Text(viewModel.projectFileError ?? "Choose a valid project sidecar or 32 by 32 item PNG.")
        }
        .task {
            await viewModel.pruneStoredBuilds()
        }
    }

    private var appHeader: some View {
        HStack {
            Button { presentedSheet = .pro(UUID()) } label: {
                Text("Pro").font(.caption.bold()).frame(width: 34, height: 34)
            }
            .accessibilityLabel("Craftberry Pro subscription")
            .accessibilityIdentifier("craftberry.pro")

            Spacer()

            HStack(spacing: 8) {
                CraftberryMark(size: 24)
                Text("Craftberry")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    presentedSheet = .settings(UUID())
                } label: {
                    Circle()
                        .fill(Color.craftberrySurface)
                        .frame(width: 34, height: 34)
                        .overlay(Image(systemName: "gearshape.fill").font(.caption).foregroundStyle(Color.craftberryMuted))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("craftberry.settings")

                Button {
                    presentedSheet = .privacy(UUID())
                } label: {
                    Circle()
                        .fill(Color.craftberrySurface)
                        .frame(width: 34, height: 34)
                        .overlay(Image(systemName: "hand.raised.fill").font(.caption).foregroundStyle(Color.craftberryMuted))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Privacy and data settings")
                .accessibilityIdentifier("craftberry.privacySettings")
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
    }

    private var aiConsentSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Share prompts with AI?").font(.title.bold())
                    Text("To generate or revise an add-on, Craftberry sends your prompt to its generation service hosted by Cloudflare and to OpenAI for AI processing. Don't include personal or sensitive information.")
                    Text("Prompts are also saved with your local project. Project files and imported artwork are not sent to OpenAI. You can decline and still open, build, or export saved projects.")
                    Link("Privacy Policy", destination: URL(string: "https://craftberry.app/privacy")!)
                    Button("Allow and Continue") {
                        presentedSheet = nil
                        Task { await viewModel.allowAIConsent() }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("craftberry.allowAIConsent")
                    Button("Not Now") {
                        viewModel.cancelAIConsent()
                        presentedSheet = nil
                    }
                    Spacer()
                }
                .padding()
            }
            .navigationTitle("AI Privacy")
        }
        .interactiveDismissDisabled()
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .editing:
            welcome
        case .generating:
            progressState(
                title: "Crafting your add-on…",
                detail: "Turning your idea into a validated Bedrock project.",
                steps: ["Reading your idea", "Building the content graph", "Validating references"],
                stateIdentifier: "craftberry.state.generating"
            )
        case .building:
            progressState(
                title: "Building your add-on…",
                detail: "Rendering assets and packaging your .mcaddon.",
                steps: ["Rendering project assets", "Writing Bedrock files", "Packaging the build"],
                stateIdentifier: "craftberry.state.building"
            )
        case .buildingWorld:
            progressState(
                title: "Preparing your Minecraft world…",
                detail: "Embedding the add-on and setting up the world mode.",
                steps: ["Reading the add-on packs", "Configuring world settings", "Packaging the .mcworld"],
                stateIdentifier: "craftberry.state.buildingWorld"
            )
        case .unsupported(let message), .failed(let message):
            messageState(message)
        case .ready(let project):
            resultCard(project, result: nil)
        case .built(let project, let result):
            resultCard(project, result: result)
        }
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            Spacer()
            CraftberryMark(size: 64)
                .shadow(color: Color.craftberryOrange.opacity(0.42), radius: 22, y: 10)
            Text("What should we\ncraft tonight?")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .padding(.top, 22)
                .accessibilityIdentifier("craftberry.state.editing")
            Text("Describe a custom Bedrock add-on in your own words")
                .font(.subheadline)
                .foregroundStyle(Color.craftberryMuted)
                .padding(.top, 8)

            VStack(spacing: 10) {
                ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                    PromptSuggestion(suggestion.displayLabel) {
                        viewModel.prompt = suggestion.text
                    }
                    .accessibilityIdentifier("craftberry.suggestion.\(index)")
                }

                Button(action: shuffleSuggestions) {
                    Label("Shuffle ideas", systemImage: "arrow.triangle.2.circlepath")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.craftberryMuted)
                }
                .padding(.top, 4)
                .accessibilityLabel("Show different example prompts")
                .accessibilityIdentifier("craftberry.shuffleSuggestions")

                Button {
                    isProjectImporterPresented = true
                } label: {
                    Label("Open saved project", systemImage: "folder")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.craftberryMuted)
                }
                .padding(.top, 8)
                .accessibilityIdentifier("craftberry.openSavedProject")
            }
            .padding(.top, 28)
            .padding(.horizontal, 22)
            Spacer()
        }
    }

    private func shuffleSuggestions() {
        withAnimation(.easeInOut(duration: 0.18)) {
            suggestions = ExamplePromptLibrary.selection(excluding: suggestions)
        }
    }

    private var isEditing: Bool {
        if case .editing = viewModel.state { return true }
        return false
    }

    private func progressState(title: String, detail: String, steps: [String], stateIdentifier: String) -> some View {
        VStack(spacing: 0) {
            Spacer()
            CraftingProgressIndicator()
            Text(title)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.top, 38)
                .accessibilityIdentifier(stateIdentifier)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(Color.craftberryMuted)
                .multilineTextAlignment(.center)
                .padding(.top, 9)

            AnimatedProgressSteps(steps: steps)
            .padding(.top, 38)
            .padding(.horizontal, 44)
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }

    private func messageState(_ message: String) -> some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundStyle(Color.craftberryOrange)
            Text("Let’s try another idea")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.craftberryMuted)
                .padding(.horizontal, 28)
            Button("Try again") { viewModel.reset() }
                .buttonStyle(CraftberrySecondaryButtonStyle())
                .padding(.horizontal, 36)
            Spacer()
        }
        .accessibilityIdentifier("craftberry.state.failed")
    }

    @ViewBuilder
    private func resultCard(_ project: AddOnProject, result: BedrockCompilationResult?) -> some View {
        let book = RecipeBook(project: project)
        if let summary = ProjectSummary(project: project), !book.rows.isEmpty {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Button { viewModel.reset() } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 34, height: 34)
                            .background(Color.craftberrySurface, in: Circle())
                    }
                    .accessibilityLabel("Start over")
                    Spacer()
                    Text(result == nil ? "READY TO BUILD" : "BUILD COMPLETE")
                        .font(.caption.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(Color.craftberryMuted)
                        .accessibilityIdentifier(result == nil ? "craftberry.state.ready" : "craftberry.state.built")
                    Spacer()
                    Image(systemName: result == nil ? "hammer.fill" : "checkmark")
                        .frame(width: 34, height: 34)
                        .background(Color.craftberrySurface, in: Circle())
                        .foregroundStyle(Color.craftberryGold)
                }

                if let summary = viewModel.lastRevisionSummary {
                    revisionSummary(summary, project: project)
                }

                #if DEBUG
                if let migrationSummary = viewModel.migrationLoadSummary {
                    migrationEvidence(migrationSummary, identifier: "craftberry.migration.open")
                }
                if let migrationSummary = viewModel.migrationRevisionSummary {
                    migrationEvidence(migrationSummary, identifier: "craftberry.migration.revised")
                }
                #endif

                hero(summary.visualResource)

                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(project.displayName)
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(project.shortDescription)
                            .font(.subheadline)
                            .foregroundStyle(Color.craftberryMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Text(result == nil ? "NEW" : "BUILT")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.craftberryGold)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Color.craftberrySurface, in: Capsule())
                }

                HStack(spacing: 10) {
                    StatTile(value: "\(project.items.count)", label: project.items.count == 1 ? "Item" : "Items", color: .craftberryOrange)
                    StatTile(value: "\(project.recipes.count + project.shapelessRecipes.count)", label: "Recipes", color: .craftberryBlue)
                    StatTile(value: result?.artifact.fileName ?? "Ready", label: "Build", color: .craftberryGold)
                }

                RecipeBookList(project: project, rows: book.rows)
                    .accessibilityIdentifier("craftberry.recipeBook")

                Button {
                    revisionPrompt = ""
                    presentedSheet = .revision(project, UUID())
                } label: {
                    Label("Revise this add-on", systemImage: "pencil.line")
                }
                .buttonStyle(CraftberrySecondaryButtonStyle())
                .accessibilityIdentifier("craftberry.reviseProject")

                Menu {
                    ForEach(project.items, id: \.id) { item in
                        Button(item.displayName) {
                            textureImportResourceID = item.visualResourceID
                            isTextureImporterPresented = true
                        }
                    }
                } label: {
                    Label("Import item art", systemImage: "photo")
                }
                .buttonStyle(CraftberrySecondaryButtonStyle())
                .accessibilityIdentifier("craftberry.importItemArt")

                Button {
                    exportAddOn(project: project, existingResult: result)
                } label: {
                    Label("Export to Minecraft", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(CraftberryPrimaryButtonStyle())
                .accessibilityIdentifier("craftberry.exportToMinecraft")

                Menu {
                    Button("Creative") {
                        exportWorld(project: project, existingResult: result, gameMode: .creative)
                    }
                    .accessibilityIdentifier("craftberry.exportWorld.creative")

                    Button("Survival") {
                        exportWorld(project: project, existingResult: result, gameMode: .survival)
                    }
                    .accessibilityIdentifier("craftberry.exportWorld.survival")
                } label: {
                    Label("Export preconfigured world", systemImage: "globe.americas")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(CraftberrySecondaryButtonStyle())
                .accessibilityIdentifier("craftberry.exportWorld")

                if result != nil {
                    Button {
                        shareArtifact(result!.artifact.url)
                    } label: {
                        Label("Save .mcaddon", systemImage: "square.and.arrow.down")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.craftberryMuted)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("craftberry.saveAddon")
                }

                Button {
                    if let sidecarURL = viewModel.saveProjectSidecar(for: project) {
                        shareArtifact(sidecarURL)
                    }
                } label: {
                    Label("Save project.json", systemImage: "doc.text")
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.craftberryMuted)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("craftberry.saveProjectSidecar")

                Text("Choose Export to Minecraft for the add-on, or send a preconfigured Creative or Survival world with the packs already active.")
                    .font(.footnote)
                    .foregroundStyle(Color.craftberryMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(24)
        }
        } else {
            messageState("The generated project has no supported previewable item.")
        }
    }

    private func revisionSheet(for project: AddOnProject) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Describe the change you want. Craftberry will keep this project’s identity and create the next build version.")
                    .font(.subheadline)
                    .foregroundStyle(Color.craftberryMuted)

                TextEditor(text: $revisionPrompt)
                    // Same as the main prompt: no autocorrect for game terms, and keep the
                    // prediction bar from displacing the keyboard toolbar's Done button.
                    .autocorrectionDisabled()
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(.white)
                    .frame(minHeight: 110)
                    .padding(10)
                    .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 14))
                    .focused($isRevisionPromptFocused)
                    .accessibilityLabel("Revision instructions")
                    .accessibilityIdentifier("craftberry.revisionPrompt")

                if let error = viewModel.revisionError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Color.craftberryOrange)
                        .accessibilityIdentifier("craftberry.revisionError")
                }

                Button {
                    Task {
                        await viewModel.revise(project: project, newPrompt: revisionPrompt)
                        if case .built = viewModel.state {
                            presentedSheet = nil
                            revisionPrompt = ""
                        }
                    }
                } label: {
                    Label("Apply revision", systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(CraftberryPrimaryButtonStyle())
                .disabled(viewModel.isBusy || revisionPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("craftberry.applyRevision")

                Spacer(minLength: 0)
            }
            .padding(22)
            .background(Color.craftberryBackground.ignoresSafeArea())
            .navigationTitle("Revise add-on")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { presentedSheet = nil }
                        .disabled(viewModel.isBusy)
                        .accessibilityIdentifier("craftberry.cancelRevision")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isRevisionPromptFocused = false }
                        .accessibilityIdentifier("craftberry.dismissRevisionKeyboard")
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(viewModel.isBusy)
    }

    private func revisionSummary(_ summary: ChangeSummary, project: AddOnProject) -> some View {
        let version = project.buildVersion.components.map(String.init).joined(separator: ".")
        let detail = summary.isEmpty
            ? "No content changes were detected."
            : "\(summary.added.count) added · \(summary.modified.count) changed · \(summary.removed.count) removed"
        return VStack(alignment: .leading, spacing: 5) {
            Text("Revision complete")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
            Text("Build version \(version) · \(detail)")
                .font(.footnote)
                .foregroundStyle(Color.craftberryMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("craftberry.revisionSummary")
    }

    #if DEBUG
    private func migrationEvidence(_ summary: String, identifier: String) -> some View {
        Text(summary)
            .font(.caption2.monospaced())
            .foregroundStyle(Color.craftberryMuted)
            .accessibilityIdentifier(identifier)
    }
    #endif

    private func exportAddOn(project: AddOnProject, existingResult: BedrockCompilationResult?) {
        Task {
            let result: BedrockCompilationResult?
            if let existingResult {
                result = existingResult
            } else {
                result = await viewModel.buildArtifact(project)
            }
            guard let result else { return }
            shareArtifact(result.artifact.url)
        }
    }

    private func exportWorld(
        project: AddOnProject,
        existingResult: BedrockCompilationResult?,
        gameMode: BedrockWorldGameMode
    ) {
        Task {
            let addOn: BedrockCompilationResult?
            if let existingResult {
                addOn = existingResult
            } else {
                addOn = await viewModel.buildArtifact(project)
            }
            guard let addOn,
                  let world = await viewModel.buildWorld(project: project, addOn: addOn, gameMode: gameMode)
            else { return }
            shareArtifact(world.artifact.url)
        }
    }

    private func shareArtifact(_ artifactURL: URL) {
        guard let snapshotURL = viewModel.makeShareSnapshot(of: artifactURL) else { return }
        shareSnapshotURL = snapshotURL
        presentedSheet = .share(ShareItem(url: snapshotURL))
    }

    private func cleanupShareSnapshot() {
        guard let shareSnapshotURL else { return }
        viewModel.removeShareSnapshot(at: shareSnapshotURL)
        self.shareSnapshotURL = nil
    }

    private func hero(_ visualResource: VisualResource) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(colors: [Color.craftberryBlue.opacity(0.7), Color.craftberryBackground], startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(uiImage: UIImage(data: PixelArtTextureRenderer.render(visualResource, pixelScale: 6)) ?? UIImage())
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: 138, height: 138)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 200)
    }

    private var composer: some View {
        VStack(spacing: 12) {
            HStack(alignment: .bottom, spacing: 10) {
                ZStack(alignment: .topLeading) {
                    if viewModel.prompt.isEmpty {
                        Text("Describe your add-on…")
                            .foregroundStyle(Color.craftberryMuted)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $viewModel.prompt)
                        // Game terms ("redstone", "netherite") must not be autocorrected, and the
                        // prediction bar displaces the keyboard toolbar's Done button on device.
                        .autocorrectionDisabled()
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(.white)
                        .frame(minHeight: 48, maxHeight: 92)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 3)
                        .focused($isPromptFocused)
                        .accessibilityLabel("Add-on description")
                        .accessibilityIdentifier("craftberry.prompt")
                }
                Button {
                    Task { await viewModel.generate() }
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.headline.weight(.bold))
                        .frame(width: 42, height: 42)
                }
                .buttonStyle(CraftberryRoundButtonStyle())
                .disabled(viewModel.isBusy || viewModel.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Generate add-on")
                .accessibilityIdentifier("craftberry.generate")
            }
            .padding(7)
            .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 25))

            if case .editing = viewModel.state {
                allowanceFooter
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .background(Color.craftberryBackground.opacity(0.96))
    }

    /// Free users see their remaining crafts; Pro users see the app footer as before.
    @ViewBuilder
    private var allowanceFooter: some View {
        if let remaining = proModel.state.freeCraftsRemaining {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { index in
                        Capsule()
                            .fill(index < remaining ? Color.craftberryGold : Color.craftberryPipTray)
                            .frame(width: 12, height: 4)
                    }
                }
                .accessibilityHidden(true)

                Text(remaining == 0 ? "No free crafts left" : "\(remaining) of 5 free crafts left")
                    .foregroundStyle(Color.craftberryMuted)
                    .accessibilityIdentifier("craftberry.freeCrafts")

                Text("·")
                    .foregroundStyle(Color.craftberryMuted)

                Button(remaining == 0 ? "Go Pro" : "Try Pro free") {
                    presentedSheet = .pro(UUID())
                }
                .foregroundStyle(Color.craftberryGold)
                .accessibilityIdentifier("craftberry.proUpgrade")
            }
            .font(.caption2)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("Craftberry exports Bedrock add-ons and ready-to-play worlds")
                .font(.caption2)
                .foregroundStyle(Color.craftberryMuted)
        }
    }
}

private struct PromptSuggestion: View {
    let prompt: String
    let action: () -> Void
    init(_ prompt: String, action: @escaping () -> Void) {
        self.prompt = prompt
        self.action = action
    }

    var body: some View {
        Button(prompt, action: action)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Color.craftberryText)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 13)
            .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct CraftberryMark: View {
    let size: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3)
            .fill(LinearGradient(colors: [.craftberryGold, .craftberryOrange], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.13)
                    .fill(.white)
                    .frame(width: size * 0.32, height: size * 0.32)
                    .rotationEffect(.degrees(45))
            )
            .accessibilityHidden(true)
    }
}

private struct StatTile: View {
    let value: String
    let label: String
    let color: Color
    var body: some View {
        VStack(spacing: 5) {
            Text(value).font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.65)
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(Color.craftberryMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct RecipeBookList: View {
    let project: AddOnProject
    let rows: [RecipeBookRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What's included")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)

            VStack(spacing: 10) {
                ForEach(rows) { row in
                    NavigationLink {
                        RecipeDetailView(project: project, row: row)
                    } label: {
                        HStack(spacing: 12) {
                            ItemIcon(visualResource: row.visualResource, size: 42)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.item.displayName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                Text("\(row.categoryLabel) · \(row.summary)")
                                    .font(.caption)
                                    .foregroundStyle(Color.craftberryMuted)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.craftberryMuted)
                        }
                        .padding(12)
                        .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .accessibilityIdentifier("craftberry.recipeBook.item.\(row.item.id.rawValue)")
                }
            }
        }
    }
}

private struct RecipeDetailView: View {
    let project: AddOnProject
    let row: RecipeBookRow

    private var itemsByID: [ContentID: ItemDefinition] {
        Dictionary(uniqueKeysWithValues: project.items.map { ($0.id, $0) })
    }

    private var visualResourcesByID: [ContentID: VisualResource] {
        Dictionary(uniqueKeysWithValues: project.visualResources.map { ($0.id, $0) })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 14) {
                    ItemIcon(visualResource: row.visualResource, size: 86)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(row.item.displayName)
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(row.categoryLabel)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.craftberryGold)
                    }
                }

                HStack(spacing: 10) {
                    StatTile(value: row.item.traits.combat.map { "+\($0.attackBonus)" } ?? "\(row.item.traits.maximumStackSize)", label: row.item.traits.combat == nil ? "Stack" : "Damage", color: .craftberryOrange)
                    StatTile(value: row.item.traits.durability.map { "\($0.maximum)" } ?? "None", label: "Durability", color: .craftberryBlue)
                }

                if let recipe = row.recipe {
                    RecipeGrid(recipe: recipe, itemsByID: itemsByID, visualResourcesByID: visualResourcesByID)
                    Text(row.summary)
                        .font(.subheadline)
                        .foregroundStyle(Color.craftberryMuted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("No crafting recipe is defined for this item.")
                        .font(.subheadline)
                        .foregroundStyle(Color.craftberryMuted)
                }
            }
            .padding(24)
        }
        .background(Color.craftberryBackground.ignoresSafeArea())
        .navigationTitle("Recipe")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("craftberry.recipeDetail.\(row.item.id.rawValue)")
    }
}

private struct RecipeGrid: View {
    let recipe: RecipeBookRecipe
    let itemsByID: [ContentID: ItemDefinition]
    let visualResourcesByID: [ContentID: VisualResource]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recipe")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(58), spacing: 8), count: 3), spacing: 8) {
                ForEach(Array(recipe.gridReferences().enumerated()), id: \.offset) { _, reference in
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.craftberryRecipeSlot)
                        .frame(width: 58, height: 58)
                        .overlay {
                            if let reference {
                                if case .generated(let id) = reference,
                                   let visualResource = itemsByID[id].flatMap({ visualResourcesByID[$0.visualResourceID] }),
                                   let image = UIImage(data: PixelArtTextureRenderer.render(visualResource, pixelScale: 4)) {
                                    Image(uiImage: image)
                                        .interpolation(.none)
                                        .resizable()
                                        .scaledToFit()
                                        .padding(8)
                                } else {
                                    IngredientLabelGlyph(ingredient: IngredientLabel(reference: reference, itemsByID: itemsByID))
                                }
                            }
                        }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(14)
        .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct ItemIcon: View {
    let visualResource: VisualResource?
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color.craftberryRecipeSlot)
            .frame(width: size, height: size)
            .overlay {
                if let visualResource,
                   let image = UIImage(data: PixelArtTextureRenderer.render(visualResource, pixelScale: 4)) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.13)
                } else {
                    Image(systemName: "cube.fill")
                        .foregroundStyle(Color.craftberryMuted)
                }
            }
            .accessibilityHidden(true)
    }
}

private struct ProjectSummary {
    let visualResource: VisualResource
    let attackBonus: Int
    let durability: Int
    let ingredient: IngredientSummary
    let collectionDescription: String
    let isMaterialSet: Bool
    let sourceCount: Int
    let ingotName: String
    let swordName: String

    init?(project: AddOnProject) {
        // Prefer a combat item (sword/tool/weapon families) so the hero icon and stats read as
        // the "main" item; fall back to the first item with a resolvable visual resource for
        // families with no combat item at all, such as an armor set.
        guard let item = project.items.first(where: { $0.traits.combat != nil })
            ?? project.items.first(where: { itemID in project.visualResources.contains { $0.id == itemID.visualResourceID } }),
              let visualResource = project.visualResources.first(where: { $0.id == item.visualResourceID }) else {
            return nil
        }
        self.visualResource = visualResource
        self.attackBonus = item.traits.combat?.attackBonus ?? 0
        self.durability = item.traits.durability?.maximum ?? 0
        let materialRecipe = project.shapelessRecipes.first
        ingredient = IngredientSummary(reference: materialRecipe?.ingredients.first ?? project.recipes.first?.ingredients["M"] ?? .vanilla("minecraft:diamond"))
        let itemLabel = project.items.count == 1 ? "item" : "items"
        let recipeLabel = project.recipes.count == 1 ? "recipe" : "recipes"
        collectionDescription = "\(project.items.count) \(itemLabel) · \(project.recipes.count) \(recipeLabel)"
        isMaterialSet = materialRecipe != nil
        sourceCount = materialRecipe?.ingredients.count ?? 2
        ingotName = project.items.first(where: { $0.id != item.id })?.displayName ?? "Material"
        swordName = item.displayName
    }
}

private struct IngredientLabelGlyph: View {
    let ingredient: IngredientLabel

    var body: some View {
        if let data = PixelArtTextureRenderer.renderVanillaMaterial(identifier: ingredient.identifier, pixelScale: 4),
           let image = UIImage(data: data) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .padding(4)
        } else {
            Image(systemName: "cube.fill")
                .font(.title2)
                .foregroundStyle(Color.craftberryMuted)
        }
    }
}

private struct MaterialSetRecipePreview: View {
    let ingredient: IngredientSummary
    let sourceCount: Int
    let ingotName: String
    let swordName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Crafting recipes").font(.subheadline.weight(.bold)).foregroundStyle(.white)
            Label("\(sourceCount) \(ingredient.displayName) → \(ingotName) (crafting table)", systemImage: "square.grid.2x2")
            Label("2 \(ingotName) + 1 Stick → \(swordName)", systemImage: "hammer.fill")
        }
        .font(.footnote)
        .foregroundStyle(Color.craftberryMuted)
        .padding(14)
        .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Material collection recipes: \(sourceCount) \(ingredient.displayName) craft one \(ingotName), then two \(ingotName) and one stick craft \(swordName)")
    }
}

private struct IngredientSummary {
    let identifier: String
    let displayName: String

    init(reference: ContentReference) {
        switch reference {
        case .vanilla(let identifier), .tag(let identifier):
            self.identifier = identifier
        case .generated(let id):
            identifier = id.rawValue
        }
        let path = identifier.split(separator: ":", maxSplits: 1).last.map(String.init) ?? identifier
        displayName = path.replacingOccurrences(of: "_", with: " ").capitalized
    }

    var path: String {
        identifier.split(separator: ":", maxSplits: 1).last.map(String.init) ?? identifier
    }
}

private struct CraftingRecipePreview: View {
    let ingredient: IngredientSummary

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Crafting recipe")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                Spacer()
                Text("2 \(ingredient.displayName) + 1 Stick")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.craftberryMuted)
            }

            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { column in
                    VStack(spacing: 7) {
                        ForEach(0..<3, id: \.self) { row in
                            ingredientCell(row: row, column: column)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(14)
        .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Crafting recipe: two \(ingredient.displayName) and one stick in a vertical line")
    }

    @ViewBuilder
    private func ingredientCell(row: Int, column: Int) -> some View {
        let isMaterial = column == 1 && (row == 0 || row == 1)
        let isStick = column == 1 && row == 2

        RoundedRectangle(cornerRadius: 7)
            .fill(Color.craftberryRecipeSlot)
            .frame(width: 44, height: 44)
            .overlay {
                if isMaterial {
                    IngredientGlyph(ingredient: ingredient)
                } else if isStick {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.craftberryStick)
                        .frame(width: 6, height: 26)
                        .rotationEffect(.degrees(38))
                }
            }
    }
}

private struct IngredientGlyph: View {
    let ingredient: IngredientSummary

    var body: some View {
        switch ingredient.path {
        case "blaze_rod":
            Capsule()
                .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                .frame(width: 11, height: 29)
                .rotationEffect(.degrees(38))
        case "redstone":
            Image(systemName: "sparkles")
                .font(.title3.weight(.bold))
                .foregroundStyle(.red)
        case "quartz":
            Image(systemName: "triangle.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .rotationEffect(.degrees(180))
        case "amethyst_shard":
            Image(systemName: "triangle.fill")
                .font(.title3)
                .foregroundStyle(.purple)
                .rotationEffect(.degrees(180))
        case "iron_ingot", "gold_ingot", "netherite_ingot":
            RoundedRectangle(cornerRadius: 3)
                .fill(ingredient.color)
                .frame(width: 25, height: 13)
                .rotationEffect(.degrees(-8))
        case "lapis_lazuli":
            Circle()
                .fill(.blue)
                .frame(width: 20, height: 20)
        case "emerald":
            RoundedRectangle(cornerRadius: 4)
                .fill(.green)
                .frame(width: 20, height: 20)
                .rotationEffect(.degrees(45))
        case "diamond":
            Image(systemName: "diamond.fill")
                .font(.title3)
                .foregroundStyle(Color.craftberryBlue)
        default:
            Image(systemName: "cube.fill")
                .font(.title3)
                .foregroundStyle(Color.craftberryMuted)
        }
    }
}

private struct CraftingProgressIndicator: View {
    @State private var isSpinning = false

    var body: some View {
        ZStack {
            Circle().stroke(Color.craftberrySurface, lineWidth: 3).frame(width: 148, height: 148)
            Circle()
                .trim(from: 0.05, to: 0.67)
                .stroke(Color.craftberryOrange, style: .init(lineWidth: 3, lineCap: .round))
                .frame(width: 148, height: 148)
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
            CraftberryMark(size: 82)
        }
        .onAppear {
            withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) {
                isSpinning = true
            }
        }
        .accessibilityLabel("Generation in progress")
    }
}

private struct AnimatedProgressSteps: View {
    let steps: [String]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.05)) { timeline in
            let activeIndex = Int(timeline.date.timeIntervalSinceReferenceDate / 1.05) % steps.count

            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(spacing: 12) {
                        StepMarker(state: markerState(index: index, activeIndex: activeIndex))
                        Text(step)
                            .font(.subheadline.weight(index == activeIndex ? .bold : .regular))
                            .foregroundStyle(index == activeIndex ? .white : Color.craftberryMuted)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.25), value: activeIndex)
        }
    }

    private func markerState(index: Int, activeIndex: Int) -> StepMarker.State {
        if index < activeIndex { return .complete }
        if index == activeIndex { return .active }
        return .upcoming
    }
}

private struct StepMarker: View {
    enum State { case complete, active, upcoming }
    let state: State

    var body: some View {
        Group {
            switch state {
            case .complete:
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.craftberryBackground)
                    .frame(width: 22, height: 22)
                    .background(Color.craftberryGold, in: Circle())
            case .active:
                Circle()
                    .stroke(Color.craftberryOrange, lineWidth: 2)
                    .frame(width: 22, height: 22)
                    .overlay(Circle().fill(Color.craftberryOrange).frame(width: 8, height: 8))
            case .upcoming:
                Circle()
                    .stroke(Color.craftberrySurface, lineWidth: 2)
                    .frame(width: 22, height: 22)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct CraftberryPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(LinearGradient(colors: [.craftberryGold, .craftberryOrange], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

private struct CraftberrySecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct CraftberryRoundButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(LinearGradient(colors: [.craftberryGold, .craftberryOrange], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

extension Color {
    static let craftberryBackground = Color(red: 0.075, green: 0.079, blue: 0.095)
    static let craftberrySurface = Color(red: 0.118, green: 0.125, blue: 0.15)
    static let craftberryText = Color(red: 0.87, green: 0.875, blue: 0.9)
    static let craftberryMuted = Color(red: 0.54, green: 0.55, blue: 0.61)
    static let craftberryGold = Color(red: 0.95, green: 0.61, blue: 0.22)
    static let craftberryOrange = Color(red: 0.86, green: 0.29, blue: 0.13)
    static let craftberryBlue = Color(red: 0.36, green: 0.61, blue: 0.98)
    static let craftberryRecipeSlot = Color(red: 0.08, green: 0.085, blue: 0.105)
    static let craftberryStick = Color(red: 0.55, green: 0.33, blue: 0.16)
    static let craftberryPipTray = Color(red: 0.227, green: 0.231, blue: 0.259)
}

private extension IngredientSummary {
    var color: Color {
        switch path {
        case "diamond": .craftberryBlue
        case "emerald": .green
        case "iron_ingot": .gray
        case "gold_ingot": .craftberryGold
        case "netherite_ingot": .purple
        case "amethyst_shard": .purple
        case "blaze_rod": .orange
        case "redstone": .red
        case "lapis_lazuli": .blue
        case "quartz": .white
        default: .craftberryMuted
        }
    }
}

private struct ActivitySheet: UIViewControllerRepresentable {
    let url: URL
    let onCompletion: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in onCompletion() }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {
        controller.completionWithItemsHandler = { _, _, _, _ in onCompletion() }
    }
}

private struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private struct PrivacySettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("craftberry.aiConsent.v1") private var aiConsent = false
    @State private var telemetryEnabled: Bool
    @State private var statusMessage: String?

    private let disclosure: PrivacyDisclosure
    private let telemetryManager: TelemetryManager

    init(disclosure: PrivacyDisclosure, telemetryManager: TelemetryManager) {
        self.disclosure = disclosure
        self.telemetryManager = telemetryManager
        _telemetryEnabled = State(initialValue: telemetryManager.isOptedIn)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(disclosure.summary)
                        .font(.body)
                        .foregroundStyle(.white)

                    Toggle("Allow prompt processing by Cloudflare and OpenAI", isOn: $aiConsent)
                        .accessibilityIdentifier("craftberry.aiConsentSetting")
                    Text("This applies to future online generations and revisions. Saved projects can still be built and exported if you turn it off.")
                        .font(.footnote)
                        .foregroundStyle(Color.craftberryMuted)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("What Craftberry handles")
                            .font(.headline)
                            .foregroundStyle(.white)
                        ForEach(disclosure.dataCollected, id: \.self) { item in
                            Label(item, systemImage: "checkmark.circle")
                                .font(.subheadline)
                                .foregroundStyle(Color.craftberryMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Privacy safeguards")
                            .font(.headline)
                            .foregroundStyle(.white)
                        ForEach(disclosure.dataNotCollected, id: \.self) { item in
                            Label(item, systemImage: "xmark.circle")
                                .font(.subheadline)
                                .foregroundStyle(Color.craftberryMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    Toggle(isOn: Binding(
                        get: { telemetryEnabled },
                        set: { isEnabled in
                            telemetryEnabled = isEnabled
                            telemetryManager.setOptedIn(isEnabled)
                            if !isEnabled {
                                statusMessage = "Stored usage events were deleted."
                            }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Save anonymous usage events on this device")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Text("When enabled, Craftberry stores generation attempts and outcomes plus build outcomes on this device. Events older than 30 days are removed the next time the app performs cleanup. Events are never uploaded and never include prompts, artwork, project names, or files.")
                                .font(.footnote)
                                .foregroundStyle(Color.craftberryMuted)
                        }
                    }
                    .tint(.craftberryOrange)
                    .accessibilityIdentifier("craftberry.telemetryOptIn")

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Data retention")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(disclosure.retentionSummary)
                            .font(.subheadline)
                            .foregroundStyle(Color.craftberryMuted)
                    }

                    Button("Delete stored usage events") {
                        telemetryManager.deleteStoredEvents()
                        statusMessage = "Stored usage events were deleted."
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.craftberryOrange)
                    .accessibilityIdentifier("craftberry.deleteTelemetry")

                    if let contactURL = disclosure.contactURL {
                        Link("Privacy contact", destination: contactURL)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.craftberryBlue)
                    } else {
                        Text("Privacy contact information will be configured before distribution.")
                            .font(.footnote)
                            .foregroundStyle(Color.craftberryMuted)
                            .accessibilityIdentifier("craftberry.privacyContactPlaceholder")
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.footnote)
                            .foregroundStyle(Color.craftberryGold)
                            .accessibilityIdentifier("craftberry.privacyStatus")
                    }
                }
                .padding(22)
            }
            .background(Color.craftberryBackground.ignoresSafeArea())
            .navigationTitle("Privacy & Data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private enum PresentedSheet: Identifiable {
    case share(ShareItem)
    case revision(AddOnProject, UUID)
    case privacy(UUID)
    case settings(UUID)
    case pro(UUID)
    case consent(UUID)

    var id: String {
        switch self {
        case .share(let item): "share:\(item.id)"
        case .revision(_, let id): "revision:\(id.uuidString)"
        case .privacy(let id): "privacy:\(id.uuidString)"
        case .settings(let id): "settings:\(id.uuidString)"
        case .pro(let id): "pro:\(id.uuidString)"
        case .consent(let id): "consent:\(id.uuidString)"
        }
    }
}
#endif
