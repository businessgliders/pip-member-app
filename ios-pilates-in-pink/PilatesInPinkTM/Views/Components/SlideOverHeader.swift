import SwiftUI

/// A photo header that stays put while the cream sheet below it slides up and over it.
/// Put it on the first view inside a vertical `ScrollView`; the sheet must come after it
/// in the same stack so it draws on top.
///
/// - Scrolling up: the photo drifts up slowly and dims as the sheet covers it.
/// - Pulling down: the photo stretches to fill the gap above it.
/// - Reduce Motion / Low Power (`calm`): the photo simply stays still, no drift or stretch.
struct SlideOverHeader: ViewModifier {
    let calm: Bool

    func body(content: Content) -> some View {
        content
            .visualEffect { view, proxy in
                let minY = proxy.frame(in: .scrollView).minY
                let height = max(proxy.size.height, 1)
                let pushed = max(0, -minY)
                let pulled = calm ? 0 : max(0, minY)
                let covered = min(1, pushed / height)
                // Calm: pinned in place. Otherwise it moves up at a quarter of the scroll speed.
                let drift = calm ? pushed : pushed * 0.75
                return view
                    .offset(y: drift - pulled)
                    .scaleEffect((height + pulled) / height, anchor: .top)
                    .brightness(-0.22 * covered)
            }
            .zIndex(-1)
    }
}

extension View {
    func slideOverHeader(calm: Bool) -> some View {
        modifier(SlideOverHeader(calm: calm))
    }
}
