import Combine
import Foundation

@MainActor
public protocol AuthenticationTransactionPerforming: AnyObject {
    func loginDisposition(for apiKey: String) -> AuthenticationLoginDisposition

    @discardableResult
    func login(apiKey: String) -> AuthenticationTransactionResult

    @discardableResult
    func logout() -> AuthenticationTransactionResult

    func clearTransactionFailure()
}

extension AuthenticationManager: AuthenticationTransactionPerforming {}

public struct AuthenticationTokenDraftState: Equatable, Sendable {
    /// Public shortcut to the in-memory sample. Never a credential for the API.
    public static let sampleKey = "imiyomi-demo"

    public private(set) var token = ""
    public private(set) var verificationError: String?

    private var normalizedToken: String {
        token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var isSampleKey: Bool {
        normalizedToken.lowercased() == Self.sampleKey
    }

    /// Returns `true` only when the credential draft actually changed.
    /// Any visible verification result belongs to the previous draft and must
    /// not remain attached to the replacement value.
    @discardableResult
    mutating func replaceToken(with newToken: String) -> Bool {
        guard token != newToken else { return false }
        token = newToken
        verificationError = nil
        return true
    }

    mutating func prepareForSubmission() -> String? {
        // The signed-out form consumes this locally. Reject it at the credential
        // boundary as well, including token replacement and recovery.
        guard !isSampleKey else {
            token = ""
            verificationError = "The sample key only works on the sign-in screen. Your account hasn’t changed."
            return nil
        }
        guard !normalizedToken.isEmpty else {
            verificationError = "Enter your API token to continue."
            return nil
        }

        verificationError = nil
        return normalizedToken
    }

    mutating func recordVerificationError(_ message: String) {
        verificationError = message
    }

    mutating func clearVerificationError() {
        verificationError = nil
    }

    mutating func reset() {
        token = ""
        verificationError = nil
    }
}

struct AuthenticationTokenVerificationFailurePresentation: Equatable, Sendable {
    static let maximumRetryAfterSeconds = 86_400

    let message: String
    let retryAfterSeconds: Int?

    init(error: Error) {
        var resolvedRetryAfterSeconds: Int?
        let resolvedMessage: String

        guard let networkError = error as? NetworkError else {
            message = "Imiyomi couldn’t verify that token. Please try again."
            retryAfterSeconds = nil
            return
        }

        switch networkError {
        case .unauthorized:
            resolvedMessage = "That token isn’t valid. Check it in WaniKani and try again."
        case .noConnection:
            resolvedMessage = "You appear to be offline. Reconnect and try again."
        case let .rateLimited(retryAfter):
            guard retryAfter > 0 else {
                message = "Too many requests. Try again shortly."
                retryAfterSeconds = nil
                return
            }
            let safeRetryAfter = min(retryAfter, Self.maximumRetryAfterSeconds)
            let unit = safeRetryAfter == 1 ? "second" : "seconds"
            resolvedMessage = "Too many requests. Try again in \(safeRetryAfter) \(unit)."
            resolvedRetryAfterSeconds = safeRetryAfter
        case let .serverError(statusCode):
            resolvedMessage = "WaniKani’s servers couldn’t verify the token (error \(statusCode)). Try again in a moment."
        case .decodingFailed:
            resolvedMessage = "Imiyomi couldn’t read the verification response. Please try again."
        case .invalidURL:
            resolvedMessage = "Imiyomi couldn’t prepare a secure verification request. Please try again."
        case .requestBlockedByPolicy:
            resolvedMessage = "Imiyomi blocked the verification request. No credential was sent."
        case .unknown:
            resolvedMessage = "Imiyomi couldn’t verify that token. Please try again."
        }

        message = resolvedMessage
        retryAfterSeconds = resolvedRetryAfterSeconds
    }
}

struct AuthenticationTokenVerificationRetryGate: Equatable, Sendable {
    private(set) var retryNotBefore: Date?

    mutating func record(
        presentation: AuthenticationTokenVerificationFailurePresentation,
        at date: Date
    ) {
        retryNotBefore = presentation.retryAfterSeconds.map {
            date.addingTimeInterval(TimeInterval($0))
        }
    }

    mutating func clear() {
        retryNotBefore = nil
    }

    func allowsSubmission(at date: Date) -> Bool {
        guard let retryNotBefore else { return true }
        return date >= retryNotBefore
    }

    func remainingSeconds(at date: Date) -> Int? {
        guard let retryNotBefore else { return nil }
        return Self.saturatedRemainingSeconds(
            for: retryNotBefore.timeIntervalSince(date)
        )
    }

    static func saturatedRemainingSeconds(for remaining: TimeInterval) -> Int? {
        guard remaining > 0 else { return nil }
        let roundedRemaining = ceil(remaining)
        guard roundedRemaining < Double(Int.max) else { return Int.max }
        return max(1, Int(roundedRemaining))
    }

    func actionTitle(at date: Date) -> String {
        guard let remaining = remainingSeconds(at: date) else { return "Continue" }
        let unit = remaining == 1 ? "Second" : "Seconds"
        return "Try Again in \(remaining) \(unit)"
    }

    func failureMessage(defaultMessage: String, at date: Date) -> String {
        guard retryNotBefore != nil else { return defaultMessage }
        guard let remaining = remainingSeconds(at: date) else {
            return "You can try connecting again now."
        }
        let unit = remaining == 1 ? "second" : "seconds"
        return "Too many requests. Try again in \(remaining) \(unit)."
    }
}

enum AuthenticationRecoveryIntent {
    case login(apiToken: String)
    case logout
}

public enum AuthenticationRecoveryOperation: Equatable, Sendable {
    case login
    case logout
}

public struct AuthenticationRecoveryPresentation: Equatable, Sendable {
    public let operation: AuthenticationRecoveryOperation
    public let title: String
    public let message: String
    public let retryTitle: String

    public init(operation: AuthenticationRecoveryOperation, title: String,
                message: String, retryTitle: String) {
        self.operation = operation
        self.title = title
        self.message = message
        self.retryTitle = retryTitle
    }
}

@MainActor
final class AuthenticationRecoveryViewModel: ObservableObject {
    @Published private(set) var presentation: AuthenticationRecoveryPresentation?

    private var retainedIntent: AuthenticationRecoveryIntent?

    var retainedLoginToken: String? {
        guard case let .login(token) = retainedIntent else { return nil }
        return token
    }

    func record(
        result: AuthenticationTransactionResult,
        intent: AuthenticationRecoveryIntent
    ) {
        switch result {
        case .authenticated, .signedOut:
            retainedIntent = nil
            presentation = nil
        case let .failed(failure):
            retainedIntent = intent
            presentation = Self.presentation(for: failure, intent: intent)
        }
    }

    @discardableResult
    func retry(
        using performer: AuthenticationTransactionPerforming
    ) -> AuthenticationTransactionResult? {
        guard let retainedIntent else { return nil }

        let result: AuthenticationTransactionResult
        switch retainedIntent {
        case let .login(apiToken):
            result = performer.login(apiKey: apiToken)
        case .logout:
            result = performer.logout()
        }

        record(result: result, intent: retainedIntent)
        switch result {
        case .authenticated, .signedOut:
            performer.clearTransactionFailure()
        case .failed:
            break
        }
        return result
    }

    func discard() {
        retainedIntent = nil
        presentation = nil
    }

    func cancel(using performer: AuthenticationTransactionPerforming) {
        discard()
        performer.clearTransactionFailure()
    }

    func discardLoginRecoveryIfDraftChanged(
        using performer: AuthenticationTransactionPerforming
    ) {
        guard presentation?.operation == .login else { return }
        cancel(using: performer)
    }

    private static func presentation(
        for failure: AuthenticationTransactionFailure,
        intent: AuthenticationRecoveryIntent
    ) -> AuthenticationRecoveryPresentation {
        switch intent {
        case .login:
            return AuthenticationRecoveryPresentation(
                operation: .login,
                title: "Couldn’t Finish Connecting",
                message: loginMessage(for: failure),
                retryTitle: "Retry Connection"
            )
        case .logout:
            return AuthenticationRecoveryPresentation(
                operation: .logout,
                title: "Couldn’t Sign Out",
                message: logoutMessage(for: failure),
                retryTitle: "Retry Sign Out"
            )
        }
    }

    private static func loginMessage(for failure: AuthenticationTransactionFailure) -> String {
        switch failure {
        case .credentialRead:
            return "This iPhone couldn’t read the current credential. No account change was made."
        case .accountClear:
            return "The new credential was verified, but existing account data couldn’t be cleared. Your current account is still active."
        case .credentialSave:
            return "WaniKani verified the credential, but this iPhone couldn’t save it. Local account cleanup may already have completed."
        case .credentialDelete:
            return "This iPhone couldn’t finish the credential update. Local account cleanup may already have completed."
        }
    }

    private static func logoutMessage(for failure: AuthenticationTransactionFailure) -> String {
        switch failure {
        case .credentialRead:
            return "This iPhone couldn’t read the saved credential. You are still signed in."
        case .accountClear:
            return "Imiyomi couldn’t clear your account data on this iPhone. You’re still signed in."
        case .credentialSave:
            return "This iPhone couldn’t finish the sign-out transaction. You are still signed in."
        case .credentialDelete:
            return "This iPhone couldn’t remove the saved credential. You are still signed in."
        }
    }
}
