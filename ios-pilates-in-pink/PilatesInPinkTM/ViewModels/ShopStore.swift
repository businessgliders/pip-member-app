import Foundation
import Observation

/// The shop's price list, the member's usage insights and the merch catalogue, shared by the
/// Shop tab and Home. The database decides what this member may buy and what to suggest.
@Observable
final class ShopStore {
    private(set) var products: [ShopProduct] = []
    private(set) var insights: ShopInsights?
    private(set) var merch: [MerchProduct] = []
    private(set) var error: FriendlyError?
    private(set) var hasLoaded = false
    private(set) var hasLoadedMerch = false
    @ObservationIgnored private var lastLoad = Date.distantPast
    private let service = StudioService()

    /// Loads everything; skips if it loaded in the last minute unless `force`.
    func load(force: Bool = false) async {
        guard force || Date().timeIntervalSince(lastLoad) > 60 || !hasLoaded else { return }
        lastLoad = Date()
        async let p: Void = loadProducts()
        async let i: Void = loadInsights()
        async let m: Void = loadMerch()
        _ = await (p, i, m)
    }

    /// After a booking, cancel or purchase: usage and balance changed.
    func refreshInsights() async { await loadInsights() }

    private func loadProducts() async {
        let service = self.service
        switch await captureResult({ try await service.shopProducts() }) {
        case .success(let rows):
            products = rows
            error = nil
        case .failure(let err):
            if FriendlyError.isCancellation(err) { return }
            if products.isEmpty { error = FriendlyError.from(err) }
        }
        hasLoaded = true
    }

    private func loadInsights() async {
        let service = self.service
        if case .success(let row) = await captureResult({ try await service.shopInsights() }) {
            insights = row
        }
    }

    private func loadMerch() async {
        let service = self.service
        if case .success(let rows) = await captureResult({ try await service.merchProducts() }) {
            merch = rows
        }
        hasLoadedMerch = true
    }

    // MARK: Lookups

    func product(id: String?) -> ShopProduct? {
        guard let id else { return nil }
        return products.first { $0.productId == id }
    }

    func merch(slug: String?) -> MerchProduct? {
        guard let slug else { return nil }
        return merch.first { $0.slug == slug }
    }

    /// The plan the database picked for this member (intro, a cheaper membership, an upgrade).
    var recommended: ShopProduct? { product(id: insights?.recommendedProductId) }
    /// The pack that covers what they still need this month.
    var suggestedTopUp: ShopProduct? { product(id: insights?.topUpProductId) }
    /// The member's current membership, when it's in the shop list.
    var currentPlan: ShopProduct? { product(id: insights?.currentProductId) }

    var isReturning: Bool {
        (insights?.clientStatus ?? products.first?.clientStatus) == "returning"
    }

    var hasPlan: Bool { insights?.currentProductId != nil }

    var intro: ShopProduct? { products.first { $0.kindValue == .intro } }
    var obsessed: ShopProduct? { products.first { $0.kindValue == .membership && $0.isObsessed } }
    var packs: [ShopProduct] { products.filter { $0.kindValue == .pack } }
    var shareables: [ShopProduct] { products.filter { $0.kindValue == .shareable } }
    var giftCard: ShopProduct? { products.first { $0.kindValue == .giftCard } }

    private var valueMemberships: [ShopProduct] {
        products.filter { $0.kindValue == .membership && !$0.isObsessed }
    }

    /// True when the value memberships come in both a 3-month and a no-commitment version.
    var offersCommitmentChoice: Bool {
        valueMemberships.contains { $0.hasCommitment } && valueMemberships.contains { !$0.hasCommitment }
    }

    func memberships(committed: Bool) -> [ShopProduct] {
        guard offersCommitmentChoice else { return valueMemberships }
        return valueMemberships.filter { $0.hasCommitment == committed }
    }

    /// The 3-month commitment months, for the toggle label ("3 months").
    var commitmentMonths: Int? {
        valueMemberships.compactMap(\.commitmentMonths).filter { $0 > 0 }.min()
    }

    /// One entry per value membership (I Fancy, I Like, I Love), whatever the commitment
    /// versions: the list stays short and the toggle lives in the plan sheet.
    var membershipGroups: [[ShopProduct]] {
        var order: [String] = []
        var groups: [String: [ShopProduct]] = [:]
        for p in valueMemberships {
            if groups[p.name] == nil { order.append(p.name) }
            groups[p.name, default: []].append(p)
        }
        return order.compactMap { groups[$0] }
    }

    /// The other versions of a membership (3-month commitment vs none), itself included.
    func variants(of product: ShopProduct) -> [ShopProduct] {
        guard product.kindValue == .membership, !product.isObsessed else { return [product] }
        let same = valueMemberships.filter { $0.name == product.name }
        return same.isEmpty ? [product] : same
    }

    /// Which version to show first for a group: the member's own, the one the database picked,
    /// else the commitment version (the lower "from" price).
    func lead(of group: [ShopProduct]) -> ShopProduct? {
        group.first(where: \.isMine)
            ?? group.first(where: { $0.id == recommended?.id })
            ?? group.min { ($0.priceCents ?? .max) < ($1.priceCents ?? .max) }
    }

    /// Gift cards lead the Shop in gifting season (the database decides when).
    var isGiftSeason: Bool { giftCard?.featured ?? false }

    /// Lowest membership price, for "Memberships from $109/mo".
    var membershipsFrom: ShopProduct? {
        valueMemberships.filter { $0.priceCents != nil }.min { ($0.priceCents ?? 0) < ($1.priceCents ?? 0) }
    }
}
