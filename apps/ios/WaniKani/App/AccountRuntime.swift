import Combine
import Foundation
import WaniKaniCore

/// Owns the actual account work currently present: pending token verification.
@MainActor
final class AccountSessionState: SessionClearing {
    private(set) var revision = 0
    weak var coordinator: AuthenticationSignInCoordinator?

    func clearSession() throws {
        revision += 1
        coordinator?.accountDidChange()
    }
}

/// Retained by the app across Account navigation, including the server retry gate.
@MainActor
final class AccountRuntime: ObservableObject {
    let authentication: AuthenticationManager
    let coordinator: AuthenticationSignInCoordinator
    let session: AccountSessionState
    let isFixture: Bool

    init(authentication: AuthenticationManager, validator: any APITokenValidating,
         session: AccountSessionState, isFixture: Bool = false) {
        self.authentication = authentication
        self.session = session
        self.isFixture = isFixture
        coordinator = AuthenticationSignInCoordinator(
            validator: validator, transactions: authentication,
            accountRevision: { session.revision }
        )
        session.coordinator = coordinator
    }

    static func make() -> AccountRuntime {
        let process = ProcessInfo.processInfo
        let fixtureRequested = HermeticFixtureProcessBoundary.isFixtureMode(
            arguments: process.arguments, environment: process.environment
        )
        if fixtureRequested {
            #if DEBUG
            ProductionDependencyConstructionAudit.activateFixtureBoundaryIfNeeded(
                arguments: process.arguments, environment: process.environment
            )
            HermeticFixtureProcessBoundary.installRawTransportTrapIfNeeded(
                arguments: process.arguments, environment: process.environment
            )
            return fixture(arguments: process.arguments, environment: process.environment)
            #else
            fatalError("Hermetic fixture execution is unavailable in a Release build.")
            #endif
        }
        ProductionDependencyConstructionAudit.preconditionProductionMode(.rootRuntime)
        let session = AccountSessionState()
        return AccountRuntime(
            authentication: AuthenticationManager(keychain: KeychainWrapper(), sessionManager: session),
            validator: WaniKaniAPITokenValidator(), session: session
        )
    }
}
