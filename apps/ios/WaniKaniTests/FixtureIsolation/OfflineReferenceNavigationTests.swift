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
            access: OfflineReferenceBrowserAccess(open: { reader }, validate: { _ in }, loadRecovery: { _ in recovery }),
            accountScope: { "synthetic-scope" }, accountRevision: { 0 }, navigation: fixture.navigation
        )
        await model.open()
        #expect(model.search?.query == "cliff")
        #expect(model.search?.submittedQuery == "cliff")
        #expect(model.search?.results.map(\.id) == [3])
        #expect(model.path.isEmpty)
    }
}
