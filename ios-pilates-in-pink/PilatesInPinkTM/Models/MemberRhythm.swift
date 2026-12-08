import Foundation

/// One row from `get_my_rhythm`: next week's twin of their last class, the upcoming classes that
/// match their habits, and how much of this month's membership they've used. All worked out in
/// the database; the app only words it.
nonisolated struct MemberRhythm: Decodable, Equatable, Sendable {
    let rebookSessionId: String?
    let rebookStartsAt: String?
    let rebookClassName: String?
    let rebookInstructorName: String?
    let rebookLastClassAt: String?
    let usualSessionIds: [String]?
    let planName: String?
    let planCreditsPerCycle: Int?
    let planIsUnlimited: Bool?
    let planUsedThisCycle: Int?
    let planRenewsAt: String?
    let classesThisMonth: Int?
    let daysSinceLastClass: Int?
    let isLapsed: Bool?

    var rebookDate: Date? { StudioTime.parse(rebookStartsAt) }
    var renewsDate: Date? { StudioTime.parse(planRenewsAt) }
    var usual: Set<String> { Set((usualSessionIds ?? []).map { $0.lowercased() }) }
    var hasPlan: Bool { planName != nil && planUsedThisCycle != nil }
    var unlimited: Bool { planIsUnlimited ?? false }
    var monthCount: Int { classesThisMonth ?? 0 }
    var lapsed: Bool { isLapsed ?? false }
}

/// One row from `get_class_popularity`: recent bookings per class type, for ordering Explore.
nonisolated struct ClassPopularity: Decodable, Sendable {
    let classCode: String?
    let className: String?
    let recentBookings: Int?
}
