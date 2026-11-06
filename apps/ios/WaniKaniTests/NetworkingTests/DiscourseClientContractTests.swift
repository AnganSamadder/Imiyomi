import Foundation
import XCTest
import WaniKaniCore

// These real-client contracts run in the OS-denied Core lane. URLProtocol
// supplies responses while production fixture guards remain in force.
final class DiscourseClientContractTests: XCTestCase {
    func test_fetchTopicPage_whenLatestPosterRoleDiffersFromServerOrder_preservesRolesAndServerOrder() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/latest.json")
            let json = #"{"users":[{"id":7,"username":"first-user","name":"First User","avatar_template":"/user_avatar/community.example.test/first-user/{size}/7.png"},{"id":9,"username":"recent-user","name":null,"avatar_template":"/user_avatar/community.example.test/recent-user/{size}/9.png"}],"topic_list":{"topics":[{"id":42,"title":"Dense feed topic","posts_count":4,"excerpt":"Welcome <strong>reader</strong>.","posters":[{"user_id":7,"description":"Original Poster"},{"user_id":404,"description":"Missing User"},{"user_id":9,"description":"Frequent Poster"},{"user_id":9,"description":"Most Recent Poster"}]}]}}"#
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(json.utf8)
            )
        }
        let sut = DiscourseReadAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let page = try await sut.fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        let topic = try XCTUnwrap(page.topics.first)

        XCTAssertEqual(topic.participants.map(\.userID), [7, 9])
        XCTAssertEqual(topic.participants.map(\.username), ["first-user", "recent-user"])
        XCTAssertEqual(topic.participants.map(\.isLatestPoster), [false, true])
        XCTAssertEqual(topic.participants.first?.displayName, "First User")
        XCTAssertEqual(
            topic.participants.first?.avatarTemplate,
            "/user_avatar/community.example.test/first-user/{size}/7.png"
        )
        XCTAssertEqual(topic.excerptHTML, "Welcome <strong>reader</strong>.")
    }

    func test_fetchTopic_whenSevenRelatedTopicsArePresent_preservesEveryPostAndCanonicalSlug() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/t/9001.json")
            let posts = (8001...8006).map { ["id": $0, "cooked": "<p>Fixture post</p>", "username": "fixture-reader"] as [String: Any] }
            let related = (1...7).map { ["id": 9100 + $0, "title": "Related \($0)", "slug": "fixture-related-\($0)", "posts_count": 1] as [String: Any] }
            let data = try JSONSerialization.data(withJSONObject: [
                "id": 9001, "title": "Fixture navigation and links", "slug": "fixture-navigation-and-links",
                "posts_count": 6, "post_stream": ["stream": Array(8001...8006), "posts": posts],
                "related_topics": related
            ])
            return (HTTPURLResponse(url: try XCTUnwrap(request.url), statusCode: 200, httpVersion: nil, headerFields: nil)!, data)
        }
        let client = DiscourseReadAPIClient(baseURL: URL(string: "https://community.example.test")!, session: session)
        let detail = try await client.fetchTopic(id: 9001)
        XCTAssertEqual(detail.topic.slug, "fixture-navigation-and-links")
        XCTAssertEqual(detail.posts.map(\.id), Array(8001...8006))
        XCTAssertEqual(detail.relatedTopics.map(\.id), Array(9101...9107))
        XCTAssertEqual(detail.relatedTopics.compactMap(\.slug), (1...7).map { "fixture-related-\($0)" })
    }

    func test_fetchTopicPage_whenOfficialFeedMetadataIsPresent_preservesNativeRowFields() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/latest.json")
            let json = #"{"topic_list":{"topics":[{"id":42,"title":"Dense feed topic","posts_count":4,"slug":"dense-feed-topic","category_id":7,"pinned":true,"closed":true,"has_accepted_answer":true,"created_at":"2026-08-19T14:30:00.000Z","last_posted_at":"2026-08-20T18:45:00.000Z","views":1250,"like_count":8}]}}"#
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(json.utf8)
            )
        }
        let sut = DiscourseReadAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let page = try await sut.fetchTopicPage(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        let topic = try XCTUnwrap(page.topics.first)

        XCTAssertEqual(topic.categoryID, 7)
        XCTAssertTrue(topic.isPinned)
        XCTAssertTrue(topic.isClosed)
        XCTAssertTrue(topic.isSolved)
        XCTAssertEqual(topic.viewCount, 1_250)
        XCTAssertEqual(topic.likeCount, 8)
        XCTAssertEqual(
            try XCTUnwrap(topic.createdAt).timeIntervalSince1970,
            1_787_149_800,
            accuracy: 0.001
        )
        XCTAssertEqual(
            try XCTUnwrap(topic.lastPostedAt).timeIntervalSince1970,
            1_787_251_500,
            accuracy: 0.001
        )
    }

    func test_fetchCategories_whenServerProvidesCatalogMetadata_preservesVisibleStructure() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/categories.json")
            let json = #"{"category_list":{"categories":[{"id":10,"name":"Parent","slug":"parent","description_text":"Parent discussions.","color":"F100A1","topic_count":99,"topics_all_time":15900,"topics_week":13,"topics":[{"id":701,"title":"Pinned guidance","slug":"pinned-guidance","posts_count":4,"pinned":true,"closed":false,"last_posted_at":"2026-08-31T13:45:00.000Z"},{"id":702,"title":"Recent discussion","slug":"recent-discussion","posts_count":2,"pinned":false,"closed":true,"last_posted_at":"2026-09-01T12:00:00.000Z"}]},{"id":42,"name":"Fixture Journals","slug":"fixture-journals","parent_category_id":10,"description_text":"Keep a journal.","color":"0E76BD","topic_count":8,"topics_week":3}]}}"#
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(json.utf8)
            )
        }
        let sut = DiscourseReadAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let categories = try await sut.fetchCategories()

        XCTAssertEqual(
            categories,
            [
                CommunityCategory(
                    id: 10,
                    name: "Parent",
                    slug: "parent",
                    descriptionText: "Parent discussions.",
                    colorHex: "F100A1",
                    topicCount: 15_900,
                    topicsPerWeek: 13,
                    catalogTopics: [
                        CommunityTopic(
                            id: 701,
                            title: "Pinned guidance",
                            postsCount: 4,
                            slug: "pinned-guidance",
                            categoryID: 10,
                            isPinned: true,
                            lastPostedAt: Date(timeIntervalSince1970: 1_788_183_900)
                        ),
                        CommunityTopic(
                            id: 702,
                            title: "Recent discussion",
                            postsCount: 2,
                            slug: "recent-discussion",
                            categoryID: 10,
                            isClosed: true,
                            lastPostedAt: Date(timeIntervalSince1970: 1_788_264_000)
                        )
                    ]
                ),
                CommunityCategory(
                    id: 42,
                    name: "Fixture Journals",
                    slug: "fixture-journals",
                    parentCategoryID: 10,
                    descriptionText: "Keep a journal.",
                    colorHex: "0E76BD",
                    topicCount: 8,
                    topicsPerWeek: 3
                )
            ]
        )
    }

    func test_fetchCategoryTopics_usesExactUnauthenticatedGetRoute() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/c/42/show.json")
            XCTAssertNil(request.url?.query)
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertNil(request.httpBody)
            XCTAssertNil(request.httpBodyStream)
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertNil(request.value(forHTTPHeaderField: "User-Api-Key"))
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"topic_list":{"topics":[]}}"#.utf8)
            )
        }
        let sut = DiscourseReadAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let page = try await sut.fetchTopicPage(
            feed: .latest,
            categoryId: 42,
            continuation: nil
        )

        XCTAssertTrue(page.topics.isEmpty)
        XCTAssertNil(page.continuation)
    }

    func test_searchCommunity_forEveryOfficialScope_preservesScopeSpecificRequestAndResultFamily() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/search/query.json")
            let items = URLComponents(url: try XCTUnwrap(request.url), resolvingAgainstBaseURL: false)?.queryItems
            XCTAssertEqual(items?.first(where: { $0.name == "q" })?.value, "dashboard")
            XCTAssertEqual(items?.first(where: { $0.name == "include_blurbs" })?.value, "true")
            let searchType = items?.first(where: { $0.name == "search_type" })?.value

            let json: String
            switch searchType {
            case nil:
                json = #"{"grouped_search_result":{"post_ids":[101],"category_ids":[],"user_ids":[]},"posts":[{"id":101,"topic_id":10,"username":"alice","name":"Alice","avatar_template":"/user_avatar/community.example.test/alice/{size}/1.png","created_at":"2026-08-20T12:00:00.000Z","post_number":2,"blurb":"The <span class=\"search-highlight\">dashboard</span> changed."}],"topics":[{"id":10,"title":"New dashboard","posts_count":4,"category_id":2}],"categories":[{"id":1,"name":"WaniKani","slug":"wanikani","color":"F59E0B"},{"id":2,"name":"Feedback","slug":"feedback","color":"0EA5E9","parent_category_id":1}],"users":[]}"#
            case "categories_tags":
                json = #"{"grouped_search_result":{"post_ids":[],"category_ids":[1],"user_ids":[]},"posts":[],"topics":[],"categories":[{"id":1,"name":"WaniKani","slug":"wanikani","color":"F59E0B","description":"Discuss the service."}],"users":[]}"#
            case "users":
                json = #"{"grouped_search_result":{"post_ids":[],"category_ids":[],"user_ids":[7]},"posts":[],"topics":[],"categories":[],"users":[{"id":7,"username":"koichi","name":"Koichi","avatar_template":"/user_avatar/community.example.test/koichi/{size}/7.png"}]}"#
            default:
                return (
                    HTTPURLResponse(url: try XCTUnwrap(request.url), statusCode: 400, httpVersion: nil, headerFields: nil)!,
                    Data()
                )
            }
            return (
                HTTPURLResponse(url: try XCTUnwrap(request.url), statusCode: 200, httpVersion: nil, headerFields: nil)!,
                Data(json.utf8)
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let topics = try await sut.searchCommunity(query: "  dashboard  ", scope: .topicsAndPosts)
        let categories = try await sut.searchCommunity(query: "dashboard", scope: .categories)
        let users = try await sut.searchCommunity(query: "dashboard", scope: .users)

        guard case .topicsAndPosts(let topicMatches) = topics else {
            return XCTFail("Expected Topics/posts results")
        }
        XCTAssertEqual(topicMatches.map(\.id), ["post-101"])
        XCTAssertEqual(topicMatches.first?.topic.title, "New dashboard")
        XCTAssertEqual(topicMatches.first?.authorUsername, "alice")
        XCTAssertEqual(topicMatches.first?.categoryName, "Feedback")
        XCTAssertEqual(topicMatches.first?.parentCategoryName, "WaniKani")
        XCTAssertEqual(topicMatches.first?.excerptHTML, "The <span class=\"search-highlight\">dashboard</span> changed.")

        guard case .categories(let categoryMatches) = categories else {
            return XCTFail("Expected Categories results")
        }
        XCTAssertEqual(categoryMatches.map(\.name), ["WaniKani"])
        XCTAssertEqual(categoryMatches.first?.colorHex, "F59E0B")

        guard case .users(let userMatches) = users else {
            return XCTFail("Expected Users results")
        }
        XCTAssertEqual(userMatches.map(\.username), ["koichi"])
        XCTAssertEqual(userMatches.first?.displayName, "Koichi")
    }

    func test_advancedSearch_whenDispatched_encodesComposedQueryItemsInStableOrder() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/search/query.json")
            let items = try XCTUnwrap(
                URLComponents(url: XCTUnwrap(request.url), resolvingAgainstBaseURL: false)?.queryItems
            )
            XCTAssertEqual(
                items,
                [
                    URLQueryItem(
                        name: "q",
                        value: "kanji study category:japanese-language in:first with:images in:title status:open @koichi before:2026-08-20 min_posts:2 max_posts:10 min_views:100 max_views:5000 order:latest_topic"
                    ),
                    URLQueryItem(name: "include_blurbs", value: "true")
                ]
            )
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(
                    #"{"grouped_search_result":{"post_ids":[],"category_ids":[],"user_ids":[]},"posts":[],"topics":[],"categories":[],"users":[]}"#.utf8
                )
            )
        }
        let client = DiscourseReadAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )
        let request = try CommunityAdvancedSearchFilters(
            category: CommunitySearchCategoryFilter(id: 7, slug: "japanese-language"),
            topicPostFilters: [.titleOnly, .firstPost, .includesImages],
            topicLocation: .open,
            authorInput: "koichi",
            postedDateRelation: .before,
            postedDateInput: "2026-08-20",
            postCount: .init(minimum: "2", maximum: "10"),
            viewCount: .init(minimum: "100", maximum: "5000")
        ).validatedRequest(
            query: "kanji study",
            scope: .topicsAndPosts,
            sort: .latestTopic
        )

        let results = try await client.searchCommunity(request: request)

        XCTAssertEqual(results, .topicsAndPosts([]))
    }

    func test_searchCommunityPage_whenFullPageResponseHasMoreResults_preservesServerMetadata() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/search.json")
            let items = try XCTUnwrap(
                URLComponents(url: XCTUnwrap(request.url), resolvingAgainstBaseURL: false)?.queryItems
            )
            XCTAssertEqual(
                items,
                [
                    URLQueryItem(name: "q", value: "kanji in:title"),
                    URLQueryItem(name: "page", value: "2")
                ]
            )
            let json = #"{"grouped_search_result":{"post_ids":[101],"category_ids":[],"user_ids":[],"more_full_page_results":true},"posts":[{"id":101,"topic_id":10,"username":"alice","post_number":2,"blurb":"Kanji"}],"topics":[{"id":10,"title":"Kanji study","posts_count":4}],"categories":[],"users":[]}"#
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(json.utf8)
            )
        }
        let client = DiscourseReadAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )
        let request = CommunityAdvancedSearchRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            topicPostFilters: [.titleOnly]
        )

        let page = try await client.searchCommunityPage(request: request, page: 2)

        XCTAssertEqual(page.page, 2)
        XCTAssertTrue(page.hasMoreResults)
        XCTAssertEqual(page.results.count, 1)
    }

    func test_searchCommunity_whenGroupedIdentityReferencesMissingPayload_rejectsMalformedResponse() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            let data = Data(
                #"{"grouped_search_result":{"post_ids":[],"category_ids":[],"user_ids":[99]},"posts":[],"topics":[],"categories":[],"users":[]}"#.utf8
            )
            return (
                HTTPURLResponse(url: try XCTUnwrap(request.url), statusCode: 200, httpVersion: nil, headerFields: nil)!,
                data
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        do {
            _ = try await sut.searchCommunity(query: "missing", scope: .users)
            XCTFail("Expected malformed scoped search response to fail")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, .decodeFailure)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_searchCommunity_whenQueryIsBlank_rejectsBeforeTransport() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTFail("Blank search unexpectedly reached transport: \(request)")
            throw DiscourseError.transport
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        do {
            _ = try await sut.searchCommunity(query: "  \n  ", scope: .topicsAndPosts)
            XCTFail("Expected blank query to be rejected")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, .invalidSearchQuery)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_fetchTopicPage_whenTopRequested_forwardsServerContinuation() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/top.json")
            XCTAssertEqual(
                URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "period" })?.value,
                "weekly"
            )
            let data = Data(
                #"{"topic_list":{"more_topics_url":"/top?period=weekly&page=1","topics":[{"id":70,"title":"Top this week","posts_count":12}]}}"#.utf8
            )
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                data
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let page = try await sut.fetchTopicPage(
            feed: .top(.weekly),
            categoryId: nil,
            continuation: nil
        )

        XCTAssertEqual(page.topics.map(\.id), [70])
        XCTAssertEqual(page.continuation?.value, "/top?period=weekly&page=1")
    }

    func test_fetchTopicPage_whenContinuationIsExternal_rejectsBeforeTransport() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTFail("External continuation must be rejected before URL loading: \(request)")
            throw URLError(.badURL)
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        do {
            _ = try await sut.fetchTopicPage(
                feed: .latest,
                categoryId: nil,
                continuation: CommunityPageContinuation(value: "https://attacker.example/latest?page=1")
            )
            XCTFail("Expected an invalid URL error")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, .invalidURL)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_fetchTopicPage_whenContinuationIsRelative_normalizesJSONPathAndPreservesQuery() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/top.json")
            let queryItems = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems
            XCTAssertEqual(queryItems?.first(where: { $0.name == "period" })?.value, "weekly")
            XCTAssertEqual(queryItems?.first(where: { $0.name == "page" })?.value, "1")
            XCTAssertEqual(queryItems?.first(where: { $0.name == "ascending" })?.value, "false")
            let data = Data(
                #"{"topic_list":{"more_topics_url":null,"topics":[{"id":71,"title":"Next top topic","posts_count":3}]}}"#.utf8
            )
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                data
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let page = try await sut.fetchTopicPage(
            feed: .top(.weekly),
            categoryId: nil,
            continuation: CommunityPageContinuation(
                value: "/top?period=weekly&page=1&ascending=false"
            )
        )

        XCTAssertEqual(page.topics.map(\.id), [71])
        XCTAssertNil(page.continuation)
    }

    func test_fetchTopic_whenPostStreamOmitsPosts_preservesAuthoritativePostOrder() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/t/42.json")
            let data = Data(
                #"{"id":42,"title":"Welcome","posts_count":3,"post_stream":{"stream":[101,102,103],"posts":[{"id":101,"cooked":"<p>First</p>","username":"first"}]}}"#.utf8
            )
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                data
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let detail = try await sut.fetchTopic(id: 42)

        XCTAssertEqual(detail.posts.map(\.id), [101])
        XCTAssertEqual(detail.orderedPostIDs, [101, 102, 103])
    }

    func test_fetchTopic_whenTopRepliesRequested_usesServerSummaryFilterAndPreservesRankedOrder() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/t/42.json")
            let items = URLComponents(
                url: try XCTUnwrap(request.url),
                resolvingAgainstBaseURL: false
            )?.queryItems
            XCTAssertEqual(items, [URLQueryItem(name: "filter", value: "summary")])
            let data = Data(
                #"{"id":42,"title":"Welcome","posts_count":9,"post_stream":{"stream":[101,102,103,104,105,106,107,108,109],"posts":[{"id":101,"cooked":"<p>First</p>","username":"first","post_number":1},{"id":108,"cooked":"<p>Ranked first</p>","username":"eight","post_number":8},{"id":104,"cooked":"<p>Ranked second</p>","username":"four","post_number":4}]}}"#.utf8
            )
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                data
            )
        }
        let sut = DiscourseReadAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let detail = try await sut.fetchTopic(id: 42, filter: .topReplies)

        XCTAssertEqual(detail.posts.map(\.id), [101, 108, 104])
        XCTAssertEqual(detail.posts.compactMap(\.postNumber), [1, 8, 4])
        XCTAssertEqual(detail.orderedPostIDs, [101, 108, 104])
    }

    func test_fetchTopic_whenOfficialMetadataIsPresent_preservesVisibleTopicAndPostStatus() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/t/42.json")
            let data = Data(
                #"{"id":42,"title":"Welcome","posts_count":1,"category_id":7,"pinned":true,"closed":false,"has_accepted_answer":true,"views":120,"like_count":8,"created_at":"2026-08-19T14:30:00.000Z","last_posted_at":"2026-08-20T18:45:00.000Z","post_stream":{"stream":[101],"posts":[{"id":101,"cooked":"<p>First</p>","username":"first","name":"First Author","user_title":"Level 60","trust_level":3,"post_number":4,"version":4,"created_at":"2026-08-19T14:31:00.000Z","updated_at":"2026-08-20T10:00:00.000Z","reply_count":2,"reads":99,"actions_summary":[{"id":3,"can_act":true},{"id":2,"count":5}],"link_counts":[{"url":"https://example.test/one","clicks":3},{"url":"https://example.test/two","clicks":1}]}]}}"#.utf8
            )
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                data
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let detail = try await sut.fetchTopic(id: 42)

        XCTAssertEqual(detail.topic.categoryID, 7)
        XCTAssertTrue(detail.topic.isPinned)
        XCTAssertFalse(detail.topic.isClosed)
        XCTAssertTrue(detail.topic.isSolved)
        XCTAssertEqual(detail.topic.viewCount, 120)
        XCTAssertEqual(detail.topic.likeCount, 8)
        XCTAssertEqual(
            try XCTUnwrap(detail.topic.createdAt).timeIntervalSince1970,
            1_787_149_800,
            accuracy: 0.001
        )
        XCTAssertEqual(
            try XCTUnwrap(detail.topic.lastPostedAt).timeIntervalSince1970,
            1_787_251_500,
            accuracy: 0.001
        )
        XCTAssertEqual(detail.posts[0].postNumber, 4)
        XCTAssertEqual(detail.posts[0].authorDisplayName, "First Author")
        XCTAssertEqual(detail.posts[0].authorTitle, "Level 60")
        XCTAssertEqual(detail.posts[0].authorTrustLevel, 3)
        XCTAssertEqual(detail.posts[0].revisionNumber, 4)
        XCTAssertEqual(detail.posts[0].editCount, 3)
        XCTAssertTrue(detail.posts[0].isEdited)
        XCTAssertEqual(
            try XCTUnwrap(detail.posts[0].createdAt).timeIntervalSince1970,
            1_787_149_860,
            accuracy: 0.001
        )
        XCTAssertEqual(
            try XCTUnwrap(detail.posts[0].updatedAt).timeIntervalSince1970,
            1_787_220_000,
            accuracy: 0.001
        )
        XCTAssertEqual(detail.posts[0].replyCount, 2)
        XCTAssertEqual(detail.posts[0].readCount, 99)
        XCTAssertEqual(detail.posts[0].likeCount, 5)
        XCTAssertEqual(detail.posts[0].linkCount, 2)
    }

    func test_fetchTopic_whenSuggestedTopicsArePresent_preservesServerOrderAndCanonicalSlugs() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            let data = Data(
                #"{"id":42,"slug":"welcome","title":"Welcome","posts_count":1,"post_stream":{"stream":[101],"posts":[{"id":101,"cooked":"<p>First</p>","username":"first","post_number":1}]},"suggested_topics":[{"id":70,"slug":"first-related","title":"First related","posts_count":4,"category_id":10},{"id":71,"slug":"second-related","title":"Second related","posts_count":9,"category_id":11}]}"#.utf8
            )
            return (
                HTTPURLResponse(url: try XCTUnwrap(request.url), statusCode: 200, httpVersion: nil, headerFields: nil)!,
                data
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let detail = try await sut.fetchTopic(id: 42)

        XCTAssertEqual(detail.topic.slug, "welcome")
        XCTAssertEqual(detail.relatedTopics.map(\.id), [70, 71])
        XCTAssertEqual(detail.relatedTopics.map(\.slug), ["first-related", "second-related"])
        XCTAssertEqual(detail.relatedTopics.map(\.postsCount), [4, 9])
    }

    func test_fetchTopicPosts_whenIDsRequested_usesLocalTopicEndpointAndPreservesQueryOrder() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/t/42/posts.json")
            let queryItems = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems
            XCTAssertEqual(
                queryItems?.filter { $0.name == "post_ids[]" }.compactMap(\.value),
                ["102", "103"]
            )
            let data = Data(
                #"{"post_stream":{"posts":[{"id":103,"cooked":"<p>Third</p>","username":"third","name":"Third Author","user_title":"Regular","trust_level":2,"post_number":3,"version":2,"created_at":"2026-08-20T16:00:00.000Z","updated_at":"2026-08-20T17:00:00.000Z","reply_count":1,"reads":40,"actions_summary":[{"id":3,"can_act":true},{"id":2,"count":4}],"link_counts":[{"url":"https://example.test/three"}]},{"id":102,"cooked":"<p>Second</p>","username":"second","name":"  ","user_title":"\n","version":1}]}}"#.utf8
            )
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                data
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let posts = try await sut.fetchTopicPosts(topicID: 42, postIDs: [102, 103])

        XCTAssertEqual(posts.map(\.id), [103, 102])
        XCTAssertEqual(posts[0].postNumber, 3)
        XCTAssertEqual(posts[0].authorDisplayName, "Third Author")
        XCTAssertEqual(posts[0].authorTitle, "Regular")
        XCTAssertEqual(posts[0].authorTrustLevel, 2)
        XCTAssertEqual(posts[0].revisionNumber, 2)
        XCTAssertEqual(posts[0].editCount, 1)
        XCTAssertTrue(posts[0].isEdited)
        XCTAssertNotNil(posts[0].createdAt)
        XCTAssertNotNil(posts[0].updatedAt)
        XCTAssertEqual(posts[0].replyCount, 1)
        XCTAssertEqual(posts[0].readCount, 40)
        XCTAssertEqual(posts[0].likeCount, 4)
        XCTAssertEqual(posts[0].linkCount, 1)
        XCTAssertNil(posts[1].postNumber)
        XCTAssertNil(posts[1].authorDisplayName)
        XCTAssertNil(posts[1].authorTitle)
        XCTAssertEqual(posts[1].revisionNumber, 1)
        XCTAssertEqual(posts[1].editCount, 0)
        XCTAssertFalse(posts[1].isEdited)
        XCTAssertNil(posts[1].likeCount)
    }

    func test_reply_whenAuthenticated_preservesExactTopicPostAndRawBody() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/posts.json")
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Api-Key"), "fixture-community-token")
            let body = try XCTUnwrap(try discourseClientContractRequestBody(from: request))
            let payload = try XCTUnwrap(
                JSONSerialization.jsonObject(with: body) as? [String: Any]
            )
            XCTAssertEqual(payload["topic_id"] as? Int, 71904)
            XCTAssertEqual(payload["reply_to_post_number"] as? Int, 3)
            XCTAssertEqual(payload["raw"] as? String, "First line\n\nSecond line")
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"id":123}"#.utf8)
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            authStore: InMemoryCommunityAuthSessionStore(token: "fixture-community-token"),
            requestPolicy: .allowAll
        )

        try await sut.reply(
            topicId: 71904,
            replyToPostNumber: 3,
            raw: "First line\n\nSecond line"
        )
    }

    func test_editTopicMetadata_whenAuthenticated_preservesExactMethodPathAndBody() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "PUT")
            XCTAssertEqual(request.url?.path, "/t/71904.json")
            XCTAssertEqual(request.url?.query, nil)
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Api-Key"), "fixture-community-token")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            let body = try XCTUnwrap(try discourseClientContractRequestBody(from: request))
            let payload = try XCTUnwrap(
                JSONSerialization.jsonObject(with: body) as? [String: Any]
            )
            XCTAssertEqual(Set(payload.keys), ["title", "category_id"])
            XCTAssertEqual(payload["title"] as? String, "Exact topic title")
            XCTAssertTrue(payload["category_id"] is NSNull)
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"success":"OK"}"#.utf8)
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            authStore: InMemoryCommunityAuthSessionStore(token: "fixture-community-token"),
            requestPolicy: .allowAll
        )

        try await sut.editTopicMetadata(
            topicId: 71904,
            title: "Exact topic title",
            categoryId: nil
        )
    }

    func test_likeAndUnlike_whenAuthenticated_useInversePostActionContracts() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        let requestQueue = DispatchQueue(label: "CommunityLikeContract.requests")
        var requests: [URLRequest] = []
        DiscourseClientContractURLProtocol.requestHandler = { request in
            let capturedRequest = try discourseClientContractRequestWithMaterializedBody(request)
            requestQueue.sync { requests.append(capturedRequest) }
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"actions_summary":[{"id":2,"count":1}]}"#.utf8)
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            authStore: InMemoryCommunityAuthSessionStore(token: "fixture-community-token"),
            requestPolicy: .allowAll
        )

        try await sut.like(postId: 301)
        try await sut.unlike(postId: 301)

        let captured = requestQueue.sync { requests }
        XCTAssertEqual(captured.map(\.httpMethod), ["POST", "DELETE"])
        XCTAssertEqual(captured.map { $0.url?.path }, ["/post_actions.json", "/post_actions/301.json"])
        for request in captured {
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Api-Key"), "fixture-community-token")
            let body = try XCTUnwrap(request.httpBody)
            let payload = try XCTUnwrap(
                JSONSerialization.jsonObject(with: body) as? [String: Any]
            )
            XCTAssertEqual(payload["post_action_type_id"] as? Int, 2)
        }
        let createBody = try XCTUnwrap(captured.first?.httpBody)
        let createPayload = try XCTUnwrap(
            JSONSerialization.jsonObject(with: createBody) as? [String: Any]
        )
        XCTAssertEqual(createPayload["id"] as? Int, 301)
    }

    func test_bookmarkAndUnbookmark_whenAuthenticated_useBookmarkResourceIdentity() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        let requestQueue = DispatchQueue(label: "CommunityBookmarkContract.requests")
        var requests: [URLRequest] = []
        DiscourseClientContractURLProtocol.requestHandler = { request in
            let capturedRequest = try discourseClientContractRequestWithMaterializedBody(request)
            let requestIndex = requestQueue.sync {
                requests.append(capturedRequest)
                return requests.count
            }
            let responseBody = requestIndex == 1
                ? Data(#"{"success":"OK","id":901}"#.utf8)
                : Data(#"{"success":"OK"}"#.utf8)
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                responseBody
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            authStore: InMemoryCommunityAuthSessionStore(token: "fixture-community-token"),
            requestPolicy: .allowAll
        )

        let bookmark = try await sut.createBookmark(postId: 301)
        try await sut.deleteBookmark(bookmarkId: bookmark.id)

        XCTAssertEqual(bookmark, CommunityBookmark(id: 901, postID: 301))
        let captured = requestQueue.sync { requests }
        XCTAssertEqual(captured.map(\.httpMethod), ["POST", "DELETE"])
        XCTAssertEqual(captured.map { $0.url?.path }, ["/bookmarks.json", "/bookmarks/901.json"])
        let createBody = try XCTUnwrap(captured.first?.httpBody)
        let createPayload = try XCTUnwrap(
            JSONSerialization.jsonObject(with: createBody) as? [String: Any]
        )
        XCTAssertEqual(createPayload["bookmarkable_id"] as? Int, 301)
        XCTAssertEqual(createPayload["bookmarkable_type"] as? String, "Post")
        XCTAssertNil(captured.last?.httpBody)
    }

    func test_fetchTopic_whenCurrentUserActionFieldsExist_preservesCapabilitiesAndBookmarkIdentity() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            let json = #"{"id":42,"title":"Action state","posts_count":1,"details":{"can_create_post":true},"post_stream":{"stream":[301],"posts":[{"id":301,"cooked":"<p>Body</p>","username":"fixture","actions_summary":[{"id":2,"count":4,"can_act":true,"acted":true}],"can_bookmark":true,"bookmarked":true,"bookmark_id":901}]}}"#
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(json.utf8)
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let detail = try await sut.fetchTopic(id: 42)
        let post = try XCTUnwrap(detail.posts.first)

        XCTAssertEqual(detail.canReply, true)
        XCTAssertEqual(post.canLike, true)
        XCTAssertEqual(post.isLiked, true)
        XCTAssertEqual(post.likeCount, 4)
        XCTAssertEqual(post.canBookmark, true)
        XCTAssertEqual(post.isBookmarked, true)
        XCTAssertEqual(post.bookmarkID, 901)
    }

    func test_mutationTransportAndUncertainResponses_neverBecomeBlindlyRetryable() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            authStore: InMemoryCommunityAuthSessionStore(token: "fixture-community-token"),
            requestPolicy: .allowAll
        )

        DiscourseClientContractURLProtocol.requestHandler = { _ in throw URLError(.networkConnectionLost) }
        await assertDiscourseError(.responseLost) { try await sut.like(postId: 301) }

        DiscourseClientContractURLProtocol.requestHandler = { request in
            (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 503,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data()
            )
        }
        await assertDiscourseError(.responseLost) { try await sut.unlike(postId: 301) }

        DiscourseClientContractURLProtocol.requestHandler = { request in
            (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"success":"OK"}"#.utf8)
            )
        }
        await assertDiscourseError(.responseLost) {
            _ = try await sut.createBookmark(postId: 301)
        }
    }

    @MainActor
    func test_discourseReadClient_constructionCannotExpressMutationAndSendsOnlyGET() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DiscourseClientContractURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            DiscourseClientContractURLProtocol.requestHandler = nil
        }
        DiscourseClientContractURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertNil(request.httpBody)
            XCTAssertNil(request.value(forHTTPHeaderField: "User-Api-Key"))
            let data = Data(#"{"category_list":{"categories":[]}}"#.utf8)
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                data
            )
        }
        let sut = DiscourseReadAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        XCTAssertFalse((sut as Any) is any DiscourseMutationAPIClientProtocol)
        let repository: any CommunityRepositoryProtocol = CommunityRepository(apiClient: sut)
        XCTAssertFalse(repository is any CommunityMutationRepositoryProtocol)
        let categories = try await sut.fetchCategories()
        XCTAssertEqual(categories, [])
    }

    private func assertDiscourseError(
        _ expected: DiscourseError,
        operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            XCTFail("Expected \(expected)")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, expected)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}

private func discourseClientContractRequestWithMaterializedBody(_ request: URLRequest) throws -> URLRequest {
    let body = try discourseClientContractRequestBody(from: request)
    var capturedRequest = request
    capturedRequest.httpBodyStream = nil
    capturedRequest.httpBody = body
    return capturedRequest
}

private func discourseClientContractRequestBody(from request: URLRequest) throws -> Data? {
    if let body = request.httpBody {
        return body
    }
    guard let stream = request.httpBodyStream else {
        return nil
    }

    stream.open()
    defer { stream.close() }

    var body = Data()
    var buffer = [UInt8](repeating: 0, count: 1_024)
    while true {
        let count = stream.read(&buffer, maxLength: buffer.count)
        if count > 0 {
            body.append(contentsOf: buffer.prefix(count))
        } else if count == 0 {
            return body
        } else {
            throw stream.streamError ?? URLError(.cannotDecodeContentData)
        }
    }
}

private final class DiscourseClientContractURLProtocol: URLProtocol {
    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        return true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        return request
    }

    override func startLoading() {
        guard let handler = DiscourseClientContractURLProtocol.requestHandler else {
            XCTFail("No request handler set")
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
