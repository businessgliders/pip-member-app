import SwiftUI

/// What a plan includes, its price, and how to get it. Paying in the app switches on once the
/// product is linked to Stripe (`can_purchase` from the database); until then it points to the
/// front desk.
struct PlanSheet: View {
    @Environment(ShopStore.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.calmMotion) private var calm
    /// The version on show: a membership can switch between its commitment versions here.
    @State private var product: ShopProduct

    init(product: ShopProduct) {
        _product = State(initialValue: product)
    }

    private var variants: [ShopProduct] { shop.variants(of: product) }

    /// Both a commitment and a no-commitment version exist: offer the choice here, not in the list.
    private var offersCommitment: Bool {
        variants.contains(where: \.hasCommitment) && variants.contains(where: { !$0.hasCommitment })
    }

    private var committed: Binding<Bool> {
        Binding(
            get: { product.hasCommitment },
            set: { want in
                if let other = variants.first(where: { $0.hasCommitment == want }) { product = other }
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                Hairline()
                details
                purchase
            }
            .padding(.horizontal, 24)
            .padding(.top, 32)
            .padding(.bottom, 24)
            .readableWidth(560)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 36, height: 36)
                    .background(Theme.card, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .padding(16)
        }
        .presentationDetents([.large])
        .presentationCornerRadius(Theme.sheetRadius)
        .presentationDragIndicator(.visible)
    }

    private var eyebrow: String {
        switch product.kindValue {
        case .intro: "Intro offer"
        case .membership: product.isObsessed ? "Unlimited membership" : "Membership"
        case .pack: "Class pack"
        case .shareable: "Shareable pack"
        case .giftCard: "Gift card"
        case .other: "Studio shop"
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                EyebrowText(eyebrow, color: Theme.caramel)
                if product.isMine { Chip(text: "Your plan", style: .caramel) }
            }
            Text(product.kindValue == .giftCard ? "Give the gift of Pilates" : product.name)
                .font(Typo.serif(34, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let variant = product.variantLabel {
                Text(variant)
                    .font(Typo.secondary)
                    .foregroundStyle(Theme.secondaryText)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(product.priceText)
                    .font(Typo.font(product.kindValue == .giftCard ? 34 : 48, .light, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                if let suffix = product.priceSuffix {
                    Text(suffix)
                        .font(Typo.font(16, .regular, relativeTo: .body))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                if let perClass = product.perClassText {
                    Text(perClass)
                        .font(Typo.font(14, .medium, relativeTo: .subheadline))
                        .monospacedDigit()
                        .foregroundStyle(Theme.caramel)
                }
            }
            .padding(.top, 6)
            .contentTransition(.numericText())
            .animation(Motion.choose(Motion.ease, calm: calm), value: product.id)
            if offersCommitment {
                CommitmentToggle(committed: committed,
                                 months: variants.compactMap(\.commitmentMonths).filter { $0 > 0 }.min() ?? 3)
                    .padding(.top, 8)
                    .sensoryFeedback(.selection, trigger: product.id)
            }
            if let spots = product.spotsText, !product.isMine {
                Label(spots, systemImage: "person.2")
                    .font(Typo.font(14, .medium, relativeTo: .subheadline))
                    .monospacedDigit()
                    .foregroundStyle(Theme.caramel)
                    .padding(.top, 4)
            }
        }
    }

    @ViewBuilder
    private var details: some View {
        let lines = product.kindValue == .giftCard
            ? [("gift", "Choose any amount from \(product.priceText)")]
            : product.details
        VStack(alignment: .leading, spacing: 16) {
            EyebrowText("What's included")
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Image(systemName: line.0)
                        .font(.system(size: 14, weight: .light))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 20)
                    Text(line.1)
                        .font(Typo.body)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let description = product.description, !description.isEmpty {
                Text(description)
                    .font(Typo.secondary)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var purchase: some View {
        VStack(alignment: .leading, spacing: 14) {
            if product.isMine {
                Text("This is your current plan.")
                    .font(Typo.secondary)
                    .foregroundStyle(Theme.secondaryText)
            } else if product.isSoldOut {
                Text("Every spot is taken right now. Ask the front desk to add you to the list for the next one.")
                    .font(Typo.secondary)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else if product.purchasable {
                // Turned on once Stripe checkout is connected (server-side).
                Button {} label: { Label("Pay with Apple Pay", systemImage: "apple.logo") }
                    .buttonStyle(PillButtonStyle())
                    .disabled(true)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "clock")
                        .font(.system(size: 15, weight: .light))
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Paying in the app is coming soon")
                            .font(Typo.font(15, .medium, relativeTo: .subheadline))
                            .foregroundStyle(Theme.ink)
                        Text("Until then, the front desk can set this up for you in a minute, in person or by phone.")
                            .font(Typo.secondary)
                            .foregroundStyle(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.blush, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                if let phone = StudioInfo.phoneURL {
                    Button { openURL(phone) } label: {
                        Label("Call the studio", systemImage: "phone")
                    }
                    .buttonStyle(PillButtonStyle())
                }
            }
        }
        .padding(.top, 8)
    }
}
