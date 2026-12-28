import Foundation

public final class WaniKaniAPI {
    private let networkClient: NetworkClient
    private let apiToken: String
    var credentialScopeDigest: String { OfflineReferenceIdentity.digest(apiToken) }

    public init(networkClient: NetworkClient, apiToken: String) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.waniKaniAPI)
        self.networkClient = networkClient
        self.apiToken = apiToken
    }

    // MARK: - Private Helpers

    private func buildHeaders() -> [String: String] {
        [
            "Authorization": "Bearer \(apiToken)",
            "Wanikani-Revision": "20170710"
        ]
    }

    private func endpoint(path: String, queryParameters: [String: String] = [:]) -> Endpoint {
        Endpoint(
            path: path,
            method: .get,
            headers: buildHeaders(),
            queryParameters: queryParameters
        )
    }

    public func getUser() async throws -> User {
        let envelope: ResourceEnvelope<User> = try await networkClient.request(
            endpoint(path: "/user")
        )
        return envelope.data
    }

    private func subjectNextEndpoint(_ urlString: String) throws -> Endpoint {
        guard let components = URLComponents(string: urlString),
              components.scheme == "https",
              components.host == "api.wanikani.com",
              components.port == nil || components.port == 443,
              components.user == nil, components.password == nil,
              components.fragment == nil,
              components.percentEncodedPath == "/v2/subjects",
              let items = components.queryItems, items.isEmpty == false else {
            throw SubjectPaginationError.invalidNextURL
        }

        var queryParameters: [String: String] = [:]
        for item in items {
            guard item.name.isEmpty == false,
                  let value = item.value, value.isEmpty == false,
                  queryParameters[item.name] == nil else {
                throw SubjectPaginationError.invalidNextURL
            }
            queryParameters[item.name] = value
        }
        return endpoint(path: "/subjects", queryParameters: queryParameters)
    }

    public func getAllSubjects(
        types: [SubjectType]? = nil,
        levels: [Int]? = nil,
        updatedAfter: Date? = nil,
        subjectIDs: [Int]? = nil,
        onPageFetched: ((_ pageSubjects: [SubjectData], _ totalFetched: Int) async -> Void)? = nil
    ) async throws -> [SubjectData] {
        try await subjectCollection(
            types: types, levels: levels, updatedAfter: updatedAfter, subjectIDs: subjectIDs,
            onPageFetched: onPageFetched
        ).subjects
    }

    // Count consistency is necessary but not sufficient. The reference
    // projection also rejects duplicate IDs before a roster can be used.
    func subjectCollection(
        types: [SubjectType]? = nil,
        levels: [Int]? = nil,
        updatedAfter: Date? = nil,
        subjectIDs: [Int]? = nil,
        onPageFetched: ((_ pageSubjects: [SubjectData], _ totalFetched: Int) async -> Void)? = nil
    ) async throws -> (subjects: [SubjectData], matchesFullCount: Bool) {
        var expectedCount: Int?
        var matchesFullCount = types == nil && levels == nil && updatedAfter == nil && subjectIDs == nil
        var allSubjects: [SubjectData] = []
        var nextURL: String? = nil
        var isFirstRequest = true
        // Sorted key/value pairs compare effective requests without delimiter collisions.
        var requestedPages = Set<[[String]]>()

        let iso8601Formatter = ISO8601DateFormatter()

        while isFirstRequest || nextURL != nil {
            try Task.checkCancellation()
            let currentEndpoint: Endpoint

            if isFirstRequest {
                var queryParams: [String: String] = [:]

                if let types = types, !types.isEmpty {
                    queryParams["types"] = types.map { $0.rawValue }.joined(separator: ",")
                }
                if let levels = levels, !levels.isEmpty {
                    queryParams["levels"] = levels.map { String($0) }.joined(separator: ",")
                }
                if let subjectIDs = subjectIDs, !subjectIDs.isEmpty {
                    // /subjects uses `ids`, not `subject_ids`.
                    // Using `subject_ids` is ignored by the API and returns the full catalog.
                    queryParams["ids"] = subjectIDs.map { String($0) }.joined(separator: ",")
                }
                if let updatedAfter = updatedAfter {
                    queryParams["updated_after"] = iso8601Formatter.string(from: updatedAfter)
                }

                currentEndpoint = endpoint(path: "/subjects", queryParameters: queryParams)
            } else if let next = nextURL {
                currentEndpoint = try subjectNextEndpoint(next)
            } else {
                throw SubjectPaginationError.invalidNextURL
            }

            let pageKey = currentEndpoint.queryParameters.sorted { $0.key < $1.key }
                .map { [$0.key, $0.value] }
            guard requestedPages.insert(pageKey).inserted else {
                throw SubjectPaginationError.repeatedPage
            }
            isFirstRequest = false

            let envelope: CollectionEnvelope<SubjectData> = try await networkClient.request(currentEndpoint)
            try Task.checkCancellation()
            if let expectedCount, expectedCount != envelope.totalCount { matchesFullCount = false }
            expectedCount = envelope.totalCount
            allSubjects.append(contentsOf: envelope.data)
            if let onPageFetched {
                await onPageFetched(envelope.data, allSubjects.count)
            }
            try Task.checkCancellation()
            nextURL = envelope.pages.nextURL
        }

        return (allSubjects, matchesFullCount && expectedCount == allSubjects.count)
    }

    private func officialReadNextEndpoint(_ urlString: String, path: String) throws -> Endpoint {
        guard let components = URLComponents(string: urlString),
              components.scheme == "https",
              components.host == "api.wanikani.com",
              components.port == nil || components.port == 443,
              components.user == nil, components.password == nil,
              components.fragment == nil,
              components.percentEncodedPath == "/v2" + path,
              let items = components.queryItems, items.isEmpty == false else {
            throw OfficialReadPaginationError.invalidNextURL
        }

        var queryParameters: [String: String] = [:]
        for item in items {
            guard item.name.isEmpty == false,
                  let value = item.value, value.isEmpty == false,
                  queryParameters[item.name] == nil else {
                throw OfficialReadPaginationError.invalidNextURL
            }
            queryParameters[item.name] = value
        }
        return endpoint(path: path, queryParameters: queryParameters)
    }

    public func getSummary() async throws -> Summary {
        try Task.checkCancellation()
        let summary: Summary = try await networkClient.request(
            endpoint(path: "/summary")
        )
        try Task.checkCancellation()
        return summary
    }

    /// A full reset history includes confirmations of previously pending IDs.
    /// Each page is observed before any subsequent authenticated request.
    public func getResets(
        onPageFetched: (([AccountReset]) async throws -> Void)? = nil
    ) async throws -> [AccountReset] {
        var records: [AccountReset] = []
        var nextURL: String?
        var first = true
        var requestedPages = Set<[[String]]>()
        var identities = Set<Int>()
        while first || nextURL != nil {
            try Task.checkCancellation()
            let request: Endpoint
            if first {
                request = endpoint(path: "/resets")
            } else if let nextURL {
                request = try officialReadNextEndpoint(nextURL, path: "/resets")
            } else { throw AccountResetReadError.invalidResponse }
            let pageKey = request.queryParameters.sorted { $0.key < $1.key }.map { [$0.key, $0.value] }
            guard requestedPages.insert(pageKey).inserted else { throw OfficialReadPaginationError.repeatedPage }
            first = false
            let page: CollectionEnvelope<AccountReset> = try await networkClient.request(request)
            try Task.checkCancellation()
            guard page.object == "collection" else { throw AccountResetReadError.invalidResponse }
            for reset in page.data {
                guard reset.id > 0, reset.object == "reset", identities.insert(reset.id).inserted,
                      (1...60).contains(reset.data.targetLevel),
                      (reset.data.targetLevel...60).contains(reset.data.originalLevel) else {
                    throw AccountResetReadError.invalidResponse
                }
            }
            try await onPageFetched?(page.data)
            try Task.checkCancellation()
            records += page.data
            nextURL = page.pages.nextURL
        }
        return records
    }

    public func getAssignments(
        subjectIDs: [Int]? = nil,
        availableBefore: Date? = nil,
        availableAfter: Date? = nil,
        updatedAfter: Date? = nil
    ) async throws -> [Assignment] {
        var allAssignments: [Assignment] = []
        var nextURL: String? = nil
        var isFirstRequest = true

        let iso8601Formatter = ISO8601DateFormatter()

        var requestedPages = Set<[[String]]>()

        while isFirstRequest || nextURL != nil {
            try Task.checkCancellation()
            let currentEndpoint: Endpoint

            if isFirstRequest {
                var queryParams: [String: String] = [:]

                if let subjectIDs = subjectIDs, !subjectIDs.isEmpty {
                    queryParams["subject_ids"] = subjectIDs.map { String($0) }.joined(separator: ",")
                }
                if let availableBefore = availableBefore {
                    queryParams["available_before"] = iso8601Formatter.string(from: availableBefore)
                }
                if let availableAfter = availableAfter {
                    queryParams["available_after"] = iso8601Formatter.string(from: availableAfter)
                }
                if let updatedAfter = updatedAfter {
                    queryParams["updated_after"] = iso8601Formatter.string(from: updatedAfter)
                }

                currentEndpoint = endpoint(path: "/assignments", queryParameters: queryParams)
            } else if let next = nextURL {
                currentEndpoint = try officialReadNextEndpoint(next, path: "/assignments")
            } else {
                throw OfficialReadPaginationError.invalidNextURL
            }

            let pageKey = currentEndpoint.queryParameters.sorted { $0.key < $1.key }
                .map { [$0.key, $0.value] }
            guard requestedPages.insert(pageKey).inserted else {
                throw OfficialReadPaginationError.repeatedPage
            }
            isFirstRequest = false

            let envelope: CollectionEnvelope<Assignment> = try await networkClient.request(currentEndpoint)
            try Task.checkCancellation()
            allAssignments.append(contentsOf: envelope.data)
            nextURL = envelope.pages.nextURL
        }

        return allAssignments
    }

    public func getAssignment(id: Int) async throws -> Assignment {
        try Task.checkCancellation()
        let envelope: ResourceEnvelope<AssignmentData> = try await request(
            endpoint(path: "/assignments/\(id)"), denial: .checkLesson
        )
        try Task.checkCancellation()
        return Assignment(
            id: id,
            object: "assignment",
            url: "",
            dataUpdatedAt: envelope.dataUpdatedAt,
            data: envelope.data
        )
    }

    func getAssignmentForReviewRecovery(id: Int) async throws -> Assignment {
        try Task.checkCancellation()
        let assignment: Assignment = try await networkClient.request(endpoint(path: "/assignments/\(id)"))
        try Task.checkCancellation()
        guard assignment.id == id, assignment.object == "assignment" else {
            throw ReviewMutationError.journalMismatch
        }
        return assignment
    }

    public func getReviews(updatedAfter: Date? = nil) async throws -> [Review] {
        var reviews: [Review] = []
        var nextURL: String?
        var isFirstRequest = true
        let formatter = ISO8601DateFormatter()

        var requestedPages = Set<[[String]]>()

        while isFirstRequest || nextURL != nil {
            try Task.checkCancellation()
            let currentEndpoint: Endpoint
            if isFirstRequest {
                var queryParameters: [String: String] = [:]
                if let updatedAfter {
                    queryParameters["updated_after"] = formatter.string(from: updatedAfter)
                }
                currentEndpoint = endpoint(path: "/reviews", queryParameters: queryParameters)
            } else if let next = nextURL {
                currentEndpoint = try officialReadNextEndpoint(next, path: "/reviews")
            } else {
                throw OfficialReadPaginationError.invalidNextURL
            }

            let pageKey = currentEndpoint.queryParameters.sorted { $0.key < $1.key }
                .map { [$0.key, $0.value] }
            guard requestedPages.insert(pageKey).inserted else {
                throw OfficialReadPaginationError.repeatedPage
            }
            isFirstRequest = false
            let envelope: CollectionEnvelope<Review> = try await networkClient.request(currentEndpoint)
            try Task.checkCancellation()
            reviews.append(contentsOf: envelope.data)
            nextURL = envelope.pages.nextURL
        }

        return reviews
    }

    public func getReviewStatistics(
        subjectIDs: [Int]? = nil,
        subjectTypes: [SubjectType]? = nil,
        updatedAfter: Date? = nil
    ) async throws -> [ReviewStatistic] {
        var allStats: [ReviewStatistic] = []
        var nextURL: String? = nil
        var isFirstRequest = true

        let iso8601Formatter = ISO8601DateFormatter()

        var requestedPages = Set<[[String]]>()

        while isFirstRequest || nextURL != nil {
            try Task.checkCancellation()
            let currentEndpoint: Endpoint

            if isFirstRequest {
                var queryParams: [String: String] = [:]

                if let subjectIDs = subjectIDs, !subjectIDs.isEmpty {
                    queryParams["subject_ids"] = subjectIDs.map { String($0) }.joined(separator: ",")
                }
                if let subjectTypes = subjectTypes, !subjectTypes.isEmpty {
                    queryParams["subject_types"] = subjectTypes.map { $0.rawValue }.joined(separator: ",")
                }
                if let updatedAfter = updatedAfter {
                    queryParams["updated_after"] = iso8601Formatter.string(from: updatedAfter)
                }

                currentEndpoint = endpoint(path: "/review_statistics", queryParameters: queryParams)
            } else if let next = nextURL {
                currentEndpoint = try officialReadNextEndpoint(next, path: "/review_statistics")
            } else {
                throw OfficialReadPaginationError.invalidNextURL
            }

            let pageKey = currentEndpoint.queryParameters.sorted { $0.key < $1.key }
                .map { [$0.key, $0.value] }
            guard requestedPages.insert(pageKey).inserted else {
                throw OfficialReadPaginationError.repeatedPage
            }
            isFirstRequest = false

            let envelope: CollectionEnvelope<ReviewStatistic> = try await networkClient.request(currentEndpoint)
            try Task.checkCancellation()
            allStats.append(contentsOf: envelope.data)
            nextURL = envelope.pages.nextURL
        }

        return allStats
    }

    public func getLevelProgressions(
        updatedAfter: Date? = nil
    ) async throws -> [LevelProgression] {
        var allProgressions: [LevelProgression] = []
        var nextURL: String? = nil
        var isFirstRequest = true

        let iso8601Formatter = ISO8601DateFormatter()

        var requestedPages = Set<[[String]]>()

        while isFirstRequest || nextURL != nil {
            try Task.checkCancellation()
            let currentEndpoint: Endpoint

            if isFirstRequest {
                var queryParams: [String: String] = [:]

                if let updatedAfter = updatedAfter {
                    queryParams["updated_after"] = iso8601Formatter.string(from: updatedAfter)
                }

                currentEndpoint = endpoint(path: "/level_progressions", queryParameters: queryParams)
            } else if let next = nextURL {
                currentEndpoint = try officialReadNextEndpoint(next, path: "/level_progressions")
            } else {
                throw OfficialReadPaginationError.invalidNextURL
            }

            let pageKey = currentEndpoint.queryParameters.sorted { $0.key < $1.key }
                .map { [$0.key, $0.value] }
            guard requestedPages.insert(pageKey).inserted else {
                throw OfficialReadPaginationError.repeatedPage
            }
            isFirstRequest = false

            let envelope: CollectionEnvelope<LevelProgression> = try await networkClient.request(currentEndpoint)
            try Task.checkCancellation()
            allProgressions.append(contentsOf: envelope.data)
            nextURL = envelope.pages.nextURL
        }

        return allProgressions
    }

    private func request<T: Decodable>(_ endpoint: Endpoint, denial: WaniKaniAccessDenial) async throws -> T {
        do {
            return try await networkClient.request(endpoint)
        } catch where NetworkError.isForbidden(error) {
            try Task.checkCancellation()
            throw denial
        }
    }

    public func getStudyMaterials(subjectIDs: [Int]? = nil) async throws -> [StudyMaterial] {
        var allMaterials: [StudyMaterial] = []
        var nextURL: String? = nil
        var isFirstRequest = true

        var requestedPages = Set<[[String]]>()

        while isFirstRequest || nextURL != nil {
            try Task.checkCancellation()
            let currentEndpoint: Endpoint

            if isFirstRequest {
                var queryParams: [String: String] = [:]
                if let subjectIDs, !subjectIDs.isEmpty {
                    queryParams["subject_ids"] = subjectIDs.map(String.init).joined(separator: ",")
                }
                currentEndpoint = endpoint(path: "/study_materials", queryParameters: queryParams)
            } else if let next = nextURL {
                currentEndpoint = try officialReadNextEndpoint(next, path: "/study_materials")
            } else {
                throw OfficialReadPaginationError.invalidNextURL
            }

            let pageKey = currentEndpoint.queryParameters.sorted { $0.key < $1.key }
                .map { [$0.key, $0.value] }
            guard requestedPages.insert(pageKey).inserted else {
                throw OfficialReadPaginationError.repeatedPage
            }
            isFirstRequest = false

            let envelope: CollectionEnvelope<StudyMaterial> = try await request(
                currentEndpoint, denial: .readStudyMaterials
            )
            try Task.checkCancellation()
            allMaterials.append(contentsOf: envelope.data)
            nextURL = envelope.pages.nextURL
        }

        return allMaterials
    }

    public func startAssignment(id: Int, startedAt: Date? = nil) async throws -> Assignment {
        struct AssignmentStartRequest: Encodable {
            let assignment: AssignmentStartData
        }

        struct AssignmentStartData: Encodable {
            let startedAt: String?

            enum CodingKeys: String, CodingKey {
                case startedAt = "started_at"
            }
        }

        let iso8601Formatter = ISO8601DateFormatter()
        let startedAtString = startedAt.map { iso8601Formatter.string(from: $0) }

        let request = AssignmentStartRequest(
            assignment: AssignmentStartData(startedAt: startedAtString)
        )

        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let body = try encoder.encode(request)

        var headers = buildHeaders()
        headers["Content-Type"] = "application/json"

        let endpoint = Endpoint(
            path: "/assignments/\(id)/start",
            method: .put,
            headers: headers,
            body: body
        )

        let envelope: ResourceEnvelope<AssignmentData> = try await self.request(endpoint, denial: .startLesson)

        return Assignment(
            id: id,
            object: "assignment",
            url: "",
            dataUpdatedAt: envelope.dataUpdatedAt,
            data: envelope.data
        )
    }

    public func submitReview(
        assignmentID: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) async throws -> ReviewSubmission {
        let payload = ReviewMutationPayload(
            assignmentID: assignmentID,
            subjectID: 0,
            subjectType: "",
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: createdAt
        )
        let body = try Self.reviewRequestBody(for: payload)

        var headers = buildHeaders()
        headers["Content-Type"] = "application/json"

        let reviewEndpoint = Endpoint(
            path: "/reviews",
            method: .post,
            headers: headers,
            body: body
        )

        let response: ReviewSubmissionResponse = try await networkClient.request(reviewEndpoint)
        return response.submission
    }

    /// Encodes one frozen Review payload with stable key ordering.
    ///
    /// `subjectID` and `subjectType` are local recovery metadata and are not
    /// included in WaniKani's request body.
    public static func reviewRequestBody(for payload: ReviewMutationPayload) throws -> Data {
        let reviewRequest = ReviewRequest(
            assignmentID: payload.assignmentID,
            incorrectMeaningAnswers: payload.incorrectMeaningAnswers,
            incorrectReadingAnswers: payload.incorrectReadingAnswers,
            createdAt: ReviewRequestTimestamp.string(from: payload.createdAt)
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(ReviewRequestWrapper(review: reviewRequest))
    }

    /// Resolves the account's resource before creating or updating study material.
    /// `beforeWrite` revalidates the caller's account after the lookup suspends.
    public func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String],
        beforeWrite: (@Sendable () async throws -> Void)? = nil
    ) async throws -> StudyMaterial {
        guard subjectID > 0 else { throw StudyMaterialUpsertError.invalidLookup }
        let existing = try await getStudyMaterials(subjectIDs: [subjectID])
        guard existing.count <= 1,
              existing.allSatisfy({
                  $0.id > 0 && $0.object == "study_material" && $0.data.subjectID == subjectID
              }) else {
            throw StudyMaterialUpsertError.invalidLookup
        }
        let existingID = existing.first?.id
        let request = StudyMaterialUpsertWrapper(
            studyMaterial: StudyMaterialUpsertRequest(
                subjectID: existingID == nil ? subjectID : nil,
                meaningNote: meaningNote,
                readingNote: readingNote,
                meaningSynonyms: meaningSynonyms
            )
        )

        let encoder = JSONEncoder()
        let body = try encoder.encode(request)

        var headers = buildHeaders()
        headers["Content-Type"] = "application/json"

        let writeEndpoint = Endpoint(
            path: existingID.map { "/study_materials/\($0)" } ?? "/study_materials",
            method: existingID == nil ? .post : .put,
            headers: headers,
            body: body
        )
        try Task.checkCancellation()
        try await beforeWrite?()
        try Task.checkCancellation()
        // Never retry with POST after a failed or uncertain PUT (or vice versa).
        let saved: StudyMaterial = try await self.request(
            writeEndpoint, denial: existingID == nil ? .createStudyMaterials : .updateStudyMaterials
        )
        try Task.checkCancellation()
        guard saved.id > 0, saved.object == "study_material",
              saved.data.subjectID == subjectID,
              existingID == nil || saved.id == existingID else {
            throw StudyMaterialUpsertError.invalidResponse
        }
        return saved
    }
}

private struct ReviewRequest: Encodable {
    let assignmentID: Int
    let incorrectMeaningAnswers: Int
    let incorrectReadingAnswers: Int
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case assignmentID = "assignment_id"
        case incorrectMeaningAnswers = "incorrect_meaning_answers"
        case incorrectReadingAnswers = "incorrect_reading_answers"
        case createdAt = "created_at"
    }
}

private struct ReviewRequestWrapper: Encodable {
    let review: ReviewRequest
}

enum StudyMaterialUpsertError: Error, Equatable {
    case invalidLookup
    case invalidResponse
}

private struct StudyMaterialUpsertRequest: Encodable {
    let subjectID: Int?
    let meaningNote: String?
    let readingNote: String?
    let meaningSynonyms: [String]

    enum CodingKeys: String, CodingKey {
        case subjectID = "subject_id"
        case meaningNote = "meaning_note"
        case readingNote = "reading_note"
        case meaningSynonyms = "meaning_synonyms"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(subjectID, forKey: .subjectID)
        // An omitted field means unchanged on PUT; explicit null clears a note.
        try container.encode(meaningNote, forKey: .meaningNote)
        try container.encode(readingNote, forKey: .readingNote)
        try container.encode(meaningSynonyms, forKey: .meaningSynonyms)
    }
}

private struct StudyMaterialUpsertWrapper: Encodable {
    let studyMaterial: StudyMaterialUpsertRequest

    enum CodingKeys: String, CodingKey {
        case studyMaterial = "study_material"
    }
}
