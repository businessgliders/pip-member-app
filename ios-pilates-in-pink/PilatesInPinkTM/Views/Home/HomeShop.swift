import SwiftUI

// Home's shop pieces, kept quiet so classes lead: one offer line under the next class (also
// posted to the inbox), a slim row of shop cards near the bottom and a one-line merch card.
// Copy is worded from `get_shop_insights` / `get_shop_products`; no maths here.

/// The one offer worth saying right now, if any: the intro for new faces, savings for
/// regulars, a top-up when low. Shown under "Up next" and as a message in the inbox.
struct ShopOffer: Equatable {
    /// Stable per offer, so the inbox dot shows once for each new offer.
    let id: String
    let icon: String
    let title: String
    let detail: String
    let action: String
    /// Opens this plan's sheet; nil means "open the Shop".
    let product: ShopProduct?

    static func == (a: ShopOffer, b: ShopOffer) -> Bool { a.id == b.id }

    static func current(_ shop: ShopStore) -> ShopOffer? {
        guard let insights = shop.insights, !insights.unlimited else { return nil }
        switch insights.kind {
        case .intro:
            guard let intro = shop.intro else { return nil }
            return ShopOffer(id: "intro-\(intro.id)", icon: "sparkles",
                             title: "New here? Start with \(intro.name)",
                             detail: "\(intro.creditsText) for \(intro.priceText).",
                             action: "See offer", product: intro)
        case .afterIntro:
            guard let plan = shop.recommended else { break }
            let left = insights.introCreditsLeft.map { $0 == 1 ? "1 intro class left. " : "\($0) intro classes left. " } ?? ""
            return ShopOffer(id: "after-intro-\(plan.id)", icon: "sparkles",
                             title: "Keep your momentum",
                             detail: "\(left)\(plan.name) suits how often you come.",
                             action: "See plan", product: plan)
        case .saveWithMembership, .upgrade:
            guard let plan = shop.recommended, insights.savings > 0 else { break }
            return ShopOffer(id: "save-\(plan.id)", icon: "arrow.up.right",
                             title: "Save \(ShopProduct.money(insights.savings)) a month",
                             detail: "\(plan.name) suits how often you come.",
                             action: "See plan", product: plan)
        default:
            break
        }
        if insights.low {
            let left = insights.credits == 0 ? "You're out of classes" : (insights.credits == 1 ? "1 class left" : "\(insights.credits) classes left")
            return ShopOffer(id: "low-\(insights.credits)", icon: "circle.hexagongrid", title: left,
                             detail: "Top up so you never miss a class.", action: "Top up", product: nil)
        }
        return nil
    }
}

/// The last offer the member has seen in the inbox (drives the dot on the envelope).
enum OfferInbox {
    static let seenKey = "inbox.seenOfferId"
}

/// A slim card under "Up next".
struct HomeShopNudge: View {
    let offer: ShopOffer
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                Image(systemName: offer.icon)
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 40, height: 40)
                    .background(Theme.background, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.title)
                        .font(Typo.font(16, .medium, relativeTo: .headline))
                        .foregroundStyle(Theme.ink)
                        .monospacedDigit()
                        .multilineTextAlignment(.leading)
                    Text(offer.detail)
                        .font(Typo.secondary)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Text(offer.action.uppercased())
                    .font(Typo.font(11, .medium, relativeTo: .caption2))
                    .tracking(1.3)
                    .lineLimit(1)
                    .fixedSize()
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
        .transition(.opacity)
    }
}

/// One card in Home's "The Studio Shop" row.
struct ShopPromo: Identifiable {
    let id: String
    let eyebrow: String
    let title: String
    let detail: String
    var photo: String? = nil
    var icon: String = "bag"
    var product: ShopProduct? = nil

    /// What to show this member, most relevant first, minus whatever the offer line already says.
    /// Three at most: Home points to the Shop rather than being one.
    static func items(for shop: ShopStore, excluding offer: ShopOffer?) -> [ShopPromo] {
        var items: [ShopPromo] = []
        let insights = shop.insights
        let shown = offer?.product?.id
        if let intro = shop.intro, intro.id != shown, insights?.kind == .intro {
            items.append(ShopPromo(id: "intro", eyebrow: shop.isReturning ? "Welcome back" : "New here",
                                   title: intro.name, detail: "\(intro.creditsText) · \(intro.priceText)",
                                   photo: "class_intro_wide", product: intro))
        }
        if let from = shop.membershipsFrom, insights?.unlimited != true {
            items.append(ShopPromo(id: "memberships", eyebrow: "Memberships", title: "From \(from.priceText)/mo",
                                   detail: from.perClassText ?? "Fresh classes every month",
                                   photo: "hero_2"))
        }
        if let pack = shop.packs.first, insights?.unlimited != true {
            items.append(ShopPromo(id: "packs", eyebrow: "Class packs", title: "From \(pack.priceText)",
                                   detail: "No commitment", photo: "class_sculpt_wide"))
        }
        if let gift = shop.giftCard {
            let promo = ShopPromo(id: "gift", eyebrow: gift.featured ? "Gifting season" : "Gift cards",
                                  title: "Give Pilates", detail: gift.priceText, photo: "hero_4", icon: "gift", product: gift)
            // In gifting season (the database says when) the gift card leads the row.
            if gift.featured { items.insert(promo, at: 0) } else { items.append(promo) }
        }
        return Array(items.prefix(3))
    }
}

/// Compact: a small, softened photo beside the words, on the plain card colour, so the row
/// reads as a list of options rather than a wall of ads.
struct ShopPromoCard: View {
    let promo: ShopPromo

    var body: some View {
        HStack(spacing: 12) {
            Color.clear
                .frame(width: 56, height: 56)
                .overlay {
                    if let photo = promo.photo {
                        StudioPhoto(name: photo, fallbacks: ["studio_brampton"])
                            .mutedPhoto()
                    } else {
                        Image(systemName: promo.icon)
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.blush)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(promo.eyebrow.uppercased())
                    .font(Typo.font(11, .medium, relativeTo: .caption2))
                    .tracking(1.3)
                    .foregroundStyle(Theme.secondaryText)
                Text(promo.title)
                    .font(Typo.font(16, .medium, relativeTo: .headline))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                Text(promo.detail)
                    .font(Typo.font(13, .regular, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Merch on Home is one line: three small pieces, a name, a chevron. The Shop's Merch aisle has the rest.
struct MerchStrip: View {
    let items: [MerchProduct]

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: -14) {
                ForEach(items.prefix(3)) { item in
                    Color.clear
                        .frame(width: 44, height: 44)
                        .overlay { MerchPhoto(item: item, alignment: .top).mutedPhoto() }
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(Theme.card, lineWidth: 2))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Studio Merch")
                    .font(Typo.font(16, .medium, relativeTo: .headline))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(Typo.font(13, .regular, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .light))
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the Merch aisle")
    }

    private var subtitle: String {
        let names = items.prefix(2).map { $0.name.lowercased() }
        let lead = names.isEmpty ? "Wear the movement" : "\(names.joined(separator: ", ")) and more"
        return lead.prefix(1).uppercased() + lead.dropFirst()
    }
}

extension View {
    /// Softens shop photos so they sit behind the class photos: less colour, a warm cream wash.
    func mutedPhoto() -> some View {
        self
            .saturation(0.55)
            .overlay(Theme.background.opacity(0.18))
    }
}
