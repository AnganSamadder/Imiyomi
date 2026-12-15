import Combine
import Foundation
import WaniKaniCore

/// Composition seam for the verified session lifecycle. The root retains one
/// coordinator per account generation and injects browser/crypto adapters. This
/// model never reads a credential or constructs production dependencies.
@MainActor
final class CommunityAuthorizationSessionViewModel: ObservableObject {
    @Published private(set) var state: CommunitySessionCoordinator.State = .unchecked
    private let coordinator: CommunitySessionCoordinator

    init(coordinator: CommunitySessionCoordinator) {
        self.coordinator = coordinator
    }

    /// Presentation only. Mutation dispatch must recheck the root's current
    /// generation and coordinator authority, not retain this UI snapshot.
    var permitsNativeWrites: Bool {
        guard case .authorized(let session) = state else { return false }
        return session.permitsNativeWrites
    }

    func restore() async {
        state = .verifying
        await coordinator.restore()
        state = await coordinator.state
    }

    func beginAuthorization(
        callbackURL: URL,
        clientID: String,
        publicKeyPEM: String,
        nonce: String,
        decryptor: any CommunityAuthorizationPayloadDecrypting
    ) async throws -> URL {
        let url = try await coordinator.beginAuthorization(
            callbackURL: callbackURL,
            clientID: clientID,
            publicKeyPEM: publicKeyPEM,
            nonce: nonce,
            decryptor: decryptor
        )
        state = await coordinator.state
        return url
    }

    func receiveAuthorizationCallback(_ url: URL) async {
        state = .verifying
        await coordinator.completeAuthorization(callbackURL: url)
        state = await coordinator.state
    }

    func cancelAuthorization() async {
        await coordinator.cancelAuthorization()
        state = await coordinator.state
    }

    @discardableResult
    func signOutOnDevice() async -> CommunitySessionCoordinator.SignOutOutcome {
        state = .clearing
        let outcome = await coordinator.signOutOnDevice()
        state = await coordinator.state
        return outcome
    }

    /// UI must require a distinct explicit confirmation before calling this.
    func revokeConfirmedSession() async {
        state = .revoking
        await coordinator.revokeConfirmedSession()
        state = await coordinator.state
    }
}
