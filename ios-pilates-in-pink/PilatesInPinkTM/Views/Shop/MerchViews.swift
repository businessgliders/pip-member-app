import SwiftUI

/// Product photo for merch: the studio's uploaded photo when there is one, else the bundled copy.
struct MerchPhoto: View {
    let item: MerchProduct
    var alignment: Alignment = .center

    var body: some View {
        StudioPhoto(name: item.photoName, fallbacks: ["studio_brampton"], alignment: alignment, remoteURL: item.imageURL)
    }
}

/// Grid / carousel tile: tall photo, name, price.
struct MerchTile: View {
    let item: MerchProduct

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.clear
                .aspectRatio(4 / 5, contentMode: .fit)
                .overlay { MerchPhoto(item: item, alignment: .top) }
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if item.isPreorder == true {
                        Chip(text: "Pre-order", style: .blush).padding(10)
                    }
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(Typo.font(15, .medium, relativeTo: .subheadline))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                Text(item.priceText)
                    .font(Typo.font(14, .regular, relativeTo: .subheadline))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The lead piece in the merch aisle, large, with what it pairs with.
struct MerchFeature: View {
    let item: MerchProduct
    let pairWith: MerchProduct?

    var body: some View {
        Color.clear
            .frame(height: 420)
            .overlay { MerchPhoto(item: item, alignment: .top) }
            .overlay {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0.45),
                    .init(color: .black.opacity(0.6), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    EyebrowText(pairWith != nil ? "The set" : "Featured", color: .white.opacity(0.85))
                    Text(item.name)
                        .font(Typo.serif(32))
                        .foregroundStyle(.white)
                    if let tagline = item.tagline {
                        Text(tagline)
                            .font(Typo.font(15, .regular, relativeTo: .body))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    HStack(spacing: 10) {
                        Text(item.priceText)
                            .font(Typo.font(15, .medium, relativeTo: .headline))
                            .monospacedDigit()
                            .foregroundStyle(Theme.fixedInk)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(Theme.cream, in: Capsule())
                        if let pairWith {
                            Text("Pairs with \(pairWith.name)")
                                .font(Typo.font(13, .regular, relativeTo: .footnote))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .accessibilityElement(children: .combine)
    }
}

/// A merch piece up close: photo, price, size or colour, details, and how to get it.
struct MerchSheet: View {
    let item: MerchProduct
    let pairWith: MerchProduct?
    let onOpen: (MerchProduct) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var choice: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(height: 440)
                    .overlay { MerchPhoto(item: item, alignment: .top) }
                    .clipped()

                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let category = item.category { EyebrowText(category, color: Theme.caramel) }
                        Text(item.name)
                            .font(Typo.serif(34, relativeTo: .largeTitle))
                            .foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(item.priceText)
                            .font(Typo.font(28, .light, relativeTo: .title))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                        if let tagline = item.tagline {
                            Text(tagline)
                                .font(Typo.secondary)
                                .foregroundStyle(Theme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if !item.choices.isEmpty { options }

                    purchase

                    if let pairWith { pair(pairWith) }

                    Hairline()

                    VStack(alignment: .leading, spacing: 14) {
                        EyebrowText("The details")
                        if let description = item.description {
                            Text(description)
                                .font(Typo.body)
                                .foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(Array((item.details ?? []).enumerated()), id: \.offset) { _, detail in
                            HStack(alignment: .firstTextBaseline) {
                                Text(detail.label)
                                    .font(Typo.secondary)
                                    .foregroundStyle(Theme.secondaryText)
                                Spacer(minLength: 12)
                                Text(detail.value)
                                    .font(Typo.secondary)
                                    .foregroundStyle(Theme.ink)
                                    .multilineTextAlignment(.trailing)
                            }
                        }
                        ForEach([item.fabric, item.care].compactMap { $0 }, id: \.self) { line in
                            Text(line)
                                .font(Typo.font(13, .regular, relativeTo: .footnote))
                                .foregroundStyle(Theme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(24)
                .readableWidth(560)
            }
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(.container, edges: .top)
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 36, height: 36)
                    .background(Theme.card, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .padding(16)
        }
        .presentationDetents([.large])
        .presentationCornerRadius(Theme.sheetRadius)
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: choice)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 10) {
            EyebrowText(choice.map { "\(item.optionLabel ?? "Option"): \($0)" } ?? "Choose \((item.optionLabel ?? "an option").lowercased())")
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(item.choices, id: \.self) { value in
                        let isOn = choice == value
                        Button { choice = value } label: {
                            Text(value)
                                .font(Typo.font(15, .medium, relativeTo: .subheadline))
                                .foregroundStyle(isOn ? Theme.primaryLabel : Theme.ink)
                                .padding(.horizontal, 16)
                                .frame(minWidth: 52, minHeight: 44)
                                .background {
                                    if isOn {
                                        Capsule().fill(Theme.primaryFill)
                                    } else {
                                        Capsule().strokeBorder(Theme.hairline, lineWidth: 1)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder
    private var purchase: some View {
        VStack(alignment: .leading, spacing: 12) {
            if item.purchasable {
                // Turned on once Stripe checkout is connected (server-side).
                Button {} label: { Label("Pay with Apple Pay", systemImage: "apple.logo") }
                    .buttonStyle(PillButtonStyle())
                    .disabled(true)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "bag")
                        .font(.system(size: 15, weight: .light))
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ordering in the app is coming soon")
                            .font(Typo.font(15, .medium, relativeTo: .subheadline))
                            .foregroundStyle(Theme.ink)
                        Text("Until then, grab it at the front desk or call us to set one aside.")
                            .font(Typo.secondary)
                            .foregroundStyle(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.blush, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                if let phone = StudioInfo.phoneURL {
                    Button { openURL(phone) } label: { Label("Call the studio", systemImage: "phone") }
                        .buttonStyle(PillButtonStyle())
                }
            }
            if let note = item.pickupNote {
                Label(note, systemImage: "mappin.and.ellipse")
                    .font(Typo.font(13, .regular, relativeTo: .footnote))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private func pair(_ other: MerchProduct) -> some View {
        Button { onOpen(other) } label: {
            HStack(spacing: 14) {
                Color.clear
                    .frame(width: 64, height: 64)
                    .overlay { MerchPhoto(item: other, alignment: .top) }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    EyebrowText("Complete the set", color: Theme.caramel)
                    Text(other.name)
                        .font(Typo.font(16, .medium, relativeTo: .headline))
                        .foregroundStyle(Theme.ink)
                    Text(other.priceText)
                        .font(Typo.secondary)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .light))
                    .foregroundStyle(Theme.secondaryText)
            }
            .cardStyle(padding: 12)
        }
        .buttonStyle(PressableCardStyle())
    }
}
