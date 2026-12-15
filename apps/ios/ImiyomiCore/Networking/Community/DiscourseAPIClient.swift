import Foundation

/// A construction-safe GET-only Community client. This type has no auth store,
/// mutation method, request body, or configurable HTTP verb.
public struct DiscourseReadAPIClient:
    DiscourseReadAPIClientProtocol,
    DiscoursePaginatedSearchAPIClientProtocol
{
    private let baseURL: URL
    private let loader: PolicyEnforcedURLLoader
    private let decoder: JSONDecoder

    public init(
        baseURL: URL = URL(string: "https://community.wanikani.com")!,
        session: URLSession? = nil,
        requestPolicy: NetworkRequestPolicy = .currentProcess
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.discourseReadAPIClient)
        self.baseURL = baseURL
        self.loader = PolicyEnforcedURLLoader(session: session, requestPolicy: requestPolicy)
        self.decoder = JSONDecoder()
    }

    public func fetchCategories() async throws -> [CommunityCategory] {
        let data = try await performGET(path: "/categories.json")
        let decoded = try decode(CategoriesResponse.self, from: data)
        return decoded.categoryList.categories.map {
            CommunityCategory(
                id: $0.id,
                name: $0.name,
                slug: $0.slug,
                parentCategoryID: $0.parentCategoryID,
                descriptionText: $0.descriptionText,
                colorHex: $0.color,
                topicCount: $0.topicCount,
                topicsPerWeek: $0.topicsPerWeek,
                catalogTopics: $0.catalogTopics
            )
        }
    }

    public func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        try await fetchTopicPage(feed: .latest, categoryId: categoryId, continuation: nil).topics
    }

    public func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        let data: Data
        if let continuation {
            data = try await performContinuationGET(continuation)
        } else {
            let path: String
            var queryItems: [URLQueryItem] = []
            switch feed {
            case .latest:
                path = categoryId.map { "/c/\($0)/show.json" } ?? "/latest.json"
            case .top(let period):
                path = categoryId.map { "/c/\($0)/l/top.json" } ?? "/top.json"
                queryItems = [URLQueryItem(name: "period", value: period.rawValue)]
            }
            data = try await performGET(path: path, queryItems: queryItems)
        }
        let decoded = try decode(TopicListResponse.self, from: data)
        let topics = decoded.communityTopics
        return CommunityTopicPage(
            topics: topics,
            continuation: decoded.topicList.moreTopicsURL.map(
                CommunityPageContinuation.init(value:)
            )
        )
    }

    public func searchTopics(query: String) async throws -> [CommunityTopic] {
        let results = try await searchCommunity(query: query, scope: .topicsAndPosts)
        guard case .topicsAndPosts(let matches) = results else {
            throw DiscourseError.invalidResponse
        }
        var seen = Set<Int>()
        return matches.map(\.topic).filter { seen.insert($0.id).inserted }
    }

    public func searchCommunity(
        query: String,
        scope: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else { throw DiscourseError.invalidSearchQuery }
        var queryItems = [
            URLQueryItem(name: "q", value: normalizedQuery),
            URLQueryItem(name: "include_blurbs", value: "true")
        ]
        if let searchType = scope.websiteSearchType {
            queryItems.append(URLQueryItem(name: "search_type", value: searchType))
        }
        let data = try await performGET(path: "/search/query.json", queryItems: queryItems)
        return try searchResults(from: decode(SearchResponse.self, from: data), scope: scope)
    }

    /// Uses Discourse's full-page search route and retains its continuation signal.
    public func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage {
        guard request.scope == .topicsAndPosts, (1...10).contains(page) else {
            if page == 1 {
                return CommunitySearchPage(
                    results: try await searchCommunity(
                        query: request.composedQuery,
                        scope: request.scope
                    ),
                    page: 1,
                    hasMoreResults: false
                )
            }
            throw DiscourseError.invalidResponse
        }
        let data = try await performGET(
            path: "/search.json",
            queryItems: [
                URLQueryItem(name: "q", value: request.composedQuery),
                URLQueryItem(name: "page", value: String(page))
            ]
        )
        let response = try decode(SearchResponse.self, from: data)
        return CommunitySearchPage(
            results: try searchResults(from: response, scope: request.scope),
            page: page,
            hasMoreResults: response.groupedSearchResult?.moreFullPageResults ?? false
        )
    }

    public func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        try await fetchTopic(id: id, filter: .all)
    }

    /// Fetches one topic using the requested server-authored post projection.
    public func fetchTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async throws -> CommunityTopicDetail {
        let queryItems = filter.websiteQueryValue.map {
            [URLQueryItem(name: "filter", value: $0)]
        } ?? []
        let decoded = try decode(
            TopicDetailResponse.self,
            from: try await performGET(path: "/t/\(id).json", queryItems: queryItems)
        )
        let topic = CommunityTopic(
            id: decoded.id,
            title: decoded.title,
            postsCount: decoded.postsCount,
            slug: decoded.slug,
            categoryID: decoded.categoryID,
            isPinned: decoded.isPinned,
            isClosed: decoded.isClosed,
            isSolved: decoded.isSolved,
            createdAt: DiscourseDateParser.parse(decoded.createdAt),
            lastPostedAt: DiscourseDateParser.parse(decoded.lastPostedAt),
            viewCount: decoded.viewCount,
            likeCount: decoded.likeCount
        )
        let posts = decoded.postStream.posts.map(\.communityPost)
        return CommunityTopicDetail(
            topic: topic,
            posts: posts,
            orderedPostIDs: filter == .topReplies ? posts.map(\.id) : decoded.postStream.stream,
            canReply: decoded.details?.canCreatePost,
            canEditMetadata: decoded.details?.canEdit,
            relatedTopics: decoded.nativeRelatedTopics.map(\.communityTopic)
        )
    }

    public func fetchTopicPosts(topicID: Int, postIDs: [Int]) async throws -> [CommunityPost] {
        guard !postIDs.isEmpty else { return [] }
        let data = try await performGET(
            path: "/t/\(topicID)/posts.json",
            queryItems: postIDs.map { URLQueryItem(name: "post_ids[]", value: String($0)) }
        )
        return try decode(TopicPostsResponse.self, from: data).postStream.posts.map(\.communityPost)
    }

    private func performGET(
        path: String,
        queryItems: [URLQueryItem] = []
    ) async throws -> Data {
        let normalizedPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent(normalizedPath),
            resolvingAgainstBaseURL: false
        ) else {
            throw DiscourseError.invalidURL
        }
        if !queryItems.isEmpty { components.queryItems = queryItems }
        guard let url = components.url else { throw DiscourseError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await loader.loadData(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw DiscourseError.invalidResponse
            }
            switch httpResponse.statusCode {
            case 200...299:
                return data
            case 401:
                throw DiscourseError.unauthorized
            case 403:
                throw DiscourseError.permissionDenied
            case 429:
                let retryAfter = Int(
                    httpResponse.value(forHTTPHeaderField: "Retry-After") ?? ""
                ) ?? 60
                throw DiscourseError.rateLimited(retryAfter: retryAfter)
            case 500...599:
                throw DiscourseError.server(statusCode: httpResponse.statusCode)
            default:
                throw DiscourseError.invalidResponse
            }
        } catch let error as DiscourseError {
            throw error
        } catch {
            throw DiscourseError.transport
        }
    }

    private func performContinuationGET(
        _ continuation: CommunityPageContinuation
    ) async throws -> Data {
        guard var components = URLComponents(string: continuation.value),
              components.scheme == nil,
              components.host == nil,
              components.user == nil,
              components.password == nil,
              components.fragment == nil,
              components.path.hasPrefix("/"),
              !components.path.split(separator: "/").contains("..") else {
            throw DiscourseError.invalidURL
        }
        if !components.path.hasSuffix(".json") { components.path += ".json" }
        return try await performGET(
            path: components.path,
            queryItems: components.queryItems ?? []
        )
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw DiscourseError.decodeFailure
        }
    }

    private func searchResults(
        from response: SearchResponse,
        scope: CommunitySearchScope
    ) throws -> CommunitySearchResults {
        switch scope {
        case .topicsAndPosts:
            return .topicsAndPosts(try topicPostSearchResults(from: response))
        case .categories:
            return .categories(
                try orderedValues(
                    response.categories,
                    ids: response.groupedSearchResult?.categoryIDs,
                    id: \.id
                ).map {
                    CommunityCategorySearchResult(
                        id: $0.id,
                        name: $0.name,
                        slug: $0.slug,
                        description: $0.description,
                        colorHex: $0.color,
                        parentCategoryID: $0.parentCategoryID
                    )
                }
            )
        case .users:
            return .users(
                try orderedValues(
                    response.users,
                    ids: response.groupedSearchResult?.userIDs,
                    id: \.id
                ).map {
                    CommunityUserSearchResult(
                        id: $0.id,
                        username: $0.username,
                        displayName: $0.name,
                        avatarTemplate: $0.avatarTemplate
                    )
                }
            )
        }
    }

    private func topicPostSearchResults(
        from response: SearchResponse
    ) throws -> [CommunityTopicPostSearchResult] {
        let topicsByID = try indexed(response.topics, by: \.id)
        let categoriesByID = try indexed(response.categories, by: \.id)
        let orderedPosts = try orderedValues(
            response.posts,
            ids: response.groupedSearchResult?.postIDs,
            id: \.id
        )
        if !orderedPosts.isEmpty || response.groupedSearchResult?.postIDs != nil {
            return try orderedPosts.map { post in
                guard let topic = topicsByID[post.topicID] else {
                    throw DiscourseError.decodeFailure
                }
                let category = topic.categoryID.flatMap { categoriesByID[$0] }
                let parentCategory = category?.parentCategoryID.flatMap { categoriesByID[$0] }
                return CommunityTopicPostSearchResult(
                    topic: topic.communityTopic,
                    postID: post.id,
                    postNumber: post.postNumber,
                    authorUsername: post.username,
                    authorDisplayName: post.name,
                    avatarTemplate: post.avatarTemplate,
                    categoryName: category?.name,
                    parentCategoryName: parentCategory?.name,
                    createdAt: DiscourseDateParser.parse(post.createdAt),
                    excerptHTML: post.blurb
                )
            }
        }
        return response.topics.map {
            let category = $0.categoryID.flatMap { categoriesByID[$0] }
            let parentCategory = category?.parentCategoryID.flatMap { categoriesByID[$0] }
            return CommunityTopicPostSearchResult(
                topic: $0.communityTopic,
                categoryName: category?.name,
                parentCategoryName: parentCategory?.name,
                createdAt: DiscourseDateParser.parse($0.createdAt)
            )
        }
    }

    private func orderedValues<Value>(
        _ values: [Value],
        ids: [Int]?,
        id: KeyPath<Value, Int>
    ) throws -> [Value] {
        guard let ids else { return values }
        let valuesByID = try indexed(values, by: id)
        return try ids.map {
            guard let value = valuesByID[$0] else { throw DiscourseError.decodeFailure }
            return value
        }
    }

    private func indexed<Value>(
        _ values: [Value],
        by id: KeyPath<Value, Int>
    ) throws -> [Int: Value] {
        var result: [Int: Value] = [:]
        for value in values {
            guard result.updateValue(value, forKey: value[keyPath: id]) == nil else {
                throw DiscourseError.decodeFailure
            }
        }
        return result
    }
}

public struct DiscourseAPIClient:
    DiscourseAPIClientProtocol,
    DiscoursePaginatedSearchAPIClientProtocol
{
    private let baseURL: URL
    private let loader: PolicyEnforcedURLLoader
    private let authStore: CommunityAuthSessionStore
    private let decoder: JSONDecoder

    public init(
        baseURL: URL = URL(string: "https://community.wanikani.com")!,
        session: URLSession? = nil,
        authStore: CommunityAuthSessionStore? = nil,
        requestPolicy: NetworkRequestPolicy = .currentProcess
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.discourseAPIClient)
        self.baseURL = baseURL
        self.loader = PolicyEnforcedURLLoader(session: session, requestPolicy: requestPolicy)
        self.authStore = authStore ?? InMemoryCommunityAuthSessionStore()
        self.decoder = JSONDecoder()
    }

    public func fetchCategories() async throws -> [CommunityCategory] {
        let data = try await performRequest(path: "/categories.json")
        let decoded = try decode(CategoriesResponse.self, from: data)
        return decoded.categoryList.categories.map {
            CommunityCategory(
                id: $0.id,
                name: $0.name,
                slug: $0.slug,
                parentCategoryID: $0.parentCategoryID,
                descriptionText: $0.descriptionText,
                colorHex: $0.color,
                topicCount: $0.topicCount,
                topicsPerWeek: $0.topicsPerWeek,
                catalogTopics: $0.catalogTopics
            )
        }
    }

    public func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        try await fetchTopicPage(feed: .latest, categoryId: categoryId, continuation: nil).topics
    }

    public func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        let data: Data
        if let continuation {
            data = try await performContinuationRequest(continuation)
        } else {
            let path: String
            var queryItems: [URLQueryItem] = []
            switch feed {
            case .latest:
                path = categoryId.map { "/c/\($0)/show.json" } ?? "/latest.json"
            case .top(let period):
                path = categoryId.map { "/c/\($0)/l/top.json" } ?? "/top.json"
                queryItems = [URLQueryItem(name: "period", value: period.rawValue)]
            }
            data = try await performRequest(path: path, queryItems: queryItems)
        }
        let decoded = try decode(TopicListResponse.self, from: data)
        let topics = decoded.communityTopics
        let next = decoded.topicList.moreTopicsURL.map(CommunityPageContinuation.init(value:))
        return CommunityTopicPage(topics: topics, continuation: next)
    }

    public func searchTopics(query: String) async throws -> [CommunityTopic] {
        let results = try await searchCommunity(query: query, scope: .topicsAndPosts)
        guard case .topicsAndPosts(let matches) = results else {
            throw DiscourseError.invalidResponse
        }
        var seen = Set<Int>()
        return matches.map(\.topic).filter { seen.insert($0.id).inserted }
    }

    /// Searches one exact public result family while retaining the metadata needed by native rows.
    public func searchCommunity(
        query: String,
        scope: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else {
            throw DiscourseError.invalidSearchQuery
        }
        var queryItems = [
            URLQueryItem(name: "q", value: normalizedQuery),
            URLQueryItem(name: "include_blurbs", value: "true")
        ]
        if let searchType = scope.websiteSearchType {
            queryItems.append(URLQueryItem(name: "search_type", value: searchType))
        }
        let data = try await performRequest(
            path: "/search/query.json",
            queryItems: queryItems
        )
        let decoded = try decode(SearchResponse.self, from: data)
        return try searchResults(from: decoded, scope: scope)
    }

    /// Uses Discourse's full-page search route and retains its continuation signal.
    public func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage {
        guard request.scope == .topicsAndPosts, (1...10).contains(page) else {
            if page == 1 {
                return CommunitySearchPage(
                    results: try await searchCommunity(
                        query: request.composedQuery,
                        scope: request.scope
                    ),
                    page: 1,
                    hasMoreResults: false
                )
            }
            throw DiscourseError.invalidResponse
        }
        let data = try await performRequest(
            path: "/search.json",
            queryItems: [
                URLQueryItem(name: "q", value: request.composedQuery),
                URLQueryItem(name: "page", value: String(page))
            ]
        )
        let response = try decode(SearchResponse.self, from: data)
        return CommunitySearchPage(
            results: try searchResults(from: response, scope: request.scope),
            page: page,
            hasMoreResults: response.groupedSearchResult?.moreFullPageResults ?? false
        )
    }

    public func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        try await fetchTopic(id: id, filter: .all)
    }

    /// Fetches one topic using the requested server-authored post projection.
    public func fetchTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async throws -> CommunityTopicDetail {
        let queryItems = filter.websiteQueryValue.map {
            [URLQueryItem(name: "filter", value: $0)]
        } ?? []
        let data = try await performRequest(
            path: "/t/\(id).json",
            queryItems: queryItems
        )
        let decoded = try decode(TopicDetailResponse.self, from: data)
        let topic = CommunityTopic(
            id: decoded.id,
            title: decoded.title,
            postsCount: decoded.postsCount,
            slug: decoded.slug,
            categoryID: decoded.categoryID,
            isPinned: decoded.isPinned,
            isClosed: decoded.isClosed,
            isSolved: decoded.isSolved,
            createdAt: DiscourseDateParser.parse(decoded.createdAt),
            lastPostedAt: DiscourseDateParser.parse(decoded.lastPostedAt),
            viewCount: decoded.viewCount,
            likeCount: decoded.likeCount
        )
        let posts = decoded.postStream.posts.map(\.communityPost)
        return CommunityTopicDetail(
            topic: topic,
            posts: posts,
            orderedPostIDs: filter == .topReplies ? posts.map(\.id) : decoded.postStream.stream,
            canReply: decoded.details?.canCreatePost,
            canEditMetadata: decoded.details?.canEdit,
            relatedTopics: decoded.nativeRelatedTopics.map(\.communityTopic)
        )
    }

    /// Fetches a bounded set of posts omitted from the topic's initial post stream response.
    public func fetchTopicPosts(topicID: Int, postIDs: [Int]) async throws -> [CommunityPost] {
        guard !postIDs.isEmpty else { return [] }
        let data = try await performRequest(
            path: "/t/\(topicID)/posts.json",
            queryItems: postIDs.map { URLQueryItem(name: "post_ids[]", value: String($0)) }
        )
        let decoded = try decode(TopicPostsResponse.self, from: data)
        return decoded.postStream.posts.map(\.communityPost)
    }

    public func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        struct Payload: Encodable {
            let title: String
            let raw: String
            let category: Int?
        }

        let data = try await performRequest(
            path: "/posts.json",
            method: "POST",
            encodedBody: try JSONEncoder().encode(Payload(title: title, raw: raw, category: categoryId)),
            requiresAuth: true,
            isMutation: true
        )
        let decoded = try decodeMutationResponse(CreateTopicResponse.self, from: data)
        return CommunityTopic(id: decoded.topicId, title: title, postsCount: 1)
    }

    public func reply(topicId: Int, raw: String) async throws {
        try await reply(topicId: topicId, replyToPostNumber: nil, raw: raw)
    }

    public func reply(topicId: Int, replyToPostNumber: Int, raw: String) async throws {
        try await reply(topicId: topicId, replyToPostNumber: replyToPostNumber as Int?, raw: raw)
    }

    private func reply(topicId: Int, replyToPostNumber: Int?, raw: String) async throws {
        struct Payload: Encodable {
            let topicId: Int
            let replyToPostNumber: Int?
            let raw: String

            enum CodingKeys: String, CodingKey {
                case topicId = "topic_id"
                case replyToPostNumber = "reply_to_post_number"
                case raw
            }
        }

        _ = try await performRequest(
            path: "/posts.json",
            method: "POST",
            encodedBody: try JSONEncoder().encode(
                Payload(
                    topicId: topicId,
                    replyToPostNumber: replyToPostNumber,
                    raw: raw
                )
            ),
            requiresAuth: true,
            isMutation: true
        )
    }

    public func editPost(postId: Int, raw: String) async throws {
        struct Payload: Encodable {
            let post: PayloadPost

            struct PayloadPost: Encodable {
                let raw: String
            }
        }

        _ = try await performRequest(
            path: "/posts/\(postId).json",
            method: "PUT",
            encodedBody: try JSONEncoder().encode(Payload(post: .init(raw: raw))),
            requiresAuth: true,
            isMutation: true
        )
    }

    public func editTopicMetadata(topicId: Int, title: String, categoryId: Int?) async throws {
        struct Payload: Encodable {
            let title: String
            let categoryID: Int?

            enum CodingKeys: String, CodingKey {
                case title
                case categoryID = "category_id"
            }

            func encode(to encoder: Encoder) throws {
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(title, forKey: .title)
                if let categoryID {
                    try container.encode(categoryID, forKey: .categoryID)
                } else {
                    try container.encodeNil(forKey: .categoryID)
                }
            }
        }

        _ = try await performRequest(
            path: "/t/\(topicId).json",
            method: "PUT",
            encodedBody: try JSONEncoder().encode(
                Payload(title: title, categoryID: categoryId)
            ),
            requiresAuth: true,
            isMutation: true
        )
    }

    public func like(postId: Int) async throws {
        try await sendPostAction(postId: postId, actionType: 2)
    }

    public func unlike(postId: Int) async throws {
        struct Payload: Encodable {
            let postActionTypeID = 2

            enum CodingKeys: String, CodingKey {
                case postActionTypeID = "post_action_type_id"
            }
        }

        _ = try await performRequest(
            path: "/post_actions/\(postId).json",
            method: "DELETE",
            encodedBody: try JSONEncoder().encode(Payload()),
            requiresAuth: true,
            isMutation: true
        )
    }

    public func bookmark(postId: Int) async throws {
        _ = try await createBookmark(postId: postId)
    }

    public func createBookmark(postId: Int) async throws -> CommunityBookmark {
        struct Payload: Encodable {
            let bookmarkableID: Int
            let bookmarkableType = "Post"

            enum CodingKeys: String, CodingKey {
                case bookmarkableID = "bookmarkable_id"
                case bookmarkableType = "bookmarkable_type"
            }
        }

        struct Response: Decodable {
            let id: Int
        }

        let data = try await performRequest(
            path: "/bookmarks.json",
            method: "POST",
            encodedBody: try JSONEncoder().encode(Payload(bookmarkableID: postId)),
            requiresAuth: true,
            isMutation: true
        )
        let response = try decodeMutationResponse(Response.self, from: data)
        return CommunityBookmark(id: response.id, postID: postId)
    }

    public func deleteBookmark(bookmarkId: Int) async throws {
        _ = try await performRequest(
            path: "/bookmarks/\(bookmarkId).json",
            method: "DELETE",
            requiresAuth: true,
            isMutation: true
        )
    }

    private func sendPostAction(postId: Int, actionType: Int) async throws {
        struct Payload: Encodable {
            let id: Int
            let postActionTypeId: Int

            enum CodingKeys: String, CodingKey {
                case id
                case postActionTypeId = "post_action_type_id"
            }
        }

        _ = try await performRequest(
            path: "/post_actions.json",
            method: "POST",
            encodedBody: try JSONEncoder().encode(Payload(id: postId, postActionTypeId: actionType)),
            requiresAuth: true,
            isMutation: true
        )
    }

    private func performRequest(
        path: String,
        method: String = "GET",
        queryItems: [URLQueryItem] = [],
        encodedBody: Data? = nil,
        requiresAuth: Bool = false,
        isMutation: Bool = false
    ) async throws -> Data {
        let normalizedPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard var components = URLComponents(url: baseURL.appendingPathComponent(normalizedPath), resolvingAgainstBaseURL: false) else {
            throw DiscourseError.invalidURL
        }
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw DiscourseError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let encodedBody {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = encodedBody
        }

        if requiresAuth {
            guard let token = try await authStore.currentAuthToken(), !token.isEmpty else {
                throw DiscourseError.unauthorized
            }
            request.setValue(token, forHTTPHeaderField: "User-Api-Key")
        }

        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await loader.loadData(for: request)
        } catch NetworkError.requestBlockedByPolicy {
            // Policy validation happens before URLSession dispatch, so this is one
            // of the few failures that authoritatively proves a write was not sent.
            throw isMutation ? DiscourseError.requestNotSent : DiscourseError.transport
        } catch {
            // URLSession does not expose whether a body reached the server. Once
            // dispatch was attempted, a write must be reconciled instead of retried.
            throw isMutation ? DiscourseError.responseLost : DiscourseError.transport
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw isMutation ? DiscourseError.responseLost : DiscourseError.invalidResponse
        }

        switch httpResponse.statusCode {
        case 200...299:
            return data
        case 401:
            throw DiscourseError.unauthorized
        case 403:
            throw DiscourseError.permissionDenied
        case 429:
            let retryAfter = Int(httpResponse.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60
            throw DiscourseError.rateLimited(retryAfter: retryAfter)
        case 400...499 where isMutation:
            throw DiscourseError.notAccepted(statusCode: httpResponse.statusCode)
        case 500...599 where isMutation:
            // A server error does not prove that a write was rejected before its
            // side effect committed.
            throw DiscourseError.responseLost
        default:
            throw DiscourseError.server(statusCode: httpResponse.statusCode)
        }
    }

    private func performContinuationRequest(_ continuation: CommunityPageContinuation) async throws -> Data {
        guard
            var components = URLComponents(string: continuation.value),
            components.scheme == nil,
            components.host == nil,
            components.user == nil,
            components.password == nil,
            components.fragment == nil,
            components.path.hasPrefix("/"),
            !components.path.split(separator: "/").contains("..")
        else {
            throw DiscourseError.invalidURL
        }

        if !components.path.hasSuffix(".json") {
            components.path += ".json"
        }
        return try await performRequest(
            path: components.path,
            queryItems: components.queryItems ?? []
        )
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw DiscourseError.decodeFailure
        }
    }

    private func decodeMutationResponse<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            // A successful HTTP status followed by an unusable body is inherently
            // ambiguous: the server may already have committed the mutation.
            throw DiscourseError.responseLost
        }
    }

    private func searchResults(
        from response: SearchResponse,
        scope: CommunitySearchScope
    ) throws -> CommunitySearchResults {
        switch scope {
        case .topicsAndPosts:
            return .topicsAndPosts(try topicPostSearchResults(from: response))
        case .categories:
            return .categories(
                try orderedValues(
                    response.categories,
                    ids: response.groupedSearchResult?.categoryIDs,
                    id: \.id
                ).map {
                    CommunityCategorySearchResult(
                        id: $0.id,
                        name: $0.name,
                        slug: $0.slug,
                        description: $0.description,
                        colorHex: $0.color,
                        parentCategoryID: $0.parentCategoryID
                    )
                }
            )
        case .users:
            return .users(
                try orderedValues(
                    response.users,
                    ids: response.groupedSearchResult?.userIDs,
                    id: \.id
                ).map {
                    CommunityUserSearchResult(
                        id: $0.id,
                        username: $0.username,
                        displayName: $0.name,
                        avatarTemplate: $0.avatarTemplate
                    )
                }
            )
        }
    }

    private func topicPostSearchResults(
        from response: SearchResponse
    ) throws -> [CommunityTopicPostSearchResult] {
        let topicsByID = try indexed(response.topics, by: \.id)
        let categoriesByID = try indexed(response.categories, by: \.id)
        let orderedPosts = try orderedValues(
            response.posts,
            ids: response.groupedSearchResult?.postIDs,
            id: \.id
        )

        if !orderedPosts.isEmpty || response.groupedSearchResult?.postIDs != nil {
            return try orderedPosts.map { post in
                guard let topic = topicsByID[post.topicID] else {
                    throw DiscourseError.decodeFailure
                }
                let category = topic.categoryID.flatMap { categoriesByID[$0] }
                let parentCategory = category?.parentCategoryID.flatMap { categoriesByID[$0] }
                return CommunityTopicPostSearchResult(
                    topic: topic.communityTopic,
                    postID: post.id,
                    postNumber: post.postNumber,
                    authorUsername: post.username,
                    authorDisplayName: post.name,
                    avatarTemplate: post.avatarTemplate,
                    categoryName: category?.name,
                    parentCategoryName: parentCategory?.name,
                    createdAt: DiscourseDateParser.parse(post.createdAt),
                    excerptHTML: post.blurb
                )
            }
        }

        return response.topics.map {
            let category = $0.categoryID.flatMap { categoriesByID[$0] }
            let parentCategory = category?.parentCategoryID.flatMap { categoriesByID[$0] }
            return CommunityTopicPostSearchResult(
                topic: $0.communityTopic,
                categoryName: category?.name,
                parentCategoryName: parentCategory?.name,
                createdAt: DiscourseDateParser.parse($0.createdAt)
            )
        }
    }

    private func orderedValues<Value>(
        _ values: [Value],
        ids: [Int]?,
        id: KeyPath<Value, Int>
    ) throws -> [Value] {
        guard let ids else { return values }
        let valuesByID = try indexed(values, by: id)
        return try ids.map {
            guard let value = valuesByID[$0] else { throw DiscourseError.decodeFailure }
            return value
        }
    }

    private func indexed<Value>(
        _ values: [Value],
        by id: KeyPath<Value, Int>
    ) throws -> [Int: Value] {
        var result: [Int: Value] = [:]
        for value in values {
            guard result.updateValue(value, forKey: value[keyPath: id]) == nil else {
                throw DiscourseError.decodeFailure
            }
        }
        return result
    }
}

private struct CategoriesResponse: Decodable {
    let categoryList: CategoryList

    enum CodingKeys: String, CodingKey {
        case categoryList = "category_list"
    }

    struct CategoryList: Decodable {
        let categories: [Category]

        struct Category: Decodable {
            let id: Int
            let name: String
            let slug: String?
            let parentCategoryID: Int?
            let descriptionText: String?
            let color: String?
            let topicCount: Int?
            let topicsPerWeek: Int?
            let topics: [Topic]

            enum CodingKeys: String, CodingKey {
                case id
                case name
                case slug
                case parentCategoryID = "parent_category_id"
                case descriptionText = "description_text"
                case color
                case topicCount = "topic_count"
                case topicsAllTime = "topics_all_time"
                case topicsPerWeek = "topics_week"
                case topics
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                id = try container.decode(Int.self, forKey: .id)
                name = try container.decode(String.self, forKey: .name)
                slug = try container.decodeIfPresent(String.self, forKey: .slug)
                parentCategoryID = try container.decodeIfPresent(Int.self, forKey: .parentCategoryID)
                descriptionText = try container.decodeIfPresent(String.self, forKey: .descriptionText)
                color = try container.decodeIfPresent(String.self, forKey: .color)
                topicCount = try container.decodeIfPresent(Int.self, forKey: .topicsAllTime)
                    ?? container.decodeIfPresent(Int.self, forKey: .topicCount)
                topicsPerWeek = try container.decodeIfPresent(Int.self, forKey: .topicsPerWeek)
                topics = try container.decodeIfPresent([Topic].self, forKey: .topics) ?? []
            }

            var catalogTopics: [CommunityTopic]? {
                guard !topics.isEmpty else { return nil }
                return topics.map { $0.communityTopic(categoryID: id) }
            }

            struct Topic: Decodable {
                let id: Int
                let title: String
                let postsCount: Int
                let slug: String?
                let isPinned: Bool
                let isClosed: Bool
                let createdAt: String?
                let lastPostedAt: String?

                enum CodingKeys: String, CodingKey {
                    case id
                    case title
                    case postsCount = "posts_count"
                    case slug
                    case isPinned = "pinned"
                    case isClosed = "closed"
                    case createdAt = "created_at"
                    case lastPostedAt = "last_posted_at"
                }

                init(from decoder: Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    id = try container.decode(Int.self, forKey: .id)
                    title = try container.decode(String.self, forKey: .title)
                    postsCount = try container.decodeIfPresent(Int.self, forKey: .postsCount) ?? 0
                    slug = try container.decodeIfPresent(String.self, forKey: .slug)
                    isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
                    isClosed = try container.decodeIfPresent(Bool.self, forKey: .isClosed) ?? false
                    createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
                    lastPostedAt = try container.decodeIfPresent(String.self, forKey: .lastPostedAt)
                }

                func communityTopic(categoryID: Int) -> CommunityTopic {
                    CommunityTopic(
                        id: id,
                        title: title,
                        postsCount: postsCount,
                        slug: slug,
                        categoryID: categoryID,
                        isPinned: isPinned,
                        isClosed: isClosed,
                        createdAt: DiscourseDateParser.parse(createdAt),
                        lastPostedAt: DiscourseDateParser.parse(lastPostedAt)
                    )
                }
            }
        }
    }
}

private struct TopicListResponse: Decodable {
    let topicList: TopicList
    let users: [User]

    enum CodingKeys: String, CodingKey {
        case topicList = "topic_list"
        case users
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        topicList = try container.decode(TopicList.self, forKey: .topicList)
        users = try container.decodeIfPresent([User].self, forKey: .users) ?? []
    }

    var communityTopics: [CommunityTopic] {
        let usersByID = users.reduce(into: [Int: User]()) { result, user in
            if result[user.id] == nil { result[user.id] = user }
        }
        return topicList.topics.map { topic in
            topic.communityTopic(usersByID: usersByID)
        }
    }

    struct User: Decodable {
        let id: Int
        let username: String
        let name: String?
        let avatarTemplate: String?

        enum CodingKeys: String, CodingKey {
            case id
            case username
            case name
            case avatarTemplate = "avatar_template"
        }
    }

    struct TopicList: Decodable {
        let topics: [Topic]
        let moreTopicsURL: String?

        enum CodingKeys: String, CodingKey {
            case topics
            case moreTopicsURL = "more_topics_url"
        }

        struct Topic: Decodable {
            let id: Int
            let title: String
            let postsCount: Int
            let slug: String?
            let categoryID: Int?
            let isPinned: Bool
            let isClosed: Bool
            let isSolved: Bool
            let createdAt: String?
            let lastPostedAt: String?
            let viewCount: Int?
            let likeCount: Int?
            let posters: [Poster]
            let excerptHTML: String?

            enum CodingKeys: String, CodingKey {
                case id
                case title
                case postsCount = "posts_count"
                case slug
                case categoryID = "category_id"
                case isPinned = "pinned"
                case isClosed = "closed"
                case isSolved = "has_accepted_answer"
                case createdAt = "created_at"
                case lastPostedAt = "last_posted_at"
                case viewCount = "views"
                case likeCount = "like_count"
                case posters
                case excerptHTML = "excerpt"
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                id = try container.decode(Int.self, forKey: .id)
                title = try container.decode(String.self, forKey: .title)
                postsCount = try container.decodeIfPresent(Int.self, forKey: .postsCount) ?? 0
                slug = try container.decodeIfPresent(String.self, forKey: .slug)
                categoryID = try container.decodeIfPresent(Int.self, forKey: .categoryID)
                isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
                isClosed = try container.decodeIfPresent(Bool.self, forKey: .isClosed) ?? false
                isSolved = try container.decodeIfPresent(Bool.self, forKey: .isSolved) ?? false
                createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
                lastPostedAt = try container.decodeIfPresent(String.self, forKey: .lastPostedAt)
                viewCount = try container.decodeIfPresent(Int.self, forKey: .viewCount)
                likeCount = try container.decodeIfPresent(Int.self, forKey: .likeCount)
                posters = try container.decodeIfPresent([Poster].self, forKey: .posters) ?? []
                excerptHTML = try container.decodeIfPresent(String.self, forKey: .excerptHTML)
            }

            func communityTopic(usersByID: [Int: User]) -> CommunityTopic {
                var seenUserIDs = Set<Int>()
                var orderedUserIDs: [Int] = []
                var latestPosterUserIDs = Set<Int>()
                for poster in posters {
                    if poster.isLatestPoster {
                        latestPosterUserIDs.insert(poster.userID)
                    }
                    if seenUserIDs.insert(poster.userID).inserted {
                        orderedUserIDs.append(poster.userID)
                    }
                }
                let participants = orderedUserIDs.compactMap { userID -> CommunityTopicParticipant? in
                    guard let user = usersByID[userID] else { return nil }
                    return CommunityTopicParticipant(
                        userID: user.id,
                        username: user.username,
                        displayName: user.name,
                        avatarTemplate: user.avatarTemplate,
                        isLatestPoster: latestPosterUserIDs.contains(userID)
                    )
                }
                return CommunityTopic(
                    id: id,
                    title: title,
                    postsCount: postsCount,
                    slug: slug,
                    categoryID: categoryID,
                    isPinned: isPinned,
                    isClosed: isClosed,
                    isSolved: isSolved,
                    createdAt: DiscourseDateParser.parse(createdAt),
                    lastPostedAt: DiscourseDateParser.parse(lastPostedAt),
                    viewCount: viewCount,
                    likeCount: likeCount,
                    participants: participants,
                    excerptHTML: excerptHTML
                )
            }

            struct Poster: Decodable {
                let userID: Int
                let description: String?

                enum CodingKeys: String, CodingKey {
                    case userID = "user_id"
                    case description
                }

                var isLatestPoster: Bool {
                    description?
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .contains { $0.caseInsensitiveCompare("Most Recent Poster") == .orderedSame }
                        ?? false
                }
            }
        }
    }
}

private struct SearchResponse: Decodable {
    let posts: [Post]
    let topics: [Topic]
    let categories: [Category]
    let users: [User]
    let groupedSearchResult: GroupedSearchResult?

    private enum CodingKeys: String, CodingKey {
        case posts
        case topics
        case categories
        case users
        case groupedSearchResult = "grouped_search_result"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        posts = try container.decodeIfPresent([Post].self, forKey: .posts) ?? []
        topics = try container.decodeIfPresent([Topic].self, forKey: .topics) ?? []
        categories = try container.decodeIfPresent([Category].self, forKey: .categories) ?? []
        users = try container.decodeIfPresent([User].self, forKey: .users) ?? []
        groupedSearchResult = try container.decodeIfPresent(
            GroupedSearchResult.self,
            forKey: .groupedSearchResult
        )
    }

    struct Post: Decodable {
        let id: Int
        let topicID: Int
        let username: String?
        let name: String?
        let avatarTemplate: String?
        let createdAt: String?
        let postNumber: Int?
        let blurb: String?

        enum CodingKeys: String, CodingKey {
            case id
            case topicID = "topic_id"
            case username
            case name
            case avatarTemplate = "avatar_template"
            case createdAt = "created_at"
            case postNumber = "post_number"
            case blurb
        }
    }

    struct Topic: Decodable {
        let id: Int
        let title: String
        let postsCount: Int
        let slug: String?
        let categoryID: Int?
        let createdAt: String?

        enum CodingKeys: String, CodingKey {
            case id
            case title
            case postsCount = "posts_count"
            case slug
            case categoryID = "category_id"
            case createdAt = "created_at"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(Int.self, forKey: .id)
            title = try container.decode(String.self, forKey: .title)
            postsCount = try container.decodeIfPresent(Int.self, forKey: .postsCount) ?? 0
            slug = try container.decodeIfPresent(String.self, forKey: .slug)
            categoryID = try container.decodeIfPresent(Int.self, forKey: .categoryID)
            createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        }

        var communityTopic: CommunityTopic {
            CommunityTopic(
                id: id,
                title: title,
                postsCount: postsCount,
                slug: slug,
                categoryID: categoryID,
                createdAt: DiscourseDateParser.parse(createdAt)
            )
        }
    }

    struct Category: Decodable {
        let id: Int
        let name: String
        let slug: String
        let description: String?
        let color: String?
        let parentCategoryID: Int?

        enum CodingKeys: String, CodingKey {
            case id
            case name
            case slug
            case description
            case color
            case parentCategoryID = "parent_category_id"
            case descriptionText = "description_text"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(Int.self, forKey: .id)
            name = try container.decode(String.self, forKey: .name)
            slug = try container.decode(String.self, forKey: .slug)
            description = try container.decodeIfPresent(String.self, forKey: .description)
                ?? container.decodeIfPresent(String.self, forKey: .descriptionText)
            color = try container.decodeIfPresent(String.self, forKey: .color)
            parentCategoryID = try container.decodeIfPresent(Int.self, forKey: .parentCategoryID)
        }
    }

    struct User: Decodable {
        let id: Int
        let username: String
        let name: String?
        let avatarTemplate: String?

        enum CodingKeys: String, CodingKey {
            case id
            case username
            case name
            case avatarTemplate = "avatar_template"
        }
    }

    struct GroupedSearchResult: Decodable {
        let postIDs: [Int]?
        let categoryIDs: [Int]?
        let userIDs: [Int]?
        let moreFullPageResults: Bool?

        enum CodingKeys: String, CodingKey {
            case postIDs = "post_ids"
            case categoryIDs = "category_ids"
            case userIDs = "user_ids"
            case moreFullPageResults = "more_full_page_results"
        }
    }
}

private struct TopicDetailResponse: Decodable {
    let id: Int
    let slug: String?
    let title: String
    let postsCount: Int
    let categoryID: Int?
    let isPinned: Bool
    let isClosed: Bool
    let isSolved: Bool
    let createdAt: String?
    let lastPostedAt: String?
    let viewCount: Int?
    let likeCount: Int?
    let postStream: PostStream
    let details: Details?
    let suggestedTopics: [SuggestedTopic]
    let relatedTopics: [SuggestedTopic]?

    /// Actual Related and Suggested are distinct; fallback preserves older payloads.
    /// Explicit empty Related is authoritative, rather than an invitation to merge.
    var nativeRelatedTopics: [SuggestedTopic] {
        relatedTopics ?? suggestedTopics
    }

    enum CodingKeys: String, CodingKey {
        case id
        case slug
        case title
        case postsCount = "posts_count"
        case categoryID = "category_id"
        case isPinned = "pinned"
        case isClosed = "closed"
        case isSolved = "has_accepted_answer"
        case createdAt = "created_at"
        case lastPostedAt = "last_posted_at"
        case viewCount = "views"
        case likeCount = "like_count"
        case postStream = "post_stream"
        case details
        case suggestedTopics = "suggested_topics"
        case relatedTopics = "related_topics"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        slug = try container.decodeIfPresent(String.self, forKey: .slug)
        title = try container.decode(String.self, forKey: .title)
        postsCount = try container.decode(Int.self, forKey: .postsCount)
        categoryID = try container.decodeIfPresent(Int.self, forKey: .categoryID)
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        isClosed = try container.decodeIfPresent(Bool.self, forKey: .isClosed) ?? false
        isSolved = try container.decodeIfPresent(Bool.self, forKey: .isSolved) ?? false
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        lastPostedAt = try container.decodeIfPresent(String.self, forKey: .lastPostedAt)
        viewCount = try container.decodeIfPresent(Int.self, forKey: .viewCount)
        likeCount = try container.decodeIfPresent(Int.self, forKey: .likeCount)
        postStream = try container.decode(PostStream.self, forKey: .postStream)
        details = try container.decodeIfPresent(Details.self, forKey: .details)
        suggestedTopics = try container.decodeIfPresent([SuggestedTopic].self, forKey: .suggestedTopics) ?? []
        relatedTopics = try container.decodeIfPresent([SuggestedTopic].self, forKey: .relatedTopics)
    }

    struct SuggestedTopic: Decodable {
        let id: Int
        let slug: String?
        let title: String
        let postsCount: Int
        let categoryID: Int?
        let isPinned: Bool?
        let isClosed: Bool?
        let isSolved: Bool?
        let lastPostedAt: String?
        let viewCount: Int?
        let posters: [Poster]?

        enum CodingKeys: String, CodingKey {
            case id
            case slug
            case title
            case postsCount = "posts_count"
            case categoryID = "category_id"
            case isPinned = "pinned"
            case isClosed = "closed"
            case isSolved = "has_accepted_answer"
            case lastPostedAt = "last_posted_at"
            case viewCount = "views"
            case posters
        }

        struct Poster: Decodable {
            let user: User
            let description: String?
            let extras: String?

            struct User: Decodable {
                let id: Int
                let username: String
                let name: String?
                let avatarTemplate: String?

                enum CodingKeys: String, CodingKey {
                    case id, username, name
                    case avatarTemplate = "avatar_template"
                }
            }

            var isLatestPoster: Bool? {
                guard let extras,
                      extras.split(whereSeparator: { $0.isWhitespace }).contains("latest") else {
                    return nil
                }
                return true
            }
        }

        var participants: [CommunityTopicParticipant] {
            var result: [CommunityTopicParticipant] = []
            var indexesByUserID: [Int: Int] = [:]
            for poster in posters ?? [] {
                if let index = indexesByUserID[poster.user.id] {
                    // Preserve the first identity, but retain a supplied latest role.
                    if poster.isLatestPoster == true, result[index].isLatestPoster != true {
                        let first = result[index]
                        result[index] = CommunityTopicParticipant(
                            userID: first.userID,
                            username: first.username,
                            displayName: first.displayName,
                            avatarTemplate: first.avatarTemplate,
                            isLatestPoster: true
                        )
                    }
                } else {
                    indexesByUserID[poster.user.id] = result.count
                    result.append(CommunityTopicParticipant(
                        userID: poster.user.id,
                        username: poster.user.username,
                        displayName: poster.user.name,
                        avatarTemplate: poster.user.avatarTemplate,
                        isLatestPoster: poster.isLatestPoster
                    ))
                }
            }
            return result
        }

        var communityTopic: CommunityTopic {
            CommunityTopic(
                id: id,
                title: title,
                postsCount: postsCount,
                slug: slug,
                categoryID: categoryID,
                isPinned: isPinned ?? false,
                isClosed: isClosed ?? false,
                isSolved: isSolved ?? false,
                lastPostedAt: DiscourseDateParser.parse(lastPostedAt),
                viewCount: viewCount,
                participants: participants
            )
        }
    }

    struct Details: Decodable {
        let canCreatePost: Bool?
        let canEdit: Bool?

        enum CodingKeys: String, CodingKey {
            case canCreatePost = "can_create_post"
            case canEdit = "can_edit"
        }
    }

    struct PostStream: Decodable {
        let posts: [Post]
        let stream: [Int]?

        private enum CodingKeys: String, CodingKey {
            case posts
            case stream
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            posts = try container.decode([Post].self, forKey: .posts)
            stream = try container.decodeIfPresent([Int].self, forKey: .stream)
        }

        struct Post: Decodable {
            let id: Int
            let cooked: String
            let raw: String?
            let username: String
            let name: String?
            let userTitle: String?
            let trustLevel: Int?
            let postNumber: Int?
            let version: Int?
            let createdAt: String?
            let updatedAt: String?
            let replyCount: Int?
            let reads: Int?
            let actionsSummary: [ActionSummary]?
            let linkCounts: [LinkCount]?
            let canBookmark: Bool?
            let bookmarked: Bool?
            let bookmarkID: Int?
            let canEdit: Bool?

            enum CodingKeys: String, CodingKey {
                case id
                case cooked
                case raw
                case username
                case name
                case userTitle = "user_title"
                case trustLevel = "trust_level"
                case postNumber = "post_number"
                case version
                case createdAt = "created_at"
                case updatedAt = "updated_at"
                case replyCount = "reply_count"
                case reads
                case actionsSummary = "actions_summary"
                case linkCounts = "link_counts"
                case canBookmark = "can_bookmark"
                case bookmarked
                case bookmarkID = "bookmark_id"
                case canEdit = "can_edit"
            }

            var communityPost: CommunityPost {
                let likeAction = actionsSummary?.first(where: { $0.id == 2 })
                return CommunityPost(
                    id: id,
                    cookedHTML: cooked,
                    rawBody: raw,
                    authorUsername: username,
                    postNumber: postNumber,
                    authorDisplayName: DiscourseTextNormalizer.nonEmpty(name),
                    authorTitle: DiscourseTextNormalizer.nonEmpty(userTitle),
                    authorTrustLevel: trustLevel,
                    revisionNumber: version,
                    createdAt: DiscourseDateParser.parse(createdAt),
                    updatedAt: DiscourseDateParser.parse(updatedAt),
                    replyCount: replyCount,
                    readCount: reads,
                    likeCount: likeAction?.count,
                    linkCount: linkCounts?.count,
                    canLike: likeAction?.canAct,
                    isLiked: likeAction?.acted,
                    canBookmark: canBookmark,
                    isBookmarked: bookmarked,
                    bookmarkID: bookmarkID,
                    canEdit: canEdit
                )
            }

            struct ActionSummary: Decodable {
                let id: Int
                let count: Int?
                let canAct: Bool?
                let acted: Bool?

                enum CodingKeys: String, CodingKey {
                    case id
                    case count
                    case canAct = "can_act"
                    case acted
                }
            }

            struct LinkCount: Decodable {
                let url: String?
            }
        }
    }
}

private enum DiscourseTextNormalizer {
    static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private enum DiscourseDateParser {
    static func parse(_ value: String?) -> Date? {
        guard let value else { return nil }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) {
            return date
        }

        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }
}

private struct TopicPostsResponse: Decodable {
    let postStream: TopicDetailResponse.PostStream

    enum CodingKeys: String, CodingKey {
        case postStream = "post_stream"
    }
}

private struct CreateTopicResponse: Decodable {
    let topicId: Int

    enum CodingKeys: String, CodingKey {
        case topicId = "topic_id"
    }
}
