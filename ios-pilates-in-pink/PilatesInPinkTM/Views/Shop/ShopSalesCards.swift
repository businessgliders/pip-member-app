import SwiftUI

// The Shop's personal cards: the member's balance with one-tap top-ups, the plan the database
// picked for them, and a gentle membership nudge. Every number comes from `get_shop_insights`
// or `get_shop_products`; these views only word it.

/// "Classes" / "Merch" switch at the top of the Shop tab.
struct AislePicker: View {
    @Binding var selection: ShopAisle
    @Namespace private var ns
    @Environment(\.calmMotion) private var calm

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ShopAisle.allCases, id: \.self) { aisle in
                let isOn = selection == aisle
                Button {
                    withAnimation(Motion.choose(Motion.spring, calm: calm)) { selection = aisle }
                } label: {
                    Text(aisle.title.uppercased())
                        .font(Typo.font(12, .medium, relativeTo: .caption))
                        .tracking(1.4)
                        .foregroundStyle(isOn ? Theme.primaryLabel : Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background {
                            if isOn {
                                Capsule().fill(Theme.primaryFill).matchedGeometryEffect(id: "aisle", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.card, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - Balance + quick top-up

/// "16 classes left", how long that lasts at their pace, and packs to add in one tap.
struct BalanceCard: View {
    let insights: ShopInsights
    let planName: String?
    let renews: Date?
    let topUps: [ShopProduct]
    let suggested: ShopProduct?
    let onPick: (ShopProduct) -> Void

    private var isOut: Bool { !insights.unlimited && insights.credits == 0 }
    /// Only point at one pack when they're running low.
    private var showsSuggestion: Bool { suggested != nil && (insights.low || isOut) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if insights.unlimited {
                    Text("Unlimited")
                        .font(Typo.serif(30, relativeTo: .title))
                } else {
                    Text("\(insights.credits)")
                        .font(Typo.font(38, .light, relativeTo: .largeTitle))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(insights.credits == 1 ? "class left" : "classes left")
                        .font(Typo.font(15, .regular, relativeTo: .subheadline))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 8)
                if let planName, !planName.isEmpty {
                    Chip(text: planName, style: .caramel)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(Theme.ink)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(insights.unlimited ? "Your balance: unlimited" : "Your balance: \(insights.credits) \(insights.credits == 1 ? "class" : "classes") left")

            Text(paceLine)
                .font(Typo.secondary)
                .foregroundStyle(insights.low && !insights.unlimited ? Theme.ink : Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if let saved = savedLine {
                Label(saved, systemImage: "sparkles")
                    .font(Typo.font(14, .medium, relativeTo: .subheadline))
                    .monospacedDigit()
                    .foregroundStyle(Theme.caramel)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !insights.unlimited, !topUps.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("QUICK TOP-UP")
                        .font(Typo.label)
                        .tracking(1.4)
                        .foregroundStyle(Theme.secondaryText)
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(topUps) { pack in
                                Button { onPick(pack) } label: {
                                    TopUpChip(product: pack, isSuggested: pack.id == suggested?.id && showsSuggestion,
                                              reservesBadge: showsSuggestion)
                                }
                                .buttonStyle(PressableCardStyle())
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden)
                    .contentMargins(.horizontal, 20, for: .scrollContent)
                    .padding(.horizontal, -20)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(insights.low && !insights.unlimited ? Theme.blush : Theme.card,
                    in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    /// "You've saved $142 on your plan since March." Worked out by the database.
    private var savedLine: String? {
        guard insights.savedSoFar > 0 else { return nil }
        let amount = ShopProduct.money(insights.savedSoFar)
        if let since = insights.savedSinceDate,
           !StudioTime.calendar.isDate(since, equalTo: .now, toGranularity: .month) {
            return "You've saved \(amount) on your plan since \(StudioTime.format(since, "MMMM"))."
        }
        return "You've saved \(amount) on your plan so far."
    }

    private var paceLine: String {
        if insights.unlimited {
            if let renews { return "Come as often as you like. Renews \(StudioTime.format(renews, "MMM d"))." }
            return "Come as often as you like."
        }
        if isOut { return "You're out of classes. Top up to book your next one." }
        if insights.low { return "Running low. Top up now so you never miss a class." }
        let pace = insights.paceRounded
        if pace > 0, let date = insights.runsOutDate {
            let times = pace == 1 ? "once" : "about \(pace) times"
            return "You come \(times) a month, so these should last until about \(StudioTime.format(date, "MMMM d"))."
        }
        if let renews { return "Fresh classes arrive \(StudioTime.format(renews, "MMM d"))." }
        return "Book your next class whenever you're ready."
    }
}

/// A pack as a small tap-to-buy chip: "3 classes · $69".
struct TopUpChip: View {
    let product: ShopProduct
    var isSuggested = false
    /// Keeps every chip the same height when one of them carries the label.
    var reservesBadge = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if reservesBadge {
                Text(isSuggested ? "SUGGESTED" : " ")
                    .font(Typo.font(10, .medium, relativeTo: .caption2))
                    .tracking(1.2)
                    .foregroundStyle(Theme.caramel)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("+\(product.credits ?? 0)")
                    .font(Typo.font(20, .light, relativeTo: .title3))
                    .monospacedDigit()
                Text(product.credits == 1 ? "class" : "classes")
                    .font(Typo.font(13, .regular, relativeTo: .footnote))
                    .foregroundStyle(Theme.secondaryText)
            }
            .foregroundStyle(Theme.ink)
            Text(product.priceText)
                .font(Typo.font(15, .medium, relativeTo: .subheadline))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(minWidth: 92, alignment: .leading)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isSuggested ? Theme.ink : Theme.hairline, lineWidth: isSuggested ? 1.5 : 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Add \(product.creditsText) for \(product.priceText)\(isSuggested ? ", suggested" : "")")
    }
}

// MARK: - The plan picked for them

/// Dark card: "Save $61 a month." with their pace, today's cost and the plan side by side.
struct SavingsCard: View {
    let insights: ShopInsights
    let product: ShopProduct
    let current: ShopProduct?
    let onChoose: () -> Void

    private let accent = Color(hex: 0xDDA683)
    private var isUpgrade: Bool { insights.kind == .upgrade }
    private var isAfterIntro: Bool { insights.kind == .afterIntro }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            EyebrowText(isAfterIntro ? "Keep your momentum" : (isUpgrade ? "Time to level up" : "Picked for you"), color: accent)
            Text(headline)
                .font(Typo.serif(32))
                .foregroundStyle(Theme.cream)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(bodyLine)
                .font(Typo.font(15, .regular, relativeTo: .body))
                .foregroundStyle(Theme.cream.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)

            if let now = insights.monthlyCostNowCents, now > 0 {
                HStack(spacing: 10) {
                    compareBox(title: isUpgrade ? "Now, with top-ups" : "Now, on packs",
                               price: ShopProduct.money(now), highlighted: false)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(accent)
                    compareBox(title: "With \(product.shortName)",
                               price: product.priceText, highlighted: true)
                }
                .accessibilityElement(children: .combine)
            }

            Button(action: onChoose) {
                Text("See \(product.shortName)")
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

    private var headline: String {
        if isAfterIntro, insights.savings <= 0 { return "Keep the rhythm going." }
        if insights.savings > 0 { return "Save \(ShopProduct.money(insights.savings)) a month." }
        return isUpgrade ? "More classes, for your rhythm." : "Come more, pay less."
    }

    private var bodyLine: String {
        let pace = insights.paceRounded
        let gives = "\(product.name) gives you \(product.creditsText.lowercased()) for \(product.priceText)\(product.priceSuffix ?? "")."
        if isAfterIntro {
            var line = ""
            if let used = insights.introClassesUsed, used > 0 {
                line = used == 1 ? "You've been to your first class. " : "You've been to \(used) classes. "
            }
            if let left = insights.introCreditsLeft {
                line += left == 1 ? "1 intro class left" : "\(left) intro classes left"
                if let ends = insights.introExpiryDate { line += ", until \(StudioTime.format(ends, "MMMM d"))" }
                line += ". "
            }
            return line + gives
        }
        if isUpgrade, let current {
            return "You've been coming about \(pace) times a month, more than the \(current.creditsText.lowercased()) in \(current.name). \(gives)"
        }
        return "You come about \(pace) times a month. \(gives)"
    }

    private func compareBox(title: String, price: String, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(Typo.font(10, .medium, relativeTo: .caption2))
                .tracking(1.2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(highlighted ? Theme.fixedInk.opacity(0.7) : Theme.cream.opacity(0.6))
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(price)
                    .font(Typo.font(22, .light, relativeTo: .title3))
                    .monospacedDigit()
                Text("/mo")
                    .font(Typo.font(12, .regular, relativeTo: .caption))
            }
            .foregroundStyle(highlighted ? Theme.fixedInk : Theme.cream.opacity(0.75))
            .strikethrough(!highlighted && insights.savings > 0, color: Theme.cream.opacity(0.5))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlighted ? Theme.cream : Theme.cream.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// For members paying as they go when a plan wouldn't save them money yet.
struct MembershipNudge: View {
    let from: ShopProduct
    let packRateCents: Int?
    let onCompare: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EyebrowText("Coming more often?", color: Theme.caramel)
            Text("Memberships start at \(from.priceText) a month.")
                .font(Typo.serif(26))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(line)
                .font(Typo.secondary)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onCompare) {
                HStack(spacing: 6) {
                    Text("Compare memberships")
                    Image(systemName: "arrow.down").font(.system(size: 12, weight: .regular))
                }
            }
            .buttonStyle(PillButtonStyle(kind: .secondary))
            .padding(.top, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private var line: String {
        var text = "Fresh classes every month"
        if let perClass = from.perClassText { text += ", from \(perClass)" }
        if let packRateCents { text += ". Class packs are \(ShopProduct.money(packRateCents)) a class" }
        return text + "."
    }
}
