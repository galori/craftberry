#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import StoreKit

@MainActor
final class ProPurchaseModel: ObservableObject {
    @Published private(set) var product: ProProduct?
    @Published private(set) var state: ProEntitlementState = .free(craftsRemaining: 5)
    @Published private(set) var message: String?
    @Published private(set) var isBusy = false
    private let service: ProEntitlementService?
    private var updatesTask: Task<Void, Never>?

    init(service: ProEntitlementService?, state: ProEntitlementState = .free(craftsRemaining: 5)) {
        self.service = service
        self.state = state
    }

    deinit { updatesTask?.cancel() }

    func load() async {
        guard let service else {
            message = "Subscriptions are available in the release build."
            return
        }
        isBusy = true
        defer { isBusy = false }
        if updatesTask == nil {
            let states = await service.states()
            updatesTask = Task { [weak self] in
                for await state in states { self?.state = state }
            }
        }
        state = await service.start()
        do {
            product = try await service.loadProduct()
            message = nil
        } catch {
            message = "Couldn't load subscription pricing. Check your connection and retry."
        }
    }

    func purchase() async {
        guard let service, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        switch await service.purchase() {
        case .purchased:
            state = await service.state
            message = "Pro is active. Close this sheet and try your generation again."
        case .pending:
            message = "Your purchase is awaiting approval. Pro will activate after approval."
        case .cancelled:
            message = nil
        case .failed, .unavailable:
            message = "Couldn't activate Pro. Retry or restore purchases; an existing subscription won't be charged again."
        }
    }

    func restore() async {
        guard let service, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let result = try await service.restore()
            state = await service.state
            message = result == .restored ? "Pro restored. You can keep creating." : "No active subscription was found."
        } catch {
            message = "Couldn't restore Pro. Check your connection and retry."
        }
    }

    func manage() async {
        do { try await service?.manageSubscriptions() } catch {
            message = "Couldn't open subscription settings. Try again later."
        }
    }

    /// Applies the allowance reported by the last generation response.
    func applyAllowance(_ allowance: GenerationAllowance) async {
        guard let service else { return }
        state = await service.updateAllowance(
            freeCraftsRemaining: allowance.freeCraftsRemaining,
            isPro: allowance.isPro
        )
    }
}

struct ProPurchaseView: View {
    @ObservedObject var model: ProPurchaseModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Keep creating with Craftberry Pro").font(.largeTitle.bold())
                    Text("Start with five free add-on generations. Pro lets you continue generating and revising Minecraft Bedrock add-ons.")
                    Text("Existing projects stay available to open, build, and export without a subscription. Generation rate limits apply.")
                    if model.state.isPro {
                        Label("Pro is active", systemImage: "checkmark.seal.fill")
                    } else if let product = model.product {
                        Text("\(product.displayPrice) per month").font(.title2.bold())
                        if product.isEligibleForIntroOffer, let trial = product.freeTrialDescription {
                            Text("\(trial), then \(product.displayPrice) per month.")
                        }
                        Button("Subscribe to Pro") { Task { await model.purchase() } }
                            .buttonStyle(.borderedProminent)
                            .disabled(model.isBusy)
                            .accessibilityIdentifier("craftberry.subscribe")
                    }
                    if model.isBusy { ProgressView() }
                    if let message = model.message {
                        Text(message).accessibilityIdentifier("craftberry.proMessage")
                    }
                    Button("Retry / Refresh") { Task { await model.load() } }.disabled(model.isBusy)
                    Button("Restore Purchases") { Task { await model.restore() } }
                        .disabled(model.isBusy)
                        .accessibilityIdentifier("craftberry.restorePurchases")
                    Button("Manage Subscription") { Task { await model.manage() } }.disabled(model.isBusy)
                    Text("Payment is charged to your Apple Account. The subscription renews automatically unless canceled at least 24 hours before the current period ends. Any free trial is available only to eligible subscribers. Manage or cancel in your Apple Account settings.")
                        .font(.footnote)
                    Link("Privacy Policy", destination: URL(string: "https://craftberry.app/privacy")!)
                        .accessibilityIdentifier("craftberry.proPrivacy")
                    Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                }
                .padding()
            }
            .navigationTitle("Craftberry Pro")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await model.load() }
        }
    }
}
#endif
