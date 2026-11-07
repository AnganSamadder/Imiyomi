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
        await model.submit()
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

}
