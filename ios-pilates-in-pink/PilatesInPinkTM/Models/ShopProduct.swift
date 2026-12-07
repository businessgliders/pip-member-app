import Foundation

/// A row from `get_shop_products`. The database already filters to what this member may buy
/// (new vs returning clients) and works out the per-class price; the app only displays it.
nonisolated struct ShopProduct: Decodable, Identifiable, Equatable, Sendable {
    let productId: String
    let name: String
    let variantLabel: String?
    let kind: String
    let family: String?
    let description: String?
    let priceCents: Int?
    let minAmountCents: Int?
    let maxAmountCents: Int?
    let currency: String?
    let isRecurring: Bool?
    let commitmentMonths: Int?
    let credits: Int?
    let isUnlimited: Bool?
    let pricePerClassCents: Int?
    let validityLabel: String?
    let validityStarts: String?
    let maxVisitsPerDay: Int?
    let shareLimit: Int?
    let guestPassesPerCycle: Int?
    let includesFreeSpecialEvents: Bool?
    let earlyCancelFeePerMonthCents: Int?
    let sortOrder: Int?
    let isMyPlan: Bool?
    let canPurchase: Bool?
    let clientStatus: String?
    let bonusCredits: Int?
    let spotsLeft: Int?
    let suitsLabel: String?
    let isPopular: Bool?
    let isFeatured: Bool?

    var id: String { productId }

    enum Kind { case intro, membership, pack, shareable, giftCard, other }

    var kindValue: Kind {
        switch kind {
        case "intro": .intro
        case "membership": .membership
        case "pack": .pack
        case "shareable_pack": .shareable
        case "gift_card": .giftCard
        default: .other
        }
    }

    var unlimited: Bool { isUnlimited ?? false }
    var recurring: Bool { isRecurring ?? false }
    var hasCommitment: Bool { (commitmentMonths ?? 0) > 0 }
    var isMine: Bool { isMyPlan ?? false }
    var purchasable: Bool { canPurchase ?? false }
    var startsOnFirstVisit: Bool { validityStarts == "first_attended_class" }
    var isObsessed: Bool { family == "obsessed" }
    var bonus: Int { bonusCredits ?? 0 }
    var popular: Bool { isPopular ?? false }
    var featured: Bool { isFeatured ?? false }
    /// Limited memberships: spots still open (nil = no limit).
    var isLimited: Bool { spotsLeft != nil }
    var isSoldOut: Bool { spotsLeft == 0 }

    /// "+1 free" on packs with bonus classes.
    var bonusText: String? { bonus > 0 ? "+\(bonus) free" : nil }

    /// "8 spots left", "1 spot left", "Fully booked".
    var spotsText: String? {
        guard let spotsLeft else { return nil }
        if spotsLeft == 0 { return "All spots taken" }
        return spotsLeft == 1 ? "Only 1 spot left" : "Only \(spotsLeft) spots left"
    }

    /// "Pink, I Love" → "I Love": the part after "Pink, " reads better under a PINK eyebrow.
    var shortName: String {
        name.hasPrefix("Pink, ") ? String(name.dropFirst(6)) : name
    }

    // MARK: Display

    /// "$89", "$109", "$6.36"
    static func money(_ cents: Int) -> String {
        let value = Double(cents) / 100
        let whole = cents % 100 == 0
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: "en_CA")
        f.currencySymbol = "$"
        f.minimumFractionDigits = whole ? 0 : 2
        f.maximumFractionDigits = whole ? 0 : 2
        return f.string(from: NSNumber(value: value)) ?? "$\(cents / 100)"
    }

    /// "$109" (+ "/mo" for memberships), "$50 – $350" for gift cards.
    var priceText: String {
        if let priceCents { return Self.money(priceCents) }
        if let minAmountCents, let maxAmountCents {
            return "\(Self.money(minAmountCents)) – \(Self.money(maxAmountCents))"
        }
        return ""
    }

    var priceSuffix: String? { recurring ? "/mo" : nil }

    /// "$21.80 a class"
    var perClassText: String? {
        guard let pricePerClassCents, (credits ?? 0) > 1 else { return nil }
        return "\(Self.money(pricePerClassCents)) a class"
    }

    /// "5 classes a month", "14 classes", "Unlimited classes", "1 class"
    var creditsText: String {
        if unlimited { return "Unlimited classes" }
        guard let credits else { return "" }
        let classes = credits == 1 ? "1 class" : "\(credits) classes"
        return recurring ? "\(classes) a month" : classes
    }

    /// Plain-language lines for the plan sheet, all from database fields.
    var details: [(icon: String, text: String)] {
        var lines: [(String, String)] = []
        if !creditsText.isEmpty { lines.append((unlimited ? "infinity" : "circle.hexagongrid", creditsText)) }
        if bonus > 0 { lines.append(("gift", bonus == 1 ? "Plus 1 bonus class, free" : "Plus \(bonus) bonus classes, free")) }
        if let suitsLabel { lines.append(("figure.pilates", "Suits coming \(suitsLabel.lowercased())")) }
        if let validityLabel {
            lines.append(("calendar", startsOnFirstVisit
                          ? "Use within \(validityLabel) of your first class"
                          : "Use within \(validityLabel)"))
        }
        if startsOnFirstVisit { lines.append(("sparkles", "The clock starts on your first visit, not today")) }
        if let max = maxVisitsPerDay, max > 0 {
            lines.append(("sun.max", max == 1 ? "Up to 1 class a day" : "Up to \(max) classes a day"))
        }
        if let share = shareLimit, share > 0 {
            lines.append(("person.2", share == 1 ? "Share with 1 friend" : "Share with up to \(share) friends"))
        }
        if let passes = guestPassesPerCycle, passes > 0 {
            lines.append(("ticket", passes == 1 ? "1 guest pass a month" : "\(passes) guest passes a month"))
        }
        if includesFreeSpecialEvents ?? false { lines.append(("star", "Free entry to special events")) }
        if recurring {
            if let months = commitmentMonths, months > 0 {
                var text = "\(months)-month commitment"
                if let fee = earlyCancelFeePerMonthCents, fee > 0 {
                    text += " (\(Self.money(fee)) per remaining month to leave early)"
                }
                lines.append(("lock", text))
            } else {
                lines.append(("arrow.uturn.backward", "No commitment: cancel any time"))
            }
            lines.append(("arrow.clockwise", "Renews monthly"))
        }
        return lines
    }
}
