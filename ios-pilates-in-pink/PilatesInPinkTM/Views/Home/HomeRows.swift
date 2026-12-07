import SwiftUI

// Home's lower half: rows that scroll sideways (Coming up · Explore classes · Studio news).
// Each row bleeds to the screen edges and snaps card by card.

/// Section title with an optional quiet "See all" on the right.
struct HomeRowHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            SectionHeader(text: title)
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(actionTitle.uppercased())
                            .font(Typo.label)
                            .tracking(1.4)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A section heading that folds its section open and closed ("SHOW ALL" / "LESS"). Remembers
/// its state through the binding (an @AppStorage on Home).
struct FoldHeader: View {
    let title: String
    @Binding var isExpanded: Bool
    var collapsedLabel = "SHOW ALL"
    var hint: String
    @Environment(\.calmMotion) private var calm

    var body: some View {
        Button {
            withAnimation(Motion.choose(Motion.ease, calm: calm)) { isExpanded.toggle() }
        } label: {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(text: title)
                Spacer()
                HStack(spacing: 4) {
                    Text(isExpanded ? "LESS" : collapsedLabel)
                        .font(Typo.label)
                        .tracking(1.4)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .medium))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .foregroundStyle(Theme.secondaryText)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded ? "Open" : "Folded")
        .accessibilityHint(isExpanded ? "Shows less" : hint)
    }
}

/// A sideways row that reaches the screen edges while its cards line up with the page margin.
struct HomeCarouselRow<Item: Identifiable, Card: View>: View {
    let items: [Item]
    /// Cards per screen width are `count / span` (e.g. 5 / 2 shows two and a half).
    let count: Int
    let span: Int
    var margin: CGFloat = 20
    @ViewBuilder let card: (Item) -> Card

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: Theme.gap) {
                ForEach(items) { item in
                    card(item)
                        .containerRelativeFrame(.horizontal, count: count, span: span, spacing: Theme.gap)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .padding(.horizontal, -margin)
    }
}

// MARK: Coming up

struct UpcomingClassCard: View {
    let session: ScheduleSession

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: 96)
                .overlay { StudioPhoto(name: session.photoName).mutedPhoto() }
                .clipped()

            VStack(alignment: .leading, spacing: 6) {
                Text(StudioTime.relativeDay(session.startDate).uppercased())
                    .font(Typo.label)
                    .tracking(1.2)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                Text(StudioTime.time(session.startDate))
                    .font(Typo.font(22, .light, relativeTo: .title3))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(session.name)
                    .font(Typo.font(15, .medium, relativeTo: .headline))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                HStack(alignment: .center, spacing: 6) {
                    status
                    Spacer(minLength: 0)
                    actionPill
                }
                .padding(.top, 2)
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var status: some View {
        if session.isBooked {
            Label("Booked", systemImage: "checkmark")
                .labelStyle(.titleAndIcon)
                .font(Typo.font(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Theme.caramel)
        } else if session.isWaitlisted {
            Text("On the waitlist")
                .font(Typo.font(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Theme.caramel)
        } else if session.isFull {
            Text("Full")
                .font(Typo.font(13, .regular, relativeTo: .footnote))
                .foregroundStyle(Theme.secondaryText)
        } else if session.spotsLeft <= 3 {
            // Only worth saying when it's nearly full.
            Text(session.spotsLeft == 1 ? "1 left" : "\(session.spotsLeft) left")
                .font(Typo.font(13, .regular, relativeTo: .footnote))
                .monospacedDigit()
                .foregroundStyle(Theme.caramel)
        }
    }
}

extension UpcomingClassCard {
    /// "BOOK" or "WAITLIST": the whole card opens the reformer picker, this just says so.
    @ViewBuilder
    fileprivate var actionPill: some View {
        if !session.isBooked && !session.isWaitlisted {
            let isFull = session.isFull
            Text(isFull ? "WAITLIST" : "BOOK")
                .font(Typo.font(11, .medium, relativeTo: .caption2))
                .tracking(1.3)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isFull ? Theme.ink : Theme.primaryLabel)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background {
                    if isFull {
                        Capsule().strokeBorder(Theme.hairline, lineWidth: 1)
                    } else {
                        Capsule().fill(Theme.primaryFill)
                    }
                }
        }
    }
}

struct UpcomingClassSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Theme.taken.frame(height: 96)
            VStack(alignment: .leading, spacing: 10) {
                SkeletonBlock(width: 90, height: 10)
                SkeletonBlock(width: 130, height: 14)
                SkeletonBlock(width: 70, height: 12)
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: Explore classes

struct ClassFamilyTile: View {
    let family: ClassFamily

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay { StudioPhoto(name: family.imageName).mutedPhoto() }
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            Text(family.displayName)
                .font(Typo.font(14, .medium, relativeTo: .subheadline))
                .foregroundStyle(Theme.ink)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(family.displayName) classes")
    }
}

// MARK: Studio news

struct HomeNewsCard: View {
    let card: HomeCard

    var body: some View {
        Color.clear
            .frame(height: 190)
            .overlay {
                StudioPhoto(name: card.fallbackAsset ?? "studio_brampton", fallbacks: ["studio_brampton"], tone: .deep, remoteURL: card.imageURL)
            }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.2),
                        .init(color: Color.black.opacity(0.68), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(card.eyebrow.uppercased())
                        .font(Typo.label)
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.85))
                    Text(card.title)
                        .font(Typo.font(22, .light, relativeTo: .title3))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .padding(18)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .accessibilityElement(children: .combine)
            // The subtitle isn't shown, but VoiceOver still reads it.
            .accessibilityHint(card.subtitle ?? "")
    }
}
