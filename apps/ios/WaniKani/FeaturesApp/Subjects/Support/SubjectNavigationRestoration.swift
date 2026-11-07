import Combine
import Foundation

enum SubjectNavigationFamily: String, CaseIterable, Codable, Sendable {
    case radical
    case kanji
    case vocabulary
}

enum SubjectNavigationIdentifier: Equatable, Codable, Sendable {
    case id(Int)
    case slug(String)
}

struct SubjectNavigationReference: Equatable, Codable, Sendable {
    let family: SubjectNavigationFamily
    let identifier: SubjectNavigationIdentifier

    fileprivate var isValid: Bool {
        switch identifier {
        case .id(let id):
            id > 0
        case .slug(let slug):
            SubjectNavigationValidation.isSafeText(slug, allowsEmpty: false)
        }
    }
}

struct SubjectCatalogNavigationSelection: Equatable, Codable, Sendable {
    let family: SubjectNavigationFamily?
    let level: Int?

    init(family: SubjectNavigationFamily? = nil, level: Int? = nil) {
        self.family = family
        self.level = level
    }
}

enum SubjectNavigationIntent: Equatable, Codable, Sendable {
    case catalog(selection: SubjectCatalogNavigationSelection)
    case search(query: String)
    case subject(SubjectNavigationReference)

    fileprivate var isValid: Bool {
        switch self {
        case .catalog(let selection):
            selection.level.map { (1...60).contains($0) } ?? true
        case .search(let query):
            SubjectNavigationValidation.isSafeText(query, allowsEmpty: true)
        case .subject(let reference):
            reference.isValid
        }
    }
}

enum SubjectNavigationRoot: Equatable, Codable, Sendable {
    case catalog(selection: SubjectCatalogNavigationSelection)
    case search(query: String)

    fileprivate var isValid: Bool {
        switch self {
        case .catalog(let selection):
            selection.level.map { (1...60).contains($0) } ?? true
        case .search(let query):
            SubjectNavigationValidation.isSafeText(query, allowsEmpty: true)
        }
    }
}

struct SubjectNavigationRestorationState: Equatable, Codable, Sendable {
    let root: SubjectNavigationRoot
    let presentedSubject: SubjectNavigationReference?

    init(
        root: SubjectNavigationRoot,
        presentedSubject: SubjectNavigationReference? = nil
    ) {
        self.root = root
        self.presentedSubject = presentedSubject
    }

    static func coldApplying(_ intent: SubjectNavigationIntent) -> Self {
        Self(root: .catalog(selection: SubjectCatalogNavigationSelection()))
            .applying(intent)
    }

    func applying(_ intent: SubjectNavigationIntent) -> Self {
        guard intent.isValid else { return self }
        switch intent {
        case .catalog(let selection):
            return Self(root: .catalog(selection: selection))
        case .search(let query):
            return Self(root: .search(query: query))
        case .subject(let reference):
            return Self(root: root, presentedSubject: reference)
        }
    }

    fileprivate var isValid: Bool {
        root.isValid && (presentedSubject?.isValid ?? true)
    }
}

struct SubjectNavigationURLParser {
    func parse(_ url: URL) -> SubjectNavigationIntent? {
        guard url.user == nil, url.password == nil,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.fragment == nil,
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              let pathSegments = decodedPathSegments(components) else {
            return nil
        }

        switch scheme {
        case "wanikani":
            guard components.port == nil else { return nil }
            return parseNative(host: host, pathSegments: pathSegments, components: components)
        case "https":
            guard components.port == nil || components.port == 443,
                  host == "wanikani.com" || host == "www.wanikani.com" else {
                return nil
            }
            return parseOfficial(pathSegments: pathSegments, components: components)
        default:
            return nil
        }
    }

    private func parseNative(
        host: String,
        pathSegments: [String],
        components: URLComponents
    ) -> SubjectNavigationIntent? {
        switch host {
        case "subject":
            guard components.queryItems?.isEmpty != false,
                  pathSegments.count == 2,
                  let family = SubjectNavigationFamily(rawValue: pathSegments[0]),
                  let id = Int(pathSegments[1]), id > 0 else {
                return nil
            }
            return .subject(SubjectNavigationReference(family: family, identifier: .id(id)))
        case "search":
            guard pathSegments.isEmpty,
                  let query = searchQuery(in: components, allowsButton: false) else {
                return nil
            }
            return .search(query: query)
        case "subjects":
            guard pathSegments.isEmpty,
                  let selection = nativeCatalogSelection(in: components) else {
                return nil
            }
            return .catalog(selection: selection)
        default:
            return nil
        }
    }

    private func parseOfficial(
        pathSegments: [String],
        components: URLComponents
    ) -> SubjectNavigationIntent? {
        guard let first = pathSegments.first else { return nil }

        if first == "search", pathSegments.count == 1,
           let query = searchQuery(in: components, allowsButton: true) {
            return .search(query: query)
        }

        if first == "subjects", pathSegments.count == 1,
           components.queryItems?.isEmpty != false {
            return .catalog(selection: SubjectCatalogNavigationSelection())
        }

        guard let family = officialFamily(for: first) else { return nil }
        if pathSegments.count == 2, components.queryItems?.isEmpty != false {
            let reference = SubjectNavigationReference(
                family: family,
                identifier: .slug(pathSegments[1])
            )
            return reference.isValid ? .subject(reference) : nil
        }

        guard pathSegments.count == 1 else { return nil }
        if family == .radical, components.queryItems?.isEmpty != false {
            return .catalog(selection: SubjectCatalogNavigationSelection(family: family))
        }
        guard hasSingleSupportedDifficulty(in: components) else {
            return nil
        }
        return .catalog(selection: SubjectCatalogNavigationSelection(family: family))
    }

    private func officialFamily(for path: String) -> SubjectNavigationFamily? {
        switch path {
        case "radicals": .radical
        case "kanji": .kanji
        case "vocabulary": .vocabulary
        default: nil
        }
    }

    private func decodedPathSegments(_ components: URLComponents) -> [String]? {
        let encodedPath = components.percentEncodedPath
        guard encodedPath.isEmpty || encodedPath.hasPrefix("/") else { return nil }
        guard !encodedPath.isEmpty else { return [] }
        guard encodedPath != "/" else { return [] }

        let pathWithoutLeadingSlash = encodedPath.dropFirst()
        let encodedSegments = pathWithoutLeadingSlash.split(
            separator: "/",
            omittingEmptySubsequences: false
        )
        guard !encodedSegments.contains(where: { $0.isEmpty }) else { return nil }

        var decoded: [String] = []
        for encodedSegment in encodedSegments {
            guard let segment = String(encodedSegment).removingPercentEncoding,
                  SubjectNavigationValidation.isSafeText(segment, allowsEmpty: false),
                  !segment.contains("/") else {
                return nil
            }
            decoded.append(segment)
        }
        return decoded
    }

    private func searchQuery(in components: URLComponents, allowsButton: Bool) -> String? {
        let items = components.queryItems ?? []
        let allowedNames: Set<String> = allowsButton ? ["query", "button"] : ["query"]
        guard items.allSatisfy({ allowedNames.contains($0.name) }) else { return nil }

        let queryItems = items.filter { $0.name == "query" }
        guard queryItems.count <= 1 else { return nil }
        if allowsButton {
            let buttonItems = items.filter { $0.name == "button" }
            guard buttonItems.count <= 1,
                  buttonItems.allSatisfy({ $0.value == nil || $0.value == "" }) else {
                return nil
            }
        }

        let query = queryItems.first?.value ?? ""
        return SubjectNavigationValidation.isSafeText(query, allowsEmpty: true) ? query : nil
    }

    private func nativeCatalogSelection(
        in components: URLComponents
    ) -> SubjectCatalogNavigationSelection? {
        let items = components.queryItems ?? []
        guard items.allSatisfy({ $0.name == "type" || $0.name == "level" }) else {
            return nil
        }

        let typeItems = items.filter { $0.name == "type" }
        let levelItems = items.filter { $0.name == "level" }
        guard typeItems.count <= 1, levelItems.count <= 1 else { return nil }

        let family: SubjectNavigationFamily?
        switch typeItems.first?.value {
        case nil, "", "all":
            family = nil
        case let rawValue?:
            guard let parsedFamily = SubjectNavigationFamily(rawValue: rawValue) else { return nil }
            family = parsedFamily
        }

        let level: Int?
        if let rawLevel = levelItems.first?.value {
            guard let parsedLevel = Int(rawLevel), (1...60).contains(parsedLevel) else { return nil }
            level = parsedLevel
        } else {
            level = nil
        }
        return SubjectCatalogNavigationSelection(family: family, level: level)
    }

    private func hasSingleSupportedDifficulty(in components: URLComponents) -> Bool {
        let items = components.queryItems ?? []
        guard items.count == 1, items[0].name == "difficulty",
              let value = items[0].value else {
            return false
        }
        return ["pleasant", "painful", "death", "hell", "paradise", "reality"].contains(value)
    }
}

struct SubjectNavigationActivityParser {
    static let activityType = "com.angansamadder.wanikani.subject-navigation"
    static let universalLinkActivityType = "NSUserActivityTypeBrowsingWeb"
    static let payloadKey = "subjectNavigationPayload"
    static let currentVersion = 1
    static let maximumPayloadByteCount = 16_384

    private struct Payload: Codable {
        let version: Int
        let intent: SubjectNavigationIntent
    }

    private let urlParser = SubjectNavigationURLParser()

    func userInfo(for intent: SubjectNavigationIntent) throws -> [AnyHashable: Any] {
        guard intent.isValid else { throw SubjectNavigationContractError.invalidPayload }
        let payload = Payload(version: Self.currentVersion, intent: intent)
        let data = try JSONEncoder().encode(payload)
        guard data.count <= Self.maximumPayloadByteCount else {
            throw SubjectNavigationContractError.invalidPayload
        }
        return [Self.payloadKey: data]
    }

    func parse(
        activityType: String,
        webpageURL: URL?,
        userInfo: [AnyHashable: Any]
    ) -> SubjectNavigationIntent? {
        if activityType == Self.activityType {
            guard let data = userInfo[Self.payloadKey] as? Data,
                  data.count <= Self.maximumPayloadByteCount,
                  let payload = try? JSONDecoder().decode(Payload.self, from: data),
                  payload.version == Self.currentVersion,
                  payload.intent.isValid else {
                return nil
            }
            return payload.intent
        }

        guard activityType == Self.universalLinkActivityType,
              let webpageURL,
              webpageURL.scheme?.lowercased() == "https" else {
            return nil
        }
        return urlParser.parse(webpageURL)
    }
}

enum SubjectNavigationRestorationDecodeResult: Equatable {
    case restored(SubjectNavigationRestorationState)
    case unsupportedFutureVersion(Int)
    case invalid
}

struct SubjectNavigationCandidate: Equatable, Sendable {
    let id: Int
    let family: SubjectNavigationFamily
    let slug: String

    init?(id: Int, object: String, slug: String) {
        guard id > 0,
              SubjectNavigationValidation.isSafeText(slug, allowsEmpty: false),
              let family = Self.family(for: object) else {
            return nil
        }
        self.id = id
        self.family = family
        self.slug = slug.precomposedStringWithCanonicalMapping
    }

    private static func family(for object: String) -> SubjectNavigationFamily? {
        switch object {
        case "radical": .radical
        case "kanji": .kanji
        case "vocabulary", "kana_vocabulary": .vocabulary
        default: nil
        }
    }
}

struct SubjectNavigationProjection: Equatable, Sendable {
    let root: SubjectNavigationRoot
    let presentedSubjectID: Int?
    let unresolvedSubject: SubjectNavigationReference?
}

struct SubjectNavigationProjectionTicket: Equatable, Sendable {
    fileprivate let generation: Int
    fileprivate let state: SubjectNavigationRestorationState
}

@MainActor
final class SubjectNavigationProjectionOwner: ObservableObject {
    private var generation = 0
    private var activeGeneration: Int?

    var hasActiveProjection: Bool {
        activeGeneration != nil
    }

    func begin(_ state: SubjectNavigationRestorationState) -> SubjectNavigationProjectionTicket {
        generation += 1
        activeGeneration = generation
        return SubjectNavigationProjectionTicket(generation: generation, state: state)
    }

    func isCurrent(
        _ ticket: SubjectNavigationProjectionTicket,
        coordinatorState: SubjectNavigationRestorationState?
    ) -> Bool {
        ticket.generation == generation && ticket.state == coordinatorState
    }

    func finish(_ ticket: SubjectNavigationProjectionTicket) {
        guard activeGeneration == ticket.generation else { return }
        activeGeneration = nil
    }
}

struct SubjectNavigationReferenceResolver {
    func resolve(
        _ reference: SubjectNavigationReference,
        among candidates: [SubjectNavigationCandidate]
    ) -> Int? {
        guard reference.isValid else { return nil }
        let matches = candidates.filter { candidate in
            guard candidate.family == reference.family else { return false }
            switch reference.identifier {
            case .id(let id):
                return candidate.id == id
            case .slug(let slug):
                return candidate.slug == slug.precomposedStringWithCanonicalMapping
            }
        }
        guard matches.count == 1 else { return nil }
        return matches[0].id
    }

    func project(
        _ state: SubjectNavigationRestorationState,
        among candidates: [SubjectNavigationCandidate]
    ) -> SubjectNavigationProjection {
        guard let reference = state.presentedSubject else {
            return SubjectNavigationProjection(
                root: state.root,
                presentedSubjectID: nil,
                unresolvedSubject: nil
            )
        }
        guard let subjectID = resolve(reference, among: candidates) else {
            return SubjectNavigationProjection(
                root: state.root,
                presentedSubjectID: nil,
                unresolvedSubject: reference
            )
        }
        return SubjectNavigationProjection(
            root: state.root,
            presentedSubjectID: subjectID,
            unresolvedSubject: nil
        )
    }
}

struct SubjectNavigationActivation: Equatable, Sendable {
    fileprivate let accountScope: String
    fileprivate let generation: UInt64
}

struct SubjectNavigationDismissalRequest: Equatable, Sendable {
    fileprivate let activation: SubjectNavigationActivation
    fileprivate let expectedState: SubjectNavigationRestorationState
    fileprivate let intentRevision: UInt64
}

struct SubjectNavigationRestorationCodec {
    static let currentVersion = 1
    static let maximumSnapshotByteCount = 65_536

    private struct Snapshot: Codable {
        let version: Int
        let state: SubjectNavigationRestorationState
    }

    private struct VersionHeader: Decodable {
        let version: Int
    }

    func encode(_ state: SubjectNavigationRestorationState) throws -> Data {
        guard state.isValid else { throw SubjectNavigationContractError.invalidPayload }
        let data = try JSONEncoder().encode(
            Snapshot(version: Self.currentVersion, state: state)
        )
        guard data.count <= Self.maximumSnapshotByteCount else {
            throw SubjectNavigationContractError.invalidPayload
        }
        return data
    }

    func decode(_ data: Data) -> SubjectNavigationRestorationDecodeResult {
        guard data.count <= Self.maximumSnapshotByteCount,
              let header = try? JSONDecoder().decode(VersionHeader.self, from: data) else {
            return .invalid
        }
        if header.version > Self.currentVersion {
            return .unsupportedFutureVersion(header.version)
        }
        guard header.version == Self.currentVersion,
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
              snapshot.state.isValid else {
            return .invalid
        }
        return .restored(snapshot.state)
    }
}

@MainActor
protocol SubjectNavigationRestorationStore: AnyObject {
    func load(accountScope: String) -> Data?
    func save(_ data: Data, accountScope: String)
    func clear(accountScope: String)
}

@MainActor
final class InMemorySubjectNavigationRestorationStore: SubjectNavigationRestorationStore {
    private var dataByAccountScope: [String: Data] = [:]

    func load(accountScope: String) -> Data? {
        dataByAccountScope[accountScope]
    }

    func save(_ data: Data, accountScope: String) {
        dataByAccountScope[accountScope] = data
    }

    func clear(accountScope: String) {
        dataByAccountScope[accountScope] = nil
    }

    func storedData(accountScope: String) -> Data? {
        dataByAccountScope[accountScope]
    }
}

@MainActor
final class SubjectNavigationRestorationCoordinator: ObservableObject {
    @Published private(set) var state: SubjectNavigationRestorationState?
    /// Explicit incoming routes only; browser-authored restoration updates do not emit.
    @Published private(set) var receivedIntentRevision: UInt64 = 0
    private(set) var lastReceivedIntent: SubjectNavigationIntent?
    private(set) var pendingIntent: SubjectNavigationIntent?
    private(set) var activeAccountScope: String?

    private let store: SubjectNavigationRestorationStore
    private let codec: SubjectNavigationRestorationCodec
    private var activationGeneration: UInt64 = 0
    private var intentRevision: UInt64 = 0
    private var preservesUnsupportedFutureSnapshot = false
    private var pendingIntentAccountScope: String?

    init(
        store: SubjectNavigationRestorationStore,
        codec: SubjectNavigationRestorationCodec = SubjectNavigationRestorationCodec()
    ) {
        self.store = store
        self.codec = codec
    }

    @discardableResult
    func activate(accountScope: String) -> SubjectNavigationActivation? {
        let trimmedScope = accountScope.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accountScope.isEmpty, accountScope == trimmedScope else { return nil }

        if activeAccountScope != accountScope {
            if let pendingIntentAccountScope,
               pendingIntentAccountScope != accountScope {
                pendingIntent = nil
                self.pendingIntentAccountScope = nil
            }
            activationGeneration &+= 1
            activeAccountScope = accountScope
            preservesUnsupportedFutureSnapshot = false
            if let persisted = store.load(accountScope: accountScope) {
                switch codec.decode(persisted) {
                case .restored(let restoredState):
                    state = restoredState
                case .unsupportedFutureVersion:
                    state = nil
                    preservesUnsupportedFutureSnapshot = true
                case .invalid:
                    state = nil
                    store.clear(accountScope: accountScope)
                }
            } else {
                state = nil
            }
        }

        if let pendingIntent, !preservesUnsupportedFutureSnapshot {
            self.pendingIntent = nil
            pendingIntentAccountScope = nil
            apply(pendingIntent)
        }
        return SubjectNavigationActivation(
            accountScope: accountScope,
            generation: activationGeneration
        )
    }

    func receive(_ intent: SubjectNavigationIntent) {
        guard intent.isValid else { return }
        guard activeAccountScope != nil, !preservesUnsupportedFutureSnapshot else {
            pendingIntent = intent
            pendingIntentAccountScope = activeAccountScope
            return
        }
        apply(intent)
    }

    func update(
        _ state: SubjectNavigationRestorationState,
        activation: SubjectNavigationActivation
    ) {
        guard state.isValid,
              !preservesUnsupportedFutureSnapshot,
              activation.accountScope == activeAccountScope,
              activation.generation == activationGeneration else {
            return
        }
        self.state = state
        persist()
    }

    /// Capture at the transition to dismissal, not when the sheet first opens.
    func makeDismissalRequest(
        expectedState: SubjectNavigationRestorationState,
        activation: SubjectNavigationActivation
    ) -> SubjectNavigationDismissalRequest? {
        guard !preservesUnsupportedFutureSnapshot,
              state == expectedState,
              activation.accountScope == activeAccountScope,
              activation.generation == activationGeneration else { return nil }
        return SubjectNavigationDismissalRequest(
            activation: activation,
            expectedState: expectedState,
            intentRevision: intentRevision
        )
    }

    /// Dismiss only this route; account admission and independent drafts survive.
    @discardableResult
    func dismissPresentation(_ request: SubjectNavigationDismissalRequest) -> Bool {
        guard !preservesUnsupportedFutureSnapshot,
              request.activation.accountScope == activeAccountScope,
              request.activation.generation == activationGeneration,
              request.intentRevision == intentRevision,
              request.expectedState == state else { return false }
        store.clear(accountScope: request.activation.accountScope)
        state = nil
        intentRevision &+= 1
        return true
    }

    func clearActiveAccount() {
        if let activeAccountScope {
            store.clear(accountScope: activeAccountScope)
        }
        activeAccountScope = nil
        lastReceivedIntent = nil
        activationGeneration &+= 1
        preservesUnsupportedFutureSnapshot = false
        state = nil
        pendingIntent = nil
        pendingIntentAccountScope = nil
    }

    /// Revokes in-memory navigation without touching unverified account storage.
    /// An unbound first-launch intent remains queued for successful admission.
    func suspendActiveAccount() {
        guard activeAccountScope != nil else { return }
        activeAccountScope = nil
        lastReceivedIntent = nil
        activationGeneration &+= 1
        preservesUnsupportedFutureSnapshot = false
        state = nil
        pendingIntent = nil
        pendingIntentAccountScope = nil
    }

    private func apply(_ intent: SubjectNavigationIntent) {
        // Equal queries can represent distinct explicit openings. A delayed
        // dismissal from the previous opening must not clear the new route.
        intentRevision &+= 1
        let nextState = state?.applying(intent)
            ?? SubjectNavigationRestorationState.coldApplying(intent)
        state = nextState
        persist()
        lastReceivedIntent = intent
        receivedIntentRevision &+= 1
    }

    private func persist() {
        guard let activeAccountScope, let state,
              let data = try? codec.encode(state) else {
            return
        }
        store.save(data, accountScope: activeAccountScope)
    }
}

private enum SubjectNavigationContractError: Error {
    case invalidPayload
}

private enum SubjectNavigationValidation {
    private static let maximumTextUTF8ByteCount = 4_096

    static func isSafeText(_ value: String, allowsEmpty: Bool) -> Bool {
        (allowsEmpty || !value.isEmpty)
            && value.utf8.count <= maximumTextUTF8ByteCount
            && value.rangeOfCharacter(from: .controlCharacters) == nil
    }
}
