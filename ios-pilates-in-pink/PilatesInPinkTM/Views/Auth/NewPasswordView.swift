import SwiftUI

/// After a password-reset code: the member is signed in and picks a new password
/// before Home appears. Closing keeps the old password.
struct NewPasswordView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.calmMotion) private var calm
    @State private var password = ""
    @State private var isFocused = false
    @State private var isWorking = false
    @State private var error: String?

    private var canSave: Bool { password.count >= 8 && !isWorking }

    var body: some View {
        ZStack {
            AuthBackdrop()
            VStack(spacing: 0) {
                AuthHeader(onClose: { auth.skipNewPassword() })
                AuthFormStep(focusKey: isFocused ? "newPassword" : nil) {
                    AuthTitle(text: "choose a new password")
                    AuthFieldBox(isFocused: isFocused) {
                        NewPasswordField(
                            text: $password,
                            isFocused: $isFocused,
                            revealed: false,
                            placeholder: "New password"
                        ) { save() }
                        .frame(height: 24)
                    }
                    .padding(.top, 28)
                    AuthFootnote(text: "At least 8 characters.")
                        .padding(.top, 8)
                    if let error {
                        AuthNotice(kind: .error, text: error)
                            .padding(.top, 12)
                            .transition(Motion.rise(calm: calm))
                    }
                    Button(action: save) {
                        if isWorking { ProgressView().tint(Theme.fixedInk) } else { Text("SAVE PASSWORD") }
                    }
                    .buttonStyle(CreamPillButtonStyle())
                    .disabled(!canSave)
                    .authPrimaryAnchor()
                    .padding(.top, 20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .environment(\.colorScheme, .dark)
        .task {
            try? await Task.sleep(for: .seconds(Motion.short))
            isFocused = true
        }
    }

    private func save() {
        guard canSave else {
            if password.count < 8 { error = "Try a longer password — at least 8 characters." }
            return
        }
        isFocused = false
        isWorking = true
        error = nil
        Task {
            defer { isWorking = false }
            do {
                try await auth.setNewPassword(password)
            } catch {
                self.error = FriendlyError.fromAuth(error)
            }
        }
    }
}
