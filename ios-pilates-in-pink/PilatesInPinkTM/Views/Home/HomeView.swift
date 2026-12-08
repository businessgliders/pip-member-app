import SwiftUI

struct HomeView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(StudioStore.self) private var store
    @Environment(BannerStore.self) private var bannerStore
    @Environment(ShopStore.self) private var shop
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(LogoHandoff.self) private var handoff
    @Environment(\.calmMotion) private var calm

    @State private var topInset: CGFloat = 0
    @State private var fold = FoldInfo()
    /// Sections fade and rise once, on first appearance only.
    @State private var revealStep = 0
    @State private var isScrolling = false
    @State private var safariLink: SafariLink?
    @State private var feed = HomeFeedStore()
    /// The sheet has covered the photo, so the floating top bar gets a frosted backing.
    @State private var isHeroCovered = false
    @State private var selectedPlan: ShopProduct?
    /// The last offer opened in the inbox; a newer offer puts a dot on the bell.
    @AppStorage(OfferInbox.seenKey) private var seenOfferId = ""
    /// Explore Classes starts folded to one line of class names.
    @AppStorage("home.exploreExpanded") private var isExploreExpanded = false
    /// The Studio Shop starts folded to its heading too.
    @AppStorage("home.shopExpanded") private var isShopExpanded = false
    /// How many visits each offer has shown on Home, as "offerId|count".
    @AppStorage("home.offerViews") private var offerViews = ""
    /// Counted once per app launch.
    @State private var countedOfferId: String?

    /// The studio's banners; the bundled welcome slide only before they've ever loaded.
    private var slides: [HeroSlide] {
        bannerStore.hasBanners ? bannerStore.banners.map(HeroSlide.init(banner:)) : HeroSlide.firstRun
    }

    private var isRegular: Bool { hSize == .regular }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if slides.isEmpty {
                    // No live banners: a compact cream header with the studio pill.
                    topBar
                        .padding(.bottom, 8)
                    sheet
                } else {
                    // The photo stays put; the cream sheet slides up over it.
                    HeroCarousel(fold: fold.verticalFold(), isScrolling: isScrolling, slides: slides, onAction: handle)
                        .containerRelativeFrame(.vertical) { height, _ in Self.heroHeight(for: height) }
                        .slideOverHeader(calm: calm)

                    sheet
                        .padding(.top, -Theme.sheetRadius)
                }
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { geo in
            let offset = geo.contentOffset.y + geo.contentInsets.top
            return offset > Self.heroHeight(for: geo.containerSize.height) - Theme.sheetRadius - (topBarTop + 52)
        } action: { _, covered in
            withAnimation(Motion.choose(Motion.fade, calm: calm)) { isHeroCovered = covered }
        }
        .overlay(alignment: .top) {
            if !slides.isEmpty { floatingTopBar }
        }
        .onScrollPhaseChange { _, phase in
            let scrolling = phase != .idle
            if scrolling != isScrolling { isScrolling = scrolling }
        }
        .ignoresSafeArea(.container, edges: .top)
        .readFold(into: $fold)
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { topInset = proxy.safeAreaInsets.top }
                    .onChange(of: proxy.safeAreaInsets.top) { _, value in topInset = value }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .logoRefreshable(topPadding: topBarTop + 54) {
            async let banners: Void = bannerStore.refresh()
            async let rows: Void = feed.refresh()
            async let shopRows: Void = shop.load(force: true)
            await store.refreshAll()
            _ = await (banners, rows, shopRows)
        }
        .safariSheet($safariLink)
        .sheet(item: $selectedPlan) { PlanSheet(product: $0) }
        .task(id: handoff.isSplashActive) { await revealSections() }
        .onChange(of: offer?.id, initial: true) { _, _ in countOfferVisit() }
        .task { await feed.refresh() }
        // A booking, cancel or waitlist change elsewhere updates the "Coming up" cards.
        .onChange(of: store.scheduleVersion) { _, _ in Task { await feed.refreshUpcoming() } }
    }

    private func revealSections() async {
        guard !handoff.isSplashActive, revealStep == 0 else { return }
        for step in 1...6 {
            withAnimation(Motion.choose(Motion.easeLong, calm: calm)) { revealStep = step }
            try? await Task.sleep(for: .seconds(Motion.sectionStagger))
        }
    }

    private func handle(_ action: HeroSlide.Action) {
        switch action {
        case .classes(let family): router.openClasses(family: family)
        case .me: router.openMe()
        case .credits: router.openShop()
        case .url(let url): safariLink = SafariLink(url: url)
        case .none: break
        }
    }

    /// About half the screen, so the sheet and the next class show without scrolling.
    static func heroHeight(for container: CGFloat) -> CGFloat {
        max(360, container * 0.47)
    }

    // MARK: Floating top bar

    /// Floats over the photo, and stays when the sheet covers it, on frosted glass from then on
    /// so the status bar and buttons stay readable.
    private var floatingTopBar: some View {
        topBar
            .padding(.bottom, 8)
            .background(alignment: .bottom) {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .overlay(alignment: .bottom) { Hairline() }
                    .ignoresSafeArea(edges: .top)
                    .opacity(isHeroCovered ? 1 : 0)
            }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            contactMenu

            if fold.verticalFold() == nil { Spacer() }

            HStack(spacing: 7) {
                LogoMark(size: 22, style: .creamFill)
                    .logoHandoffTarget(.home)
                Text("BRAMPTON")
                    .font(Typo.font(12, .medium, relativeTo: .caption))
                    .tracking(1.8)
            }
            .foregroundStyle(Theme.ink)
            .padding(.leading, 12)
            .padding(.trailing, 16)
            .frame(height: 44)
            .glass(Capsule())
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Studio: Brampton")

            Spacer()

            GlassCircleButton(systemImage: "bell", label: hasNewOffer ? "Notifications, 1 new" : "Notifications") {
                router.homePath.append(.notifications)
            }
            .overlay(alignment: .topTrailing) {
                if hasNewOffer {
                    Circle()
                        .fill(Theme.pink)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(Theme.cream, lineWidth: 1.5))
                        .offset(x: -6, y: 6)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, topBarTop)
    }

    private var offer: ShopOffer? { ShopOffer.current(shop) }

    /// Reach the studio: text, call or get directions, from a small menu.
    private var contactMenu: some View {
        Menu {
            if let sms = StudioInfo.smsURL {
                Link(destination: sms) { Label("Text the studio", systemImage: "message") }
            }
            if let call = StudioInfo.phoneURL {
                Link(destination: call) { Label("Call \(StudioInfo.phoneDisplay)", systemImage: "phone") }
            }
            if let maps = StudioInfo.mapsURL {
                Link(destination: maps) { Label("Directions", systemImage: "map") }
            }
        } label: {
            Image(systemName: "phone.bubble")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .menuOrder(.fixed)
        .glass(Circle(), interactive: true)
        .accessibilityLabel("Contact the studio")
    }

    /// Home shows an offer on its first few visits only; after that it lives in the inbox.
    private static let offerVisits = 3

    private var offerViewCount: Int {
        let parts = offerViews.split(separator: "|")
        guard parts.count == 2, let offer, parts[0] == offer.id else { return 0 }
        return Int(parts[1]) ?? 0
    }

    private var homeOffer: ShopOffer? {
        guard let offer else { return nil }
        // Counted on this visit already, so "<=" keeps it up for the whole visit.
        return offerViewCount <= Self.offerVisits ? offer : nil
    }

    private func countOfferVisit() {
        guard let offer, countedOfferId != offer.id else { return }
        countedOfferId = offer.id
        offerViews = "\(offer.id)|\(offerViewCount + 1)"
    }

    /// Shop cards are for people buying classes as they go, or running low. Plan members
    /// just get the merch line.
    private var showsShopCards: Bool {
        guard let insights = shop.insights else { return false }
        // Unlimited members: only gift cards, and only in gifting season.
        if insights.unlimited { return shop.isGiftSeason }
        // Mid-intro: no selling until the database says it's time.
        if insights.introCreditsLeft != nil, insights.kind == .onTrack { return false }
        return !shop.hasPlan || insights.low
    }

    private var hasNewOffer: Bool {
        guard let offer else { return false }
        return offer.id != seenOfferId
    }

    /// Below the status bar, and below any camera cut-out that reaches into the bar.
    private var topBarTop: CGFloat {
        let camera = fold.occlusions
            .filter { $0.minY < topInset + 56 }
            .map(\.maxY)
            .max() ?? 0
        return max(topInset, camera) + 6
    }

    // MARK: Cream sheet

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 28) {
            greeting
                .riseIn(revealStep >= 1)
            if isRegular {
                FoldColumns {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(text: "Up Next")
                        reservationsCard
                        rebook
                    }
                    .riseIn(revealStep >= 1)
                } trailing: {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(text: "Credits")
                        creditsRow
                        planProgress
                    }
                    .riseIn(revealStep >= 2)
                }
            } else {
                VStack(spacing: Theme.gap) {
                    nextUp
                    rebook
                    planProgress
                    if let offer = homeOffer {
                        HomeShopNudge(offer: offer) { open(offer) }
                    }
                }
                .riseIn(revealStep >= 2)
            }
            if !feed.cards.isEmpty {
                studioNews
                    .riseIn(revealStep >= 3)
            }
            // Classes first; the shop sits quietly underneath.
            comingUp
                .riseIn(revealStep >= 4)
            exploreClasses
                .riseIn(revealStep >= 5)
            shopRow
                .riseIn(revealStep >= 6)
        }
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .padding(.bottom, 24)
        .readableWidth(isRegular ? 1100 : Theme.readableWidth)
        .background(
            Theme.background,
            in: UnevenRoundedRectangle(topLeadingRadius: Theme.sheetRadius, topTrailingRadius: Theme.sheetRadius, style: .continuous)
        )
    }

    // MARK: Greeting and next class

    /// "Good evening, Gurpreen", with the credits pill on the right.
    private var greeting: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(greetingText)
                .font(Typo.font(28, .light, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if !isRegular { creditsPill }
        }
        .accessibilityElement(children: .contain)
    }

    private var greetingText: String {
        let hour = StudioTime.calendar.component(.hour, from: Date())
        let part = hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
        guard store.profile != nil else { return part }
        let name = auth.identity(with: store.profile).firstName
        return name.isEmpty ? part : "\(part), \(name)"
    }

    /// "12 credits" / "Unlimited": always in view; opens the Studio Shop.
    private var creditsPill: some View {
        Button { router.openShop() } label: {
            HStack(spacing: 6) {
                Image(systemName: store.credits?.isUnlimited == true ? "infinity" : "circle.hexagongrid")
                    .font(.system(size: 12, weight: .regular))
                Group {
                    if let credits = store.credits {
                        Text(credits.chipLabel.uppercased())
                            .contentTransition(.numericText())
                            .animation(Motion.ease, value: credits.chipLabel)
                    } else if store.hasLoadedCredits {
                        Text("CREDITS")
                    } else {
                        Text("· · ·")
                    }
                }
                .font(Typo.label)
                .tracking(1.2)
                .monospacedDigit()
                .lineLimit(1)
                if store.credits?.isUnlimited != true {
                    // Says "you can add more here".
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.primaryLabel)
                        .frame(width: 18, height: 18)
                        .background(Theme.primaryFill, in: Circle())
                        .padding(.trailing, -6)
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Theme.blush, in: Capsule())
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityLabel(store.credits.map { "Credits: \($0.chipLabel)" } ?? "Credits")
        .accessibilityHint("Opens the Studio Shop")
    }

    /// The next booking as a ticket; the reservations card while loading, on error or when empty.
    @ViewBuilder
    private var nextUp: some View {
        if store.hasLoadedBookings, let next = store.nextBooking {
            NextClassTicket(
                booking: next,
                session: store.session(for: next),
                reformerNumber: store.stationNumber(for: next.stationId),
                moreCount: store.upcomingBookings.count - 1,
                onOpen: {
                    router.homePath.append(.classDetail(ClassRoute(sessionId: next.classSessionId, startsAt: next.startDate)))
                },
                onShowCard: { router.openCard() },
                onSeeAll: { router.homePath.append(.reservations) }
            )
            .transition(.opacity)
        } else if store.hasLoadedBookings, store.bookingsError == nil {
            emptyTicket
                .transition(.opacity)
        } else {
            reservationsCard
        }
    }

    @ViewBuilder
    private var rebook: some View {
        if let rhythm = feed.rhythm, let id = rhythm.rebookSessionId, let date = rhythm.rebookDate {
            RebookCard(rhythm: rhythm) {
                router.homePath.append(.classDetail(ClassRoute(sessionId: id, startsAt: date)))
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var planProgress: some View {
        if let rhythm = feed.rhythm, rhythm.hasPlan {
            PlanProgressRow(rhythm: rhythm) { router.openMe(.credits) }
                .transition(.opacity)
        } else if let rhythm = feed.rhythm, rhythm.monthCount > 0 {
            MonthProgressRow(rhythm: rhythm) { router.openMe(.credits) }
                .transition(.opacity)
        }
    }

    private var isLapsed: Bool { feed.rhythm?.lapsed ?? false }

    /// Nothing booked: the same ticket spot, inviting the next booking.
    private var emptyTicket: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isLapsed ? "We've missed you." : "Your reformer is waiting.")
                    .font(Typo.font(24, .light, relativeTo: .title2))
                    .foregroundStyle(Theme.ink)
                // A gentle nudge after 10 quiet days (decided in the database), never a guilt trip.
                if isLapsed, let days = feed.rhythm?.daysSinceLastClass {
                    Text("It's been \(days) days since your last class. Your reformer is waiting.")
                        .font(Typo.secondary)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button("Book a Class") { router.openClasses() }
                .buttonStyle(PillButtonStyle())
        }
        .cardStyle(padding: 20)
    }

    private var reservationsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("My Reservations")
                        .font(Typo.font(17, .medium, relativeTo: .headline))
                        .foregroundStyle(Theme.ink)
                    Text(upcomingText)
                        .font(Typo.secondary)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondaryText)
                        .contentTransition(.numericText())
                }
                Spacer()
                Button { router.openClasses() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 40, height: 40)
                        .background(Theme.blush, in: Circle())
                }
                .buttonStyle(PressableCardStyle())
                .accessibilityLabel("Book a class")
            }

            Hairline()

            if !store.hasLoadedBookings {
                ReservationSkeleton()
            } else if let error = store.bookingsError, store.bookings.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(error.title).font(Typo.body).foregroundStyle(Theme.ink)
                    Text(error.message).font(Typo.secondary).foregroundStyle(Theme.secondaryText)
                    Button("Try again") { Task { await store.refreshBookings() } }
                        .buttonStyle(PillButtonStyle(kind: .secondary))
                }
            } else if let next = store.nextBooking {
                Button {
                    router.homePath.append(.classDetail(ClassRoute(sessionId: next.classSessionId, startsAt: next.startDate)))
                } label: {
                    ReservationRow(
                        booking: next,
                        session: store.session(for: next),
                        reformerNumber: store.stationNumber(for: next.stationId)
                    )
                }
                .buttonStyle(PressableCardStyle())
                if store.upcomingBookings.count > 1 {
                    Button { router.homePath.append(.reservations) } label: {
                        Text("See all \(store.upcomingBookings.count)")
                    }
                    .buttonStyle(QuietButtonStyle())
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    LogoMark(size: 40, style: .quiet)
                        .opacity(0.6)
                    Text("Nothing booked yet")
                        .font(Typo.font(22, .light, relativeTo: .title3))
                        .foregroundStyle(Theme.ink)
                    Text("Your next class is a few taps away.")
                        .font(Typo.secondary)
                        .foregroundStyle(Theme.secondaryText)
                    Button("Book a Class") { router.openClasses() }
                        .buttonStyle(PillButtonStyle())
                }
            }
        }
        .cardStyle(padding: 20)
        .animation(Motion.choose(Motion.ease, calm: calm), value: store.upcomingBookings.count)
    }

    private var upcomingText: String {
        guard store.hasLoadedBookings else { return " " }
        let count = store.upcomingBookings.count
        return count == 1 ? "1 upcoming" : "\(count) upcoming"
    }

    private var creditsRow: some View {
        Button { router.openMe(.credits) } label: {
            HStack(spacing: 14) {
                Image(systemName: store.credits?.isUnlimited == true ? "infinity" : "circle.hexagongrid")
                    .font(.system(size: 17, weight: .light))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 40, height: 40)
                    .background(Theme.blush, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    if let credits = store.credits {
                        Text(credits.summaryLine)
                            .font(Typo.body)
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                            .contentTransition(.numericText())
                            .animation(Motion.ease, value: credits.summaryLine)
                        if let renews = credits.renewsDate {
                            Text("Renews \(StudioTime.format(renews, "MMM d"))")
                                .font(Typo.secondary)
                                .foregroundStyle(Theme.secondaryText)
                        } else if let expiry = credits.expiryDate {
                            Text("Next credit expires \(StudioTime.format(expiry, "MMM d"))")
                                .font(Typo.secondary)
                                .foregroundStyle(Theme.secondaryText)
                        }
                    } else if store.hasLoadedCredits {
                        Text(store.creditsError == nil ? "No credits yet" : "Credits unavailable — pull to refresh")
                            .font(Typo.body)
                            .foregroundStyle(Theme.ink)
                    } else {
                        SkeletonBlock(width: 160, height: 14)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .light))
                    .foregroundStyle(Theme.secondaryText)
            }
            .cardStyle(padding: 16)
        }
        .buttonStyle(PressableCardStyle())
    }

    // MARK: Rows that scroll sideways

    private func openClass(_ session: ScheduleSession) {
        router.homePath.append(.classDetail(ClassRoute(sessionId: session.sessionId, startsAt: session.startDate)))
    }

    private var comingUp: some View {
        VStack(alignment: .leading, spacing: 14) {
            HomeRowHeader(title: "Coming Up", actionTitle: "Schedule") { router.openClasses() }
            if !feed.hasLoadedUpcoming {
                HomeCarouselRow(items: [0, 1, 2].map(SkeletonID.init), count: 9, span: isRegular ? 2 : 4) { _ in
                    UpcomingClassSkeleton()
                }
            } else if feed.upcoming.isEmpty {
                Text("No more classes in the next few days. Check the full schedule.")
                    .font(Typo.secondary)
                    .foregroundStyle(Theme.secondaryText)
                    .cardStyle(padding: 16)
            } else {
                // Phone: two and a quarter cards, wide enough for "9 spots left" beside Book.
                HomeCarouselRow(items: feed.upcoming, count: 9, span: isRegular ? 2 : 4) { session in
                    Button { openClass(session) } label: { UpcomingClassCard(session: session, isUsual: feed.isUsual(session)) }
                        .buttonStyle(PressableCardStyle())
                }
            }
        }
    }

    /// Folded by default to one line of class names; unfolds to the photo tiles.
    private var exploreClasses: some View {
        VStack(alignment: .leading, spacing: 14) {
            FoldHeader(title: "Explore Classes", isExpanded: $isExploreExpanded, hint: "Shows class photos")

            if isExploreExpanded {
                HomeCarouselRow(items: feed.families, count: isRegular ? 15 : 9, span: 2) { family in
                    Button { router.openClasses(family: family) } label: { ClassFamilyTile(family: family) }
                        .buttonStyle(PressableCardStyle())
                }
                .transition(.opacity)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(feed.families) { family in
                            Button { router.openClasses(family: family) } label: {
                                Text(family.displayName)
                                    .font(Typo.font(14, .medium, relativeTo: .subheadline))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                    .padding(.horizontal, 14)
                                    .frame(height: 38)
                                    .background(Theme.card, in: Capsule())
                                    .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
                            }
                            .buttonStyle(PressableCardStyle())
                            .accessibilityLabel("\(family.displayName) classes")
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .padding(.horizontal, -20)
                .transition(.opacity)
            }
        }
    }

    // MARK: Shop and merch rows

    private func open(_ offer: ShopOffer) {
        if let product = offer.product { selectedPlan = product } else { router.openShop() }
    }

    /// Folded to its heading by default; open, it shows a few small cards (for pay-as-you-go
    /// members or anyone running low) and a one-line merch card. Never louder than the classes.
    @ViewBuilder
    private var shopRow: some View {
        if shop.hasLoaded, showsShopCards || !shop.merch.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                FoldHeader(title: "Studio Shop", isExpanded: $isShopExpanded,
                           collapsedLabel: "SHOW", hint: "Shows memberships, packs and merch")
                if isShopExpanded {
                    VStack(alignment: .leading, spacing: 14) {
                        if showsShopCards {
                            HomeCarouselRow(items: ShopPromo.items(for: shop, excluding: homeOffer),
                                            count: isRegular ? 7 : 4, span: 3) { promo in
                                Button {
                                    if let product = promo.product { selectedPlan = product } else { router.openShop() }
                                } label: { ShopPromoCard(promo: promo) }
                                    .buttonStyle(PressableCardStyle())
                            }
                        }
                        if !shop.merch.isEmpty {
                            Button { router.openShop(.merch) } label: { MerchStrip(items: shop.merch) }
                                .buttonStyle(PressableCardStyle())
                        }
                        Button { router.openShop() } label: {
                            Text("Visit the Studio Shop")
                        }
                        .buttonStyle(QuietButtonStyle())
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    private var studioNews: some View {
        VStack(alignment: .leading, spacing: 14) {
            HomeRowHeader(title: "At the Studio")
            // One card fills the row; more peek in from the right.
            HomeCarouselRow(items: feed.cards, count: feed.cards.count == 1 ? 1 : (isRegular ? 2 : 10),
                            span: feed.cards.count == 1 || isRegular ? 1 : 9) { card in
                Button { handle(card.action) } label: { HomeNewsCard(card: card) }
                    .buttonStyle(PressableCardStyle())
                    .disabled(card.action == .none)
            }
        }
    }
}

private struct SkeletonID: Identifiable {
    let id: Int
}
