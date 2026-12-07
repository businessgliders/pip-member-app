import SwiftUI

// Home's shop pieces: a one-line nudge under the next class (only when the database has
// something worth saying), and a sideways row of offers. Copy is worded from
// `get_shop_insights` / `get_shop_products`; no maths here.

/// A slim card under "Up next": the intro for new faces, savings for regulars, a top-up when low.
struct HomeShopNudge: View {
    let shop: ShopStore
    let onTap: () -> Void

    var body: some View {
        if let content {
            Button(action: onTap) {
                HStack(spacing: 14) {
                    Image(systemName: content.icon)
                        .font(.system(size: 16, weight: .light))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 40, height: 40)
                        .background(Theme.background, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(content.title)
                            .font(Typo.font(16, .medium, relativeTo: .headline))
                            .foregroundStyle(Theme.ink)
                            .monospacedDigit()
                            .multilineTextAlignment(.leading)
                        Text(content.detail)
                            .font(Typo.secondary)
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 8)
                    Text(content.action.uppercased())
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

    private struct Content {
        let icon: String
        let title: String
        let detail: String
        let action: String
    }

    private var content: Content? {
        guard let insights = shop.insights, !insights.unlimited else { return nil }
        switch insights.kind {
        case .intro:
            guard let intro = shop.intro else { return nil }
            return Content(icon: "sparkles", title: "New here? Start with \(intro.name)",
                           detail: "\(intro.creditsText) for \(intro.priceText).", action: "See offer")
        case .saveWithMembership, .upgrade:
            guard let plan = shop.recommended, insights.savings > 0 else { break }
            return Content(icon: "arrow.up.right", title: "Save \(ShopProduct.money(insights.savings)) a month",
                           detail: "\(plan.name) suits how often you come.", action: "See plan")
        default:
            break
        }
        if insights.low {
            let left = insights.credits == 0 ? "You're out of classes" : (insights.credits == 1 ? "1 class left" : "\(insights.credits) classes left")
            return Content(icon: "circle.hexagongrid", title: left,
                           detail: "Top up so you never miss a class.", action: "Top up")
        }
        return nil
    }
}

/// One card in Home's "The Studio Shop" row.
struct ShopPromo: Identifiable {
    let id: String
    let eyebrow: String
    let title: String
    let detail: String
    var photo: String? = nil
    var product: ShopProduct? = nil

    var isDark: Bool { photo == nil }

    /// What to show this member, most relevant first.
    static func items(for shop: ShopStore) -> [ShopPromo] {
        var items: [ShopPromo] = []
        let insights = shop.insights
        if let plan = shop.recommended, insights?.kind == .saveWithMembership || insights?.kind == .upgrade,
           let savings = insights?.savings, savings > 0 {
            items.append(ShopPromo(id: "pick", eyebrow: "Picked for you", title: "Save \(ShopProduct.money(savings))/mo",
                                   detail: plan.name, product: plan))
        }
        if let intro = shop.intro {
            items.append(ShopPromo(id: "intro", eyebrow: shop.isReturning ? "Welcome back" : "New here",
                                   title: intro.name, detail: "\(intro.creditsText) · \(intro.priceText)",
                                   photo: "class_intro_wide", product: intro))
        }
        if let from = shop.membershipsFrom, insights?.unlimited != true {
            items.append(ShopPromo(id: "memberships", eyebrow: "Memberships", title: "From \(from.priceText)/mo",
                                   detail: from.perClassText ?? "Fresh classes every month",
                                   photo: "hero_2"))
        }
        if let obsessed = shop.obsessed, !obsessed.isMine {
            items.append(ShopPromo(id: "obsessed", eyebrow: "Unlimited", title: obsessed.name,
                                   detail: "\(obsessed.priceText)\(obsessed.priceSuffix ?? "") · come every day", product: obsessed))
        }
        if let pack = shop.packs.first, insights?.unlimited != true {
            items.append(ShopPromo(id: "packs", eyebrow: "Class packs", title: "From \(pack.priceText)",
                                   detail: "No commitment", photo: "class_sculpt_wide"))
        }
        if let gift = shop.giftCard {
            items.append(ShopPromo(id: "gift", eyebrow: "Gift cards", title: "Give the gift of Pilates",
                                   detail: gift.priceText, photo: "hero_4", product: gift))
        }
        return items
    }
}

struct ShopPromoCard: View {
    let promo: ShopPromo
    private let accent = Color(hex: 0xDDA683)

    var body: some View {
        Color.clear
            .frame(height: 176)
            .background {
                if let photo = promo.photo {
                    StudioPhoto(name: photo, fallbacks: ["studio_brampton"], tone: .deep)
                        .overlay {
                            LinearGradient(stops: [
                                .init(color: .clear, location: 0.15),
                                .init(color: .black.opacity(0.65), location: 1)
                            ], startPoint: .top, endPoint: .bottom)
                        }
                } else {
                    ZStack {
                        Theme.fixedInk
                        Image("grain").resizable().scaledToFill().opacity(0.08).blendMode(.screen)
                    }
                }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(promo.eyebrow.uppercased())
                        .font(Typo.label)
                        .tracking(1.4)
                        .foregroundStyle(promo.isDark ? accent : .white.opacity(0.85))
                    Text(promo.title)
                        .font(Typo.serif(22, relativeTo: .title3))
                        .foregroundStyle(promo.isDark ? Theme.cream : .white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(promo.detail)
                        .font(Typo.font(13, .regular, relativeTo: .footnote))
                        .monospacedDigit()
                        .foregroundStyle(promo.isDark ? Theme.cream.opacity(0.75) : .white.opacity(0.85))
                        .lineLimit(1)
                }
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .accessibilityElement(children: .combine)
    }
}
