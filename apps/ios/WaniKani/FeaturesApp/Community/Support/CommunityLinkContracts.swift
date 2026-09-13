import Foundation
import WaniKaniCore

struct CommunityTopicNavigationDestination: Hashable, Sendable {
    let topic: CommunityTopic
    let requestedPostNumber: Int?

    init(topic: CommunityTopic, postNumber: Int? = nil) {
        self.topic = topic
        requestedPostNumber = postNumber.flatMap { $0 > 0 ? $0 : nil }
    }

    static func == (
        lhs: CommunityTopicNavigationDestination,
        rhs: CommunityTopicNavigationDestination
    ) -> Bool {
        lhs.topic.id == rhs.topic.id
            && lhs.requestedPostNumber == rhs.requestedPostNumber
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(topic.id)
        hasher.combine(requestedPostNumber)
    }
}

/// One path type keeps topic and profile pushes compatible with a bound stack.
enum CommunityNavigationDestination: Hashable, Sendable {
    case topic(CommunityTopicNavigationDestination)
    case user(CommunityUserSearchResult)
}

enum CommunityNavigationPersistenceIssue: Equatable {
    case invalidScope
    case invalidSnapshot
    case unsupportedVersion
    case scopeMismatch
    case invalidCurrentPath
    case saveFailed
    case resetFailed

    var message: String {
        switch self {
        case .invalidScope: "Community navigation cannot be saved without an account scope."
        case .invalidSnapshot: "Saved Community navigation is unreadable. It has not been changed."
        case .unsupportedVersion: "Saved Community navigation uses a newer format. It has not been changed."
        case .scopeMismatch: "Saved Community navigation belongs to another account or fixture run. It was not opened."
        case .invalidCurrentPath: "This Community path cannot be saved. Return to an earlier topic and try again."
        case .saveFailed: "Community navigation was not saved. Your current topic is still open."
        case .resetFailed: "Saved Community navigation could not be cleared. Try again."
        }
    }

    var offersReset: Bool {
        switch self {
        case .invalidSnapshot, .unsupportedVersion, .resetFailed: true
        default: false
        }
    }
}

@MainActor
protocol CommunityNavigationStateStoreProtocol: AnyObject {
    var isDurable: Bool { get }
    func loadData() -> Data?
    /// A false result must leave the previous committed value intact.
    func saveData(_ data: Data) -> Bool
    func removeData() -> Bool
}

@MainActor
final class InMemoryCommunityNavigationStateStore: CommunityNavigationStateStoreProtocol {
    let isDurable = false
    var shouldFailSave = false
    private var data: Data?

    init(data: Data? = nil) { self.data = data }
    func loadData() -> Data? { data }
    func saveData(_ data: Data) -> Bool {
        guard !shouldFailSave else { return false }
        self.data = data
        return true
    }
    func removeData() -> Bool {
        guard !shouldFailSave else { return false }
        data = nil
        return true
    }
}

/// Acknowledges the filesystem write/atomic replacement, not an fsync or
/// power-loss guarantee. Root supplies an exact scoped URL and creates its parent
/// directory; this adapter never searches for storage or falls back elsewhere.
@MainActor
final class AtomicFileCommunityNavigationStateStore: CommunityNavigationStateStoreProtocol {
    let isDurable = true
    private let fileURL: URL
    private let manager = FileManager()

    init(fileURL: URL) { self.fileURL = fileURL }

    func loadData() -> Data? {
        do {
            switch try targetState() {
            case .missing: return nil
            case .regular: return try Data(contentsOf: fileURL)
            case .unsupported: return Data()
            }
        } catch {
            // An unreadable record must not be treated as an absent record and
            // silently replaced by a new path.
            return Data()
        }
    }

    func saveData(_ data: Data) -> Bool {
        do {
            guard try targetState() != .unsupported else { return false }
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    func removeData() -> Bool {
        do {
            switch try targetState() {
            case .missing: return true
            case .unsupported: return false
            case .regular:
                try manager.removeItem(at: fileURL)
                return true
            }
        } catch { return false }
    }

    private enum TargetState: Equatable { case missing, regular, unsupported }

    private func targetState() throws -> TargetState {
        guard fileURL.isFileURL, !fileURL.hasDirectoryPath else { return .unsupported }
        do {
            let attributes = try manager.attributesOfItem(atPath: fileURL.path)
            return attributes[.type] as? FileAttributeType == .typeRegular ? .regular : .unsupported
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            if let parent = try? manager.attributesOfItem(atPath: fileURL.deletingLastPathComponent().path),
               parent[.type] as? FileAttributeType != .typeDirectory {
                return .unsupported
            }
            return .missing
        }
    }
}

/// Persists only topic ancestry. Profile destinations remain in the live path,
/// but neither profile data nor any external presentation is part of the record.
@MainActor
final class CommunityNavigationPersistence {
    private struct Frame: Codable, Equatable {
        let topicID: Int
        let title: String
        let postNumber: Int?
        var filter: CommunityTopicPostFilter

        init(destination: CommunityTopicNavigationDestination) {
            topicID = destination.topic.id
            title = String(destination.topic.title.prefix(512))
            postNumber = destination.requestedPostNumber
            filter = .all
        }

        var isValid: Bool {
            topicID > 0 && !title.isEmpty && title.count <= 512
                && (postNumber.map { (1...1_000_000).contains($0) } ?? true)
        }

        var destination: CommunityTopicNavigationDestination {
            CommunityTopicNavigationDestination(
                topic: CommunityTopic(id: topicID, title: title, postsCount: 0),
                postNumber: postNumber
            )
        }
    }

    private struct Header: Decodable { let version: Int; let scope: String }
    private struct Snapshot: Codable { let version: Int; let scope: String; let frames: [Frame] }
    private(set) var path: [CommunityNavigationDestination] = []
    private(set) var issue: CommunityNavigationPersistenceIssue?
    var isDurable: Bool { store?.isDurable == true && scope != nil && issue != .invalidScope }
    private let store: (any CommunityNavigationStateStoreProtocol)?
    private let scope: String?
    private var frames: [Frame] = []
    private var preservesStoredRecord = false

    init(store: (any CommunityNavigationStateStoreProtocol)?, scope: String?) {
        self.store = store
        self.scope = scope
        guard store != nil else { return }
        guard let scope, !scope.isEmpty, scope.count <= 256,
              scope == scope.trimmingCharacters(in: .whitespacesAndNewlines) else {
            issue = .invalidScope
            preservesStoredRecord = true
            return
        }
        guard let data = store?.loadData() else { return }
        preservesStoredRecord = true
        guard data.count <= 131_072,
              let header = try? JSONDecoder().decode(Header.self, from: data) else {
            issue = .invalidSnapshot
            return
        }
        guard header.scope == scope else { issue = .scopeMismatch; return }
        guard header.version <= 1 else { issue = .unsupportedVersion; return }
        guard header.version == 1,
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
              snapshot.frames.count <= 32, snapshot.frames.allSatisfy(\.isValid) else {
            issue = .invalidSnapshot
            return
        }
        frames = snapshot.frames
        path = frames.map { .topic($0.destination) }
        preservesStoredRecord = false
    }

    func updatePath(_ newPath: [CommunityNavigationDestination]) {
        guard newPath != path else { return }
        let oldFrames = frames
        var keepsPrefix = true
        var updatedFrames: [Frame] = []
        for entry in newPath {
            guard case .topic(let destination) = entry else { break }
            let index = updatedFrames.count
            if keepsPrefix, oldFrames.indices.contains(index),
               oldFrames[index].destination == destination {
                updatedFrames.append(oldFrames[index])
            } else {
                keepsPrefix = false
                updatedFrames.append(Frame(destination: destination))
            }
        }
        let didChangeSnapshot = frames != updatedFrames
        path = newPath
        frames = updatedFrames
        if didChangeSnapshot || issue == .saveFailed { persist() }
    }

    func filter(for destination: CommunityTopicNavigationDestination) -> CommunityTopicPostFilter {
        frames.last(where: { $0.destination == destination })?.filter ?? .all
    }

    func setFilter(_ filter: CommunityTopicPostFilter, for destination: CommunityTopicNavigationDestination) {
        guard let index = frames.lastIndex(where: { $0.destination == destination }),
              frames[index].filter != filter else { return }
        frames[index].filter = filter
        persist()
    }

    func retrySave() { persist() }

    func resetSavedNavigation() -> Bool {
        guard issue != .invalidScope, issue != .scopeMismatch, let store else { return false }
        guard store.removeData() else { issue = .resetFailed; return false }
        path = []
        frames = []
        issue = nil
        preservesStoredRecord = false
        return true
    }

    private func persist() {
        guard !preservesStoredRecord, let store, let scope else { return }
        guard frames.count <= 32, frames.allSatisfy(\.isValid) else {
            issue = .invalidCurrentPath
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(Snapshot(version: 1, scope: scope, frames: frames)),
              data.count <= 131_072 else {
            issue = .invalidCurrentPath
            return
        }
        issue = store.saveData(data) ? nil : .saveFailed
    }
}

enum CommunityTopicNavigationAnchor {
    static let relatedTopics = "community-related-topics"

    static func post(_ postNumber: Int) -> String {
        "community-topic-post-\(postNumber)"
    }
}

struct CommunityRelatedTopicPresentation: Equatable, Sendable {
    let topic: CommunityTopic
    let categoryName: String?

    var replyCount: Int { max(topic.postsCount - 1, 0) }

    var replyLabel: String {
        replyCount == 1 ? "1 reply" : "\(replyCount) replies"
    }
}

enum CommunityRelatedTopicList {
    static let collapsedCount = 5

    static func presentations(
        topics: [CommunityTopic],
        categories: [CommunityCategory],
        isExpanded: Bool
    ) -> [CommunityRelatedTopicPresentation] {
        let namesByID = categories.reduce(into: [Int: String]()) { result, category in
            // A malformed duplicate category must not crash a read-only topic.
            if result[category.id] == nil {
                result[category.id] = category.name
            }
        }
        let visibleTopics = isExpanded ? topics : Array(topics.prefix(collapsedCount))
        return visibleTopics.map { topic in
            CommunityRelatedTopicPresentation(
                topic: topic,
                categoryName: topic.categoryID.flatMap { namesByID[$0] }
            )
        }
    }

    static func remainingCount(topics: [CommunityTopic], isExpanded: Bool) -> Int {
        isExpanded ? 0 : max(topics.count - collapsedCount, 0)
    }
}

enum CommunityPromotedCategory: String, Equatable, Sendable {
    case studyJournals
    case bookClubs

    var displayName: String {
        switch self {
        case .studyJournals: "Study Journals"
        case .bookClubs: "Book Clubs"
        }
    }
}

/// One semantic dashboard destination paired with an exact official Community route.
///
/// The semantic kind is never resolved from a category's mutable display name. The
/// canonical URL supplies server-authored route identity, which is then checked
/// against the category payload before native navigation is allowed.
struct CommunityPromotedCategoryDestination: Equatable, Sendable {
    let kind: CommunityPromotedCategory
    private let route: CommunityCategoryRouteIdentity

    init?(kind: CommunityPromotedCategory, canonicalURL: URL) {
        guard let route = CommunityCategoryRouteIdentity(canonicalURL: canonicalURL) else {
            return nil
        }
        self.kind = kind
        self.route = route
    }

    func resolve(in categories: [CommunityCategory]) -> CommunityCategory? {
        route.resolve(in: categories)
    }
}

struct CommunityNativeNavigationRequest: Equatable, Identifiable, Sendable {
    enum Destination: Equatable, Sendable {
        case forums
        case promoted(CommunityPromotedCategoryDestination)
    }

    let id: Int
    let destination: Destination
}

private struct CommunityCategoryRouteIdentity: Equatable, Sendable {
    let categoryID: Int
    let slug: String
    let parentSlug: String?

    init?(canonicalURL: URL) {
        guard let components = URLComponents(url: canonicalURL, resolvingAgainstBaseURL: false),
              components.scheme == "https",
              components.host == "community.wanikani.com",
              components.user == nil,
              components.password == nil,
              components.port == nil,
              components.query == nil,
              components.fragment == nil,
              components.percentEncodedPath.contains("%") == false else {
            return nil
        }

        let segments = components.percentEncodedPath
            .split(separator: "/")
            .map(String.init)
        guard components.percentEncodedPath == "/" + segments.joined(separator: "/"),
              segments.first == "c",
              segments.count == 3 || segments.count == 4,
              let categoryIDSegment = segments.last,
              let parsedCategoryID = Int(categoryIDSegment),
              parsedCategoryID > 0,
              String(parsedCategoryID) == categoryIDSegment else {
            return nil
        }

        let routeSlugs = Array(segments.dropFirst().dropLast())
        guard routeSlugs.allSatisfy(Self.isCanonicalSlug) else { return nil }

        categoryID = parsedCategoryID
        slug = routeSlugs.last ?? ""
        parentSlug = routeSlugs.count == 2 ? routeSlugs.first : nil
    }

    func resolve(in categories: [CommunityCategory]) -> CommunityCategory? {
        guard let category = categories.first(where: {
            $0.id == categoryID && $0.slug == slug
        }) else {
            return nil
        }

        guard let parentSlug else {
            return category.parentCategoryID == nil ? category : nil
        }
        guard let parentCategoryID = category.parentCategoryID,
              categories.contains(where: {
                  $0.id == parentCategoryID && $0.slug == parentSlug
              }) else {
            return nil
        }
        return category
    }

    private static func isCanonicalSlug(_ value: String) -> Bool {
        value == value.lowercased()
            && value.range(of: "[a-z]", options: .regularExpression) != nil
            && value.range(
                of: "^[a-z0-9]+(?:-[a-z0-9]+)*$",
                options: .regularExpression
            ) != nil
    }
}

enum CommunityLinkDestination: Equatable, Sendable {
    case communityHome
    case topic(topicID: Int, postNumber: Int?)
    case category(categoryID: Int)
    case user(username: String)
    case externalConfirmation(host: String)
    case rejected
}

enum CommunityCanonicalLinkPolicy {
    private static let scheme = "https"
    private static let host = "community.wanikani.com"

    static func topicURL(for topic: CommunityTopic) -> URL? {
        url(for: topic, postNumber: nil)
    }

    static func postURL(for topic: CommunityTopic, postNumber: Int) -> URL? {
        guard postNumber > 0 else { return nil }
        return url(for: topic, postNumber: postNumber)
    }

    static func isValidCanonicalURL(
        _ url: URL,
        kind: CommunityCanonicalLinkKind
    ) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == scheme,
              components.host == host,
              components.user == nil,
              components.password == nil,
              components.port == nil,
              components.query == nil,
              components.fragment == nil else {
            return false
        }

        let path = components.percentEncodedPath
        let segments = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard path == "/" + segments.dropFirst().joined(separator: "/"),
              segments.first == "",
              segments.dropFirst().first == "t",
              !path.contains("%") else {
            return false
        }

        let route = Array(segments.dropFirst(2))
        switch (kind, route.count) {
        case (.topic, 1):
            return isCanonicalPositiveInteger(route[0])
        case (.topic, 2):
            return isCanonicalSlug(route[0]) && isCanonicalPositiveInteger(route[1])
        case (.post, 2):
            return isCanonicalPositiveInteger(route[0])
                && isCanonicalPositiveInteger(route[1])
        case (.post, 3):
            return isCanonicalSlug(route[0])
                && isCanonicalPositiveInteger(route[1])
                && isCanonicalPositiveInteger(route[2])
        default:
            return false
        }
    }

    private static func url(for topic: CommunityTopic, postNumber: Int?) -> URL? {
        guard topic.id > 0 else { return nil }
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        let slug = normalizedSlug(topic.slug)
        let topicPath = slug.map { "/t/\($0)/\(topic.id)" } ?? "/t/\(topic.id)"
        components.path = postNumber.map { "\(topicPath)/\($0)" } ?? topicPath
        guard let url = components.url,
              isValidCanonicalURL(url, kind: postNumber == nil ? .topic : .post) else {
            return nil
        }
        return url
    }

    private static func normalizedSlug(_ slug: String?) -> String? {
        guard let slug else { return nil }
        let normalized = slug.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty,
              isCanonicalSlug(normalized) else {
            return nil
        }
        return normalized
    }

    private static func isCanonicalSlug(_ value: String) -> Bool {
        value.range(of: "[a-z]", options: .regularExpression) != nil
            && value.range(
                of: "^[a-z0-9]+(?:-[a-z0-9]+)*$",
                options: .regularExpression
            ) != nil
    }

    private static func isCanonicalPositiveInteger(_ value: String) -> Bool {
        guard let parsed = Int(value), parsed > 0 else { return false }
        return String(parsed) == value
    }
}

enum CommunityCanonicalLinkKind: String, Equatable, Sendable {
    case topic
    case post

    var title: String { rawValue.capitalized }
}

enum CommunitySystemActionPolicy: Equatable, Sendable {
    case allowed
    case fixtureBlocked

    static func resolved(
        arguments: [String],
        environment: [String: String]
    ) -> CommunitySystemActionPolicy {
        NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .allowAll
            ? .allowed
            : .fixtureBlocked
    }

    static var currentProcess: CommunitySystemActionPolicy {
        resolved(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
    }
}

enum CommunityLinkActionOutcome: Equatable, Sendable {
    case copySucceeded(kind: CommunityCanonicalLinkKind)
    case copyFailed(kind: CommunityCanonicalLinkKind)
    case shareCompleted(kind: CommunityCanonicalLinkKind)
    case shareCancelled(kind: CommunityCanonicalLinkKind)
    case shareFailed(kind: CommunityCanonicalLinkKind)
    case shareFixtureBlocked(kind: CommunityCanonicalLinkKind)
    case externalAccepted(host: String)
    case externalDeclined(host: String)
    case externalCancelled(host: String)
    case externalPolicyBlocked
    case externalFixtureBlocked(host: String)

    static func shareResult(
        kind: CommunityCanonicalLinkKind,
        completed: Bool,
        hasError: Bool
    ) -> CommunityLinkActionOutcome {
        if hasError { return .shareFailed(kind: kind) }
        return completed ? .shareCompleted(kind: kind) : .shareCancelled(kind: kind)
    }

    var message: String {
        switch self {
        case .copySucceeded(let kind):
            "\(kind.title) link copied."
        case .copyFailed(let kind):
            "Couldn’t copy \(kind.rawValue) link."
        case .shareCompleted(let kind):
            "\(kind.title) link sharing completed."
        case .shareCancelled(let kind):
            "\(kind.title) link sharing was cancelled."
        case .shareFailed(let kind):
            "Couldn’t share \(kind.rawValue) link."
        case .shareFixtureBlocked:
            "Sharing is disabled in isolated fixture mode. No system share activity was started."
        case .externalAccepted(let host):
            "The system accepted the request to open \(host)."
        case .externalDeclined(let host):
            "The system did not open \(host)."
        case .externalCancelled(let host):
            "External link cancelled. \(host) was not opened."
        case .externalPolicyBlocked:
            "This destination was blocked by the Community link policy."
        case .externalFixtureBlocked:
            "External links are disabled in isolated fixture mode. No browser request was sent."
        }
    }

    var symbolName: String {
        switch self {
        case .copySucceeded, .shareCompleted, .externalAccepted:
            "checkmark.circle.fill"
        case .shareCancelled, .externalCancelled:
            "xmark.circle"
        case .copyFailed:
            "xmark.circle.fill"
        case .shareFailed, .externalDeclined:
            "exclamationmark.triangle.fill"
        case .shareFixtureBlocked, .externalPolicyBlocked, .externalFixtureBlocked:
            "exclamationmark.shield.fill"
        }
    }

    var isFailure: Bool {
        switch self {
        case .copyFailed, .shareFailed, .shareFixtureBlocked, .externalDeclined,
             .externalPolicyBlocked, .externalFixtureBlocked:
            true
        case .copySucceeded, .shareCompleted, .shareCancelled, .externalAccepted,
             .externalCancelled:
            false
        }
    }
}

@MainActor
protocol CommunityClipboardWriting {
    func copy(_ value: String) -> Bool
}

@MainActor
enum CommunityCanonicalLinkAction {
    static func copy(
        _ url: URL,
        kind: CommunityCanonicalLinkKind,
        using clipboard: any CommunityClipboardWriting
    ) -> CommunityLinkActionOutcome {
        guard CommunityCanonicalLinkPolicy.isValidCanonicalURL(url, kind: kind) else {
            return .copyFailed(kind: kind)
        }
        return clipboard.copy(url.absoluteString)
            ? .copySucceeded(kind: kind)
            : .copyFailed(kind: kind)
    }

    static func shareRequest(
        _ url: URL,
        title: String,
        kind: CommunityCanonicalLinkKind,
        feedbackID: String
    ) -> CommunityShareRequest? {
        guard CommunityCanonicalLinkPolicy.isValidCanonicalURL(url, kind: kind) else {
            return nil
        }
        return CommunityShareRequest(
            url: url,
            title: title,
            kind: kind,
            feedbackID: feedbackID
        )
    }
}

struct CommunityLinkFeedback: Equatable, Sendable {
    let sourceID: String
    let outcome: CommunityLinkActionOutcome
    var isSimulated = false

    var message: String {
        guard isSimulated else { return outcome.message }
        switch outcome {
        case .copySucceeded(let kind):
            return "Local fixture: \(kind.title) link recorded. System clipboard unchanged."
        case .copyFailed:
            return "Local fixture: \(outcome.message) System clipboard unchanged."
        case .shareCompleted, .shareCancelled, .shareFailed:
            return "Simulated result: \(outcome.message) No system share activity was started."
        case .externalAccepted, .externalDeclined:
            return "Simulated result: \(outcome.message) No browser request was sent."
        default:
            return outcome.message
        }
    }
}

enum CommunityLinkFixturePlan: Equatable, Sendable {
    case blocked
    case interactionOutcomes
    case copyFailure
}

enum CommunityShareDisposition: Equatable {
    case system
    case simulated
    case blocked(CommunityLinkActionOutcome)
}

enum CommunityExternalDisposition: Equatable {
    case system
    case simulated(CommunityLinkActionOutcome)
    case blocked(CommunityLinkActionOutcome)
}

/// Root-selected action boundaries. Explicit fixtures remain local even if process
/// flags are absent; production system presentation still performs its own preflight.
@MainActor
final class CommunityLinkActionAdapter {
    let fixturePlan: CommunityLinkFixturePlan?
    private(set) var copiedValues: [String] = []
    private(set) var simulatedExternalRequests: [URL] = []

    private init(fixturePlan: CommunityLinkFixturePlan?) {
        self.fixturePlan = fixturePlan
    }

    static func isolatedFixture(plan: CommunityLinkFixturePlan = .blocked) -> CommunityLinkActionAdapter {
        CommunityLinkActionAdapter(fixturePlan: plan)
    }

    static func resolvedForCurrentProcess() -> CommunityLinkActionAdapter {
        CommunitySystemActionPolicy.currentProcess == .allowed
            ? CommunityLinkActionAdapter(fixturePlan: nil)
            : isolatedFixture()
    }

    var isIsolated: Bool { fixturePlan != nil || CommunitySystemActionPolicy.currentProcess != .allowed }
    var simulatesInteractionOutcomes: Bool { fixturePlan == .interactionOutcomes }

    func copy(
        _ url: URL,
        kind: CommunityCanonicalLinkKind,
        systemWriter: () -> any CommunityClipboardWriting
    ) -> CommunityLinkActionOutcome {
        guard CommunityCanonicalLinkPolicy.isValidCanonicalURL(url, kind: kind) else {
            return .copyFailed(kind: kind)
        }
        if isIsolated {
            guard fixturePlan != .copyFailure else { return .copyFailed(kind: kind) }
            copiedValues.append(url.absoluteString)
            return .copySucceeded(kind: kind)
        }
        return CommunityCanonicalLinkAction.copy(url, kind: kind, using: systemWriter())
    }

    func shareDisposition(for request: CommunityShareRequest) -> CommunityShareDisposition {
        guard CommunityCanonicalLinkPolicy.isValidCanonicalURL(request.url, kind: request.kind) else {
            return .blocked(.shareFailed(kind: request.kind))
        }
        if simulatesInteractionOutcomes { return .simulated }
        return isIsolated ? .blocked(.shareFixtureBlocked(kind: request.kind)) : .system
    }

    func externalDisposition(for confirmation: CommunityExternalLinkConfirmation) -> CommunityExternalDisposition {
        guard CommunityLinkPolicy.destination(for: confirmation.url)
            == .externalConfirmation(host: confirmation.host) else {
            return .blocked(.externalPolicyBlocked)
        }
        if simulatesInteractionOutcomes {
            simulatedExternalRequests.append(confirmation.url)
            return .simulated(.externalDeclined(host: confirmation.host))
        }
        return isIsolated ? .blocked(.externalFixtureBlocked(host: confirmation.host)) : .system
    }
}

struct CommunityLinkPresentation: Identifiable {
    enum Content {
        case share(CommunityShareRequest)
        case external(CommunityExternalLinkConfirmation)
    }

    let id = UUID()
    let content: Content

    var sourceID: String {
        switch content {
        case .share(let request): request.feedbackID
        case .external(let confirmation): confirmation.feedbackID
        }
    }

    var cancellation: CommunityLinkActionOutcome {
        switch content {
        case .share(let request): .shareCancelled(kind: request.kind)
        case .external(let confirmation): .externalCancelled(host: confirmation.host)
        }
    }
}

/// One terminal result per presentation, including interactive dismissal. A new
/// presentation gets a fresh identity even when the URL and source are unchanged.
struct CommunityLinkPresentationSession {
    private(set) var active: CommunityLinkPresentation?
    var feedback: CommunityLinkFeedback?
    private var hasFinished = false

    @discardableResult
    mutating func present(_ content: CommunityLinkPresentation.Content) -> CommunityLinkPresentation {
        let presentation = CommunityLinkPresentation(content: content)
        active = presentation
        hasFinished = false
        feedback = nil
        return presentation
    }

    @discardableResult
    mutating func finish(id: UUID, outcome: CommunityLinkActionOutcome, isSimulated: Bool) -> Bool {
        guard let active, active.id == id, !hasFinished else { return false }
        hasFinished = true
        feedback = CommunityLinkFeedback(sourceID: active.sourceID, outcome: outcome, isSimulated: isSimulated)
        return true
    }

    @discardableResult
    mutating func dismiss(id: UUID, isSimulated: Bool) -> Bool {
        guard let active, active.id == id else { return false }
        let recorded = finish(id: id, outcome: active.cancellation, isSimulated: isSimulated)
        self.active = nil
        return recorded
    }

    mutating func invalidate() {
        active = nil
        feedback = nil
        hasFinished = false
    }
}

struct CommunityShareRequest: Identifiable, Equatable, Sendable {
    let url: URL
    let title: String
    let kind: CommunityCanonicalLinkKind
    let feedbackID: String

    var id: String { "\(feedbackID)|\(url.absoluteString)" }
}

enum CommunityLinkPolicy {
    private static let communityHost = "community.wanikani.com"
    private static let officialExternalHosts: Set<String> = [
        "wanikani.com", "www.wanikani.com", "knowledge.wanikani.com",
        "tofugu.com", "www.tofugu.com"
    ]
    private static let protectedBrandFragments = ["wanikani.com", "tofugu.com"]

    static func destination(for url: URL) -> CommunityLinkDestination {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              !host.isEmpty,
              url.user == nil,
              url.password == nil,
              url.port == nil,
              !isIPLiteral(host),
              url.absoluteString.removingPercentEncoding != nil else {
            return .rejected
        }

        if host == communityHost {
            return nativeDestination(for: url)
        }

        if officialExternalHosts.contains(host) {
            return .externalConfirmation(host: host)
        }

        guard !protectedBrandFragments.contains(where: { host.contains($0) }) else {
            return .rejected
        }
        return .externalConfirmation(host: host)
    }

    private static func nativeDestination(for url: URL) -> CommunityLinkDestination {
        let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard !parts.isEmpty else { return .communityHome }

        switch parts[0] {
        case "latest", "top", "categories":
            return parts.count == 1 ? .communityHome : .rejected
        case "t":
            return topicDestination(pathParts: parts)
        case "c":
            guard let categoryID = parts.last.flatMap(Int.init), categoryID > 0 else {
                return .rejected
            }
            return .category(categoryID: categoryID)
        case "u":
            guard parts.count == 2,
                  !parts[1].isEmpty,
                  parts[1].range(
                      of: "^[A-Za-z0-9_.-]+$",
                      options: .regularExpression
                  ) != nil else {
                return .rejected
            }
            return .user(username: parts[1])
        default:
            return .rejected
        }
    }

    private static func topicDestination(pathParts: [String]) -> CommunityLinkDestination {
        guard pathParts.count >= 2 else { return .rejected }
        let topicIDIndex = Int(pathParts[1]) == nil ? 2 : 1
        guard pathParts.indices.contains(topicIDIndex),
              let topicID = Int(pathParts[topicIDIndex]),
              topicID > 0 else {
            return .rejected
        }
        let postIndex = topicIDIndex + 1
        let postNumber: Int?
        if pathParts.indices.contains(postIndex) {
            guard postIndex == pathParts.count - 1,
                  let parsedPostNumber = Int(pathParts[postIndex]),
                  parsedPostNumber > 0 else {
                return .rejected
            }
            postNumber = parsedPostNumber
        } else {
            postNumber = nil
        }
        return .topic(topicID: topicID, postNumber: postNumber)
    }

    private static func isIPLiteral(_ host: String) -> Bool {
        if host.contains(":") { return true }
        let segments = host.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 4 else { return false }
        return segments.allSatisfy { segment in
            guard let value = Int(segment) else { return false }
            return (0...255).contains(value)
        }
    }
}

struct CommunityPostLink: Identifiable, Equatable, Sendable {
    let url: URL
    let label: String
    let destination: CommunityLinkDestination

    var id: String { url.absoluteString }
}

enum CommunityPostLinkExtractor {
    static func links(from html: String) -> [CommunityPostLink] {
        CommunityPostDocumentParser.document(from: html).links
    }
}

struct CommunityExternalLinkConfirmation: Identifiable, Equatable {
    let url: URL
    let label: String
    let host: String
    let feedbackID: String

    var id: String { url.absoluteString }
}

enum CommunityExternalHandoffDecision: Equatable, Sendable {
    case allowed
    case blocked(CommunityLinkActionOutcome)
}

enum CommunityExternalHandoffPreflight {
    static func decision(
        for confirmation: CommunityExternalLinkConfirmation,
        systemActionPolicy: CommunitySystemActionPolicy
    ) -> CommunityExternalHandoffDecision {
        guard CommunityLinkPolicy.destination(for: confirmation.url)
            == .externalConfirmation(host: confirmation.host) else {
            return .blocked(.externalPolicyBlocked)
        }
        guard systemActionPolicy == .allowed else {
            return .blocked(.externalFixtureBlocked(host: confirmation.host))
        }
        return .allowed
    }
}
