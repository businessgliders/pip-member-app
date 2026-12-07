import SwiftUI

/// Caramel eyebrow, serif-italic title, optional quiet line, like the pricing site.
struct ShopSectionHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            EyebrowText(eyebrow, color: Theme.caramel)
            Text(title)
                .font(Typo.serif(32))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(Typo.secondary)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// "$109/mo" on a caramel capsule.
struct PricePill: View {
    let product: ShopProduct
    var large = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(product.priceText)
                .font(Typo.font(large ? 18 : 15, .medium, relativeTo: .headline))
            if let suffix = product.priceSuffix {
                Text(suffix)
                    .font(Typo.font(large ? 13 : 12, .regular, relativeTo: .caption))
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(Theme.cream)
        .padding(.horizontal, large ? 16 : 12)
        .frame(height: large ? 38 : 32)
        .background(Theme.caramel, in: Capsule())
    }
}

/// "3 months · save" / "No commitment".
struct CommitmentToggle: View {
    @Binding var committed: Bool
    let months: Int
    @Namespace private var ns
    @Environment(\.calmMotion) private var calm

    var body: some View {
        HStack(spacing: 4) {
            segment("\(months) months · save", isOn: committed) { committed = true }
            segment("No commitment", isOn: !committed) { committed = false }
        }
        .padding(4)
        .background(Theme.card, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
    }

    private func segment(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Motion.choose(Motion.spring, calm: calm)) { action() }
        } label: {
            Text(title.uppercased())
                .font(Typo.font(12, .medium, relativeTo: .caption))
                .tracking(1.2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isOn ? Theme.primaryLabel : Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background {
                    if isOn {
                        Capsule().fill(Theme.primaryFill).matchedGeometryEffect(id: "seg", in: ns)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A value membership: name, how often it suits, classes and per-class price, price pill
/// ("from" when a commitment version is cheaper).
struct MembershipRow: View {
    let product: ShopProduct
    var hasOptions = false
    var badge: String? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                if let badge, !product.isMine {
                    EyebrowText(badge, color: Theme.caramel, size: 11)
                }
                HStack(spacing: 8) {
                    Text(product.name)
                        .font(Typo.font(21, .light, relativeTo: .title3))
                        .foregroundStyle(Theme.ink)
                    if product.isMine { Chip(text: "Your plan", style: .caramel) }
                }
                if let suits = product.suitsLabel {
                    Text(suits)
                        .font(Typo.font(15, .medium, relativeTo: .subheadline))
                        .foregroundStyle(Theme.ink)
                }
                Text([product.creditsText, product.perClassText].compactMap { $0 }.joined(separator: " · "))
                    .font(Typo.font(13, .regular, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if hasOptions {
                    Text("FROM")
                        .font(Typo.font(10, .medium, relativeTo: .caption2))
                        .tracking(1.2)
                        .foregroundStyle(Theme.secondaryText)
                }
                PricePill(product: product)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            if badge != nil, !product.isMine {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.caramel, lineWidth: 1.5)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "+1 FREE" beside a pack's class count.
struct BonusTag: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(Typo.font(10, .medium, relativeTo: .caption2))
            .tracking(1.1)
            .monospacedDigit()
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(Theme.blush, in: Capsule())
    }
}

/// A class pack tile: the class count large, then the name and price.
struct PackTile: View {
    let product: ShopProduct
    var badge: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let badge { EyebrowText(badge, color: Theme.caramel, size: 11) }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(product.credits ?? 0)")
                    .font(Typo.font(44, .light, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Text(product.credits == 1 ? "class" : "classes")
                    .font(Typo.font(14, .regular, relativeTo: .subheadline))
                    .foregroundStyle(Theme.secondaryText)
                if let bonus = product.bonusText { BonusTag(text: bonus) }
            }
            Text(product.name)
                .font(Typo.font(14, .medium, relativeTo: .subheadline))
                .foregroundStyle(Theme.ink)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            if let validity = product.validityLabel {
                Text("Use within \(validity)")
                    .font(Typo.font(12, .regular, relativeTo: .caption))
                    .foregroundStyle(Theme.secondaryText)
            }
            PricePill(product: product)
                .padding(.top, 2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            if badge != nil {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.caramel, lineWidth: 1.5)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A shareable pack: "10 classes · you + 1".
struct ShareRow: View {
    let product: ShopProduct

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(product.name)
                    .font(Typo.font(17, .regular, relativeTo: .headline))
                    .foregroundStyle(Theme.ink)
                HStack(spacing: 8) {
                    Text(subtitle)
                        .font(Typo.font(14, .regular, relativeTo: .subheadline))
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondaryText)
                    if let bonus = product.bonusText { BonusTag(text: bonus) }
                }
            }
            Spacer(minLength: 8)
            PricePill(product: product)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 76)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var parts = [product.creditsText]
        if let share = product.shareLimit, share > 0 { parts.append("you + \(share)") }
        return parts.joined(separator: " · ")
    }
}

/// Dark feature card for the unlimited membership, after the site's long-form hero.
struct ObsessedSpotlight: View {
    let product: ShopProduct
    let onChoose: () -> Void

    private let accent = Color(hex: 0xDDA683)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                EyebrowText("Unlimited", color: accent)
                Spacer()
                if product.isMine {
                    EyebrowText("Your plan", color: accent)
                } else if let spots = product.spotsText {
                    // Honest scarcity: the database counts the spots.
                    Text(spots.uppercased())
                        .font(Typo.font(11, .medium, relativeTo: .caption2))
                        .tracking(1.3)
                        .monospacedDigit()
                        .foregroundStyle(Theme.fixedInk)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Theme.cream, in: Capsule())
                }
            }
            Text("You don't count credits when you're obsessed.")
                .font(Typo.serif(30))
                .foregroundStyle(Theme.cream)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(product.details.filter { $0.icon != "arrow.clockwise" }.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: line.icon)
                            .font(.system(size: 13, weight: .light))
                            .foregroundStyle(accent)
                            .frame(width: 18)
                        Text(line.text)
                            .font(Typo.font(15, .regular, relativeTo: .body))
                            .foregroundStyle(Theme.cream.opacity(0.9))
                    }
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(product.name)
                    .font(Typo.font(14, .medium, relativeTo: .subheadline))
                    .foregroundStyle(Theme.cream.opacity(0.75))
                Spacer()
                Text(product.priceText)
                    .font(Typo.font(34, .light, relativeTo: .title))
                    .monospacedDigit()
                    .foregroundStyle(Theme.cream)
                if let suffix = product.priceSuffix {
                    Text(suffix)
                        .font(Typo.font(14, .regular, relativeTo: .subheadline))
                        .foregroundStyle(Theme.cream.opacity(0.75))
                }
            }
            .padding(.top, 4)
            Button(action: onChoose) {
                Text(product.isMine ? "See my plan" : (product.isSoldOut ? "See details" : "Become obsessed"))
                    .font(Typo.button)
                    .tracking(1.6)
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.fixedInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Theme.cream, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableCardStyle())
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Theme.fixedInk
                Image("grain").resizable().scaledToFill().opacity(0.08).blendMode(.screen)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
