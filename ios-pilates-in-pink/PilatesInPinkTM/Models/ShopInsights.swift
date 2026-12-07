import Foundation

/// One row from `get_shop_insights`: the member's own usage and what the database suggests
/// they buy next. Every number is worked out in the database; the app only words it.
nonisolated struct ShopInsights: Decodable, Equatable, Sendable {
    let creditsAvailable: Int?
    let hasUnlimited: Bool?
    let currentProductId: String?
    let currentPlanName: String?
    let currentPlanCredits: Int?
    let clientStatus: String?
    let lifetimeClasses: Int?
    let classesLast30Days: Int?
    let monthlyPace: Double?
    let upcomingBooked: Int?
    let isLowBalance: Bool?
    let runsOutAround: String?
    let packRateCents: Int?
    let recommendation: String?
    let recommendedProductId: String?
    let monthlyCostNowCents: Int?
    let monthlySavingsCents: Int?
    let topUpProductId: String?
    let savedSoFarCents: Int?
    let savedSince: String?
    let introClassesUsed: Int?
    let introCreditsLeft: Int?
    let introExpiresAt: String?

    enum Recommendation: String {
        case intro, afterIntro = "after_intro", saveWithMembership = "save_with_membership", upgrade, topUp = "top_up", onTrack = "on_track", unlimited
    }

    var kind: Recommendation? { recommendation.flatMap(Recommendation.init(rawValue:)) }
    var credits: Int { creditsAvailable ?? 0 }
    var unlimited: Bool { hasUnlimited ?? false }
    var low: Bool { isLowBalance ?? false }
    var savings: Int { monthlySavingsCents ?? 0 }

    /// What their plan has saved them so far (drop-in price of classes taken minus plan cost).
    var savedSoFar: Int { savedSoFarCents ?? 0 }
    var savedSinceDate: Date? { StudioTime.parse(savedSince) }
    var introExpiryDate: Date? { StudioTime.parse(introExpiresAt) }

    /// About how many classes a month they come, rounded for people ("about 3").
    var paceRounded: Int { Int((monthlyPace ?? 0).rounded()) }

    /// When their credits should run out at their pace, in studio time.
    var runsOutDate: Date? {
        guard let runsOutAround else { return nil }
        return StudioTime.parse(runsOutAround)
    }
}
