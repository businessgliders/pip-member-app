import Foundation
import Observation

/// Home's lower half: the next few classes on the schedule and the "Studio news" cards.
/// Display only — spots and booking state come straight from `get_schedule`.
@Observable
final class HomeFeedStore {
    private(set) var upcoming: [ScheduleSession] = []
    private(set) var hasLoadedUpcoming = false
    private(set) var cards: [HomeCard] = []
    private(set) var rhythm: MemberRhythm?
    private let service = StudioService()

    /// How many classes the "Coming up" row shows.
    private let upcomingLimit = 10

    func refresh() async {
        async let classes: Void = refreshUpcoming()
        async let news: Void = refreshCards()
        _ = await (classes, news)
    }

    func refreshUpcoming() async {
        let service = self.service
        // Rebook and "your usual" change with every booking, so they reload with the classes.
        if case .success(let row) = await captureResult({ try await service.myRhythm() }), row != rhythm {
            rhythm = row
        }
        let now = Date()
        // Today and the next three days, in studio time.
        let from = StudioTime.startOfDay(now)
        let to = StudioTime.addDays(4, to: from)
        switch await captureResult({ try await service.schedule(from: from, to: to) }) {
        case .success(let rows):
            let usual = rhythm?.usual ?? []
            let open = rows.filter { !$0.isCancelled && $0.startDate > now }
                .sorted { $0.startDate < $1.startDate }
            // Their usual classes lead the row (still in time order); the rest follow.
            let mine = open.filter { usual.contains($0.sessionId.lowercased()) }
            let others = open.filter { !usual.contains($0.sessionId.lowercased()) }
            upcoming = Array((mine + others).prefix(upcomingLimit))
            hasLoadedUpcoming = true
        case .failure(let error):
            if !FriendlyError.isCancellation(error) {
                print("Upcoming classes load failed: \(error.localizedDescription)")
                hasLoadedUpcoming = true
            }
        }
    }

    func isUsual(_ session: ScheduleSession) -> Bool {
        rhythm?.usual.contains(session.sessionId.lowercased()) ?? false
    }

    func refreshCards() async {
        let service = self.service
        switch await captureResult({ try await service.homeCards() }) {
        case .success(let rows):
            let sorted = rows.filter { !$0.title.isEmpty }.sorted { ($0.sortOrder ?? 0) < ($1.sortOrder ?? 0) }
            if sorted != cards { cards = sorted }
        case .failure(let error):
            if !FriendlyError.isCancellation(error) {
                print("Home cards load failed: \(error.localizedDescription)")
            }
        }
    }
}
