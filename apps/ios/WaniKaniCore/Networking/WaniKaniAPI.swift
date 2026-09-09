import Foundation

public final class WaniKaniAPI {
    private let networkClient: NetworkClient
    private let apiToken: String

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
            allSubjects.append(contentsOf: envelope.data)
            if let onPageFetched {
                await onPageFetched(envelope.data, allSubjects.count)
            }
            try Task.checkCancellation()
            nextURL = envelope.pages.nextURL
        }

        return allSubjects
    }

    public func getSummary() async throws -> Summary {
        let summary: Summary = try await networkClient.request(
            endpoint(path: "/summary")
        )
        return summary
    }
}
