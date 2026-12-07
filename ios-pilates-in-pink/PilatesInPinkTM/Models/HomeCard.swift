import Foundation

/// One row of `home_cards`: an event or announcement in Home's "Studio news" row.
nonisolated struct HomeCard: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let kind: String?
    let sortOrder: Int?
    let eventAt: String?
    let imagePath: String?
    let fallbackAsset: String?
    let headline: String?
    let subtitle: String?
    let actionType: String?
    let actionValue: String?

    var isEvent: Bool { kind == "event" }
    var eventDate: Date? { StudioTime.parse(eventAt) }
    var title: String { headline?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }

    /// Small label above the title: the event's day and time, or "Announcement".
    var eyebrow: String {
        if let date = eventDate {
            return "\(StudioTime.format(date, "EEE MMM d")) · \(StudioTime.time(date))"
        }
        return isEvent ? "Event" : "Announcement"
    }

    var imageURL: URL? {
        guard let path = imagePath?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else { return nil }
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        return URL(string: HomeBanner.storageBase + encoded)
    }

    var action: HomeBanner.Action { HomeBanner.action(type: actionType, value: actionValue) }
}
