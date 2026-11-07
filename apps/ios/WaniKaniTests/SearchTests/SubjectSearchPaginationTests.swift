import Foundation
import Testing
@testable import WaniKaniCore

struct SubjectSearchPaginationTests {
    private let locale = Locale(identifier: "en_US")

    private func projection(stage: Int = 2, subjects: [SubjectSnapshot]? = nil,
                            updatedAt: Date = .distantPast, generation: UUID? = nil) throws -> SubjectSearchProjection {
        try SubjectSearchProjection(subjects: subjects ?? (1...620).map { SubjectSearchTestData.snapshot($0) },
            assignments: [.init(id: 1, subjectID: 1, subjectType: .kanji, srsStage: stage,
                availableAt: nil, unlockedAt: .distantPast, startedAt: .distantPast,
                passedAt: nil, burnedAt: nil, hidden: false)],
            catalogVersions: [.init(id: 1, updatedAt: updatedAt)], sourceGeneration: generation)
    }

    @Test
    func legacyFallbackStripsPageMetadataAndRejectsCursorBeforeReading() async throws {
        let paginator = SubjectSearchPaginator()
        let first = try await paginator.page(in: projection(), query: "room", locale: locale)
        let next = try #require(first.pageInfo?.next)
        let repository = LegacyPageProbe(first)
        let legacy = try await repository.searchSubjectPage(query: "room", locale: locale)
        #expect(legacy.subjects == first.subjects && legacy.pageInfo == nil && legacy.totalCount == 620)
        await #expect(throws: SubjectSearchPageError.continuationUnavailable) {
            try await repository.searchSubjectPage(query: "room", locale: locale, after: next)
        }
        #expect(await repository.readCount == 1)
    }

    @Test
    func traversesBeyondFiveHundredWithoutSkippedOrDuplicateSubjectsAndCanGoBack() async throws {
        let paginator = SubjectSearchPaginator()
        let content = try projection()
        var page = try await paginator.page(in: content, query: "room", locale: locale)
        var ids = page.subjects.map(\.id)
        #expect(page.subjects.count == 100 && page.totalCount == 620 && page.pageInfo?.offset == 0)
        var pages = 1
        while let next = page.pageInfo?.next, pages < 10 {
            page = try await paginator.page(in: content, query: "room", locale: locale, after: next)
            #expect(page.subjects.count <= 100)
            ids += page.subjects.map(\.id)
            pages += 1
        }
        #expect(pages == 7 && ids == Array(1...620) && Set(ids).count == 620)
        let previous = try #require(page.pageInfo?.previous)
        let back = try await paginator.page(in: content, query: "room", locale: locale, after: previous)
        #expect(back.subjects.map(\.id) == Array(501...600) && back.pageInfo?.offset == 500)
    }

    @Test
    func assignmentStageChangeRetiresTheFrameEvenWhenTheCoarseStateAndCountDoNotChange() async throws {
        let paginator = SubjectSearchPaginator()
        let original = try projection(stage: 2)
        let changed = try projection(stage: 3)
        #expect(SubjectCatalogState(assignment: original.assignments.first) == .inReviews)
        #expect(SubjectCatalogState(assignment: changed.assignments.first) == .inReviews)
        let first = try await paginator.page(in: original, query: "room", locale: locale)
        let next = try #require(first.pageInfo?.next)
        await #expect(throws: SubjectSearchPageError.snapshotChanged) {
            try await paginator.page(in: changed, query: "room", locale: locale, after: next)
        }
        await #expect(throws: SubjectSearchPageError.invalidCursor) {
            try await paginator.page(in: original, query: "room", locale: locale, after: next)
        }
    }

    enum ChangedInput: CaseIterable { case query, filter, locale }

    @Test(arguments: ChangedInput.allCases)
    func queryFilterAndLocaleCannotReuseAnEarlierCursor(_ input: ChangedInput) async throws {
        let paginator = SubjectSearchPaginator()
        let content = try projection()
        let first = try await paginator.page(in: content, query: "room", locale: locale)
        let next = try #require(first.pageInfo?.next)
        await #expect(throws: SubjectSearchPageError.snapshotChanged) {
            try await paginator.page(in: content, query: input == .query ? "chamber" : "room",
                filter: input == .filter ? SubjectSearchFilter(type: .kanji) : .all,
                locale: input == .locale ? Locale(identifier: "tr_TR") : locale, after: next)
        }
    }

    enum ChangedCatalog: CaseIterable { case content, updatedAt, generation }

    @Test(arguments: ChangedCatalog.allCases)
    func catalogContentMetadataAndPublishedGenerationArePartOfTheFrame(_ change: ChangedCatalog) async throws {
        let paginator = SubjectSearchPaginator()
        let generation = UUID()
        let original = try projection(generation: generation)
        let first = try await paginator.page(in: original, query: "room", locale: locale)
        let next = try #require(first.pageInfo?.next)
        let subjects = original.subjects.map {
            change == .content && $0.id == 1 ? SubjectSearchTestData.snapshot(1, slug: "changed") : $0
        }
        let changed = try projection(subjects: subjects,
            updatedAt: change == .updatedAt ? .distantFuture : .distantPast,
            generation: change == .generation ? UUID() : generation)
        await #expect(throws: SubjectSearchPageError.snapshotChanged) {
            try await paginator.page(in: changed, query: "room", locale: locale, after: next)
        }
    }

    @Test
    func aCursorFromAnotherRepositoryCannotDisturbTheCurrentFrame() async throws {
        let content = try projection()
        let old = SubjectSearchPaginator()
        let current = SubjectSearchPaginator()
        let oldPage = try await old.page(in: content, query: "room", locale: locale)
        let currentPage = try await current.page(in: content, query: "room", locale: locale)
        let oldNext = try #require(oldPage.pageInfo?.next)
        let currentNext = try #require(currentPage.pageInfo?.next)
        await #expect(throws: SubjectSearchPageError.invalidCursor) {
            try await current.page(in: content, query: "room", locale: locale, after: oldNext)
        }
        let next = try await current.page(in: content, query: "room", locale: locale, after: currentNext)
        #expect(next.subjects.map(\.id) == Array(101...200))
    }

    @Test
    func canceledSearchCannotRetireAnAcceptedFrameAndDuplicateProjectionFailsClosed() async throws {
        let content = try projection()
        let paginator = SubjectSearchPaginator()
        let first = try await paginator.page(in: content, query: "room", locale: locale)
        let next = try #require(first.pageInfo?.next)
        let canceled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            await paginator.invalidate()
            return try await paginator.page(in: content, query: "different", locale: locale)
        }
        await #expect(throws: CancellationError.self) { try await canceled.value }
        let accepted = try await paginator.page(in: content, query: "room", locale: locale, after: next)
        #expect(accepted.subjects.first?.id == 101)
        #expect(throws: SubjectSearchPageError.invalidProjection) {
            try SubjectSearchProjection(subjects: [
                SubjectSearchTestData.snapshot(1), SubjectSearchTestData.snapshot(1)])
        }
    }
}

private actor LegacyPageProbe: SearchRepositoryProtocol {
    let result: SubjectSearchResults
    private(set) var readCount = 0
    init(_ result: SubjectSearchResults) { self.result = result }
    func searchSubjects(query: String) async throws -> [SubjectSnapshot] { result.subjects }
    func searchSubjectResults(query: String) async throws -> SubjectSearchResults { readCount += 1; return result }
}
