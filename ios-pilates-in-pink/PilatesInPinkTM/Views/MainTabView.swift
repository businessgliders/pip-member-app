import SwiftUI
import UIKit

struct MainTabView: View {
    @State private var router = Router()
    @State private var store = StudioStore()
    @State private var bannerStore = BannerStore()
    @State private var shop = ShopStore()
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasInBackground = false
    /// Their photo, cut to a small circle, for the Me tab.
    @State private var tabPhoto: UIImage?

    var body: some View {
        // The tab bar writes the selection only through the router, which logs every change.
        TabView(selection: router.tabBarSelection) {
            Tab(value: AppTab.home) {
                NavigationStack(path: $router.homePath) {
                    HomeView().appDestinations()
                }
                .tint(Theme.ink)
            } label: { tabLabel(.home) }

            Tab(value: AppTab.classes) {
                ClassesView()
                    .tint(Theme.ink)
            } label: { tabLabel(.classes) }

            Tab(value: AppTab.card) {
                NavigationStack(path: $router.cardPath) {
                    MemberCardView().appDestinations()
                }
                .tint(Theme.ink)
            } label: { tabLabel(.card) }

            Tab(value: AppTab.shop) {
                NavigationStack(path: $router.shopPath) {
                    ShopView().appDestinations()
                }
                .tint(Theme.ink)
            } label: { tabLabel(.shop) }

            Tab(value: AppTab.me) {
                NavigationStack(path: $router.mePath) {
                    MeView().appDestinations()
                }
                .tint(Theme.ink)
            } label: { tabLabel(.me) }
        }
        .tabViewStyle(.sidebarAdaptable)
        // Pink marks the selected tab; screen content and toolbars stay ink.
        .tint(Theme.pink)
        .background(Theme.background.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: router.selectedTab)
        .environment(router)
        .environment(store)
        .environment(bannerStore)
        .environment(shop)
        .task { await bannerStore.refresh() }
        .task { await shop.load() }
        // Bookings and cancellations change usage and balance, so the suggestions follow.
        .onChange(of: store.scheduleVersion) { _, _ in Task { await shop.refreshInsights() } }
        .task(id: "\(store.profile?.photoUrl ?? "")#\(MemberPhotoCache.shared.version)") { await loadTabPhoto() }
        .task {
            await store.refreshAll()
            await store.loadClassTypesIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: wasInBackground = true
            case .active:
                // Back in the foreground: pick up any new banners.
                guard wasInBackground else { return }
                wasInBackground = false
                Task { await bannerStore.refresh() }
            default: break
            }
        }
    }

    /// Icon-only in the tab bar (title kept for VoiceOver); titled in the iPad / inner-display sidebar.
    /// The Me tab shows their own photo once they've added one.
    @ViewBuilder
    private func tabLabel(_ tab: AppTab) -> some View {
        if tab == .me, let tabPhoto {
            if hSize == .regular {
                Label { Text(tab.title) } icon: { Image(uiImage: tabPhoto).renderingMode(.original) }
            } else {
                Label { Text(tab.title) } icon: { Image(uiImage: tabPhoto).renderingMode(.original) }
                    .labelStyle(.iconOnly)
            }
        } else if hSize == .regular {
            Label(tab.title, systemImage: tab.icon)
        } else {
            Label(tab.title, systemImage: tab.icon)
                .labelStyle(.iconOnly)
        }
    }

    private func loadTabPhoto() async {
        guard let path = store.profile?.photoUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else {
            tabPhoto = nil
            return
        }
        let photos = MemberPhotoCache.shared
        var source = photos.cached(path: path)
        if source == nil { source = await photos.load(path: path) }
        guard let source else { return }
        tabPhoto = Self.circle(source, diameter: 28)
    }

    /// A tab-bar-sized round crop with a thin cream ring, drawn once.
    private static func circle(_ image: UIImage, diameter: CGFloat) -> UIImage {
        let size = CGSize(width: diameter, height: diameter)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            UIBezierPath(ovalIn: rect).addClip()
            let scale = max(diameter / image.size.width, diameter / image.size.height)
            let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (diameter - drawn.width) / 2, y: (diameter - drawn.height) / 2,
                                  width: drawn.width, height: drawn.height))
            UIColor(Theme.cream).setStroke()
            let ring = UIBezierPath(ovalIn: rect.insetBy(dx: 0.75, dy: 0.75))
            ring.lineWidth = 1.5
            ring.stroke()
        }.withRenderingMode(.alwaysOriginal)
    }
}

// MARK: - Destinations

extension View {
    func appDestinations() -> some View {
        navigationDestination(for: AppRoute.self) { route in
            AppDestination(route: route)
        }
    }
}

struct AppDestination: View {
    let route: AppRoute

    var body: some View {
        switch route {
        case .classDetail(let classRoute): ClassDetailView(route: classRoute)
        case .reservations: ReservationsView()
        case .credits: CreditsView()
        case .shop: ShopView()
        case .notifications: NotificationsView()
        case .account: AccountDetailsView()
        }
    }
}

// MARK: - Keep swipe-back on screens with a hidden navigation bar

extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

// MARK: - Shared chrome for pushed screens

extension View {
    /// System navigation bar (back button placed by the system), transparent over the cream canvas.
    func pushedScreenChrome() -> some View {
        self
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}

/// Light title for pushed text screens; the system bar above it holds Back.
struct PushedHeader: View {
    let title: String

    var body: some View {
        ScreenTitle(text: title)
            .padding(.top, 4)
    }
}
