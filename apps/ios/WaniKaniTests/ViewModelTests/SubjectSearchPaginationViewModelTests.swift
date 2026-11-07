import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct SubjectSearchPaginationViewModelTests {
    @Test
    func forwardBackwardAndReconstructionKeepOnlyCurrentWindow() async throws {
        let repository = PagingSearchProbe()
        let model = SubjectSearchViewModel(repository: repository)
        await model.searchImmediately(query: "Fixture")
        #expect(model.results.count == 100)
        #expect(model.totalResultCount == 620)
        for _ in 0..<5 { await model.loadNextPage() }
        #expect(model.pageInfo?.offset == 500)
        #expect(model.results.first?.id == 9_180)
        #expect(model.resultLimitSummary == "Showing 501–600 of 620 results.")
        await model.loadPreviousPage()
        #expect(model.pageInfo?.offset == 400)
        await model.loadNextPage()
        let recovery = try #require(model.recoverySnapshot)
        let restored = SubjectSearchViewModel(repository: PagingSearchProbe(), recoverySnapshot: recovery)
        await restored.resumeRecoveredSearchIfNeeded()
        #expect(restored.pageInfo?.offset == 0)
        #expect(restored.results.count == 100)
        #expect(restored.submittedQuery == "Fixture")
    }

    @Test(arguments: ["query", "filter", "locale"])
    func draftOrLocaleChangeRetiresHeldPageEvenWhenChangedBack(_ input: String) async throws {
        let repository = PagingSearchProbe()
        let locale = PagingLocale()
        let model = SubjectSearchViewModel(repository: repository, localeProvider: { locale.value })
        await model.searchImmediately(query: "Fixture")
        let initial = model.results
        await repository.holdNextPage()
        let task = Task { await model.loadNextPage() }
        try await repository.waitUntilHeld()
        switch input {
        case "query": model.updateQuery("other"); model.updateQuery("Fixture")
        case "filter": model.updateFilter(SubjectSearchFilter(type: .kanji)); model.updateFilter(.all)
        default:
            locale.value = Locale(identifier: "tr_TR"); model.refreshPageAvailability()
            locale.value = Locale(identifier: "en_US")
        }
        await repository.release()
        await task.value
        #expect(model.results == initial)
        #expect(model.pageInfo?.offset == 0)
        #expect(!model.canGoToNextPage)
        #expect(model.pageNotice != nil)
        await model.submitCurrentQuery()
        #expect(model.canGoToNextPage)
    }

    @Test
    func localFailureRetriesExactPageWithoutDiscardingWindow() async {
        let repository = PagingSearchProbe()
        let model = SubjectSearchViewModel(repository: repository)
        await model.searchImmediately(query: "Fixture")
        let initial = model.results
        await repository.failNextPage(.serverError(statusCode: 503))
        await model.loadNextPage()
        #expect(model.state == .loaded)
        #expect(model.results == initial)
        #expect(model.canRetryPage)
        await model.retryPage()
        #expect(model.pageInfo?.offset == 100)
        #expect(model.pageFailure == nil)
    }

    @Test
    func pageRateLimitSurvivesDraftEditsAndRelaunch() async throws {
        let repository = PagingSearchProbe()
        let delay = PagingRetryDelay()
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let model = SubjectSearchViewModel(repository: repository, retryDelay: delay,
            dateProvider: PagingDate(value: now))
        await model.searchImmediately(query: "Fixture")
        await repository.failNextPage(.rateLimited(retryAfter: 60))
        await model.loadNextPage()
        #expect(model.state == .loaded)
        #expect(!model.isRetryAvailable)
        model.updateQuery("other")
        let saved = try #require(model.recoverySnapshot)
        #expect(saved.failure == .rateLimited(retryAfter: 60))
        #expect(saved.retryAt == now.addingTimeInterval(60))
        let restored = SubjectSearchViewModel(repository: PagingSearchProbe(), retryDelay: delay,
            dateProvider: PagingDate(value: now.addingTimeInterval(10)), recoverySnapshot: saved)
        #expect(restored.state == .failed(.rateLimited(retryAfter: 50)))
        #expect(!restored.isRetryAvailable)
        #expect(restored.pageInfo == nil)
        await delay.release()
    }

    @Test
    func changedContentRetiresPagingAndKeepsDisplayedWindow() async {
        let repository = PagingSearchProbe()
        let model = SubjectSearchViewModel(repository: repository)
        await model.searchImmediately(query: "Fixture")
        let initial = model.results
        await repository.removeLastSubject()
        await model.loadNextPage()
        #expect(model.results == initial)
        #expect(model.pageNotice != nil)
        #expect(!model.canGoToNextPage)
        await model.submitCurrentQuery()
        #expect(model.totalResultCount == 619)
        #expect(model.canGoToNextPage)
    }
}

@MainActor private final class PagingLocale { var value = Locale(identifier: "en_US") }
private struct PagingDate: SubjectSearchDateProviding {
    let value: Date
    func currentDate() -> Date { value }
}
private actor PagingRetryDelay: SubjectSearchRetryDelaying {
    private var released = false
    private var waits: [CheckedContinuation<Void, Never>] = []
    func wait(seconds: Int) async throws {
        if released { return }
        await withCheckedContinuation { waits.append($0) }
    }
    func release() { released = true; waits.forEach { $0.resume() }; waits.removeAll() }
}
private actor PagingSearchProbe: SearchRepositoryProtocol {
    private let paginator = SubjectSearchPaginator()
    private var subjects = HermeticHighWorkloadSubjectCatalog.subjects
        + HermeticHighWorkloadSubjectCatalog.lessonSubjects + HermeticHighWorkloadSubjectCatalog.referenceSubjects
    private var failure: NetworkError?
    private var shouldHold = false
    private var held: CheckedContinuation<Void, Never>?
    func searchSubjects(query: String) async throws -> [SubjectSnapshot] { subjects }
    func searchSubjectPage(query: String, filter: SubjectSearchFilter, locale: Locale,
                           after cursor: SubjectSearchCursor?) async throws -> SubjectSearchResults {
        if cursor != nil, let failure { self.failure = nil; throw failure }
        let projection = try SubjectSearchProjection(subjects: subjects)
        let result = try await paginator.page(in: projection, query: query,
            filter: filter, locale: locale, after: cursor)
        if cursor != nil, shouldHold {
            shouldHold = false
            await withCheckedContinuation { held = $0 }
        }
        return result // Deliberately noncooperative after the held read.
    }
    func holdNextPage() { shouldHold = true }
    func failNextPage(_ error: NetworkError) { failure = error }
    func removeLastSubject() { subjects.removeLast() }
    func waitUntilHeld() async throws {
        for _ in 0..<1_000 {
            if held != nil { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw URLError(.timedOut)
    }
    func release() { held?.resume(); held = nil }
}
