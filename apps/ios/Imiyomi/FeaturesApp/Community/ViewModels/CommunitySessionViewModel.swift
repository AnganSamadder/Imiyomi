import Combine
import Foundation
import WaniKaniCore

enum CommunityAuthorizationScope: String, CaseIterable, Equatable, Sendable {
    case read
    case write

    var explanation: String {
        switch self {
        case .read:
            "Read your Community identity and permission state."
        case .write:
            "Send only the replies, reactions, bookmarks, topics, or edits you explicitly approve."
        }
    }
}

struct CommunityAuthorizationBoundaryIntent: Equatable, Sendable {
    let officialHost: String
    let requestedScopes: [CommunityAuthorizationScope]

    static let minimumNativeParity = CommunityAuthorizationBoundaryIntent(
        officialHost: "community.wanikani.com",
        requestedScopes: [.read, .write]
    )
}

struct CommunityRevocationBoundaryIntent: Equatable, Sendable {
    let officialHost: String
    let endpointPath: String
    let method: String

    static let revokeEverywhere = CommunityRevocationBoundaryIntent(
        officialHost: "community.wanikani.com",
        endpointPath: "/user-api-key/revoke",
        method: "POST"
    )
}

enum CommunitySessionInvalidationReason: Equatable, Sendable {
    case expired
    case revoked
    case permissionDenied
}

/// Controls local review presentation only; never establishes server authority.
enum CommunitySessionBoundaryAvailability: Equatable, Sendable {
    case unavailable
    case fixtureReviewOnly
}

@MainActor
final class CommunitySessionViewModel: ObservableObject {
    enum ClearOperation: Equatable {
        case localSignOut
        case accountData
    }

    enum State: Equatable {
        case idle
        case checking
        case signedOut
        case authorizationPending
        case authorizationUnavailable
        case revocationUnavailable
        case credentialStored
        case expired
        case revoked
        case permissionDenied
        case clearing
        case secureLoadFailed
        case secureClearFailed
    }

    @Published private(set) var state: State = .idle
    private(set) var clearOperation: ClearOperation?
    private var activeLoadIdentity: UUID?
    private var activeClearIdentity: UUID?
    private var stateBeforeBoundary: State?

    private let sessionStore: any CommunityAuthSessionStore
    let boundaryAvailability: CommunitySessionBoundaryAvailability

    init(
        sessionStore: any CommunityAuthSessionStore,
        boundaryAvailability: CommunitySessionBoundaryAvailability = .unavailable
    ) {
        self.sessionStore = sessionStore
        self.boundaryAvailability = boundaryAvailability
    }

    func load() async {
        guard activeLoadIdentity == nil,
              activeClearIdentity == nil,
              state != .checking,
              state != .clearing else { return }
        let loadIdentity = UUID()
        stateBeforeBoundary = nil
        activeLoadIdentity = loadIdentity
        state = .checking
        do {
            let token = try await sessionStore.currentAuthToken()
            guard activeLoadIdentity == loadIdentity else { return }
            activeLoadIdentity = nil
            let hasUsableCredential = token?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty == false
            state = hasUsableCredential ? .credentialStored : .signedOut
        } catch {
            guard activeLoadIdentity == loadIdentity else { return }
            activeLoadIdentity = nil
            state = .secureLoadFailed
        }
    }

    @discardableResult
    func prepareAuthorizationBoundary() -> CommunityAuthorizationBoundaryIntent? {
        guard canPrepareBoundary else { return nil }
        if state == .authorizationPending {
            return boundaryAvailability == .fixtureReviewOnly ? .minimumNativeParity : nil
        }
        guard isStableBoundaryState else { return nil }
        stateBeforeBoundary = state
        if boundaryAvailability == .fixtureReviewOnly {
            state = .authorizationPending
            return .minimumNativeParity
        }
        state = .authorizationUnavailable
        return nil
    }

    @discardableResult
    func prepareRevocationBoundary() -> CommunityRevocationBoundaryIntent? {
        guard canPrepareBoundary, isStableBoundaryState else { return nil }
        if boundaryAvailability == .fixtureReviewOnly {
            return state == .credentialStored ? .revokeEverywhere : nil
        }
        stateBeforeBoundary = state
        state = .revocationUnavailable
        return nil
    }

    func cancelAuthorizationBoundary() {
        guard state == .authorizationPending || state == .authorizationUnavailable else { return }
        restoreBoundaryState()
    }

    func dismissUnavailableBoundary() {
        guard state == .authorizationUnavailable || state == .revocationUnavailable else { return }
        restoreBoundaryState()
    }

    private var canPrepareBoundary: Bool {
        activeLoadIdentity == nil && activeClearIdentity == nil && clearOperation == nil
    }

    private var isStableBoundaryState: Bool {
        switch state {
        case .idle, .signedOut, .credentialStored, .expired, .revoked, .permissionDenied: true
        default: false
        }
    }

    private func restoreBoundaryState() {
        guard let previous = stateBeforeBoundary else { return }
        stateBeforeBoundary = nil
        state = previous
    }

    func markSessionInvalid(_ reason: CommunitySessionInvalidationReason) {
        guard activeLoadIdentity == nil, activeClearIdentity == nil else { return }
        stateBeforeBoundary = nil
        switch reason {
        case .expired:
            state = .expired
        case .revoked:
            state = .revoked
        case .permissionDenied:
            state = .permissionDenied
        }
    }

    func signOutOnDevice() async {
        await performClear(.localSignOut)
    }

    func clearAccountData() async {
        await performClear(.accountData)
    }

    func retrySecureClear() async {
        guard state == .secureClearFailed, let clearOperation else { return }
        await performClear(clearOperation)
    }

    private func performClear(_ operation: ClearOperation) async {
        guard activeLoadIdentity == nil,
              activeClearIdentity == nil,
              state != .checking,
              state != .clearing else { return }
        let clearIdentity = UUID()
        stateBeforeBoundary = nil
        activeClearIdentity = clearIdentity
        clearOperation = operation
        state = .clearing
        do {
            switch operation {
            case .localSignOut:
                _ = try await sessionStore.deleteAuthToken()
            case .accountData:
                _ = try await sessionStore.clearAccountData()
            }
            guard activeClearIdentity == clearIdentity else { return }
            activeClearIdentity = nil
            clearOperation = nil
            state = .signedOut
        } catch {
            guard activeClearIdentity == clearIdentity else { return }
            activeClearIdentity = nil
            state = .secureClearFailed
        }
    }
}
