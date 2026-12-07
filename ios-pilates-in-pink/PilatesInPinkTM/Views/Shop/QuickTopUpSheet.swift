import SwiftUI

/// The out-of-credits moment, right where it happens (booking a class): the pack the database
/// suggests for them, the other packs a tap away, and the full Shop behind one link.
/// Once Stripe is connected, the plan sheet's Apple Pay button pays and the class can be booked
/// straight after; until then it points to the front desk.
struct QuickTopUpSheet: View {
    @Environment(ShopStore.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @State private var selected: ShopProduct?
    @State private var isShowingShop = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                EyebrowText("Out of classes", color: Theme.caramel)
                Text("Top up to book this class.")
                    .font(Typo.serif(28, relativeTo: .title))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Pick a pack, then come back and grab your reformer.")
                    .font(Typo.secondary)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let suggested {
                Button { selected = suggested } label: { suggestedRow(suggested) }
                    .buttonStyle(PressableCardStyle())
            }

            if !otherPacks.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(otherPacks) { pack in
                            Button { selected = pack } label: { TopUpChip(product: pack) }
                                .buttonStyle(PressableCardStyle())
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, 24, for: .scrollContent)
                .padding(.horizontal, -24)
            }

            Button { isShowingShop = true } label: {
                HStack(spacing: 6) {
                    Text("See memberships and all packs")
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium))
                }
            }
            .buttonStyle(QuietButtonStyle())
            .frame(maxWidth: .infinity)
        }
        .padding(24)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(Theme.sheetRadius)
        .presentationDragIndicator(.visible)
        .task { await shop.load() }
        .sheet(item: $selected) { PlanSheet(product: $0) }
        .sheet(isPresented: $isShowingShop) {
            NavigationStack { ShopView(isSheet: true) }
                .presentationCornerRadius(Theme.sheetRadius)
        }
    }

    /// The database's pick for what they still need this month, else the smallest pack.
    private var suggested: ShopProduct? { shop.suggestedTopUp ?? shop.packs.first }

    private var otherPacks: [ShopProduct] { shop.packs.filter { $0.id != suggested?.id } }

    private func suggestedRow(_ pack: ShopProduct) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                EyebrowText("Suggested for you", color: Theme.caramel, size: 11)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("+\(pack.credits ?? 0)")
                        .font(Typo.font(30, .light, relativeTo: .title))
                        .monospacedDigit()
                    Text(pack.credits == 1 ? "class" : "classes")
                        .font(Typo.font(14, .regular, relativeTo: .subheadline))
                        .foregroundStyle(Theme.secondaryText)
                    if let bonus = pack.bonusText { BonusTag(text: bonus) }
                }
                .foregroundStyle(Theme.ink)
                Text([pack.name, pack.validityLabel.map { "use within \($0)" }].compactMap { $0 }.joined(separator: " · "))
                    .font(Typo.font(13, .regular, relativeTo: .footnote))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 8)
            PricePill(product: pack, large: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.caramel, lineWidth: 1.5)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A slim blush line on the class screen when the member has no classes left, before they try
/// to book: one tap opens the quick top-up.
struct OutOfCreditsBanner: View {
    let onTopUp: () -> Void

    var body: some View {
        Button(action: onTopUp) {
            HStack(spacing: 12) {
                Image(systemName: "circle.hexagongrid")
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(Theme.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text("You're out of classes")
                        .font(Typo.font(15, .medium, relativeTo: .subheadline))
                        .foregroundStyle(Theme.ink)
                    Text("Top up in a tap to book this one.")
                        .font(Typo.font(13, .regular, relativeTo: .footnote))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 8)
                Text("TOP UP")
                    .font(Typo.font(11, .medium, relativeTo: .caption2))
                    .tracking(1.3)
                    .foregroundStyle(Theme.primaryLabel)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Theme.primaryFill, in: Capsule())
            }
            .padding(14)
            .background(Theme.blush, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .combine)
    }
}
