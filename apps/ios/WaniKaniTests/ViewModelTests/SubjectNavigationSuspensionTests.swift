import Testing
@testable import WaniKani

@MainActor
struct SubjectNavigationSuspensionTests {
    @Test
    func suspensionRevokesActivationAndQueuesIntentWithoutChangingOldAccountBytes() throws {
        let store = InMemorySubjectNavigationRestorationStore()
        let codec = SubjectNavigationRestorationCodec()
        let originalState = SubjectNavigationRestorationState(root: .search(query: "old account"))
        let originalBytes = try codec.encode(originalState)
        store.save(originalBytes, accountScope: "fixture-old-account")
        let coordinator = SubjectNavigationRestorationCoordinator(store: store)
        let oldActivation = try #require(coordinator.activate(accountScope: "fixture-old-account"))
        try #require(coordinator.state == originalState)

        coordinator.suspendActiveAccount()

        #expect(coordinator.activeAccountScope == nil)
        #expect(coordinator.state == nil)
        #expect(store.load(accountScope: "fixture-old-account") == originalBytes)
        coordinator.update(
            SubjectNavigationRestorationState(root: .search(query: "late old view update")),
            activation: oldActivation
        )
        #expect(coordinator.state == nil)
        #expect(store.load(accountScope: "fixture-old-account") == originalBytes)

        let queuedIntent = SubjectNavigationIntent.search(query: "after admission")
        coordinator.receive(queuedIntent)

        #expect(coordinator.pendingIntent == queuedIntent)
        #expect(coordinator.state == nil)
        #expect(coordinator.activeAccountScope == nil)
        #expect(store.load(accountScope: "fixture-old-account") == originalBytes)
        #expect(store.load(accountScope: "fixture-new-account") == nil)

        _ = try #require(coordinator.activate(accountScope: "fixture-new-account"))

        let expected = SubjectNavigationRestorationState.coldApplying(queuedIntent)
        #expect(coordinator.state == expected)
        #expect(coordinator.pendingIntent == nil)
        #expect(coordinator.activeAccountScope == "fixture-new-account")
        #expect(store.load(accountScope: "fixture-old-account") == originalBytes)
        let admittedBytes = try #require(store.load(accountScope: "fixture-new-account"))
        #expect(codec.decode(admittedBytes) == .restored(expected))
    }

    @Test
    func firstLaunchUnboundIntentSurvivesSuspensionUntilAccountAdmission() throws {
        let store = InMemorySubjectNavigationRestorationStore()
        let coordinator = SubjectNavigationRestorationCoordinator(store: store)
        let intent = SubjectNavigationIntent.subject(
            SubjectNavigationReference(family: .kanji, identifier: .id(42))
        )
        coordinator.receive(intent)

        coordinator.suspendActiveAccount()
        coordinator.suspendActiveAccount()

        #expect(coordinator.pendingIntent == intent)
        #expect(coordinator.activeAccountScope == nil)
        #expect(coordinator.state == nil)
        #expect(store.load(accountScope: "fixture-first-account") == nil)

        _ = try #require(coordinator.activate(accountScope: "fixture-first-account"))

        let expected = SubjectNavigationRestorationState.coldApplying(intent)
        #expect(coordinator.state == expected)
        #expect(coordinator.pendingIntent == nil)
        #expect(coordinator.activeAccountScope == "fixture-first-account")
        let admittedBytes = try #require(store.load(accountScope: "fixture-first-account"))
        #expect(SubjectNavigationRestorationCodec().decode(admittedBytes) == .restored(expected))
    }
}
