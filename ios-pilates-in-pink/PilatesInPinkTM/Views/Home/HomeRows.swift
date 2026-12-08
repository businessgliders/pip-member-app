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
    /// Matches the times or classes they usually book (from the database).
    var isUsual = false

    /// Compact: a slim photo band, day and time on one line, the class name, then spots and Book.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: 56)
                .overlay { StudioPhoto(name: session.photoName).mutedPhoto() }
                .overlay(alignment: .topLeading) {
                    if isUsual {
                        Text("YOUR USUAL")
                            .font(Typo.font(10, .medium, relativeTo: .caption2))
                            .tracking(1.2)
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 8)
                            .frame(height: 20)
                            .background(Theme.background.opacity(0.92), in: Capsule())
                            .padding(8)
                    }
                }
                .clipped()

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(StudioTime.relativeDay(session.startDate).uppercased())
                        .font(Typo.label)
                        .tracking(1.2)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                    Text(StudioTime.time(session.startDate))
                        .font(Typo.font(15, .medium, relativeTo: .subheadline))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.8)
                Text(session.name)
                    .font(Typo.font(15, .regular, relativeTo: .headline))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .multilineTextAlignment(.leading)
                Text(instructorLine)
                    .font(Typo.font(12, .regular, relativeTo: .caption))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                HStack(alignment: .center, spacing: 6) {
                    status
                    Spacer(minLength: 0)
                    actionPill
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// "with Sajia" (first name only), or a quiet placeholder so every card is the same height.
    private var instructorLine: String {
        guard let name = session.instructorName?.split(separator: " ").first, !name.isEmpty else { return " " }
        return "with \(name)"
    }

    @ViewBuilder
    private var status: some View {
        if session.isBooked {
            Label("Booked", systemImage: "checkmark")
                .labelStyle(.titleAndIcon)
                .font(Typo.font(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Theme.caramel)
        } else if session.isWaitlisted {
            Text("Waitlisted")
                .font(Typo.font(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Theme.caramel)
        } else if session.isFull {
            Text("Full")
                .font(Typo.font(13, .regular, relativeTo: .footnote))
                .foregroundStyle(Theme.secondaryText)
        } else {
            // Always shown; caramel once it's nearly full.
            Text(session.spotsLeft == 1 ? "1 spot left" : "\(session.spotsLeft) spots left")
                .font(Typo.font(13, session.spotsLeft <= 3 ? .medium : .regular, relativeTo: .footnote))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(session.spotsLeft <= 3 ? Theme.caramel : Theme.secondaryText)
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
                .frame(height: 26)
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
            Theme.taken.frame(height: 56)
            VStack(alignment: .leading, spacing: 8) {
                SkeletonBlock(width: 110, height: 10)
                SkeletonBlock(width: 130, height: 13)
                SkeletonBlock(width: 70, height: 12)
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: Rebook and plan

/// "Same time next week?": next week's twin of the class they just did, one tap to the reformer picker.
struct RebookCard: View {
    let rhythm: MemberRhythm
    let onBook: () -> Void

    var body: some View {
        Button(action: onBook) {
            HStack(spacing: 14) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 40, height: 40)
                    .background(Theme.blush, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("Same time next week?")
                        .font(Typo.font(16, .medium, relativeTo: .headline))
                        .foregroundStyle(Theme.ink)
                    Text(detail)
                        .font(Typo.font(13, .regular, relativeTo: .footnote))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Text("BOOK")
                    .font(Typo.font(11, .medium, relativeTo: .caption2))
                    .tracking(1.3)
                    .fixedSize()
                    .foregroundStyle(Theme.primaryLabel)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(Theme.primaryFill, in: Capsule())
            }
            .cardStyle(padding: 16)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the class to pick your reformer")
    }

    private var detail: String {
        var parts: [String] = []
        if let name = rhythm.rebookClassName { parts.append(name) }
        if let date = rhythm.rebookDate { parts.append(StudioTime.format(date, "EEE h:mm a")) }
        var line = parts.joined(separator: " · ")
        if let instructor = rhythm.rebookInstructorName, !instructor.isEmpty { line += " with \(instructor)" }
        return line
    }
}

/// This month on their membership: "2 of 10 classes used · renews Dec 28", with a slim bar.
/// Unlimited members see how many they've taken instead.
struct PlanProgressRow: View {
    let rhythm: MemberRhythm
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text((rhythm.planName ?? "Your plan").uppercased())
                        .font(Typo.label)
                        .tracking(1.2)
                        .foregroundStyle(Theme.caramel)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if let renews = rhythm.renewsDate {
                        Text("Renews \(StudioTime.format(renews, "MMM d"))")
                            .font(Typo.font(12, .regular, relativeTo: .caption))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                Text(usageLine)
                    .font(Typo.font(16, .regular, relativeTo: .body))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                if let total = rhythm.planCreditsPerCycle, total > 0, !rhythm.unlimited {
                    ProgressBar(fraction: Double(min(used, total)) / Double(total))
                }
            }
            .cardStyle(padding: 16)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .combine)
    }

    private var used: Int { rhythm.planUsedThisCycle ?? 0 }

    private var usageLine: String {
        if rhythm.unlimited || rhythm.planCreditsPerCycle == nil {
            return used == 1 ? "1 class this month" : "\(used) classes this month"
        }
        return "\(used) of \(rhythm.planCreditsPerCycle ?? 0) classes used this month"
    }
}

/// For members without a plan: how many classes this month, one soft dot per class.
struct MonthProgressRow: View {
    let rhythm: MemberRhythm
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(StudioTime.format(Date(), "MMMM").uppercased())
                        .font(Typo.label)
                        .tracking(1.2)
                        .foregroundStyle(Theme.caramel)
                    Text(rhythm.monthCount == 1 ? "1 class this month" : "\(rhythm.monthCount) classes this month")
                        .font(Typo.font(16, .regular, relativeTo: .body))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                }
                Spacer(minLength: 8)
                HStack(spacing: 5) {
                    ForEach(0..<min(rhythm.monthCount, 8), id: \.self) { _ in
                        Circle().fill(Theme.caramel).frame(width: 8, height: 8)
                    }
                    if rhythm.monthCount > 8 {
                        Text("+\(rhythm.monthCount - 8)")
                            .font(Typo.font(12, .medium, relativeTo: .caption))
                            .foregroundStyle(Theme.caramel)
                    }
                }
                .accessibilityHidden(true)
            }
            .cardStyle(padding: 16)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .combine)
    }
}

private struct ProgressBar: View {
    let fraction: Double

    var body: some View {
        Capsule()
            .fill(Theme.blush)
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(Theme.caramel)
                        .frame(width: max(6, proxy.size.width * fraction))
                }
            }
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
