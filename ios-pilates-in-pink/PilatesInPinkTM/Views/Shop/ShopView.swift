import SwiftUI

/// Loads the shop's price list. The database decides what this member may buy.
@Observable
final class ShopStore {
    private(set) var products: [ShopProduct] = []
    private(set) var error: FriendlyError?
    private(set) var hasLoaded = false
    private let service = StudioService()

    func load() async {
        let service = self.service
        let result = await captureResult { try await service.shopProducts() }
        switch result {
        case .success(let rows):
            products = rows
            error = nil
        case .failure(let err):
            if FriendlyError.isCancellation(err) { return }
            if products.isEmpty { error = FriendlyError.from(err) }
        }
        hasLoaded = true
    }

    var isReturning: Bool { products.first?.clientStatus == "returning" }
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
}

/// The Studio Shop: intro offers, memberships, class packs, shareable packs and gift cards,
/// styled after pricing.pilatesinpinkstudio.com. Prices, eligibility and per-class prices
/// all come from `get_shop_products`; payment switches on once Stripe is connected.
struct ShopView: View {
    /// Shown as a sheet (from "You're out of credits"): adds a Close button.
    var isSheet = false

    @Environment(StudioStore.self) private var studio
    @Environment(\.calmMotion) private var calm
    @Environment(\.dismiss) private var dismiss
    @State private var shop = ShopStore()
    @State private var committed = true
    @State private var selected: ShopProduct?
    @State private var isFinding = false
    @State private var pendingFromFinder: ShopProduct?
    @State private var appeared = false
    @State private var isHeroCovered = false

    private let heroHeight: CGFloat = 320

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                    .slideOverHeader(calm: calm)
                sheet
            }
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(.container, edges: .top)
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > heroHeight - Theme.sheetRadius - 100
        } action: { _, covered in
            withAnimation(Motion.fade) { isHeroCovered = covered }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(isHeroCovered ? "Studio Shop" : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(isHeroCovered ? .visible : .hidden, for: .navigationBar)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label("Close", systemImage: "xmark") }
                }
            }
        }
        .task {
            await shop.load()
            if !studio.hasLoadedCredits { await studio.refreshCredits() }
            withAnimation(Motion.choose(Motion.easeLong, calm: calm)) { appeared = true }
        }
        .refreshable {
            await shop.load()
            await studio.refreshCredits()
        }
        .sheet(item: $selected) { product in
            PlanSheet(product: product)
        }
        .sheet(isPresented: $isFinding, onDismiss: {
            if let product = pendingFromFinder {
                pendingFromFinder = nil
                selected = product
            }
        }) {
            PlanFinderSheet(shop: shop) { product in
                pendingFromFinder = product
                isFinding = false
            }
        }
        .sensoryFeedback(.selection, trigger: committed)
    }

    // MARK: Hero

    private var hero: some View {
        Color.clear
            .frame(height: heroHeight)
            .overlay { StudioPhoto(name: "hero_3", fallbacks: ["studio_brampton"], alignment: .top, tone: .deep) }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.25), location: 0),
                        .init(color: .clear, location: 0.35),
                        .init(color: .black.opacity(0.55), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    EyebrowText("The Studio Shop", color: .white.opacity(0.85))
                    Text("Find your rhythm.")
                        .font(Typo.serif(38, relativeTo: .largeTitle))
                        .foregroundStyle(.white)
                        .accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24 + Theme.sheetRadius)
            }
            .clipped()
            .accessibilityElement(children: .combine)
    }

    // MARK: Sheet

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 40) {
            if let error = shop.error, shop.products.isEmpty {
                ErrorCard(error: error, actionTitle: "Try again", action: {
                    Task { await shop.load() }
                })
            } else if !shop.hasLoaded {
                VStack(spacing: Theme.gap) {
                    SkeletonBlock(height: 220, radius: Theme.cardRadius)
                    SkeletonBlock(height: 120, radius: Theme.cardRadius)
                }
            } else {
                balance
                ForEach(Array(sectionOrder.enumerated()), id: \.element) { index, section in
                    sectionView(section)
                        .riseIn(appeared)
                        .animation(Motion.choose(Motion.easeLong, calm: calm).delay(Double(index) * Motion.sectionStagger), value: appeared)
                }
                footer
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 40)
        .readableWidth()
        .frame(maxWidth: .infinity)
        .background(Theme.background)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: Theme.sheetRadius, topTrailingRadius: Theme.sheetRadius, style: .continuous))
        .padding(.top, -Theme.sheetRadius)
    }

    private enum Section: Hashable { case intro, finder, memberships, obsessed, packs, share, gift }

    /// New faces see the intro first. Members with a plan see top-ups first.
    private var sectionOrder: [Section] {
        let hasPlan = !(studio.credits?.membershipName ?? "").isEmpty
        var order: [Section] = hasPlan
            ? [.packs, .memberships, .obsessed, .finder, .share, .gift]
            : [.intro, .finder, .memberships, .obsessed, .packs, .share, .gift]
        if shop.intro == nil { order.removeAll { $0 == .intro } }
        if shop.memberships(committed: committed).isEmpty { order.removeAll { $0 == .memberships } }
        if shop.obsessed == nil { order.removeAll { $0 == .obsessed } }
        if shop.packs.isEmpty { order.removeAll { $0 == .packs } }
        if shop.shareables.isEmpty { order.removeAll { $0 == .share } }
        if shop.giftCard == nil { order.removeAll { $0 == .gift } }
        return order
    }

    @ViewBuilder
    private func sectionView(_ section: Section) -> some View {
        switch section {
        case .intro: if let intro = shop.intro { introCard(intro) }
        case .finder: finderCard
        case .memberships: membershipsSection
        case .obsessed: if let obsessed = shop.obsessed { ObsessedSpotlight(product: obsessed) { selected = obsessed } }
        case .packs: packsSection
        case .share: shareSection
        case .gift: if let gift = shop.giftCard { giftCard(gift) }
        }
    }

    // MARK: Balance

    @ViewBuilder
    private var balance: some View {
        if let credits = studio.credits, credits.isUnlimited || credits.creditCount > 0 || !(credits.membershipName ?? "").isEmpty {
            HStack(spacing: 10) {
                Image(systemName: credits.isUnlimited ? "infinity" : "circle.hexagongrid")
                    .font(.system(size: 14, weight: .light))
                Text(credits.isUnlimited ? "You have unlimited classes" : "You have \(credits.chipLabel)")
                    .font(Typo.font(15, .regular, relativeTo: .subheadline))
                    .monospacedDigit()
                Spacer(minLength: 8)
                if let name = credits.membershipName, !name.isEmpty {
                    Text(name)
                        .font(Typo.font(13, .medium, relativeTo: .footnote))
                        .foregroundStyle(Theme.caramel)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(Theme.blush, in: Capsule())
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Intro

    private func introCard(_ product: ShopProduct) -> some View {
        Button { selected = product } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(height: 170)
                    .overlay { StudioPhoto(name: "class_intro_wide", fallbacks: ["class_intro", "hero_1"]) }
                    .clipped()
                VStack(alignment: .leading, spacing: 12) {
                    EyebrowText(shop.isReturning ? "Welcome back" : "New here? Start here", color: Theme.caramel)
                    Text(product.name)
                        .font(Typo.serif(30))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    Text(introLine(product))
                        .font(Typo.secondary)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .firstTextBaseline) {
                        PricePill(product: product, large: true)
                        if let perClass = product.perClassText {
                            Text("Just \(perClass)")
                                .font(Typo.font(14, .regular, relativeTo: .subheadline))
                                .monospacedDigit()
                                .foregroundStyle(Theme.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .light))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows what's included")
    }

    /// "14 classes in your first 14 days. The clock starts on your first visit."
    private func introLine(_ p: ShopProduct) -> String {
        var line = p.creditsText
        if let validity = p.validityLabel { line += " in \(p.startsOnFirstVisit ? "your first " : "")\(validity)" }
        line += "."
        if p.startsOnFirstVisit { line += " The clock starts on your first visit, not today." }
        return line
    }

    // MARK: Help me choose

    private var finderCard: some View {
        Button { isFinding = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .background(Theme.blush, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("Help me choose")
                        .font(Typo.font(17, .medium, relativeTo: .headline))
                        .foregroundStyle(Theme.ink)
                    Text("Three quick questions, one perfect plan.")
                        .font(Typo.secondary)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .light))
                    .foregroundStyle(Theme.secondaryText)
            }
            .cardStyle(padding: 16)
        }
        .buttonStyle(PressableCardStyle())
    }

    // MARK: Memberships

    private var membershipsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShopSectionHeader(eyebrow: "Value", title: "Memberships",
                              subtitle: "Fresh classes every month, at the best price per class.")
            if shop.offersCommitmentChoice {
                CommitmentToggle(committed: $committed, months: shop.commitmentMonths ?? 3)
            }
            VStack(spacing: Theme.gap) {
                ForEach(shop.memberships(committed: committed)) { product in
                    Button { selected = product } label: { MembershipRow(product: product) }
                        .buttonStyle(PressableCardStyle())
                        .transition(.opacity)
                }
            }
            .animation(Motion.choose(Motion.ease, calm: calm), value: committed)
        }
    }

    // MARK: Packs

    private var packsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShopSectionHeader(
                eyebrow: "Flexibility",
                title: !(studio.credits?.membershipName ?? "").isEmpty ? "Top up" : "Class packs",
                subtitle: "No commitment. Come when it suits you."
            )
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.gap), GridItem(.flexible(), spacing: Theme.gap)],
                      spacing: Theme.gap) {
                ForEach(shop.packs) { product in
                    Button { selected = product } label: { PackTile(product: product) }
                        .buttonStyle(PressableCardStyle())
                }
            }
        }
    }

    // MARK: Share

    private var shareSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShopSectionHeader(eyebrow: "Share the love", title: "Bring your people",
                              subtitle: "One pack, shared with friends or family.")
            VStack(spacing: 0) {
                ForEach(Array(shop.shareables.enumerated()), id: \.element.id) { index, product in
                    if index > 0 { Hairline().padding(.horizontal, 18) }
                    Button { selected = product } label: { ShareRow(product: product) }
                        .buttonStyle(PressableCardStyle())
                }
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
    }

    // MARK: Gift

    private func giftCard(_ product: ShopProduct) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ShopSectionHeader(eyebrow: "The perfect gesture", title: "Gift cards", subtitle: nil)
            Button { selected = product } label: {
                HStack(spacing: 16) {
                    Image(systemName: "gift")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 56, height: 56)
                        .background(Theme.blush, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Give the gift of Pilates")
                            .font(Typo.font(17, .medium, relativeTo: .headline))
                            .foregroundStyle(Theme.ink)
                        Text(product.priceText)
                            .font(Typo.secondary)
                            .monospacedDigit()
                            .foregroundStyle(Theme.secondaryText)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(Theme.secondaryText)
                }
                .cardStyle(padding: 16)
            }
            .buttonStyle(PressableCardStyle())
        }
    }

    private var footer: some View {
        Text("Prices in Canadian dollars. Questions? We're happy to help at the front desk or at \(StudioInfo.phoneDisplay).")
            .font(Typo.font(13, .regular, relativeTo: .footnote))
            .foregroundStyle(Theme.secondaryText)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
    }
}
