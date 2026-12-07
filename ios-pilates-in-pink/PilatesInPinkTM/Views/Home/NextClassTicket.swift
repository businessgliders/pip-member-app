import SwiftUI

/// Home's first card: the member's next class as a ticket, with the card QR one tap away.
struct NextClassTicket: View {
    let booking: Booking
    let session: ScheduleSession?
    let reformerNumber: Int?
    let moreCount: Int
    let onOpen: () -> Void
    let onShowCard: () -> Void
    let onSeeAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("YOUR NEXT CLASS")
                            .font(Typo.label)
                            .tracking(1.4)
                            .foregroundStyle(Theme.secondaryText)
                        Spacer()
                        Text(StudioTime.relativeDay(booking.startDate).uppercased())
                            .font(Typo.label)
                            .tracking(1.4)
                            .foregroundStyle(Theme.caramel)
                    }
                    HStack(alignment: .top) {
                        Text(booking.className + ((session?.isSub ?? false) ? " (Sub)" : ""))
                            .font(Typo.font(26, .light, relativeTo: .title2))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .light))
                            .foregroundStyle(Theme.secondaryText)
                            .padding(.top, 8)
                    }
                    HStack(alignment: .top, spacing: 0) {
                        fact("Time", StudioTime.time(booking.startDate))
                        fact("Reformer", reformerNumber.map { "\($0)" } ?? "—")
                        if let instructor = session?.instructorName, !instructor.isEmpty {
                            fact("With", instructor)
                        }
                    }
                }
                .padding(20)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableCardStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens the class")

            TicketTear()

            HStack(spacing: 12) {
                Button(action: onShowCard) {
                    Label("Show my card", systemImage: "qrcode")
                }
                .buttonStyle(PillButtonStyle())
                if moreCount > 0 {
                    Button(action: onSeeAll) {
                        Text("+\(moreCount) more")
                    }
                    .buttonStyle(PillButtonStyle(kind: .secondary))
                    .frame(maxWidth: 130)
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(Typo.font(11, .medium, relativeTo: .caption2))
                .tracking(1.2)
                .foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(Typo.font(17, .regular, relativeTo: .body))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The perforated line between the class and the card button, with a notch at each end.
private struct TicketTear: View {
    var body: some View {
        ZStack {
            Line()
                .stroke(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                .frame(height: 1)
                .padding(.horizontal, 18)
            HStack {
                Circle().fill(Theme.background).frame(width: 18, height: 18).offset(x: -9)
                Spacer()
                Circle().fill(Theme.background).frame(width: 18, height: 18).offset(x: 9)
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: rect.minX, y: rect.midY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}
