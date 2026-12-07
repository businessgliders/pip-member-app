import Foundation
import Observation
import SwiftUI

/// State for the full-screen, phone-first sign-in. Passwordless by default: phone → code,
/// or email → code. "Use a password" opens email + password (with reset and create account).
/// Holds no rules — Supabase decides everything.
@Observable
final class AuthFlow {
    enum Step: Hashable { case phone, email, password, code, create }

    /// What a code step is for: it decides how the code is checked and resent.
    enum CodePurpose: Equatable { case signIn, signup, recovery }

    enum Destination: Equatable {
        case phone(String)  // E.164
        case email(String)
    }

    struct Notice: Equatable {
        let kind: AuthNotice.Kind
        let text: String
    }

    private(set) var step: Step = .phone
    private var history: [Step] = []

    // Fields
    var phoneDigits = ""
    var email = ""
    var password = ""
    var code = ""
    var newPassword = ""
    var agreesToTerms = false

    // Status
    private(set) var isWorking = false
    private(set) var notice: Notice?
    private(set) var destination: Destination?
    private(set) var codePurpose: CodePurpose = .signIn
    /// Bumped on a wrong code so the boxes shake.
    private(set) var wrongCodeCount = 0
    /// When the next code may be requested.
    private(set) var resendAvailableAt = Date()
    var calm = false

    // MARK: Derived

    /// "+14165550123" from the digits typed (10 digits, or 11 starting with 1).
    var e164: String? {
        let digits = phoneDigits.filter { $0.isASCII && $0.isNumber }
        if digits.count == 10 { return "+1" + digits }
        if digits.count == 11, digits.hasPrefix("1") { return "+" + digits }
        return nil
    }

    var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    var isEmailValid: Bool { Self.isEmail(trimmedEmail) }
    var canSignIn: Bool { isEmailValid && !password.isEmpty }

    var canCreate: Bool {
        isEmailValid && newPassword.count >= 8 && agreesToTerms
    }

    static func isEmail(_ text: String) -> Bool {
        text.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$"#, options: .regularExpression) != nil
    }

    /// "(416) 555-0123" as the member types.
    static func formatLocal(_ raw: String) -> String {
        var digits = raw.filter { $0.isASCII && $0.isNumber }
        if digits.count == 11, digits.hasPrefix("1") { digits.removeFirst() }
        digits = String(digits.prefix(10))
        let d = Array(digits)
        switch d.count {
        case 0: return ""
        case 1...3: return "(" + String(d)
        case 4...6: return "(\(String(d[0..<3]))) \(String(d[3...]))"
        default: return "(\(String(d[0..<3]))) \(String(d[3..<6]))-\(String(d[6...]))"
        }
    }

    /// "Sent to +1 (416) 555-0123" / "Sent to name@example.com".
    var destinationText: String {
        switch destination {
        case .phone(let phone):
            let local = String(phone.dropFirst(2))
            return "+1 " + Self.formatLocal(local)
        case .email(let email): return email
        case nil: return ""
        }
    }

    // MARK: Navigation

    private func animate(_ changes: () -> Void) {
        withAnimation(Motion.choose(Motion.authStep, calm: calm), changes)
    }

    private func setNotice(_ new: Notice?) {
        withAnimation(Motion.choose(Motion.fade, calm: calm)) { notice = new }
    }

    func go(_ next: Step, keepNotice: Bool = false) {
        guard next != step else { return }
        animate {
            history.append(step)
            step = next
            if !keepNotice { notice = nil }
        }
    }

    var canGoBack: Bool { !history.isEmpty }

    func back() {
        guard let previous = history.popLast() else { return }
        animate {
            step = previous
            notice = nil
        }
    }

    /// "Use email instead" / "Use phone number instead": a sideways switch, not a push.
    func switchTo(_ next: Step) {
        animate {
            history.removeAll()
            step = next
            notice = nil
        }
    }

    func startCreate() {
        go(.create)
    }

    // MARK: A. Phone

    func sendPhoneCode(auth: AuthStore, isResend: Bool = false) async {
        guard let phone = e164, !isWorking else {
            if e164 == nil { setNotice(Notice(kind: .error, text: "That number looks incomplete — include the area code.")) }
            return
        }
        isWorking = true
        setNotice(nil)
        defer { isWorking = false }
        do {
            try await auth.sendPhoneCode(phone: phone)
            codeSent(to: .phone(phone), purpose: .signIn, isResend: isResend)
        } catch {
            if error is URLError {
                setNotice(Notice(kind: .error, text: FriendlyError.fromAuth(error)))
            } else {
                // The SMS provider isn't ready yet: carry on with email.
                print("Phone code failed: \(error.localizedDescription)")
                animate {
                    history.removeAll()
                    step = .email
                    notice = Notice(kind: .info, text: "Text codes are almost ready — use your email for now")
                }
            }
        }
    }

    // MARK: A2. Email code (default) and email + password ("Use a password")

    func signIn(auth: AuthStore) async {
        guard !isWorking else { return }
        guard isEmailValid else {
            setNotice(Notice(kind: .error, text: "That email looks incomplete — check it and try again."))
            return
        }
        guard !password.isEmpty else {
            setNotice(Notice(kind: .error, text: "Enter your password, or email yourself a code instead."))
            return
        }
        isWorking = true
        setNotice(nil)
        defer { isWorking = false }
        do {
            try await auth.signIn(email: trimmedEmail, password: password)
            // Auth flips to signed in and the root takes over.
        } catch {
            let lower = error.localizedDescription.lowercased()
            if lower.contains("invalid login") || lower.contains("invalid credentials") {
                setNotice(Notice(kind: .error, text: "That password doesn't match — try again or reset it."))
            } else {
                setNotice(Notice(kind: .error, text: FriendlyError.fromAuth(error)))
            }
        }
    }

    func sendEmailCode(auth: AuthStore, isResend: Bool = false) async {
        guard !isWorking else { return }
        guard isEmailValid else {
            setNotice(Notice(kind: .error, text: "Enter your email first, then we'll send a code."))
            return
        }
        let target = trimmedEmail
        isWorking = true
        setNotice(nil)
        defer { isWorking = false }
        do {
            try await auth.sendEmailCode(email: target)
            codeSent(to: .email(target), purpose: .signIn, isResend: isResend)
        } catch {
            let lower = error.localizedDescription.lowercased()
            if lower.contains("signups not allowed") || lower.contains("otp_disabled") {
                setNotice(Notice(kind: .error, text: "Email codes aren't available right now — use a password instead."))
            } else {
                setNotice(Notice(kind: .error, text: FriendlyError.fromAuth(error)))
            }
        }
    }

    func sendReset(auth: AuthStore, isResend: Bool = false) async {
        guard !isWorking else { return }
        guard isEmailValid else {
            setNotice(Notice(kind: .error, text: "Enter your email first, then tap Forgot password."))
            return
        }
        let target = trimmedEmail
        isWorking = true
        setNotice(nil)
        defer { isWorking = false }
        do {
            try await auth.resetPassword(email: target)
            password = ""
            codeSent(to: .email(target), purpose: .recovery, isResend: isResend)
        } catch {
            setNotice(Notice(kind: .error, text: FriendlyError.fromAuth(error)))
        }
    }

    // MARK: B. Code

    private func codeSent(to target: Destination, purpose: CodePurpose, isResend: Bool) {
        destination = target
        codePurpose = purpose
        code = ""
        resendAvailableAt = Date().addingTimeInterval(TimeInterval(Motion.codeResendSeconds))
        if step != .code { go(.code) }
        if isResend { setNotice(Notice(kind: .info, text: "We've sent a new code.")) }
    }

    func resend(auth: AuthStore) async {
        switch (codePurpose, destination) {
        case (.recovery, .email): await sendReset(auth: auth, isResend: true)
        case (.signup, .email(let email)): await resendSignupCode(auth: auth, email: email)
        case (_, .phone): await sendPhoneCode(auth: auth, isResend: true)
        case (_, .email): await sendEmailCode(auth: auth, isResend: true)
        case (_, nil): break
        }
    }

    private func resendSignupCode(auth: AuthStore, email: String) async {
        guard !isWorking else { return }
        isWorking = true
        setNotice(nil)
        defer { isWorking = false }
        do {
            try await auth.resendSignupCode(email: email)
            codeSent(to: .email(email), purpose: .signup, isResend: true)
        } catch {
            setNotice(Notice(kind: .error, text: FriendlyError.fromAuth(error)))
        }
    }

    func sanitizeCode() {
        let digits = String(code.filter { $0.isASCII && $0.isNumber }.prefix(6))
        if digits != code { code = digits }
    }

    func verify(auth: AuthStore) async {
        guard code.count == 6, let destination, !isWorking else { return }
        isWorking = true
        setNotice(nil)
        defer { isWorking = false }
        do {
            switch (codePurpose, destination) {
            case (_, .phone(let phone)): try await auth.verifyPhoneCode(phone: phone, code: code)
            case (.signIn, .email(let email)): try await auth.verifyEmailCode(email: email, code: code)
            case (.signup, .email(let email)): try await auth.verifySignupCode(email: email, code: code)
            case (.recovery, .email(let email)): try await auth.verifyRecoveryCode(email: email, code: code)
            }
        } catch {
            if error is URLError {
                setNotice(Notice(kind: .error, text: FriendlyError.fromAuth(error)))
            } else if error.localizedDescription.lowercased().contains("expired") {
                setNotice(Notice(kind: .error, text: "That code has expired — send a new one."))
            } else {
                setNotice(Notice(kind: .error, text: "That code didn't match — try again"))
            }
            wrongCodeCount += 1
            code = ""
        }
    }

    // MARK: C. Create account (from "New here?")

    func createAccount(auth: AuthStore) async {
        guard !isWorking else { return }
        guard canCreate else {
            if !agreesToTerms {
                setNotice(Notice(kind: .error, text: "Please agree to the Terms and Privacy Policy to continue."))
            } else if newPassword.count < 8 {
                setNotice(Notice(kind: .error, text: "Try a longer password — at least 8 characters."))
            }
            return
        }
        isWorking = true
        setNotice(nil)
        defer { isWorking = false }
        do {
            // Terms were accepted here, so onboarding's name step shows only the names
            // and the marketing choice.
            OnboardingHandoff.createdAccount = true
            let hasSession = try await auth.signUp(email: trimmedEmail, password: newPassword)
            if !hasSession {
                // Email confirmation is on: the email carries a 6-digit code.
                password = ""
                codeSent(to: .email(trimmedEmail), purpose: .signup, isResend: false)
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    if step != .create { newPassword = "" }
                }
            }
        } catch {
            OnboardingHandoff.createdAccount = false
            setNotice(Notice(kind: .error, text: FriendlyError.fromAuth(error)))
        }
    }
}

/// Carries "just created an account (terms accepted)" across the switch to signed-in.
enum OnboardingHandoff {
    @MainActor static var createdAccount = false
}
