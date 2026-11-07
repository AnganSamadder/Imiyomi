import Foundation
@testable import WaniKaniCore

@MainActor
final class ReminderTestFixture {
    let center = ReminderTestCenter()
    var owner = StudyReminderAccount(scope: "account-a", revision: 0, accessIdentity: "grant-a")
    var enabled = true
    var configuration = StudyReminderConfiguration.defaults
    var calendar: Calendar = {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(secondsFromGMT: 0)!
        return result
    }()
    var date = Date(timeIntervalSince1970: 1_800_000_000)
    lazy var coordinator = StudyReminderCoordinator(center: center, account: { [unowned self] in owner },
        preferences: { [unowned self] in StudyReminderPreferences(enabled: enabled, configuration: configuration) },
        now: { [unowned self] in date }, calendar: { [unowned self] in calendar })
    func input() -> StudyReminderInput {
        StudyReminderInput(lessonCount: 3, nextReviewAt: date.addingTimeInterval(3_600),
            reviewCount: 5, observedAt: date)
    }
    func request(id: String) -> StudyReminderRequest {
        StudyReminderRequest(id: id, kind: .review, date: date.addingTimeInterval(3_600), count: 42)
    }
}

@MainActor
final class ReminderTestCenter: StudyReminderCenter {
    enum Failure: Error { case injected }
    var authorization = StudyReminderPermission.allowed
    var pending: [String: StudyReminderRequest] = [:]
    var delivered: [String] = []
    var failingKind: StudyReminderRequest.Kind?
    var failBadgeClear = false
    var dropAddedRequests = false
    var badgeClearCount = 0
    var holdNextPendingRead = false
    private var heldRead: CheckedContinuation<Void, Never>?
    private var readStarted: CheckedContinuation<Void, Never>?
    var holdNextAdd = false
    private var heldAdd: CheckedContinuation<Void, Never>?
    private var addStarted: CheckedContinuation<Void, Never>?

    func permission() async -> StudyReminderPermission { authorization }
    func add(_ request: StudyReminderRequest, calendar: Calendar) async throws {
        if holdNextAdd {
            holdNextAdd = false
            await withCheckedContinuation { continuation in
                heldAdd = continuation
                addStarted?.resume()
                addStarted = nil
            }
        }
        if failingKind == request.kind { throw Failure.injected }
        if !dropAddedRequests { pending[request.id] = request }
    }
    func waitForHeldAdd() async {
        if heldAdd != nil { return }
        await withCheckedContinuation { addStarted = $0 }
    }
    func releaseAdd() { heldAdd?.resume(); heldAdd = nil }
    func pendingIdentifiers() async -> [String] {
        if holdNextPendingRead {
            holdNextPendingRead = false
            await withCheckedContinuation { continuation in
                heldRead = continuation
                readStarted?.resume()
                readStarted = nil
            }
        }
        return Array(pending.keys)
    }
    func waitForHeldRead() async {
        if heldRead != nil { return }
        await withCheckedContinuation { readStarted = $0 }
    }
    func releaseRead() { heldRead?.resume(); heldRead = nil }
    func deliveredIdentifiers() async -> [String] { delivered }
    func removePending(_ identifiers: [String]) { for id in identifiers { pending.removeValue(forKey: id) } }
    func removeDelivered(_ identifiers: [String]) { delivered.removeAll { identifiers.contains($0) } }
    func clearBadge() async throws {
        badgeClearCount += 1
        if failBadgeClear { throw Failure.injected }
    }
}
