import Combine
import Foundation
import WaniKaniCore

/// Owns the actual account work currently present: pending token verification, Today reads and submitted subject searches.
@MainActor
final class AccountSessionState: SessionClearing {
    private(set) var revision = 0
    weak var coordinator: AuthenticationSignInCoordinator?
    weak var today: TodayCountsModel?
    weak var search: SubjectSearchModel?

    func clearSession() throws {
        revision += 1
        today?.clearAccountState()
        search?.clearAccountState()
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
    let today: TodayCountsModel
    let search: SubjectSearchModel
    private let searchRepository: (@MainActor (String) -> any SearchRepositoryProtocol)?
    private var searchRevision: Int?
    private let summaryRepository: @MainActor (String) -> any SummaryRepositoryProtocol
    private var todayRevision: Int?
    #if DEBUG
    var todayFixture: TodayFixtureController?
    var searchFixture: SearchFixtureController?
    #endif

    init(authentication: AuthenticationManager, validator: any APITokenValidating,
         session: AccountSessionState, clock: any TodayCountsClock,
         summaryRepository: @escaping @MainActor (String) -> any SummaryRepositoryProtocol,
         searchRepository: (@MainActor (String) -> any SearchRepositoryProtocol)? = nil,
         isFixture: Bool = false) {
        self.authentication = authentication
        self.session = session
        self.isFixture = isFixture
        self.summaryRepository = summaryRepository
        self.searchRepository = searchRepository
        search = SubjectSearchModel(clock: clock)
        session.search = search
        today = TodayCountsModel(clock: clock)
        session.today = today
        coordinator = AuthenticationSignInCoordinator(
            validator: validator, transactions: authentication,
            accountRevision: { session.revision }
        )
        session.coordinator = coordinator
    }

    /// Called only when entering Today. A failed transaction may retain a token,
    /// but its cleared revision must create a new repository and fresh scope.
    func prepareToday() -> Bool {
        guard authentication.isAuthenticated, let token = authentication.apiToken,
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            today.clearAccountState()
            todayRevision = nil
            return false
        }
        if todayRevision != session.revision {
            today.bind(scopeID: UUID(), repository: summaryRepository(token))
            todayRevision = session.revision
        }
        return true
    }

    // Reappearance binds an account scope only; it never submits a query.
    func prepareSearch() -> Bool {
        guard authentication.isAuthenticated, let token = authentication.apiToken,
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let searchRepository else {
            search.clearAccountState()
            searchRevision = nil
            return false
        }
        if searchRevision != session.revision {
            search.bind(scope: UUID(), repository: searchRepository(token))
            searchRevision = session.revision
        }
        return true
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
            validator: WaniKaniAPITokenValidator(), session: session,
            clock: SystemTodayCountsClock(),
            summaryRepository: { token in
                SummaryRepository(api: WaniKaniAPI(networkClient: URLSessionNetworkClient(), apiToken: token))
            },
            searchRepository: { token in
                SubjectSearchRepository(api: WaniKaniAPI(networkClient: URLSessionNetworkClient(), apiToken: token))
            }
        )
    }
}
