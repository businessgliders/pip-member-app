import SwiftUI

// MARK: - My Reservations

struct ReservationsView: View {
    @Environment(StudioStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PushedHeader(title: "My Reservations")

                if !store.hasLoadedBookings {
                    VStack(spacing: 18) {
                        ForEach(0..<3, id: \.self) { _ in ReservationSkeleton() }
                    }
                    .cardStyle(padding: 18)
                } else if let error = store.bookingsError, store.bookings.isEmpty {
                    ErrorCard(error: error, actionTitle: "Try again", action: {
                        Task { await store.refreshBookings() }
                    })
                } else if store.upcomingBookings.isEmpty {
                    EmptyStateCard(
                        systemImage: "calendar",
                        title: "Nothing booked yet",
                        message: "Find a class you love and choose your reformer.",
                        showsLogo: true,
                        actionTitle: "Book a Class"
                    ) {
                        router.openClasses()
                    }
                } else {
                    EyebrowText("\(store.upcomingBookings.count) upcoming")
                    VStack(spacing: 0) {
                        ForEach(Array(store.upcomingBookings.enumerated()), id: \.element.id) { index, booking in
                            if index > 0 { Hairline() }
                            Button {
                                router.push(.classDetail(ClassRoute(sessionId: booking.classSessionId, startsAt: booking.startDate)))
                            } label: {
                                ReservationRow(
                                    booking: booking,
                                    session: store.session(for: booking),
                                    reformerNumber: store.stationNumber(for: booking.stationId)
                                )
                                .padding(.vertical, 14)
                            }
                            .buttonStyle(PressableCardStyle())
                        }
                    }
                    .padding(.horizontal, 18)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .readableWidth()
            .avoidingFold()
            .animation(Motion.ease, value: store.upcomingBookings)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .pushedScreenChrome()
        .logoRefreshable { await store.refreshBookings() }
        .task { await store.loadStationsIfNeeded() }
    }
}

// MARK: - Credits & Membership

struct CreditsView: View {
    @Environment(StudioStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gap) {
                PushedHeader(title: "Credits & Membership")
                    .padding(.bottom, 8)

                if let credits = store.credits {
                    VStack(alignment: .leading, spacing: 10) {
                        EyebrowText(credits.memberLabel, color: Theme.caramel)
                        Text(credits.isUnlimited ? "Unlimited" : "\(credits.creditCount)")
                            .font(Typo.font(56, .light, relativeTo: .largeTitle))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                            .contentTransition(.numericText())
                            .animation(Motion.ease, value: credits.creditCount)
                        Text(credits.isUnlimited ? "Book as many classes as you like." : (credits.creditCount == 1 ? "class credit available" : "class credits available"))
                            .font(Typo.secondary)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .cardStyle(padding: 22)

                    VStack(spacing: 0) {
                        if let name = credits.membershipName, !name.isEmpty {
                            infoRow("Membership", name)
                            Hairline()
                        }
                        if let renews = credits.renewsDate {
                            infoRow("Renews", StudioTime.format(renews, "MMM d, yyyy"))
                            Hairline()
                        }
                        if let expiry = credits.expiryDate {
                            infoRow("Next credit expires", StudioTime.format(expiry, "MMM d, yyyy"))
                            Hairline()
                        }
                        infoRow("Guest passes", "\(credits.guestPassCount)")
                    }
                    .padding(.horizontal, 18)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                } else if let error = store.creditsError {
                    ErrorCard(error: error, actionTitle: "Try again", action: {
                        Task { await store.refreshCredits() }
                    })
                } else if store.hasLoadedCredits {
                    EmptyStateCard(
                        systemImage: "creditcard",
                        title: "No credits yet",
                        message: "Pick an intro offer, a class pack or a membership to start booking."
                    )
                } else {
                    SkeletonBlock(height: 160, radius: Theme.cardRadius)
                }

                Button { router.openShop() } label: {
                    Text("Get more classes")
                }
                .buttonStyle(PillButtonStyle())
                .padding(.top, 12)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .readableWidth()
            .avoidingFold()
        }
        .scrollIndicators(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .pushedScreenChrome()
        .logoRefreshable { await store.refreshCredits() }
        .task { await store.refreshCredits() }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(Typo.body).foregroundStyle(Theme.secondaryText)
            Spacer()
            Text(value).font(Typo.body).monospacedDigit().foregroundStyle(Theme.ink)
        }
        .frame(minHeight: 54)
    }
}

// MARK: - Account

struct AccountDetailsView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(StudioStore.self) private var store
    @State private var isConfirmingSignOut = false
    @State private var isConfirmingDelete = false
    @State private var isDeleting = false
    @State private var choosesPhoto = false
    @State private var isUploadingPhoto = false
    @State private var editsBirthday = false
    @State private var notice: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gap) {
                PushedHeader(title: "Account")
                    .padding(.bottom, 8)
                let member = auth.identity(with: store.profile)
                VStack(spacing: 0) {
                    Button { choosesPhoto = true } label: {
                        HStack(spacing: 14) {
                            MemberAvatar(path: store.profile?.photoUrl) {
                                Text(member.initials)
                                    .font(Typo.font(17, .light, relativeTo: .headline))
                                    .foregroundStyle(Theme.onPink)
                                    .frame(width: 44, height: 44)
                                    .background(Theme.blush, in: Circle())
                            }
                            .frame(width: 44, height: 44)
                            .overlay {
                                if isUploadingPhoto {
                                    Circle().fill(.black.opacity(0.35))
                                    ProgressView().tint(Theme.cream)
                                }
                            }
                            Text("Change photo")
                                .font(Typo.body)
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .light))
                                .foregroundStyle(Theme.secondaryText)
                        }
                        .frame(minHeight: 64)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableCardStyle())
                    .disabled(isUploadingPhoto)
                    Hairline()
                    Button { editsBirthday = true } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            EyebrowText("Birthday")
                            Spacer()
                            Text(store.profile?.birthdayDate?.formatted(.dateTime.month(.wide).day().year()) ?? "Add")
                                .font(Typo.body)
                                .foregroundStyle(store.profile?.birthdayDate == nil ? Theme.secondaryText : Theme.ink)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .light))
                                .foregroundStyle(Theme.secondaryText)
                        }
                        .frame(minHeight: 54)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableCardStyle())
                    .accessibilityLabel("Edit birthday")
                }
                .padding(.horizontal, 18)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))

                if let notice {
                    Text(notice)
                        .font(Typo.secondary)
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 4)
                        .transition(.opacity)
                }

                VStack(spacing: 0) {
                    row("First name", member.firstName.isEmpty ? "—" : member.firstName)
                    Hairline()
                    row("Last name", member.lastName.isEmpty ? "—" : member.lastName)
                    Hairline()
                    row("Email", member.email.isEmpty ? "—" : member.email)
                    Hairline()
                    row("Studio", "\(StudioInfo.name) · \(StudioInfo.city)")
                }
                .padding(.horizontal, 18)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))

                Text("To update your details, contact the studio and we'll take care of it.")
                    .font(Typo.secondary)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 4)

                Button("Sign out") { isConfirmingSignOut = true }
                    .buttonStyle(PillButtonStyle(kind: .secondary))
                    .padding(.top, 16)

                Button {
                    isConfirmingDelete = true
                } label: {
                    if isDeleting { ProgressView().tint(Theme.secondaryText) } else { Text("Delete account") }
                }
                .font(Typo.font(15, .regular, relativeTo: .callout))
                .foregroundStyle(Theme.secondaryText)
                .underline(true, color: Theme.secondaryText.opacity(0.4))
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, minHeight: 44)
                .disabled(isDeleting)

                about
                    .padding(.top, 28)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .readableWidth()
            .avoidingFold()
        }
        .scrollIndicators(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .pushedScreenChrome()
        .confirmationDialog("Sign out of Pilates in Pink™?", isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { Task { await auth.signOut() } }
            Button("Stay signed in", role: .cancel) {}
        }
        .alert("Delete your account?", isPresented: $isConfirmingDelete) {
            Button("Delete account", role: .destructive) { deleteAccount() }
            Button("Keep my account", role: .cancel) {}
        } message: {
            Text("This removes your sign-in, photo and contact details, cancels your upcoming classes and waitlist spots, and ends your membership. Any credits left are lost. This can't be undone.")
        }
        .photoChooser(isPresented: $choosesPhoto) { image in upload(image) }
        .sheet(isPresented: $editsBirthday) {
            BirthdayEditor(initial: store.profile?.birthdayDate) {
                await store.refreshProfile()
            }
            .presentationDetents([.medium])
        }
        .animation(Motion.fade, value: notice)
    }

    private func deleteAccount() {
        isDeleting = true
        notice = nil
        Task {
            defer { isDeleting = false }
            do {
                try await auth.deleteAccount()
                // Signed out: the root returns to the welcome screen.
            } catch AuthStore.DeleteAccountError.staffAccount {
                notice = "Staff accounts can't be deleted from the app. Ask the studio owner to remove you in the CRM."
            } catch {
                print("Delete account failed: \(error.localizedDescription)")
                notice = "We couldn't delete your account just now. Please try again, or email support@pilatesinpinkstudio.com."
            }
        }
    }

        private func upload(_ image: UIImage) {
        guard let userId = auth.userId, let jpeg = MemberPhoto.jpeg(from: image) else {
            notice = "That photo didn't work — try another one."
            return
        }
        isUploadingPhoto = true
        notice = nil
        Task {
            defer { isUploadingPhoto = false }
            do {
                try await MemberPhoto.upload(jpeg, userId: userId)
                await store.refreshProfile()
            } catch {
                print("Photo upload failed: \(error.localizedDescription)")
                notice = "We couldn't upload your photo just now — please try again."
            }
        }
    }

    /// About: the mark, the app version and where it's made.
    private var about: some View {
        VStack(spacing: 10) {
            EyebrowText("About")
            BrandMark(size: 44)
                .padding(.vertical, 4)
            Text("Pilates in Pink™")
                .font(Typo.font(17, .light, relativeTo: .headline))
                .foregroundStyle(Theme.ink)
            Text(versionText)
                .font(Typo.font(13, .regular, relativeTo: .footnote))
                .monospacedDigit()
                .foregroundStyle(Theme.secondaryText)
            Text("Made in Brampton")
                .font(Typo.font(13, .regular, relativeTo: .footnote))
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(version) (\(build))"
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            EyebrowText(label)
            Spacer()
            Text(value)
                .font(Typo.body)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(minHeight: 54)
    }
}

// MARK: - Birthday

private struct BirthdayEditor: View {
    let onSaved: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var isSaving = false
    @State private var failed = false

    init(initial: Date?, onSaved: @escaping () async -> Void) {
        self.onSaved = onSaved
        let fallback = Calendar(identifier: .gregorian).date(from: DateComponents(year: 1995, month: 1, day: 1)) ?? Date()
        _date = State(initialValue: initial ?? fallback)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                DatePicker("Birthday", selection: $date, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "en_US"))
                if failed {
                    Text("We couldn't save that just now — please try again.")
                        .font(Typo.secondary)
                        .foregroundStyle(Theme.ink)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Birthday")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save", action: save)
                    }
                }
            }
        }
    }

    private func save() {
        isSaving = true
        failed = false
        let value = OnboardingView.isoDay(date)
        Task {
            do {
                try await StudioService().updateBirthday(value)
                await onSaved()
                dismiss()
            } catch {
                failed = true
            }
            isSaving = false
        }
    }
}

// MARK: - Notifications

struct NotificationsView: View {
    @Environment(ShopStore.self) private var shop
    @Environment(Router.self) private var router
    @AppStorage(OfferInbox.seenKey) private var seenOfferId = ""
    @State private var selectedPlan: ShopProduct?

    private var offer: ShopOffer? { ShopOffer.current(shop) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PushedHeader(title: "Notifications")
                VStack(spacing: 0) {
                    // Any live offer sits on top, the same one Home shows under your next class.
                    if let offer {
                        Button { open(offer) } label: {
                            message(title: offer.title, date: "Today", body: offer.detail,
                                    isNew: offer.id != seenOfferId, action: offer.action) {
                                Image(systemName: offer.icon)
                                    .font(.system(size: 18, weight: .light))
                                    .foregroundStyle(Theme.ink)
                            }
                        }
                        .buttonStyle(PressableCardStyle())
                        Hairline()
                    }
                    message(title: "Welcome to Pilates in Pink™", date: StudioTime.format(Date(), "MMM d"),
                            body: "Book your class and choose your exact reformer — right from your phone. See you in the studio.") {
                        BrandMark(size: 26)
                    }
                }
                .padding(.horizontal, 18)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .readableWidth()
            .avoidingFold()
        }
        .scrollIndicators(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .pushedScreenChrome()
        .sheet(item: $selectedPlan) { PlanSheet(product: $0) }
        .task { await shop.load() }
        // Seen once the inbox is open; the dot leaves Home after a moment so it's noticed here first.
        .onDisappear { if let offer { seenOfferId = offer.id } }
    }

    private func open(_ offer: ShopOffer) {
        seenOfferId = offer.id
        if let product = offer.product { selectedPlan = product } else { router.openShop() }
    }

    private func message<Icon: View>(title: String, date: String, body: String, isNew: Bool = false,
                                     action: String? = nil, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(alignment: .top, spacing: 14) {
            icon()
                .frame(width: 48, height: 48)
                .background(Theme.blush, in: Circle())
                .overlay(alignment: .topTrailing) {
                    if isNew {
                        Circle().fill(Theme.pink)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().strokeBorder(Theme.card, lineWidth: 1.5))
                            .accessibilityLabel("New")
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(Typo.font(16, .medium, relativeTo: .headline))
                        .foregroundStyle(Theme.ink)
                        .monospacedDigit()
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Text(date)
                        .font(Typo.font(13, .regular, relativeTo: .footnote))
                        .foregroundStyle(Theme.secondaryText)
                }
                Text(body)
                    .font(Typo.secondary)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let action {
                    Text(action.uppercased())
                        .font(Typo.font(11, .medium, relativeTo: .caption2))
                        .tracking(1.3)
                        .foregroundStyle(Theme.primaryLabel)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Theme.primaryFill, in: Capsule())
                        .padding(.top, 6)
                }
            }
        }
        .padding(.vertical, 18)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
