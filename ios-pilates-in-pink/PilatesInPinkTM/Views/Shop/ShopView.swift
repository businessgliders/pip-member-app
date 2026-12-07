import SwiftUI

/// The Studio Shop (its own tab): two aisles, Classes and Merch.
///
/// Classes leads with the member's own balance and quick top-ups, then the database's
/// suggestion for them (the intro, a membership that would save money, or an upgrade), then the
/// full price list. Prices, eligibility, usage and savings all come from the database
/// (`get_shop_products`, `get_shop_insights`, `get_merch_products`); payment switches on once
/// Stripe is connected.
struct ShopView: View {
    /// Shown as a sheet (from "You're out of credits"): classes only, with a Close button.
    var isSheet = false

    @Environment(StudioStore.self) private var studio
    @Environment(ShopStore.self) private var shop
    @Environment(Router.self) private var router
    @Environment(\.calmMotion) private var calm
    @Environment(\.dismiss) private var dismiss
    @State private var selected: ShopProduct?
    @State private var selectedMerch: MerchProduct?
    @State private var isFinding = false
    @State private var pendingFromFinder: ShopProduct?
    @State private var appeared = false
    @State private var isHeroCovered = false

    private let heroHeight: CGFloat = 330

    private var aisle: ShopAisle { isSheet ? .classes : router.shopAisle }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    hero
                        .slideOverHeader(calm: calm)
                    sheet(proxy)
                }
            }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y + geo.contentInsets.top > heroHeight - Theme.sheetRadius - 100
            } action: { _, covered in
                withAnimation(Motion.fade) { isHeroCovered = covered }
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(isHeroCovered ? (aisle == .merch ? "Merch" : "Studio Shop") : "")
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
            await shop.load(force: true)
            await studio.refreshCredits()
        }
        .sheet(item: $selected) { product in
            PlanSheet(product: product)
        }
        .sheet(item: $selectedMerch) { item in
            MerchSheet(item: item, pairWith: shop.merch(slug: item.pairWithSlug)) { next in
                selectedMerch = next
            }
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
    }

    // MARK: Hero

    private var hero: some View {
        Color.clear
            .frame(height: heroHeight)
            .overlay {
                ZStack {
                    StudioPhoto(name: "hero_3", fallbacks: ["studio_brampton"], alignment: .top, tone: .deep)
                        .opacity(aisle == .classes ? 1 : 0)
                    StudioPhoto(name: "merch_tote", fallbacks: ["studio_brampton"], alignment: .top, tone: .deep)
                        .opacity(aisle == .merch ? 1 : 0)
                }
                .animation(Motion.choose(Motion.easeLong, calm: calm), value: aisle)
            }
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
                    EyebrowText(aisle == .merch ? "The Merch Collection" : "The Studio Shop", color: .white.opacity(0.85))
                    Text(aisle == .merch ? "Wear the movement." : "Find your rhythm.")
                        .font(Typo.serif(38, relativeTo: .largeTitle))
                        .foregroundStyle(.white)
                        .contentTransition(.opacity)
                        .accessibilityAddTraits(.isHeader)
                    if aisle == .classes, shop.hasLoaded, !shop.products.isEmpty, shop.insights?.unlimited != true {
                        finderButton
                            .padding(.top, 6)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24 + Theme.sheetRadius)
            }
            .clipped()
    }

    /// The quiz, one tap from the top of the Shop.
    private var finderButton: some View {
        Button { isFinding = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .regular))
                Text("HELP ME CHOOSE")
                    .font(Typo.font(11, .medium, relativeTo: .caption2))
                    .tracking(1.3)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .glass(Capsule(), interactive: true)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityHint("Three quick questions to find your plan")
    }

    // MARK: Sheet

    private func sheet(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 32) {
            if !isSheet {
                AislePicker(selection: Bindable(router).shopAisle)
            }
            switch aisle {
            case .classes: classesAisle(proxy)
            case .merch: merchAisle
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 40)
        .readableWidth()
        .frame(maxWidth: .infinity)
        .background(Theme.background)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: Theme.sheetRadius, topTrailingRadius: Theme.sheetRadius, style: .continuous))
        .padding(.top, -Theme.sheetRadius)
    }

    // MARK: Classes aisle

    @ViewBuilder
    private func classesAisle(_ proxy: ScrollViewProxy) -> some View {
        if let error = shop.error, shop.products.isEmpty {
            ErrorCard(error: error, actionTitle: "Try again", action: {
                Task { await shop.load(force: true) }
            })
        } else if !shop.hasLoaded {
            VStack(spacing: Theme.gap) {
                SkeletonBlock(height: 200, radius: Theme.cardRadius)
                SkeletonBlock(height: 220, radius: Theme.cardRadius)
                SkeletonBlock(height: 120, radius: Theme.cardRadius)
            }
        } else {
            VStack(alignment: .leading, spacing: 40) {
                ForEach(Array(sectionOrder.enumerated()), id: \.element) { index, section in
                    sectionView(section, proxy: proxy)
                        .id(section)
                        .riseIn(appeared)
                        .animation(Motion.choose(Motion.easeLong, calm: calm).delay(Double(min(index, 4)) * Motion.sectionStagger), value: appeared)
                }
                footer
            }
        }
    }

    private enum Section: Hashable {
        case balance, intro, pick, nudge, memberships, obsessed, packs, share, merch, gift
    }

    /// Built around what the database says about this member:
    /// - new faces: the intro first;
    /// - paying as they go: their balance with quick top-ups, then a membership that would save
    ///   them money (or a gentle membership nudge);
    /// - on a plan: their balance and top-ups, then an upgrade when they keep running out.
    private var sectionOrder: [Section] {
        let insights = shop.insights
        let rec = insights?.kind
        let unlimited = insights?.unlimited == true
        // Unlimited members have every class already: no plans or packs, just merch and gifts.
        if unlimited {
            var order: [Section] = []
            if insights != nil { order.append(.balance) }
            if shop.giftCard != nil { order.append(.gift) }
            if !shop.merch.isEmpty { order.append(.merch) }
            return order
        }
        let showsBalance = insights != nil && (shop.hasPlan || (insights?.credits ?? 0) > 0)
        var order: [Section] = []
        if showsBalance { order += [.balance] }
        if rec == .intro, shop.intro != nil {
            order += [.intro]
        } else {
            if showsPick {
                order += [.pick]
            } else if !shop.hasPlan, shop.membershipsFrom != nil, insights?.introCreditsLeft == nil {
                // (Not while they're still on the intro: no selling mid-intro.)
                order += [.nudge]
            }
            if shop.intro != nil { order += [.intro] }
        }
        // "Help me choose" lives on the hero, so memberships come straight after.
        var tail: [Section] = [.memberships, .obsessed, .packs, .share, .merch, .gift]
        if shop.isGiftSeason { tail = [.gift] + tail.filter { $0 != .gift } }
        order += tail
        if shop.membershipGroups.isEmpty { order.removeAll { $0 == .memberships } }
        if shop.obsessed == nil { order.removeAll { $0 == .obsessed } }
        if shop.packs.isEmpty { order.removeAll { $0 == .packs } }
        if shop.shareables.isEmpty { order.removeAll { $0 == .share } }
        if shop.merch.isEmpty { order.removeAll { $0 == .merch } }
        if shop.giftCard == nil { order.removeAll { $0 == .gift } }
        return order
    }

    /// The database picked a plan for them: a saving, an upgrade, or what comes after the intro.
    private var showsPick: Bool {
        guard let rec = shop.insights?.kind, shop.recommended != nil else { return false }
        return rec == .saveWithMembership || rec == .upgrade || rec == .afterIntro
    }

    /// At most one plan is highlighted on the screen, so the highlight means something.
    private enum Highlight: Equatable { case intro, pick, topUp, popular, none }

    private var highlight: Highlight {
        if shop.insights?.kind == .intro, shop.intro != nil { return .intro }
        if showsPick { return .pick }
        if let insights = shop.insights, insights.low, shop.suggestedTopUp != nil { return .topUp }
        if shop.products.contains(where: { $0.popular && $0.kindValue == .membership }) { return .popular }
        return .none
    }

    @ViewBuilder
    private func sectionView(_ section: Section, proxy: ScrollViewProxy) -> some View {
        switch section {
        case .balance:
            if let insights = shop.insights {
                BalanceCard(
                    insights: insights,
                    planName: studio.credits?.membershipName,
                    renews: studio.credits?.renewsDate,
                    topUps: shop.packs,
                    suggested: highlight == .topUp ? shop.suggestedTopUp : nil,
                    onPick: { selected = $0 }
                )
            }
        case .intro: if let intro = shop.intro { introCard(intro) }
        case .pick:
            if let insights = shop.insights, let product = shop.recommended {
                SavingsCard(insights: insights, product: product, current: shop.currentPlan) { selected = product }
            }
        case .nudge:
            if let from = shop.membershipsFrom {
                MembershipNudge(from: from, packRateCents: shop.insights?.packRateCents) {
                    withAnimation(Motion.choose(Motion.easeLong, calm: calm)) {
                        proxy.scrollTo(Section.memberships, anchor: .top)
                    }
                }
            }
        case .memberships: membershipsSection
        case .obsessed: if let obsessed = shop.obsessed { ObsessedSpotlight(product: obsessed) { selected = obsessed } }
        case .packs: packsSection
        case .share: shareSection
        case .merch: merchRow
        case .gift: if let gift = shop.giftCard { giftCard(gift) }
        }
    }

    // MARK: Intro

    /// Compact: a small photo beside the offer, so the balance above and the memberships
    /// below stay within reach.
    private func introCard(_ product: ShopProduct) -> some View {
        Button { selected = product } label: {
            HStack(spacing: 14) {
                Color.clear
                    .frame(width: 92)
                    .frame(maxHeight: .infinity)
                    .overlay { StudioPhoto(name: "class_intro_wide", fallbacks: ["class_intro", "hero_1"]) }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 5) {
                    EyebrowText(shop.isReturning ? "Welcome back offer" : "Best way to start", color: Theme.caramel)
                    Text(product.name)
                        .font(Typo.serif(22, relativeTo: .title3))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(introLine(product))
                        .font(Typo.font(13, .regular, relativeTo: .footnote))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        PricePill(product: product)
                        if let perClass = product.perClassText {
                            Text(perClass)
                                .font(Typo.font(13, .regular, relativeTo: .footnote))
                                .monospacedDigit()
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .light))
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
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
        if p.startsOnFirstVisit { line += " Starts on your first visit." }
        return line
    }

    /// One row per membership, picked by how often you come. The commitment choice waits
    /// inside the plan sheet, so the list stays short.
    private var membershipsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShopSectionHeader(eyebrow: "Value", title: "Memberships",
                              subtitle: "Fresh classes every month. Pick by how often you come.")
            VStack(spacing: Theme.gap) {
                ForEach(membershipLeads, id: \.product.id) { lead in
                    Button { selected = lead.product } label: {
                        MembershipRow(product: lead.product, hasOptions: lead.hasOptions,
                                      badge: highlight == .popular && lead.isPopular ? "Most popular" : nil)
                    }
                    .buttonStyle(PressableCardStyle())
                }
            }
        }
    }

    private var membershipLeads: [(product: ShopProduct, hasOptions: Bool, isPopular: Bool)] {
        shop.membershipGroups.compactMap { group in
            shop.lead(of: group).map { ($0, group.count > 1, group.contains(where: \.popular)) }
        }
    }

    // MARK: Packs

    private var packsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShopSectionHeader(
                eyebrow: "Flexibility",
                title: shop.hasPlan ? "Top up" : "Class packs",
                subtitle: "No commitment. Come when it suits you."
            )
            LazyVGrid(columns: twoColumns, spacing: Theme.gap) {
                ForEach(shop.packs) { product in
                    Button { selected = product } label: {
                        PackTile(product: product)
                    }
                    .buttonStyle(PressableCardStyle())
                }
            }
        }
    }

    private var twoColumns: [GridItem] {
        [GridItem(.flexible(), spacing: Theme.gap), GridItem(.flexible(), spacing: Theme.gap)]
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

    // MARK: Merch row (cross-sell inside the classes aisle)

    private var merchRow: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .lastTextBaseline) {
                ShopSectionHeader(eyebrow: "From the studio shelf", title: "Merch", subtitle: nil)
                Spacer()
                if !isSheet {
                    Button {
                        withAnimation(Motion.choose(Motion.ease, calm: calm)) { router.shopAisle = .merch }
                    } label: {
                        HStack(spacing: 4) {
                            Text("SHOP ALL").font(Typo.label).tracking(1.4)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
            HomeCarouselRow(items: shop.merch, count: 5, span: 2) { item in
                Button { selectedMerch = item } label: { MerchTile(item: item) }
                    .buttonStyle(PressableCardStyle())
            }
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

    // MARK: Merch aisle

    @ViewBuilder
    private var merchAisle: some View {
        if !shop.hasLoadedMerch {
            LazyVGrid(columns: twoColumns, spacing: 20) {
                ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: 260, radius: Theme.cardRadius) }
            }
        } else if shop.merch.isEmpty {
            EmptyStateCard(systemImage: "bag", title: "New pieces are on the way",
                           message: "Check back soon, or ask at the front desk.")
        } else {
            VStack(alignment: .leading, spacing: 28) {
                ShopSectionHeader(eyebrow: "Pick up at the studio", title: "Made to move",
                                  subtitle: "Pieces for the studio and the street. Collect at the front desk.")
                if let featured = shop.merch.first {
                    Button { selectedMerch = featured } label: {
                        MerchFeature(item: featured, pairWith: shop.merch(slug: featured.pairWithSlug))
                    }
                    .buttonStyle(PressableCardStyle())
                }
                LazyVGrid(columns: twoColumns, alignment: .leading, spacing: 24) {
                    ForEach(shop.merch.dropFirst()) { item in
                        Button { selectedMerch = item } label: { MerchTile(item: item) }
                            .buttonStyle(PressableCardStyle())
                    }
                }
                backToClasses
                footer
            }
            .riseIn(appeared)
        }
    }

    /// Merch shoppers who are low on classes get pointed back to the classes aisle.
    @ViewBuilder
    private var backToClasses: some View {
        if let insights = shop.insights, insights.low, !insights.unlimited {
            Button {
                withAnimation(Motion.choose(Motion.ease, calm: calm)) { router.shopAisle = .classes }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "circle.hexagongrid")
                        .font(.system(size: 17, weight: .light))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(Theme.blush, in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(insights.credits == 1 ? "1 class left" : "\(insights.credits) classes left")
                            .font(Typo.font(17, .medium, relativeTo: .headline))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                        Text("Top up before your next class.")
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
