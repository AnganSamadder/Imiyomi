import Combine
import Foundation
import Testing
@testable import WaniKani

@MainActor
struct OfflineReferenceNavigationTests {
    @Test
    func incomingColdSearchOwnsTheRouteOverSavedQueryRecovery() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let recovery = OfflineReferenceBrowserRecovery(query: "ground", submittedQuery: "ground", selectedSubjectID: 2)
        fixture.navigation.receive(.search(query: "cliff"))
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(
                open: { reader }, validate: { _ in }, loadRecovery: { _ in recovery }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        #expect(model.search?.query == "cliff")
        #expect(model.search?.submittedQuery == "cliff")
        #expect(model.search?.results.map(\.id) == [3])
        #expect(model.path.isEmpty)
    }
    @Test(.timeLimit(.minutes(1)))
    func incomingSearchAndSubjectUpdateAnAlreadyOpenBrowser() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { reader }, validate: { _ in }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        model.search?.updateQuery("ground")
        await model.submit()
        await model.select(id: 2)
        let events = AsyncStream<OfflineReferenceBrowserModel.State>.makeStream()
        let subscription = model.$state.dropFirst().sink { events.continuation.yield($0) }
        defer { subscription.cancel(); events.continuation.finish() }
        fixture.navigation.receive(.search(query: "cliff"))
        for await state in events.stream where state == .ready { break }
        try await waitForResults(in: model)
        #expect(model.search?.query == "cliff")
        #expect(model.search?.results.map(\.id) == [3])
        #expect(model.path.isEmpty)
        let paths = AsyncStream<[Int]>.makeStream()
        let pathSubscription = model.$path.dropFirst().sink { paths.continuation.yield($0) }
        defer { pathSubscription.cancel(); paths.continuation.finish() }
        fixture.navigation.receive(.subject(SubjectNavigationReference(family: .radical, identifier: .id(3))))
        for await path in paths.stream where path == [3] { break }
        #expect(model.path == [3])
        #expect(model.search?.submittedQuery == "cliff")
        model.path = []
        model.pathDidChange()
        #expect(fixture.navigation.state?.presentedSubject == nil)
    }

    @Test
    func mismatchedSubjectFamilyCannotOpenADifferentSavedType() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        fixture.navigation.receive(.subject(SubjectNavigationReference(family: .kanji, identifier: .id(2))))
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { reader }, validate: { _ in }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        #expect(model.path.isEmpty)
        #expect(model.navigationMessage != nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func subjectLinkPreservesTheUnsubmittedSearchDraft() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(open: { reader }, validate: { _ in }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        model.search?.updateQuery("ground")
        await model.submit()
        model.search?.updateQuery("cliff draft")
        let paths = AsyncStream<[Int]>.makeStream()
        let subscription = model.$path.dropFirst().sink { paths.continuation.yield($0) }
        defer { subscription.cancel(); paths.continuation.finish() }
        fixture.navigation.receive(.subject(SubjectNavigationReference(family: .radical, identifier: .id(3))))
        for await path in paths.stream where path == [3] { break }
        #expect(model.search?.query == "cliff draft")
        #expect(model.search?.submittedQuery == "ground")
        #expect(model.path == [3])
    }

    @Test
    func idleBrowserDoesNotReplayALinkAlreadyConsumedByANewerOnlineSearch() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        let recovery = OfflineReferenceBrowserRecovery(
            query: "ground", submittedQuery: "ground", selectedSubjectID: nil)
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(
                open: { reader }, validate: { _ in }, loadRecovery: { _ in recovery }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        let activation = try #require(fixture.navigation.activate(accountScope: "synthetic-scope"))
        fixture.navigation.receive(.search(query: "cliff"))
        fixture.navigation.update(SubjectNavigationRestorationState(root: .search(query: "ground")),
            activation: activation)
        await model.open()
        #expect(model.search?.query == "ground")
        #expect(model.search?.results.map(\.id) == [2])
    }

    @Test
    func successfulReconnectStopsCollectingRoutesHandledOnline() async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        var recovery = OfflineReferenceBrowserRecovery(
            query: "ground", submittedQuery: "ground", selectedSubjectID: nil)
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(
                open: { reader }, validate: { _ in }, loadRecovery: { _ in recovery }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        model.leaveCachedMode()
        fixture.navigation.receive(.search(query: "cliff"))
        recovery = OfflineReferenceBrowserRecovery(
            query: "cliff draft", submittedQuery: "cliff", selectedSubjectID: nil)
        await model.open()
        #expect(model.search?.query == "cliff draft")
        #expect(model.search?.submittedQuery == "cliff")
        #expect(model.search?.results.map(\.id) == [3])
    }

    @Test(arguments: [false, true])
    func syncTransitionRetainsAnUnconsumedLinkUntilCacheOrOnlineTakesOwnership(succeeds: Bool) async throws {
        let fixture = try BrowserFixture()
        defer { fixture.dispose() }
        let reader = try await fixture.publish()
        var recovery = OfflineReferenceBrowserRecovery(
            query: "ground", submittedQuery: "ground", selectedSubjectID: nil)
        let model = OfflineReferenceBrowserModel(
            access: OfflineReferenceBrowserAccess(
                open: { reader }, validate: { _ in }, loadRecovery: { _ in recovery }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        model.leaveCachedMode()
        model.prepareForBootstrap()
        fixture.navigation.receive(.search(query: "cliff"))
        if succeeds {
            model.leaveCachedMode()
            recovery = OfflineReferenceBrowserRecovery(
                query: "cliff draft", submittedQuery: "cliff", selectedSubjectID: nil)
        }
        await model.open()
        #expect(model.search?.query == (succeeds ? "cliff draft" : "cliff"))
        #expect(model.search?.submittedQuery == "cliff")
        #expect(model.search?.results.map(\.id) == [3])
    }

    private func waitForResults(in model: OfflineReferenceBrowserModel) async throws {
        let search = try #require(model.search)
        let events = AsyncStream<SubjectSearchViewModel.State>.makeStream()
        let subscription = search.$state.sink { events.continuation.yield($0) }
        defer { subscription.cancel(); events.continuation.finish() }
        for await state in events.stream {
            if state == .loaded || state == .empty { break }
            if case .failed = state { break }
        }
        #expect(search.state == .loaded)
    }

}
