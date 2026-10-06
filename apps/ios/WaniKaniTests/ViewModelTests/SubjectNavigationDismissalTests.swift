import Testing
@testable import WaniKani

@MainActor
struct SubjectNavigationDismissalTests {
    @Test("Dismissal clears only its current account route and rejects delayed or revoked requests")
    func explicitDismissalSurvivesReconstructionWithoutClearingNewerNavigation() throws {
        let store = InMemorySubjectNavigationRestorationStore()
        let codec = SubjectNavigationRestorationCodec()
        let accountA = "fixture-dismissal-account-a"
        let accountB = "fixture-dismissal-account-b"
        let otherDetail = SubjectNavigationRestorationState(
            root: .search(query: "other account draft"),
            presentedSubject: SubjectNavigationReference(family: .kanji, identifier: .id(42))
        )
        let otherBytes = try codec.encode(otherDetail)
        store.save(otherBytes, accountScope: accountB)
        let coordinator = SubjectNavigationRestorationCoordinator(store: store)
        let activation = try #require(coordinator.activate(accountScope: accountA))
        let search = SubjectNavigationRestorationState(root: .search(query: "room"))
        coordinator.receive(.search(query: "room"))
        let delayed = try #require(coordinator.makeDismissalRequest(
            expectedState: search, activation: activation
        ))
        let changedDraft = SubjectNavigationRestorationState(root: .search(query: "roof"))
        coordinator.update(changedDraft, activation: activation)
        #expect(coordinator.dismissPresentation(delayed) == false)
        #expect(coordinator.state == changedDraft)
        coordinator.update(search, activation: activation)

        // An explicit reopen has new intent even when its query compares equal.
        coordinator.receive(.search(query: "room"))
        let reopenedBytes = try #require(store.load(accountScope: accountA))
        #expect(coordinator.dismissPresentation(delayed) == false)
        #expect(coordinator.state == search)
        #expect(store.load(accountScope: accountA) == reopenedBytes)
        let current = try #require(coordinator.makeDismissalRequest(
            expectedState: search, activation: activation
        ))
        coordinator.update(search, activation: activation)
        #expect(coordinator.dismissPresentation(current))
        #expect(coordinator.state == nil)
        #expect(coordinator.activeAccountScope == accountA)
        #expect(store.load(accountScope: accountA) == nil)
        #expect(store.load(accountScope: accountB) == otherBytes)

        let restored = SubjectNavigationRestorationCoordinator(store: store)
        let restoredActivation = try #require(restored.activate(accountScope: accountA))
        #expect(restored.state == nil)
        restored.receive(.search(query: "room"))
        #expect(restored.state == search)
        let beforeSuspension = try #require(restored.makeDismissalRequest(
            expectedState: search, activation: restoredActivation
        ))
        let beforeSuspensionBytes = try #require(store.load(accountScope: accountA))
        restored.suspendActiveAccount()
        let readmitted = try #require(restored.activate(accountScope: accountA))
        #expect(restored.dismissPresentation(beforeSuspension) == false)
        #expect(restored.makeDismissalRequest(expectedState: search, activation: restoredActivation) == nil)
        #expect(restored.state == search)
        #expect(store.load(accountScope: accountA) == beforeSuspensionBytes)
        let fresh = try #require(restored.makeDismissalRequest(
            expectedState: search, activation: readmitted
        ))
        #expect(restored.dismissPresentation(fresh))
        #expect(restored.dismissPresentation(fresh) == false)
        #expect(store.load(accountScope: accountA) == nil)
        #expect(store.load(accountScope: accountB) == otherBytes)
        #expect(restored.activeAccountScope == accountA)
    }
}
