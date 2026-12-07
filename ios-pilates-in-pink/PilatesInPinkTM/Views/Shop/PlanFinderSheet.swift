import SwiftUI

/// "Help me choose": three quick questions, then one suggested plan from the shop's list.
/// It only points at a plan; prices and what anyone may buy still come from the database.
struct PlanFinderSheet: View {
    let shop: ShopStore
    let onPick: (ShopProduct) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.calmMotion) private var calm
    @State private var step = 0
    @State private var often: Often?
    @State private var withFriend: Bool?
    @State private var commit: Bool?

    enum Often: CaseIterable {
        case fewAMonth, weekly, twiceAWeek, threeAWeek, most

        var title: String {
            switch self {
            case .fewAMonth: "A few times a month"
            case .weekly: "About once a week"
            case .twiceAWeek: "Twice a week"
            case .threeAWeek: "Three times a week"
            case .most: "Most days"
            }
        }

        /// Roughly how many classes a month that is.
        var monthly: Int {
            switch self {
            case .fewAMonth: 2
            case .weekly: 4
            case .twiceAWeek: 8
            case .threeAWeek: 12
            case .most: 20
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if step > 0 {
                    Button {
                        withAnimation(animation) { step -= 1 }
                    } label: {
                        Image(systemName: "chevron.left").frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Back")
                }
                Spacer()
                progress
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 36, height: 36)
                }
                .accessibilityLabel("Close")
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.ink)
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.top, 12)

            ScrollView {
                Group {
                    switch step {
                    case 0: question(
                        "How often would you like to come?",
                        options: Often.allCases.map { ($0.title, $0 == often) }
                    ) { i in often = Often.allCases[i]; next() }
                    case 1: question(
                        "Coming on your own?",
                        options: [("Just me", withFriend == false), ("With a friend or family", withFriend == true)]
                    ) { i in withFriend = i == 1; next() }
                    case 2: question(
                        "Happy to commit for a few months?",
                        options: [("Yes, if it saves me money", commit == true), ("I'd rather stay flexible", commit == false)]
                    ) { i in commit = i == 0; next() }
                    default: result
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 32)
                .id(step)
                .transition(calm ? .opacity : .asymmetric(
                    insertion: .opacity.combined(with: .offset(x: 16)),
                    removal: .opacity))
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationCornerRadius(Theme.sheetRadius)
        .sensoryFeedback(.selection, trigger: step)
    }

    private var animation: Animation { Motion.choose(Motion.ease, calm: calm) }

    private func next() {
        // Skip the commitment question when there's nothing to choose between.
        var target = step + 1
        if target == 2 && (withFriend == true || often == .fewAMonth || often == .most || !shop.offersCommitmentChoice) {
            target = 3
        }
        withAnimation(animation) { step = target }
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(i <= min(step, 2) || step == 3 ? Theme.ink : Theme.hairline)
                    .frame(width: 22, height: 3)
            }
        }
        .accessibilityHidden(true)
    }

    private func question(_ title: String, options: [(String, Bool)], pick: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(title)
                .font(Typo.serif(32, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 10) {
                ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                    Button { pick(index) } label: {
                        HStack {
                            Text(option.0)
                                .font(Typo.bodyLarge)
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Image(systemName: option.1 ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 18, weight: .light))
                                .foregroundStyle(option.1 ? Theme.ink : Theme.hairline)
                        }
                        .padding(.horizontal, 18)
                        .frame(minHeight: 60)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(option.1 ? Theme.ink : .clear, lineWidth: 1)
                        }
                    }
                    .buttonStyle(PressableCardStyle())
                    .accessibilityAddTraits(option.1 ? .isSelected : [])
                }
            }
        }
    }

    // MARK: Result

    private var suggestion: ShopProduct? {
        guard let often else { return nil }
        if withFriend == true {
            let packs = shop.shareables.sorted { ($0.credits ?? 0) < ($1.credits ?? 0) }
            return packs.first { ($0.credits ?? 0) >= often.monthly * 2 } ?? packs.last
        }
        if often == .most { return shop.obsessed ?? shop.memberships(committed: true).last }
        if often == .fewAMonth {
            let packs = shop.packs.sorted { ($0.credits ?? 0) < ($1.credits ?? 0) }
            return packs.first { ($0.credits ?? 0) >= often.monthly } ?? packs.last
        }
        let plans = shop.memberships(committed: commit ?? true).sorted { ($0.credits ?? 0) < ($1.credits ?? 0) }
        return plans.first { ($0.credits ?? 0) >= often.monthly } ?? shop.obsessed
    }

    @ViewBuilder
    private var result: some View {
        VStack(alignment: .leading, spacing: 20) {
            EyebrowText("We'd suggest", color: Theme.caramel)
            if let product = suggestion {
                Text(product.name)
                    .font(Typo.serif(36, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                HStack(alignment: .firstTextBaseline) {
                    PricePill(product: product, large: true)
                    Text([product.creditsText, product.perClassText].compactMap { $0 }.joined(separator: " · "))
                        .font(Typo.secondary)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondaryText)
                }
                Button { onPick(product) } label: { Text("See what's included") }
                    .buttonStyle(PillButtonStyle())
                    .padding(.top, 8)

                if let intro = shop.intro, !shop.isReturning {
                    introNudge(intro)
                }
            } else {
                Text("Our team will help you pick")
                    .font(Typo.serif(32))
                    .foregroundStyle(Theme.ink)
            }
            Button("Start over") {
                often = nil; withFriend = nil; commit = nil
                withAnimation(animation) { step = 0 }
            }
            .buttonStyle(QuietButtonStyle())
        }
    }

    private func introNudge(_ intro: ShopProduct) -> some View {
        Button { onPick(intro) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text("New here? Start with \(intro.name).")
                        .font(Typo.font(15, .medium, relativeTo: .subheadline))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    Text("\(intro.creditsText) for \(intro.priceText), then pick a plan once you know your rhythm.")
                        .font(Typo.secondary)
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Theme.blush, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableCardStyle())
    }
}
