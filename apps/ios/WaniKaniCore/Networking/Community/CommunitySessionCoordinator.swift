import Foundation

/// Non-secret, server-verified authority. Scope permission does not override a
/// topic/post's own capabilities, which must still gate each mutation.
public struct CommunityVerifiedSession: Equatable, Sendable {
    public let userID: Int
    public let scopes: Set<String>

    public init(userID: Int, scopes: Set<String>) {
        self.userID = userID
        self.scopes = scopes
    }

    public var permitsNativeWrites: Bool {
        userID > 0 && scopes.isSuperset(of: ["read", "write"])
    }
}

/// Adapter must verify the current key and server authority, not infer scopes
/// from the requested authorization URL or a nonempty local credential.
public protocol CommunitySessionVerification: Sendable {
    func verify(credential: String) async throws -> CommunityVerifiedSession
}

/// The adapter performs RSA payload decryption with the private key belonging
/// to this one authorization attempt. It must not log ciphertext or plaintext.
public protocol CommunityAuthorizationPayloadDecrypting: Sendable {
    func decrypt(_ encryptedPayload: Data) throws -> Data
}

/// Explicit server revocation boundary; no default live implementation exists.
public protocol CommunitySessionRevoking: Sendable {
    func revoke(credential: String) async throws
}

/// Sanitized outcomes only: underlying transport/crypto errors can contain URLs
/// or credentials and must never become UI state or diagnostics.
public enum CommunitySessionFailure: Error, Equatable, Sendable {
    case busy, invalidConfiguration, invalidCallback, invalidPayload
    case verificationFailed, permissionDenied, persistenceFailed
    case revocationUnconfirmed, cleanupFailed
}

/// Fail-closed authorization lifecycle. Every dependency is required, so fixture
/// construction cannot fall through to Keychain, production clients or globals.
/// Pending challenges live only in memory; relaunch never resumes an old grant.
/// Protocol reference (reviewed 2026-10-06):
/// https://meta.discourse.org/t/user-api-keys-specification/48536
/// This helper is not an account-transition or durable revocation journal. The
/// root must bind its lifetime/store to one account generation and retain failed
/// account-cleanup gates across relaunch before enabling production actions.
public actor CommunitySessionCoordinator {
    public enum State: Equatable, Sendable {
        case unchecked, signedOut, awaitingAuthorization, verifying, saving, cancelling
        case authorized(CommunityVerifiedSession)
        case clearing, revoking, revoked
        case failed(CommunitySessionFailure)
    }

    public enum SignOutOutcome: Equatable, Sendable {
        case signedOut, cleanupFailed
    }

    private struct Challenge: Sendable {
        let callbackURL: URL
        let nonce: String
        let decryptor: any CommunityAuthorizationPayloadDecrypting
    }

    private struct Payload: Decodable {
        let key: String
        let nonce: String
        let api: Int
    }

    public private(set) var state: State = .unchecked
    private let store: any CommunityAuthSessionStore
    private let verifier: any CommunitySessionVerification
    private let revoker: any CommunitySessionRevoking
    private var challenge: Challenge?
    private var busy = false
    private var cancelled = false
    private var signOutInProgress = false
    private var operationDrainWaiter: CheckedContinuation<Void, Never>?
    private var signOutWaiters: [CheckedContinuation<SignOutOutcome, Never>] = []
    private var clearCompletedDuringDrain: SignOutOutcome?
    // A failed cleanup or uncertain server revocation cannot be bypassed by
    // restoring the same still-present credential. Explicit local clear recovers.
    private var requiresClear = false

    public init(
        store: any CommunityAuthSessionStore,
        verifier: any CommunitySessionVerification,
        revoker: any CommunitySessionRevoking
    ) {
        self.store = store
        self.verifier = verifier
        self.revoker = revoker
    }

    /// Builds an official-host request without opening a browser or making a
    /// request. The composition owner must supply a site-approved callback,
    /// cryptographically random nonce and a matching ephemeral RSA key pair.
    public func beginAuthorization(
        callbackURL: URL,
        clientID: String,
        publicKeyPEM: String,
        nonce: String,
        decryptor: any CommunityAuthorizationPayloadDecrypting
    ) throws -> URL {
        guard !busy, !signOutInProgress, challenge == nil, !requiresClear,
              state == .signedOut || state == .revoked else { throw CommunitySessionFailure.busy }
        guard let callback = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              callback.scheme != nil, callback.host != nil,
              callback.user == nil, callback.password == nil, callback.port == nil,
              callback.query == nil, callback.fragment == nil,
              !clientID.isEmpty, !publicKeyPEM.isEmpty, nonce.utf8.count >= 32 else {
            throw CommunitySessionFailure.invalidConfiguration
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "community.wanikani.com"
        components.path = "/user-api-key/new"
        components.queryItems = [
            URLQueryItem(name: "auth_redirect", value: callbackURL.absoluteString),
            URLQueryItem(name: "application_name", value: "WaniKani iOS"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "public_key", value: publicKeyPEM),
            URLQueryItem(name: "nonce", value: nonce),
            URLQueryItem(name: "scopes", value: "read,write"),
            URLQueryItem(name: "padding", value: "oaep")
        ]
        guard let url = components.url else { throw CommunitySessionFailure.invalidConfiguration }
        challenge = Challenge(callbackURL: callbackURL, nonce: nonce, decryptor: decryptor)
        cancelled = false
        state = .awaitingAuthorization
        return url
    }

    /// Consumes a callback once, verifies its server authority, then persists.
    /// A callback from a cancelled attempt cannot establish a new session.
    public func completeAuthorization(callbackURL: URL) async {
        guard !busy, !signOutInProgress, let pending = challenge else { return }
        challenge = nil
        busy = true
        defer { finishOperation() }
        state = .verifying
        do {
            let credential = try credential(from: callbackURL, challenge: pending)
            let verified: CommunityVerifiedSession
            do { verified = try await verifier.verify(credential: credential) }
            catch { throw CommunitySessionFailure.verificationFailed }
            guard !cancelled, !Task.isCancelled else { state = cancelledState; return }
            guard verified.permitsNativeWrites else { throw CommunitySessionFailure.permissionDenied }
            state = .saving
            do { _ = try await store.saveAuthToken(credential) }
            catch {
                requiresClear = true
                throw CommunitySessionFailure.persistenceFailed
            }
            if signOutInProgress {
                state = .clearing
            } else if cancelled || Task.isCancelled {
                await clearAfterCancellation()
            } else {
                state = .authorized(verified)
            }
        } catch {
            if signOutInProgress {
                state = .clearing
            } else if requiresClear {
                state = .failed(.persistenceFailed)
            } else {
                state = cancelled ? .signedOut : .failed((error as? CommunitySessionFailure) ?? .invalidPayload)
            }
        }
    }

    /// Cancels only authorization work. A pending secure save must drain and be
    /// removed before another operation can start; cancellation never revokes a
    /// live key or erases an unrelated previously stored credential.
    public func cancelAuthorization() {
        guard !signOutInProgress else { return }
        if challenge != nil {
            challenge = nil
            state = .signedOut
        } else if busy && (state == .verifying || state == .saving) {
            cancelled = true
            state = .cancelling
        }
    }

    /// A stored credential is not authority until the server verifies it again.
    public func restore() async {
        guard !busy, !signOutInProgress, challenge == nil, !requiresClear else { return }
        busy = true
        cancelled = false
        defer { finishOperation() }
        state = .verifying
        do {
            let credential: String?
            do { credential = try await store.currentAuthToken() }
            catch { throw CommunitySessionFailure.persistenceFailed }
            guard !cancelled, !Task.isCancelled else { state = cancelledState; return }
            guard let credential, !credential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                state = .signedOut
                return
            }
            let verified: CommunityVerifiedSession
            do { verified = try await verifier.verify(credential: credential) }
            catch { throw CommunitySessionFailure.verificationFailed }
            guard !cancelled, !Task.isCancelled else { state = cancelledState; return }
            state = verified.permitsNativeWrites ? .authorized(verified) : .failed(.permissionDenied)
        } catch {
            state = cancelled ? cancelledState : .failed((error as? CommunitySessionFailure) ?? .verificationFailed)
        }
    }

    /// Invalidates pending authority immediately, drains any in-flight work,
    /// then clears locally. Concurrent callers join the same removal outcome.
    /// Task cancellation does not abandon this security-sensitive cleanup.
    @discardableResult
    public func signOutOnDevice() async -> SignOutOutcome {
        if signOutInProgress {
            return await withCheckedContinuation { signOutWaiters.append($0) }
        }
        signOutInProgress = true
        cancelled = true
        challenge = nil
        state = .clearing
        if busy {
            await withCheckedContinuation { operationDrainWaiter = $0 }
        }
        busy = true
        let outcome: SignOutOutcome
        if let completed = clearCompletedDuringDrain {
            outcome = completed
        } else {
            outcome = await removeLocalCredential()
        }
        clearCompletedDuringDrain = nil
        state = outcome == .signedOut ? .signedOut : .failed(.cleanupFailed)
        signOutInProgress = false
        finishOperation()
        let waiters = signOutWaiters
        signOutWaiters.removeAll()
        for waiter in waiters { waiter.resume(returning: outcome) }
        return outcome
    }

    /// Call only after a separate explicit user confirmation. Failure does not
    /// claim server revocation and cannot automatically redispatch the mutation.
    public func revokeConfirmedSession() async {
        guard !busy, !signOutInProgress, challenge == nil, case .authorized = state else { return }
        busy = true
        state = .revoking
        defer { finishOperation() }
        do {
            guard let credential = try await store.currentAuthToken() else {
                state = cancelledState
                return
            }
            guard !signOutInProgress else { state = .clearing; return }
            try await revoker.revoke(credential: credential)
        } catch {
            requiresClear = true
            state = signOutInProgress ? .clearing : .failed(.revocationUnconfirmed)
            return
        }
        guard !signOutInProgress else { state = .clearing; return }
        let outcome = await removeLocalCredential()
        state = signOutInProgress ? .clearing : (outcome == .signedOut ? .revoked : .failed(.cleanupFailed))
    }

    private func clearAfterCancellation() async {
        let outcome = await removeLocalCredential()
        state = signOutInProgress ? .clearing : (outcome == .signedOut ? .signedOut : .failed(.cleanupFailed))
    }

    private var cancelledState: State { signOutInProgress ? .clearing : .signedOut }

    private func finishOperation() {
        busy = false
        operationDrainWaiter?.resume()
        operationDrainWaiter = nil
    }

    private func removeLocalCredential() async -> SignOutOutcome {
        let outcome: SignOutOutcome
        do {
            _ = try await store.deleteAuthToken()
            requiresClear = false
            outcome = .signedOut
        } catch {
            requiresClear = true
            outcome = .cleanupFailed
        }
        if signOutInProgress { clearCompletedDuringDrain = outcome }
        return outcome
    }

    private func credential(from url: URL, challenge: Challenge) throws -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.fragment == nil,
              let items = components.queryItems, items.count == 1,
              items[0].name == "payload", let value = items[0].value,
              value.utf8.count <= 16_384,
              let encrypted = Data(base64Encoded: value
                .replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: "\n", with: "")) else {
            throw CommunitySessionFailure.invalidCallback
        }
        components.query = nil
        guard components.url == challenge.callbackURL else { throw CommunitySessionFailure.invalidCallback }
        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: challenge.decryptor.decrypt(encrypted))
        } catch { throw CommunitySessionFailure.invalidPayload }
        guard payload.nonce == challenge.nonce, payload.api > 0,
              !payload.key.isEmpty,
              payload.key == payload.key.trimmingCharacters(in: .whitespacesAndNewlines) else {
            throw CommunitySessionFailure.invalidPayload
        }
        return payload.key
    }
}
