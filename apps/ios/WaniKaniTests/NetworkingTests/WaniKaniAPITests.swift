import XCTest
@testable import WaniKaniCore

final class WaniKaniAPITests: XCTestCase {
    private var sut: WaniKaniAPI!
    private var mockClient: MockNetworkClient!

    override func setUp() {
        super.setUp()
        mockClient = MockNetworkClient()
        sut = WaniKaniAPI(networkClient: mockClient, apiToken: "test-token")
    }

    override func tearDown() {
        sut = nil
        mockClient = nil
        super.tearDown()
    }

    // MARK: - Headers Tests

    func test_request_includesAuthorizationHeader() async throws {
        // Given
        let envelope = makeUserEnvelope()
        mockClient.responses = [envelope]

        // When
        _ = try await sut.getUser()

        // Then
        XCTAssertEqual(mockClient.capturedEndpoints.count, 1)
        let endpoint = mockClient.capturedEndpoints[0]
        XCTAssertEqual(endpoint.headers["Authorization"], "Bearer test-token")
    }

    func test_request_includesWaniKaniRevisionHeader() async throws {
        // Given
        let envelope = makeUserEnvelope()
        mockClient.responses = [envelope]

        // When
        _ = try await sut.getUser()

        // Then
        let endpoint = mockClient.capturedEndpoints[0]
        XCTAssertEqual(endpoint.headers["Wanikani-Revision"], "20170710")
    }

    // MARK: - getUser Tests

    func test_getUser_returnsCorrectUser() async throws {
        // Given
        let expectedUser = makeTestUser()
        let envelope = ResourceEnvelope(
            object: "user",
            url: "https://api.wanikani.com/v2/user",
            dataUpdatedAt: nil,
            data: expectedUser
        )
        mockClient.responses = [envelope]

        // When
        let user = try await sut.getUser()

        // Then
        XCTAssertEqual(user.username, "test_user")
        XCTAssertEqual(user.level, 5)
    }

    func test_getUser_callsCorrectEndpoint() async throws {
        // Given
        mockClient.responses = [makeUserEnvelope()]

        // When
        _ = try await sut.getUser()

        // Then
        XCTAssertEqual(mockClient.capturedEndpoints[0].path, "/user")
        XCTAssertEqual(mockClient.capturedEndpoints[0].method, .get)
    }

    // MARK: - getSummary Tests


    func test_getAllSubjects_paginatesCorrectly() async throws {
        // Given
        let page1 = makeSubjectCollectionEnvelope(
            subjects: [makeTestSubjectData(id: 1)],
            nextURL: "https://api.wanikani.com/v2/subjects?page_after_id=1"
        )
        let page2 = makeSubjectCollectionEnvelope(
            subjects: [makeTestSubjectData(id: 2)],
            nextURL: nil
        )
        mockClient.responses = [page1, page2]

        // When
        let subjects = try await sut.getAllSubjects()

        // Then
        XCTAssertEqual(subjects.count, 2)
        XCTAssertEqual(subjects[0].id, 1)
        XCTAssertEqual(subjects[1].id, 2)
        XCTAssertEqual(mockClient.capturedEndpoints.count, 2)
    }

    func test_getAllSubjects_withTypeFilter_sendsCorrectQueryParameter() async throws {
        // Given
        let page = makeSubjectCollectionEnvelope(subjects: [], nextURL: nil)
        mockClient.responses = [page]

        // When
        _ = try await sut.getAllSubjects(types: [.kanji, .vocabulary])

        // Then
        let queryParams = mockClient.capturedEndpoints[0].queryParameters
        XCTAssertEqual(queryParams["types"], "kanji,vocabulary")
    }

    func test_getAllSubjects_withLevelFilter_sendsCorrectQueryParameter() async throws {
        // Given
        let page = makeSubjectCollectionEnvelope(subjects: [], nextURL: nil)
        mockClient.responses = [page]

        // When
        _ = try await sut.getAllSubjects(levels: [1, 2, 3])

        // Then
        let queryParams = mockClient.capturedEndpoints[0].queryParameters
        XCTAssertEqual(queryParams["levels"], "1,2,3")
    }

    func test_getAllSubjects_withSubjectIDsFilter_sendsCorrectQueryParameter() async throws {
        // Given
        let page = makeSubjectCollectionEnvelope(subjects: [], nextURL: nil)
        mockClient.responses = [page]

        // When
        _ = try await sut.getAllSubjects(subjectIDs: [11, 22, 33])

        // Then
        let queryParams = mockClient.capturedEndpoints[0].queryParameters
        XCTAssertEqual(queryParams["ids"], "11,22,33")
    }

    func test_getAllSubjects_onPageFetched_reportsRunningTotal() async throws {
        // Given
        let page1 = makeSubjectCollectionEnvelope(
            subjects: [makeTestSubjectData(id: 1)],
            nextURL: "https://api.wanikani.com/v2/subjects?page_after_id=1"
        )
        let page2 = makeSubjectCollectionEnvelope(
            subjects: [makeTestSubjectData(id: 2)],
            nextURL: nil
        )
        mockClient.responses = [page1, page2]
        var runningTotals: [Int] = []

        // When
        let subjects = try await sut.getAllSubjects { _, totalFetched in
            runningTotals.append(totalFetched)
        }

        // Then
        XCTAssertEqual(subjects.count, 2)
        XCTAssertEqual(runningTotals, [1, 2])
    }

    // MARK: - getAssignments Tests


    func test_upsertStudyMaterial_sendsPostBody() async throws {
        let envelope = StudyMaterial(
            id: 1,
            object: "study_material",
            url: "https://api.wanikani.com/v2/study_materials/1",
            dataUpdatedAt: Date(),
            data: StudyMaterialData(
                createdAt: Date(),
                subjectID: 42,
                meaningNote: "note",
                readingNote: nil,
                meaningSynonyms: ["synonym"]
            )
        )
        let empty = CollectionEnvelope<StudyMaterial>(
            object: "collection", url: "https://api.wanikani.com/v2/study_materials",
            pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
            totalCount: 0, dataUpdatedAt: nil, data: []
        )
        mockClient.responses = [empty, envelope]

        let material = try await sut.upsertStudyMaterial(
            subjectID: 42,
            meaningNote: "note",
            readingNote: nil,
            meaningSynonyms: ["synonym"]
        )

        XCTAssertEqual(material.data.subjectID, 42)
        XCTAssertEqual(material.id, 1)
        XCTAssertEqual(mockClient.capturedEndpoints.count, 2)
        XCTAssertEqual(mockClient.capturedEndpoints[0].method, .get)
        XCTAssertEqual(mockClient.capturedEndpoints[1].path, "/study_materials")
        XCTAssertEqual(mockClient.capturedEndpoints[1].method, .post)
        XCTAssertNotNil(mockClient.capturedEndpoints[1].body)
    }

    // MARK: - Test Helpers

    private func makeTestUser() -> User {
        User(
            id: "user-123",
            username: "test_user",
            level: 5,
            profileURL: "https://www.wanikani.com/users/test_user",
            startedAt: Date(),
            subscription: Subscription(active: true, type: .recurring, maxLevelGranted: 60),
            preferences: Preferences(
                defaultVoiceActorID: 1,
                lessonsAutoplayAudio: true,
                lessonsBatchSize: 5,
                lessonsPresentationOrder: "ascending_level_then_subject",
                reviewsAutoplayAudio: true,
                reviewsDisplaySRSIndicator: true,
                extraStudyAutoplayAudio: false,
                reviewsPresentationOrder: "shuffled"
            )
        )
    }

    private func makeUserEnvelope() -> ResourceEnvelope<User> {
        ResourceEnvelope(
            object: "user",
            url: "https://api.wanikani.com/v2/user",
            dataUpdatedAt: nil,
            data: makeTestUser()
        )
    }

    private func makeTestSummary() -> Summary {
        Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(
                lessons: [LessonSummary(availableAt: Date(), subjectIDs: [1, 2, 3])],
                reviews: [ReviewSummary(availableAt: Date(), subjectIDs: [4, 5, 6])],
                nextReviewsAt: Date()
            )
        )
    }

    private func makeTestSubjectData(id: Int) -> SubjectData {
        SubjectData(
            id: id,
            object: "radical",
            url: "https://api.wanikani.com/v2/subjects/\(id)",
            dataUpdatedAt: nil,
            data: .radical(RadicalData(
                createdAt: Date(),
                level: 1,
                slug: "ground",
                documentURL: "https://www.wanikani.com/radicals/ground",
                characters: "一",
                characterImages: [],
                meanings: [Meaning(meaning: "Ground", primary: true, acceptedAnswer: true)],
                auxiliaryMeanings: [],
                amalgamationSubjectIDs: [],
                meaningMnemonic: "Test mnemonic",
                lessonPosition: 0,
                spacedRepetitionSystemID: 1
            ))
        )
    }

    private func makeSubjectCollectionEnvelope(subjects: [SubjectData], nextURL: String?) -> CollectionEnvelope<SubjectData> {
        CollectionEnvelope(
            object: "collection",
            url: "https://api.wanikani.com/v2/subjects",
            pages: CollectionPage(perPage: 500, nextURL: nextURL, previousURL: nil),
            totalCount: subjects.count,
            dataUpdatedAt: nil,
            data: subjects
        )
    }

    private func makeTestAssignment(id: Int, srsStage: Int = 5) -> Assignment {
        Assignment(
            id: id,
            object: "assignment",
            url: "https://api.wanikani.com/v2/assignments/\(id)",
            dataUpdatedAt: nil,
            data: AssignmentData(
                createdAt: Date(),
                subjectID: 1,
                subjectType: .radical,
                srsStage: srsStage,
                availableAt: Date()
            )
        )
    }

    private func makeAssignmentCollectionEnvelope(assignments: [Assignment], nextURL: String?) -> CollectionEnvelope<Assignment> {
        CollectionEnvelope(
            object: "collection",
            url: "https://api.wanikani.com/v2/assignments",
            pages: CollectionPage(perPage: 500, nextURL: nextURL, previousURL: nil),
            totalCount: assignments.count,
            dataUpdatedAt: nil,
            data: assignments
        )
    }

    private func makeTestReviewData() -> ReviewData {
        ReviewData(
            createdAt: Date(),
            assignmentID: 456,
            subjectID: 1,
            spacedRepetitionSystemID: 1,
            startingSRSStage: 5,
            endingSRSStage: 6,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 2
        )
    }

    private func makeTestReview(id: Int) -> Review {
        Review(
            id: id,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/\(id)",
            dataUpdatedAt: Date(),
            data: makeTestReviewData()
        )
    }

    private func makeReviewCollectionEnvelope(reviews: [Review], nextURL: String?) -> CollectionEnvelope<Review> {
        CollectionEnvelope(
            object: "collection",
            url: "https://api.wanikani.com/v2/reviews",
            pages: CollectionPage(perPage: 500, nextURL: nextURL, previousURL: nil),
            totalCount: reviews.count,
            dataUpdatedAt: nil,
            data: reviews
        )
    }

    private func makeReviewSubmissionResponse() -> ReviewSubmissionResponse {
        ReviewSubmissionResponse(
            id: 0,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/0",
            dataUpdatedAt: Date(),
            data: makeTestReviewData(),
            resourcesUpdated: ReviewResourcesUpdated(
                assignment: makeTestAssignment(id: 456, srsStage: 6)
            )
        )
    }

    private func makeTestStudyMaterial(id: Int, subjectID: Int) -> StudyMaterial {
        StudyMaterial(
            id: id,
            object: "study_material",
            url: "https://api.wanikani.com/v2/study_materials/\(id)",
            dataUpdatedAt: Date(),
            data: StudyMaterialData(
                createdAt: Date(),
                subjectID: subjectID,
                meaningNote: nil,
                readingNote: nil,
                meaningSynonyms: []
            )
        )
    }
}
