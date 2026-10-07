import Testing
@testable import WaniKani
import WaniKaniCore

@MainActor
struct CommunityAuthorizationSessionViewModelTests {
    @Test func restoreAndLocalSignOutExposeOnlyVerifiedAuthority() async {
        let store = CommunityFixtureAuthSessionRecorder(token: "synthetic-credential")
        let model = CommunityAuthorizationSessionViewModel(coordinator: CommunitySessionCoordinator(
            store: store,
            verifier: ViewModelSessionVerifier(scopes: ["read", "write"]),
            revoker: UnexpectedRevocation()
        ))
        #expect(model.state == .unchecked)
        #expect(model.permitsNativeWrites == false)
        await model.restore()
        #expect(model.permitsNativeWrites)
        let outcome = await model.signOutOnDevice()
        #expect(outcome == .signedOut)
        #expect(model.state == .signedOut)
        #expect(model.permitsNativeWrites == false)
        #expect(await store.recordedOperations() == [.load, .delete])
    }

    @Test func insufficientServerPermissionNeverEnablesNativeWrites() async {
        let model = CommunityAuthorizationSessionViewModel(coordinator: CommunitySessionCoordinator(
            store: CommunityFixtureAuthSessionRecorder(token: "synthetic-credential"),
            verifier: ViewModelSessionVerifier(scopes: ["read"]),
            revoker: UnexpectedRevocation()
        ))
        await model.restore()
        #expect(model.state == .failed(.permissionDenied))
        #expect(model.permitsNativeWrites == false)
    }
}

private struct ViewModelSessionVerifier: CommunitySessionVerification {
    let scopes: Set<String>
    func verify(credential: String) async throws -> CommunityVerifiedSession {
        .init(userID: 7, scopes: scopes)
    }
}

private struct UnexpectedRevocation: CommunitySessionRevoking {
    func revoke(credential: String) async throws {
        Issue.record("Local sign out must not dispatch server revocation")
        throw CommunitySessionFailure.revocationUnconfirmed
    }
}
