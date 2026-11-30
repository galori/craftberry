#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// Screen 06: the settings sheet, with Subscription as its first section.
struct SettingsView: View {
    @ObservedObject var proModel: ProPurchaseModel
    @Environment(\.dismiss) private var dismiss
    @State private var isPaywallPresented = false
    @State private var feedback: String?

    private let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    private let privacyURL = URL(string: "https://craftberry.app/privacy")!

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    sectionLabel("Subscription")
                    subscriptionCard
                    rowsCard
                    if let feedback {
                        Text(feedback)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.craftberryMuted)
                            .padding(.horizontal, 4)
                            .padding(.top, 10)
                    }
                    Text("Billed through your Apple ID. Cancel anytime in the App Store at least 24 hours before renewal — your add-ons stay yours either way.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.craftberryMuted)
                        .padding(.horizontal, 4)
                        .padding(.top, 12)
                    sectionLabel("About")
                        .padding(.top, 28)
                    aboutCard
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 32)
            }
            .background(Color.craftberryBackground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $isPaywallPresented) {
                ProPurchaseView(model: proModel)
            }
            .task { await proModel.load() }
        }
        .preferredColorScheme(.dark)
    }

    private var subscriptionCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                CraftberryMark(size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(proModel.state.isPro ? "Craftberry Pro" : "Free plan")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(.white)
                        .accessibilityIdentifier("craftberry.settingsPlan")
                    Text(proModel.state.isPro ? "Unlimited crafting" : "5 free crafts, then Pro")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.craftberryMuted)
                }
                Spacer()
                if let status = statusPill {
                    Text(status)
                        .font(.system(size: 11, weight: .heavy))
                        .kerning(0.5)
                        .foregroundStyle(Color.craftberryGold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.craftberryGold.opacity(0.16), in: Capsule())
                }
            }
            .padding(18)
            .background(
                LinearGradient(
                    colors: [Color.craftberryGold.opacity(0.14), Color.craftberryOrange.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            if let remaining = proModel.state.freeCraftsRemaining {
                freeDetails(remaining: remaining)
            } else {
                proDetails
            }
        }
        .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 22))
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private func freeDetails(remaining: Int) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { index in
                        Capsule()
                            .fill(index < 5 - remaining ? Color.craftberryGold : Color.craftberryPipTray)
                            .frame(width: 12, height: 4)
                    }
                }
                .accessibilityHidden(true)
                Text("\(5 - remaining) of 5 free crafts used")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.craftberryMuted)
                    .accessibilityIdentifier("craftberry.settingsCraftsUsed")
            }

            Button {
                isPaywallPresented = true
            } label: {
                Text(remaining == 0 ? "Go Pro" : "Try Pro free")                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(
                        LinearGradient(
                            colors: [.craftberryGold, .craftberryOrange],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        in: RoundedRectangle(cornerRadius: 16)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("craftberry.settingsUpgrade")
        }
        .padding(18)
    }

    private var proDetails: some View {
        VStack(spacing: 0) {
            if let renewsOn = renewsOn {
                rowLabel("Renews", value: renewsOn)
            }
            if let price = proModel.product?.displayPrice {
                rowLabel("Price", value: "\(price) / month")
            }
        }
        .padding(.horizontal, 18)
    }

    private var rowsCard: some View {
        VStack(spacing: 0) {
            linkRow("Manage subscription", systemImage: "arrow.up.right") {
                Task {
                    await proModel.manage()
                    feedback = proModel.message
                }
            }
            .accessibilityIdentifier("craftberry.settingsManage")

            Divider().overlay(Color.craftberryPipTray)

            linkRow("Restore purchases", systemImage: "arrow.clockwise") {
                Task {
                    await proModel.restore()
                    feedback = proModel.message
                }
            }
            .accessibilityIdentifier("craftberry.settingsRestore")
        }
        .padding(.horizontal, 18)
        .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 22))
        .padding(.top, 16)
    }

    private var aboutCard: some View {
        VStack(spacing: 0) {
            urlRow("Terms of Use", url: termsURL)
                .accessibilityIdentifier("craftberry.settingsTerms")
            Divider().overlay(Color.craftberryPipTray)
            urlRow("Privacy Policy", url: privacyURL)
                .accessibilityIdentifier("craftberry.settingsPrivacy")
        }
        .padding(.horizontal, 18)
        .background(Color.craftberrySurface, in: RoundedRectangle(cornerRadius: 22))
        .padding(.top, 10)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 13, weight: .bold))
            .kerning(0.6)
            .foregroundStyle(Color.craftberryMuted)
            .padding(.horizontal, 4)
            .padding(.bottom, 10)
    }

    private func rowLabel(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Color.craftberryMuted)
            Spacer()
            Text(value).fontWeight(.semibold).foregroundStyle(.white)
        }
        .font(.system(size: 15))
        .padding(.vertical, 14)
        .overlay(alignment: .top) {
            Divider().overlay(Color.craftberryPipTray)
        }
    }

    private func linkRow(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.craftberryMuted)
            }
            .padding(.vertical, 16)
        }
        .buttonStyle(.plain)
    }

    private func urlRow(_ title: String, url: URL) -> some View {
        Link(destination: url) {
            HStack {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.craftberryMuted)
            }
            .padding(.vertical, 16)
        }
    }

    private var statusPill: String? {
        switch proModel.state {
        case .pro(let renewsOn): renewsOn == nil ? "CANCELS" : "ACTIVE"
        case .gracePeriod: "ACTIVE"
        case .free, .expired: nil
        }
    }

    private var renewsOn: String? {
        switch proModel.state {
        case .pro(let renewsOn): renewsOn.map { $0.formatted(date: .abbreviated, time: .omitted) }
        case .gracePeriod(let endsOn): endsOn.formatted(date: .abbreviated, time: .omitted)
        case .free, .expired: nil
        }
    }
}
#endif
