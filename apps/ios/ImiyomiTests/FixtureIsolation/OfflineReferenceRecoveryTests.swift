import Foundation
import Testing
@testable import WaniKani

@MainActor
struct OfflineReferenceRecoveryTests {
    @Test
    func literalVersionOneOnlineQueryImportsBeforeAndAfterAnOlderOfflineOwner() throws {
        let suite = "OfflineRecovery-v1-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let json = #"{"version":1,"query":"room draft","submittedQuery":"room","failure":"#
            + #"{"rateLimited":{"retryAfter":60}},"retryAt":1000}"#
        let bytes = Data(json.utf8)
        defaults.set(bytes, forKey: "online.A")
        let store = OfflineReferenceRecoveryStore(defaults: defaults, key: "offline.A", registry: "queries",
            priorQueryKey: "online.A")
        #expect(store.load()?.query == "room draft")
        #expect(store.load()?.submittedQuery == "room")
        let stale = OfflineReferenceBrowserRecovery(query: "ground", submittedQuery: "ground", selectedSubjectID: 2,
            onlineQueryAtSave: OfflineReferenceQueryOwner(query: "older", submittedQuery: "older"))
        defaults.set(try JSONEncoder().encode(stale), forKey: "offline.A")
        #expect(store.load()?.query == "room draft")
        #expect(store.load()?.submittedQuery == "room")
        #expect(defaults.data(forKey: "online.A") == bytes, "Import must not rewrite the online cooldown.")
    }

    @Test
    func offlineDraftIsSeparateFromOnlineCooldownAndOtherAccounts() throws {
        let suite = "OfflineRecovery-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let online = SubjectSearchRecoverySnapshot(
            query: "room", submittedQuery: "room",
            failure: .rateLimited(retryAfter: 60), retryAt: Date().addingTimeInterval(60))
        let original = try JSONEncoder().encode(online)
        defaults.set(original, forKey: "online.A")
        let store = OfflineReferenceRecoveryStore(
            defaults: defaults, key: "offline.A", registry: "queries",
            priorQueryKey: "online.A")
        #expect(store.load()?.query == "room")
        let local = OfflineReferenceBrowserRecovery(
            query: "ground", submittedQuery: "ground", selectedSubjectID: 2,
            onlineQueryAtSave: OfflineReferenceQueryOwner(query: "room", submittedQuery: "room"))
        #expect(store.save(local))
        #expect(store.load() == local)
        #expect(defaults.data(forKey: "online.A") == original)
        #expect(defaults.stringArray(forKey: "queries") == ["offline.A"])
        #expect(OfflineReferenceRecoveryStore(defaults: defaults, key: "offline.B", registry: "queries").load() == nil)
    }

    @Test
    func newerOnlineDraftWinsWithoutChangingItsCooldownAndExplicitClearStaysEmpty() throws {
        let suite = "OfflineRecovery-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let old = SubjectSearchRecoverySnapshot(query: "room", submittedQuery: "room", failure: nil, retryAt: nil)
        defaults.set(try JSONEncoder().encode(old), forKey: "online.A")
        let store = OfflineReferenceRecoveryStore(
            defaults: defaults, key: "offline.A", registry: "queries",
            priorQueryKey: "online.A")
        #expect(
            store.save(OfflineReferenceBrowserRecovery(query: "ground", submittedQuery: "ground", selectedSubjectID: 2))
        )
        let current = SubjectSearchRecoverySnapshot(
            query: "mountain draft", submittedQuery: "room",
            failure: .rateLimited(retryAfter: 60), retryAt: Date().addingTimeInterval(60))
        let bytes = try JSONEncoder().encode(current)
        defaults.set(bytes, forKey: "online.A")
        #expect(store.load()?.query == "mountain draft")
        #expect(store.load()?.submittedQuery == "room")
        #expect(defaults.data(forKey: "online.A") == bytes)
        defaults.removeObject(forKey: "online.A")
        #expect(store.load()?.query == "")
        #expect(store.load()?.submittedQuery == "")
    }

    @Test
    func unknownAndCorruptRecoveryCannotBeRewrittenByAQuerySave() throws {
        let suite = "OfflineRecovery-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let future = Data("{\"version\":99,\"query\":\"future\",\"submittedQuery\":\"future\"}".utf8)
        let values: [Any] = [future, Data([0, 255]), "unreadable raw value", Data(repeating: 32, count: 40_000)]
        for raw in values {
            defaults.set(raw, forKey: "offline.A")
            let store = OfflineReferenceRecoveryStore(defaults: defaults, key: "offline.A", registry: "queries")
            #expect(store.load() == nil)
            #expect(
                !store.save(
                    OfflineReferenceBrowserRecovery(query: "new", submittedQuery: "new", selectedSubjectID: nil)))
            if let bytes = raw as? Data {
                #expect(defaults.data(forKey: "offline.A") == bytes)
            } else {
                #expect(defaults.string(forKey: "offline.A") == raw as? String)
            }
            #expect(defaults.object(forKey: "queries") == nil)
        }
    }

}
