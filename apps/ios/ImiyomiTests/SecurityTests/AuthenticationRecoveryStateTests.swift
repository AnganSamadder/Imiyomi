import Foundation
import Testing
@testable import WaniKaniCore

@MainActor
struct AuthenticationRecoveryStateTests {
    @Test(arguments: ["imiyomi-demo", "  IMIYOMI-DEMO\n", "\timiyomi-demo "])
    func sampleKeyCannotBecomeAWaniKaniCredential(_ key: String) {
        var draft = AuthenticationTokenDraftState()
        draft.replaceToken(with: key)
        #expect(draft.prepareForSubmission() == nil)
        #expect(draft.token.isEmpty)
        #expect(draft.verificationError != nil)

        draft.replaceToken(with: "  fixture-account-token  ")
        #expect(draft.prepareForSubmission() == "fixture-account-token")
        #expect(draft.verificationError == nil)
    }

    @Test
    func test_tokenDraft_prepareWhitespaceThenEdit_clearsStaleErrorAndNormalizesReplacement() {
        var draft = AuthenticationTokenDraftState()

        #expect(draft.replaceToken(with: " \n\t ") == true)
        #expect(draft.prepareForSubmission() == nil)
        #expect(draft.verificationError == "Enter your API token to continue.")

        #expect(draft.replaceToken(with: "  wk_fixture_replacement  \n") == true)
        #expect(draft.verificationError == nil)
        #expect(draft.prepareForSubmission() == "wk_fixture_replacement")
    }

    @Test
    func test_tokenDraft_replaceAfterVerificationFailure_clearsOnlyObsoleteError() {
        var draft = AuthenticationTokenDraftState()
        _ = draft.replaceToken(with: "invalid-fixture-token")
        draft.recordVerificationError(
            "That token isn’t valid. Check it in WaniKani and try again."
        )

        #expect(draft.replaceToken(with: "corrected-fixture-token") == true)

        #expect(draft.token == "corrected-fixture-token")
        #expect(draft.verificationError == nil)
        #expect(draft.replaceToken(with: "corrected-fixture-token") == false, "An unchanged binding update must not be treated as a new credential draft.")
    }

    @Test
    func test_tokenVerificationFailure_typedNetworkErrors_provideDistinctSafeRecovery() {
        let cases: [(error: NetworkError, expectedMessage: String)] = [
            (
                .unauthorized,
                "That token isn’t valid. Check it in WaniKani and try again."
            ),
            (
                .noConnection,
                "You appear to be offline. Reconnect and try again."
            ),
            (
                .serverError(statusCode: 503),
                "WaniKani’s servers couldn’t verify the token (error 503). Try again in a moment."
            ),
            (
                .decodingFailed(TokenVerificationFixtureError()),
                "Imiyomi couldn’t read the verification response. Please try again."
            ),
            (
                .invalidURL,
                "Imiyomi couldn’t prepare a secure verification request. Please try again."
            ),
            (
                .requestBlockedByPolicy,
                "Imiyomi blocked the verification request. No credential was sent."
            )
        ]

        for testCase in cases {
            let presentation = AuthenticationTokenVerificationFailurePresentation(
                error: testCase.error
            )

            #expect(presentation.message == testCase.expectedMessage)
            #expect(presentation.message.contains("fixture-private-token") == false)
        }
    }

    @Test
    func test_tokenVerificationFailure_rateLimit_preservesPositiveWaitWithoutBadDurations() {
        let oneSecond = AuthenticationTokenVerificationFailurePresentation(
            error: NetworkError.rateLimited(retryAfter: 1)
        )
        let thirtySeconds = AuthenticationTokenVerificationFailurePresentation(
            error: NetworkError.rateLimited(retryAfter: 30)
        )
        let zeroSeconds = AuthenticationTokenVerificationFailurePresentation(
            error: NetworkError.rateLimited(retryAfter: 0)
        )
        let negativeSeconds = AuthenticationTokenVerificationFailurePresentation(
            error: NetworkError.rateLimited(retryAfter: -1)
        )

        #expect(oneSecond.message == "Too many requests. Try again in 1 second.")
        #expect(oneSecond.retryAfterSeconds == 1)
        #expect(thirtySeconds.message == "Too many requests. Try again in 30 seconds.")
        #expect(thirtySeconds.retryAfterSeconds == 30)
        #expect(zeroSeconds.message == "Too many requests. Try again shortly.")
        #expect(zeroSeconds.retryAfterSeconds == nil)
        #expect(negativeSeconds.message == "Too many requests. Try again shortly.")
        #expect(negativeSeconds.retryAfterSeconds == nil)
    }

    @Test
    func test_tokenVerificationRetryGate_positiveRateLimit_blocksUntilExactDeadline() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let presentation = AuthenticationTokenVerificationFailurePresentation(
            error: NetworkError.rateLimited(retryAfter: 30)
        )
        var gate = AuthenticationTokenVerificationRetryGate()

        gate.record(presentation: presentation, at: now)

        #expect(gate.allowsSubmission(at: now) == false)
        #expect(gate.remainingSeconds(at: now) == 30)
        #expect(gate.actionTitle(at: now) == "Try Again in 30 Seconds")
        #expect(
            gate.failureMessage(defaultMessage: "ignored", at: now)
                == "Too many requests. Try again in 30 seconds."
        )
        #expect(gate.actionTitle(at: now.addingTimeInterval(29)) == "Try Again in 1 Second")
        #expect(gate.allowsSubmission(at: now.addingTimeInterval(30)) == true)
        #expect(gate.remainingSeconds(at: now.addingTimeInterval(30)) == nil)
        #expect(gate.actionTitle(at: now.addingTimeInterval(30)) == "Continue")
        #expect(
            gate.failureMessage(defaultMessage: "ignored", at: now.addingTimeInterval(30))
                == "You can try connecting again now."
        )
    }

    @Test
    func test_tokenVerificationRetryGate_nonRateLimitResult_clearsObsoleteCooldown() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var gate = AuthenticationTokenVerificationRetryGate()
        gate.record(
            presentation: AuthenticationTokenVerificationFailurePresentation(
                error: NetworkError.rateLimited(retryAfter: 30)
            ),
            at: now
        )

        gate.record(
            presentation: AuthenticationTokenVerificationFailurePresentation(
                error: NetworkError.noConnection
            ),
            at: now.addingTimeInterval(1)
        )

        #expect(gate.allowsSubmission(at: now.addingTimeInterval(1)) == true)
        #expect(gate.remainingSeconds(at: now.addingTimeInterval(1)) == nil)
        #expect(gate.actionTitle(at: now.addingTimeInterval(1)) == "Continue")
        #expect(gate.failureMessage(defaultMessage: "Offline copy", at: now.addingTimeInterval(1)) == "Offline copy")
    }

    @Test
    func test_tokenVerificationRetryGate_oversizedRetryAfter_clampsBeforeDateAndIntegerConversion() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let presentation = AuthenticationTokenVerificationFailurePresentation(
            error: NetworkError.rateLimited(retryAfter: .max)
        )
        var gate = AuthenticationTokenVerificationRetryGate()

        gate.record(presentation: presentation, at: now)

        #expect(presentation.retryAfterSeconds == AuthenticationTokenVerificationFailurePresentation.maximumRetryAfterSeconds)
        #expect(gate.retryNotBefore == now.addingTimeInterval(
                TimeInterval(
                    AuthenticationTokenVerificationFailurePresentation.maximumRetryAfterSeconds
                )
            ))
        #expect(AuthenticationTokenVerificationRetryGate.saturatedRemainingSeconds(
                for: .greatestFiniteMagnitude
            ) == Int.max, "A hostile interval must saturate instead of trapping during Int conversion.")
    }

    @Test
    func test_tokenVerificationFailure_unknownError_neverReflectsSensitiveDescription() {
        let presentation = AuthenticationTokenVerificationFailurePresentation(
            error: NetworkError.unknown(TokenVerificationFixtureError())
        )

        #expect(presentation.message == "Imiyomi couldn’t verify that token. Please try again.")
        #expect(presentation.message.contains("fixture-private-token") == false)
    }

    @Test
    func test_recordLoginFailure_usesRedactedPresentationAndRetainsIntentPrivately() {
        let viewModel = AuthenticationRecoveryViewModel()
        let privateToken = "fixture-private-credential"

        viewModel.record(
            result: .failed(.credentialSave),
            intent: .login(apiToken: privateToken)
        )

        #expect(viewModel.presentation?.title == "Couldn’t Finish Connecting")
        #expect(viewModel.presentation?.retryTitle == "Retry Connection")
        #expect(viewModel.presentation?.message.contains(privateToken) == false)
        #expect(viewModel.presentation?.message.contains("fixture-private") == false)
    }

    @Test
    func test_retry_whenLoginFailed_reusesExactIntentThroughTransactionOnlyAndClearsOnSuccess() {
        let performer = MockAuthenticationTransactionPerformer(
            loginResults: [.authenticated(accountChanged: false)]
        )
        let viewModel = AuthenticationRecoveryViewModel()
        let privateToken = "fixture-retained-private-intent"
        viewModel.record(
            result: .failed(.credentialSave),
            intent: .login(apiToken: privateToken)
        )

        let result = viewModel.retry(using: performer)

        #expect(result == .authenticated(accountChanged: false))
        #expect(performer.loginTokens == [privateToken])
        #expect(viewModel.presentation == nil)
        #expect(performer.clearFailureCallCount == 1)
    }

    @Test
    func test_retry_whenSignOutFailed_retriesOnlySignOutAndKeepsFailureOnRepeatedError() {
        let performer = MockAuthenticationTransactionPerformer(
            logoutResults: [.failed(.credentialDelete)]
        )
        let viewModel = AuthenticationRecoveryViewModel()
        viewModel.record(result: .failed(.accountClear), intent: .logout)

        let result = viewModel.retry(using: performer)

        #expect(result == .failed(.credentialDelete))
        #expect(performer.logoutCallCount == 1)
        #expect(performer.loginTokens.isEmpty == true)
        #expect(viewModel.presentation?.retryTitle == "Retry Sign Out")
        #expect(viewModel.presentation?.title == "Couldn’t Sign Out")
    }

    @Test
    func test_cancel_clearsPresentationSessionFailureAndRetainedIntent() {
        let performer = MockAuthenticationTransactionPerformer()
        let viewModel = AuthenticationRecoveryViewModel()
        viewModel.record(
            result: .failed(.accountClear),
            intent: .login(apiToken: "fixture-private-cancelled-intent")
        )

        viewModel.cancel(using: performer)
        let retryResult = viewModel.retry(using: performer)

        #expect(viewModel.presentation == nil)
        #expect(retryResult == nil)
        #expect(performer.loginTokens.isEmpty == true)
        #expect(performer.logoutCallCount == 0)
        #expect(performer.clearFailureCallCount == 1)
    }

    @Test
    func test_discardLoginRecoveryIfDraftChanged_preventsRetryingInvisibleIntent() {
        let performer = MockAuthenticationTransactionPerformer()
        let viewModel = AuthenticationRecoveryViewModel()
        viewModel.record(
            result: .failed(.credentialSave),
            intent: .login(apiToken: "fixture-stale-private-intent")
        )

        viewModel.discardLoginRecoveryIfDraftChanged(using: performer)
        let retryResult = viewModel.retry(using: performer)

        #expect(viewModel.presentation == nil)
        #expect(retryResult == nil)
        #expect(performer.loginTokens.isEmpty == true)
        #expect(performer.clearFailureCallCount == 1)
    }

    @Test
    func fallbackUpdateFailureDoesNotPromiseUnchangedAccountData() {
        let viewModel = AuthenticationRecoveryViewModel()
        viewModel.record(result: .failed(.credentialDelete), intent: .login(apiToken: "fixture-private-token"))
        #expect(viewModel.presentation?.message == "This iPhone couldn’t finish the credential update. Local account cleanup may already have completed.")
    }

    @Test
    func test_recordSignOutFailures_mapsEveryTypedFailureToFixedRedactedCopy() {
        let viewModel = AuthenticationRecoveryViewModel()

        for failure in AuthenticationTransactionFailure.allRecoveryTestCases {
            viewModel.record(result: .failed(failure), intent: .logout)

            let message = viewModel.presentation?.message ?? ""
            #expect(message.isEmpty == false)
            #expect(message.contains("token=") == false)
            #expect(message.contains("Bearer ") == false)
            #expect(viewModel.presentation?.retryTitle == "Retry Sign Out")
        }
    }
}

private struct TokenVerificationFixtureError: LocalizedError {
    var errorDescription: String? {
        "fixture-private-token"
    }
}

@MainActor
private final class MockAuthenticationTransactionPerformer: AuthenticationTransactionPerforming {
    func loginDisposition(for apiKey: String) -> AuthenticationLoginDisposition { .connect }

    private var loginResults: [AuthenticationTransactionResult]
    private var logoutResults: [AuthenticationTransactionResult]

    private(set) var loginTokens: [String] = []
    private(set) var logoutCallCount = 0
    private(set) var clearFailureCallCount = 0

    init(
        loginResults: [AuthenticationTransactionResult] = [],
        logoutResults: [AuthenticationTransactionResult] = []
    ) {
        self.loginResults = loginResults
        self.logoutResults = logoutResults
    }

    func login(apiKey: String) -> AuthenticationTransactionResult {
        loginTokens.append(apiKey)
        return loginResults.isEmpty ? .failed(.credentialSave) : loginResults.removeFirst()
    }

    func logout() -> AuthenticationTransactionResult {
        logoutCallCount += 1
        return logoutResults.isEmpty ? .failed(.credentialDelete) : logoutResults.removeFirst()
    }

    func clearTransactionFailure() {
        clearFailureCallCount += 1
    }
}

private extension AuthenticationTransactionFailure {
    static let allRecoveryTestCases: [AuthenticationTransactionFailure] = [
        .credentialRead,
        .accountClear,
        .credentialSave,
        .credentialDelete
    ]
}
