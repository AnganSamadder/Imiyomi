import XCTest
@testable import WaniKani
import WaniKaniCore
import SwiftUI
import UIKit

final class CommunityRepositoryTests: XCTestCase {
    func test_topicRowParticipantDensity_preservesLatestPosterAtCompactAndExpandedRowsAtRegularWidth() {
        XCTAssertEqual(
            CommunityTopicRowParticipantDensityPolicy.visibleCount(
                availableCount: 7,
                horizontalSizeClass: .compact,
                dynamicTypeSize: .large
            ),
            1
        )
        XCTAssertEqual(
            CommunityTopicRowParticipantDensityPolicy.visibleCount(
                availableCount: 7,
                horizontalSizeClass: .regular,
                dynamicTypeSize: .large
            ),
            5
        )
        XCTAssertEqual(
            CommunityTopicRowParticipantDensityPolicy.visibleCount(
                availableCount: 7,
                horizontalSizeClass: .regular,
                dynamicTypeSize: .accessibility2
            ),
            1
        )
        XCTAssertEqual(
            CommunityTopicRowParticipantDensityPolicy.visibleCount(
                availableCount: 0,
                horizontalSizeClass: .compact,
                dynamicTypeSize: .large
            ),
            0
        )
    }

    func test_communitySectionLayoutPolicy_preservesDefaultRowAndAdaptsAccessibilitySizes() {
        XCTAssertEqual(
            CommunitySectionLayoutPolicy.layout(for: .large),
            .horizontalScroller
        )
        XCTAssertEqual(
            CommunitySectionLayoutPolicy.layout(for: .accessibility2),
            .verticalStack
        )
    }

    func test_communityTopPeriodPresentation_whenClockIsFixed_matchesOfficialOrderLabelsAndRanges() throws {
        let calendar = fixedCommunityCalendar()
        let referenceDate = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 8, day: 21))
        )

        XCTAssertEqual(
            CommunityTopPeriodPresentation.officialOrder,
            [.all, .yearly, .quarterly, .monthly, .weekly, .daily]
        )

        let presentations = CommunityTopPeriodPresentation.officialOrder.map {
            CommunityTopPeriodPresentation(
                period: $0,
                referenceDate: referenceDate,
                calendar: calendar
            )
        }

        XCTAssertEqual(
            presentations.map(\.title),
            ["All time", "Year", "Quarter", "Month", "Week", "Today"]
        )
        XCTAssertEqual(
            presentations.map(\.dateDisclosure),
            [
                nil,
                "AUG 21, 2025 – AUG 21, 2026",
                "MAY 21 – AUG 21",
                "JUL 21 – AUG 21",
                "AUG 15 – AUG 21",
                "AUGUST 21ST"
            ]
        )
        XCTAssertEqual(
            presentations.map(\.accessibilityLabel),
            [
                "All time",
                "Year, AUG 21, 2025 – AUG 21, 2026",
                "Quarter, MAY 21 – AUG 21",
                "Month, JUL 21 – AUG 21",
                "Week, AUG 15 – AUG 21",
                "Today, AUGUST 21ST"
            ]
        )
    }

    func test_officialCalendar_whenUsingProductionDefaults_isGregorianInCurrentTimeZone() {
        let calendar = CommunityTopPeriodPresentation.officialCalendar()

        XCTAssertEqual(calendar.identifier, .gregorian)
        XCTAssertEqual(calendar.timeZone, .current)
        XCTAssertEqual(calendar.locale?.identifier, "en_US_POSIX")
    }

    func test_communityTopPeriodPresentation_whenCalendarIsOmitted_usesOfficialGregorianCalendar() throws {
        let calendar = CommunityTopPeriodPresentation.officialCalendar()
        let referenceDate = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 8, day: 21))
        )

        let presentation = CommunityTopPeriodPresentation(
            period: .yearly,
            referenceDate: referenceDate
        )

        XCTAssertEqual(presentation.dateDisclosure, "AUG 21, 2025 – AUG 21, 2026")
    }

    func test_communityTopPeriodPresentation_whenRangesCrossCalendarBoundaries_preservesExactDates() throws {
        let calendar = fixedCommunityCalendar()
        let januaryReference = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 1, day: 2))
        )
        let weeklyReference = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 1, day: 3))
        )
        let quarterlyReference = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 2, day: 28))
        )
        let leapDayReference = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2024, month: 2, day: 29))
        )
        let endOfMonthReference = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2024, month: 3, day: 31))
        )

        let januaryMonth = CommunityTopPeriodPresentation(
            period: .monthly,
            referenceDate: januaryReference,
            calendar: calendar
        )
        let crossingWeek = CommunityTopPeriodPresentation(
            period: .weekly,
            referenceDate: weeklyReference,
            calendar: calendar
        )
        let crossingQuarter = CommunityTopPeriodPresentation(
            period: .quarterly,
            referenceDate: quarterlyReference,
            calendar: calendar
        )
        let leapYear = CommunityTopPeriodPresentation(
            period: .yearly,
            referenceDate: leapDayReference,
            calendar: calendar
        )
        let leapMonth = CommunityTopPeriodPresentation(
            period: .monthly,
            referenceDate: endOfMonthReference,
            calendar: calendar
        )

        XCTAssertEqual(januaryMonth.dateDisclosure, "DEC 2, 2025 – JAN 2, 2026")
        XCTAssertEqual(crossingWeek.dateDisclosure, "DEC 29, 2025 – JAN 3, 2026")
        XCTAssertEqual(crossingQuarter.dateDisclosure, "NOV 28, 2025 – FEB 28, 2026")
        XCTAssertEqual(leapYear.dateDisclosure, "FEB 28, 2023 – FEB 29, 2024")
        XCTAssertEqual(leapMonth.dateDisclosure, "FEB 29 – MAR 31")
    }

    func test_communityTopPeriodPresentation_whenDayIsElevenThroughThirteen_usesThOrdinal() throws {
        let calendar = fixedCommunityCalendar()
        let dates = try [11, 12, 13].map { day in
            try XCTUnwrap(
                calendar.date(from: DateComponents(year: 2026, month: 11, day: day))
            )
        }

        XCTAssertEqual(
            dates.map {
                CommunityTopPeriodPresentation(
                    period: .daily,
                    referenceDate: $0,
                    calendar: calendar
                ).dateDisclosure
            },
            ["NOVEMBER 11TH", "NOVEMBER 12TH", "NOVEMBER 13TH"]
        )
    }

    func test_communityTopic_whenLegacyParticipantOmitsLatestPosterRole_decodesUnknownRole() throws {
        let data = Data(
            #"{"id":42,"title":"Saved topic","postsCount":3,"participants":[{"userID":7,"username":"legacy-user"}]}"#.utf8
        )

        let topic = try JSONDecoder().decode(CommunityTopic.self, from: data)

        XCTAssertNil(topic.participants.first?.isLatestPoster)
        XCTAssertEqual(
            CommunityTopicRowParticipantSelection.visibleParticipants(
                topic.participants,
                visibleCount: 1
            ).map(\.userID),
            [7]
        )
        XCTAssertNil(topic.excerptHTML)
    }

    func test_fetchTopicPage_whenLatestPosterRoleDiffersFromServerOrder_preservesWideOrderAndSelectsLatestCompactIdentity() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        XCTAssertEqual(
            CommunityTopicRowParticipantSelection.visibleParticipants(
                topic.participants,
                visibleCount: 1
            ).map(\.userID),
            [9]
        )
        XCTAssertEqual(
            CommunityTopicRowParticipantSelection.visibleParticipants(
                topic.participants,
                visibleCount: 5
            ).map(\.userID),
            [7, 9]
        )
        XCTAssertEqual(topic.excerptHTML, "Welcome <strong>reader</strong>.")
    }

    func test_topicRowPresentation_whenFeedMetadataExists_preservesOfficialPriorityAndReplySemantics() {
        let activity = Date(timeIntervalSince1970: 1_777_000_000)
        let topic = CommunityTopic(
            id: 42,
            title: "A dense topic row",
            postsCount: 4,
            categoryID: 7,
            isPinned: true,
            isClosed: true,
            isSolved: true,
            lastPostedAt: activity,
            viewCount: 1_250,
            participants: [
                CommunityTopicParticipant(
                    userID: 7,
                    username: "reader",
                    displayName: "Reader"
                )
            ],
            excerptHTML: "Welcome <strong>reader</strong>."
        )

        let presentation = CommunityTopicRowPresentation(
            topic: topic,
            categories: [CommunityCategory(id: 7, name: "Reading")],
            selectedCategoryName: "Wrong fallback"
        )

        XCTAssertEqual(presentation.categoryName, "Reading")
        XCTAssertEqual(presentation.statuses, [.pinned, .closed, .solved])
        XCTAssertEqual(presentation.replyCount, 3)
        XCTAssertEqual(presentation.viewCount, 1_250)
        XCTAssertEqual(presentation.lastPostedAt, activity)
        XCTAssertEqual(presentation.participants, topic.participants)
        XCTAssertEqual(presentation.excerptText, "Welcome reader.")
    }

    func test_topicRowAccessibility_whenMetadataIsDense_preservesEveryVisibleSemanticInReadingOrder() {
        let activity = Date(timeIntervalSince1970: 1_777_000_000)
        let latestPoster = CommunityTopicParticipant(
            userID: 9,
            username: "latest-reader",
            displayName: "Latest Reader",
            isLatestPoster: true
        )
        let topic = CommunityTopic(
            id: 42,
            title: "A dense topic row",
            postsCount: 4,
            categoryID: 7,
            isPinned: true,
            isClosed: true,
            isSolved: true,
            lastPostedAt: activity,
            viewCount: 1_250,
            participants: [
                CommunityTopicParticipant(userID: 7, username: "first-reader"),
                latestPoster
            ],
            excerptHTML: "Welcome <strong>reader</strong>."
        )
        let presentation = CommunityTopicRowPresentation(
            topic: topic,
            categories: [CommunityCategory(id: 7, name: "Reading")],
            selectedCategoryName: nil
        )

        XCTAssertEqual(
            presentation.accessibilityComponents(visibleParticipants: [latestPoster]),
            [
                .title("A dense topic row"),
                .status("Pinned"),
                .status("Closed"),
                .status("Solved"),
                .excerpt("Welcome reader."),
                .participant("Latest Reader"),
                .additionalParticipants(1),
                .category("Reading"),
                .replies(3),
                .views(1_250),
                .activity(activity)
            ]
        )
    }

    func test_topicRowPresentation_whenOptionalMetadataIsAbsent_usesSafeReplyFloorAndCategoryFallback() {
        let topic = CommunityTopic(id: 42, title: "Sparse topic", postsCount: 0)

        let presentation = CommunityTopicRowPresentation(
            topic: topic,
            categories: [],
            selectedCategoryName: "Fallback Category"
        )

        XCTAssertEqual(presentation.categoryName, "Fallback Category")
        XCTAssertTrue(presentation.statuses.isEmpty)
        XCTAssertEqual(presentation.replyCount, 0)
        XCTAssertNil(presentation.viewCount)
        XCTAssertNil(presentation.lastPostedAt)
        XCTAssertTrue(presentation.participants.isEmpty)
        XCTAssertNil(presentation.excerptText)

        let unknownCategory = CommunityTopicRowPresentation(
            topic: CommunityTopic(
                id: 43,
                title: "Unknown category",
                postsCount: 1,
                categoryID: 99
            ),
            categories: [],
            selectedCategoryName: "Must not replace server identity"
        )
        XCTAssertNil(unknownCategory.categoryName)
    }

    func test_topicRowAccessibility_whenOptionalMetadataIsAbsent_doesNotInventHiddenInformation() {
        let presentation = CommunityTopicRowPresentation(
            topic: CommunityTopic(id: 42, title: "Sparse topic", postsCount: 0),
            categories: [],
            selectedCategoryName: nil
        )

        XCTAssertEqual(
            presentation.accessibilityComponents(visibleParticipants: []),
            [.title("Sparse topic"), .replies(0)]
        )
    }

    func test_topicRowAccessibilitySpokenText_whenCountsChange_usesSingularAndPluralNouns() {
        XCTAssertEqual(
            CommunityTopicRowAccessibilityComponent.additionalParticipants(1).spokenText,
            "and 1 more participant"
        )
        XCTAssertEqual(
            CommunityTopicRowAccessibilityComponent.additionalParticipants(2).spokenText,
            "and 2 more participants"
        )
        XCTAssertEqual(
            CommunityTopicRowAccessibilityComponent.replies(1).spokenText,
            "1 reply"
        )
        XCTAssertEqual(
            CommunityTopicRowAccessibilityComponent.replies(2).spokenText,
            "2 replies"
        )
        XCTAssertEqual(
            CommunityTopicRowAccessibilityComponent.views(1).spokenText,
            "1 view"
        )
        XCTAssertEqual(
            CommunityTopicRowAccessibilityComponent.views(2).spokenText,
            "2 views"
        )
    }

    func test_fetchTopicPage_whenOfficialFeedMetadataIsPresent_preservesNativeRowFields() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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

    func test_communityCategory_whenLegacySnapshotOmitsRouteIdentity_decodesBackwardCompatibly() throws {
        let data = Data(#"{"id":7,"name":"Legacy Category"}"#.utf8)

        let category = try JSONDecoder().decode(CommunityCategory.self, from: data)

        XCTAssertEqual(category, CommunityCategory(id: 7, name: "Legacy Category"))
        XCTAssertNil(category.slug)
        XCTAssertNil(category.parentCategoryID)
        XCTAssertNil(category.descriptionText)
        XCTAssertNil(category.colorHex)
        XCTAssertNil(category.topicCount)
        XCTAssertNil(category.topicsPerWeek)
        XCTAssertNil(category.catalogTopics)
    }

    func test_promotedCategoryDestination_whenResolved_requiresExactServerRouteIdentity() throws {
        let parent = CommunityCategory(id: 10, name: "Parent", slug: "parent")
        let intended = CommunityCategory(
            id: 42,
            name: "Fixture Journals",
            slug: "fixture-journals",
            parentCategoryID: parent.id
        )
        let sameNameWrongIdentity = CommunityCategory(
            id: 99,
            name: intended.name,
            slug: "other-journals",
            parentCategoryID: parent.id
        )
        let destination = try XCTUnwrap(
            CommunityPromotedCategoryDestination(
                kind: .studyJournals,
                canonicalURL: URL(
                    string: "https://community.wanikani.com/c/parent/fixture-journals/42"
                )!
            )
        )

        XCTAssertEqual(destination.resolve(in: [parent, sameNameWrongIdentity, intended]), intended)
        XCTAssertNil(destination.resolve(in: [parent, sameNameWrongIdentity]))
        XCTAssertNil(
            CommunityPromotedCategoryDestination(
                kind: .studyJournals,
                canonicalURL: URL(string: "https://example.test/c/parent/fixture-journals/42")!
            )
        )
    }

    func test_searchCommunity_forEveryOfficialScope_preservesScopeSpecificRequestAndResultFamily() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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

    func test_searchCommunity_whenLegacyClientReceivesUnsupportedScope_failsLoudly() async {
        let sut = MockDiscourseAPIClient()

        do {
            _ = try await sut.searchCommunity(query: "koichi", scope: .users)
            XCTFail("Expected a legacy Topics/posts-only client to reject Users search")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, .unsupportedSearchScope(.users))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_searchCommunity_whenLegacyRepositoryReceivesUnsupportedScope_failsLoudly() async {
        let sut = CountingCommunityReadRepository()

        do {
            _ = try await sut.searchCommunity(query: "WaniKani", scope: .categories)
            XCTFail("Expected a legacy Topics/posts-only repository to reject Categories search")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, .unsupportedSearchScope(.categories))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_legacyRepository_whenExactMutationOverloadIsMissing_failsInsteadOfDroppingIdentity() async {
        let sut = CountingCommunityReadRepository()

        do {
            try await sut.createReply(
                topicId: 42,
                replyToPostNumber: 3,
                raw: "Exact destination",
                localMutationID: "stable-id"
            )
            XCTFail("Expected exact mutation overload to fail closed")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, .unsupportedWriteAction("idempotent exact post reply"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_fetchTopicPage_whenTopRequested_forwardsServerContinuation() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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

    func test_canonicalLinkPolicy_buildsOfficialTopicAndPostLinks() throws {
        let topic = CommunityTopic(
            id: 42,
            title: "Welcome to WaniKani",
            postsCount: 3,
            slug: "welcome-to-wanikani"
        )

        XCTAssertEqual(
            CommunityCanonicalLinkPolicy.topicURL(for: topic)?.absoluteString,
            "https://community.wanikani.com/t/welcome-to-wanikani/42"
        )
        XCTAssertEqual(
            CommunityCanonicalLinkPolicy.postURL(for: topic, postNumber: 3)?.absoluteString,
            "https://community.wanikani.com/t/welcome-to-wanikani/42/3"
        )
        XCTAssertNil(CommunityCanonicalLinkPolicy.postURL(for: topic, postNumber: 0))
    }

    func test_linkPolicy_classifiesNativeRoutesAndRequiresConfirmationForSafeExternalHTTPS() throws {
        XCTAssertEqual(
            CommunityLinkPolicy.destination(
                for: try XCTUnwrap(URL(string: "https://community.wanikani.com/t/welcome/42/3"))
            ),
            .topic(topicID: 42, postNumber: 3)
        )
        XCTAssertEqual(
            CommunityLinkPolicy.destination(
                for: try XCTUnwrap(URL(string: "https://community.wanikani.com/c/wanikani/10"))
            ),
            .category(categoryID: 10)
        )
        XCTAssertEqual(
            CommunityLinkPolicy.destination(
                for: try XCTUnwrap(URL(string: "https://community.wanikani.com/u/crabigator"))
            ),
            .user(username: "crabigator")
        )
        XCTAssertEqual(
            CommunityLinkPolicy.destination(
                for: try XCTUnwrap(URL(string: "https://knowledge.wanikani.com/getting-started/"))
            ),
            .externalConfirmation(host: "knowledge.wanikani.com")
        )
    }

    func test_linkPolicy_rejectsCredentialedInsecureIPAndDeceptiveOfficialHosts() throws {
        let rejectedURLs = [
            "http://community.wanikani.com/t/welcome/42",
            "https://user:password@community.wanikani.com/t/welcome/42",
            "https://127.0.0.1/t/welcome/42",
            "https://wanikani.com.attacker.example/path",
            "javascript:alert(1)"
        ]

        for rawURL in rejectedURLs {
            let url = try XCTUnwrap(URL(string: rawURL), rawURL)
            XCTAssertEqual(CommunityLinkPolicy.destination(for: url), .rejected, rawURL)
        }
    }

    func test_systemActionPolicy_whenFixtureOrUITestIsActive_blocksExternalPresentation() {
        XCTAssertEqual(
            CommunitySystemActionPolicy.resolved(
                arguments: ["WaniKani", "-FixtureAccount", "communityLoaded"],
                environment: [:]
            ),
            .fixtureBlocked
        )
        XCTAssertEqual(
            CommunitySystemActionPolicy.resolved(
                arguments: ["WaniKani", "-UITesting"],
                environment: [:]
            ),
            .fixtureBlocked
        )
        XCTAssertEqual(
            CommunitySystemActionPolicy.resolved(
                arguments: ["WaniKani"],
                environment: ["WANIKANI_UI_TESTING": "1"]
            ),
            .fixtureBlocked
        )
        XCTAssertEqual(
            CommunitySystemActionPolicy.resolved(
                arguments: ["WaniKani"],
                environment: [:]
            ),
            .allowed
        )
    }

    func test_linkActionOutcome_mapsCopyAndShareResultsToTruthfulAccessiblePresentation() {
        let copyFailure = CommunityLinkActionOutcome.copyFailed(kind: .topic)
        XCTAssertEqual(copyFailure.message, "Couldn’t copy topic link.")
        XCTAssertEqual(copyFailure.symbolName, "xmark.circle.fill")
        XCTAssertTrue(copyFailure.isFailure)

        let shareCompleted = CommunityLinkActionOutcome.shareCompleted(kind: .post)
        XCTAssertEqual(shareCompleted.message, "Post link sharing completed.")
        XCTAssertEqual(shareCompleted.symbolName, "checkmark.circle.fill")
        XCTAssertFalse(shareCompleted.isFailure)

        let shareCancelled = CommunityLinkActionOutcome.shareCancelled(kind: .post)
        XCTAssertEqual(shareCancelled.message, "Post link sharing was cancelled.")
        XCTAssertEqual(shareCancelled.symbolName, "xmark.circle")
        XCTAssertFalse(shareCancelled.isFailure)

        let shareFailed = CommunityLinkActionOutcome.shareFailed(kind: .post)
        XCTAssertEqual(shareFailed.message, "Couldn’t share post link.")
        XCTAssertEqual(shareFailed.symbolName, "exclamationmark.triangle.fill")
        XCTAssertTrue(shareFailed.isFailure)

        let fixtureBlocked = CommunityLinkActionOutcome.shareFixtureBlocked(kind: .topic)
        XCTAssertEqual(
            fixtureBlocked.message,
            "Sharing is disabled in isolated fixture mode. No system share activity was started."
        )
        XCTAssertEqual(fixtureBlocked.symbolName, "exclamationmark.shield.fill")
        XCTAssertTrue(fixtureBlocked.isFailure)
    }

    @MainActor
    func test_canonicalLinkAction_writesOnlyValidatedCommunityURLs_andRejectsUnsafeShareRequest() throws {
        let acceptedClipboard = CommunityClipboardStub(result: true)
        let canonicalURL = try XCTUnwrap(
            URL(string: "https://community.wanikani.com/t/welcome/42/3")
        )

        XCTAssertEqual(
            CommunityCanonicalLinkAction.copy(
                canonicalURL,
                kind: .post,
                using: acceptedClipboard
            ),
            .copySucceeded(kind: .post)
        )
        XCTAssertEqual(acceptedClipboard.values, [canonicalURL.absoluteString])

        let rejectedClipboard = CommunityClipboardStub(result: true)
        XCTAssertEqual(
            CommunityCanonicalLinkAction.copy(
                try XCTUnwrap(URL(string: "https://example.com/t/welcome/42/3")),
                kind: .post,
                using: rejectedClipboard
            ),
            .copyFailed(kind: .post)
        )
        XCTAssertTrue(rejectedClipboard.values.isEmpty)

        let failingClipboard = CommunityClipboardStub(result: false)
        XCTAssertEqual(
            CommunityCanonicalLinkAction.copy(
                canonicalURL,
                kind: .post,
                using: failingClipboard
            ),
            .copyFailed(kind: .post)
        )
        XCTAssertEqual(failingClipboard.values, [canonicalURL.absoluteString])

        XCTAssertEqual(
            CommunityCanonicalLinkAction.shareRequest(
                canonicalURL,
                title: "Welcome",
                kind: .post,
                feedbackID: "post-101"
            ),
            CommunityShareRequest(
                url: canonicalURL,
                title: "Welcome",
                kind: .post,
                feedbackID: "post-101"
            )
        )
        XCTAssertNil(
            CommunityCanonicalLinkAction.shareRequest(
                try XCTUnwrap(URL(string: "https://example.com/t/welcome/42/3")),
                title: "Welcome",
                kind: .post,
                feedbackID: "post-101"
            )
        )

        let nonCanonicalURLs = [
            "https://community.wanikani.com/t/welcome/42/3?source=share",
            "https://community.wanikani.com/t/welcome/42/3#post_3",
            "https://community.wanikani.com/t/welcome/42/3/extra",
            "https://COMMUNITY.wanikani.com/t/welcome/42/3"
        ]
        for value in nonCanonicalURLs {
            XCTAssertNil(
                CommunityCanonicalLinkAction.shareRequest(
                    try XCTUnwrap(URL(string: value)),
                    title: "Welcome",
                    kind: .post,
                    feedbackID: "post-101"
                ),
                value
            )
        }

        XCTAssertNil(
            CommunityCanonicalLinkAction.shareRequest(
                canonicalURL,
                title: "Welcome",
                kind: .topic,
                feedbackID: "topic-42"
            ),
            "A numbered-post URL must not pass validation as a topic link."
        )
        XCTAssertNil(
            CommunityCanonicalLinkAction.shareRequest(
                try XCTUnwrap(URL(string: "https://community.wanikani.com/t/welcome/42")),
                title: "Welcome",
                kind: .post,
                feedbackID: "post-101"
            ),
            "A topic URL must not pass validation as a numbered-post link."
        )
    }

    @MainActor
    func test_activityControllerBoundary_revalidatesRequestAndNeverConstructsControllerWhenDenied() throws {
        let canonicalRequest = CommunityShareRequest(
            url: try XCTUnwrap(URL(string: "https://community.wanikani.com/t/welcome/42/3")),
            title: "Welcome",
            kind: .post,
            feedbackID: "post-101"
        )
        let fixtureFactory = CommunityActivityControllerFactorySpy()

        switch CommunityActivityControllerBoundary.construct(
            request: canonicalRequest,
            systemActionPolicy: .fixtureBlocked,
            factory: fixtureFactory,
            onResult: { _ in }
        ) {
        case .activity:
            XCTFail("Fixture mode must not construct an activity controller.")
        case .blocked(let outcome):
            XCTAssertEqual(outcome, .shareFixtureBlocked(kind: .post))
        }
        XCTAssertEqual(fixtureFactory.constructionCount, 0)

        let staleRequest = CommunityShareRequest(
            url: try XCTUnwrap(
                URL(string: "https://community.wanikani.com/t/welcome/42/3?stale=1")
            ),
            title: canonicalRequest.title,
            kind: canonicalRequest.kind,
            feedbackID: canonicalRequest.feedbackID
        )
        let staleFactory = CommunityActivityControllerFactorySpy()
        switch CommunityActivityControllerBoundary.construct(
            request: staleRequest,
            systemActionPolicy: .allowed,
            factory: staleFactory,
            onResult: { _ in }
        ) {
        case .activity:
            XCTFail("A stale non-canonical request must not construct an activity controller.")
        case .blocked(let outcome):
            XCTAssertEqual(outcome, .shareFailed(kind: .post))
        }
        XCTAssertEqual(staleFactory.constructionCount, 0)

        let allowedFactory = CommunityActivityControllerFactorySpy()
        switch CommunityActivityControllerBoundary.construct(
            request: canonicalRequest,
            systemActionPolicy: .allowed,
            factory: allowedFactory,
            onResult: { _ in }
        ) {
        case .activity:
            break
        case .blocked:
            XCTFail("A fresh canonical request should reach the injected factory.")
        }
        XCTAssertEqual(allowedFactory.constructionCount, 1)
    }

    func test_linkActionOutcome_mapsExternalCancelAndFixtureBlockWithoutClaimingNavigation() {
        let cancelled = CommunityLinkActionOutcome.externalCancelled(
            host: "knowledge.wanikani.com"
        )
        XCTAssertEqual(
            cancelled.message,
            "External link cancelled. knowledge.wanikani.com was not opened."
        )
        XCTAssertEqual(cancelled.symbolName, "xmark.circle")
        XCTAssertFalse(cancelled.isFailure)

        let blocked = CommunityLinkActionOutcome.externalFixtureBlocked(
            host: "knowledge.wanikani.com"
        )
        XCTAssertEqual(
            blocked.message,
            "External links are disabled in isolated fixture mode. No browser request was sent."
        )
        XCTAssertEqual(blocked.symbolName, "exclamationmark.shield.fill")
        XCTAssertTrue(blocked.isFailure)
    }

    func test_externalHandoffPreflight_revalidatesURLAndBlocksFixtureBeforeOpenBoundary() throws {
        let confirmation = CommunityExternalLinkConfirmation(
            url: try XCTUnwrap(
                URL(string: "https://knowledge.wanikani.com/getting-started/")
            ),
            label: "Knowledge guide",
            host: "knowledge.wanikani.com",
            feedbackID: "external-post-101"
        )

        XCTAssertEqual(
            CommunityExternalHandoffPreflight.decision(
                for: confirmation,
                systemActionPolicy: .fixtureBlocked
            ),
            .blocked(.externalFixtureBlocked(host: "knowledge.wanikani.com"))
        )
        XCTAssertEqual(
            CommunityExternalHandoffPreflight.decision(
                for: confirmation,
                systemActionPolicy: .allowed
            ),
            .allowed
        )

        let staleConfirmation = CommunityExternalLinkConfirmation(
            url: try XCTUnwrap(URL(string: "https://wanikani.com.attacker.example/path")),
            label: confirmation.label,
            host: confirmation.host,
            feedbackID: confirmation.feedbackID
        )
        XCTAssertEqual(
            CommunityExternalHandoffPreflight.decision(
                for: staleConfirmation,
                systemActionPolicy: .allowed
            ),
            .blocked(.externalPolicyBlocked)
        )
    }

    @MainActor
    func test_linkActionAdapter_whenExplicitFixture_recordsCanonicalCopyWithoutSystemWriter() throws {
        let adapter = CommunityLinkActionAdapter.isolatedFixture()
        let url = try XCTUnwrap(URL(string: "https://community.wanikani.com/t/welcome/42/3"))
        let systemWriter = CommunityClipboardStub(result: true)
        var factoryCalls = 0
        let result = adapter.copy(url, kind: .post) {
            factoryCalls += 1
            return systemWriter
        }
        XCTAssertEqual(result, .copySucceeded(kind: .post))
        XCTAssertEqual(adapter.copiedValues, [url.absoluteString])
        XCTAssertEqual(factoryCalls, 0)
        XCTAssertTrue(systemWriter.values.isEmpty)

        let unsafe = try XCTUnwrap(URL(string: "https://example.com/t/welcome/42/3"))
        XCTAssertEqual(adapter.copy(unsafe, kind: .post) {
            factoryCalls += 1
            return systemWriter
        }, .copyFailed(kind: .post))
        XCTAssertEqual(adapter.copiedValues, [url.absoluteString])
        XCTAssertEqual(factoryCalls, 0)

        let failure = CommunityLinkActionAdapter.isolatedFixture(plan: .copyFailure)
        XCTAssertEqual(failure.copy(url, kind: .post) {
            factoryCalls += 1
            return systemWriter
        }, .copyFailed(kind: .post))
        XCTAssertTrue(failure.copiedValues.isEmpty)
        XCTAssertEqual(factoryCalls, 0)
    }

    @MainActor
    func test_linkActionAdapter_whenFixtureOutcomesSelected_neverSelectsSystemDispatch() throws {
        let request = CommunityShareRequest(
            url: try XCTUnwrap(URL(string: "https://community.wanikani.com/t/welcome/42")),
            title: "Welcome", kind: .topic, feedbackID: "topic"
        )
        let confirmation = CommunityExternalLinkConfirmation(
            url: try XCTUnwrap(URL(string: "https://knowledge.wanikani.com/getting-started/")),
            label: "Guide", host: "knowledge.wanikani.com", feedbackID: "external-post-101"
        )
        let ordinary = CommunityLinkActionAdapter.isolatedFixture()
        XCTAssertEqual(ordinary.shareDisposition(for: request), .blocked(.shareFixtureBlocked(kind: .topic)))
        XCTAssertEqual(ordinary.externalDisposition(for: confirmation), .blocked(.externalFixtureBlocked(host: confirmation.host)))

        let simulated = CommunityLinkActionAdapter.isolatedFixture(plan: .interactionOutcomes)
        XCTAssertEqual(simulated.shareDisposition(for: request), .simulated)
        XCTAssertEqual(simulated.externalDisposition(for: confirmation), .simulated(.externalDeclined(host: confirmation.host)))
        XCTAssertEqual(simulated.simulatedExternalRequests, [confirmation.url])
        let stale = CommunityExternalLinkConfirmation(
            url: try XCTUnwrap(URL(string: "https://wanikani.com.attacker.example/path")),
            label: confirmation.label, host: confirmation.host, feedbackID: confirmation.feedbackID
        )
        XCTAssertEqual(simulated.externalDisposition(for: stale), .blocked(.externalPolicyBlocked))
        XCTAssertEqual(simulated.simulatedExternalRequests, [confirmation.url])
        let invalidShare = CommunityShareRequest(
            url: confirmation.url, title: request.title, kind: .topic, feedbackID: request.feedbackID
        )
        XCTAssertEqual(simulated.shareDisposition(for: invalidShare), .blocked(.shareFailed(kind: .topic)))
    }

    func test_linkPresentationSession_whenDismissedOrReplaced_cancelsOnceAndRejectsStaleResult() throws {
        let request = CommunityShareRequest(
            url: try XCTUnwrap(URL(string: "https://community.wanikani.com/t/welcome/42/3")),
            title: "Welcome", kind: .post, feedbackID: "post-101"
        )
        var session = CommunityLinkPresentationSession()
        let first = session.present(.share(request))
        XCTAssertTrue(session.dismiss(id: first.id, isSimulated: true))
        XCTAssertEqual(session.feedback?.outcome, .shareCancelled(kind: .post))
        XCTAssertEqual(session.feedback?.sourceID, "post-101")
        XCTAssertFalse(session.dismiss(id: first.id, isSimulated: true))
        XCTAssertFalse(session.finish(id: first.id, outcome: .shareCompleted(kind: .post), isSimulated: true))
        let second = session.present(.share(request))
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertFalse(session.dismiss(id: first.id, isSimulated: true))
        XCTAssertEqual(session.active?.id, second.id)
        XCTAssertFalse(session.finish(id: first.id, outcome: .shareFailed(kind: .post), isSimulated: true))
        XCTAssertTrue(session.finish(id: second.id, outcome: .shareFailed(kind: .post), isSimulated: true))
        XCTAssertFalse(session.dismiss(id: second.id, isSimulated: true))
        XCTAssertNil(session.active)
        XCTAssertEqual(session.feedback?.outcome, .shareFailed(kind: .post))

        let confirmation = CommunityExternalLinkConfirmation(
            url: try XCTUnwrap(URL(string: "https://knowledge.wanikani.com/")),
            label: "Guide", host: "knowledge.wanikani.com", feedbackID: "external-post-101"
        )
        let external = session.present(.external(confirmation))
        XCTAssertTrue(session.dismiss(id: external.id, isSimulated: false))
        XCTAssertEqual(session.feedback?.outcome, .externalCancelled(host: confirmation.host))
        let pending = session.present(.external(confirmation))
        session.invalidate()
        XCTAssertFalse(session.finish(id: pending.id, outcome: .externalDeclined(host: confirmation.host), isSimulated: false))
        XCTAssertNil(session.feedback)
        XCTAssertNil(CommunityLinkPresentationSession().active, "A recreated detail must not replay a pending system action.")
    }

    func test_shareOutcome_whenCompletionReturnsError_prioritizesFailureOverCompletedFlag() {
        XCTAssertEqual(
            CommunityLinkActionOutcome.shareResult(
                kind: .topic,
                completed: true,
                hasError: true
            ),
            .shareFailed(kind: .topic)
        )
        XCTAssertEqual(
            CommunityLinkActionOutcome.shareResult(
                kind: .topic,
                completed: false,
                hasError: false
            ),
            .shareCancelled(kind: .topic)
        )
    }

    func test_postLinkExtractor_preservesNativeExternalAndRejectedDestinationsInSourceOrder() {
        let links = CommunityPostLinkExtractor.links(
            from: #"<p><a href="/t/related/70/2">Related reply</a> <a href="https://knowledge.wanikani.com/getting-started/">Knowledge</a> <a href="javascript:alert(1)">Unsafe</a> <a href="/t/related/70/2">Duplicate</a></p>"#
        )

        XCTAssertEqual(links.map(\.label), ["Related reply", "Knowledge", "Unsafe"])
        XCTAssertEqual(
            links.map(\.destination),
            [
                .topic(topicID: 70, postNumber: 2),
                .externalConfirmation(host: "knowledge.wanikani.com"),
                .rejected
            ]
        )
    }

    func test_relatedTopicList_whenCollapsed_preservesServerOrderAndWebsiteMetadata() {
        let recency = Date(timeIntervalSince1970: 1_700_100_000)
        let topics = (1...7).map { index in
            CommunityTopic(
                id: 7_000 + index,
                title: "Related \(index)",
                postsCount: index + 1,
                slug: "related-\(index)",
                categoryID: index.isMultiple(of: 2) ? 2 : 1,
                lastPostedAt: recency.addingTimeInterval(Double(index * 60))
            )
        }
        let categories = [
            CommunityCategory(id: 1, name: "WaniKani"),
            CommunityCategory(id: 2, name: "Japanese Language")
        ]

        let presentations = CommunityRelatedTopicList.presentations(
            topics: topics,
            categories: categories,
            isExpanded: false
        )

        XCTAssertEqual(presentations.map(\.topic.id), [7_001, 7_002, 7_003, 7_004, 7_005])
        XCTAssertEqual(presentations.map(\.replyLabel), ["1 reply", "2 replies", "3 replies", "4 replies", "5 replies"])
        XCTAssertEqual(
            presentations.map(\.categoryName),
            ["WaniKani", "Japanese Language", "WaniKani", "Japanese Language", "WaniKani"]
        )
        XCTAssertEqual(presentations.map(\.topic.lastPostedAt), Array(topics.prefix(5)).map(\.lastPostedAt))
        XCTAssertEqual(CommunityRelatedTopicList.remainingCount(topics: topics, isExpanded: false), 2)
    }

    func test_relatedTopicList_whenExpanded_preservesAllServerRowsAndReportsNoRemainingCount() {
        let topics = (1...7).map {
            CommunityTopic(id: 7_000 + $0, title: "Related \($0)", postsCount: $0)
        }

        let presentations = CommunityRelatedTopicList.presentations(
            topics: topics,
            categories: [],
            isExpanded: true
        )

        XCTAssertEqual(presentations.map(\.topic.id), topics.map(\.id))
        XCTAssertEqual(CommunityRelatedTopicList.remainingCount(topics: topics, isExpanded: true), 0)
    }

    @MainActor
    func test_navigationRestoration_whenRecreated_restoresParentSummaryAndExactChildPost() async throws {
        let parent = CommunityTopicNavigationDestination(topic: CommunityParityFixturePayloads.topicDetail().topic)
        let child = CommunityTopicNavigationDestination(
            topic: CommunityTopic(id: 9_101, title: "Child", postsCount: 2), postNumber: 2
        )
        let childDetail = CommunityTopicDetail(
            topic: child.topic,
            posts: [CommunityPost(id: 91_002, cookedHTML: "Child reply", authorUsername: "fixture", postNumber: 2)]
        )
        let repository = FilteredCommunityTopicRepositoryStub(
            details: [.init(topicID: parent.topic.id, filter: .topReplies): CommunityParityFixturePayloads.topicDetail(filter: .topReplies)],
            results: [.init(topicID: child.topic.id, filter: .all): [.failure(.transport), .success(childDetail)]]
        )
        let store = InMemoryCommunityNavigationStateStore()
        let original = CommunityHubViewModel(
            repository: repository, loadsNativePreview: true,
            navigationStore: store, navigationScope: "fixture.account-a.run-033"
        )
        original.navigationPath = [.topic(parent)]
        original.setNavigationFilter(.topReplies, for: parent)
        original.navigationPath.append(.topic(child))

        let restored = CommunityHubViewModel(
            repository: repository, loadsNativePreview: true,
            navigationStore: store, navigationScope: "fixture.account-a.run-033"
        )
        XCTAssertEqual(restored.navigationPath, [.topic(parent), .topic(child)])
        XCTAssertEqual(restored.navigationFilter(for: parent), .topReplies)
        XCTAssertEqual(restored.navigationFilter(for: child), .all)
        await restored.loadNavigationDestination(parent)
        let ancestorRequests = await repository.recordedRequests()
        XCTAssertTrue(ancestorRequests.isEmpty, "A restored hidden ancestor must not replace the visible child's detail.")
        await restored.loadNavigationDestination(child)
        XCTAssertEqual(restored.topicDetailState, .offline)
        XCTAssertEqual(restored.navigationPath, [.topic(parent), .topic(child)])
        await restored.loadNavigationDestination(child)
        XCTAssertEqual(restored.topicDetail?.topic.id, child.topic.id)
        let postOutcome = await restored.preparePostNavigation(topicID: child.topic.id, postNumber: 2)
        XCTAssertEqual(postOutcome, .ready(anchor: CommunityTopicNavigationAnchor.post(2)))
        restored.navigationPath.removeLast()
        await restored.loadNavigationDestination(parent)
        XCTAssertEqual(restored.visiblePosts.map(\.postNumber), [1, 5, 3])
        let requests = await repository.recordedRequests()
        XCTAssertEqual(requests, [
            .init(topicID: child.topic.id, filter: .all),
            .init(topicID: child.topic.id, filter: .all),
            .init(topicID: parent.topic.id, filter: .topReplies)
        ])
        XCTAssertEqual(CommunityNavigationPersistence(store: store, scope: "fixture.account-a.run-033").path, [.topic(parent)])
    }

    @MainActor
    func test_navigationRestoration_whenPathChangesBeforeHeldResponse_rejectsFormerFocus() async throws {
        let parentDetail = CommunityParityFixturePayloads.topicDetail()
        let parent = CommunityTopicNavigationDestination(topic: parentDetail.topic)
        let child = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 9_101, title: "Child", postsCount: 0))
        let parentRequest = FilteredCommunityTopicRepositoryStub.Request(topicID: parent.topic.id, filter: .all)
        let childRequest = FilteredCommunityTopicRepositoryStub.Request(topicID: child.topic.id, filter: .all)
        let repository = FilteredCommunityTopicRepositoryStub(
            details: [parentRequest: parentDetail, childRequest: CommunityTopicDetail(topic: child.topic, posts: [])],
            heldRequests: [parentRequest]
        )
        let viewModel = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        viewModel.navigationPath = [.topic(parent)]
        async let formerFocus: Void = viewModel.loadNavigationDestination(parent)
        await repository.waitUntilStarted(parentRequest)
        viewModel.navigationPath.append(.topic(child))
        // No new destination task has started yet: changing the path itself must
        // revoke ownership, even when the transport ignores cancellation.
        await repository.release(parentRequest)
        await formerFocus
        XCTAssertNil(viewModel.topicDetail)
        XCTAssertEqual(viewModel.navigationPath, [.topic(parent), .topic(child)])
        await viewModel.loadNavigationDestination(parent)
        let requestsBeforeChild = await repository.recordedRequests()
        XCTAssertEqual(requestsBeforeChild, [parentRequest])
        await viewModel.loadNavigationDestination(child)
        XCTAssertEqual(viewModel.topicDetail?.topic.id, child.topic.id)
    }

    @MainActor
    func test_navigationPersistence_whenRepeatedTopicAndProfileBranches_preservesFrameFiltersAndTopicPrefix() {
        let topic = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 42, title: "Topic", postsCount: 4))
        let profile = CommunityUserSearchResult(id: 7, username: "fixture-reader")
        let store = InMemoryCommunityNavigationStateStore()
        let state = CommunityNavigationPersistence(store: store, scope: "fixture.a")
        state.updatePath([.topic(topic)])
        state.setFilter(.topReplies, for: topic)
        state.updatePath([.topic(topic), .topic(topic)])
        XCTAssertEqual(state.filter(for: topic), .all)
        let restored = CommunityNavigationPersistence(store: store, scope: "fixture.a")
        XCTAssertEqual(restored.path, [.topic(topic), .topic(topic)])
        XCTAssertEqual(restored.filter(for: topic), .all)
        restored.updatePath([.topic(topic)])
        XCTAssertEqual(restored.filter(for: topic), .topReplies)
        restored.updatePath([.topic(topic), .user(profile)])
        XCTAssertEqual(restored.path.last, .user(profile))
        XCTAssertFalse(String(decoding: store.loadData() ?? Data(), as: UTF8.self).contains(profile.username))
        XCTAssertEqual(CommunityNavigationPersistence(store: store, scope: "fixture.a").path, [.topic(topic)])
        restored.updatePath([])
        XCTAssertTrue(CommunityNavigationPersistence(store: store, scope: "fixture.a").path.isEmpty)
        XCTAssertFalse(restored.isDurable, "An in-memory fixture is not device persistence proof.")
    }

    @MainActor
    func test_navigationPersistence_whenStoredRecordInvalid_preservesBytesAndBlocksOverwrite() throws {
        let topic = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 42, title: "Topic", postsCount: 2))
        let validFrame: [String: Any] = ["topicID": 42, "title": "Topic", "filter": "topReplies", "postNumber": 2]
        let cases: [(Data, CommunityNavigationPersistenceIssue)] = [
            (Data("broken".utf8), .invalidSnapshot),
            (try JSONSerialization.data(withJSONObject: ["version": 2, "scope": "fixture.a", "frames": []]), .unsupportedVersion),
            (try JSONSerialization.data(withJSONObject: ["version": 1, "scope": "fixture.other", "frames": [validFrame]]), .scopeMismatch),
            (try JSONSerialization.data(withJSONObject: ["version": 1, "scope": "fixture.a", "frames": [["topicID": 0, "title": "Bad", "filter": "all"]]]), .invalidSnapshot),
            (try JSONSerialization.data(withJSONObject: ["version": 1, "scope": "fixture.a", "frames": [["topicID": 42, "title": "Bad", "filter": "all", "postNumber": 0]]]), .invalidSnapshot),
            (try JSONSerialization.data(withJSONObject: ["version": 1, "scope": "fixture.a", "frames": [["topicID": 42, "title": "Bad", "filter": "all", "postNumber": 1_000_001]]]), .invalidSnapshot),
            (try JSONSerialization.data(withJSONObject: ["version": 1, "scope": "fixture.a", "frames": [["topicID": 42, "title": "Bad", "filter": "unknown"]]]), .invalidSnapshot),
            (try JSONSerialization.data(withJSONObject: ["version": 1, "scope": "fixture.a", "frames": Array(repeating: validFrame, count: 33)]), .invalidSnapshot)
        ]
        for (data, issue) in cases {
            let store = InMemoryCommunityNavigationStateStore(data: data)
            let state = CommunityNavigationPersistence(store: store, scope: "fixture.a")
            XCTAssertTrue(state.path.isEmpty)
            XCTAssertEqual(state.issue, issue)
            state.updatePath([.topic(topic)])
            state.retrySave()
            XCTAssertEqual(store.loadData(), data)
            XCTAssertEqual(state.issue, issue)
        }
    }

    @MainActor
    func test_navigationPersistence_whenSaveFails_keepsCommittedBytesAndRetriesLatestPath() throws {
        let parent = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 42, title: "Parent", postsCount: 4))
        let child = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 70, title: "Child", postsCount: 2))
        let store = InMemoryCommunityNavigationStateStore()
        let state = CommunityNavigationPersistence(store: store, scope: "fixture.a")
        state.updatePath([.topic(parent)])
        let committed = try XCTUnwrap(store.loadData())
        store.shouldFailSave = true
        state.updatePath([.topic(parent), .topic(child)])
        state.setFilter(.topReplies, for: child)
        XCTAssertEqual(state.issue, .saveFailed)
        XCTAssertEqual(store.loadData(), committed)
        XCTAssertEqual(state.path, [.topic(parent), .topic(child)])
        store.shouldFailSave = false
        state.retrySave()
        XCTAssertNil(state.issue)
        let restored = CommunityNavigationPersistence(store: store, scope: "fixture.a")
        XCTAssertEqual(restored.path, state.path)
        XCTAssertEqual(restored.filter(for: child), .topReplies)
    }

    @MainActor
    func test_navigationStore_whenRecreatedFromAtomicFile_restoresOnlyMatchingScope() throws {
        let manager = FileManager()
        let directory = manager.temporaryDirectory.appendingPathComponent("community-navigation-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: directory) }
        let file = directory.appendingPathComponent("navigation.json")
        let topic = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 42, title: "Saved", postsCount: 2), postNumber: 2)
        let firstStore = AtomicFileCommunityNavigationStateStore(fileURL: file)
        let first = CommunityNavigationPersistence(store: firstStore, scope: "fixture.a")
        first.updatePath([.topic(topic)])
        first.setFilter(.topReplies, for: topic)
        XCTAssertFalse(try Data(contentsOf: file).isEmpty)
        let reopenedStore = AtomicFileCommunityNavigationStateStore(fileURL: file)
        let reopened = CommunityNavigationPersistence(store: reopenedStore, scope: "fixture.a")
        XCTAssertTrue(reopened.isDurable)
        XCTAssertEqual(reopened.path, [.topic(topic)])
        XCTAssertEqual(reopened.filter(for: topic), .topReplies)
        let foreign = CommunityNavigationPersistence(store: reopenedStore, scope: "fixture.b")
        XCTAssertTrue(foreign.path.isEmpty)
        XCTAssertEqual(foreign.issue, .scopeMismatch)
        XCTAssertFalse(foreign.resetSavedNavigation(), "A mismatched scope must not clear another account's record.")
        XCTAssertEqual(CommunityNavigationPersistence(store: reopenedStore, scope: "fixture.a").path, [.topic(topic)])
        XCTAssertTrue(reopened.resetSavedNavigation())
        XCTAssertNil(reopenedStore.loadData())
        XCTAssertFalse(manager.fileExists(atPath: file.path))
        XCTAssertTrue(reopenedStore.removeData(), "Removing an already absent exact file is idempotent.")
    }

    @MainActor
    func test_navigationStore_whenFilesystemWriteFails_preservesCommittedBytesAndRetries() throws {
        let manager = FileManager()
        let directory = manager.temporaryDirectory.appendingPathComponent("community-navigation-failure-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: directory) }
        let scopeDirectory = directory.appendingPathComponent("scope", isDirectory: true)
        let blockerFile = directory.appendingPathComponent("scope")
        let heldDirectory = directory.appendingPathComponent("held", isDirectory: true)
        try manager.createDirectory(at: scopeDirectory, withIntermediateDirectories: false)
        let file = scopeDirectory.appendingPathComponent("navigation.json")
        let store = AtomicFileCommunityNavigationStateStore(fileURL: file)
        let state = CommunityNavigationPersistence(store: store, scope: "fixture.a")
        let parent = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 42, title: "Parent", postsCount: 2))
        let child = CommunityTopicNavigationDestination(topic: CommunityTopic(id: 70, title: "Child", postsCount: 2))
        state.updatePath([.topic(parent)])
        let committed = try Data(contentsOf: file)
        // A non-directory parent causes a real filesystem failure even when tests
        // have privileges that would make a read-only permission test unreliable.
        try manager.moveItem(at: scopeDirectory, to: heldDirectory)
        try Data("blocked parent".utf8).write(to: blockerFile)
        state.updatePath([.topic(parent), .topic(child)])
        XCTAssertEqual(state.issue, .saveFailed)
        XCTAssertEqual(try Data(contentsOf: heldDirectory.appendingPathComponent("navigation.json")), committed)
        XCTAssertEqual(state.path, [.topic(parent), .topic(child)])
        XCTAssertFalse(store.removeData())
        try manager.removeItem(at: blockerFile)
        try manager.moveItem(at: heldDirectory, to: scopeDirectory)
        state.retrySave()
        XCTAssertNil(state.issue)
        let reopened = CommunityNavigationPersistence(store: AtomicFileCommunityNavigationStateStore(fileURL: file), scope: "fixture.a")
        XCTAssertEqual(reopened.path, state.path)
    }

    @MainActor
    func test_navigationStore_whenTargetIsDirectoryOrSymlink_refusesWriteAndRemoval() throws {
        let manager = FileManager()
        let directory = manager.temporaryDirectory.appendingPathComponent("community-navigation-target-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: directory) }
        let file = directory.appendingPathComponent("keep.json")
        let bytes = Data("keep".utf8)
        try bytes.write(to: file)
        let directoryStore = AtomicFileCommunityNavigationStateStore(fileURL: directory)
        XCTAssertFalse(directoryStore.saveData(Data("replace".utf8)))
        XCTAssertFalse(directoryStore.removeData())
        let link = directory.appendingPathComponent("link.json")
        try manager.createSymbolicLink(at: link, withDestinationURL: file)
        let linkStore = AtomicFileCommunityNavigationStateStore(fileURL: link)
        XCTAssertFalse(linkStore.saveData(Data("replace".utf8)))
        XCTAssertFalse(linkStore.removeData())
        XCTAssertEqual(linkStore.loadData(), Data(), "Unsupported targets are unreadable, not missing.")
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func test_topicNavigationDestination_preservesSelectedTopicAndValidPostOnly() {
        let topic = CommunityTopic(
            id: 7_001,
            title: "Related",
            postsCount: 4,
            slug: "related"
        )

        let relatedDestination = CommunityTopicNavigationDestination(topic: topic)
        let postDestination = CommunityTopicNavigationDestination(topic: topic, postNumber: 3)
        let invalidPostDestination = CommunityTopicNavigationDestination(topic: topic, postNumber: 0)
        let refreshedMetadataDestination = CommunityTopicNavigationDestination(
            topic: CommunityTopic(id: topic.id, title: "Refreshed title", postsCount: 99),
            postNumber: 3
        )

        XCTAssertEqual(relatedDestination.topic, topic)
        XCTAssertNil(relatedDestination.requestedPostNumber)
        XCTAssertEqual(postDestination.requestedPostNumber, 3)
        XCTAssertNil(invalidPostDestination.requestedPostNumber)
        XCTAssertEqual(postDestination, refreshedMetadataDestination)
        XCTAssertNotEqual(relatedDestination, postDestination)
        XCTAssertEqual(CommunityTopicNavigationAnchor.post(3), "community-topic-post-3")
    }

    func test_communityParityFixturePayload_whenFetched_preservesSevenRelatedTopicsInServerOrder() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
            (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                try CommunityParityFixturePayloads.topicDetailJSON()
            )
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            requestPolicy: .allowAll
        )

        let detail = try await sut.fetchTopic(id: CommunityParityFixturePayloads.topicID)

        XCTAssertEqual(detail.topic.slug, "fixture-navigation-and-links")
        XCTAssertEqual(detail.posts.map(\.id), CommunityParityFixturePayloads.allPostIDs)
        XCTAssertEqual(detail.relatedTopics.count, 7)
        XCTAssertEqual(detail.relatedTopics.map(\.id), CommunityParityFixturePayloads.relatedTopicIDs)
        XCTAssertEqual(
            detail.relatedTopics.compactMap(\.slug),
            [
                "fixture-related-1", "fixture-related-2", "fixture-related-3",
                "fixture-related-4", "fixture-related-5", "fixture-related-6",
                "fixture-related-7"
            ]
        )
    }

    func test_communityParityFixturePayload_whenTopRepliesRequested_preservesDeterministicServerOrder() throws {
        let detail = CommunityParityFixturePayloads.topicDetail(filter: .topReplies)

        XCTAssertEqual(detail.topic.postsCount, CommunityParityFixturePayloads.allPostIDs.count)
        XCTAssertEqual(detail.posts.map(\.id), CommunityParityFixturePayloads.topReplyPostIDs)
        XCTAssertEqual(detail.posts.compactMap(\.postNumber), [1, 5, 3])
        XCTAssertEqual(detail.orderedPostIDs, CommunityParityFixturePayloads.topReplyPostIDs)
        XCTAssertEqual(detail.relatedTopics.map(\.id), CommunityParityFixturePayloads.relatedTopicIDs)
    }

    func test_communityParityFixtureLinks_whenExtracted_areBoundedOrderedAndFailClosed() throws {
        let detail = CommunityParityFixturePayloads.topicDetail()
        let post = try XCTUnwrap(detail.posts.first)
        let links = CommunityPostLinkExtractor.links(
            from: post.cookedHTML
        )

        XCTAssertEqual(detail.relatedTopics.map(\.id), CommunityParityFixturePayloads.relatedTopicIDs)
        XCTAssertEqual(detail.relatedTopics.compactMap(\.categoryID), Array(repeating: 1, count: 7))
        XCTAssertEqual(detail.relatedTopics.compactMap(\.lastPostedAt).count, 7)
        let document = CommunityPostDocumentParser.document(from: post.cookedHTML)
        func disclosureLinks(in blocks: [CommunityPostBlock]) -> [CommunityPostLink] {
            blocks.flatMap { block -> [CommunityPostLink] in
                guard case .disclosure(let disclosure) = block.kind else { return [] }
                return disclosure.links + disclosureLinks(in: disclosure.blocks)
            }
        }
        let nestedLinks = disclosureLinks(in: document.blocks)
        let allLinks = links + nestedLinks
        XCTAssertEqual(allLinks.count, CommunityPostParsingLimits.production.links,
                       "The link safety budget covers root and nested disclosure controls together.")
        XCTAssertEqual(Set(allLinks.map(\.id)).count, allLinks.count)
        XCTAssertEqual(nestedLinks.map(\.destination), [
            .topic(topicID: 7004, postNumber: nil),
            .topic(topicID: 7005, postNumber: nil)
        ])
        XCTAssertTrue(Set(links.map(\.id)).isDisjoint(with: Set(nestedLinks.map(\.id))),
                      "Disclosure-owned controls must not leak into the root link group.")
        XCTAssertEqual(
            Array(links.prefix(5).map(\.destination)),
            [
                .topic(topicID: 7001, postNumber: 2),
                .category(categoryID: 10),
                .user(username: "fixture-user"),
                .communityHome,
                .externalConfirmation(host: "knowledge.wanikani.com")
            ]
        )
        XCTAssertEqual(links.first(where: { $0.label == "Unsafe HTTP" })?.destination, .rejected)
        XCTAssertEqual(links.first(where: { $0.label == "Deceptive Host" })?.destination, .rejected)
        XCTAssertEqual(links.first(where: { $0.label == "Script URL" })?.destination, .rejected)
        XCTAssertNil(links.first(where: { $0.label == "Malformed URL" }))
        XCTAssertNil(links.first(where: { $0.label == "Beyond Bound" }))
        for filter in CommunityTopicPostFilter.allCases {
            let firstPost = try XCTUnwrap(CommunityParityFixturePayloads.topicDetail(filter: filter).posts.first)
            let renderedLinks = CommunityPostDocumentParser.document(from: firstPost.cookedHTML).links
            XCTAssertTrue(renderedLinks.contains { $0.destination == .topic(topicID: 9101, postNumber: 2) },
                          "The native bounded document must expose the real related-topic numbered destination in both filters.")
            XCTAssertTrue(renderedLinks.contains { $0.destination == .topic(topicID: 7001, postNumber: 2) },
                          "Keep the older related-reply fixture route available.")
        }
    }

    func test_communityModels_whenMetadataIsAbsent_decodeBackwardCompatibleDefaults() throws {
        let decoder = JSONDecoder()

        let topic = try decoder.decode(
            CommunityTopic.self,
            from: Data(#"{"id":42,"title":"Welcome","postsCount":1}"#.utf8)
        )
        let post = try decoder.decode(
            CommunityPost.self,
            from: Data(#"{"id":101,"cookedHTML":"<p>First</p>","authorUsername":"first"}"#.utf8)
        )

        XCTAssertNil(topic.categoryID)
        XCTAssertNil(topic.slug)
        XCTAssertFalse(topic.isPinned)
        XCTAssertFalse(topic.isClosed)
        XCTAssertFalse(topic.isSolved)
        XCTAssertNil(topic.createdAt)
        XCTAssertNil(topic.lastPostedAt)
        XCTAssertNil(topic.viewCount)
        XCTAssertNil(topic.likeCount)
        XCTAssertNil(post.postNumber)
        XCTAssertNil(post.authorDisplayName)
        XCTAssertNil(post.authorTitle)
        XCTAssertNil(post.authorTrustLevel)
        XCTAssertNil(post.revisionNumber)
        XCTAssertNil(post.editCount)
        XCTAssertFalse(post.isEdited)
        XCTAssertNil(post.createdAt)
        XCTAssertNil(post.updatedAt)
        XCTAssertNil(post.replyCount)
        XCTAssertNil(post.readCount)
        XCTAssertNil(post.likeCount)
        XCTAssertNil(post.linkCount)

        let legacyDetail = try decoder.decode(
            CommunityTopicDetail.self,
            from: Data(
                #"{"topic":{"id":42,"title":"Welcome","postsCount":1},"posts":[{"id":101,"cookedHTML":"<p>First</p>","authorUsername":"first"}],"orderedPostIDs":[101]}"#.utf8
            )
        )
        XCTAssertTrue(legacyDetail.relatedTopics.isEmpty)
    }

    func test_fetchTopicPosts_whenIDsRequested_usesLocalTopicEndpointAndPreservesQueryOrder() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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

    func test_fetchTopics_whenClientReturnsData_forwardsTopics() async throws {
        let topic = CommunityTopic(id: 10, title: "Topic", postsCount: 4)
        let client = MockDiscourseAPIClient(topics: [topic])
        let sut = CommunityRepository(apiClient: client)

        let result = try await sut.fetchTopics(categoryId: nil)

        XCTAssertEqual(result, [topic])
    }

    func test_searchCommunity_whenScopedSearchRequested_forwardsExactQueryAndScope() async throws {
        let expected = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 7, username: "koichi")
        ])
        let client = RecordingCommunitySearchAPIClient(result: expected)
        let sut = CommunityRepository(apiClient: client)

        let result = try await sut.searchCommunity(query: "koichi", scope: .users)
        let requests = await client.requests()

        XCTAssertEqual(result, expected)
        XCTAssertEqual(requests, [.init(query: "koichi", scope: .users)])
    }

    func test_advancedSearchRequest_whenInputsAreValid_normalizesAndComposesStableQuery() throws {
        let filters = CommunityAdvancedSearchFilters(
            category: CommunitySearchCategoryFilter(id: 7, slug: "japanese-language"),
            authorInput: "  @koichi  ",
            postedDateRelation: .before,
            postedDateInput: "2026-08-20",
            postCount: CommunitySearchNumericRangeInput(minimum: " 2 ", maximum: "10"),
            viewCount: CommunitySearchNumericRangeInput(minimum: "100", maximum: " 5000 ")
        )

        let request = try filters.validatedRequest(
            query: "  kanji   study  ",
            scope: .topicsAndPosts,
            sort: .relevance
        )

        XCTAssertEqual(request.query, "kanji study")
        XCTAssertEqual(request.authorUsername, "koichi")
        XCTAssertEqual(request.postCount, CommunitySearchNumericRange(minimum: 2, maximum: 10))
        XCTAssertEqual(request.viewCount, CommunitySearchNumericRange(minimum: 100, maximum: 5_000))
        XCTAssertEqual(
            request.composedQuery,
            "kanji study category:japanese-language @koichi before:2026-08-20 min_posts:2 max_posts:10 min_views:100 max_views:5000"
        )
    }

    func test_advancedSearchOfficialOptions_whenEnumerated_preserveRenderedLabelsAndWireTerms() {
        XCTAssertEqual(
            CommunitySearchScope.allCases.map(\.displayName),
            ["Posts", "Categories", "Users"]
        )
        XCTAssertEqual(
            CommunitySearchScope.allCases.map(\.websiteSearchType),
            [nil, "categories_tags", "users"]
        )
        XCTAssertEqual(
            CommunitySearchTopicPostFilter.allCases.map(\.displayName),
            [
                "are the very first post",
                "are pinned",
                "are wiki",
                "include images",
                "Matching in title only"
            ]
        )
        XCTAssertEqual(
            CommunitySearchTopicPostFilter.allCases.map(\.queryTerm),
            ["in:first", "in:pinned", "in:wiki", "with:images", "in:title"]
        )
        XCTAssertEqual(
            CommunitySearchTopicLocation.allCases.map(\.displayName),
            [
                "any",
                "are open",
                "are closed",
                "are public",
                "are archived",
                "have zero replies",
                "contain a single user",
                "are solved",
                "are unsolved"
            ]
        )
        XCTAssertEqual(
            CommunitySearchTopicLocation.allCases.compactMap(\.queryTerm),
            [
                "status:open",
                "status:closed",
                "status:public",
                "status:archived",
                "status:noreplies",
                "status:single_user",
                "status:solved",
                "status:unsolved"
            ]
        )
        XCTAssertEqual(
            CommunitySearchDateRelation.allCases.map(\.displayName),
            ["before", "after"]
        )
        XCTAssertEqual(
            CommunitySearchSort.allCases.map(\.displayName),
            [
                "Relevance",
                "Latest Post",
                "Most Liked",
                "Most Viewed",
                "Latest Topic",
                "Most Votes"
            ]
        )
        XCTAssertEqual(
            CommunitySearchSort.allCases.compactMap(\.queryTerm),
            [
                "order:latest",
                "order:likes",
                "order:views",
                "order:latest_topic",
                "order:votes"
            ]
        )
    }

    func test_advancedSearchRequest_whenOfficialPredicatesAndSortAreSelected_composesExactQuery() throws {
        let filters = CommunityAdvancedSearchFilters(
            topicPostFilters: [.titleOnly, .firstPost, .includesImages, .firstPost],
            topicLocation: .zeroReplies
        )

        let request = try filters.validatedRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            sort: .latestPost
        )

        XCTAssertTrue(request.hasAdvancedFilters)
        XCTAssertEqual(
            request.topicPostFilters,
            [.firstPost, .includesImages, .titleOnly]
        )
        XCTAssertEqual(request.topicLocation, .zeroReplies)
        XCTAssertEqual(request.sort, .latestPost)
        XCTAssertEqual(
            request.composedQuery,
            "kanji in:first with:images in:title status:noreplies order:latest"
        )
    }

    func test_searchCommunity_whenAdvancedRequestIsForwarded_preservesPredicatesAndSort() async throws {
        let expected = CommunitySearchResults.topicsAndPosts([])
        let client = RecordingCommunitySearchAPIClient(result: expected)
        let sut = CommunityRepository(apiClient: client)
        let request = try CommunityAdvancedSearchFilters(
            topicPostFilters: [.wiki, .pinned],
            topicLocation: .solved
        ).validatedRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            sort: .mostLiked
        )

        let result = try await sut.searchCommunity(request: request)
        let requests = await client.requests()

        XCTAssertEqual(result, expected)
        XCTAssertEqual(
            requests,
            [
                .init(
                    query: "kanji in:pinned in:wiki status:solved order:likes",
                    scope: .topicsAndPosts
                )
            ]
        )
    }

    func test_advancedSearchRequest_whenRawNativeOperatorIsPresent_rejectsDuplicateOrConflict() {
        let filters = CommunityAdvancedSearchFilters(
            topicPostFilters: [.pinned],
            topicLocation: .open
        )

        XCTAssertThrowsError(
            try filters.validatedRequest(
                query: "kanji in:pinned",
                scope: .topicsAndPosts,
                sort: .relevance
            )
        ) { error in
            XCTAssertEqual(
                error as? CommunityAdvancedSearchValidationError,
                .reservedTopicPostOperator
            )
        }
        XCTAssertThrowsError(
            try filters.validatedRequest(
                query: "kanji with:images",
                scope: .topicsAndPosts,
                sort: .relevance
            )
        ) { error in
            XCTAssertEqual(
                error as? CommunityAdvancedSearchValidationError,
                .reservedTopicPostOperator
            )
        }
        XCTAssertThrowsError(
            try filters.validatedRequest(
                query: "kanji status:closed",
                scope: .topicsAndPosts,
                sort: .relevance
            )
        ) { error in
            XCTAssertEqual(
                error as? CommunityAdvancedSearchValidationError,
                .reservedTopicStatusOperator
            )
        }
        XCTAssertThrowsError(
            try filters.validatedRequest(
                query: "kanji order:views",
                scope: .topicsAndPosts,
                sort: .mostLiked
            )
        ) { error in
            XCTAssertEqual(
                error as? CommunityAdvancedSearchValidationError,
                .reservedSortOperator
            )
        }
    }

    func test_advancedSearchRequest_whenRangeDescends_rejectsBeforeTransport() {
        let filters = CommunityAdvancedSearchFilters(
            postCount: CommunitySearchNumericRangeInput(minimum: "11", maximum: "3")
        )

        XCTAssertThrowsError(
            try filters.validatedRequest(
                query: "kanji",
                scope: .topicsAndPosts,
                sort: .relevance
            )
        ) { error in
            XCTAssertEqual(error as? CommunityAdvancedSearchValidationError, .descendingPostCountRange)
        }
    }

    func test_advancedSearchRequest_whenDateIsIncomplete_rejectsBeforeTransport() {
        let filters = CommunityAdvancedSearchFilters(postedDateRelation: .after)

        XCTAssertThrowsError(
            try filters.validatedRequest(
                query: "kanji",
                scope: .topicsAndPosts,
                sort: .relevance
            )
        ) { error in
            XCTAssertEqual(error as? CommunityAdvancedSearchValidationError, .incompletePostedDate)
        }
    }

    func test_createTopic_whenActionServiceSucceeds_returnsCreatedTopic() async throws {
        let createdTopic = CommunityTopic(id: 22, title: "New Topic", postsCount: 1)
        let actionService = MockCommunityActionService(createdTopic: createdTopic)
        let sut = CommunityMutationRepository(actionService: actionService)

        let result = try await sut.createTopic(title: "New Topic", raw: "Body", categoryId: 1)

        XCTAssertEqual(result, createdTopic)
    }

    func test_productionCommunityRepository_isReadOnlyAndSignedOutTopicAccessHasNoWriter() {
        let readOnly: any CommunityRepositoryProtocol = CommunityRepository(
            apiClient: MockDiscourseAPIClient()
        )
        let signedOut = CommunityTopicCreationAccess.signedOut

        XCTAssertFalse(readOnly is any CommunityMutationRepositoryProtocol)
        XCTAssertNil(signedOut.writer)
        XCTAssertNil(signedOut.reconciler)
    }

    func test_reply_whenAuthenticated_preservesExactTopicPostAndRawBody() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/posts.json")
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Api-Key"), "fixture-community-token")
            let body = try XCTUnwrap(try communityRequestBody(from: request))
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "PUT")
            XCTAssertEqual(request.url?.path, "/t/71904.json")
            XCTAssertEqual(request.url?.query, nil)
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Api-Key"), "fixture-community-token")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            let body = try XCTUnwrap(try communityRequestBody(from: request))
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        let requestQueue = DispatchQueue(label: "CommunityLikeContract.requests")
        var requests: [URLRequest] = []
        MockURLProtocol.requestHandler = { request in
            let capturedRequest = try communityRequestWithMaterializedBody(request)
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        let requestQueue = DispatchQueue(label: "CommunityBookmarkContract.requests")
        var requests: [URLRequest] = []
        MockURLProtocol.requestHandler = { request in
            let capturedRequest = try communityRequestWithMaterializedBody(request)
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        let sut = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            authStore: InMemoryCommunityAuthSessionStore(token: "fixture-community-token"),
            requestPolicy: .allowAll
        )

        MockURLProtocol.requestHandler = { _ in throw URLError(.networkConnectionLost) }
        await assertDiscourseError(.responseLost) { try await sut.like(postId: 301) }

        MockURLProtocol.requestHandler = { request in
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

        MockURLProtocol.requestHandler = { request in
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

    func test_legacyCachedCommunityModels_decodeWithNewCapabilitiesAbsent() throws {
        let postJSON = #"{"id":301,"cookedHTML":"<p>Body</p>","authorUsername":"fixture"}"#
        let post = try JSONDecoder().decode(CommunityPost.self, from: Data(postJSON.utf8))
        XCTAssertNil(post.canLike)
        XCTAssertNil(post.isLiked)
        XCTAssertNil(post.canBookmark)
        XCTAssertNil(post.isBookmarked)
        XCTAssertNil(post.bookmarkID)

        let detailJSON = #"{"topic":{"id":42,"title":"Legacy","postsCount":1,"isPinned":false,"isClosed":false,"isSolved":false},"posts":[{"id":301,"cookedHTML":"<p>Body</p>","authorUsername":"fixture"}],"orderedPostIDs":[301]}"#
        let detail = try JSONDecoder().decode(
            CommunityTopicDetail.self,
            from: Data(detailJSON.utf8)
        )
        XCTAssertNil(detail.canReply)
        XCTAssertEqual(detail.orderedPostIDs, [301])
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

private func fixedCommunityCalendar() -> Calendar {
    CommunityTopPeriodPresentation.officialCalendar(
        timeZone: TimeZone(secondsFromGMT: 0)!
    )
}

private func communityRequestWithMaterializedBody(_ request: URLRequest) throws -> URLRequest {
    let body = try communityRequestBody(from: request)
    var capturedRequest = request
    capturedRequest.httpBodyStream = nil
    capturedRequest.httpBody = body
    return capturedRequest
}

private func communityRequestBody(from request: URLRequest) throws -> Data? {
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

@MainActor
final class CommunityHubViewModelTests: XCTestCase {
    func test_init_whenTopHasNotBeenSelected_defaultsToOfficialYearPeriod() {
        let sut = CommunityHubViewModel(
            repository: PagedCommunityReadRepositoryStub(pages: [:]),
            loadsNativePreview: true
        )

        XCTAssertEqual(sut.selectedTopPeriod, .yearly)
    }

    func test_catalogTopics_whenCategoryHasMoreThanThree_preservesOfficialPreviewDensity() {
        let topics = (1...4).map {
            CommunityTopic(id: $0, title: "Topic \($0)", postsCount: $0 + 1)
        }
        let category = CommunityCategory(
            id: 10,
            name: "Japanese Language",
            topicCount: 15_214,
            topicsPerWeek: 13,
            catalogTopics: topics
        )
        let sut = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(categories: [category]),
            loadsNativePreview: true
        )

        XCTAssertEqual(sut.catalogTopics(for: category).map(\.id), [1, 2, 3])
        XCTAssertEqual(
            CommunityCategoryActivityPresentation(category: category),
            CommunityCategoryActivityPresentation(totalTopics: 15_214, topicsPerWeek: 13)
        )
        XCTAssertEqual(
            CommunityCategoryActivityPresentation(category: category).displayLabel,
            "\(15_214.formatted()) total · \(13.formatted()) / week"
        )
        XCTAssertEqual(
            CommunityCategoryActivityPresentation(category: category).accessibilityLabel,
            "\(15_214.formatted()) total, \(13.formatted()) per week"
        )

        let rootAccessibility = CommunityCategoryAccessibilityPresentation(
            category: category,
            isSubcategory: false,
            includesActivityInAction: false
        )
        XCTAssertEqual(rootAccessibility.actionLabel, "Japanese Language category")
        XCTAssertEqual(
            rootAccessibility.footerLabel,
            "\(15_214.formatted()) total, \(13.formatted()) per week"
        )

        let subcategoryAccessibility = CommunityCategoryAccessibilityPresentation(
            category: category,
            isSubcategory: true,
            includesActivityInAction: true
        )
        XCTAssertEqual(
            subcategoryAccessibility.actionLabel,
            "Japanese Language subcategory, "
                + "\(15_214.formatted()) total, \(13.formatted()) per week"
        )
        XCTAssertNil(subcategoryAccessibility.footerLabel)
    }

    func test_showTop_whenWeeklySelected_loadsWeeklyTopPage() async {
        let page = CommunityTopicPage(
            topics: [CommunityTopic(id: 70, title: "Top this week", postsCount: 12)],
            continuation: nil
        )
        let repository = PagedCommunityReadRepositoryStub(
            pages: [.init(feed: .top(.weekly), categoryId: nil, continuation: nil): .success(page)]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.showTop(period: .weekly)

        XCTAssertEqual(sut.selectedSection, .top)
        XCTAssertEqual(sut.selectedTopPeriod, .weekly)
        XCTAssertEqual(sut.visibleTopics, page.topics)
        let requests = await repository.requests()
        XCTAssertEqual(
            requests,
            [.init(feed: .top(.weekly), categoryId: nil, continuation: nil)]
        )
    }

    func test_loadTopic_whenProjectionChanges_requestsExactServerFilterAndRestoresParentProjection() async {
        let allDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Parent", postsCount: 8),
            posts: [
                CommunityPost(id: 101, cookedHTML: "First", authorUsername: "one", postNumber: 1),
                CommunityPost(id: 102, cookedHTML: "Second", authorUsername: "two", postNumber: 2)
            ],
            orderedPostIDs: [101, 102]
        )
        let topDetail = CommunityTopicDetail(
            topic: allDetail.topic,
            posts: [
                CommunityPost(id: 101, cookedHTML: "First", authorUsername: "one", postNumber: 1),
                CommunityPost(id: 108, cookedHTML: "Top", authorUsername: "eight", postNumber: 8)
            ],
            orderedPostIDs: [101, 108]
        )
        let childDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 70, title: "Child", postsCount: 1),
            posts: [CommunityPost(id: 201, cookedHTML: "Child", authorUsername: "child", postNumber: 1)]
        )
        let repository = FilteredCommunityTopicRepositoryStub(
            details: [
                .init(topicID: 42, filter: .all): allDetail,
                .init(topicID: 42, filter: .topReplies): topDetail,
                .init(topicID: 70, filter: .all): childDetail
            ]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.loadTopic(id: 42, filter: .topReplies)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [101, 108])

        await sut.loadTopic(id: 70, filter: .all)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [201])

        await sut.loadTopic(id: 42, filter: .topReplies)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [101, 108])
        let requests = await repository.recordedRequests()
        XCTAssertEqual(
            requests,
            [
                .init(topicID: 42, filter: .topReplies),
                .init(topicID: 70, filter: .all),
                .init(topicID: 42, filter: .topReplies)
            ]
        )
    }

    func test_loadTopic_whenTopRepliesFails_retryRepeatsSameFilterAndRecovers() async {
        let topDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Parent", postsCount: 8),
            posts: [
                CommunityPost(id: 101, cookedHTML: "First", authorUsername: "one", postNumber: 1),
                CommunityPost(id: 108, cookedHTML: "Top", authorUsername: "eight", postNumber: 8)
            ],
            orderedPostIDs: [101, 108]
        )
        let request = FilteredCommunityTopicRepositoryStub.Request(
            topicID: 42,
            filter: .topReplies
        )
        let repository = FilteredCommunityTopicRepositoryStub(
            results: [request: [.failure(.transport), .success(topDetail)]]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.loadTopic(id: 42, filter: .topReplies)
        XCTAssertEqual(sut.topicDetailState, .offline)

        await sut.loadTopic(id: 42, filter: .topReplies)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [101, 108])
        let requests = await repository.recordedRequests()
        XCTAssertEqual(requests, [request, request])
    }

    func test_loadTopic_whenTopRepliesIsRateLimited_blocksEarlyRetryUntilDeadline() async {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 1_000))
        let topDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Parent", postsCount: 8),
            posts: [CommunityPost(id: 108, cookedHTML: "Top", authorUsername: "eight", postNumber: 8)]
        )
        let request = FilteredCommunityTopicRepositoryStub.Request(
            topicID: 42,
            filter: .topReplies
        )
        let allRequest = FilteredCommunityTopicRepositoryStub.Request(
            topicID: 42,
            filter: .all
        )
        let allDetail = CommunityTopicDetail(
            topic: topDetail.topic,
            posts: [CommunityPost(id: 101, cookedHTML: "All", authorUsername: "one", postNumber: 1)]
        )
        let childRequest = FilteredCommunityTopicRepositoryStub.Request(
            topicID: 70,
            filter: .all
        )
        let childDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 70, title: "Child", postsCount: 1),
            posts: [CommunityPost(id: 201, cookedHTML: "Child", authorUsername: "child", postNumber: 1)]
        )
        let repository = FilteredCommunityTopicRepositoryStub(
            details: [allRequest: allDetail, childRequest: childDetail],
            results: [request: [.failure(.rateLimited(retryAfter: 30)), .success(topDetail)]]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )

        await sut.loadTopic(id: 42, filter: .topReplies)
        XCTAssertEqual(sut.topicDetailState, .rateLimited(retryAfter: 30))
        XCTAssertEqual(sut.topicRetryDeadline, Date(timeIntervalSince1970: 1_030))

        await sut.loadTopic(id: 42, filter: .topReplies)
        var requests = await repository.recordedRequests()
        XCTAssertEqual(requests, [request])

        await sut.loadTopic(id: 42, filter: .all)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [101])
        await sut.loadTopic(id: 42, filter: .topReplies)
        requests = await repository.recordedRequests()
        XCTAssertEqual(requests, [request, allRequest])
        XCTAssertEqual(sut.topicDetailState, .rateLimited(retryAfter: 30))
        XCTAssertNil(sut.topicDetail)

        await sut.loadTopic(id: 70, filter: .all)
        await sut.loadTopic(id: 42, filter: .topReplies)
        requests = await repository.recordedRequests()
        XCTAssertEqual(requests, [request, allRequest, childRequest])
        XCTAssertEqual(sut.topicDetailState, .rateLimited(retryAfter: 30))
        XCTAssertNil(sut.topicDetail)

        clock.now = Date(timeIntervalSince1970: 1_030)
        await sut.loadTopic(id: 42, filter: .topReplies)

        XCTAssertEqual(sut.visiblePosts.map(\.id), [108])
        requests = await repository.recordedRequests()
        XCTAssertEqual(requests, [request, allRequest, childRequest, request])
    }

    func test_loadTopic_whenBlockedParentReturnsWhileChildLoads_childCannotOverwriteRateLimitState() async throws {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 1_000))
        let topRequest = FilteredCommunityTopicRepositoryStub.Request(
            topicID: 42,
            filter: .topReplies
        )
        let childRequest = FilteredCommunityTopicRepositoryStub.Request(
            topicID: 70,
            filter: .all
        )
        let childDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 70, title: "Child", postsCount: 1),
            posts: [CommunityPost(id: 201, cookedHTML: "Child", authorUsername: "child", postNumber: 1)]
        )
        let repository = FilteredCommunityTopicRepositoryStub(
            details: [childRequest: childDetail],
            results: [topRequest: [.failure(.rateLimited(retryAfter: 30))]],
            heldRequests: [childRequest]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )

        await sut.loadTopic(id: 42, filter: .topReplies)
        let childLoad = Task { await sut.loadTopic(id: 70, filter: .all) }
        await repository.waitUntilStarted(childRequest)

        await sut.loadTopic(id: 42, filter: .topReplies)
        XCTAssertEqual(sut.topicDetailState, .rateLimited(retryAfter: 30))
        XCTAssertNil(sut.topicDetail)

        await repository.release(childRequest)
        await childLoad.value

        XCTAssertEqual(sut.topicDetailState, .rateLimited(retryAfter: 30))
        XCTAssertNil(sut.topicDetail)
        let requestCount = await repository.recordedRequests().count
        XCTAssertEqual(requestCount, 2)
    }

    func test_loadTopic_whenTwoProjectionsAreRateLimited_preservesEachRequestDeadline() async {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 1_000))
        let firstRequest = FilteredCommunityTopicRepositoryStub.Request(
            topicID: 42,
            filter: .topReplies
        )
        let secondRequest = FilteredCommunityTopicRepositoryStub.Request(
            topicID: 70,
            filter: .all
        )
        let firstDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "First", postsCount: 2),
            posts: [CommunityPost(id: 101, cookedHTML: "First", authorUsername: "one", postNumber: 1)]
        )
        let secondDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 70, title: "Second", postsCount: 1),
            posts: [CommunityPost(id: 201, cookedHTML: "Second", authorUsername: "two", postNumber: 1)]
        )
        let repository = FilteredCommunityTopicRepositoryStub(
            results: [
                firstRequest: [.failure(.rateLimited(retryAfter: 30)), .success(firstDetail)],
                secondRequest: [.failure(.rateLimited(retryAfter: 10)), .success(secondDetail)]
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )

        await sut.loadTopic(id: 42, filter: .topReplies)
        await sut.loadTopic(id: 70, filter: .all)

        clock.now = Date(timeIntervalSince1970: 1_010)
        await sut.loadTopic(id: 70, filter: .all)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [201])

        await sut.loadTopic(id: 42, filter: .topReplies)
        XCTAssertEqual(sut.topicDetailState, .rateLimited(retryAfter: 20))
        var requests = await repository.recordedRequests()
        XCTAssertEqual(requests, [firstRequest, secondRequest, secondRequest])

        clock.now = Date(timeIntervalSince1970: 1_030)
        await sut.loadTopic(id: 42, filter: .topReplies)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [101])
        requests = await repository.recordedRequests()
        XCTAssertEqual(requests, [firstRequest, secondRequest, secondRequest, firstRequest])
    }

    func test_loadMoreTopics_whenNextPageOverlaps_mergesOnceInServerOrder() async {
        let firstPage = CommunityTopicPage(
            topics: [
                CommunityTopic(id: 1, title: "One", postsCount: 1),
                CommunityTopic(id: 2, title: "Two", postsCount: 2)
            ],
            continuation: CommunityPageContinuation(value: "/latest?page=1")
        )
        let secondPage = CommunityTopicPage(
            topics: [
                CommunityTopic(id: 2, title: "Two updated", postsCount: 3),
                CommunityTopic(id: 3, title: "Three", postsCount: 1)
            ],
            continuation: firstPage.continuation
        )
        let repository = PagedCommunityReadRepositoryStub(
            pages: [
                .init(feed: .latest, categoryId: nil, continuation: nil): .success(firstPage),
                .init(
                    feed: .latest,
                    categoryId: nil,
                    continuation: firstPage.continuation
                ): .success(secondPage)
            ]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.showLatest()
        await sut.loadMoreTopics()
        await sut.loadMoreTopics()

        XCTAssertEqual(sut.visibleTopics.map(\.id), [1, 2, 3])
        XCTAssertEqual(sut.visibleTopics[1].title, "Two updated")
        XCTAssertFalse(sut.hasMoreTopics)
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
        let requestCount = await repository.requests().count
        XCTAssertEqual(requestCount, 2)
    }

    func test_loadMoreTopicsIfNeeded_whenRowsAppear_advancesOnlyAtVisibleBoundary() async throws {
        let topics = (1...12).map {
            CommunityTopic(id: $0, title: "Topic \($0)", postsCount: 1)
        }
        let repository = CommunityReadRepositoryStub(topicsByCategory: [nil: topics])
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            topicPageSize: 10
        )
        await sut.showLatest()

        sut.loadMoreTopicsIfNeeded(afterDisplaying: 9)

        XCTAssertEqual(sut.visibleTopics.map(\.id), Array(1...10))
        XCTAssertTrue(sut.hasMoreTopics)

        sut.loadMoreTopicsIfNeeded(afterDisplaying: 10)

        try await waitUntil { sut.topicPaginationState == .exhausted }

        XCTAssertEqual(sut.visibleTopics.map(\.id), Array(1...12))
        XCTAssertFalse(sut.hasMoreTopics)
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
    }

    func test_loadMoreTopicsIfNeeded_whenPaginationNeedsRetry_waitsForExplicitRetry() async throws {
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let firstPage = CommunityTopicPage(
            topics: [CommunityTopic(id: 1, title: "One", postsCount: 1)],
            continuation: continuation
        )
        let repository = PagedCommunityReadRepositoryStub(
            pages: [
                .init(feed: .latest, categoryId: nil, continuation: nil): .success(firstPage),
                .init(feed: .latest, categoryId: nil, continuation: continuation): .failure(
                    .transport
                )
            ]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        await sut.showLatest()

        sut.loadMoreTopicsIfNeeded(afterDisplaying: 1)
        try await waitUntil { sut.topicPaginationState == .offline }
        sut.loadMoreTopicsIfNeeded(afterDisplaying: 1)

        XCTAssertEqual(sut.topicPaginationState, .offline)
        var requestCount = await repository.requests().count
        XCTAssertEqual(requestCount, 2)

        await sut.retryMoreTopics()

        requestCount = await repository.requests().count
        XCTAssertEqual(requestCount, 3)
    }

    func test_loadMoreTopicsIfNeeded_whenAppearanceTaskIsCancelled_ownedPaginationCompletesOnce() async throws {
        let repository = CancellableCommunityPageRepository(suspendsPagination: true)
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        await sut.showLatest()

        let appearanceTask = Task { @MainActor in
            sut.loadMoreTopicsIfNeeded(afterDisplaying: 2)
            try? await Task.sleep(nanoseconds: .max)
        }
        try await repository.waitUntilPaginationStarts()

        appearanceTask.cancel()
        await appearanceTask.value
        sut.loadMoreTopicsIfNeeded(afterDisplaying: 2)

        var requestCount = await repository.requestCount()
        var cancellationCount = await repository.cancelledPaginationRequests()
        XCTAssertEqual(requestCount, 2)
        XCTAssertEqual(cancellationCount, 0)

        await repository.releasePagination()
        try await waitUntil { sut.topicPaginationState == .exhausted }

        XCTAssertEqual(sut.visibleTopics.map(\.id), [2, 3])
        requestCount = await repository.requestCount()
        cancellationCount = await repository.cancelledPaginationRequests()
        XCTAssertEqual(requestCount, 2)
        XCTAssertEqual(cancellationCount, 0)
    }

    func test_loadMoreTopicsIfNeeded_whenSourceIsInvalidated_cancelsOwnedPagination() async throws {
        let repository = CancellableCommunityPageRepository(suspendsPagination: true)
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        await sut.showLatest()
        sut.loadMoreTopicsIfNeeded(afterDisplaying: 2)
        try await repository.waitUntilPaginationStarts()

        sut.showCategories()

        try await waitUntil { await repository.cancelledPaginationRequests() == 1 }
        let requestCount = await repository.requestCount()
        XCTAssertEqual(requestCount, 2)
        XCTAssertEqual(sut.selectedSection, .categories)
    }

    private func waitUntil(_ condition: () async -> Bool) async throws {
        for _ in 0..<1_000 {
            if await condition() { return }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        throw DiscourseError.invalidResponse
    }

    func test_retryMoreTopics_whenRateLimited_preservesRowsAndRetriesSameContinuation() async {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 1_000))
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let firstPage = CommunityTopicPage(
            topics: [CommunityTopic(id: 1, title: "One", postsCount: 1)],
            continuation: continuation
        )
        let retryPage = CommunityTopicPage(
            topics: [CommunityTopic(id: 2, title: "Two", postsCount: 1)],
            continuation: nil
        )
        let repository = PagedCommunityReadRepositoryStub(
            pages: [
                .init(feed: .latest, categoryId: nil, continuation: nil): .success(firstPage),
                .init(feed: .latest, categoryId: nil, continuation: continuation): .failure(
                    .rateLimited(retryAfter: 30)
                )
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )

        await sut.showLatest()
        await sut.loadMoreTopics()

        XCTAssertEqual(sut.visibleTopics.map(\.id), [1])
        XCTAssertEqual(sut.topicPaginationState, .rateLimited(retryAfter: 30))
        XCTAssertEqual(sut.paginationRetryDeadline, Date(timeIntervalSince1970: 1_030))

        await sut.retryMoreTopics()
        let earlyRequestCount = await repository.requests().count
        XCTAssertEqual(earlyRequestCount, 2)

        await repository.setResult(
            .success(retryPage),
            for: .init(feed: .latest, categoryId: nil, continuation: continuation)
        )
        clock.now = Date(timeIntervalSince1970: 1_030)
        await sut.retryMoreTopics()

        XCTAssertEqual(sut.visibleTopics.map(\.id), [1, 2])
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
        let requestCount = await repository.requests().count
        XCTAssertEqual(requestCount, 3)
    }

    func test_retryMoreTopics_whenNavigatingAwayAndBack_preservesSourceDeadlineAndRows() async {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 1_000))
        let latestContinuation = CommunityPageContinuation(value: "/latest?page=1")
        let latestFirst = CommunityTopicPage(
            topics: [CommunityTopic(id: 1, title: "Latest", postsCount: 1)],
            continuation: latestContinuation
        )
        let latestNext = CommunityTopicPage(
            topics: [CommunityTopic(id: 2, title: "Next", postsCount: 1)],
            continuation: nil
        )
        let topFirst = CommunityTopicPage(
            topics: [CommunityTopic(id: 9, title: "Top", postsCount: 1)],
            continuation: nil
        )
        let latestInitialRequest = PagedCommunityReadRepositoryStub.Request(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        let latestNextRequest = PagedCommunityReadRepositoryStub.Request(
            feed: .latest,
            categoryId: nil,
            continuation: latestContinuation
        )
        let topRequest = PagedCommunityReadRepositoryStub.Request(
            feed: .top(.yearly),
            categoryId: nil,
            continuation: nil
        )
        let repository = PagedCommunityReadRepositoryStub(
            pages: [
                latestInitialRequest: .success(latestFirst),
                latestNextRequest: .failure(.rateLimited(retryAfter: 30)),
                topRequest: .success(topFirst)
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )

        await sut.showLatest()
        await sut.loadMoreTopics()
        XCTAssertEqual(sut.topicPaginationState, .rateLimited(retryAfter: 30))

        await sut.showTop(period: .yearly)
        await sut.showLatest()

        XCTAssertEqual(sut.visibleTopics.map(\.id), [1])
        XCTAssertEqual(sut.topicPaginationState, .rateLimited(retryAfter: 30))
        XCTAssertEqual(sut.paginationRetryDeadline, Date(timeIntervalSince1970: 1_030))
        await sut.retryMoreTopics()
        var requests = await repository.requests()
        XCTAssertEqual(requests, [latestInitialRequest, latestNextRequest, topRequest])

        await repository.setResult(.success(latestNext), for: latestNextRequest)
        clock.now = Date(timeIntervalSince1970: 1_030)
        await sut.retryMoreTopics()

        XCTAssertEqual(sut.visibleTopics.map(\.id), [1, 2])
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
        requests = await repository.requests()
        XCTAssertEqual(
            requests,
            [latestInitialRequest, latestNextRequest, topRequest, latestNextRequest]
        )
    }

    func test_topicPaginationRateLimit_whenReconstructed_blocksThenRetriesOriginalContinuationOnce() async throws {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 1_000))
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let firstPage = CommunityTopicPage(
            topics: [CommunityTopic(id: 1, title: "Retained", postsCount: 1)],
            continuation: continuation
        )
        let nextPage = CommunityTopicPage(
            topics: [CommunityTopic(id: 2, title: "Next", postsCount: 1)],
            continuation: nil
        )
        let firstRequest = PagedCommunityReadRepositoryStub.Request(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )
        let continuationRequest = PagedCommunityReadRepositoryStub.Request(
            feed: .latest,
            categoryId: nil,
            continuation: continuation
        )
        let repository = PagedCommunityReadRepositoryStub(
            pages: [
                firstRequest: .success(firstPage),
                continuationRequest: .failure(.rateLimited(retryAfter: 30))
            ]
        )
        let snapshotStore = InMemoryCommunitySnapshotStore()
        let recoveryStore = InMemoryCommunityTopicPaginationRecoveryStore()
        let partition = CommunitySnapshotPartition(rawValue: "account-a/run-a")
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")

        let first = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: snapshotStore,
            snapshotPartition: partition,
            topicPaginationRecoveryStore: recoveryStore,
            topicPaginationRecoveryScope: scope
        )
        await first.showLatest()
        await first.loadMoreTopics()

        let reconstructed = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: snapshotStore,
            snapshotPartition: partition,
            topicPaginationRecoveryStore: recoveryStore,
            topicPaginationRecoveryScope: scope
        )
        await reconstructed.showLatest()

        XCTAssertEqual(reconstructed.visibleTopics.map(\.id), [1])
        XCTAssertEqual(reconstructed.topicPaginationState, .rateLimited(retryAfter: 30))
        var requests = await repository.requests()
        XCTAssertEqual(requests, [firstRequest, continuationRequest])

        clock.now = Date(timeIntervalSince1970: 1_029)
        await reconstructed.retryMoreTopics()
        requests = await repository.requests()
        XCTAssertEqual(requests, [firstRequest, continuationRequest])

        await repository.setResult(.success(nextPage), for: continuationRequest)
        clock.now = Date(timeIntervalSince1970: 1_030)
        await reconstructed.retryMoreTopics()

        XCTAssertEqual(reconstructed.visibleTopics.map(\.id), [1, 2])
        requests = await repository.requests()
        XCTAssertEqual(requests, [firstRequest, continuationRequest, continuationRequest])
        let source = try XCTUnwrap(
            CommunityFeedRecoverySource(.feed(.latest, categoryID: nil))
        )
        let clearedRecovery = await recoveryStore.recovery(for: scope, source: source)
        XCTAssertEqual(clearedRecovery, .empty)
    }

    func test_topicPaginationRecovery_whenQuarantined_failsClosedWithoutRepositoryRead() async throws {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 1_000))
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let partition = CommunitySnapshotPartition(rawValue: "account-a/run-a")
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let savedSnapshot = CommunitySnapshot(
            source: source,
            value: CommunityTopicPage(
                topics: [CommunityTopic(id: 1, title: "Saved", postsCount: 1)],
                continuation: CommunityPageContinuation(value: "/latest?page=1")
            ),
            fetchedAt: Date(timeIntervalSince1970: 900)
        )

        for hasSavedSnapshot in [false, true] {
            let repository = PagedCommunityReadRepositoryStub(pages: [:])
            let snapshotStore = InMemoryCommunitySnapshotStore()
            if hasSavedSnapshot {
                await snapshotStore.replaceFeedSnapshot(savedSnapshot, in: partition)
            }
            let sut = CommunityHubViewModel(
                repository: repository,
                loadsNativePreview: true,
                clock: clock,
                snapshotStore: snapshotStore,
                snapshotPartition: partition,
                topicPaginationRecoveryStore: QuarantinedCommunityTopicPaginationRecoveryStore(),
                topicPaginationRecoveryScope: scope
            )

            await sut.showLatest()

            XCTAssertFalse(sut.canRetryMoreTopics(at: clock.now))
            await sut.retryMoreTopics()
            await sut.retry()
            let requests = await repository.requests()
            XCTAssertEqual(requests, [])
            XCTAssertEqual(
                sut.topicPaginationState,
                .failed("Saved pagination recovery could not be validated.")
            )
            if hasSavedSnapshot {
                XCTAssertEqual(sut.visibleTopics.map(\.id), [1])
                XCTAssertEqual(
                    sut.state,
                    .stale(
                        categoryCount: 0,
                        topicCount: 1,
                        fetchedAt: savedSnapshot.fetchedAt,
                        reason: .malformed
                    )
                )
            } else {
                XCTAssertEqual(sut.visibleTopics, [])
                XCTAssertEqual(sut.state, .malformed)
            }
        }
    }

    func test_topicPaginationRecoveryStore_scopesAccountRunAndSourceExactly() async throws {
        let store = InMemoryCommunityTopicPaginationRecoveryStore()
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let otherAccount = CommunityPaginationRecoveryScope(account: "account-b", run: "run-a")
        let otherRun = CommunityPaginationRecoveryScope(account: "account-a", run: "run-b")
        let latest = try XCTUnwrap(
            CommunityFeedRecoverySource(.feed(.latest, categoryID: nil))
        )
        let top = try XCTUnwrap(
            CommunityFeedRecoverySource(.feed(.top(.yearly), categoryID: nil))
        )
        let record = CommunityTopicPaginationRecovery(
            version: CommunityTopicPaginationRecovery.currentVersion,
            scope: scope,
            source: latest,
            orderedTopicIDs: [1],
            continuation: CommunityPageContinuation(value: "/latest?page=1"),
            retryDeadline: Date(timeIntervalSince1970: 1_030)
        )
        await store.replace(record)

        var result = await store.recovery(for: scope, source: latest)
        XCTAssertEqual(result, .recovery(record))
        result = await store.recovery(for: otherAccount, source: latest)
        XCTAssertEqual(result, .empty)
        result = await store.recovery(for: otherRun, source: latest)
        XCTAssertEqual(result, .empty)
        result = await store.recovery(for: scope, source: top)
        XCTAssertEqual(result, .empty)

        await store.clear(scope: otherAccount)
        result = await store.recovery(for: scope, source: latest)
        XCTAssertEqual(result, .recovery(record))
        await store.clear(scope: scope)
        result = await store.recovery(for: scope, source: latest)
        XCTAssertEqual(result, .empty)
    }

    func test_topicPaginationRecovery_whenExpiredOrRowsMismatch_doesNotBlockFreshLoad() async throws {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 1_000))
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let recoverySource = try XCTUnwrap(CommunityFeedRecoverySource(source))
        let snapshot = CommunitySnapshot(
            source: source,
            value: CommunityTopicPage(
                topics: [CommunityTopic(id: 1, title: "Cached", postsCount: 1)],
                continuation: continuation
            ),
            fetchedAt: clock.now
        )
        let firstRequest = PagedCommunityReadRepositoryStub.Request(
            feed: .latest,
            categoryId: nil,
            continuation: nil
        )

        for (run, topicIDs, deadline) in [
            ("expired", [1], Date(timeIntervalSince1970: 999)),
            ("row-mismatch", [2], Date(timeIntervalSince1970: 1_030))
        ] {
            let partition = CommunitySnapshotPartition(rawValue: "account-a/\(run)")
            let scope = CommunityPaginationRecoveryScope(account: "account-a", run: run)
            let snapshotStore = InMemoryCommunitySnapshotStore()
            await snapshotStore.replaceFeedSnapshot(snapshot, in: partition)
            let recoveryStore = InMemoryCommunityTopicPaginationRecoveryStore()
            await recoveryStore.replace(
                CommunityTopicPaginationRecovery(
                    version: CommunityTopicPaginationRecovery.currentVersion,
                    scope: scope,
                    source: recoverySource,
                    orderedTopicIDs: topicIDs,
                    continuation: continuation,
                    retryDeadline: deadline
                )
            )
            let repository = PagedCommunityReadRepositoryStub(
                pages: [firstRequest: .success(snapshot.value)]
            )
            let sut = CommunityHubViewModel(
                repository: repository,
                loadsNativePreview: true,
                clock: clock,
                snapshotStore: snapshotStore,
                snapshotPartition: partition,
                topicPaginationRecoveryStore: recoveryStore,
                topicPaginationRecoveryScope: scope
            )

            await sut.showLatest()

            let requests = await repository.requests()
            XCTAssertEqual(requests, [firstRequest], "variant: \(run)")
            let recovery = await recoveryStore.recovery(for: scope, source: recoverySource)
            XCTAssertEqual(recovery, .empty, "variant: \(run)")
        }
    }

    func test_userDefaultsTopicPaginationRecoveryStore_corruptAndLegacyDataFailClosed() async throws {
        let suiteName = "CommunityPaginationRecovery.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "recovery"
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let source = try XCTUnwrap(
            CommunityFeedRecoverySource(.feed(.latest, categoryID: nil))
        )

        defaults.set(Data([0xFF, 0x00]), forKey: key)
        let corruptStore = UserDefaultsCommunityTopicPaginationRecoveryStore(
            defaults: defaults,
            key: key
        )
        var result = await corruptStore.recovery(for: scope, source: source)
        XCTAssertEqual(result, .quarantined)

        defaults.set(try JSONEncoder().encode(["retryAfter": 30]), forKey: key)
        let legacyStore = UserDefaultsCommunityTopicPaginationRecoveryStore(
            defaults: defaults,
            key: key
        )
        result = await legacyStore.recovery(for: scope, source: source)
        XCTAssertEqual(result, .quarantined)
    }

    func test_loadMoreTopics_whenUnauthorizedAndForbidden_distinguishesRecoveryState() async {
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let firstPage = CommunityTopicPage(
            topics: [CommunityTopic(id: 1, title: "One", postsCount: 1)],
            continuation: continuation
        )
        let cases: [(DiscourseError, CommunityHubViewModel.PaginationState)] = [
            (.unauthorized, .signedOut),
            (.permissionDenied, .permissionDenied)
        ]

        for (error, expectedState) in cases {
            let repository = PagedCommunityReadRepositoryStub(
                pages: [
                    .init(feed: .latest, categoryId: nil, continuation: nil): .success(firstPage),
                    .init(feed: .latest, categoryId: nil, continuation: continuation): .failure(error)
                ]
            )
            let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

            await sut.showLatest()
            await sut.loadMoreTopics()

            XCTAssertEqual(sut.topicPaginationState, expectedState)
            XCTAssertEqual(sut.visibleTopics.map(\.id), [1])
        }
    }

    func test_retryMoreTopics_whenDeadlineExpires_allowsOnlyOneInFlightRetry() async throws {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 2_000))
        let repository = SingleFlightRetryCommunityRepository()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )
        await sut.showLatest()
        await sut.loadMoreTopics()
        clock.now = Date(timeIntervalSince1970: 2_010)

        let retryTask = Task { await sut.retryMoreTopics() }
        do {
            try await repository.waitUntilRetryStarts()
        } catch {
            await repository.releaseRetry()
            await retryTask.value
            throw error
        }
        let duplicateTask = Task { await sut.retryMoreTopics() }
        await duplicateTask.value
        let inFlightRequestCount = await repository.requestCount()
        XCTAssertEqual(inFlightRequestCount, 3)

        await repository.releaseRetry()
        await retryTask.value

        let finalRequestCount = await repository.requestCount()
        XCTAssertEqual(finalRequestCount, 3)
        XCTAssertEqual(sut.visibleTopics.map(\.id), [1, 2])
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
    }

    func test_showLatest_whenTopRequestIsStale_cancelsTopAndKeepsLatestLoaded() async throws {
        let repository = CancellableCommunityPageRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        let topTask = Task { await sut.showTop(period: .monthly) }
        try await repository.waitUntilTopStarts()

        await sut.showLatest()
        await topTask.value

        let cancellationCount = await repository.cancelledTopRequests()
        XCTAssertEqual(cancellationCount, 1)
        XCTAssertEqual(sut.selectedSection, .latest)
        XCTAssertEqual(sut.visibleTopics.map(\.id), [2])
        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
    }

    func test_loadMoreTopics_whenCallerCancels_recoversWithoutLosingRows() async throws {
        let repository = CancellableCommunityPageRepository(suspendsPagination: true)
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        await sut.showLatest()
        let paginationTask = Task { await sut.loadMoreTopics() }
        try await repository.waitUntilPaginationStarts()

        paginationTask.cancel()
        await paginationTask.value

        XCTAssertEqual(sut.visibleTopics.map(\.id), [2])
        XCTAssertEqual(sut.topicPaginationState, .idle)
        XCTAssertTrue(sut.hasMoreTopics)
    }

    func test_load_whenRepositoryHasOverlappingTopics_exposesDeduplicatedProgressiveList() async {
        let topics = (1...12).map {
            CommunityTopic(id: $0, title: "Topic \($0)", postsCount: $0)
        } + [CommunityTopic(id: 12, title: "Duplicate", postsCount: 12)]
        let repository = CommunityReadRepositoryStub(
            categories: [CommunityCategory(id: 4, name: "Japanese Language")],
            topicsByCategory: [nil: topics]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            topicPageSize: 10
        )

        await sut.load()

        XCTAssertEqual(sut.state, .loaded(categoryCount: 1, topicCount: 12))
        XCTAssertEqual(sut.visibleTopics.map(\.id), Array(1...10))
        XCTAssertTrue(sut.hasMoreTopics)

        await sut.loadMoreTopics()

        XCTAssertEqual(sut.visibleTopics.map(\.id), Array(1...12))
        XCTAssertFalse(sut.hasMoreTopics)
    }

    func test_selectCategory_whenCategoryHasTopics_loadsOnlyThatCategory() async {
        let category = CommunityCategory(id: 9, name: "Reading")
        let categoryTopics = [CommunityTopic(id: 31, title: "Book club", postsCount: 8)]
        let repository = CommunityReadRepositoryStub(
            categories: [category],
            topicsByCategory: [9: categoryTopics]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.selectCategory(category)
        let requestedCategoryIDs = await repository.requestedCategoryIDs()

        XCTAssertEqual(sut.selectedSection, .latest)
        XCTAssertEqual(sut.selectedCategory, category)
        XCTAssertEqual(sut.visibleTopics, categoryTopics)
        XCTAssertEqual(requestedCategoryIDs, [9])
    }

    func test_openPromotedCategory_whenRouteIdentityMatches_loadsOnlyResolvedCategory() async throws {
        let parent = CommunityCategory(id: 10, name: "Parent", slug: "parent")
        let category = CommunityCategory(
            id: 42,
            name: "Fixture Journals",
            slug: "fixture-journals",
            parentCategoryID: parent.id
        )
        let categoryTopics = [CommunityTopic(id: 31, title: "Study log", postsCount: 8)]
        let repository = CommunityReadRepositoryStub(
            categories: [parent, category],
            topicsByCategory: [category.id: categoryTopics]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        let destination = try XCTUnwrap(
            CommunityPromotedCategoryDestination(
                kind: .studyJournals,
                canonicalURL: URL(
                    string: "https://community.wanikani.com/c/parent/fixture-journals/42"
                )!
            )
        )

        let result = await sut.openPromotedCategory(destination)
        let requestedCategoryIDs = await repository.requestedCategoryIDs()

        XCTAssertEqual(result, .selected(kind: .studyJournals, categoryID: category.id))
        XCTAssertEqual(sut.selectedCategory, category)
        XCTAssertEqual(sut.visibleTopics, categoryTopics)
        XCTAssertEqual(requestedCategoryIDs, [category.id])
    }

    func test_openPromotedCategory_whenOnlyDisplayNameMatches_doesNotReadCategoryTopics() async throws {
        let parent = CommunityCategory(id: 10, name: "Parent", slug: "parent")
        let sameNameWrongIdentity = CommunityCategory(
            id: 99,
            name: "Fixture Journals",
            slug: "other-journals",
            parentCategoryID: parent.id
        )
        let repository = CommunityReadRepositoryStub(categories: [parent, sameNameWrongIdentity])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        let destination = try XCTUnwrap(
            CommunityPromotedCategoryDestination(
                kind: .studyJournals,
                canonicalURL: URL(
                    string: "https://community.wanikani.com/c/parent/fixture-journals/42"
                )!
            )
        )

        let result = await sut.openPromotedCategory(destination)
        let requestedCategoryIDs = await repository.requestedCategoryIDs()

        XCTAssertEqual(result, .unavailable(kind: .studyJournals))
        XCTAssertEqual(sut.selectedSection, .categories)
        XCTAssertNil(sut.selectedCategory)
        XCTAssertEqual(sut.unavailablePromotedCategory, .studyJournals)
        XCTAssertTrue(requestedCategoryIDs.isEmpty)
    }

    func test_openPromotedCategory_whenHandoffOnly_neverReadsRepository() async throws {
        let repository = CountingCommunityReadRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: false)
        let destination = try XCTUnwrap(
            CommunityPromotedCategoryDestination(
                kind: .bookClubs,
                canonicalURL: URL(
                    string: "https://community.wanikani.com/c/parent/fixture-book-clubs/77"
                )!
            )
        )

        let result = await sut.openPromotedCategory(destination)
        let readCallCount = await repository.readCallCount()

        XCTAssertEqual(result, .nativePreviewUnavailable(kind: .bookClubs))
        XCTAssertEqual(readCallCount, 0)
    }

    func test_openPromotedCategory_whenOlderCategoryLoadFinishesLast_keepsNewerSelection() async throws {
        let parent = CommunityCategory(id: 10, name: "Parent", slug: "parent")
        let studyJournals = CommunityCategory(
            id: 42,
            name: "Fixture Journals",
            slug: "fixture-journals",
            parentCategoryID: parent.id
        )
        let bookClubs = CommunityCategory(
            id: 77,
            name: "Fixture Book Clubs",
            slug: "fixture-book-clubs",
            parentCategoryID: parent.id
        )
        let bookClubTopics = [CommunityTopic(id: 81, title: "Book club", postsCount: 6)]
        let repository = OutOfOrderPromotedCategoryRepository(
            topicsByCategory: [bookClubs.id: bookClubTopics]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        let studyJournalsDestination = try XCTUnwrap(
            CommunityPromotedCategoryDestination(
                kind: .studyJournals,
                canonicalURL: URL(
                    string: "https://community.wanikani.com/c/parent/fixture-journals/42"
                )!
            )
        )
        let bookClubsDestination = try XCTUnwrap(
            CommunityPromotedCategoryDestination(
                kind: .bookClubs,
                canonicalURL: URL(
                    string: "https://community.wanikani.com/c/parent/fixture-book-clubs/77"
                )!
            )
        )

        let olderOpen = Task { await sut.openPromotedCategory(studyJournalsDestination) }
        try await repository.waitUntilCategoryRequestCount(1)
        let newerOpen = Task { await sut.openPromotedCategory(bookClubsDestination) }
        try await repository.waitUntilCategoryRequestCount(2)

        await repository.finishCategoryRequest(
            2,
            with: [parent, studyJournals, bookClubs]
        )
        let newerResult = await newerOpen.value
        await repository.finishCategoryRequest(
            1,
            with: [parent, studyJournals, bookClubs]
        )
        let olderResult = await olderOpen.value
        let requestedCategoryIDs = await repository.requestedCategoryIDs()

        XCTAssertEqual(newerResult, .selected(kind: .bookClubs, categoryID: bookClubs.id))
        XCTAssertEqual(olderResult, .superseded(kind: .studyJournals))
        XCTAssertEqual(sut.selectedCategory, bookClubs)
        XCTAssertEqual(sut.visibleTopics, bookClubTopics)
        XCTAssertEqual(requestedCategoryIDs, [bookClubs.id])
    }

    func test_openPromotedCategory_whenUserChoosesSearchBeforeCategoryLoadFinishes_preservesUserIntent() async throws {
        let parent = CommunityCategory(id: 10, name: "Parent", slug: "parent")
        let studyJournals = CommunityCategory(
            id: 42,
            name: "Fixture Journals",
            slug: "fixture-journals",
            parentCategoryID: parent.id
        )
        let repository = OutOfOrderPromotedCategoryRepository(topicsByCategory: [:])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        let destination = try XCTUnwrap(
            CommunityPromotedCategoryDestination(
                kind: .studyJournals,
                canonicalURL: URL(
                    string: "https://community.wanikani.com/c/parent/fixture-journals/42"
                )!
            )
        )

        let promotedOpen = Task { await sut.openPromotedCategory(destination) }
        try await repository.waitUntilCategoryRequestCount(1)

        sut.showSearch()
        await repository.finishCategoryRequest(1, with: [parent, studyJournals])

        let result = await promotedOpen.value
        let requestedCategoryIDs = await repository.requestedCategoryIDs()

        XCTAssertEqual(result, .superseded(kind: .studyJournals))
        XCTAssertEqual(sut.selectedSection, .search)
        XCTAssertNil(sut.selectedCategory)
        XCTAssertTrue(requestedCategoryIDs.isEmpty)
    }

    func test_categoryHierarchy_whenParentIdentityIsPresent_keepsChildrenOutOfRootList() async {
        let parent = CommunityCategory(id: 10, name: "Parent", slug: "parent")
        let child = CommunityCategory(
            id: 42,
            name: "Child",
            slug: "child",
            parentCategoryID: parent.id
        )
        let orphan = CommunityCategory(
            id: 77,
            name: "Visible Orphan",
            slug: "visible-orphan",
            parentCategoryID: 999
        )
        let sut = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(categories: [parent, child, orphan]),
            loadsNativePreview: true
        )

        await sut.load()

        XCTAssertEqual(sut.rootCategories, [parent, orphan])
        XCTAssertEqual(sut.subcategories(for: parent), [child])
        XCTAssertTrue(sut.subcategories(for: orphan).isEmpty)
    }

    func test_selectSubcategory_whenReturningToCategories_restoresParentAndChildContext() async {
        let parent = CommunityCategory(id: 10, name: "Japanese Language", slug: "japanese-language")
        let child = CommunityCategory(
            id: 42,
            name: "Book Clubs",
            slug: "book-clubs",
            parentCategoryID: parent.id
        )
        let repository = CommunityReadRepositoryStub(
            categories: [parent, child],
            topicsByCategory: [child.id: [CommunityTopic(id: 7, title: "Read together", postsCount: 4)]]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.load()
        await sut.selectCategory(child)
        sut.showCategories()

        XCTAssertEqual(sut.selectedSection, .categories)
        XCTAssertEqual(sut.selectedCategory, child)
        XCTAssertEqual(sut.selectedCategoryParent, parent)
        XCTAssertEqual(sut.selectedCategoryTrail, [parent, child])
    }

    func test_retryCategories_whenSelectedIDRemains_replacesRetainedMetadata() async {
        let originalParent = CommunityCategory(id: 10, name: "Japanese", slug: "japanese")
        let originalChild = CommunityCategory(
            id: 42,
            name: "Book Clubs",
            slug: "book-clubs",
            parentCategoryID: originalParent.id,
            descriptionText: "Original description",
            colorHex: "111111",
            topicCount: 2,
            topicsPerWeek: 1
        )
        let refreshedParent = CommunityCategory(id: 10, name: "Japanese Language", slug: "japanese")
        let refreshedChild = CommunityCategory(
            id: 42,
            name: "Book Clubs and Reading",
            slug: "book-clubs",
            parentCategoryID: refreshedParent.id,
            descriptionText: "Refreshed description",
            colorHex: "22AAFF",
            topicCount: 12,
            topicsPerWeek: 4
        )
        let repository = MutableCommunityCategoryRepository(
            categories: [originalParent, originalChild]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.load()
        await sut.selectCategory(originalChild)
        sut.showCategories()
        await repository.replaceCategories([refreshedParent, refreshedChild])
        await sut.retry()

        XCTAssertEqual(sut.selectedCategory, refreshedChild)
        XCTAssertEqual(sut.selectedCategoryParent, refreshedParent)
        XCTAssertEqual(sut.selectedCategoryTrail, [refreshedParent, refreshedChild])
    }

    func test_retryCategories_whenSelectedIDDisappears_clearsRetainedContext() async {
        let parent = CommunityCategory(id: 10, name: "Japanese Language", slug: "japanese-language")
        let child = CommunityCategory(
            id: 42,
            name: "Book Clubs",
            slug: "book-clubs",
            parentCategoryID: parent.id
        )
        let repository = MutableCommunityCategoryRepository(categories: [parent, child])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.load()
        await sut.selectCategory(child)
        sut.showCategories()
        await repository.replaceCategories([parent])
        await sut.retry()

        XCTAssertNil(sut.selectedCategory)
        XCTAssertNil(sut.selectedCategoryParent)
        XCTAssertTrue(sut.selectedCategoryTrail.isEmpty)
    }

    func test_search_whenQueryHasWhitespace_trimsQueryAndDistinguishesNoMatches() async {
        let repository = CommunityReadRepositoryStub(searchResults: [])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.searchQuery = "  wanikani  "

        await sut.search()
        let requestedSearchQueries = await repository.requestedSearchQueries()

        XCTAssertEqual(sut.selectedSection, .search)
        XCTAssertEqual(sut.state, .searchEmpty(query: "wanikani"))
        XCTAssertEqual(requestedSearchQueries, ["wanikani"])
    }

    func test_searchPagination_whenServerReportsMore_usesQualifierAndLoadsNextServerPage() async {
        let firstResults = CommunitySearchResults.topicsAndPosts(
            (1...50).map {
                CommunityTopicPostSearchResult(
                    topic: CommunityTopic(id: $0, title: "Kanji \($0)", postsCount: 1)
                )
            }
        )
        let secondResults = CommunitySearchResults.topicsAndPosts([
            CommunityTopicPostSearchResult(
                topic: CommunityTopic(id: 51, title: "Kanji 51", postsCount: 1)
            )
        ])
        let repository = PagedCommunitySearchRepository(pages: [
            1: CommunitySearchPage(results: firstResults, page: 1, hasMoreResults: true),
            2: CommunitySearchPage(results: secondResults, page: 2, hasMoreResults: false)
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.searchQuery = "kanji"

        await sut.search()

        XCTAssertEqual(sut.searchResultHeading, "50+ results for kanji")
        XCTAssertTrue(sut.searchHasMoreResults)
        XCTAssertEqual(sut.searchPaginationState, .idle)

        await sut.loadMoreSearchResults()

        let requestedPages = await repository.requestedPages()

        XCTAssertEqual(sut.searchResultCount, 51)
        XCTAssertEqual(sut.searchResultHeading, "51 results for kanji")
        XCTAssertFalse(sut.searchHasMoreResults)
        XCTAssertEqual(sut.searchPaginationState, .exhausted)
        XCTAssertEqual(requestedPages, [1, 2])
    }

    func test_searchPagination_whenIntermediatePageContainsOnlyDuplicates_advancesToUniqueFollowingPage() async {
        let repository = PagedCommunitySearchRepository(pages: [
            1: searchPage(ids: [1, 2], page: 1, hasMore: true),
            2: searchPage(ids: [1, 2], page: 2, hasMore: true),
            3: searchPage(ids: [3], page: 3, hasMore: false)
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.searchQuery = "kanji"

        await sut.search()
        await sut.loadMoreSearchResults()

        XCTAssertEqual(sut.searchResultCount, 2)
        XCTAssertTrue(sut.searchHasMoreResults)
        XCTAssertEqual(sut.searchPaginationState, .idle)

        await sut.loadMoreSearchResults()
        let requestedPages = await repository.requestedPages()

        XCTAssertEqual(sut.searchResultCount, 3)
        XCTAssertFalse(sut.searchHasMoreResults)
        XCTAssertEqual(sut.searchPaginationState, .exhausted)
        XCTAssertEqual(requestedPages, [1, 2, 3])
    }

    func test_searchPagination_whenSameQueryRefreshIsInFlight_rejectsLoadMoreUntilPageOneSettles() async {
        let repository = HeldRefreshPagedCommunitySearchRepository(
            initialPage: searchPage(ids: [1], page: 1, hasMore: true),
            laterPages: [2: searchPage(ids: [2], page: 2, hasMore: false)]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.searchQuery = "kanji"
        await sut.search()

        let refresh = Task { await sut.search() }
        await repository.waitUntilRefreshStarts()
        await sut.loadMoreSearchResults()

        let requestsDuringRefresh = await repository.requestedPages()
        XCTAssertEqual(requestsDuringRefresh, [1, 1])

        await repository.finishRefresh(
            with: searchPage(ids: [10], page: 1, hasMore: true)
        )
        await refresh.value
        await sut.loadMoreSearchResults()

        let requestedPages = await repository.requestedPages()
        guard case .topicsAndPosts(let results) = sut.searchResults else {
            return XCTFail("Expected topic/post search results.")
        }
        XCTAssertEqual(results.map(\.topic.id), [10, 2])
        XCTAssertEqual(requestedPages, [1, 1, 2])
        XCTAssertEqual(sut.searchPaginationState, .exhausted)
    }

    func test_searchHeading_whenFiftyResultsButServerSaysExhausted_doesNotInferPlusFromCount() async {
        let results = CommunitySearchResults.topicsAndPosts(
            (1...50).map {
                CommunityTopicPostSearchResult(
                    topic: CommunityTopic(id: $0, title: "Kanji \($0)", postsCount: 1)
                )
            }
        )
        let repository = PagedCommunitySearchRepository(pages: [
            1: CommunitySearchPage(results: results, page: 1, hasMoreResults: false)
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.searchQuery = "kanji"

        await sut.search()

        XCTAssertEqual(sut.searchResultHeading, "50 results for kanji")
        XCTAssertFalse(sut.searchHasMoreResults)
    }

    func test_searchPaginationRateLimit_withFixedClock_keepsCountdownAndRetryTruthful() async {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 10_000))
        let first = CommunitySearchPage(
            results: .topicsAndPosts([
                CommunityTopicPostSearchResult(
                    topic: CommunityTopic(id: 1, title: "Kanji 1", postsCount: 1)
                )
            ]),
            page: 1,
            hasMoreResults: true
        )
        let second = CommunitySearchPage(
            results: .topicsAndPosts([
                CommunityTopicPostSearchResult(
                    topic: CommunityTopic(id: 2, title: "Kanji 2", postsCount: 1)
                )
            ]),
            page: 2,
            hasMoreResults: false
        )
        let repository = SequencedPagedCommunitySearchRepository(pages: [
            1: [.success(first)],
            2: [.failure(.rateLimited(retryAfter: 30)), .success(second)]
        ])
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )
        sut.searchQuery = "kanji"
        await sut.search()
        await sut.loadMoreSearchResults()

        let unrelatedWallClock = Date(timeIntervalSince1970: 90_000)
        XCTAssertEqual(sut.searchPaginationState, .rateLimited(retryAfter: 30))
        XCTAssertEqual(sut.searchRetrySecondsRemaining(at: unrelatedWallClock), 30)
        XCTAssertFalse(sut.canRetryMoreSearchResults(atWallClockDate: unrelatedWallClock))

        clock.now = clock.now.addingTimeInterval(30)
        XCTAssertEqual(sut.searchRetrySecondsRemaining(at: unrelatedWallClock), 0)
        XCTAssertTrue(sut.canRetryMoreSearchResults(atWallClockDate: unrelatedWallClock))

        await sut.retryMoreSearchResults()
        let requestedPages = await repository.requestedPages()

        XCTAssertEqual(sut.searchResultCount, 2)
        XCTAssertEqual(sut.searchPaginationState, .exhausted)
        XCTAssertEqual(requestedPages, [1, 2, 2])
    }

    func test_searchPagination_whenResponseIsUnavailableOrMalformed_preservesTypedState() async {
        let cases: [(DiscourseError, CommunityHubViewModel.PaginationState)] = [
            (.server(statusCode: 404), .unavailable),
            (.decodeFailure, .malformed),
            (.invalidResponse, .malformed)
        ]

        for (error, expectedState) in cases {
            let repository = SequencedPagedCommunitySearchRepository(pages: [
                1: [.success(searchPage(ids: [1], page: 1, hasMore: true))],
                2: [.failure(error)]
            ])
            let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
            sut.searchQuery = "kanji"
            await sut.search()

            await sut.loadMoreSearchResults()

            XCTAssertEqual(sut.searchPaginationState, expectedState)
            XCTAssertTrue(sut.canRetryMoreSearchResults(at: Date()))
            XCTAssertEqual(sut.searchResultCount, 1)
        }
    }

    func test_searchPagination_afterReconstructionAndOfflineRefresh_restoresDurableContinuation() async {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 20_000))
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "fixture-active")
        let initialRepository = SequencedPagedCommunitySearchRepository(pages: [
            1: [.success(searchPage(ids: [1], page: 1, hasMore: true))],
            2: [.success(searchPage(ids: [2], page: 2, hasMore: true))]
        ])
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: initialRepository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )
        initial?.searchQuery = "kanji"
        await initial?.search()
        await initial?.loadMoreSearchResults()
        initial = nil

        let restoredRepository = SequencedPagedCommunitySearchRepository(pages: [
            1: [.failure(.transport)],
            3: [.success(searchPage(ids: [3], page: 3, hasMore: false))]
        ])
        let restored = CommunityHubViewModel(
            repository: restoredRepository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )
        restored.searchQuery = "kanji"

        await restored.search()

        XCTAssertEqual(restored.searchResultCount, 2)
        XCTAssertTrue(restored.searchHasMoreResults)
        XCTAssertEqual(restored.searchPaginationState, .idle)

        await restored.loadMoreSearchResults()
        let requestedPages = await restoredRepository.requestedPages()

        XCTAssertEqual(restored.searchResultCount, 3)
        XCTAssertEqual(restored.searchPaginationState, .exhausted)
        XCTAssertEqual(requestedPages, [1, 3])
    }

    private func searchPage(
        ids: [Int],
        page: Int,
        hasMore: Bool
    ) -> CommunitySearchPage {
        CommunitySearchPage(
            results: .topicsAndPosts(ids.map {
                CommunityTopicPostSearchResult(
                    topic: CommunityTopic(id: $0, title: "Kanji \($0)", postsCount: 1)
                )
            }),
            page: page,
            hasMoreResults: hasMore
        )
    }

    func test_advancedSearch_whenNumericRangeIsInvalid_blocksRepositoryAndShowsLocalCorrection() async {
        let repository = CommunityReadRepositoryStub(searchResults: [])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.searchQuery = "kanji"
        sut.setAdvancedSearchPostMinimum("10")
        sut.setAdvancedSearchPostMaximum("2")

        await sut.search()
        let requests = await repository.requestedSearchQueries()

        XCTAssertEqual(
            sut.advancedSearchValidationMessage,
            CommunityAdvancedSearchValidationError.descendingPostCountRange.message
        )
        XCTAssertTrue(requests.isEmpty)
    }

    func test_advancedSearch_whenInvalidResubmissionCancelsHeldRequest_olderResultCannotPublish() async throws {
        let repository = ControllableScopedCommunitySearchRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        let olderResult = CommunitySearchResults.topicsAndPosts([
            CommunityTopicPostSearchResult(
                topic: CommunityTopic(id: 1, title: "Older result", postsCount: 1)
            )
        ])
        sut.searchQuery = "kanji"
        let olderSearch = Task { await sut.search() }
        try await repository.waitUntilSearchStarts(
            query: "kanji",
            scope: .topicsAndPosts
        )

        sut.setAdvancedSearchPostMinimum("10")
        sut.setAdvancedSearchPostMaximum("2")
        await sut.search()
        await repository.finish(
            query: "kanji",
            scope: .topicsAndPosts,
            with: olderResult
        )
        await olderSearch.value

        XCTAssertTrue(sut.topicPostSearchResults.isEmpty)
        XCTAssertEqual(
            sut.advancedSearchValidationMessage,
            CommunityAdvancedSearchValidationError.descendingPostCountRange.message
        )
    }

    func test_clearAdvancedSearchFilters_whenQueryExists_preservesQueryAndClearsCount() {
        let sut = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true
        )
        sut.searchQuery = "kanji"
        sut.setAdvancedSearchExpanded(true)
        sut.setAdvancedSearchAuthor("koichi")
        sut.setAdvancedSearchViewMinimum("100")

        sut.clearAdvancedSearchFilters()

        XCTAssertEqual(sut.searchQuery, "kanji")
        XCTAssertEqual(sut.activeAdvancedSearchFilterCount, 0)
        XCTAssertFalse(sut.canClearAdvancedSearch)
        XCTAssertTrue(sut.isAdvancedSearchExpanded)
    }

    func test_canClearAdvancedSearch_whenOnlySortIsSelected_clearsSortTruthfully() {
        let sut = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true
        )

        sut.setAdvancedSearchSort(.mostLiked)

        XCTAssertTrue(sut.canClearAdvancedSearch)
        sut.clearAdvancedSearchFilters()
        XCTAssertEqual(sut.advancedSearchSort, .relevance)
        XCTAssertFalse(sut.canClearAdvancedSearch)
    }

    func test_advancedSearch_whenRawNativeOperatorConflicts_blocksRepositoryWithCorrection() async {
        let repository = CommunityReadRepositoryStub(searchResults: [])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.setSearchQuery("kanji status:closed")
        sut.setAdvancedSearchTopicLocation(.open)

        await sut.search()

        XCTAssertEqual(
            sut.advancedSearchValidationMessage,
            CommunityAdvancedSearchValidationError.reservedTopicStatusOperator.message
        )
        let requests = await repository.requestedSearchQueries()
        XCTAssertTrue(requests.isEmpty)
    }

    func test_retry_whenAdvancedSearchFails_repeatsFrozenRequestDespiteDraftEdits() async {
        let repository = SequencedScopedCommunitySearchRepository(results: [
            .failure(.transport),
            .success(.topicsAndPosts([]))
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.searchQuery = "kanji"
        sut.addAdvancedSearchTopicPostFilter(.includesImages)
        sut.addAdvancedSearchTopicPostFilter(.firstPost)
        sut.setAdvancedSearchTopicLocation(.archived)
        sut.setAdvancedSearchSort(.latestPost)
        sut.setAdvancedSearchAuthor("koichi")
        sut.setAdvancedSearchPostMinimum("2")

        await sut.search()
        sut.searchQuery = "edited"
        sut.removeAdvancedSearchTopicPostFilter(.firstPost)
        sut.addAdvancedSearchTopicPostFilter(.titleOnly)
        sut.setAdvancedSearchTopicLocation(.open)
        sut.setAdvancedSearchSort(.mostVotes)
        sut.setAdvancedSearchAuthor("someone-else")
        await sut.retry()
        let requests = await repository.requests()

        XCTAssertEqual(sut.searchQuery, "kanji")
        XCTAssertEqual(
            sut.advancedSearchFilters.topicPostFilters,
            [.firstPost, .includesImages]
        )
        XCTAssertEqual(sut.advancedSearchFilters.topicLocation, .archived)
        XCTAssertEqual(sut.advancedSearchSort, .latestPost)
        XCTAssertEqual(sut.advancedSearchFilters.authorInput, "koichi")
        XCTAssertEqual(sut.advancedSearchFilters.postCount.minimum, "2")
        XCTAssertEqual(
            requests.map(\.query),
            [
                "kanji in:first with:images status:archived @koichi min_posts:2 order:latest",
                "kanji in:first with:images status:archived @koichi min_posts:2 order:latest"
            ]
        )
        XCTAssertEqual(sut.state, .searchEmpty(query: "kanji"))
    }

    func test_advancedSearch_whenOlderFilteredResponseFinishesLast_keepsNewerResults() async throws {
        let repository = ControllableScopedCommunitySearchRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        let oldResult = CommunitySearchResults.topicsAndPosts([
            CommunityTopicPostSearchResult(
                topic: CommunityTopic(id: 1, title: "Old", postsCount: 1)
            )
        ])
        let newResult = CommunitySearchResults.topicsAndPosts([
            CommunityTopicPostSearchResult(
                topic: CommunityTopic(id: 2, title: "New", postsCount: 1)
            )
        ])

        sut.searchQuery = "kanji"
        sut.addAdvancedSearchTopicPostFilter(.firstPost)
        let olderSearch = Task { await sut.search() }
        try await repository.waitUntilSearchStarts(
            query: "kanji in:first",
            scope: .topicsAndPosts
        )

        sut.addAdvancedSearchTopicPostFilter(.includesImages)
        let newerSearch = Task { await sut.search() }
        try await repository.waitUntilSearchStarts(
            query: "kanji in:first with:images",
            scope: .topicsAndPosts
        )
        await repository.finish(
            query: "kanji in:first with:images",
            scope: .topicsAndPosts,
            with: newResult
        )
        await repository.finish(
            query: "kanji in:first",
            scope: .topicsAndPosts,
            with: oldResult
        )
        await newerSearch.value
        await olderSearch.value

        XCTAssertEqual(sut.topicPostSearchResults.map(\.topic.id), [2])
        XCTAssertEqual(sut.submittedSearchQuery, "kanji")
        XCTAssertEqual(
            sut.advancedSearchFilters.topicPostFilters,
            [.firstPost, .includesImages]
        )
    }

    func test_advancedSearchPersistence_whenRestored_retainsFormWithoutDispatching() async {
        let store = InMemoryCommunityAdvancedSearchStateStore()
        let restoredRepository = CommunityReadRepositoryStub()
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true,
            advancedSearchStateStore: store
        )
        initial?.searchQuery = "kanji"
        initial?.setAdvancedSearchExpanded(true)
        initial?.setAdvancedSearchAuthor("koichi")
        initial?.setAdvancedSearchDateRelation(.after)
        initial?.setAdvancedSearchDate("2026-08-20")
        await initial?.persistAdvancedSearchState()
        initial = nil

        let restored = CommunityHubViewModel(
            repository: restoredRepository,
            loadsNativePreview: true,
            advancedSearchStateStore: store
        )
        await restored.restoreAdvancedSearchState()
        let searchRequests = await restoredRepository.requestedSearchQueries()

        XCTAssertEqual(restored.searchQuery, "kanji")
        XCTAssertTrue(restored.isAdvancedSearchExpanded)
        XCTAssertEqual(restored.advancedSearchFilters.authorInput, "koichi")
        XCTAssertEqual(restored.advancedSearchFilters.postedDateRelation, .after)
        XCTAssertEqual(restored.advancedSearchFilters.postedDateInput, "2026-08-20")
        XCTAssertTrue(searchRequests.isEmpty)
    }

    func test_advancedSearchPersistence_whenLegacyStateIsDecoded_preservesScalarOrEmptyPredicate() throws {
        let emptyData = Data(
            #"{"query":"kanji","scope":"topicsAndPosts","isExpanded":true,"filters":{"topicLocation":"any","authorInput":"","postedDateInput":"","postCount":{"minimum":"","maximum":""},"viewCount":{"minimum":"","maximum":""}},"sort":"relevance"}"#.utf8
        )
        let scalarData = Data(
            #"{"query":"kanji","scope":"topicsAndPosts","isExpanded":true,"filters":{"topicPostFilter":"wiki","topicLocation":"any","authorInput":"","postedDateInput":"","postCount":{"minimum":"","maximum":""},"viewCount":{"minimum":"","maximum":""}},"sort":"relevance"}"#.utf8
        )

        let emptyState = try JSONDecoder().decode(
            CommunityAdvancedSearchPersistedState.self,
            from: emptyData
        )
        let scalarState = try JSONDecoder().decode(
            CommunityAdvancedSearchPersistedState.self,
            from: scalarData
        )

        XCTAssertTrue(emptyState.filters.topicPostFilters.isEmpty)
        XCTAssertEqual(scalarState.filters.topicPostFilters, [.wiki])
        XCTAssertEqual(scalarState.filters.topicLocation, .any)
        XCTAssertEqual(scalarState.sort, .relevance)
    }

    func test_advancedSearchOfficialOptions_whenSubmitted_persistRestoreAndRecordExactRequest() async throws {
        let expected = try CommunityAdvancedSearchFilters(
            topicPostFilters: [.includesImages, .firstPost],
            topicLocation: .archived
        ).validatedRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            sort: .mostViewed
        )
        let store = InMemoryCommunityAdvancedSearchStateStore()
        let recorder = CommunityFixtureAdvancedSearchRequestRecorder(
            expectedRequests: [expected]
        )
        let sut = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(searchResults: []),
            loadsNativePreview: true,
            advancedSearchStateStore: store,
            advancedSearchRequestRecorder: recorder
        )
        sut.setSearchQuery("kanji")
        sut.setAdvancedSearchExpanded(true)
        sut.addAdvancedSearchTopicPostFilter(.includesImages)
        sut.addAdvancedSearchTopicPostFilter(.firstPost)
        sut.setAdvancedSearchTopicLocation(.archived)
        sut.setAdvancedSearchSort(.mostViewed)

        await sut.search()

        let recorded = await recorder.recordedRequests()
        XCTAssertEqual(recorded, [expected])

        let restored = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true,
            advancedSearchStateStore: store
        )
        await restored.restoreAdvancedSearchState()

        XCTAssertEqual(restored.searchQuery, "kanji")
        XCTAssertTrue(restored.isAdvancedSearchExpanded)
        XCTAssertEqual(
            restored.advancedSearchFilters.topicPostFilters,
            [.firstPost, .includesImages]
        )
        XCTAssertEqual(restored.advancedSearchFilters.topicLocation, .archived)
        XCTAssertEqual(restored.advancedSearchSort, .mostViewed)
    }

    func test_advancedSearchDraft_whenTopicFilterIsSelected_persistsAndDispatchesSameRequest() async throws {
        let expected = try CommunityAdvancedSearchFilters(authorInput: "koichi").validatedRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            sort: .relevance
        )
        let store = InMemoryCommunityAdvancedSearchStateStore()
        let recorder = CommunityFixtureAdvancedSearchRequestRecorder(
            expectedRequests: [expected]
        )
        let repository = CommunityRecoveryRegressionRepository(
            pageResults: [
                .init(feed: .latest, continuation: nil): [
                    .success(CommunityTopicPage(
                        topics: [CommunityTopic(id: 1, title: "Latest", postsCount: 1)],
                        continuation: CommunityPageContinuation(value: "/latest?page=1")
                    ))
                ]
            ],
            searchResults: [expected.composedQuery: [.success(.topicsAndPosts([]))]]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            advancedSearchStateStore: store,
            advancedSearchRequestRecorder: recorder
        )

        await sut.load()
        XCTAssertTrue(sut.hasMoreTopics)
        sut.setSearchQuery("kanji")
        sut.setAdvancedSearchAuthor("koichi")
        await sut.persistAdvancedSearchState()
        await sut.search()

        let persisted = await store.load()
        let requests = await recorder.recordedRequests()
        XCTAssertEqual(persisted?.sort, .relevance)
        XCTAssertEqual(persisted?.filters.authorInput, "koichi")
        XCTAssertEqual(requests, [expected])
        XCTAssertFalse(sut.hasMoreTopics)
    }

    func test_search_whenCategoryScopeSelected_ignoresTopicFiltersAndRetainsDraftForRestoration() async throws {
        let repository = ScopedCommunitySearchRepository(results: [
            .categories: .categories([]),
            .topicsAndPosts: .topicsAndPosts([])
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.setSearchQuery("kanji")
        sut.setAdvancedSearchAuthor("koichi")
        sut.setAdvancedSearchPostMinimum("not-a-number")

        await sut.selectSearchScope(.categories)

        XCTAssertEqual(sut.selectedSearchScope, .categories)
        XCTAssertEqual(sut.advancedSearchFilters.authorInput, "koichi")
        XCTAssertEqual(sut.advancedSearchFilters.postCount.minimum, "not-a-number")
        XCTAssertNil(sut.advancedSearchValidationMessage)
        let categoryRequests = await repository.requests()
        XCTAssertEqual(
            categoryRequests,
            [.init(query: "kanji", scope: .categories)]
        )

        sut.setAdvancedSearchPostMinimum("2")
        await sut.selectSearchScope(.topicsAndPosts)

        let restoredTopicRequests = await repository.requests()
        XCTAssertEqual(
            restoredTopicRequests,
            [
                .init(query: "kanji", scope: .categories),
                .init(query: "kanji @koichi min_posts:2", scope: .topicsAndPosts)
            ]
        )
    }

    func test_search_whenUserScopeSelected_dispatchesPlainRequestDespiteInvalidTopicDraft() async {
        let repository = ScopedCommunitySearchRepository(results: [
            .users: .users([])
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        await sut.selectSearchScope(.users)
        sut.setSearchQuery("koichi")
        sut.setAdvancedSearchDateRelation(.after)
        sut.setAdvancedSearchDate("")

        await sut.search()

        XCTAssertNil(sut.advancedSearchValidationMessage)
        let requests = await repository.requests()
        XCTAssertEqual(
            requests,
            [.init(query: "koichi", scope: .users)]
        )
    }

    func test_advancedSearchPersistence_whenOlderSaveIsHeld_newestDurableStateWins() async {
        let store = ControlledCommunityAdvancedSearchStateStore()
        let sut = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true,
            advancedSearchStateStore: store
        )

        sut.setSearchQuery("older")
        await store.waitUntilSaveCount(1)
        sut.setSearchQuery("newest")
        let explicitPersistence = Task { await sut.persistAdvancedSearchState() }
        for _ in 0..<20 { await Task.yield() }

        let startsBeforeRelease = await store.startedStates()
        XCTAssertEqual(startsBeforeRelease.map(\.query), ["older"])

        await store.releaseSave(0)
        await explicitPersistence.value
        await store.waitUntilSaveCount(3)
        let startedStates = await store.startedStates()
        let durableState = await store.durableState()

        XCTAssertEqual(startedStates.map(\.query), ["older", "newest", "newest"])
        XCTAssertEqual(durableState?.query, "newest")
    }

    func test_fixtureAdvancedSearchRecorder_whenRequestIsUnexpected_deniesBeforeRepository() async throws {
        let expected = try CommunityAdvancedSearchFilters(authorInput: "alice").validatedRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            sort: .relevance
        )
        let unexpected = try CommunityAdvancedSearchFilters(authorInput: "bob").validatedRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            sort: .relevance
        )
        let recorder = CommunityFixtureAdvancedSearchRequestRecorder(
            expectedRequests: [expected]
        )

        do {
            try await recorder.record(unexpected)
            XCTFail("Expected the fixture recorder to reject an unexpected request")
        } catch let error as DiscourseError {
            XCTAssertEqual(error, .invalidResponse)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        let recordedRequests = await recorder.recordedRequests()
        XCTAssertTrue(recordedRequests.isEmpty)
    }

    func test_advancedSearch_whenFixtureRecorderAcceptsRequest_recordsExactContract() async throws {
        let expected = try CommunityAdvancedSearchFilters(
            authorInput: "koichi",
            viewCount: .init(minimum: "100")
        ).validatedRequest(
            query: "kanji",
            scope: .topicsAndPosts,
            sort: .relevance
        )
        let recorder = CommunityFixtureAdvancedSearchRequestRecorder(
            expectedRequests: [expected]
        )
        let sut = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(searchResults: []),
            loadsNativePreview: true,
            advancedSearchRequestRecorder: recorder
        )
        sut.searchQuery = "kanji"
        sut.setAdvancedSearchAuthor("koichi")
        sut.setAdvancedSearchViewMinimum("100")

        await sut.search()

        let requests = await recorder.recordedRequests()
        XCTAssertEqual(requests, [expected])
        XCTAssertEqual(sut.state, .searchEmpty(query: "kanji"))
    }

    @MainActor
    func test_searchScope_whenSwitchingWithRetainedQuery_loadsOfficialFamiliesAndRestoresCachedScope() async {
        let topic = CommunityTopic(id: 10, title: "Dashboard topic", postsCount: 2)
        let repository = ScopedCommunitySearchRepository(results: [
            .topicsAndPosts: .topicsAndPosts([
                CommunityTopicPostSearchResult(topic: topic, postID: 101, authorUsername: "alice")
            ]),
            .categories: .categories([
                CommunityCategorySearchResult(id: 1, name: "WaniKani", slug: "wanikani")
            ]),
            .users: .users([
                CommunityUserSearchResult(id: 7, username: "koichi", displayName: "Koichi")
            ])
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        sut.searchQuery = " dashboard "

        await sut.search()
        await sut.selectSearchScope(.categories)
        await sut.selectSearchScope(.users)
        await sut.selectSearchScope(.topicsAndPosts)
        let requests = await repository.requests()

        XCTAssertEqual(sut.searchQuery, "dashboard")
        XCTAssertEqual(sut.selectedSearchScope, .topicsAndPosts)
        XCTAssertEqual(sut.searchResultCount, 1)
        XCTAssertEqual(
            requests,
            [
                .init(query: "dashboard", scope: .topicsAndPosts),
                .init(query: "dashboard", scope: .categories),
                .init(query: "dashboard", scope: .users)
            ]
        )
    }

    @MainActor
    func test_searchScope_whenCurrentQueryChanges_doesNotRestoreDifferentScopeQuery() async {
        let repository = ScopedCommunitySearchRepository(results: [
            .topicsAndPosts: .topicsAndPosts([]),
            .categories: .categories([])
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        sut.searchQuery = "dashboard"

        await sut.search()
        await sut.selectSearchScope(.categories)
        sut.searchQuery = "api"
        await sut.search()
        await sut.selectSearchScope(.topicsAndPosts)
        let requests = await repository.requests()

        XCTAssertEqual(sut.searchQuery, "api")
        XCTAssertEqual(sut.submittedSearchQuery, "api")
        XCTAssertEqual(
            requests,
            [
                .init(query: "dashboard", scope: .topicsAndPosts),
                .init(query: "dashboard", scope: .categories),
                .init(query: "api", scope: .categories),
                .init(query: "api", scope: .topicsAndPosts)
            ]
        )
    }

    @MainActor
    func test_search_whenReplacementQueryFails_clearsStaleRowsAndKeepsFailedQuery() async {
        let oldTopic = CommunityTopic(id: 1, title: "Old result", postsCount: 2)
        let repository = SequencedScopedCommunitySearchRepository(results: [
            .success(.topicsAndPosts([CommunityTopicPostSearchResult(topic: oldTopic)])),
            .failure(.transport)
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        sut.searchQuery = "old"
        await sut.search()

        sut.searchQuery = "replacement"
        await sut.search()

        XCTAssertEqual(sut.state, .offline)
        XCTAssertEqual(sut.submittedSearchQuery, "replacement")
        XCTAssertEqual(sut.searchResultCount, 0)
        XCTAssertTrue(sut.topicPostSearchResults.isEmpty)
    }

    @MainActor
    func test_showSearch_afterLeavingTypedFailure_restoresFrozenRequestAndRetryState() async {
        let cases: [(DiscourseError, CommunityHubViewModel.State)] = [
            (.transport, .offline),
            (.server(statusCode: 503), .serverError(statusCode: 503)),
            (.rateLimited(retryAfter: 30), .rateLimited(retryAfter: 30))
        ]

        for (error, expectedState) in cases {
            let now = Date(timeIntervalSince1970: 1_000)
            let clock = MutableCommunityClock(now: now)
            let repository = SequencedScopedCommunitySearchRepository(results: [
                .failure(error),
                .failure(error)
            ])
            let sut = CommunityHubViewModel(
                repository: repository,
                loadsNativePreview: true,
                clock: clock
            )
            sut.showSearch()
            await sut.selectSearchScope(.users)
            sut.searchQuery = "dashboard"
            await sut.search()

            sut.searchQuery = "unsubmitted edit"
            await sut.showLatest()
            if case .rateLimited = expectedState {
                clock.now = now.addingTimeInterval(10)
            }
            sut.showSearch()

            XCTAssertEqual(sut.selectedSection, .search)
            XCTAssertEqual(sut.selectedSearchScope, .users)
            XCTAssertEqual(sut.searchQuery, "dashboard")
            XCTAssertEqual(sut.submittedSearchQuery, "dashboard")
            XCTAssertEqual(sut.searchResultCount, 0)
            if case .rateLimited = expectedState {
                XCTAssertEqual(sut.state, .rateLimited(retryAfter: 20))
                XCTAssertEqual(sut.listRetrySecondsRemaining(atWallClockDate: clock.now), 20)
                XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: clock.now))
                clock.now = now.addingTimeInterval(30)
            } else {
                XCTAssertEqual(sut.state, expectedState)
            }

            await sut.retry()
            let requests = await repository.requests()

            XCTAssertEqual(sut.state, expectedState)
            XCTAssertEqual(
                requests,
                [
                    .init(query: "dashboard", scope: .users),
                    .init(query: "dashboard", scope: .users)
                ]
            )
            if case .rateLimited = expectedState {
                XCTAssertEqual(
                    sut.listRetrySecondsRemaining(atWallClockDate: clock.now),
                    30
                )
                XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: clock.now))
            }
        }
    }

    @MainActor
    func test_showSearch_afterNewerInvalidSubmission_doesNotRestoreSupersededFailure() async {
        let repository = SequencedScopedCommunitySearchRepository(results: [
            .failure(.transport)
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        sut.searchQuery = "dashboard"
        await sut.search()
        XCTAssertEqual(sut.state, .offline)

        sut.searchQuery = "replacement"
        sut.setAdvancedSearchPostMinimum("not-a-number")
        await sut.search()

        XCTAssertEqual(
            sut.advancedSearchValidationMessage,
            CommunityAdvancedSearchValidationError.invalidPostCountMinimum.message
        )
        XCTAssertEqual(sut.state, .searchEmpty(query: "replacement"))
        XCTAssertEqual(sut.submittedSearchQuery, "replacement")

        await sut.showLatest()
        sut.showSearch()
        let requests = await repository.requests()

        XCTAssertEqual(sut.searchQuery, "replacement")
        XCTAssertEqual(sut.submittedSearchQuery, "replacement")
        XCTAssertEqual(sut.state, .searchEmpty(query: "replacement"))
        XCTAssertEqual(
            sut.advancedSearchValidationMessage,
            CommunityAdvancedSearchValidationError.invalidPostCountMinimum.message
        )
        XCTAssertEqual(requests, [.init(query: "dashboard", scope: .topicsAndPosts)])
    }

    @MainActor
    func test_restoredSearchDraft_afterProcessReconstruction_doesNotRestoreTransientFailureOrDispatch() async {
        let store = InMemoryCommunityAdvancedSearchStateStore()
        let initialRepository = SequencedScopedCommunitySearchRepository(results: [
            .failure(.server(statusCode: 503))
        ])
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: initialRepository,
            loadsNativePreview: true,
            advancedSearchStateStore: store
        )
        initial?.showSearch()
        initial?.searchQuery = "dashboard"
        await initial?.search()
        XCTAssertEqual(initial?.state, .serverError(statusCode: 503))
        initial = nil

        let restoredRepository = ScopedCommunitySearchRepository(results: [
            .topicsAndPosts: .topicsAndPosts([])
        ])
        let restored = CommunityHubViewModel(
            repository: restoredRepository,
            loadsNativePreview: true,
            advancedSearchStateStore: store
        )
        await restored.restoreAdvancedSearchState()
        restored.showSearch()
        let requests = await restoredRepository.requests()

        XCTAssertEqual(restored.searchQuery, "dashboard")
        XCTAssertEqual(restored.selectedSearchScope, .topicsAndPosts)
        XCTAssertEqual(restored.state, .searchEmpty(query: ""))
        XCTAssertEqual(restored.submittedSearchQuery, "")
        XCTAssertTrue(requests.isEmpty)
    }

    @MainActor
    func test_showSearch_afterNewerSearchIntent_doesNotRestoreSupersededFailure() async {
        let repository = SequencedScopedCommunitySearchRepository(results: [
            .failure(.transport),
            .success(.topicsAndPosts([]))
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        sut.searchQuery = "dashboard"
        await sut.search()
        XCTAssertEqual(sut.state, .offline)

        sut.searchQuery = "api"
        await sut.search()
        await sut.showLatest()
        sut.showSearch()

        XCTAssertEqual(sut.state, .searchEmpty(query: "api"))
        XCTAssertEqual(sut.searchQuery, "api")
        XCTAssertEqual(sut.submittedSearchQuery, "api")
        let requests = await repository.requests()
        XCTAssertEqual(
            requests,
            [
                .init(query: "dashboard", scope: .topicsAndPosts),
                .init(query: "api", scope: .topicsAndPosts)
            ]
        )
    }

    @MainActor
    func test_retry_whenScopedSearchFailed_repeatsExactScopeAndQuery() async {
        let repository = SequencedScopedCommunitySearchRepository(results: [
            .failure(.transport),
            .success(.users([CommunityUserSearchResult(id: 7, username: "koichi")]))
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        await sut.selectSearchScope(.users)
        sut.searchQuery = "koichi"
        sut.setAdvancedSearchAuthor("retained-author")
        sut.setAdvancedSearchPostMinimum("invalid-topic-draft")

        await sut.search()
        XCTAssertEqual(sut.state, .offline)
        XCTAssertEqual(sut.advancedSearchFilters.authorInput, "retained-author")
        XCTAssertEqual(
            sut.advancedSearchFilters.postCount.minimum,
            "invalid-topic-draft"
        )
        sut.searchQuery = "edited but not submitted"

        await sut.retry()
        let requests = await repository.requests()

        XCTAssertEqual(sut.selectedSearchScope, .users)
        XCTAssertEqual(sut.searchQuery, "koichi")
        XCTAssertEqual(sut.searchResultCount, 1)
        XCTAssertEqual(sut.advancedSearchFilters.authorInput, "retained-author")
        XCTAssertEqual(
            sut.advancedSearchFilters.postCount.minimum,
            "invalid-topic-draft"
        )
        XCTAssertEqual(
            requests,
            [
                .init(query: "koichi", scope: .users),
                .init(query: "koichi", scope: .users)
            ]
        )

        await sut.selectSearchScope(.topicsAndPosts)

        XCTAssertEqual(sut.selectedSearchScope, .topicsAndPosts)
        XCTAssertEqual(sut.advancedSearchFilters.authorInput, "retained-author")
        XCTAssertEqual(
            sut.advancedSearchFilters.postCount.minimum,
            "invalid-topic-draft"
        )
        XCTAssertEqual(
            sut.advancedSearchValidationMessage,
            CommunityAdvancedSearchValidationError.invalidPostCountMinimum.message
        )
        let requestsAfterReturningToTopics = await repository.requests()
        XCTAssertEqual(requestsAfterReturningToTopics, requests)
    }

    @MainActor
    func test_searchEmpty_onlyTopicsAndPostsOffersQueryPreservingGoogleFallback() async {
        let repository = ScopedCommunitySearchRepository(results: [
            .topicsAndPosts: .topicsAndPosts([]),
            .categories: .categories([])
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        sut.searchQuery = "  codex parity  "

        await sut.search()

        XCTAssertEqual(sut.state, .searchEmpty(query: "codex parity"))
        XCTAssertEqual(sut.googleFallbackQuery, "codex parity")
        XCTAssertTrue(sut.showsGoogleFallback)

        await sut.selectSearchScope(.categories)

        XCTAssertEqual(sut.state, .searchEmpty(query: "codex parity"))
        XCTAssertFalse(sut.showsGoogleFallback)
        XCTAssertEqual(sut.googleFallbackQuery, "codex parity")
    }

    @MainActor
    func test_clearSearch_afterMultipleScopeResults_removesQueriesAndEveryCachedScope() async {
        let repository = ScopedCommunitySearchRepository(results: [
            .topicsAndPosts: .topicsAndPosts([]),
            .users: .users([CommunityUserSearchResult(id: 7, username: "koichi")])
        ])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        sut.searchQuery = "dashboard"
        await sut.search()
        await sut.selectSearchScope(.users)

        sut.clearSearch()

        XCTAssertEqual(sut.searchQuery, "")
        XCTAssertEqual(sut.submittedSearchQuery, "")
        XCTAssertEqual(sut.googleFallbackQuery, "")
        XCTAssertEqual(sut.searchResultCount, 0)
        XCTAssertEqual(sut.state, .searchEmpty(query: ""))

        sut.searchQuery = "dashboard"
        await sut.selectSearchScope(.topicsAndPosts)
        let requests = await repository.requests()
        XCTAssertEqual(
            requests,
            [
                .init(query: "dashboard", scope: .topicsAndPosts),
                .init(query: "dashboard", scope: .users),
                .init(query: "dashboard", scope: .topicsAndPosts)
            ]
        )
    }

    @MainActor
    func test_searchScope_whenOlderScopeFinishesLast_keepsNewestSelectedScope() async throws {
        let repository = ControllableScopedCommunitySearchRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        sut.searchQuery = "dashboard"
        let older = Task { await sut.search() }
        try await repository.waitUntilSearchStarts(query: "dashboard", scope: .topicsAndPosts)

        let newer = Task { await sut.selectSearchScope(.users) }
        try await repository.waitUntilSearchStarts(query: "dashboard", scope: .users)
        await repository.finish(
            query: "dashboard",
            scope: .users,
            with: .users([CommunityUserSearchResult(id: 7, username: "koichi")])
        )
        await newer.value
        await repository.finish(
            query: "dashboard",
            scope: .topicsAndPosts,
            with: .topicsAndPosts([
                CommunityTopicPostSearchResult(
                    topic: CommunityTopic(id: 1, title: "Stale", postsCount: 1)
                )
            ])
        )
        await older.value

        XCTAssertEqual(sut.selectedSearchScope, .users)
        XCTAssertEqual(sut.searchResultCount, 1)
        XCTAssertEqual(sut.searchResultHeading, "1 result for dashboard")
    }

    @MainActor
    func test_googleSearchPolicy_preservesQueryAndRejectsNonAllowlistedDestinations() throws {
        let url = try XCTUnwrap(
            CommunityGoogleSearchPolicy.url(
                for: "日本語 & https://attacker.test/?x=1 \"quoted\" \\"
            )
        )
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems

        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "www.google.com")
        XCTAssertEqual(url.path, "/search")
        XCTAssertEqual(queryItems?.map(\.name), ["q"])
        XCTAssertEqual(
            queryItems?.first?.value,
            "site:community.wanikani.com \"日本語 & https://attacker.test/?x=1 ”quoted” ＼\""
        )
        XCTAssertTrue(CommunityGoogleSearchPolicy.isAllowed(url))
        XCTAssertNil(CommunityGoogleSearchPolicy.url(for: "   "))

        let operatorURL = try XCTUnwrap(
            CommunityGoogleSearchPolicy.url(for: "dashboard OR site:attacker.test")
        )
        XCTAssertEqual(
            URLComponents(url: operatorURL, resolvingAgainstBaseURL: false)?
                .queryItems?.first?.value,
            "site:community.wanikani.com \"dashboard OR site:attacker.test\""
        )

        let rejected = [
            "http://www.google.com/search?q=site:community.wanikani.com+safe",
            "https://google.com/search?q=site:community.wanikani.com+safe",
            "https://www.google.com/other?q=site:community.wanikani.com+safe",
            "https://www.google.com/search?q=site:attacker.test+safe",
            "https://www.google.com/search?q=site:community.wanikani.com+%22dashboard%22+OR+site:attacker.test",
            "https://user@www.google.com/search?q=site:community.wanikani.com+safe",
            "https://www.google.com:443/search?q=site:community.wanikani.com+safe",
            "https://www.google.com/search?q=site:community.wanikani.com+safe&extra=1"
        ]
        for rawURL in rejected {
            XCTAssertFalse(CommunityGoogleSearchPolicy.isAllowed(try XCTUnwrap(URL(string: rawURL))), rawURL)
        }
    }

    func test_search_whenOlderRequestFinishesLast_keepsNewestResults() async throws {
        let repository = ControllableCommunityReadRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.searchQuery = "older"
        let olderSearch = Task { await sut.search() }
        try await repository.waitUntilSearchStarts("older")

        sut.searchQuery = "newer"
        let newerSearch = Task { await sut.search() }
        try await repository.waitUntilSearchStarts("newer")
        await repository.finishSearch(
            "newer",
            with: [CommunityTopic(id: 2, title: "Newest", postsCount: 1)]
        )
        await newerSearch.value
        await repository.finishSearch(
            "older",
            with: [CommunityTopic(id: 1, title: "Stale", postsCount: 1)]
        )
        await olderSearch.value

        XCTAssertEqual(sut.searchQuery, "newer")
        XCTAssertEqual(sut.visibleTopics.map(\.id), [2])
    }

    func test_selectCategory_whenOlderRequestFinishesLast_keepsNewestCategoryTopics() async throws {
        let repository = ControllableCommunityReadRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        let olderCategory = CommunityCategory(id: 1, name: "Older")
        let newerCategory = CommunityCategory(id: 2, name: "Newer")
        let olderLoad = Task { await sut.selectCategory(olderCategory) }
        try await repository.waitUntilCategoryStarts(1)

        let newerLoad = Task { await sut.selectCategory(newerCategory) }
        try await repository.waitUntilCategoryStarts(2)
        await repository.finishCategory(
            2,
            with: [CommunityTopic(id: 20, title: "Newest", postsCount: 1)]
        )
        await newerLoad.value
        await repository.finishCategory(
            1,
            with: [CommunityTopic(id: 10, title: "Stale", postsCount: 1)]
        )
        await olderLoad.value

        XCTAssertEqual(sut.selectedCategory, newerCategory)
        XCTAssertEqual(sut.visibleTopics.map(\.id), [20])
    }

    func test_loadTopic_whenRepositoryReturnsPosts_preservesServerOrder() async {
        let topic = CommunityTopic(id: 42, title: "Welcome", postsCount: 7)
        let posts = (1...7).map {
            CommunityPost(id: $0, cookedHTML: "<p>Post \($0)</p>", authorUsername: "user-\($0)")
        }
        let detail = CommunityTopicDetail(
            topic: topic,
            posts: posts
        )
        let repository = CommunityReadRepositoryStub(topicDetails: [42: detail])
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 5
        )

        await sut.loadTopic(id: 42)

        XCTAssertEqual(sut.topicDetailState, .loaded(detail))
        XCTAssertEqual(sut.visiblePosts.map(\.id), Array(1...5))
        XCTAssertTrue(sut.hasMorePosts)

        await sut.loadMorePosts()

        XCTAssertEqual(sut.visiblePosts.map(\.id), Array(1...7))
        XCTAssertFalse(sut.hasMorePosts)
    }

    func test_loadTopic_whenStreamOmitsPosts_exposesRemoteLoadMore() async {
        let topic = CommunityTopic(id: 42, title: "Welcome", postsCount: 3)
        let detail = CommunityTopicDetail(
            topic: topic,
            posts: [
                CommunityPost(
                    id: 101,
                    cookedHTML: "<p>First post</p>",
                    authorUsername: "first-author"
                ),
                CommunityPost(
                    id: 103,
                    cookedHTML: "<p>Third post</p>",
                    authorUsername: "third-author"
                )
            ],
            orderedPostIDs: [101, 102, 103]
        )
        let repository = CommunityReadRepositoryStub(
            topicDetails: [42: detail],
            topicPostResults: [
                .success([
                    CommunityPost(id: 102, cookedHTML: "<p>Second post</p>", authorUsername: "second-author"),
                    CommunityPost(id: 102, cookedHTML: "<p>Second post</p>", authorUsername: "second-author")
                ])
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 2
        )

        await sut.loadTopic(id: 42)

        XCTAssertEqual(sut.visiblePosts.map(\.id), [101])
        XCTAssertTrue(sut.hasMorePosts)

        await sut.loadMorePosts()

        XCTAssertEqual(sut.visiblePosts.map(\.id), [101, 102, 103])
        XCTAssertEqual(sut.postPaginationState, .exhausted)
        let requests = await repository.requestedTopicPostPages()
        XCTAssertEqual(requests, [.init(topicID: 42, postIDs: [102])])
    }

    func test_retryMorePosts_whenRateLimited_retainsPostsAndWaitsForDeadline() async {
        let clock = MutableCommunityClock(now: Date(timeIntervalSince1970: 3_000))
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Welcome", postsCount: 2),
            posts: [CommunityPost(id: 101, cookedHTML: "<p>First</p>", authorUsername: "first")],
            orderedPostIDs: [101, 102]
        )
        let repository = CommunityReadRepositoryStub(
            topicDetails: [42: detail],
            topicPostResults: [
                .failure(.rateLimited(retryAfter: 30)),
                .success([CommunityPost(id: 102, cookedHTML: "<p>Second</p>", authorUsername: "second")])
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 2,
            clock: clock
        )

        await sut.loadTopic(id: 42)
        await sut.loadMorePosts()

        XCTAssertEqual(sut.visiblePosts.map(\.id), [101])
        XCTAssertEqual(sut.postPaginationState, .rateLimited(retryAfter: 30))
        XCTAssertEqual(sut.postPaginationRetryDeadline, Date(timeIntervalSince1970: 3_030))

        await sut.retryMorePosts()
        var requests = await repository.requestedTopicPostPages()
        XCTAssertEqual(requests.count, 1)

        clock.now = Date(timeIntervalSince1970: 3_030)
        await sut.retryMorePosts()

        XCTAssertEqual(sut.visiblePosts.map(\.id), [101, 102])
        XCTAssertEqual(sut.postPaginationState, .exhausted)
        requests = await repository.requestedTopicPostPages()
        XCTAssertEqual(requests.count, 2)
    }

    func test_preparePostNavigation_whenTargetIsOnLaterPage_loadsToExactStableAnchor() async {
        let first = CommunityPost(
            id: 101,
            cookedHTML: "<p>First</p>",
            authorUsername: "first",
            postNumber: 1
        )
        let second = CommunityPost(
            id: 102,
            cookedHTML: "<p>Second</p>",
            authorUsername: "second",
            postNumber: 2
        )
        let third = CommunityPost(
            id: 103,
            cookedHTML: "<p>Third</p>",
            authorUsername: "third",
            postNumber: 3
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Paged", postsCount: 3),
            posts: [first],
            orderedPostIDs: [101, 102, 103]
        )
        let repository = CommunityReadRepositoryStub(
            topicDetails: [42: detail],
            topicPostResults: [.success([second, third])]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 2
        )
        await sut.loadTopic(id: 42)

        let outcome = await sut.preparePostNavigation(topicID: 42, postNumber: 3)

        XCTAssertEqual(outcome, .ready(anchor: "community-topic-post-3"))
        XCTAssertEqual(sut.visiblePosts.map(\.postNumber), [1, 2, 3])
    }

    func test_preparePostNavigation_whenPageFails_retryPreservesTopicAndReachesTarget() async {
        let first = CommunityPost(
            id: 101,
            cookedHTML: "<p>First</p>",
            authorUsername: "first",
            postNumber: 1
        )
        let second = CommunityPost(
            id: 102,
            cookedHTML: "<p>Second</p>",
            authorUsername: "second",
            postNumber: 2
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Paged", postsCount: 2),
            posts: [first],
            orderedPostIDs: [101, 102]
        )
        let repository = CommunityReadRepositoryStub(
            topicDetails: [42: detail],
            topicPostResults: [.failure(.transport), .success([second])]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        await sut.loadTopic(id: 42)

        let failed = await sut.preparePostNavigation(topicID: 42, postNumber: 2)
        let retried = await sut.preparePostNavigation(topicID: 42, postNumber: 2)

        XCTAssertEqual(failed, .retryable(postNumber: 2, paginationState: .offline))
        XCTAssertEqual(retried, .ready(anchor: "community-topic-post-2"))
        XCTAssertEqual(sut.topicDetail?.topic.id, 42)
        XCTAssertEqual(sut.visiblePosts.map(\.postNumber), [1, 2])
    }

    func test_loadTopic_whenRelatedChildFailsAndRetries_backReloadsParentWithoutCrossTopicContent() async {
        let parent = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Parent", postsCount: 1),
            posts: [CommunityPost(id: 101, cookedHTML: "<p>Parent</p>", authorUsername: "parent")]
        )
        let child = CommunityTopicDetail(
            topic: CommunityTopic(id: 70, title: "Related", postsCount: 1),
            posts: [CommunityPost(id: 701, cookedHTML: "<p>Related</p>", authorUsername: "child")]
        )
        let repository = SequencedCommunityRecoveryRepository(
            topicResults: [
                42: [.success(parent), .success(parent)],
                70: [.failure(.transport), .success(child)]
            ]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.loadTopic(id: 42)
        await sut.loadTopic(id: 70)
        XCTAssertEqual(sut.topicDetailState, .offline)
        XCTAssertNil(sut.topicDetail)

        await sut.loadTopic(id: 70)
        XCTAssertEqual(sut.topicDetail, child)

        await sut.loadTopic(id: 42)
        XCTAssertEqual(sut.topicDetail, parent)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [101])
    }

    func test_loadTopic_whenPostPaginationIsInFlight_cancelsItBeforeLoadingNextTopic() async throws {
        let repository = CancellableCommunityPostRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        await sut.loadTopic(id: 1)
        let paginationTask = Task { await sut.loadMorePosts() }
        try await repository.waitUntilPostPaginationStarts()

        await sut.loadTopic(id: 2)
        await paginationTask.value

        let cancelledPostRequests = await repository.cancelledPostRequests()
        XCTAssertEqual(cancelledPostRequests, 1)
        XCTAssertEqual(sut.topicDetail?.topic.id, 2)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [201])
    }

    func test_loadTopic_whenOlderRequestFinishesLast_keepsNewestTopicDetail() async throws {
        let repository = ControllableCommunityReadRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        let olderLoad = Task { await sut.loadTopic(id: 1) }
        try await repository.waitUntilTopicStarts(1)
        let newerLoad = Task { await sut.loadTopic(id: 2) }
        try await repository.waitUntilTopicStarts(2)

        let newerDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 2, title: "Newest", postsCount: 1),
            posts: [CommunityPost(id: 20, cookedHTML: "<p>Newest</p>", authorUsername: "new")]
        )
        await repository.finishTopic(2, with: newerDetail)
        await newerLoad.value
        let olderDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 1, title: "Stale", postsCount: 1),
            posts: [CommunityPost(id: 10, cookedHTML: "<p>Stale</p>", authorUsername: "old")]
        )
        await repository.finishTopic(1, with: olderDetail)
        await olderLoad.value

        XCTAssertEqual(sut.topicDetail?.topic.id, 2)
        XCTAssertEqual(sut.visiblePosts.map(\.id), [20])
    }

    func test_categories_whenFirstLoadFails_retryStaysInCategoriesAndRecoversIndependently() async {
        let categories = [CommunityCategory(id: 4, name: "Japanese Language")]
        let repository = CommunityReadRepositoryStub(
            categories: categories,
            topicsByCategory: [nil: [CommunityTopic(id: 1, title: "Topic", postsCount: 1)]],
            categoryFailures: [.transport]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.load()
        sut.showCategories()

        XCTAssertEqual(sut.selectedSection, .categories)
        XCTAssertEqual(sut.categoryState, .offline)

        await sut.retry()

        XCTAssertEqual(sut.selectedSection, .categories)
        XCTAssertEqual(sut.categoryState, .loaded(categoryCount: 1, topicCount: 0))
        XCTAssertEqual(sut.categories, categories)
    }

    func test_categories_whenRefreshFails_retainsHierarchyWithOriginalFetchTimeAndReason() async {
        let fetchedAt = Date(timeIntervalSince1970: 75_000)
        let clock = MutableCommunityClock(now: fetchedAt)
        let categories = [
            CommunityCategory(id: 4, name: "Japanese Language"),
            CommunityCategory(
                id: 5,
                name: "Reading",
                parentCategoryID: 4
            )
        ]
        let repository = SequencedCommunityRecoveryRepository(
            categoryResults: [
                .success(categories),
                .failure(.transport)
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )

        sut.showCategories()
        await sut.retry()
        clock.now = fetchedAt.addingTimeInterval(60)
        await sut.retry()

        XCTAssertEqual(sut.categories, categories)
        XCTAssertEqual(sut.rootCategories, [categories[0]])
        XCTAssertEqual(sut.subcategories(for: categories[0]), [categories[1]])
        XCTAssertTrue(sut.displaysCategories)
        XCTAssertEqual(
            sut.categoryState,
            .stale(
                categoryCount: categories.count,
                topicCount: 0,
                fetchedAt: fetchedAt,
                reason: .offline
            )
        )
    }

    func test_categories_firstLoadSupersededThenNewerCancelled_restoresStableIdleAndRejectsLateOlderResult() async throws {
        let repository = OutOfOrderPromotedCategoryRepository(topicsByCategory: [:])
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showCategories()

        let older = Task { await sut.retry() }
        try await repository.waitUntilCategoryRequestCount(1)
        let newer = Task { await sut.retry() }
        try await repository.waitUntilCategoryRequestCount(2)

        newer.cancel()
        await repository.finishCategoryRequest(
            2,
            with: [CommunityCategory(id: 2, name: "Cancelled newer")]
        )
        await newer.value

        XCTAssertEqual(sut.categoryState, .idle)
        XCTAssertTrue(sut.categories.isEmpty)
        XCTAssertFalse(sut.displaysCategories)

        await repository.finishCategoryRequest(
            1,
            with: [CommunityCategory(id: 1, name: "Late older")]
        )
        await older.value

        XCTAssertEqual(sut.categoryState, .idle)
        XCTAssertTrue(sut.categories.isEmpty)
    }

    func test_categories_retainedHierarchyOverlappingRefreshThenNewerCancelled_restoresStableLoadedAndRejectsLateOlderResult() async throws {
        let repository = OutOfOrderPromotedCategoryRepository(topicsByCategory: [:])
        let retained = [CommunityCategory(id: 10, name: "Retained")]
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showCategories()

        let initial = Task { await sut.retry() }
        try await repository.waitUntilCategoryRequestCount(1)
        await repository.finishCategoryRequest(1, with: retained)
        await initial.value

        let olderRefresh = Task { await sut.retry() }
        try await repository.waitUntilCategoryRequestCount(1)
        let newerRefresh = Task { await sut.retry() }
        try await repository.waitUntilCategoryRequestCount(2)

        newerRefresh.cancel()
        await repository.finishCategoryRequest(
            3,
            with: [CommunityCategory(id: 30, name: "Cancelled newer")]
        )
        await newerRefresh.value

        XCTAssertEqual(sut.categoryState, .loaded(categoryCount: 1, topicCount: 0))
        XCTAssertEqual(sut.categories, retained)
        XCTAssertTrue(sut.displaysCategories)

        await repository.finishCategoryRequest(
            2,
            with: [CommunityCategory(id: 20, name: "Late older")]
        )
        await olderRefresh.value

        XCTAssertEqual(sut.categoryState, .loaded(categoryCount: 1, topicCount: 0))
        XCTAssertEqual(sut.categories, retained)
    }

    func test_categories_whenCategoriesAreEmptyButTopicsExist_exposesCategoryEmptyState() async {
        let repository = CommunityReadRepositoryStub(
            topicsByCategory: [nil: [CommunityTopic(id: 1, title: "Topic", postsCount: 1)]]
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        await sut.load()
        sut.showCategories()

        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))
        XCTAssertEqual(sut.categoryState, .empty)
        XCTAssertEqual(sut.selectedSection, .categories)
    }

    func test_snapshot_whenFreshnessBoundaryAndSourceVary_keepsExactIdentity() async {
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "fixture-active")
        let fetchedAt = Date(timeIntervalSince1970: 10_000)
        let feedSource = CommunitySnapshotSource.feed(.top(.weekly), categoryID: 7)
        let searchSource = CommunitySnapshotSource.search(
            query: "dashboard",
            scope: .users
        )
        let topicSource = CommunitySnapshotSource.topic(id: 42)
        let page = CommunityTopicPage(
            topics: [CommunityTopic(id: 1, title: "Weekly", postsCount: 2)],
            continuation: CommunityPageContinuation(value: "/top/weekly?page=1")
        )
        let searchResults = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 7, username: "koichi")
        ])
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Exact topic", postsCount: 1),
            posts: [CommunityPost(id: 101, cookedHTML: "<p>Exact</p>", authorUsername: "author")]
        )
        let feedSnapshot = CommunitySnapshot(
            source: feedSource,
            value: page,
            fetchedAt: fetchedAt
        )
        let searchSnapshot = CommunitySnapshot(
            source: searchSource,
            value: CommunitySearchSnapshotValue(results: searchResults),
            fetchedAt: fetchedAt
        )
        let topicSnapshot = CommunitySnapshot(
            source: topicSource,
            value: detail,
            fetchedAt: fetchedAt
        )

        await store.replaceFeedSnapshot(feedSnapshot, in: partition)
        await store.replaceSearchSnapshot(searchSnapshot, in: partition)
        await store.replaceTopicSnapshot(topicSnapshot, in: partition)

        XCTAssertTrue(
            feedSnapshot.isFresh(
                at: fetchedAt.addingTimeInterval(300),
                maximumAge: 300
            )
        )
        XCTAssertFalse(
            feedSnapshot.isFresh(
                at: fetchedAt.addingTimeInterval(300.001),
                maximumAge: 300
            )
        )
        let storedFeed = await store.feedSnapshot(for: feedSource, in: partition)
        let wrongFeed = await store.feedSnapshot(
            for: .feed(.latest, categoryID: 7),
            in: partition
        )
        let wrongCategory = await store.feedSnapshot(
            for: .feed(.top(.weekly), categoryID: nil),
            in: partition
        )
        let storedSearch = await store.searchSnapshot(for: searchSource, in: partition)
        let wrongSearchQuery = await store.searchSnapshot(
            for: .search(query: "Dashboard", scope: .users),
            in: partition
        )
        let wrongSearchScope = await store.searchSnapshot(
            for: .search(query: "dashboard", scope: .topicsAndPosts),
            in: partition
        )
        let storedTopic = await store.topicSnapshot(for: topicSource, in: partition)
        let wrongTopic = await store.topicSnapshot(for: .topic(id: 43), in: partition)

        XCTAssertEqual(storedFeed, feedSnapshot)
        XCTAssertNil(wrongFeed)
        XCTAssertNil(wrongCategory)
        XCTAssertEqual(storedSearch, searchSnapshot)
        XCTAssertNil(wrongSearchQuery)
        XCTAssertNil(wrongSearchScope)
        XCTAssertEqual(storedTopic, topicSnapshot)
        XCTAssertNil(wrongTopic)
    }

    func test_savedRecoveryPresentation_whenReasonHasValues_interpolatesTimestampAndStatus() {
        let fetchedAt = Date(timeIntervalSince1970: 10_000)
        let expectedTimestamp = fetchedAt.formatted(date: .abbreviated, time: .shortened)

        XCTAssertEqual(
            CommunityRecoveryPresentation.savedContentMessage(
                fetchedAt: fetchedAt,
                reason: .server(statusCode: 503)
            ),
            "Saved \(expectedTimestamp). Refresh failed because the forum returned server error 503."
        )
        XCTAssertEqual(
            CommunityRecoveryReason.rateLimited(retryAfter: 20).message,
            "Refresh was rate limited; retry after 20 seconds."
        )
    }

    func test_showLatest_whenRefreshFailsTwice_retainsSnapshotTimestampAndUpdatesReason() async {
        let fetchedAt = Date(timeIntervalSince1970: 20_000)
        let clock = MutableCommunityClock(now: fetchedAt)
        let topic = CommunityTopic(id: 11, title: "Saved latest", postsCount: 3)
        let repository = SequencedCommunityRecoveryRepository(
            pageResults: [
                .success(CommunityTopicPage(topics: [topic], continuation: nil)),
                .failure(.transport),
                .failure(.server(statusCode: 503))
            ]
        )
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "fixture-active")
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition,
            snapshotMaximumAge: 300
        )

        await sut.showLatest()
        clock.now = fetchedAt.addingTimeInterval(301)
        await sut.showLatest()

        XCTAssertEqual(sut.visibleTopics, [topic])
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: fetchedAt,
                reason: .offline
            )
        )

        await sut.showLatest()

        XCTAssertEqual(sut.visibleTopics, [topic])
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: fetchedAt,
                reason: .server(statusCode: 503)
            )
        )
    }

    func test_showLatest_whenRefreshIsRateLimited_blocksEarlyRetriesAndRetriesOnceAtDeadline() async {
        let fetchedAt = Date(timeIntervalSince1970: 25_000)
        let clock = MutableCommunityClock(now: fetchedAt)
        let original = CommunityTopic(id: 11, title: "Saved latest", postsCount: 3)
        let refreshed = CommunityTopic(id: 12, title: "Refreshed latest", postsCount: 1)
        let repository = SequencedCommunityRecoveryRepository(
            pageResults: [
                .success(CommunityTopicPage(topics: [original], continuation: nil)),
                .failure(.rateLimited(retryAfter: 20)),
                .success(CommunityTopicPage(topics: [refreshed], continuation: nil))
            ]
        )
        let store = InMemoryCommunitySnapshotStore()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: CommunitySnapshotPartition(rawValue: "rate-limited-feed")
        )

        await sut.showLatest()
        clock.now = fetchedAt.addingTimeInterval(301)
        await sut.showLatest()

        let initialRequestCount = await repository.pageRequestCount()
        XCTAssertEqual(initialRequestCount, 2)
        XCTAssertEqual(sut.visibleTopics, [original])
        XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: clock.now))
        XCTAssertEqual(sut.listRetrySecondsRemaining(atWallClockDate: clock.now), 20)

        await sut.retry()
        clock.now = fetchedAt.addingTimeInterval(320.999)
        await sut.retry()

        let earlyRequestCount = await repository.pageRequestCount()
        XCTAssertEqual(earlyRequestCount, 2)
        XCTAssertEqual(sut.visibleTopics, [original])
        XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: clock.now))

        clock.now = fetchedAt.addingTimeInterval(321)
        await sut.retry()

        let boundaryRequestCount = await repository.pageRequestCount()
        XCTAssertEqual(boundaryRequestCount, 3)
        XCTAssertEqual(sut.visibleTopics, [refreshed])
        XCTAssertTrue(sut.canRetryCurrentList(atWallClockDate: clock.now))
    }

    func test_showLatest_reconstructedRetainedRateLimit_blocksUntilAbsoluteDeadlineAndRetriesExactTarget() async {
        let fetchedAt = Date(timeIntervalSince1970: 76_000)
        let clock = MutableCommunityClock(now: fetchedAt)
        let original = CommunityTopic(id: 11, title: "Saved latest", postsCount: 3)
        let refreshed = CommunityTopic(id: 12, title: "Refreshed latest", postsCount: 1)
        let snapshotStore = InMemoryCommunitySnapshotStore()
        let deadlineStore = InMemoryCommunityFeedRateLimitRecoveryStore()
        let partition = CommunitySnapshotPartition(rawValue: "wave76-retained-feed")
        let scope = CommunityPaginationRecoveryScope(account: "fixture", run: "wave76")
        let initialRepository = SequencedCommunityRecoveryRepository(
            pageResults: [
                .success(CommunityTopicPage(topics: [original], continuation: nil)),
                .failure(.rateLimited(retryAfter: 20))
            ]
        )
        let initial = CommunityHubViewModel(
            repository: initialRepository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: snapshotStore,
            snapshotPartition: partition,
            topicPaginationRecoveryScope: scope,
            feedRateLimitRecoveryStore: deadlineStore
        )

        await initial.showLatest()
        clock.now = fetchedAt.addingTimeInterval(301)
        await initial.showLatest()

        let reconstructedRepository = SequencedCommunityRecoveryRepository(
            pageResults: [
                .success(CommunityTopicPage(topics: [refreshed], continuation: nil))
            ]
        )
        clock.now = fetchedAt.addingTimeInterval(310)
        let reconstructed = CommunityHubViewModel(
            repository: reconstructedRepository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: snapshotStore,
            snapshotPartition: partition,
            topicPaginationRecoveryScope: scope,
            feedRateLimitRecoveryStore: deadlineStore
        )

        await reconstructed.showLatest()
        await reconstructed.retry()
        clock.now = fetchedAt.addingTimeInterval(320.999)
        await reconstructed.retry()

        let earlyRequestCount = await reconstructedRepository.pageRequestCount()
        XCTAssertEqual(earlyRequestCount, 0)
        XCTAssertEqual(reconstructed.visibleTopics, [original])
        XCTAssertEqual(
            reconstructed.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: fetchedAt,
                reason: .rateLimited(retryAfter: 1)
            )
        )
        XCTAssertEqual(reconstructed.listRetrySecondsRemaining(atWallClockDate: clock.now), 1)
        XCTAssertFalse(reconstructed.canRetryCurrentList(atWallClockDate: clock.now))

        clock.now = fetchedAt.addingTimeInterval(321)
        await reconstructed.retry()

        let boundaryRequestCount = await reconstructedRepository.pageRequestCount()
        let requestedFeeds = await reconstructedRepository.requestedPageFeeds()
        let requestedCategoryIDs = await reconstructedRepository.requestedPageCategoryIDs()
        let requestedContinuations = await reconstructedRepository.requestedPageContinuations()
        let retainedDeadline = await deadlineStore.snapshot(
            for: scope,
            source: CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        ).recovery
        XCTAssertEqual(boundaryRequestCount, 1)
        XCTAssertEqual(requestedFeeds, [.latest])
        XCTAssertEqual(requestedCategoryIDs, [nil])
        XCTAssertEqual(requestedContinuations, [nil])
        XCTAssertEqual(reconstructed.visibleTopics, [refreshed])
        XCTAssertTrue(reconstructed.canRetryCurrentList(atWallClockDate: clock.now))
        XCTAssertNil(retainedDeadline)
    }

    func test_feedRateLimitRestore_whenDelayedThenSourceSwitches_cannotPublishStaleDeadline() async throws {
        let now = Date(timeIntervalSince1970: 77_000)
        let clock = MutableCommunityClock(now: now)
        let scope = CommunityPaginationRecoveryScope(account: "fixture", run: "wave76-restore")
        let latestSource = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let store = HeldCommunityFeedRateLimitRecoveryStore(
            records: [
                .init(scope: scope, source: latestSource): CommunityFeedRateLimitRecovery(
                    version: CommunityFeedRateLimitRecovery.currentVersion,
                    scope: scope,
                    source: latestSource,
                    retryDeadline: now.addingTimeInterval(60)
                )
            ],
            holdNextSnapshot: true
        )
        let repository = SequencedCommunityRecoveryRepository(
            pageResults: [
                .success(CommunityTopicPage(
                    topics: [CommunityTopic(id: 91, title: "Popular", postsCount: 1)],
                    continuation: nil
                ))
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            topicPaginationRecoveryScope: scope,
            feedRateLimitRecoveryStore: store
        )

        let staleLoad = Task { await sut.showLatest() }
        try await store.waitUntilSnapshotHeld()
        await sut.showTop(period: .weekly)
        await store.releaseSnapshot()
        await staleLoad.value

        let requestedFeeds = await repository.requestedPageFeeds()
        XCTAssertEqual(requestedFeeds, [.top(.weekly)])
        XCTAssertEqual(sut.selectedSection, .top)
        XCTAssertEqual(sut.listRetrySecondsRemaining(atWallClockDate: clock.now), 0)
    }

    func test_feedRateLimitPersist_whenOlder429FinishesAfterNewerSuccess_cannotReplaceTombstone() async throws {
        let scope = CommunityPaginationRecoveryScope(account: "fixture", run: "wave76-persist")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let store = HeldCommunityFeedRateLimitRecoveryStore(holdNextReplace: true)
        let baseline = await store.snapshot(for: scope, source: source)
        let olderRecovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: scope,
            source: source,
            retryDeadline: Date(timeIntervalSince1970: 77_100)
        )

        let olderPersist = Task {
            await store.replace(olderRecovery, ifRevision: baseline.revision)
        }
        try await store.waitUntilReplaceHeld()
        olderPersist.cancel()
        let newerSuccess = await store.clear(
            scope: scope,
            source: source,
            ifRevision: baseline.revision
        )
        await store.releaseReplace()
        let olderAccepted = await olderPersist.value
        let final = await store.snapshot(for: scope, source: source)

        XCTAssertTrue(newerSuccess)
        XCTAssertFalse(olderAccepted)
        XCTAssertNil(final.recovery)
        XCTAssertEqual(final.revision, baseline.revision + 1)
    }

    func test_feedRateLimitClear_whenOlderSuccessFinishesAfterNewer429_cannotEraseCooldown() async throws {
        let scope = CommunityPaginationRecoveryScope(account: "fixture", run: "wave76-clear")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: 42)
        let otherSource = CommunityFeedRecoverySource(feed: .top(.monthly), categoryID: nil)
        let store = HeldCommunityFeedRateLimitRecoveryStore(holdNextClear: true)
        let baseline = await store.snapshot(for: scope, source: source)
        let newerRecovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: scope,
            source: source,
            retryDeadline: Date(timeIntervalSince1970: 77_200)
        )

        let olderClear = Task {
            await store.clear(
                scope: scope,
                source: source,
                ifRevision: baseline.revision
            )
        }
        try await store.waitUntilClearHeld()
        olderClear.cancel()
        let newerAccepted = await store.replace(
            newerRecovery,
            ifRevision: baseline.revision
        )
        await store.releaseClear()
        let olderAccepted = await olderClear.value
        let final = await store.snapshot(for: scope, source: source)
        let unrelated = await store.snapshot(for: scope, source: otherSource)

        XCTAssertTrue(newerAccepted)
        XCTAssertFalse(olderAccepted)
        XCTAssertEqual(final.recovery, newerRecovery)
        XCTAssertNil(unrelated.recovery)
        XCTAssertEqual(unrelated.revision, 0)
    }

    func test_feedRateLimitClear_whenOlderViewModelSuccessResumesAfterNewer429_preservesDurableAndVisibleCooldown() async throws {
        let now = Date(timeIntervalSince1970: 77_300)
        let clock = MutableCommunityClock(now: now)
        let scope = CommunityPaginationRecoveryScope(account: "fixture", run: "wave76-view-model-clear")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let store = HeldCommunityFeedRateLimitRecoveryStore(holdNextClearAfterMutation: true)
        let repository = SequencedCommunityRecoveryRepository(
            pageResults: [
                .success(CommunityTopicPage(
                    topics: [CommunityTopic(id: 101, title: "Older latest", postsCount: 1)],
                    continuation: nil
                )),
                .success(CommunityTopicPage(
                    topics: [CommunityTopic(id: 102, title: "Popular", postsCount: 1)],
                    continuation: nil
                )),
                .failure(.rateLimited(retryAfter: 30))
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            topicPaginationRecoveryScope: scope,
            feedRateLimitRecoveryStore: store
        )

        let olderSuccess = Task { await sut.showLatest() }
        try await store.waitUntilClearAfterMutationHeld()
        await sut.showTop(period: .weekly)
        await sut.showLatest()

        let beforeRelease = await store.snapshot(for: scope, source: source)
        XCTAssertEqual(beforeRelease.recovery?.retryDeadline, now.addingTimeInterval(30))
        XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: now))
        XCTAssertEqual(sut.listRetrySecondsRemaining(atWallClockDate: now), 30)

        await store.releaseClearAfterMutation()
        await olderSuccess.value

        let afterRelease = await store.snapshot(for: scope, source: source)
        XCTAssertEqual(afterRelease.recovery?.retryDeadline, now.addingTimeInterval(30))
        XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: now))
        XCTAssertEqual(sut.listRetrySecondsRemaining(atWallClockDate: now), 30)
    }

    func test_userDefaultsFeedRateLimitStore_whenReconstructed_preservesAbsoluteDeadlineAndExactScope() async throws {
        let suiteName = "CommunityFeedRateLimitRecovery.restart.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "feed-cooldown"
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: 42)
        let deadline = Date(timeIntervalSince1970: 78_000)
        let recovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: scope,
            source: source,
            retryDeadline: deadline
        )
        let first = UserDefaultsCommunityFeedRateLimitRecoveryStore(defaults: defaults, key: key)

        let accepted = await first.replace(recovery, ifRevision: 0)
        let relaunched = UserDefaultsCommunityFeedRateLimitRecoveryStore(defaults: defaults, key: key)
        let restored = await relaunched.snapshot(for: scope, source: source)
        let otherAccount = await relaunched.snapshot(
            for: .init(account: "account-b", run: "run-a"),
            source: source
        )
        let otherRun = await relaunched.snapshot(
            for: .init(account: "account-a", run: "run-b"),
            source: source
        )
        let otherSource = await relaunched.snapshot(
            for: scope,
            source: .init(feed: .top(.weekly), categoryID: nil)
        )

        XCTAssertTrue(accepted)
        XCTAssertEqual(restored.revision, 1)
        XCTAssertEqual(restored.recovery, recovery)
        XCTAssertEqual(otherAccount, .init(revision: 0, recovery: nil))
        XCTAssertEqual(otherRun, .init(revision: 0, recovery: nil))
        XCTAssertEqual(otherSource, .init(revision: 0, recovery: nil))
    }

    func test_userDefaultsFeedRateLimitStore_whenCleared_persistsTombstoneAndRejectsStaleReplaceAfterRestart() async throws {
        let suiteName = "CommunityFeedRateLimitRecovery.tombstone.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let recovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: scope,
            source: source,
            retryDeadline: Date(timeIntervalSince1970: 78_100)
        )
        let first = UserDefaultsCommunityFeedRateLimitRecoveryStore(
            defaults: defaults,
            key: "feed-cooldown"
        )

        let replaced = await first.replace(recovery, ifRevision: 0)
        let cleared = await first.clear(scope: scope, source: source, ifRevision: 1)
        XCTAssertTrue(replaced)
        XCTAssertTrue(cleared)
        let relaunched = UserDefaultsCommunityFeedRateLimitRecoveryStore(
            defaults: defaults,
            key: "feed-cooldown"
        )
        let tombstone = await relaunched.snapshot(for: scope, source: source)
        let staleAccepted = await relaunched.replace(recovery, ifRevision: 1)
        let final = await relaunched.snapshot(for: scope, source: source)

        XCTAssertEqual(tombstone, .init(revision: 2, recovery: nil))
        XCTAssertFalse(staleAccepted)
        XCTAssertEqual(final, tombstone)
    }

    func test_userDefaultsFeedRateLimitStore_whenArchiveCorrupt_quarantinesAndRejectsMutation() async throws {
        let suiteName = "CommunityFeedRateLimitRecovery.corrupt.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "feed-cooldown"
        defaults.set(Data([0xFF, 0x00]), forKey: key)
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let recovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: scope,
            source: source,
            retryDeadline: Date(timeIntervalSince1970: 78_200)
        )
        let store = UserDefaultsCommunityFeedRateLimitRecoveryStore(defaults: defaults, key: key)

        let snapshot = await store.snapshot(for: scope, source: source)
        let accepted = await store.replace(recovery, ifRevision: snapshot.revision)
        let reread = await store.snapshot(for: scope, source: source)

        XCTAssertEqual(snapshot, .init(revision: .max, recovery: nil))
        XCTAssertFalse(accepted)
        XCTAssertEqual(reread, snapshot)
    }

    func test_userDefaultsFeedRateLimitStore_whenCancelledBeforeMutation_doesNotPersist() async throws {
        let suiteName = "CommunityFeedRateLimitRecovery.cancelled.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let recovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: scope,
            source: source,
            retryDeadline: Date(timeIntervalSince1970: 78_300)
        )
        let store = UserDefaultsCommunityFeedRateLimitRecoveryStore(
            defaults: defaults,
            key: "feed-cooldown"
        )
        let gate = CommunityFeedCooldownCancellationGate()
        let task = Task {
            await gate.suspend()
            return await store.replace(recovery, ifRevision: 0)
        }
        await gate.waitUntilSuspended()
        task.cancel()
        await gate.release()

        let accepted = await task.value
        let snapshot = await store.snapshot(for: scope, source: source)

        XCTAssertFalse(accepted)
        XCTAssertEqual(snapshot, .init(revision: 0, recovery: nil))
    }

    func test_userDefaultsFeedRateLimitStore_twoReconstructedInstances_serializeCASAndPreserveUnrelatedIdentity() async throws {
        let suiteName = "CommunityFeedRateLimitRecovery.concurrent.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "feed-cooldown"
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let latest = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let top = CommunityFeedRecoverySource(feed: .top(.weekly), categoryID: nil)
        let oldLatest = CommunityFeedRateLimitRecovery(
            version: 1, scope: scope, source: latest,
            retryDeadline: Date(timeIntervalSince1970: 79_000)
        )
        let oldTop = CommunityFeedRateLimitRecovery(
            version: 1, scope: scope, source: top,
            retryDeadline: Date(timeIntervalSince1970: 79_010)
        )
        let newTop = CommunityFeedRateLimitRecovery(
            version: 1, scope: scope, source: top,
            retryDeadline: Date(timeIntervalSince1970: 79_020)
        )
        let seed = UserDefaultsCommunityFeedRateLimitRecoveryStore(defaults: defaults, key: key)
        let seededLatest = await seed.replace(oldLatest, ifRevision: 0)
        let seededTop = await seed.replace(oldTop, ifRevision: 0)
        XCTAssertTrue(seededLatest)
        XCTAssertTrue(seededTop)
        let gate = BlockingCommunityFeedPersistenceGate()
        let clearing = UserDefaultsCommunityFeedRateLimitRecoveryStore(
            defaults: defaults, key: key, persistenceGate: gate
        )
        let reconstructed = UserDefaultsCommunityFeedRateLimitRecoveryStore(
            defaults: defaults, key: key
        )

        let clearTask = Task {
            await clearing.clear(scope: scope, source: latest, ifRevision: 1)
        }
        try await gate.waitUntilHeld()
        let staleTask = Task { await reconstructed.replace(oldLatest, ifRevision: 1) }
        let unrelatedTask = Task { await reconstructed.replace(newTop, ifRevision: 1) }
        gate.release()

        let cleared = await clearTask.value
        let staleAccepted = await staleTask.value
        let unrelatedAccepted = await unrelatedTask.value
        let latestFinal = await reconstructed.snapshot(for: scope, source: latest)
        let topFinal = await reconstructed.snapshot(for: scope, source: top)

        XCTAssertTrue(cleared)
        XCTAssertFalse(staleAccepted)
        XCTAssertTrue(unrelatedAccepted)
        XCTAssertEqual(latestFinal, .init(revision: 2, recovery: nil))
        XCTAssertEqual(topFinal, .init(revision: 2, recovery: newTop))
    }

    func test_userDefaultsFeedRateLimitStore_scopeCleanup_tombstonesScopeAndPreservesOtherScope() async throws {
        let suiteName = "CommunityFeedRateLimitRecovery.cleanup.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "feed-cooldown"
        let oldScope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let otherScope = CommunityPaginationRecoveryScope(account: "account-b", run: "run-b")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let oldRecovery = CommunityFeedRateLimitRecovery(
            version: 1, scope: oldScope, source: source,
            retryDeadline: Date(timeIntervalSince1970: 79_100)
        )
        let otherRecovery = CommunityFeedRateLimitRecovery(
            version: 1, scope: otherScope, source: source,
            retryDeadline: Date(timeIntervalSince1970: 79_110)
        )
        let store = UserDefaultsCommunityFeedRateLimitRecoveryStore(defaults: defaults, key: key)
        let seededOld = await store.replace(oldRecovery, ifRevision: 0)
        let seededOther = await store.replace(otherRecovery, ifRevision: 0)
        let seededTombstone = await store.clear(
            scope: oldScope, source: source, ifRevision: 1
        )
        XCTAssertTrue(seededOld)
        XCTAssertTrue(seededOther)
        XCTAssertTrue(seededTombstone)

        let cleanup = await store.clear(scope: oldScope)
        let relaunched = UserDefaultsCommunityFeedRateLimitRecoveryStore(defaults: defaults, key: key)
        let cleaned = await relaunched.snapshot(for: oldScope, source: source)
        let staleAccepted = await relaunched.replace(oldRecovery, ifRevision: 0)
        let other = await relaunched.snapshot(for: otherScope, source: source)
        let repeated = await relaunched.clear(scope: oldScope)

        XCTAssertEqual(cleanup, .cleared)
        XCTAssertEqual(cleaned, .init(revision: .max, recovery: nil))
        XCTAssertFalse(staleAccepted)
        XCTAssertEqual(other, .init(revision: 1, recovery: otherRecovery))
        XCTAssertEqual(repeated, .alreadyCleared)
    }

    func test_userDefaultsFeedRateLimitStore_revisionBoundary_neverOverflowsReservedSentinel() async throws {
        let suiteName = "CommunityFeedRateLimitRecovery.boundary.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "feed-cooldown"
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let recovery = CommunityFeedRateLimitRecovery(
            version: 1, scope: scope, source: source,
            retryDeadline: Date(timeIntervalSince1970: 79_200)
        )
        let archive = CommunityFeedRateLimitRecoveryArchive(
            version: 1,
            entries: [.init(scope: scope, source: source, revision: UInt64.max - 2, recovery: nil)],
            clearedScopes: [],
            quarantined: false
        )
        defaults.set(try JSONEncoder().encode(archive), forKey: key)
        let store = UserDefaultsCommunityFeedRateLimitRecoveryStore(defaults: defaults, key: key)

        let terminalAccepted = await store.replace(recovery, ifRevision: UInt64.max - 2)
        let terminal = await store.snapshot(for: scope, source: source)
        let overflowAccepted = await store.clear(
            scope: scope, source: source, ifRevision: UInt64.max - 1
        )

        XCTAssertTrue(terminalAccepted)
        XCTAssertEqual(terminal.revision, UInt64.max - 1)
        XCTAssertFalse(overflowAccepted)
        let final = await store.snapshot(for: scope, source: source)
        XCTAssertEqual(final, terminal)
    }

    func test_feedRateLimitPersistence_whenTerminalRevisionSnapshotHeld_completesWithInMemoryCooldownWithoutCASLoop() async throws {
        let now = Date(timeIntervalSince1970: 79_250)
        let clock = MutableCommunityClock(now: now)
        let store = TerminalCommunityFeedRateLimitRecoveryStore(heldSnapshotNumber: 2)
        let repository = SequencedCommunityRecoveryRepository(
            pageResults: [.failure(.rateLimited(retryAfter: 20))]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            topicPaginationRecoveryScope: .init(account: "account-a", run: "run-a"),
            feedRateLimitRecoveryStore: store
        )

        let load = Task { await sut.showLatest() }
        try await store.waitUntilHeld()
        await store.release()
        await load.value

        let replaceCalls = await store.replaceCallCount()
        XCTAssertEqual(replaceCalls, 0)
        XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: now))
        XCTAssertEqual(sut.listRetrySecondsRemaining(atWallClockDate: now), 20)
    }

    func test_feedRateLimitClear_whenTerminalRevisionSnapshotHeld_completesWithoutCASLoop() async throws {
        let now = Date(timeIntervalSince1970: 79_260)
        let clock = MutableCommunityClock(now: now)
        let store = TerminalCommunityFeedRateLimitRecoveryStore(heldSnapshotNumber: 2)
        let topic = CommunityTopic(id: 301, title: "Loaded", postsCount: 1)
        let repository = SequencedCommunityRecoveryRepository(
            pageResults: [.success(.init(topics: [topic], continuation: nil))]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            topicPaginationRecoveryScope: .init(account: "account-a", run: "run-a"),
            feedRateLimitRecoveryStore: store
        )

        let load = Task { await sut.showLatest() }
        try await store.waitUntilHeld()
        await store.release()
        await load.value

        let clearCalls = await store.clearCallCount()
        XCTAssertEqual(clearCalls, 0)
        XCTAssertEqual(sut.visibleTopics, [topic])
        XCTAssertTrue(sut.canRetryCurrentList(atWallClockDate: now))
    }

    func test_feedRateLimitRestore_whenTerminalRecoveryIsFuture_blocksUntilBoundaryWithoutCASLoop() async {
        let now = Date(timeIntervalSince1970: 79_265)
        let deadline = now.addingTimeInterval(20)
        let clock = MutableCommunityClock(now: now)
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let terminalRecovery = CommunityFeedRateLimitRecovery(
            version: 1,
            scope: scope,
            source: source,
            retryDeadline: deadline
        )
        let store = TerminalCommunityFeedRateLimitRecoveryStore(
            heldSnapshotNumber: 0,
            recovery: terminalRecovery
        )
        let topic = CommunityTopic(id: 302, title: "Boundary", postsCount: 1)
        let repository = SequencedCommunityRecoveryRepository(
            pageResults: [.success(.init(topics: [topic], continuation: nil))]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            topicPaginationRecoveryScope: scope,
            feedRateLimitRecoveryStore: store
        )

        await sut.showLatest()
        await sut.retry()
        clock.now = deadline.addingTimeInterval(-0.001)
        await sut.retry()

        let earlyRequests = await repository.pageRequestCount()
        XCTAssertEqual(earlyRequests, 0)
        XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: clock.now))
        XCTAssertEqual(sut.listRetrySecondsRemaining(atWallClockDate: clock.now), 1)

        clock.now = deadline
        await sut.retry()

        let boundaryRequests = await repository.pageRequestCount()
        let replaceCalls = await store.replaceCallCount()
        let clearCalls = await store.clearCallCount()
        XCTAssertEqual(boundaryRequests, 1)
        XCTAssertEqual(sut.visibleTopics, [topic])
        XCTAssertEqual(replaceCalls, 0)
        XCTAssertEqual(clearCalls, 0)
    }

    func test_userDefaultsFeedRateLimitStore_invalidScopeCleanup_failsWithoutReadingOrChangingValidArchive() async throws {
        let suiteName = "CommunityFeedRateLimitRecovery.invalid-cleanup.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "feed-cooldown"
        let validScope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let invalidScope = CommunityPaginationRecoveryScope(account: " ", run: "run-a")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let recovery = CommunityFeedRateLimitRecovery(
            version: 1, scope: validScope, source: source,
            retryDeadline: Date(timeIntervalSince1970: 79_270)
        )
        let store = UserDefaultsCommunityFeedRateLimitRecoveryStore(defaults: defaults, key: key)
        let seeded = await store.replace(recovery, ifRevision: 0)
        let bytesBefore = defaults.data(forKey: key)

        let cleanup = await store.clear(scope: invalidScope)
        let bytesAfter = defaults.data(forKey: key)
        let validAfter = await store.snapshot(for: validScope, source: source)

        XCTAssertTrue(seeded)
        XCTAssertEqual(cleanup, .failed)
        XCTAssertEqual(bytesAfter, bytesBefore)
        XCTAssertEqual(validAfter, .init(revision: 1, recovery: recovery))
    }

    func test_userDefaultsFeedRateLimitStore_structurallyInvalidArchives_quarantine() async throws {
        let suiteName = "CommunityFeedRateLimitRecovery.invalid.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "feed-cooldown"
        let scope = CommunityPaginationRecoveryScope(account: "account-a", run: "run-a")
        let source = CommunityFeedRecoverySource(feed: .latest, categoryID: nil)
        let recovery = CommunityFeedRateLimitRecovery(
            version: 1, scope: scope, source: source,
            retryDeadline: Date(timeIntervalSince1970: 79_300)
        )
        let valid = CommunityFeedRateLimitRecoveryArchiveEntry(
            scope: scope, source: source, revision: 1, recovery: recovery
        )
        let blankScope = CommunityPaginationRecoveryScope(account: " ", run: "run-a")
        let invalidCategory = CommunityFeedRecoverySource(feed: .latest, categoryID: -1)
        let mismatchedRecovery = CommunityFeedRateLimitRecovery(
            version: 1,
            scope: scope,
            source: .init(feed: .top(.weekly), categoryID: nil),
            retryDeadline: Date(timeIntervalSince1970: 79_300)
        )
        let variants = [
            CommunityFeedRateLimitRecoveryArchive(
                version: 2, entries: [valid], clearedScopes: [], quarantined: false
            ),
            CommunityFeedRateLimitRecoveryArchive(
                version: 1, entries: [valid, valid], clearedScopes: [], quarantined: false
            ),
            CommunityFeedRateLimitRecoveryArchive(
                version: 1,
                entries: [.init(scope: scope, source: source, revision: 0, recovery: recovery)],
                clearedScopes: [], quarantined: false
            ),
            CommunityFeedRateLimitRecoveryArchive(
                version: 1, entries: [valid], clearedScopes: [scope], quarantined: false
            ),
            CommunityFeedRateLimitRecoveryArchive(
                version: 1,
                entries: [.init(
                    scope: blankScope, source: source, revision: 1, recovery: nil
                )],
                clearedScopes: [], quarantined: false
            ),
            CommunityFeedRateLimitRecoveryArchive(
                version: 1,
                entries: [.init(
                    scope: scope, source: invalidCategory, revision: 1, recovery: nil
                )],
                clearedScopes: [], quarantined: false
            ),
            CommunityFeedRateLimitRecoveryArchive(
                version: 1,
                entries: [.init(
                    scope: scope, source: source, revision: 1,
                    recovery: mismatchedRecovery
                )],
                clearedScopes: [], quarantined: false
            )
        ]

        for (index, archive) in variants.enumerated() {
            defaults.set(try JSONEncoder().encode(archive), forKey: key)
            let store = UserDefaultsCommunityFeedRateLimitRecoveryStore(defaults: defaults, key: key)
            let snapshot = await store.snapshot(for: scope, source: source)
            let cleanup = await store.clear(scope: scope)
            XCTAssertEqual(snapshot, .init(revision: .max, recovery: nil), "variant \(index)")
            XCTAssertEqual(cleanup, .quarantined, "variant \(index)")
        }

        defaults.removeObject(forKey: key)
        let cleanStore = UserDefaultsCommunityFeedRateLimitRecoveryStore(
            defaults: defaults, key: key
        )
        let nonFinite = CommunityFeedRateLimitRecovery(
            version: 1, scope: scope, source: source,
            retryDeadline: Date(timeIntervalSinceReferenceDate: .infinity)
        )
        let nonFiniteAccepted = await cleanStore.replace(nonFinite, ifRevision: 0)
        let nonFiniteSnapshot = await cleanStore.snapshot(for: scope, source: source)
        XCTAssertFalse(nonFiniteAccepted)
        XCTAssertEqual(nonFiniteSnapshot, .init(revision: 0, recovery: nil))
    }

    func test_categories_whenRateLimited_blocksEarlyRetryAndOpensAtExactDeadline() async {
        let now = Date(timeIntervalSince1970: 27_000)
        let clock = MutableCommunityClock(now: now)
        let category = CommunityCategory(id: 1, name: "Japanese Language")
        let repository = SequencedCommunityRecoveryRepository(
            categoryResults: [
                .failure(.rateLimited(retryAfter: 10)),
                .success([category])
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock
        )

        sut.showCategories()
        await sut.retry()
        let initialRequestCount = await repository.categoryRequestCount()
        XCTAssertEqual(initialRequestCount, 1)
        XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: clock.now))

        clock.now = now.addingTimeInterval(9.999)
        await sut.retry()
        let earlyRequestCount = await repository.categoryRequestCount()
        XCTAssertEqual(earlyRequestCount, 1)

        clock.now = now.addingTimeInterval(10)
        await sut.retry()

        let boundaryRequestCount = await repository.categoryRequestCount()
        XCTAssertEqual(boundaryRequestCount, 2)
        XCTAssertEqual(sut.categories, [category])
        XCTAssertEqual(sut.categoryState, .loaded(categoryCount: 1, topicCount: 0))
    }

    func test_showFeed_whenOneSourceIsRateLimited_allowsAnotherAndRestoresExactSavedSource() async {
        let fetchedAt = Date(timeIntervalSince1970: 28_000)
        let clock = MutableCommunityClock(now: fetchedAt)
        let latest = CommunityTopic(id: 11, title: "Latest", postsCount: 1)
        let top = CommunityTopic(id: 22, title: "Top", postsCount: 1)
        let repository = SequencedCommunityRecoveryRepository(
            pageResults: [
                .success(CommunityTopicPage(topics: [latest], continuation: nil)),
                .failure(.rateLimited(retryAfter: 20)),
                .success(CommunityTopicPage(topics: [top], continuation: nil))
            ]
        )
        let store = InMemoryCommunitySnapshotStore()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: CommunitySnapshotPartition(rawValue: "source-rate-limits")
        )

        await sut.showLatest()
        clock.now = fetchedAt.addingTimeInterval(301)
        await sut.showLatest()
        await sut.showTop(period: .weekly)

        XCTAssertEqual(sut.visibleTopics, [top])

        await sut.showLatest()

        let requestCount = await repository.pageRequestCount()
        XCTAssertEqual(requestCount, 3)
        XCTAssertEqual(sut.visibleTopics, [latest])
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: fetchedAt,
                reason: .rateLimited(retryAfter: 20)
            )
        )
    }

    func test_search_whenMatchingSnapshotRefreshFails_retainsResultsForExactQueryAndReason() async {
        let fetchedAt = Date(timeIntervalSince1970: 30_000)
        let clock = MutableCommunityClock(now: fetchedAt)
        let result = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 7, username: "koichi")
        ])
        let repository = SequencedCommunityRecoveryRepository(
            searchResults: [
                .success(result),
                .failure(.rateLimited(retryAfter: 20)),
                .failure(.decodeFailure)
            ]
        )
        let store = InMemoryCommunitySnapshotStore()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: CommunitySnapshotPartition(rawValue: "fixture-active"),
            snapshotMaximumAge: 300
        )
        sut.showSearch()
        await sut.selectSearchScope(.users)
        sut.searchQuery = "  koichi  "

        await sut.search()
        clock.now = fetchedAt.addingTimeInterval(301)
        await sut.search()

        XCTAssertEqual(sut.searchResultCount, 1)
        XCTAssertEqual(sut.submittedSearchQuery, "koichi")
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: fetchedAt,
                reason: .rateLimited(retryAfter: 20)
            )
        )

        await sut.retry()
        clock.now = fetchedAt.addingTimeInterval(320.999)
        await sut.retry()

        let earlyRequestCount = await repository.searchRequestCount()
        XCTAssertEqual(earlyRequestCount, 2)
        XCTAssertEqual(sut.searchResultCount, 1)
        XCTAssertFalse(sut.canRetryCurrentList(atWallClockDate: clock.now))

        clock.now = fetchedAt.addingTimeInterval(321)

        await sut.retry()

        let boundaryRequestCount = await repository.searchRequestCount()
        XCTAssertEqual(boundaryRequestCount, 3)
        XCTAssertEqual(sut.searchResultCount, 1)
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: fetchedAt,
                reason: .malformed
            )
        )
    }

    func test_loadTopic_whenNoSnapshot_mapsMalformedAndAccessFailuresPrecisely() async {
        let cases: [(DiscourseError, CommunityHubViewModel.TopicDetailState)] = [
            (.decodeFailure, .malformed),
            (.unauthorized, .signedOut),
            (.permissionDenied, .permissionDenied),
            (.server(statusCode: 404), .unavailable)
        ]

        for (error, expectedState) in cases {
            let repository = SequencedCommunityRecoveryRepository(
                topicResults: [42: [.failure(error)]]
            )
            let sut = CommunityHubViewModel(
                repository: repository,
                loadsNativePreview: true,
                snapshotStore: InMemoryCommunitySnapshotStore(),
                snapshotPartition: CommunitySnapshotPartition(rawValue: "fixture-active")
            )

            await sut.loadTopic(id: 42)

            XCTAssertEqual(sut.topicDetailState, expectedState, "\(error)")
            XCTAssertNil(sut.topicDetail)
        }
    }

    func test_search_whenScopeMismatches_doesNotReplaceLastKnownGoodSnapshot() async {
        let fetchedAt = Date(timeIntervalSince1970: 40_000)
        let clock = MutableCommunityClock(now: fetchedAt)
        let good = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 7, username: "koichi")
        ])
        let mismatched = CommunitySearchResults.categories([
            CommunityCategorySearchResult(id: 1, name: "Wrong family", slug: "wrong")
        ])
        let repository = SequencedCommunityRecoveryRepository(
            searchResults: [.success(good), .success(mismatched)]
        )
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "fixture-active")
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )
        sut.showSearch()
        await sut.selectSearchScope(.users)
        sut.searchQuery = "koichi"

        await sut.search()
        clock.now = fetchedAt.addingTimeInterval(1)
        await sut.search()

        XCTAssertEqual(sut.searchResults, good)
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: fetchedAt,
                reason: .malformed
            )
        )
        let source = CommunitySnapshotSource.search(query: "koichi", scope: .users)
        let stored = await store.searchSnapshot(for: source, in: partition)
        XCTAssertEqual(stored?.value.results, good)
        XCTAssertEqual(stored?.fetchedAt, fetchedAt)
    }

    func test_loadTopic_whenIdentityMismatches_retainsMatchingSnapshotAsMalformed() async {
        let fetchedAt = Date(timeIntervalSince1970: 50_000)
        let clock = MutableCommunityClock(now: fetchedAt)
        let good = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Expected", postsCount: 1),
            posts: [CommunityPost(id: 101, cookedHTML: "<p>Expected</p>", authorUsername: "author")]
        )
        let wrong = CommunityTopicDetail(
            topic: CommunityTopic(id: 99, title: "Wrong", postsCount: 1),
            posts: [CommunityPost(id: 901, cookedHTML: "<p>Wrong</p>", authorUsername: "other")]
        )
        let repository = SequencedCommunityRecoveryRepository(
            topicResults: [42: [.success(good), .success(wrong)]]
        )
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "fixture-active")
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )

        await sut.loadTopic(id: 42)
        clock.now = fetchedAt.addingTimeInterval(1)
        await sut.loadTopic(id: 42)

        XCTAssertEqual(
            sut.topicDetailState,
            .stale(detail: good, fetchedAt: fetchedAt, reason: .malformed)
        )
        XCTAssertEqual(sut.topicDetail, good)
        let stored = await store.topicSnapshot(for: .topic(id: 42), in: partition)
        XCTAssertEqual(stored?.value, good)
        XCTAssertEqual(stored?.fetchedAt, fetchedAt)
    }

    func test_retry_whenSameFeedRequestIsInFlight_coalescesRepositoryRead() async throws {
        let repository = SuspendedCommunityRecoveryRepository()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            snapshotStore: InMemoryCommunitySnapshotStore(),
            snapshotPartition: CommunitySnapshotPartition(rawValue: "fixture-active")
        )
        let initialRequest = Task { await sut.showLatest() }
        await repository.waitUntilRequestStarts()

        let duplicateRetry = Task { await sut.retry() }
        for _ in 0..<20 { await Task.yield() }

        let inFlightRequestCount = await repository.requestCount()
        XCTAssertEqual(inFlightRequestCount, 1)

        await repository.finish(
            with: CommunityTopicPage(
                topics: [CommunityTopic(id: 1, title: "Coalesced", postsCount: 1)],
                continuation: nil
            )
        )
        await initialRequest.value
        await duplicateRetry.value

        let finalRequestCount = await repository.requestCount()
        XCTAssertEqual(finalRequestCount, 1)
        XCTAssertEqual(sut.visibleTopics.map(\.id), [1])
    }

    func test_viewModel_whenReconstructedWithSharedStore_restoresMatchingSnapshotOnly() async {
        let fetchedAt = Date(timeIntervalSince1970: 60_000)
        let clock = MutableCommunityClock(now: fetchedAt)
        let savedTopic = CommunityTopic(id: 1, title: "Restored", postsCount: 1)
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "fixture-active")
        let firstRepository = SequencedCommunityRecoveryRepository(
            pageResults: [
                .success(CommunityTopicPage(topics: [savedTopic], continuation: nil))
            ]
        )
        var sut: CommunityHubViewModel? = CommunityHubViewModel(
            repository: firstRepository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )
        await sut?.showLatest()
        sut = nil

        clock.now = fetchedAt.addingTimeInterval(600)
        let reconstructed = CommunityHubViewModel(
            repository: SequencedCommunityRecoveryRepository(
                pageResults: [.failure(.transport)]
            ),
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )

        await reconstructed.showLatest()

        XCTAssertEqual(reconstructed.visibleTopics, [savedTopic])
        XCTAssertEqual(
            reconstructed.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: fetchedAt,
                reason: .offline
            )
        )
    }

    func test_snapshotStore_whenPartitionChangesOrClears_neverLeaksSnapshots() async {
        let store = InMemoryCommunitySnapshotStore()
        let firstPartition = CommunitySnapshotPartition(rawValue: "fixture-first")
        let secondPartition = CommunitySnapshotPartition(rawValue: "fixture-second")
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let snapshot = CommunitySnapshot(
            source: source,
            value: CommunityTopicPage(
                topics: [CommunityTopic(id: 1, title: "Private partition", postsCount: 1)],
                continuation: nil
            ),
            fetchedAt: Date(timeIntervalSince1970: 70_000)
        )
        await store.replaceFeedSnapshot(snapshot, in: firstPartition)

        let firstValue = await store.feedSnapshot(for: source, in: firstPartition)
        let isolatedValue = await store.feedSnapshot(for: source, in: secondPartition)
        XCTAssertEqual(firstValue, snapshot)
        XCTAssertNil(isolatedValue)

        await store.clear(partition: firstPartition)

        let clearedValue = await store.feedSnapshot(for: source, in: firstPartition)
        XCTAssertNil(clearedValue)
    }

    func test_showLatest_whileMatchingSnapshotRefreshIsHeld_disclosesFreshnessBoundaryWithoutClearingTopics() async {
        let now = Date(timeIntervalSince1970: 80_000)
        let clock = MutableCommunityClock(now: now)
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let topic = CommunityTopic(id: 1, title: "Visible while refreshing", postsCount: 1)
        let page = CommunityTopicPage(topics: [topic], continuation: nil)

        let freshStore = InMemoryCommunitySnapshotStore()
        let freshPartition = CommunitySnapshotPartition(rawValue: "fresh-boundary")
        await freshStore.replaceFeedSnapshot(
            CommunitySnapshot(source: source, value: page, fetchedAt: now.addingTimeInterval(-300)),
            in: freshPartition
        )
        let freshRepository = HeldCommunityRefreshRepository()
        let freshSUT = CommunityHubViewModel(
            repository: freshRepository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: freshStore,
            snapshotPartition: freshPartition,
            snapshotMaximumAge: 300
        )

        let freshRefresh = Task { await freshSUT.showLatest() }
        await freshRepository.waitUntilFeedStarts()

        XCTAssertEqual(freshSUT.visibleTopics, [topic])
        XCTAssertEqual(freshSUT.state, .loaded(categoryCount: 0, topicCount: 1))

        await freshRepository.finishFeed(with: page)
        await freshRefresh.value

        let staleFetchedAt = now.addingTimeInterval(-300.001)
        let staleStore = InMemoryCommunitySnapshotStore()
        let stalePartition = CommunitySnapshotPartition(rawValue: "stale-boundary")
        await staleStore.replaceFeedSnapshot(
            CommunitySnapshot(source: source, value: page, fetchedAt: staleFetchedAt),
            in: stalePartition
        )
        let staleRepository = HeldCommunityRefreshRepository()
        let staleSUT = CommunityHubViewModel(
            repository: staleRepository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: staleStore,
            snapshotPartition: stalePartition,
            snapshotMaximumAge: 300
        )

        let staleRefresh = Task { await staleSUT.showLatest() }
        await staleRepository.waitUntilFeedStarts()

        XCTAssertEqual(staleSUT.visibleTopics, [topic])
        XCTAssertEqual(
            staleSUT.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: staleFetchedAt,
                reason: .refreshing
            )
        )

        await staleRepository.finishFeed(with: page)
        await staleRefresh.value
    }

    func test_search_whileMatchingStaleSnapshotRefreshIsHeld_keepsExactResultsAndTimestampVisible() async {
        let now = Date(timeIntervalSince1970: 90_000)
        let fetchedAt = now.addingTimeInterval(-301)
        let clock = MutableCommunityClock(now: now)
        let source = CommunitySnapshotSource.search(query: "koichi", scope: .users)
        let results = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 7, username: "koichi")
        ])
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "held-search")
        await store.replaceSearchSnapshot(
            CommunitySnapshot(
                source: source,
                value: CommunitySearchSnapshotValue(results: results),
                fetchedAt: fetchedAt
            ),
            in: partition
        )
        let repository = HeldCommunityRefreshRepository()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )
        sut.showSearch()
        await sut.selectSearchScope(.users)
        sut.searchQuery = "  koichi  "

        let refresh = Task { await sut.search() }
        await repository.waitUntilSearchStarts()

        XCTAssertEqual(sut.searchResults, results)
        XCTAssertEqual(sut.submittedSearchQuery, "koichi")
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: fetchedAt,
                reason: .refreshing
            )
        )

        await repository.finishSearch(with: results)
        await refresh.value
    }

    func test_loadTopic_whileMatchingStaleSnapshotRefreshIsHeld_keepsDetailAndTimestampVisible() async {
        let now = Date(timeIntervalSince1970: 100_000)
        let fetchedAt = now.addingTimeInterval(-301)
        let clock = MutableCommunityClock(now: now)
        let source = CommunitySnapshotSource.topic(id: 42)
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Held detail", postsCount: 1),
            posts: [CommunityPost(id: 101, cookedHTML: "<p>Saved</p>", authorUsername: "author")]
        )
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "held-topic")
        await store.replaceTopicSnapshot(
            CommunitySnapshot(source: source, value: detail, fetchedAt: fetchedAt),
            in: partition
        )
        let repository = HeldCommunityRefreshRepository()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )

        let refresh = Task { await sut.loadTopic(id: 42) }
        await repository.waitUntilTopicStarts()

        XCTAssertEqual(sut.topicDetail, detail)
        XCTAssertEqual(
            sut.topicDetailState,
            .stale(detail: detail, fetchedAt: fetchedAt, reason: .refreshing)
        )

        await repository.finishTopic(with: detail)
        await refresh.value
    }

    func test_loadMorePosts_whenDetailIsStale_mergesPostsAndPreservesRecoveryMetadata() async {
        let fetchedAt = Date(timeIntervalSince1970: 110_000)
        let clock = MutableCommunityClock(now: fetchedAt.addingTimeInterval(301))
        let firstPost = CommunityPost(
            id: 101,
            cookedHTML: "<p>First</p>",
            authorUsername: "first"
        )
        let secondPost = CommunityPost(
            id: 102,
            cookedHTML: "<p>Second</p>",
            authorUsername: "second"
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Paged stale detail", postsCount: 2),
            posts: [firstPost],
            orderedPostIDs: [101, 102]
        )
        let source = CommunitySnapshotSource.topic(id: 42)
        let partition = CommunitySnapshotPartition(rawValue: "stale-detail-pagination")
        let store = InMemoryCommunitySnapshotStore()
        await store.replaceTopicSnapshot(
            CommunitySnapshot(source: source, value: detail, fetchedAt: fetchedAt),
            in: partition
        )
        let repository = CommunityRecoveryRegressionRepository(
            topicResults: [42: [.failure(.transport)]],
            postResults: [.success([secondPost])]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 1,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )

        await sut.loadTopic(id: 42)
        await sut.loadMorePosts()

        let expectedDetail = CommunityTopicDetail(
            topic: detail.topic,
            posts: [firstPost, secondPost],
            orderedPostIDs: [101, 102]
        )
        XCTAssertEqual(
            sut.topicDetailState,
            .stale(detail: expectedDetail, fetchedAt: fetchedAt, reason: .offline)
        )
        XCTAssertEqual(sut.visiblePosts.map(\.id), [101, 102])
        XCTAssertEqual(sut.postPaginationState, .exhausted)
    }

    func test_loadMoreTopics_whenFeedIsStale_mergesPageAndPreservesRecoveryMetadata() async {
        let fetchedAt = Date(timeIntervalSince1970: 120_000)
        let clock = MutableCommunityClock(now: fetchedAt.addingTimeInterval(301))
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let firstTopic = CommunityTopic(id: 1, title: "Saved first", postsCount: 1)
        let secondTopic = CommunityTopic(id: 2, title: "Fetched second", postsCount: 1)
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let partition = CommunitySnapshotPartition(rawValue: "stale-feed-pagination")
        let store = InMemoryCommunitySnapshotStore()
        await store.replaceFeedSnapshot(
            CommunitySnapshot(
                source: source,
                value: CommunityTopicPage(topics: [firstTopic], continuation: continuation),
                fetchedAt: fetchedAt
            ),
            in: partition
        )
        let repository = CommunityRecoveryRegressionRepository(
            pageResults: [
                .init(feed: .latest, continuation: nil): [.failure(.transport)],
                .init(feed: .latest, continuation: continuation): [
                    .success(CommunityTopicPage(topics: [secondTopic], continuation: nil))
                ]
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            topicPageSize: 1,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )

        await sut.showLatest()
        await sut.loadMoreTopics()

        XCTAssertEqual(sut.visibleTopics, [firstTopic, secondTopic])
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 2,
                fetchedAt: fetchedAt,
                reason: .offline
            )
        )
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
    }

    func test_showTop_whenLookupIsDelayed_clearsOldFeedAndCannotOverwriteNewerFeed() async {
        let weeklySource = CommunitySnapshotSource.feed(.top(.weekly), categoryID: nil)
        let latestTopic = CommunityTopic(id: 1, title: "Displayed latest", postsCount: 1)
        let weeklyTopic = CommunityTopic(id: 2, title: "Delayed weekly", postsCount: 1)
        let monthlyTopic = CommunityTopic(id: 3, title: "Newer monthly", postsCount: 1)
        let partition = CommunitySnapshotPartition(rawValue: "delayed-feed-source")
        let store = DelayedCommunitySnapshotStore(
            feedSnapshots: [
                weeklySource: CommunitySnapshot(
                    source: weeklySource,
                    value: CommunityTopicPage(topics: [weeklyTopic], continuation: nil),
                    fetchedAt: Date(timeIntervalSince1970: 130_000)
                )
            ],
            heldLookups: [weeklySource]
        )
        let repository = CommunityRecoveryRegressionRepository(
            pageResults: [
                .init(feed: .latest, continuation: nil): [
                    .success(CommunityTopicPage(topics: [latestTopic], continuation: nil))
                ],
                .init(feed: .top(.monthly), continuation: nil): [
                    .success(CommunityTopicPage(topics: [monthlyTopic], continuation: nil))
                ]
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            snapshotStore: store,
            snapshotPartition: partition
        )

        await sut.showLatest()
        XCTAssertEqual(sut.visibleTopics, [latestTopic])

        let oldLoad = Task { await sut.showTop(period: .weekly) }
        await store.waitUntilLookupStarts(weeklySource)

        XCTAssertEqual(sut.selectedSection, .top)
        XCTAssertEqual(sut.selectedTopPeriod, .weekly)
        XCTAssertEqual(sut.visibleTopics, [])
        XCTAssertEqual(sut.state, .loading)

        await sut.showTop(period: .monthly)
        await store.releaseLookup(weeklySource)
        await oldLoad.value
        let pageRequests = await repository.pageRequests()

        XCTAssertEqual(sut.selectedSection, .top)
        XCTAssertEqual(sut.selectedTopPeriod, .monthly)
        XCTAssertEqual(sut.visibleTopics, [monthlyTopic])
        XCTAssertEqual(
            pageRequests,
            [
                .init(feed: .latest, continuation: nil),
                .init(feed: .top(.monthly), continuation: nil)
            ]
        )
    }

    func test_search_whenOldSnapshotLookupFinishesAfterNewQuery_keepsNewerResults() async {
        let oldSource = CommunitySnapshotSource.search(query: "old", scope: .users)
        let displayedResults = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 0, username: "displayed")
        ])
        let oldResults = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 1, username: "old")
        ])
        let newResults = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 2, username: "new")
        ])
        let partition = CommunitySnapshotPartition(rawValue: "delayed-search-source")
        let store = DelayedCommunitySnapshotStore(
            searchSnapshots: [
                oldSource: CommunitySnapshot(
                    source: oldSource,
                    value: CommunitySearchSnapshotValue(results: oldResults),
                    fetchedAt: Date(timeIntervalSince1970: 140_000)
                )
            ],
            heldLookups: [oldSource]
        )
        let repository = CommunityRecoveryRegressionRepository(
            searchResults: [
                "displayed": [.success(displayedResults)],
                "new": [.success(newResults)]
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            snapshotStore: store,
            snapshotPartition: partition
        )
        sut.showSearch()
        await sut.selectSearchScope(.users)
        sut.searchQuery = "displayed"
        await sut.search()
        XCTAssertEqual(sut.searchResults, displayedResults)

        sut.searchQuery = "old"

        let oldSearch = Task { await sut.search() }
        await store.waitUntilLookupStarts(oldSource)

        XCTAssertEqual(sut.submittedSearchQuery, "old")
        XCTAssertEqual(sut.searchResults, .users([]))
        XCTAssertEqual(sut.state, .loading)

        sut.searchQuery = "new"
        await sut.search()
        await store.releaseLookup(oldSource)
        await oldSearch.value
        let searchRequests = await repository.searchRequests()

        XCTAssertEqual(sut.submittedSearchQuery, "new")
        XCTAssertEqual(sut.searchResults, newResults)
        XCTAssertEqual(searchRequests, ["displayed", "new"])
    }

    func test_loadTopic_whenOldSnapshotLookupFinishesAfterNewTopic_keepsNewerDetail() async {
        let oldSource = CommunitySnapshotSource.topic(id: 1)
        let displayedDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 0, title: "Displayed topic", postsCount: 1),
            posts: [CommunityPost(id: 1, cookedHTML: "<p>Displayed</p>", authorUsername: "displayed")]
        )
        let oldDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 1, title: "Old topic", postsCount: 1),
            posts: [CommunityPost(id: 11, cookedHTML: "<p>Old</p>", authorUsername: "old")]
        )
        let newDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 2, title: "New topic", postsCount: 1),
            posts: [CommunityPost(id: 21, cookedHTML: "<p>New</p>", authorUsername: "new")]
        )
        let partition = CommunitySnapshotPartition(rawValue: "delayed-topic-source")
        let store = DelayedCommunitySnapshotStore(
            topicSnapshots: [
                oldSource: CommunitySnapshot(
                    source: oldSource,
                    value: oldDetail,
                    fetchedAt: Date(timeIntervalSince1970: 150_000)
                )
            ],
            heldLookups: [oldSource]
        )
        let repository = CommunityRecoveryRegressionRepository(
            topicResults: [
                0: [.success(displayedDetail)],
                2: [.success(newDetail)]
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            snapshotStore: store,
            snapshotPartition: partition
        )

        await sut.loadTopic(id: 0)
        XCTAssertEqual(sut.topicDetail, displayedDetail)

        let oldLoad = Task { await sut.loadTopic(id: 1) }
        await store.waitUntilLookupStarts(oldSource)

        XCTAssertNil(sut.topicDetail)
        XCTAssertEqual(sut.topicDetailState, .loading)
        XCTAssertEqual(sut.visiblePosts, [])

        await sut.loadTopic(id: 2)
        await store.releaseLookup(oldSource)
        await oldLoad.value
        let topicRequests = await repository.topicRequests()

        XCTAssertEqual(sut.topicDetail, newDetail)
        XCTAssertEqual(topicRequests, [0, 2])
    }

    func test_search_whenOldSnapshotReplacementFinishesAfterNewQuery_keepsNewerState() async {
        let oldSource = CommunitySnapshotSource.search(query: "old", scope: .users)
        let oldResults = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 1, username: "old")
        ])
        let newResults = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 2, username: "new")
        ])
        let partition = CommunitySnapshotPartition(rawValue: "delayed-search-replacement")
        let store = DelayedCommunitySnapshotStore(heldSearchReplacements: [oldSource])
        let repository = CommunityRecoveryRegressionRepository(
            searchResults: [
                "old": [.success(oldResults)],
                "new": [.success(newResults)]
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            snapshotStore: store,
            snapshotPartition: partition
        )
        sut.showSearch()
        await sut.selectSearchScope(.users)
        sut.searchQuery = "old"

        let oldSearch = Task { await sut.search() }
        await store.waitUntilSearchReplacementStarts(oldSource)
        sut.searchQuery = "new"
        await sut.search()
        await store.releaseSearchReplacement(oldSource)
        await oldSearch.value

        XCTAssertEqual(sut.submittedSearchQuery, "new")
        XCTAssertEqual(sut.searchResults, newResults)
        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))
    }

    func test_showLatest_whenSameSourceLookupIsHeldAndCancelled_keepsDisplayedFeed() async {
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let topic = CommunityTopic(id: 1, title: "Keep this feed", postsCount: 1)
        let page = CommunityTopicPage(topics: [topic], continuation: nil)
        let partition = CommunitySnapshotPartition(rawValue: "cancelled-same-feed")
        let store = DelayedCommunitySnapshotStore()
        let repository = CommunityRecoveryRegressionRepository(
            pageResults: [
                .init(feed: .latest, continuation: nil): [.success(page)]
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            snapshotStore: store,
            snapshotPartition: partition
        )

        await sut.showLatest()
        await store.holdLookup(source)
        let refresh = Task { await sut.showLatest() }
        await store.waitUntilLookupStarts(source)

        XCTAssertEqual(sut.visibleTopics, [topic])
        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))

        refresh.cancel()
        await store.releaseLookup(source)
        await refresh.value
        let requests = await repository.pageRequests()

        XCTAssertEqual(sut.visibleTopics, [topic])
        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))
        XCTAssertEqual(requests, [.init(feed: .latest, continuation: nil)])
    }

    func test_search_whenSameSourceLookupIsHeldAndCancelled_keepsDisplayedResults() async {
        let query = "koichi"
        let source = CommunitySnapshotSource.search(query: query, scope: .users)
        let results = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 7, username: query)
        ])
        let partition = CommunitySnapshotPartition(rawValue: "cancelled-same-search")
        let store = DelayedCommunitySnapshotStore()
        let repository = CommunityRecoveryRegressionRepository(
            searchResults: [query: [.success(results)]]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            snapshotStore: store,
            snapshotPartition: partition
        )
        sut.showSearch()
        await sut.selectSearchScope(.users)
        sut.searchQuery = query
        await sut.search()

        await store.holdLookup(source)
        let refresh = Task { await sut.search() }
        await store.waitUntilLookupStarts(source)

        XCTAssertEqual(sut.searchResults, results)
        XCTAssertEqual(sut.submittedSearchQuery, query)
        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))

        refresh.cancel()
        await store.releaseLookup(source)
        await refresh.value
        let requests = await repository.searchRequests()

        XCTAssertEqual(sut.searchResults, results)
        XCTAssertEqual(sut.submittedSearchQuery, query)
        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))
        XCTAssertEqual(requests, [query])
    }

    func test_loadTopic_whenSameSourceLookupIsHeldAndCancelled_keepsDisplayedDetail() async {
        let topicID = 42
        let source = CommunitySnapshotSource.topic(id: topicID)
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: topicID, title: "Keep this topic", postsCount: 1),
            posts: [CommunityPost(id: 101, cookedHTML: "<p>Saved</p>", authorUsername: "author")]
        )
        let partition = CommunitySnapshotPartition(rawValue: "cancelled-same-topic")
        let store = DelayedCommunitySnapshotStore()
        let repository = CommunityRecoveryRegressionRepository(
            topicResults: [topicID: [.success(detail)]]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            snapshotStore: store,
            snapshotPartition: partition
        )

        await sut.loadTopic(id: topicID)
        await store.holdLookup(source)
        let refresh = Task { await sut.loadTopic(id: topicID) }
        await store.waitUntilLookupStarts(source)

        XCTAssertEqual(sut.topicDetail, detail)
        XCTAssertEqual(sut.topicDetailState, .loaded(detail))

        refresh.cancel()
        await store.releaseLookup(source)
        await refresh.value
        let requests = await repository.topicRequests()

        XCTAssertEqual(sut.topicDetail, detail)
        XCTAssertEqual(sut.topicDetailState, .loaded(detail))
        XCTAssertEqual(requests, [topicID])
    }

    func test_loadMoreTopics_whenHeldStaleRefreshFails_preservesPaginatedFeed() async {
        let now = Date(timeIntervalSince1970: 160_000)
        let fetchedAt = now.addingTimeInterval(-301)
        let clock = MutableCommunityClock(now: now)
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let firstTopic = CommunityTopic(id: 1, title: "Saved first", postsCount: 1)
        let secondTopic = CommunityTopic(id: 2, title: "Paged second", postsCount: 1)
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let partition = CommunitySnapshotPartition(rawValue: "refresh-feed-pagination-race")
        let store = InMemoryCommunitySnapshotStore()
        await store.replaceFeedSnapshot(
            CommunitySnapshot(
                source: source,
                value: CommunityTopicPage(topics: [firstTopic], continuation: continuation),
                fetchedAt: fetchedAt
            ),
            in: partition
        )
        let repository = HeldFailingCommunityPaginationRefreshRepository(
            feedPaginationPage: CommunityTopicPage(topics: [secondTopic], continuation: nil)
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            topicPageSize: 1,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )

        let refresh = Task { await sut.showLatest() }
        await repository.waitUntilFeedRefreshStarts()
        await sut.loadMoreTopics()

        XCTAssertEqual(sut.visibleTopics, [firstTopic, secondTopic])
        XCTAssertEqual(sut.topicPaginationState, .exhausted)

        await repository.failFeedRefresh(with: .transport)
        await refresh.value

        XCTAssertEqual(sut.visibleTopics, [firstTopic, secondTopic])
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 2,
                fetchedAt: fetchedAt,
                reason: .offline
            )
        )
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
    }

    func test_loadMorePosts_whenHeldStaleRefreshFails_preservesPaginatedDetail() async {
        let now = Date(timeIntervalSince1970: 170_000)
        let fetchedAt = now.addingTimeInterval(-301)
        let clock = MutableCommunityClock(now: now)
        let firstPost = CommunityPost(
            id: 101,
            cookedHTML: "<p>Saved first</p>",
            authorUsername: "first"
        )
        let secondPost = CommunityPost(
            id: 102,
            cookedHTML: "<p>Paged second</p>",
            authorUsername: "second"
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Refresh race", postsCount: 2),
            posts: [firstPost],
            orderedPostIDs: [101, 102]
        )
        let source = CommunitySnapshotSource.topic(id: 42)
        let partition = CommunitySnapshotPartition(rawValue: "refresh-post-pagination-race")
        let store = InMemoryCommunitySnapshotStore()
        await store.replaceTopicSnapshot(
            CommunitySnapshot(source: source, value: detail, fetchedAt: fetchedAt),
            in: partition
        )
        let repository = HeldFailingCommunityPaginationRefreshRepository(
            postPaginationResult: [secondPost]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 1,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )

        let refresh = Task { await sut.loadTopic(id: 42) }
        await repository.waitUntilTopicRefreshStarts()
        await sut.loadMorePosts()

        XCTAssertEqual(sut.visiblePosts, [firstPost, secondPost])
        XCTAssertEqual(sut.postPaginationState, .exhausted)

        await repository.failTopicRefresh(with: .transport)
        await refresh.value

        let expectedDetail = CommunityTopicDetail(
            topic: detail.topic,
            posts: [firstPost, secondPost],
            orderedPostIDs: [101, 102]
        )
        XCTAssertEqual(sut.visiblePosts, [firstPost, secondPost])
        XCTAssertEqual(
            sut.topicDetailState,
            .stale(detail: expectedDetail, fetchedAt: fetchedAt, reason: .offline)
        )
        XCTAssertEqual(sut.postPaginationState, .exhausted)
    }

    func test_showFeed_whenInitialOrDifferentLookupIsCancelled_neverStrandsLoading() async {
        let latestSource = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let initialStore = DelayedCommunitySnapshotStore(heldLookups: [latestSource])
        let initialSUT = CommunityHubViewModel(
            repository: CommunityRecoveryRegressionRepository(),
            loadsNativePreview: true,
            snapshotStore: initialStore,
            snapshotPartition: .init(rawValue: "cancel-initial-feed")
        )

        let initialLoad = Task { await initialSUT.showLatest() }
        await initialStore.waitUntilLookupStarts(latestSource)
        initialLoad.cancel()
        await initialStore.releaseLookup(latestSource)
        await initialLoad.value

        XCTAssertEqual(initialSUT.visibleTopics, [])
        XCTAssertEqual(initialSUT.state, .unavailable)

        let latestTopic = CommunityTopic(id: 1, title: "Previous latest", postsCount: 1)
        let weeklySource = CommunitySnapshotSource.feed(.top(.weekly), categoryID: nil)
        let differentStore = DelayedCommunitySnapshotStore(heldLookups: [weeklySource])
        let differentRepository = CommunityRecoveryRegressionRepository(
            pageResults: [
                .init(feed: .latest, continuation: nil): [
                    .success(CommunityTopicPage(topics: [latestTopic], continuation: nil))
                ]
            ]
        )
        let differentSUT = CommunityHubViewModel(
            repository: differentRepository,
            loadsNativePreview: true,
            snapshotStore: differentStore,
            snapshotPartition: .init(rawValue: "cancel-different-feed")
        )
        await differentSUT.showLatest()

        let differentLoad = Task { await differentSUT.showTop(period: .weekly) }
        await differentStore.waitUntilLookupStarts(weeklySource)
        differentLoad.cancel()
        await differentStore.releaseLookup(weeklySource)
        await differentLoad.value

        XCTAssertEqual(differentSUT.visibleTopics, [])
        XCTAssertEqual(differentSUT.state, .unavailable)
    }

    func test_search_whenInitialOrDifferentLookupIsCancelled_neverStrandsLoading() async {
        let initialSource = CommunitySnapshotSource.search(query: "initial", scope: .users)
        let initialStore = DelayedCommunitySnapshotStore(heldLookups: [initialSource])
        let initialSUT = CommunityHubViewModel(
            repository: CommunityRecoveryRegressionRepository(),
            loadsNativePreview: true,
            snapshotStore: initialStore,
            snapshotPartition: .init(rawValue: "cancel-initial-search")
        )
        initialSUT.showSearch()
        await initialSUT.selectSearchScope(.users)
        initialSUT.searchQuery = "initial"

        let initialSearch = Task { await initialSUT.search() }
        await initialStore.waitUntilLookupStarts(initialSource)
        initialSearch.cancel()
        await initialStore.releaseLookup(initialSource)
        await initialSearch.value

        XCTAssertEqual(initialSUT.searchResults, .users([]))
        XCTAssertEqual(initialSUT.state, .searchEmpty(query: "initial"))

        let previousResults = CommunitySearchResults.users([
            CommunityUserSearchResult(id: 1, username: "previous")
        ])
        let nextSource = CommunitySnapshotSource.search(query: "next", scope: .users)
        let differentStore = DelayedCommunitySnapshotStore(heldLookups: [nextSource])
        let differentRepository = CommunityRecoveryRegressionRepository(
            searchResults: ["previous": [.success(previousResults)]]
        )
        let differentSUT = CommunityHubViewModel(
            repository: differentRepository,
            loadsNativePreview: true,
            snapshotStore: differentStore,
            snapshotPartition: .init(rawValue: "cancel-different-search")
        )
        differentSUT.showSearch()
        await differentSUT.selectSearchScope(.users)
        differentSUT.searchQuery = "previous"
        await differentSUT.search()
        differentSUT.searchQuery = "next"

        let differentSearch = Task { await differentSUT.search() }
        await differentStore.waitUntilLookupStarts(nextSource)
        differentSearch.cancel()
        await differentStore.releaseLookup(nextSource)
        await differentSearch.value

        XCTAssertEqual(differentSUT.searchResults, .users([]))
        XCTAssertEqual(differentSUT.state, .searchEmpty(query: "next"))
    }

    func test_loadTopic_whenInitialOrDifferentLookupIsCancelled_neverStrandsLoading() async {
        let initialSource = CommunitySnapshotSource.topic(id: 1)
        let initialStore = DelayedCommunitySnapshotStore(heldLookups: [initialSource])
        let initialSUT = CommunityHubViewModel(
            repository: CommunityRecoveryRegressionRepository(),
            loadsNativePreview: true,
            snapshotStore: initialStore,
            snapshotPartition: .init(rawValue: "cancel-initial-topic")
        )

        let initialLoad = Task { await initialSUT.loadTopic(id: 1) }
        await initialStore.waitUntilLookupStarts(initialSource)
        initialLoad.cancel()
        await initialStore.releaseLookup(initialSource)
        await initialLoad.value

        XCTAssertNil(initialSUT.topicDetail)
        XCTAssertEqual(initialSUT.topicDetailState, .unavailable)

        let previousDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 1, title: "Previous", postsCount: 1),
            posts: [CommunityPost(id: 11, cookedHTML: "<p>Previous</p>", authorUsername: "previous")]
        )
        let nextSource = CommunitySnapshotSource.topic(id: 2)
        let differentStore = DelayedCommunitySnapshotStore(heldLookups: [nextSource])
        let differentRepository = CommunityRecoveryRegressionRepository(
            topicResults: [1: [.success(previousDetail)]]
        )
        let differentSUT = CommunityHubViewModel(
            repository: differentRepository,
            loadsNativePreview: true,
            snapshotStore: differentStore,
            snapshotPartition: .init(rawValue: "cancel-different-topic")
        )
        await differentSUT.loadTopic(id: 1)

        let differentLoad = Task { await differentSUT.loadTopic(id: 2) }
        await differentStore.waitUntilLookupStarts(nextSource)
        differentLoad.cancel()
        await differentStore.releaseLookup(nextSource)
        await differentLoad.value

        XCTAssertNil(differentSUT.topicDetail)
        XCTAssertEqual(differentSUT.topicDetailState, .unavailable)
    }

    func test_showLatest_whenSameSourceStoreSnapshotIsNewer_reclassifiesAndAppliesItWithoutClearing() async {
        let originalDate = Date(timeIntervalSince1970: 180_000)
        let clock = MutableCommunityClock(now: originalDate)
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let originalTopic = CommunityTopic(id: 1, title: "Original", postsCount: 1)
        let newerTopic = CommunityTopic(id: 2, title: "Newer saved feed", postsCount: 1)
        let store = DelayedCommunitySnapshotStore()
        let repository = SequencedHeldCommunityRefreshRepository(
            initialFeedPage: CommunityTopicPage(topics: [originalTopic], continuation: nil)
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: .init(rawValue: "newer-same-feed")
        )
        await sut.showLatest()
        clock.now = originalDate.addingTimeInterval(400)
        await store.holdLookup(source)

        let refresh = Task { await sut.showLatest() }
        await store.waitUntilLookupStarts(source)
        XCTAssertEqual(sut.visibleTopics, [originalTopic])
        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))

        await store.replaceFeedSnapshot(
            CommunitySnapshot(
                source: source,
                value: CommunityTopicPage(topics: [newerTopic], continuation: nil),
                fetchedAt: originalDate.addingTimeInterval(50)
            ),
            in: .init(rawValue: "newer-same-feed")
        )
        await store.releaseLookup(source)
        await repository.waitUntilFeedRefreshStarts()

        XCTAssertEqual(sut.visibleTopics, [newerTopic])
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: originalDate.addingTimeInterval(50),
                reason: .refreshing
            )
        )

        await repository.finishFeedRefresh(with: CommunityTopicPage(topics: [newerTopic], continuation: nil))
        await refresh.value
    }

    func test_search_whenSameSourceStoreSnapshotIsNewer_reclassifiesAndAppliesItWithoutClearing() async {
        let originalDate = Date(timeIntervalSince1970: 190_000)
        let clock = MutableCommunityClock(now: originalDate)
        let query = "koichi"
        let source = CommunitySnapshotSource.search(query: query, scope: .users)
        let original = CommunitySearchResults.users([.init(id: 1, username: "original")])
        let newer = CommunitySearchResults.users([.init(id: 2, username: "newer")])
        let store = DelayedCommunitySnapshotStore()
        let repository = SequencedHeldCommunityRefreshRepository(initialSearchResults: original)
        let partition = CommunitySnapshotPartition(rawValue: "newer-same-search")
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )
        sut.showSearch()
        await sut.selectSearchScope(.users)
        sut.searchQuery = query
        await sut.search()
        clock.now = originalDate.addingTimeInterval(400)
        await store.holdLookup(source)

        let refresh = Task { await sut.search() }
        await store.waitUntilLookupStarts(source)
        XCTAssertEqual(sut.searchResults, original)

        await store.replaceSearchSnapshot(
            CommunitySnapshot(
                source: source,
                value: CommunitySearchSnapshotValue(results: newer),
                fetchedAt: originalDate.addingTimeInterval(50)
            ),
            in: partition
        )
        await store.releaseLookup(source)
        await repository.waitUntilSearchRefreshStarts()

        XCTAssertEqual(sut.searchResults, newer)
        XCTAssertEqual(
            sut.state,
            .stale(
                categoryCount: 0,
                topicCount: 1,
                fetchedAt: originalDate.addingTimeInterval(50),
                reason: .refreshing
            )
        )

        await repository.finishSearchRefresh(with: newer)
        await refresh.value
    }

    func test_loadTopic_whenSameSourceStoreSnapshotIsNewer_reclassifiesAndAppliesItWithoutClearing() async {
        let originalDate = Date(timeIntervalSince1970: 200_000)
        let clock = MutableCommunityClock(now: originalDate)
        let source = CommunitySnapshotSource.topic(id: 42)
        let original = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Original", postsCount: 1),
            posts: [CommunityPost(id: 1, cookedHTML: "<p>Original</p>", authorUsername: "original")]
        )
        let newer = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Newer saved topic", postsCount: 1),
            posts: [CommunityPost(id: 2, cookedHTML: "<p>Newer</p>", authorUsername: "newer")]
        )
        let store = DelayedCommunitySnapshotStore()
        let repository = SequencedHeldCommunityRefreshRepository(initialTopicDetail: original)
        let partition = CommunitySnapshotPartition(rawValue: "newer-same-topic")
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            snapshotStore: store,
            snapshotPartition: partition
        )
        await sut.loadTopic(id: 42)
        clock.now = originalDate.addingTimeInterval(400)
        await store.holdLookup(source)

        let refresh = Task { await sut.loadTopic(id: 42) }
        await store.waitUntilLookupStarts(source)
        XCTAssertEqual(sut.topicDetail, original)

        await store.replaceTopicSnapshot(
            CommunitySnapshot(source: source, value: newer, fetchedAt: originalDate.addingTimeInterval(50)),
            in: partition
        )
        await store.releaseLookup(source)
        await repository.waitUntilTopicRefreshStarts()

        XCTAssertEqual(sut.topicDetail, newer)
        XCTAssertEqual(
            sut.topicDetailState,
            .stale(
                detail: newer,
                fetchedAt: originalDate.addingTimeInterval(50),
                reason: .refreshing
            )
        )

        await repository.finishTopicRefresh(with: newer)
        await refresh.value
    }

    func test_showLatest_whenCancelledRepositoryReturnsSuccess_keepsSameSourceFeed() async {
        let original = CommunityTopic(id: 1, title: "Keep original feed", postsCount: 1)
        let replacement = CommunityTopic(id: 2, title: "Cancelled replacement", postsCount: 1)
        let repository = SequencedHeldCommunityRefreshRepository(
            initialFeedPage: CommunityTopicPage(topics: [original], continuation: nil)
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        await sut.showLatest()

        let refresh = Task { await sut.showLatest() }
        await repository.waitUntilFeedRefreshStarts()
        refresh.cancel()
        await repository.finishFeedRefresh(
            with: CommunityTopicPage(topics: [replacement], continuation: nil)
        )
        await refresh.value

        XCTAssertEqual(sut.visibleTopics, [original])
        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))
    }

    func test_search_whenCancelledRepositoryReturnsSuccess_keepsSameSourceResults() async {
        let query = "koichi"
        let original = CommunitySearchResults.users([.init(id: 1, username: "original")])
        let replacement = CommunitySearchResults.users([.init(id: 2, username: "replacement")])
        let repository = SequencedHeldCommunityRefreshRepository(initialSearchResults: original)
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        sut.showSearch()
        await sut.selectSearchScope(.users)
        sut.searchQuery = query
        await sut.search()

        let refresh = Task { await sut.search() }
        await repository.waitUntilSearchRefreshStarts()
        refresh.cancel()
        await repository.finishSearchRefresh(with: replacement)
        await refresh.value

        XCTAssertEqual(sut.searchResults, original)
        XCTAssertEqual(sut.state, .loaded(categoryCount: 0, topicCount: 1))
    }

    func test_loadMoreTopics_whenHeldRefreshSucceeds_mergesPaginationAndPreservesContinuation() async {
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let original = CommunityTopic(id: 1, title: "Original first", postsCount: 1)
        let refreshed = CommunityTopic(id: 1, title: "Refreshed first", postsCount: 2)
        let paginated = CommunityTopic(id: 2, title: "Paginated second", postsCount: 1)
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "success-feed-pagination-race")
        await store.replaceFeedSnapshot(
            CommunitySnapshot(
                source: source,
                value: CommunityTopicPage(topics: [original], continuation: continuation),
                fetchedAt: Date(timeIntervalSince1970: 210_000)
            ),
            in: partition
        )
        let repository = HeldFailingCommunityPaginationRefreshRepository(
            feedPaginationPage: CommunityTopicPage(topics: [paginated], continuation: nil)
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            topicPageSize: 1,
            snapshotStore: store,
            snapshotPartition: partition
        )

        let refresh = Task { await sut.showLatest() }
        await repository.waitUntilFeedRefreshStarts()
        await sut.loadMoreTopics()
        await repository.finishFeedRefresh(
            with: CommunityTopicPage(topics: [refreshed], continuation: continuation)
        )
        await refresh.value

        XCTAssertEqual(sut.visibleTopics, [refreshed, paginated])
        XCTAssertFalse(sut.hasMoreTopics)
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
    }

    func test_loadMorePosts_whenHeldRefreshSucceeds_mergesPaginatedPosts() async {
        let originalPost = CommunityPost(id: 101, cookedHTML: "<p>Original</p>", authorUsername: "first")
        let refreshedPost = CommunityPost(id: 101, cookedHTML: "<p>Refreshed</p>", authorUsername: "first")
        let paginatedPost = CommunityPost(id: 102, cookedHTML: "<p>Second</p>", authorUsername: "second")
        let originalDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Topic", postsCount: 2),
            posts: [originalPost],
            orderedPostIDs: [101, 102]
        )
        let refreshedDetail = CommunityTopicDetail(
            topic: originalDetail.topic,
            posts: [refreshedPost],
            orderedPostIDs: [101, 102]
        )
        let source = CommunitySnapshotSource.topic(id: 42)
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "success-post-pagination-race")
        await store.replaceTopicSnapshot(
            CommunitySnapshot(
                source: source,
                value: originalDetail,
                fetchedAt: Date(timeIntervalSince1970: 220_000)
            ),
            in: partition
        )
        let repository = HeldFailingCommunityPaginationRefreshRepository(
            postPaginationResult: [paginatedPost]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 1,
            snapshotStore: store,
            snapshotPartition: partition
        )

        let refresh = Task { await sut.loadTopic(id: 42) }
        await repository.waitUntilTopicRefreshStarts()
        await sut.loadMorePosts()
        await repository.finishTopicRefresh(with: refreshedDetail)
        await refresh.value

        XCTAssertEqual(sut.visiblePosts, [refreshedPost, paginatedPost])
        XCTAssertFalse(sut.hasMorePosts)
        XCTAssertEqual(sut.postPaginationState, .exhausted)
    }

    func test_loadMorePosts_whenRefreshRemovesAndReordersIDs_preservesOnlyCanonicalBodies() async {
        let first = CommunityPost(id: 101, cookedHTML: "<p>First</p>", authorUsername: "first")
        let removed = CommunityPost(id: 102, cookedHTML: "<p>Removed</p>", authorUsername: "removed")
        let retained = CommunityPost(id: 103, cookedHTML: "<p>Retained</p>", authorUsername: "retained")
        let refreshedFirst = CommunityPost(
            id: 101,
            cookedHTML: "<p>Refreshed first</p>",
            authorUsername: "first"
        )
        let original = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Canonical order", postsCount: 3),
            posts: [first],
            orderedPostIDs: [101, 102, 103]
        )
        let refreshed = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Canonical order", postsCount: 2),
            posts: [refreshedFirst],
            orderedPostIDs: [103, 101]
        )
        let source = CommunitySnapshotSource.topic(id: 42)
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "canonical-topic-refresh")
        await store.replaceTopicSnapshot(
            CommunitySnapshot(
                source: source,
                value: original,
                fetchedAt: Date(timeIntervalSince1970: 230_000)
            ),
            in: partition
        )
        let repository = HeldFailingCommunityPaginationRefreshRepository(
            postPaginationResult: [removed, retained]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 2,
            snapshotStore: store,
            snapshotPartition: partition
        )

        let refresh = Task { await sut.loadTopic(id: 42) }
        await repository.waitUntilTopicRefreshStarts()
        await sut.loadMorePosts()
        await repository.finishTopicRefresh(with: refreshed)
        await refresh.value

        let expected = CommunityTopicDetail(
            topic: refreshed.topic,
            posts: [refreshedFirst, retained],
            orderedPostIDs: [103, 101]
        )
        XCTAssertEqual(sut.topicDetail, expected)
        XCTAssertEqual(sut.visiblePosts, [retained, refreshedFirst])
        XCTAssertFalse(sut.topicDetail?.posts.contains(where: { $0.id == removed.id }) ?? true)
    }

    func test_loadMoreTopics_whenRefreshFinishesFirst_keepsOwnershipThenPersistsLatePage() async {
        let continuation = CommunityPageContinuation(value: "/latest?page=1")
        let original = CommunityTopic(id: 1, title: "Original first", postsCount: 1)
        let refreshed = CommunityTopic(id: 1, title: "Refreshed first", postsCount: 2)
        let paginated = CommunityTopic(id: 2, title: "Late second", postsCount: 1)
        let source = CommunitySnapshotSource.feed(.latest, categoryID: nil)
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "refresh-first-feed")
        await store.replaceFeedSnapshot(
            CommunitySnapshot(
                source: source,
                value: CommunityTopicPage(topics: [original], continuation: continuation),
                fetchedAt: Date(timeIntervalSince1970: 240_000)
            ),
            in: partition
        )
        let repository = OrderedCommunityRefreshPaginationRepository()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            topicPageSize: 1,
            snapshotStore: store,
            snapshotPartition: partition
        )

        let refresh = Task { await sut.showLatest() }
        await repository.waitUntilFeedRefreshStarts()
        let pagination = Task { await sut.loadMoreTopics() }
        await repository.waitUntilFeedPaginationStarts()

        await repository.finishFeedRefresh(
            with: CommunityTopicPage(topics: [refreshed], continuation: continuation)
        )
        await refresh.value

        XCTAssertEqual(sut.visibleTopics, [refreshed])
        XCTAssertEqual(sut.topicPaginationState, .loading)
        await sut.loadMoreTopics()
        let requestCountBeforeCompletion = await repository.feedPaginationRequestCount()
        XCTAssertEqual(requestCountBeforeCompletion, 1)

        await repository.finishFeedPagination(
            with: CommunityTopicPage(topics: [paginated], continuation: nil)
        )
        await pagination.value

        XCTAssertEqual(sut.visibleTopics, [refreshed, paginated])
        XCTAssertFalse(sut.hasMoreTopics)
        XCTAssertEqual(sut.topicPaginationState, .exhausted)
        let stored = await store.feedSnapshot(for: source, in: partition)
        XCTAssertEqual(
            stored?.value,
            CommunityTopicPage(topics: [refreshed, paginated], continuation: nil)
        )
    }

    func test_loadMorePosts_whenRefreshFinishesFirst_keepsOwnershipThenPersistsLatePage() async {
        let original = CommunityPost(id: 101, cookedHTML: "<p>Original</p>", authorUsername: "first")
        let refreshed = CommunityPost(id: 101, cookedHTML: "<p>Refreshed</p>", authorUsername: "first")
        let paginated = CommunityPost(id: 102, cookedHTML: "<p>Late second</p>", authorUsername: "second")
        let originalDetail = CommunityTopicDetail(
            topic: CommunityTopic(id: 42, title: "Refresh first", postsCount: 2),
            posts: [original],
            orderedPostIDs: [101, 102]
        )
        let refreshedDetail = CommunityTopicDetail(
            topic: originalDetail.topic,
            posts: [refreshed],
            orderedPostIDs: [101, 102]
        )
        let source = CommunitySnapshotSource.topic(id: 42)
        let store = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "refresh-first-topic")
        await store.replaceTopicSnapshot(
            CommunitySnapshot(
                source: source,
                value: originalDetail,
                fetchedAt: Date(timeIntervalSince1970: 250_000)
            ),
            in: partition
        )
        let repository = OrderedCommunityRefreshPaginationRepository()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 1,
            snapshotStore: store,
            snapshotPartition: partition
        )

        let refresh = Task { await sut.loadTopic(id: 42) }
        await repository.waitUntilTopicRefreshStarts()
        let pagination = Task { await sut.loadMorePosts() }
        await repository.waitUntilPostPaginationStarts()

        await repository.finishTopicRefresh(with: refreshedDetail)
        await refresh.value

        XCTAssertEqual(sut.visiblePosts, [refreshed])
        XCTAssertEqual(sut.postPaginationState, .loading)
        await sut.loadMorePosts()
        let requestCountBeforeCompletion = await repository.postPaginationRequestCount()
        XCTAssertEqual(requestCountBeforeCompletion, 1)

        await repository.finishPostPagination(with: [paginated])
        await pagination.value

        let expected = CommunityTopicDetail(
            topic: refreshedDetail.topic,
            posts: [refreshed, paginated],
            orderedPostIDs: [101, 102]
        )
        XCTAssertEqual(sut.topicDetail, expected)
        XCTAssertEqual(sut.visiblePosts, [refreshed, paginated])
        XCTAssertFalse(sut.hasMorePosts)
        XCTAssertEqual(sut.postPaginationState, .exhausted)
        let stored = await store.topicSnapshot(for: source, in: partition)
        XCTAssertEqual(stored?.value, expected)
    }

    func test_replyMutation_rateLimitFreezesExactPayloadAndDraftUntilDeadline() async {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let clock = MutableCommunityClock(now: now)
        let draftStore = InMemoryCommunityReplyDraftStore()
        let pendingStore = InMemoryCommunityPendingMutationStore()
        let post = CommunityPost(
            id: 41,
            cookedHTML: "<p>Destination</p>",
            authorUsername: "fixture",
            postNumber: 3,
            likeCount: 1,
            canLike: true,
            isLiked: false,
            isBookmarked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 7, title: "Fixture topic", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(
            detail: detail,
            replyResults: [.failure(.rateLimited(retryAfter: 3)), .success(())]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            mutationAccess: .authenticated(
                RepositoryCommunityMutationWriter(repository: repository)
            ),
            replyDraftStore: draftStore,
            pendingMutationStore: pendingStore,
            mutationIDProvider: { "reply-stable-id" }
        )
        await sut.loadTopic(id: 7)
        await sut.presentReplyComposer(replyingTo: post)
        sut.updateReplyDraft("First line\n\nSecond line", topicID: 7)

        await sut.submitReply()

        let retryAt = now.addingTimeInterval(3)
        XCTAssertEqual(
            sut.replyMutationState,
            .rateLimited(
                CommunityMutationAttempt(
                    id: "reply-stable-id",
                    payload: .reply(
                        topicID: 7,
                        postNumber: 3,
                        raw: "First line\n\nSecond line"
                    ),
                    createdAt: now
                ),
                retryAt: retryAt
            )
        )
        XCTAssertEqual(sut.replyDraft, "First line\n\nSecond line")
        await sut.submitReply()
        let earlyReplyRequestCount = await repository.replyRequestCount()
        XCTAssertEqual(earlyReplyRequestCount, 1)

        clock.now = retryAt
        await sut.submitReply()

        let replyRequests = await repository.replyRequests()
        XCTAssertEqual(replyRequests, [
            .init(topicID: 7, postNumber: 3, raw: "First line\n\nSecond line"),
            .init(topicID: 7, postNumber: 3, raw: "First line\n\nSecond line")
        ])
        XCTAssertEqual(sut.replyDraft, "")
        let persistedDraft = await draftStore.draft(for: 7)
        let pendingAttempts = await pendingStore.pendingAttempts()
        XCTAssertNil(persistedDraft)
        XCTAssertEqual(pendingAttempts, [])
    }

    func test_replyDraft_sharedStoreRestoresAcrossViewModelReconstruction() async {
        let draftStore = InMemoryCommunityReplyDraftStore()
        let post = CommunityPost(
            id: 51,
            cookedHTML: "<p>Destination</p>",
            authorUsername: "fixture",
            postNumber: 2,
            canLike: true,
            isLiked: false,
            isBookmarked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 17, title: "Draft fixture", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .authenticated(
                RepositoryCommunityMutationWriter(repository: repository)
            ),
            replyDraftStore: draftStore
        )
        await initial?.loadTopic(id: 17)
        await initial?.presentReplyComposer(replyingTo: post)
        initial?.updateReplyDraft("Preserve\nthis exact draft", topicID: 17)
        await initial?.dismissReplyComposer()
        initial = nil

        let restored = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .authenticated(
                RepositoryCommunityMutationWriter(repository: repository)
            ),
            replyDraftStore: draftStore
        )
        await restored.loadTopic(id: 17)
        await restored.presentReplyComposer(replyingTo: post)

        XCTAssertEqual(restored.replyDraft, "Preserve\nthis exact draft")
        XCTAssertEqual(restored.replyDestinationPostNumber, 2)
    }

    func test_likeMutation_duplicateTapSuppressedAndCountProjectedExactlyOncePerDirection() async {
        let post = CommunityPost(
            id: 42,
            cookedHTML: "<p>Action</p>",
            authorUsername: "fixture",
            postNumber: 1,
            likeCount: 8,
            canLike: true,
            isLiked: false,
            isBookmarked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 8, title: "Like fixture", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail, holdsFirstLike: true)
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .authenticated(
                RepositoryCommunityMutationWriter(repository: repository)
            ),
            mutationIDProvider: { "like-stable-id" }
        )
        await sut.loadTopic(id: 8)

        let first = Task { await sut.toggleLike(for: post) }
        await repository.waitForLikeRequest()
        await sut.toggleLike(for: post)
        let pendingLikeRequestCount = await repository.likeRequestCount()
        XCTAssertEqual(pendingLikeRequestCount, 1)
        await repository.finishHeldLike()
        await first.value

        var presentation = sut.postActionState(for: post)
        XCTAssertTrue(presentation.isLiked)
        XCTAssertEqual(presentation.likeCount, 9)

        await sut.toggleLike(for: post)
        presentation = sut.postActionState(for: post)
        XCTAssertFalse(presentation.isLiked)
        XCTAssertEqual(presentation.likeCount, 8)
        let unlikeRequestCount = await repository.unlikeRequestCount()
        XCTAssertEqual(unlikeRequestCount, 1)
    }

    func test_bookmarkResponseLost_relaunchRestoresAmbiguousThenReconcilesWithoutResubmission() async {
        let post = CommunityPost(
            id: 43,
            cookedHTML: "<p>Bookmark</p>",
            authorUsername: "fixture",
            postNumber: 1,
            canLike: true,
            isLiked: false,
            canBookmark: true,
            isBookmarked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 9, title: "Bookmark fixture", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let pendingStore = InMemoryCommunityPendingMutationStore()
        let repository = CommunityWriteRepositoryStub(
            detail: detail,
            bookmarkResults: [.failure(.responseLost)]
        )
        var sut: CommunityHubViewModel? = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .authenticated(
                RepositoryCommunityMutationWriter(repository: repository)
            ),
            pendingMutationStore: pendingStore,
            mutationIDProvider: { "bookmark-stable-id" }
        )
        await sut?.loadTopic(id: 9)
        await sut?.toggleBookmark(for: post)
        guard case .ambiguous = sut?.postActionState(for: post).bookmarkMutationState else {
            return XCTFail("Expected ambiguous response-loss state")
        }
        sut = nil

        let restored = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .authenticated(
                RepositoryCommunityMutationWriter(repository: repository)
            ),
            pendingMutationStore: pendingStore,
            mutationReconciler: AcceptedCommunityMutationReconciler(bookmarkID: 701)
        )
        await restored.loadTopic(id: 9)
        guard case .ambiguous = restored.postActionState(for: post).bookmarkMutationState else {
            return XCTFail("Expected restored ambiguous mutation")
        }

        await restored.reconcilePostMutation(for: post)

        let presentation = restored.postActionState(for: post)
        XCTAssertTrue(presentation.isBookmarked)
        XCTAssertEqual(presentation.bookmarkID, 701)
        let bookmarkRequestCount = await repository.bookmarkRequestCount()
        let pendingAttempts = await pendingStore.pendingAttempts()
        XCTAssertEqual(bookmarkRequestCount, 1)
        XCTAssertEqual(pendingAttempts, [])
    }

    func test_fixtureMutationRecorder_whenStableIDRepeats_deduplicatesExactAcceptedPayload() async throws {
        let recorder = CommunityFixtureMutationRecorder()
        let attempt = CommunityMutationAttempt(
            id: "bookmark-one",
            payload: .bookmark(postID: 88),
            createdAt: Date(timeIntervalSince1970: 100)
        )

        let first = try await recorder.perform(attempt)
        let repeated = try await recorder.perform(attempt)
        let records = await recorder.recordedMutations()

        XCTAssertEqual(first, CommunityBookmark(id: 1_000_088, postID: 88))
        XCTAssertEqual(repeated, first)
        XCTAssertEqual(records.map(\.attempt), [attempt])
    }

    func test_fixtureMutationRecorder_whenStableIDAndPayloadReuseDifferentTimestamp_rejectsDispatchAndReconciliation() async throws {
        let recorder = CommunityFixtureMutationRecorder()
        let acceptedAttempt = CommunityMutationAttempt(
            id: "bookmark-one",
            payload: .bookmark(postID: 88),
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let mismatchedAttempt = CommunityMutationAttempt(
            id: acceptedAttempt.id,
            payload: acceptedAttempt.payload,
            createdAt: Date(timeIntervalSince1970: 101)
        )
        _ = try await recorder.perform(acceptedAttempt)

        do {
            _ = try await recorder.perform(mismatchedAttempt)
            XCTFail("Expected timestamp-mismatched dispatch to fail closed")
        } catch {
            XCTAssertEqual(error as? DiscourseError, .invalidResponse)
        }
        do {
            _ = try await recorder.reconcile(mismatchedAttempt)
            XCTFail("Expected timestamp-mismatched reconciliation to fail closed")
        } catch {
            XCTAssertEqual(error as? DiscourseError, .invalidResponse)
        }

        let records = await recorder.recordedMutations()
        XCTAssertEqual(records.map(\.attempt), [acceptedAttempt])
    }

    func test_postMutations_whenLikeFailsSafely_bookmarkNeverReplaysLikePayload() async {
        let post = CommunityPost(
            id: 90,
            cookedHTML: "<p>Two independent actions</p>",
            authorUsername: "fixture",
            postNumber: 1,
            likeCount: 2,
            canLike: true,
            isLiked: false,
            canBookmark: true,
            isBookmarked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 19, title: "Independent actions", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder(
            scriptedOutcomes: [
                .failed(.requestNotSent),
                .accepted(bookmarkID: 808)
            ]
        )
        var IDs = ["like-attempt", "bookmark-attempt"]
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(recorder),
            mutationIDProvider: { IDs.removeFirst() }
        )
        await sut.loadTopic(id: 19)

        await sut.toggleLike(for: post)
        await sut.toggleBookmark(for: post)

        let state = sut.postActionState(for: post)
        guard case .offline(let frozenLike) = state.likeMutationState else {
            return XCTFail("Expected a proven-not-sent Like attempt")
        }
        XCTAssertEqual(frozenLike.payload, .like(postID: 90))
        guard case .succeeded(let bookmarkAttempt, _) = state.bookmarkMutationState else {
            return XCTFail("Expected Bookmark to succeed independently")
        }
        XCTAssertEqual(bookmarkAttempt.payload, .bookmark(postID: 90))
        XCTAssertEqual(state.bookmarkID, 808)
        let records = await recorder.recordedMutations()
        XCTAssertEqual(records.map(\.attempt.payload), [.like(postID: 90), .bookmark(postID: 90)])
    }

    func test_replyDraft_whenDestinationChanges_requiresExplicitKeepOrDiscardChoice() async {
        let first = CommunityPost(
            id: 101,
            cookedHTML: "<p>First</p>",
            authorUsername: "fixture",
            postNumber: 2
        )
        let second = CommunityPost(
            id: 102,
            cookedHTML: "<p>Second</p>",
            authorUsername: "fixture",
            postNumber: 5
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 20, title: "Draft destinations", postsCount: 2),
            posts: [first, second],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let draftStore = InMemoryCommunityReplyDraftStore()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(CommunityFixtureMutationRecorder()),
            replyDraftStore: draftStore
        )
        await sut.loadTopic(id: 20)
        await sut.presentReplyComposer(replyingTo: first)
        sut.updateReplyDraft("Keep this exact destination", topicID: 20)
        await sut.dismissReplyComposer()

        await sut.presentReplyComposer(replyingTo: second)
        XCTAssertEqual(sut.replyDraftConflict?.saved.replyToPostNumber, 2)
        XCTAssertEqual(sut.replyDraftConflict?.requestedPostNumber, 5)
        XCTAssertFalse(sut.isReplyComposerPresented)

        sut.keepSavedReplyDraft()
        XCTAssertEqual(sut.replyDestinationPostNumber, 2)
        XCTAssertEqual(sut.replyDraft, "Keep this exact destination")
        await sut.dismissReplyComposer()
        await sut.presentReplyComposer(replyingTo: second)
        await sut.discardSavedDraftAndSwitchDestination()
        XCTAssertEqual(sut.replyDestinationPostNumber, 5)
        XCTAssertEqual(sut.replyDraft, "")
    }

    func test_replyFrozenAttempt_blocksEditingAndDiscardOnlyWhenAcceptanceIsUncertain() async {
        let post = CommunityPost(
            id: 110,
            cookedHTML: "<p>Reply destination</p>",
            authorUsername: "fixture",
            postNumber: 3
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 21, title: "Frozen reply", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let pendingStore = InMemoryCommunityPendingMutationStore()
        let recorder = CommunityFixtureMutationRecorder(
            scriptedOutcomes: [
                .failed(.responseLost, acceptedDespiteFailure: true)
            ]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(recorder),
            replyDraftStore: InMemoryCommunityReplyDraftStore(),
            pendingMutationStore: pendingStore,
            mutationIDProvider: { "ambiguous-reply" }
        )
        await sut.loadTopic(id: 21)
        await sut.presentReplyComposer(replyingTo: post)
        sut.updateReplyDraft("Frozen A", topicID: 21)
        await sut.submitReply()
        sut.updateReplyDraft("Edited B", topicID: 21)

        XCTAssertEqual(sut.replyDraft, "Frozen A")
        XCTAssertTrue(sut.isReplyDraftLocked)
        await sut.discardReplyDraft()
        let pendingBeforeReconciliation = await pendingStore.pendingAttempts()
        XCTAssertEqual(pendingBeforeReconciliation.map(\.id), ["ambiguous-reply"])
        XCTAssertEqual(sut.replyDraft, "Frozen A")

        await sut.reconcileReply()
        let pendingAfterReconciliation = await pendingStore.pendingAttempts()
        XCTAssertEqual(pendingAfterReconciliation, [])
        XCTAssertEqual(sut.replyDraft, "")
    }

    func test_replyMutation_whenUnknownOrCancelled_preservesPendingIdentityAndBlocksRedispatch() async {
        let post = CommunityPost(
            id: 111,
            cookedHTML: "<p>Uncertain reply destination</p>",
            authorUsername: "fixture",
            postNumber: 4
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 27, title: "Unknown failures", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)

        for failure in UnknownFailingCommunityMutationWriter.Failure.allCases {
            let writer = UnknownFailingCommunityMutationWriter(failure: failure)
            let pendingStore = InMemoryCommunityPendingMutationStore()
            let mutationID = "uncertain-\(failure.rawValue)"
            let sut = CommunityHubViewModel(
                repository: repository,
                loadsNativePreview: true,
                mutationAccess: .authenticated(writer),
                replyDraftStore: InMemoryCommunityReplyDraftStore(),
                pendingMutationStore: pendingStore,
                mutationIDProvider: { mutationID }
            )
            await sut.loadTopic(id: 27)
            await sut.presentReplyComposer(replyingTo: post)
            sut.updateReplyDraft("Exact frozen payload", topicID: 27)

            await sut.submitReply()

            guard case .ambiguous(let frozen) = sut.replyMutationState else {
                XCTFail("Expected \(failure.rawValue) to require reconciliation")
                continue
            }
            XCTAssertEqual(frozen.id, mutationID)
            let pendingAfterFailure = await pendingStore.pendingAttempts()
            XCTAssertEqual(pendingAfterFailure.map(\.id), [mutationID])

            await sut.submitReply()

            let requestCount = await writer.requestCount()
            let pendingAfterBlockedRetry = await pendingStore.pendingAttempts()
            XCTAssertEqual(requestCount, 1)
            XCTAssertEqual(pendingAfterBlockedRetry.map(\.id), [mutationID])
        }
    }

    func test_primaryMutationAvailability_ambiguousAndRateLimitedRequireDedicatedRecovery() {
        let attempt = CommunityMutationAttempt(
            id: "frozen-action",
            payload: .like(postID: 112),
            createdAt: Date(timeIntervalSince1970: 300)
        )
        let repository = CommunityWriteRepositoryStub(
            detail: CommunityTopicDetail(
                topic: CommunityTopic(id: 28, title: "Frozen controls", postsCount: 0),
                posts: []
            )
        )
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

        XCTAssertTrue(sut.hasUnresolvedMutation(.ambiguous(attempt)))
        XCTAssertTrue(
            sut.hasUnresolvedMutation(
                .rateLimited(attempt, retryAt: Date(timeIntervalSince1970: 303))
            )
        )
        XCTAssertFalse(sut.hasUnresolvedMutation(.idle))
        XCTAssertFalse(sut.hasUnresolvedMutation(.succeeded(attempt, message: "Done")))
    }

    func test_replyDraftRapidEdits_newStoreAndViewModelRestoreOnlyLatestValue() async throws {
        let suiteName = "CommunityRapidDraftTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let post = CommunityPost(
            id: 113,
            cookedHTML: "<p>Rapid draft</p>",
            authorUsername: "fixture",
            postNumber: 7
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 29, title: "Rapid draft", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(CommunityFixtureMutationRecorder()),
            replyDraftStore: UserDefaultsCommunityReplyDraftStore(
                defaults: defaults,
                key: "rapid-drafts"
            )
        )
        await initial?.loadTopic(id: 29)
        await initial?.presentReplyComposer(replyingTo: post)
        initial?.updateReplyDraft("A", topicID: 29)
        initial?.updateReplyDraft("AB", topicID: 29)
        initial?.updateReplyDraft("ABC", topicID: 29)
        await initial?.dismissReplyComposer()
        initial = nil

        let relaunched = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(CommunityFixtureMutationRecorder()),
            replyDraftStore: UserDefaultsCommunityReplyDraftStore(
                defaults: defaults,
                key: "rapid-drafts"
            )
        )
        await relaunched.loadTopic(id: 29)
        await relaunched.presentReplyComposer(replyingTo: post)

        XCTAssertEqual(relaunched.replyDraft, "ABC")
        XCTAssertEqual(relaunched.replyDestinationPostNumber, 7)
    }

    func test_emptyCancelledReply_thenDifferentDestination_submitsOnlyRequestedPost() async {
        let first = CommunityPost(
            id: 114,
            cookedHTML: "<p>First</p>",
            authorUsername: "fixture",
            postNumber: 2
        )
        let second = CommunityPost(
            id: 115,
            cookedHTML: "<p>Second</p>",
            authorUsername: "fixture",
            postNumber: 5
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 30, title: "Empty destination", postsCount: 2),
            posts: [first, second],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(recorder),
            replyDraftStore: InMemoryCommunityReplyDraftStore(),
            pendingMutationStore: InMemoryCommunityPendingMutationStore(),
            mutationIDProvider: { "post-five-reply" }
        )
        await sut.loadTopic(id: 30)
        await sut.presentReplyComposer(replyingTo: first)
        await sut.dismissReplyComposer()

        await sut.presentReplyComposer(replyingTo: second)
        XCTAssertNil(sut.replyDraftConflict)
        XCTAssertEqual(sut.replyDestinationPostNumber, 5)
        sut.updateReplyDraft("Reply only to five", topicID: 30)
        await sut.submitReply()

        let records = await recorder.recordedMutations()
        XCTAssertEqual(
            records.map(\.attempt.payload),
            [.reply(topicID: 30, postNumber: 5, raw: "Reply only to five")]
        )
    }

    func test_loadTopic_whenCachedOfflineAndLaterPostsExist_restoresPendingBeforeEitherBecomesActionable() async {
        let now = Date(timeIntervalSince1970: 50_000)
        let first = CommunityPost(
            id: 121,
            cookedHTML: "<p>First</p>",
            authorUsername: "fixture",
            postNumber: 1,
            canBookmark: true,
            isBookmarked: false
        )
        let later = CommunityPost(
            id: 122,
            cookedHTML: "<p>Later</p>",
            authorUsername: "fixture",
            postNumber: 2,
            canBookmark: true,
            isBookmarked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 22, title: "Offline restore", postsCount: 2),
            posts: [first],
            orderedPostIDs: [121, 122],
            canReply: true
        )
        let source = CommunitySnapshotSource.topic(id: 22)
        let snapshots = InMemoryCommunitySnapshotStore()
        let partition = CommunitySnapshotPartition(rawValue: "pending-before-cache")
        await snapshots.replaceTopicSnapshot(
            CommunitySnapshot(source: source, value: detail, fetchedAt: now),
            in: partition
        )
        let attempt = CommunityMutationAttempt(
            id: "later-bookmark",
            payload: .bookmark(postID: 122),
            createdAt: now.addingTimeInterval(-1)
        )
        let pending = InMemoryCommunityPendingMutationStore()
        await pending.savePendingAttempt(attempt)
        let repository = CommunityRecoveryRegressionRepository(
            topicResults: [22: [.failure(.transport)]],
            postResults: [.success([later])]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            postPageSize: 1,
            clock: MutableCommunityClock(now: now),
            snapshotStore: snapshots,
            snapshotPartition: partition,
            mutationAccess: .fixture(CommunityFixtureMutationRecorder()),
            pendingMutationStore: pending
        )

        await sut.loadTopic(id: 22)
        guard case .stale = sut.topicDetailState else {
            return XCTFail("Expected cached topic to remain visible offline")
        }
        await sut.loadMorePosts()
        guard case .ambiguous(let restored) = sut.postActionState(for: later).bookmarkMutationState else {
            return XCTFail("Expected later paginated post to inherit durable uncertainty")
        }
        XCTAssertEqual(restored, attempt)
    }

    func test_capabilities_useExplicitSessionPermissionAndAvailabilityStates() {
        let post = CommunityPost(
            id: 130,
            cookedHTML: "<p>Capabilities</p>",
            authorUsername: "fixture",
            postNumber: nil,
            canLike: false,
            isLiked: false,
            canBookmark: false,
            isBookmarked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 23, title: "Capabilities", postsCount: 1),
            posts: [post],
            canReply: false
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let signedOut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .signedOut
        )
        XCTAssertEqual(signedOut.replyCapability(for: detail), .signedOut)
        XCTAssertEqual(signedOut.postActionState(for: post).likeCapability, .signedOut)
        XCTAssertEqual(signedOut.postActionState(for: post).bookmarkCapability, .signedOut)

        let denied = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(CommunityFixtureMutationRecorder())
        )
        XCTAssertEqual(denied.replyCapability(for: detail), .permissionDenied)
        XCTAssertEqual(denied.postActionState(for: post).likeCapability, .permissionDenied)
        XCTAssertEqual(denied.postActionState(for: post).bookmarkCapability, .permissionDenied)

        let unavailable = CommunityHubViewModel(repository: repository, loadsNativePreview: true)
        XCTAssertEqual(unavailable.replyCapability(for: detail), .unavailable)
        XCTAssertEqual(unavailable.postActionState(for: post).likeCapability, .unavailable)
        XCTAssertEqual(unavailable.postActionState(for: post).bookmarkCapability, .unavailable)
    }

    func test_loadTopic_whenMutationAccessIsSignedOut_keepsPublicReadAvailableAndGatesActions()
        async {
        let post = CommunityPost(
            id: 230,
            cookedHTML: "<p>Public discussion</p>",
            authorUsername: "fixture",
            postNumber: 1,
            canLike: true,
            isLiked: false,
            canBookmark: true,
            isBookmarked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 231, title: "Public topic", postsCount: 1),
            posts: [post],
            orderedPostIDs: [post.id],
            canReply: true
        )
        let sut = CommunityHubViewModel(
            repository: CommunityWriteRepositoryStub(detail: detail),
            loadsNativePreview: true,
            mutationAccess: .signedOut
        )

        await sut.loadTopic(id: detail.topic.id)

        XCTAssertEqual(sut.topicDetailState, .loaded(detail))
        XCTAssertEqual(sut.visiblePosts, [post])
        XCTAssertEqual(sut.replyCapability(for: detail), .signedOut)
        XCTAssertEqual(sut.postActionState(for: post).likeCapability, .signedOut)
        XCTAssertEqual(sut.postActionState(for: post).bookmarkCapability, .signedOut)
    }

    func test_presentReplyComposer_whenPostNumberIsMissing_neverGuessesDestination() async {
        let post = CommunityPost(
            id: 131,
            cookedHTML: "<p>Missing ordinal</p>",
            authorUsername: "fixture",
            postNumber: nil
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 26, title: "No destination", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(CommunityFixtureMutationRecorder())
        )
        await sut.loadTopic(id: 26)

        await sut.presentReplyComposer(replyingTo: post)

        XCTAssertFalse(sut.isReplyComposerPresented)
        XCTAssertNil(sut.replyDestinationPostNumber)
        guard case .failed(.reply(topicID: 26, postNumber: 0), let message) = sut.replyMutationState else {
            return XCTFail("Expected an explicit unavailable-destination result")
        }
        XCTAssertTrue(message.contains("destination is unavailable"))
    }

    func test_userDefaultsCommunityStores_newInstancesRestoreDestinationAndPendingAtomically() async throws {
        let suiteName = "CommunityStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let draft = CommunityReplyDraft(topicID: 24, replyToPostNumber: 6, raw: "Persist me")
        let attempt = CommunityMutationAttempt(
            id: "persisted-attempt",
            payload: .reply(topicID: 24, postNumber: 6, raw: "Persist me"),
            createdAt: Date(timeIntervalSince1970: 200)
        )
        let firstDraftStore = UserDefaultsCommunityReplyDraftStore(
            defaults: defaults,
            key: "drafts"
        )
        let firstPendingStore = UserDefaultsCommunityPendingMutationStore(
            defaults: defaults,
            key: "pending"
        )
        await firstDraftStore.saveDraft(draft)
        await firstPendingStore.savePendingAttempt(attempt)

        let relaunchedDraftStore = UserDefaultsCommunityReplyDraftStore(
            defaults: defaults,
            key: "drafts"
        )
        let relaunchedPendingStore = UserDefaultsCommunityPendingMutationStore(
            defaults: defaults,
            key: "pending"
        )
        let restoredDraft = await relaunchedDraftStore.draft(for: 24)
        let restoredPending = await relaunchedPendingStore.pendingAttempts()
        XCTAssertEqual(restoredDraft, draft)
        XCTAssertEqual(restoredPending, [attempt])
    }

    func test_replyDraftStore_whenPersistedBytesAreUnreadable_quarantinesUntilExplicitReset() async throws {
        let suiteName = "CommunityCorruptReplyDraftTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "drafts"
        let unreadablePayload = Data("{not-a-reply-draft-archive".utf8)
        defaults.set(unreadablePayload, forKey: key)
        let store = UserDefaultsCommunityReplyDraftStore(defaults: defaults, key: key)

        let initialState = await store.draftState(for: 24)
        XCTAssertEqual(initialState, .quarantined)
        let quarantinedData = try XCTUnwrap(defaults.data(forKey: key))
        let quarantine = try JSONDecoder().decode(
            CommunityReplyDraftArchive.self,
            from: quarantinedData
        )
        XCTAssertEqual(quarantine.quarantinedPayload, unreadablePayload)

        let saveResult = await store.saveDraft(
            CommunityReplyDraft(topicID: 24, replyToPostNumber: 6, raw: "Do not overwrite")
        )
        let clearResult = await store.clearDraft(for: 24)
        XCTAssertEqual(saveResult, .quarantined)
        XCTAssertEqual(clearResult, .quarantined)
        XCTAssertEqual(defaults.data(forKey: key), quarantinedData)

        let didReset = await store.resetQuarantinedDrafts()
        let resetState = await store.draftState(for: 24)
        XCTAssertTrue(didReset)
        XCTAssertEqual(resetState, .empty)

        let replacement = CommunityReplyDraft(
            topicID: 24,
            replyToPostNumber: 6,
            raw: "Safe after explicit reset"
        )
        let replacementResult = await store.saveDraft(replacement)
        let restoredState = await store.draftState(for: 24)
        XCTAssertEqual(replacementResult, .stored)
        XCTAssertEqual(restoredState, .draft(replacement))
    }

    func test_replyDraftStore_whenLegacyDictionaryIsValid_restoresAndMigratesWithoutQuarantine() async throws {
        let suiteName = "CommunityLegacyReplyDraftTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "drafts"
        let legacyDraft = CommunityReplyDraft(
            topicID: 41,
            replyToPostNumber: 3,
            raw: "Legacy draft"
        )
        defaults.set(
            try JSONEncoder().encode([String(legacyDraft.topicID): legacyDraft]),
            forKey: key
        )
        let store = UserDefaultsCommunityReplyDraftStore(defaults: defaults, key: key)

        let restoredState = await store.draftState(for: legacyDraft.topicID)
        XCTAssertEqual(restoredState, .draft(legacyDraft))

        let secondDraft = CommunityReplyDraft(
            topicID: 42,
            replyToPostNumber: 8,
            raw: "New archive draft"
        )
        let saveResult = await store.saveDraft(secondDraft)
        let relaunched = UserDefaultsCommunityReplyDraftStore(defaults: defaults, key: key)
        let legacyStateAfterMigration = await relaunched.draftState(for: legacyDraft.topicID)
        let secondStateAfterMigration = await relaunched.draftState(for: secondDraft.topicID)
        XCTAssertEqual(saveResult, .stored)
        XCTAssertEqual(legacyStateAfterMigration, .draft(legacyDraft))
        XCTAssertEqual(secondStateAfterMigration, .draft(secondDraft))
    }

    func test_replyDraftStore_whenArchiveOrLegacyKeyDoesNotMatchTopicID_quarantinesPayload() async throws {
        let suiteName = "CommunityReplyDraftIdentityTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let archiveKey = "archive-drafts"
        let legacyKey = "legacy-drafts"
        let draft = CommunityReplyDraft(topicID: 41, replyToPostNumber: 3, raw: "Identity")
        let invalidArchiveData = try JSONEncoder().encode(
            CommunityReplyDraftArchive.active(["999": draft])
        )
        let invalidLegacyData = try JSONEncoder().encode(["999": draft])
        defaults.set(invalidArchiveData, forKey: archiveKey)
        defaults.set(invalidLegacyData, forKey: legacyKey)

        let archiveStore = UserDefaultsCommunityReplyDraftStore(
            defaults: defaults,
            key: archiveKey
        )
        let legacyStore = UserDefaultsCommunityReplyDraftStore(
            defaults: defaults,
            key: legacyKey
        )

        let archiveState = await archiveStore.draftState(for: draft.topicID)
        let legacyState = await legacyStore.draftState(for: draft.topicID)
        XCTAssertEqual(archiveState, .quarantined)
        XCTAssertEqual(legacyState, .quarantined)
        let archivedQuarantine = try JSONDecoder().decode(
            CommunityReplyDraftArchive.self,
            from: try XCTUnwrap(defaults.data(forKey: archiveKey))
        )
        let legacyQuarantine = try JSONDecoder().decode(
            CommunityReplyDraftArchive.self,
            from: try XCTUnwrap(defaults.data(forKey: legacyKey))
        )
        XCTAssertEqual(archivedQuarantine.quarantinedPayload, invalidArchiveData)
        XCTAssertEqual(legacyQuarantine.quarantinedPayload, invalidLegacyData)
    }

    func test_presentReplyComposer_whenDraftArchiveIsQuarantined_failsClosedUntilReset() async throws {
        let suiteName = "CommunityReplyDraftRecoveryViewModelTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "drafts"
        defaults.set(Data([0xFF, 0xD8, 0xFF]), forKey: key)
        let post = CommunityPost(
            id: 410,
            cookedHTML: "<p>Reply destination</p>",
            authorUsername: "fixture",
            postNumber: 4
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 81, title: "Quarantined draft", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(CommunityFixtureMutationRecorder()),
            replyDraftStore: UserDefaultsCommunityReplyDraftStore(defaults: defaults, key: key)
        )
        await sut.loadTopic(id: 81)

        await sut.presentReplyComposer(replyingTo: post)

        XCTAssertFalse(sut.isReplyComposerPresented)
        XCTAssertTrue(sut.isReplyDraftRecoveryPresented)
        XCTAssertEqual(sut.replyDraftRecoveryState, .quarantined)
        XCTAssertEqual(sut.replyDraft, "")
        XCTAssertNil(sut.replyDestinationPostNumber)

        await sut.resetQuarantinedReplyDrafts()
        await sut.presentReplyComposer(replyingTo: post)

        XCTAssertEqual(sut.replyDraftRecoveryState, .available)
        XCTAssertFalse(sut.isReplyDraftRecoveryPresented)
        XCTAssertTrue(sut.isReplyComposerPresented)
        XCTAssertEqual(sut.replyDestinationPostNumber, 4)
    }

    func test_updateReplyDraft_whenStorageCorruptsMidComposer_preservesMemoryAndPersistsOnlyAfterReset() async throws {
        let suiteName = "CommunityReplyDraftMidComposerCorruptionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "drafts"
        let post = CommunityPost(
            id: 412,
            cookedHTML: "<p>Reply destination</p>",
            authorUsername: "fixture",
            postNumber: 6
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 83, title: "Mid-composer corruption", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let store = UserDefaultsCommunityReplyDraftStore(defaults: defaults, key: key)
        let recorder = CommunityFixtureMutationRecorder()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(recorder),
            replyDraftStore: store
        )
        await sut.loadTopic(id: 83)
        await sut.presentReplyComposer(replyingTo: post)
        let unreadablePayload = Data("mid-composer-corruption".utf8)
        defaults.set(unreadablePayload, forKey: key)

        sut.updateReplyDraft("Keep this in memory", topicID: 83)
        await sut.dismissReplyComposer()

        XCTAssertEqual(sut.replyDraft, "Keep this in memory")
        XCTAssertTrue(sut.isReplyDraftLocked)
        XCTAssertEqual(sut.replyDraftRecoveryState, .quarantined)
        let quarantineData = try XCTUnwrap(defaults.data(forKey: key))
        let quarantine = try JSONDecoder().decode(
            CommunityReplyDraftArchive.self,
            from: quarantineData
        )
        XCTAssertEqual(quarantine.quarantinedPayload, unreadablePayload)

        await sut.submitReply()

        let recordedMutationsBeforeReset = await recorder.recordedMutations()
        XCTAssertTrue(sut.isReplySubmissionBlocked)
        XCTAssertTrue(recordedMutationsBeforeReset.isEmpty)

        await sut.resetQuarantinedReplyDrafts()

        let restoredState = await store.draftState(for: 83)
        XCTAssertFalse(sut.isReplyDraftLocked)
        XCTAssertEqual(sut.replyDraftRecoveryState, .available)
        XCTAssertEqual(
            restoredState,
            .draft(
                CommunityReplyDraft(
                    topicID: 83,
                    replyToPostNumber: 6,
                    raw: "Keep this in memory"
                )
            )
        )
    }

    func test_resetReplyDrafts_whenStoreClaimsResetButReadbackIsQuarantined_keepsUIBlocked() async {
        let post = CommunityPost(
            id: 413,
            cookedHTML: "<p>Reply destination</p>",
            authorUsername: "fixture",
            postNumber: 7
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 84, title: "Failed reset", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let store = NonResettingQuarantinedReplyDraftStore()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(CommunityFixtureMutationRecorder()),
            replyDraftStore: store
        )
        await sut.loadTopic(id: 84)
        await sut.presentReplyComposer(replyingTo: post)

        await sut.resetQuarantinedReplyDrafts()

        let resetCount = await store.resetCount()
        XCTAssertEqual(sut.replyDraftRecoveryState, .quarantined)
        XCTAssertTrue(sut.isReplyDraftRecoveryPresented)
        XCTAssertTrue(sut.isReplySubmissionBlocked)
        XCTAssertEqual(resetCount, 1)
    }

    func test_submitReply_whenRestoredRequestNotSentAndDraftArchiveIsQuarantined_blocksImmediateRetryUntilReset() async throws {
        let suiteName = "CommunityReplyDraftFrozenRecoveryTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "drafts"
        defaults.set(Data("corrupt ordinary draft".utf8), forKey: key)
        let post = CommunityPost(
            id: 411,
            cookedHTML: "<p>Reply destination</p>",
            authorUsername: "fixture",
            postNumber: 5
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 82, title: "Frozen reply", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let attempt = CommunityMutationAttempt(
            id: "frozen-reply",
            payload: .reply(topicID: 82, postNumber: 5, raw: "Exact pending payload"),
            createdAt: Date(timeIntervalSince1970: 94_000)
        )
        let pendingStore = InMemoryCommunityPendingMutationStore()
        await pendingStore.savePendingMutationRecord(
            CommunityPendingMutationRecord(attempt: attempt, recovery: .requestNotSent)
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(recorder),
            replyDraftStore: UserDefaultsCommunityReplyDraftStore(defaults: defaults, key: key),
            pendingMutationStore: pendingStore
        )
        await sut.loadTopic(id: 82)

        await sut.presentReplyComposer(replyingTo: post)

        XCTAssertTrue(sut.isReplyComposerPresented)
        XCTAssertEqual(sut.replyDraft, "Exact pending payload")
        XCTAssertEqual(sut.replyDestinationPostNumber, 5)
        XCTAssertEqual(sut.replyDraftRecoveryState, .available)
        XCTAssertFalse(sut.isReplyDraftRecoveryPresented)
        let recordsBeforeQuarantine = await recorder.recordedMutations()
        XCTAssertTrue(recordsBeforeQuarantine.isEmpty)

        await sut.submitReply()

        let recordsWhileQuarantined = await recorder.recordedMutations()
        XCTAssertEqual(sut.replyDraftRecoveryState, .quarantined)
        XCTAssertTrue(sut.isReplySubmissionBlocked)
        XCTAssertTrue(recordsWhileQuarantined.isEmpty)

        await sut.resetQuarantinedReplyDrafts()
        await sut.submitReply()

        let retriedAttempts = (await recorder.recordedMutations()).map(\.attempt)
        XCTAssertEqual(retriedAttempts.map(\.id), ["frozen-reply"])
        XCTAssertEqual(
            retriedAttempts.map(\.payload),
            [.reply(topicID: 82, postNumber: 5, raw: "Exact pending payload")]
        )
    }

    func test_submitReply_whenPendingDraftSaveQuarantines_blocksRacingDispatchUntilReset() async {
        let now = Date(timeIntervalSince1970: 94_100)
        let post = CommunityPost(
            id: 415,
            cookedHTML: "<p>Racing reply destination</p>",
            authorUsername: "fixture",
            postNumber: 9
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 86, title: "Racing draft quarantine", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let draftStore = SuspendingQuarantinedCommunityReplyDraftStore()
        let recorder = CommunityFixtureMutationRecorder()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now),
            mutationAccess: .fixture(recorder),
            replyDraftStore: draftStore,
            pendingMutationStore: InMemoryCommunityPendingMutationStore(),
            mutationIDProvider: { "racing-reply" }
        )
        await sut.loadTopic(id: 86)
        await sut.presentReplyComposer(replyingTo: post)
        sut.updateReplyDraft("Exact racing payload", topicID: 86)
        await draftStore.waitUntilFirstSaveSuspends()

        let submission = Task { await sut.submitReply() }
        await Task.yield()
        await draftStore.releaseFirstSaveAsQuarantined()
        await submission.value

        let recordsWhileQuarantined = await recorder.recordedMutations()
        XCTAssertEqual(sut.replyDraftRecoveryState, .quarantined)
        XCTAssertTrue(sut.isReplySubmissionBlocked)
        XCTAssertTrue(recordsWhileQuarantined.isEmpty)

        await sut.resetQuarantinedReplyDrafts()
        await sut.submitReply()

        let attempts = (await recorder.recordedMutations()).map(\.attempt)
        XCTAssertEqual(attempts.map(\.id), ["racing-reply"])
        XCTAssertEqual(
            attempts.map(\.payload),
            [.reply(topicID: 86, postNumber: 9, raw: "Exact racing payload")]
        )
        XCTAssertEqual(attempts.map(\.createdAt), [now])
    }

    func test_submitReply_whenDraftQuarantinesWhileJournalIsSuspended_preservesExactRequestNotSentRetry() async {
        let now = Date(timeIntervalSince1970: 94_200)
        let originalRaw = "Exact post-journal payload"
        let post = CommunityPost(
            id: 416,
            cookedHTML: "<p>Post-journal reply destination</p>",
            authorUsername: "fixture",
            postNumber: 10
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 87, title: "Post-journal quarantine", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let draftStore = TriggerableQuarantinedCommunityReplyDraftStore()
        let pendingStore = SuspendingCommunityPendingMutationStore()
        let recorder = CommunityFixtureMutationRecorder()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now),
            mutationAccess: .fixture(recorder),
            replyDraftStore: draftStore,
            pendingMutationStore: pendingStore,
            mutationIDProvider: { "post-journal-reply" }
        )
        await sut.loadTopic(id: 87)
        await sut.presentReplyComposer(replyingTo: post)
        sut.updateReplyDraft(originalRaw, topicID: 87)
        await sut.persistReplyDraft()
        await draftStore.quarantineNextSave()

        let submission = Task { await sut.submitReply() }
        await pendingStore.waitUntilFirstJournalSuspends()
        sut.updateReplyDraft("Racing edit must not replace the frozen reply", topicID: 87)
        await sut.persistReplyDraft()
        await pendingStore.releaseFirstJournal()
        await submission.value

        let expectedAttempt = CommunityMutationAttempt(
            id: "post-journal-reply",
            payload: .reply(topicID: 87, postNumber: 10, raw: originalRaw),
            createdAt: now
        )
        let recordsBeforeReset = await pendingStore.pendingMutationState()
        let mutationsBeforeReset = await recorder.recordedMutations()
        XCTAssertTrue(mutationsBeforeReset.isEmpty)
        XCTAssertEqual(
            recordsBeforeReset,
            .records([
                CommunityPendingMutationRecord(
                    attempt: expectedAttempt,
                    recovery: .requestNotSent
                )
            ])
        )
        XCTAssertEqual(sut.replyMutationState, .offline(expectedAttempt))
        XCTAssertEqual(sut.replyDestinationPostNumber, 10)
        XCTAssertEqual(sut.replyDraft, originalRaw)

        await sut.resetQuarantinedReplyDrafts()

        let restoredDraftState = await draftStore.draftState(for: 87)
        XCTAssertEqual(
            restoredDraftState,
            .draft(
                CommunityReplyDraft(
                    topicID: 87,
                    replyToPostNumber: 10,
                    raw: originalRaw
                )
            )
        )
        await sut.submitReply()

        let attempts = (await recorder.recordedMutations()).map(\.attempt)
        let finalPendingState = await pendingStore.pendingMutationState()
        XCTAssertEqual(attempts, [expectedAttempt])
        XCTAssertEqual(finalPendingState, .records([]))
    }

    func test_pendingMutationStore_whenLegacyAttemptOnlyRecordRestores_preservesAmbiguousRecovery() async throws {
        let suiteName = "CommunityLegacyPendingMutationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "pending"
        let attempt = CommunityMutationAttempt(
            id: "legacy-attempt",
            payload: .like(postID: 141),
            createdAt: Date(timeIntervalSince1970: 90_000)
        )
        defaults.set(
            try JSONEncoder().encode([attempt.id: attempt]),
            forKey: key
        )

        let store = UserDefaultsCommunityPendingMutationStore(defaults: defaults, key: key)

        let records = await store.pendingMutationRecords()
        XCTAssertEqual(
            records,
            [CommunityPendingMutationRecord(attempt: attempt, recovery: .ambiguous)]
        )
    }

    func test_pendingMutationStore_whenBytesAreUnreadable_quarantinesAndBlocksWritesUntilReset() async throws {
        let suiteName = "CommunityPendingMutationCorruptionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "pending"
        let unreadablePayload = Data("not-a-pending-mutation-ledger".utf8)
        defaults.set(unreadablePayload, forKey: key)
        let store = UserDefaultsCommunityPendingMutationStore(defaults: defaults, key: key)
        let attempt = CommunityMutationAttempt(
            id: "must-not-overwrite",
            payload: .unlike(postID: 141),
            createdAt: Date(timeIntervalSince1970: 90_100)
        )
        let record = CommunityPendingMutationRecord(attempt: attempt, recovery: .requestNotSent)

        let initialState = await store.pendingMutationState()
        let quarantinedData = try XCTUnwrap(defaults.data(forKey: key))
        let saveResult = await store.savePendingMutationRecord(record)
        let clearResult = await store.clearPendingAttempt(id: attempt.id)

        XCTAssertEqual(initialState, .quarantined)
        XCTAssertEqual(saveResult, .quarantined)
        XCTAssertEqual(clearResult, .quarantined)
        XCTAssertEqual(defaults.data(forKey: key), quarantinedData)
        let archive = try JSONDecoder().decode(
            CommunityPendingMutationArchive.self,
            from: quarantinedData
        )
        XCTAssertEqual(archive.quarantinedPayload, unreadablePayload)

        let didReset = await store.resetQuarantinedPendingMutations()
        let resetState = await store.pendingMutationState()
        let replacementResult = await store.savePendingMutationRecord(record)
        let replacementState = await store.pendingMutationState()
        XCTAssertTrue(didReset)
        XCTAssertEqual(resetState, .records([]))
        XCTAssertEqual(replacementResult, .stored)
        XCTAssertEqual(replacementState, .records([record]))
    }

    func test_mutationActions_whenPendingLedgerIsQuarantined_blockEveryDispatchUntilReset() async throws {
        let suiteName = "CommunityPendingMutationDispatchBlockTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "pending"
        defaults.set(Data("corrupt-ledger".utf8), forKey: key)
        let post = CommunityPost(
            id: 414,
            cookedHTML: "<p>Actions</p>",
            authorUsername: "fixture",
            postNumber: 8,
            canLike: true,
            isLiked: false,
            canBookmark: true,
            isBookmarked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 85, title: "Blocked ledger", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            mutationAccess: .fixture(recorder),
            replyDraftStore: InMemoryCommunityReplyDraftStore(),
            pendingMutationStore: UserDefaultsCommunityPendingMutationStore(
                defaults: defaults,
                key: key
            )
        )
        await sut.loadTopic(id: 85)
        await sut.presentReplyComposer(replyingTo: post)
        sut.updateReplyDraft("Never dispatch", topicID: 85)

        await sut.submitReply()
        await sut.toggleLike(for: post)
        await sut.toggleBookmark(for: post)

        let recordedMutations = await recorder.recordedMutations()
        XCTAssertTrue(sut.isCommunityMutationPersistenceBlocked)
        XCTAssertTrue(sut.isPendingMutationRecoveryPresented)
        XCTAssertTrue(recordedMutations.isEmpty)

        await sut.resetQuarantinedPendingMutations()
        await sut.toggleLike(for: post)

        let mutationsAfterReset = await recorder.recordedMutations()
        XCTAssertFalse(sut.isCommunityMutationPersistenceBlocked)
        XCTAssertFalse(sut.isPendingMutationRecoveryPresented)
        XCTAssertEqual(mutationsAfterReset.map(\.attempt.payload), [.like(postID: 414)])
    }

    func test_unlikeRateLimit_relaunchRestoresAbsoluteDeadlineAndRetriesExactAttemptAtBoundary() async throws {
        let suiteName = "CommunityDurableRateLimitTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let pendingKey = "pending"
        let now = Date(timeIntervalSince1970: 91_000)
        let retryAt = now.addingTimeInterval(3)
        let clock = MutableCommunityClock(now: now)
        let post = CommunityPost(
            id: 142,
            cookedHTML: "<p>Liked post</p>",
            authorUsername: "fixture",
            postNumber: 1,
            likeCount: 4,
            canLike: true,
            isLiked: true
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 31, title: "Rate-limited unlike", postsCount: 1),
            posts: [post]
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder(
            scriptedOutcomes: [.failed(.rateLimited(retryAfter: 3))]
        )
        let pending = UserDefaultsCommunityPendingMutationStore(
            defaults: defaults,
            key: pendingKey
        )
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            mutationAccess: .fixture(recorder),
            pendingMutationStore: pending,
            mutationIDProvider: { "durable-unlike" }
        )
        await initial?.loadTopic(id: 31)
        await initial?.toggleLike(for: post)
        initial = nil

        let relaunchedPending = UserDefaultsCommunityPendingMutationStore(
            defaults: defaults,
            key: pendingKey
        )
        let relaunched = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: clock,
            mutationAccess: .fixture(recorder),
            pendingMutationStore: relaunchedPending,
            mutationIDProvider: { "must-not-create-another-id" }
        )
        await relaunched.loadTopic(id: 31)
        XCTAssertEqual(
            relaunched.postActionState(for: post).likeMutationState,
            .rateLimited(
                CommunityMutationAttempt(
                    id: "durable-unlike",
                    payload: .unlike(postID: 142),
                    createdAt: now
                ),
                retryAt: retryAt
            )
        )

        await relaunched.toggleLike(for: post)
        let earlyRecords = await recorder.recordedMutations()
        XCTAssertEqual(earlyRecords.count, 1)

        clock.now = retryAt
        await relaunched.toggleLike(for: post)

        let attempts = (await recorder.recordedMutations()).map(\.attempt)
        XCTAssertEqual(attempts.map(\.id), ["durable-unlike", "durable-unlike"])
        XCTAssertEqual(attempts.map(\.payload), [.unlike(postID: 142), .unlike(postID: 142)])
        let finalPendingAttempts = await relaunchedPending.pendingAttempts()
        XCTAssertEqual(finalPendingAttempts, [])
    }

    func test_unlike_whenInitialJournalSuspends_suppressesDuplicateDispatch() async {
        let now = Date(timeIntervalSince1970: 91_500)
        let post = CommunityPost(
            id: 417,
            cookedHTML: "<p>Liked once</p>",
            authorUsername: "fixture",
            postNumber: 1,
            likeCount: 5,
            canLike: true,
            isLiked: true
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 88, title: "Owned unlike", postsCount: 1),
            posts: [post]
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder()
        let pending = SuspendingCommunityPendingMutationStore()
        var mutationIDs = ["owned-unlike", "duplicate-unlike"]
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now),
            mutationAccess: .fixture(recorder),
            pendingMutationStore: pending,
            mutationIDProvider: { mutationIDs.removeFirst() }
        )
        await sut.loadTopic(id: 88)

        let first = Task { await sut.toggleLike(for: post) }
        await pending.waitUntilFirstJournalSuspends()
        await sut.toggleLike(for: post)
        await pending.releaseFirstJournal()
        await first.value

        let attempts = (await recorder.recordedMutations()).map(\.attempt)
        XCTAssertEqual(attempts.map(\.id), ["owned-unlike"])
        XCTAssertEqual(attempts.map(\.payload), [.unlike(postID: 417)])
        XCTAssertFalse(sut.postActionState(for: post).isLiked)
        XCTAssertEqual(sut.postActionState(for: post).likeCount, 4)
    }

    func test_unlike_whenRetryJournalQuarantines_restoresExactPriorStateWithoutDispatch() async {
        let now = Date(timeIntervalSince1970: 91_750)
        let post = CommunityPost(
            id: 419,
            cookedHTML: "<p>Retry one unlike</p>",
            authorUsername: "fixture",
            postNumber: 1,
            likeCount: 6,
            canLike: true,
            isLiked: true
        )
        let attempt = CommunityMutationAttempt(
            id: "quarantined-unlike",
            payload: .unlike(postID: 419),
            createdAt: now
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 90, title: "Quarantined unlike", postsCount: 1),
            posts: [post]
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder()
        let pending = ReadThenQuarantiningCommunityPendingMutationStore(
            record: CommunityPendingMutationRecord(
                attempt: attempt,
                recovery: .requestNotSent
            )
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now.addingTimeInterval(10)),
            mutationAccess: .fixture(recorder),
            pendingMutationStore: pending,
            mutationIDProvider: { "must-not-create-another-id" }
        )
        await sut.loadTopic(id: 90)
        let priorState = sut.postActionState(for: post).likeMutationState

        await sut.toggleLike(for: post)

        let recordedMutations = await recorder.recordedMutations()
        let pendingState = await pending.pendingMutationState()
        XCTAssertEqual(priorState, .offline(attempt))
        XCTAssertEqual(sut.postActionState(for: post).likeMutationState, priorState)
        XCTAssertTrue(sut.isCommunityMutationPersistenceBlocked)
        XCTAssertTrue(recordedMutations.isEmpty)
        XCTAssertEqual(
            pendingState,
            .records([
                CommunityPendingMutationRecord(
                    attempt: attempt,
                    recovery: .requestNotSent
                )
            ])
        )
    }

    func test_unbookmarkRequestNotSent_relaunchRestoresOfflineAndRetriesExactTarget() async {
        let now = Date(timeIntervalSince1970: 92_000)
        let post = CommunityPost(
            id: 143,
            cookedHTML: "<p>Bookmarked post</p>",
            authorUsername: "fixture",
            postNumber: 1,
            canBookmark: true,
            isBookmarked: true,
            bookmarkID: 714
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 32, title: "Offline unbookmark", postsCount: 1),
            posts: [post]
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder(
            scriptedOutcomes: [.failed(.requestNotSent)]
        )
        let pending = InMemoryCommunityPendingMutationStore()
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now),
            mutationAccess: .fixture(recorder),
            pendingMutationStore: pending,
            mutationIDProvider: { "durable-unbookmark" }
        )
        await initial?.loadTopic(id: 32)
        await initial?.toggleBookmark(for: post)
        initial = nil

        let relaunched = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now.addingTimeInterval(30)),
            mutationAccess: .fixture(recorder),
            pendingMutationStore: pending,
            mutationIDProvider: { "must-not-create-another-id" }
        )
        await relaunched.loadTopic(id: 32)
        XCTAssertEqual(
            relaunched.postActionState(for: post).bookmarkMutationState,
            .offline(
                CommunityMutationAttempt(
                    id: "durable-unbookmark",
                    payload: .unbookmark(postID: 143, bookmarkID: 714),
                    createdAt: now
                )
            )
        )

        await relaunched.toggleBookmark(for: post)

        let attempts = (await recorder.recordedMutations()).map(\.attempt)
        XCTAssertEqual(attempts.map(\.id), ["durable-unbookmark", "durable-unbookmark"])
        XCTAssertEqual(
            attempts.map(\.payload),
            [
                .unbookmark(postID: 143, bookmarkID: 714),
                .unbookmark(postID: 143, bookmarkID: 714)
            ]
        )
        let finalPendingAttempts = await pending.pendingAttempts()
        XCTAssertEqual(finalPendingAttempts, [])
    }

    func test_unbookmark_whenCancelledBeforeDispatchAndTopicInvalidates_restoresExactSafeRetry() async {
        let now = Date(timeIntervalSince1970: 92_250)
        let post = CommunityPost(
            id: 418,
            cookedHTML: "<p>Bookmarked once</p>",
            authorUsername: "fixture",
            postNumber: 1,
            canBookmark: true,
            isBookmarked: true,
            bookmarkID: 715
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 89, title: "Cancelled unbookmark", postsCount: 1),
            posts: [post]
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder()
        let pending = SuspendingCommunityPendingMutationStore()
        let initial = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now),
            mutationAccess: .fixture(recorder),
            pendingMutationStore: pending,
            mutationIDProvider: { "cancelled-unbookmark" }
        )
        await initial.loadTopic(id: 89)

        let removal = Task { await initial.toggleBookmark(for: post) }
        await pending.waitUntilFirstJournalSuspends()
        await initial.loadTopic(id: 999)
        removal.cancel()
        await pending.releaseFirstJournal()
        await removal.value

        let requestsBeforeRelaunch = await recorder.recordedMutations()
        let persistedAfterCancellation = await pending.pendingMutationState()
        XCTAssertTrue(requestsBeforeRelaunch.isEmpty)
        XCTAssertNil(initial.postActionStates[post.id])
        XCTAssertEqual(
            persistedAfterCancellation,
            .records([
                CommunityPendingMutationRecord(
                    attempt: CommunityMutationAttempt(
                        id: "cancelled-unbookmark",
                        payload: .unbookmark(postID: 418, bookmarkID: 715),
                        createdAt: now
                    ),
                    recovery: .requestNotSent
                )
            ])
        )
        let relaunched = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now.addingTimeInterval(30)),
            mutationAccess: .fixture(recorder),
            pendingMutationStore: pending,
            mutationIDProvider: { "must-not-create-another-id" }
        )
        await relaunched.loadTopic(id: 89)
        XCTAssertEqual(
            relaunched.postActionState(for: post).bookmarkMutationState,
            .offline(
                CommunityMutationAttempt(
                    id: "cancelled-unbookmark",
                    payload: .unbookmark(postID: 418, bookmarkID: 715),
                    createdAt: now
                )
            )
        )

        await relaunched.toggleBookmark(for: post)

        let attempts = (await recorder.recordedMutations()).map(\.attempt)
        XCTAssertEqual(attempts.map(\.id), ["cancelled-unbookmark"])
        XCTAssertEqual(
            attempts.map(\.payload),
            [.unbookmark(postID: 418, bookmarkID: 715)]
        )
        XCTAssertFalse(relaunched.postActionState(for: post).isBookmarked)
        XCTAssertNil(relaunched.postActionState(for: post).bookmarkID)
        let pendingStateAfterRetry = await pending.pendingMutationState()
        XCTAssertEqual(pendingStateAfterRetry, .records([]))
    }

    func test_unbookmark_whenCancelledAtWriterHandoff_neverBeginsDispatchAndIsSafelyRetryable() async {
        let now = Date(timeIntervalSince1970: 92_375)
        let post = CommunityPost(
            id: 420,
            cookedHTML: "<p>Cancel at boundary</p>",
            authorUsername: "fixture",
            postNumber: 1,
            canBookmark: true,
            isBookmarked: true,
            bookmarkID: 716
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 91, title: "Dispatch handoff", postsCount: 1),
            posts: [post]
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let writer = HeldCommunityMutationDispatchWriter()
        let pending = InMemoryCommunityPendingMutationStore()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now),
            mutationAccess: .authenticated(writer),
            pendingMutationStore: pending,
            mutationIDProvider: { "handoff-unbookmark" }
        )
        await sut.loadTopic(id: 91)

        let removal = Task { await sut.toggleBookmark(for: post) }
        await writer.waitUntilDispatchHandoff()
        removal.cancel()
        await writer.releaseDispatchHandoff()
        await removal.value

        let attempt = CommunityMutationAttempt(
            id: "handoff-unbookmark",
            payload: .unbookmark(postID: 420, bookmarkID: 716),
            createdAt: now
        )
        let dispatchedAttempts = await writer.dispatchedAttempts()
        let pendingState = await pending.pendingMutationState()
        XCTAssertEqual(dispatchedAttempts, [])
        XCTAssertEqual(
            sut.postActionState(for: post).bookmarkMutationState,
            .offline(attempt)
        )
        XCTAssertEqual(
            pendingState,
            .records([
                CommunityPendingMutationRecord(
                    attempt: attempt,
                    recovery: .requestNotSent
                )
            ])
        )
    }

    func test_unbookmark_whenAcceptedAfterTopicInvalidation_clearsPendingWithoutStalePublication() async {
        let now = Date(timeIntervalSince1970: 92_450)
        let post = CommunityPost(
            id: 421,
            cookedHTML: "<p>Accepted after navigation</p>",
            authorUsername: "fixture",
            postNumber: 1,
            canBookmark: true,
            isBookmarked: true,
            bookmarkID: 717
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 92, title: "Accepted invalidation", postsCount: 1),
            posts: [post]
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let writer = HeldSuccessfulCommunityMutationWriter()
        let pending = InMemoryCommunityPendingMutationStore()
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now),
            mutationAccess: .authenticated(writer),
            pendingMutationStore: pending,
            mutationIDProvider: { "accepted-unbookmark" }
        )
        await sut.loadTopic(id: 92)

        let removal = Task { await sut.toggleBookmark(for: post) }
        await writer.waitUntilDispatchBegins()
        await sut.loadTopic(id: 999)
        await writer.releaseAcceptedResponse()
        await removal.value

        let expected = CommunityMutationAttempt(
            id: "accepted-unbookmark",
            payload: .unbookmark(postID: 421, bookmarkID: 717),
            createdAt: now
        )
        let dispatchedAttempts = await writer.dispatchedAttempts()
        let pendingState = await pending.pendingMutationState()
        XCTAssertEqual(dispatchedAttempts, [expected])
        XCTAssertEqual(pendingState, .records([]))
        XCTAssertNil(sut.postActionStates[post.id])
    }

    func test_replyRequestNotSent_relaunchRestoresOfflineDraftAndRetriesExactDestination() async {
        let now = Date(timeIntervalSince1970: 92_500)
        let post = CommunityPost(
            id: 145,
            cookedHTML: "<p>Reply destination</p>",
            authorUsername: "fixture",
            postNumber: 6
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 34, title: "Offline reply", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder(
            scriptedOutcomes: [.failed(.requestNotSent)]
        )
        let drafts = InMemoryCommunityReplyDraftStore()
        let pending = InMemoryCommunityPendingMutationStore()
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now),
            mutationAccess: .fixture(recorder),
            replyDraftStore: drafts,
            pendingMutationStore: pending,
            mutationIDProvider: { "durable-reply" }
        )
        await initial?.loadTopic(id: 34)
        await initial?.presentReplyComposer(replyingTo: post)
        initial?.updateReplyDraft("Exact offline reply", topicID: 34)
        await initial?.submitReply()
        initial = nil

        let relaunched = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now.addingTimeInterval(30)),
            mutationAccess: .fixture(recorder),
            replyDraftStore: drafts,
            pendingMutationStore: pending,
            mutationIDProvider: { "must-not-create-another-id" }
        )
        await relaunched.loadTopic(id: 34)

        XCTAssertEqual(
            relaunched.replyMutationState,
            .offline(
                CommunityMutationAttempt(
                    id: "durable-reply",
                    payload: .reply(
                        topicID: 34,
                        postNumber: 6,
                        raw: "Exact offline reply"
                    ),
                    createdAt: now
                )
            )
        )
        XCTAssertEqual(relaunched.replyDraft, "Exact offline reply")
        XCTAssertEqual(relaunched.replyDestinationPostNumber, 6)

        await relaunched.submitReply()

        let attempts = (await recorder.recordedMutations()).map(\.attempt)
        XCTAssertEqual(attempts.map(\.id), ["durable-reply", "durable-reply"])
        XCTAssertEqual(
            attempts.map(\.payload),
            [
                .reply(topicID: 34, postNumber: 6, raw: "Exact offline reply"),
                .reply(topicID: 34, postNumber: 6, raw: "Exact offline reply")
            ]
        )
        XCTAssertEqual(relaunched.replyDraft, "")
        let finalDraft = await drafts.draft(for: 34)
        let finalPendingAttempts = await pending.pendingAttempts()
        XCTAssertNil(finalDraft)
        XCTAssertEqual(finalPendingAttempts, [])
    }

    func test_reconciliationNotAccepted_relaunchRestoresExplicitRetryWithoutAutoSubmitting() async {
        let now = Date(timeIntervalSince1970: 93_000)
        let post = CommunityPost(
            id: 144,
            cookedHTML: "<p>Uncertain like</p>",
            authorUsername: "fixture",
            postNumber: 1,
            canLike: true,
            isLiked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 33, title: "Reconciled like", postsCount: 1),
            posts: [post]
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder(
            scriptedOutcomes: [.failed(.responseLost)]
        )
        let pending = InMemoryCommunityPendingMutationStore()
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now),
            mutationAccess: .fixture(recorder),
            pendingMutationStore: pending,
            mutationIDProvider: { "durable-like" }
        )
        await initial?.loadTopic(id: 33)
        await initial?.toggleLike(for: post)
        await initial?.reconcileLikeMutation(for: post)
        initial = nil

        let relaunched = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: MutableCommunityClock(now: now.addingTimeInterval(30)),
            mutationAccess: .fixture(recorder),
            pendingMutationStore: pending,
            mutationIDProvider: { "must-not-create-another-id" }
        )
        await relaunched.loadTopic(id: 33)

        let restoredState = relaunched.postActionState(for: post).likeMutationState
        guard case .retryable(let restored, _) = restoredState else {
            return XCTFail("Expected explicit safe retry after a not-accepted reconciliation")
        }
        XCTAssertEqual(restored.id, "durable-like")
        XCTAssertEqual(restored.payload, .like(postID: 144))
        let recordsBeforeRetry = await recorder.recordedMutations()
        XCTAssertEqual(recordsBeforeRetry.count, 1)

        await relaunched.toggleLike(for: post)

        let attempts = (await recorder.recordedMutations()).map(\.attempt)
        XCTAssertEqual(attempts.map(\.id), ["durable-like", "durable-like"])
        XCTAssertEqual(attempts.map(\.payload), [.like(postID: 144), .like(postID: 144)])
        let finalPendingAttempts = await pending.pendingAttempts()
        XCTAssertEqual(finalPendingAttempts, [])
    }

    func test_mutationRateLimit_wallClockDeadlineMakesRetryReachableWithoutAnotherStateChange() async {
        let now = Date(timeIntervalSince1970: 80_000)
        let post = CommunityPost(
            id: 140,
            cookedHTML: "<p>Rate limit</p>",
            authorUsername: "fixture",
            postNumber: 1,
            canLike: true,
            isLiked: false
        )
        let detail = CommunityTopicDetail(
            topic: CommunityTopic(id: 25, title: "Rate limit", postsCount: 1),
            posts: [post],
            canReply: true
        )
        let repository = CommunityWriteRepositoryStub(detail: detail)
        let recorder = CommunityFixtureMutationRecorder(
            scriptedOutcomes: [.failed(.rateLimited(retryAfter: 3))]
        )
        let sut = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            clock: WallAdvancingCommunityClock(now: now),
            mutationAccess: .fixture(recorder),
            mutationIDProvider: { "rate-like" }
        )
        await sut.loadTopic(id: 25)
        await sut.toggleLike(for: post)
        let state = sut.postActionState(for: post).likeMutationState

        XCTAssertFalse(sut.canRetryMutation(atWallClockDate: now.addingTimeInterval(2), state: state))
        XCTAssertTrue(sut.canRetryMutation(atWallClockDate: now.addingTimeInterval(3), state: state))
    }

    func test_handoffOnly_whenNativeActionsAreInvoked_neverReadsRepository() async {
        let repository = CountingCommunityReadRepository()
        let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: false)

        await sut.load()
        await sut.retry()
        await sut.showLatest()
        sut.showCategories()
        sut.showSearch()
        sut.searchQuery = "query"
        await sut.search()
        await sut.selectSearchScope(.users)
        await sut.selectCategory(CommunityCategory(id: 1, name: "Category"))
        await sut.loadTopic(id: 1)
        await sut.loadMoreTopics()
        await sut.loadMorePosts()
        let readCallCount = await repository.readCallCount()

        XCTAssertEqual(sut.state, .handoffOnly)
        XCTAssertEqual(readCallCount, 0)
    }

    func test_load_whenRepositoryFails_mapsActionableReadFailures() async {
        let failures: [(DiscourseError, CommunityHubViewModel.State)] = [
            (DiscourseError.unauthorized, .signedOut),
            (DiscourseError.transport, .offline),
            (DiscourseError.server(statusCode: 503), .serverError(statusCode: 503)),
            (DiscourseError.rateLimited(retryAfter: 30), .rateLimited(retryAfter: 30)),
            (DiscourseError.permissionDenied, .permissionDenied),
            (DiscourseError.server(statusCode: 404), .unavailable),
            (DiscourseError.decodeFailure, .malformed),
            (DiscourseError.invalidResponse, .malformed)
        ]

        for (error, expectedState) in failures {
            let repository = CommunityReadRepositoryStub(readError: error)
            let sut = CommunityHubViewModel(repository: repository, loadsNativePreview: true)

            await sut.load()

            XCTAssertEqual(sut.state, expectedState)
        }
    }

    func test_topicCreationValidation_preservesExactInternalWhitespaceAndOptionalCategory() async throws {
        let recorder = CommunityFixtureTopicCreationRecorder()
        let draftStore = InMemoryCommunityTopicDraftStore()
        let transactionStore = InMemoryCommunityTopicCreationTransactionStore()
        let sut = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true,
            topicCreationAccess: .fixture(recorder),
            topicDraftStore: draftStore,
            topicCreationTransactionStore: transactionStore,
            topicMutationIDProvider: { "topic-stable-id" }
        )
        let topicCreation = sut.topicCreation
        await topicCreation.present(selectedCategoryID: nil, availableCategories: [])

        topicCreation.updateTitle(" \n ")
        topicCreation.updateBody("Body")
        XCTAssertEqual(topicCreation.validationMessage, "Enter a topic title.")
        await topicCreation.submit()
        let recordsBeforeValidSubmission = await recorder.recordedTopicMutations()
        XCTAssertTrue(recordsBeforeValidSubmission.isEmpty)

        topicCreation.updateTitle("  Exact  title  ")
        topicCreation.updateBody("First line\n\n  Second line")
        topicCreation.updateCategory(nil)
        await topicCreation.submit()

        let validSubmissionRecords = await recorder.recordedTopicMutations()
        let record = try XCTUnwrap(validSubmissionRecords.first)
        XCTAssertEqual(record.attempt.id, "topic-stable-id")
        XCTAssertEqual(record.attempt.title, "  Exact  title  ")
        XCTAssertEqual(record.attempt.rawBody, "First line\n\n  Second line")
        XCTAssertNil(record.attempt.categoryID)
        XCTAssertEqual(topicCreation.state.createdTopic?.id, 201)
        let persistedDraftAfterSuccess = try await draftStore.loadDraft()
        let persistedTransactionAfterSuccess = try await transactionStore.loadTransaction()
        XCTAssertNil(persistedDraftAfterSuccess)
        XCTAssertNil(persistedTransactionAfterSuccess)
    }

    func test_topicCreationDraft_cancelReconstructionCategoryCarryAndExplicitDiscard() async throws {
        let category = CommunityCategory(id: 7, name: "Japanese Language")
        let draftStore = InMemoryCommunityTopicDraftStore()
        var initial: CommunityHubViewModel? = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(categories: [category]),
            loadsNativePreview: true,
            topicCreationAccess: .fixture(CommunityFixtureTopicCreationRecorder()),
            topicDraftStore: draftStore
        )
        await initial?.load()
        await initial?.selectCategory(category)
        await initial?.topicCreation.present(
            selectedCategoryID: initial?.selectedCategory?.id,
            availableCategories: initial?.categories ?? []
        )
        XCTAssertEqual(initial?.topicCreation.draft.categoryID, category.id)
        initial?.topicCreation.updateTitle("Saved title")
        initial?.topicCreation.updateBody("Saved body")
        await initial?.topicCreation.dismiss()
        initial = nil

        let restored = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(categories: [category]),
            loadsNativePreview: true,
            topicCreationAccess: .fixture(CommunityFixtureTopicCreationRecorder()),
            topicDraftStore: draftStore
        )
        await restored.topicCreation.present(selectedCategoryID: nil, availableCategories: [category])
        XCTAssertEqual(
            restored.topicCreation.draft,
            CommunityTopicDraft(title: "Saved title", rawBody: "Saved body", categoryID: 7)
        )

        await restored.topicCreation.discardDraft()
        let discardedDraft = try await draftStore.loadDraft()
        XCTAssertNil(discardedDraft)
        XCTAssertFalse(restored.topicCreation.isPresented)
    }

    func test_topicCreation_rateLimitFreezesPayloadSuppressesDuplicateAndRestoresDeadline() async throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let clock = MutableCommunityClock(now: now)
        let recorder = CommunityFixtureTopicCreationRecorder(
            scriptedOutcomes: [.failed(.rateLimited(retryAfter: 3))]
        )
        let transactionStore = InMemoryCommunityTopicCreationTransactionStore()
        let sut = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true,
            clock: clock,
            topicCreationAccess: .fixture(recorder),
            topicDraftStore: InMemoryCommunityTopicDraftStore(),
            topicCreationTransactionStore: transactionStore,
            topicMutationIDProvider: { "rate-topic" }
        )
        let topicCreation = sut.topicCreation
        await topicCreation.present(selectedCategoryID: nil, availableCategories: [])
        topicCreation.updateTitle("Frozen title")
        topicCreation.updateBody("Frozen body")

        await topicCreation.submit()
        topicCreation.updateTitle("Changed after freeze")
        await topicCreation.submit()

        let retryAt = now.addingTimeInterval(3)
        XCTAssertEqual(
            topicCreation.state,
            .rateLimited(
                CommunityTopicCreationAttempt(
                    id: "rate-topic",
                    title: "Frozen title",
                    rawBody: "Frozen body",
                    categoryID: nil,
                    createdAt: now
                ),
                retryAt: retryAt
            )
        )
        XCTAssertEqual(topicCreation.draft.title, "Frozen title")
        let initialRateLimitedRecords = await recorder.recordedTopicMutations()
        XCTAssertEqual(initialRateLimitedRecords.count, 1)

        let reconstructed = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true,
            clock: clock,
            topicCreationAccess: .fixture(recorder),
            topicDraftStore: InMemoryCommunityTopicDraftStore(),
            topicCreationTransactionStore: transactionStore
        )
        await reconstructed.topicCreation.present(selectedCategoryID: nil, availableCategories: [])
        XCTAssertEqual(reconstructed.topicCreation.state, topicCreation.state)

        clock.now = retryAt
        await reconstructed.topicCreation.submit()
        let retryRecords = await recorder.recordedTopicMutations()
        let attempts = retryRecords.map(\.attempt)
        XCTAssertEqual(attempts.map(\.id), ["rate-topic", "rate-topic"])
        XCTAssertEqual(attempts.map(\.title), ["Frozen title", "Frozen title"])
    }

    func test_topicCreation_duplicateTapWhilePendingDispatchesOnce() async {
        let recorder = CommunityFixtureTopicCreationRecorder(holdsFirstRequest: true)
        let sut = CommunityTopicCreationViewModel(
            access: .fixture(recorder),
            draftStore: InMemoryCommunityTopicDraftStore(),
            transactionStore: InMemoryCommunityTopicCreationTransactionStore(),
            mutationIDProvider: { "held-topic" }
        )
        await sut.present(selectedCategoryID: nil, availableCategories: [])
        sut.updateTitle("One pending topic")
        sut.updateBody("Exact pending body")

        let firstSubmission = Task { await sut.submit() }
        await recorder.waitUntilFirstRequestIsHeld()
        await sut.submit()
        let requestsWhilePending = await recorder.topicCreationRequestCount()
        XCTAssertEqual(requestsWhilePending, 1)

        await recorder.releaseFirstRequest()
        await firstSubmission.value
        XCTAssertEqual(sut.state.createdTopic?.id, 201)
    }

    func test_topicCreation_completionControls_switchFromCancelableDraftToDoneResult() async {
        let sut = CommunityTopicCreationViewModel(
            access: .fixture(CommunityFixtureTopicCreationRecorder()),
            draftStore: InMemoryCommunityTopicDraftStore(),
            transactionStore: InMemoryCommunityTopicCreationTransactionStore(),
            mutationIDProvider: { "topic-completion-controls" }
        )
        await sut.present(selectedCategoryID: nil, availableCategories: [])

        XCTAssertEqual(sut.dismissActionTitle, "Cancel")
        XCTAssertFalse(sut.canDiscardDraft)

        sut.updateTitle("Fixture topic")
        sut.updateBody("Fixture-only body")
        XCTAssertTrue(sut.canDiscardDraft)

        await sut.submit()

        XCTAssertNotNil(sut.state.createdTopic)
        XCTAssertEqual(sut.dismissActionTitle, "Done")
        XCTAssertFalse(sut.canDiscardDraft)
        XCTAssertFalse(sut.draft.hasUserContent)
        XCTAssertFalse(sut.canSubmit())
    }

    func test_topicCreation_offlineRetryReusesExactPayloadAndPermissionPreservesDraft() async throws {
        let offlineRecorder = CommunityFixtureTopicCreationRecorder(
            scriptedOutcomes: [.failed(.requestNotSent)]
        )
        let offline = CommunityTopicCreationViewModel(
            access: .fixture(offlineRecorder),
            draftStore: InMemoryCommunityTopicDraftStore(),
            transactionStore: InMemoryCommunityTopicCreationTransactionStore(),
            mutationIDProvider: { "offline-topic" }
        )
        await offline.present(selectedCategoryID: 4, availableCategories: [])
        offline.updateTitle("Offline title")
        offline.updateBody("Offline body")
        await offline.submit()
        offline.updateBody("Changed after freeze")
        await offline.submit()

        let offlineRecords = await offlineRecorder.recordedTopicMutations()
        XCTAssertEqual(offlineRecords.map(\.attempt.id), ["offline-topic", "offline-topic"])
        XCTAssertEqual(offlineRecords.map(\.attempt.rawBody), ["Offline body", "Offline body"])
        XCTAssertEqual(offline.state.createdTopic?.id, 201)

        let permissionDraftStore = InMemoryCommunityTopicDraftStore()
        let permissionTransactionStore = InMemoryCommunityTopicCreationTransactionStore()
        let permission = CommunityTopicCreationViewModel(
            access: .fixture(
                CommunityFixtureTopicCreationRecorder(
                    scriptedOutcomes: [.failed(.permissionDenied)]
                )
            ),
            draftStore: permissionDraftStore,
            transactionStore: permissionTransactionStore
        )
        await permission.present(selectedCategoryID: nil, availableCategories: [])
        permission.updateTitle("Preserved permission title")
        permission.updateBody("Preserved permission body")
        await permission.submit()

        XCTAssertEqual(permission.state, .permissionDenied)
        let savedPermissionDraft = try await permissionDraftStore.loadDraft()
        let clearedPermissionTransaction = try await permissionTransactionStore.loadTransaction()
        XCTAssertEqual(savedPermissionDraft?.title, "Preserved permission title")
        XCTAssertNil(clearedPermissionTransaction)
    }

    func test_topicCreation_interruptedPendingRestoresAsAmbiguousBeforeCreateCanEnable() async throws {
        let attempt = CommunityTopicCreationAttempt(
            id: "interrupted-topic",
            title: "Interrupted title",
            rawBody: "Interrupted body",
            categoryID: 9,
            createdAt: Date(timeIntervalSince1970: 10)
        )
        let transactionStore = InMemoryCommunityTopicCreationTransactionStore(
            transaction: CommunityTopicCreationTransaction(attempt: attempt, phase: .pending)
        )
        let recorder = CommunityFixtureTopicCreationRecorder()
        let sut = CommunityTopicCreationViewModel(
            access: .fixture(recorder),
            draftStore: InMemoryCommunityTopicDraftStore(),
            transactionStore: transactionStore
        )

        await sut.present(selectedCategoryID: nil, availableCategories: [])

        XCTAssertEqual(sut.state, .ambiguous(attempt))
        XCTAssertEqual(
            sut.draft,
            CommunityTopicDraft(
                title: "Interrupted title",
                rawBody: "Interrupted body",
                categoryID: 9
            )
        )
        XCTAssertFalse(sut.canSubmit())
        let requestCount = await recorder.topicCreationRequestCount()
        XCTAssertEqual(requestCount, 0)
        let restoredTransaction = try await transactionStore.loadTransaction()
        XCTAssertEqual(restoredTransaction?.phase, .ambiguous)
    }

    func test_topicCreation_responseLossRestoresAmbiguousAndReconcilesWithoutRedispatch() async throws {
        let recorder = CommunityFixtureTopicCreationRecorder(
            scriptedOutcomes: [
                .failed(.responseLost, acceptedDespiteFailure: true, topicID: 808)
            ]
        )
        let draftStore = InMemoryCommunityTopicDraftStore()
        let transactionStore = InMemoryCommunityTopicCreationTransactionStore()
        var sut: CommunityHubViewModel? = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true,
            topicCreationAccess: .fixture(recorder),
            topicDraftStore: draftStore,
            topicCreationTransactionStore: transactionStore,
            topicMutationIDProvider: { "ambiguous-topic" }
        )
        await sut?.topicCreation.present(selectedCategoryID: nil, availableCategories: [])
        sut?.topicCreation.updateTitle("Maybe accepted")
        sut?.topicCreation.updateBody("Exact body")
        await sut?.topicCreation.submit()
        guard case .ambiguous = sut?.topicCreation.state else {
            return XCTFail("Expected an ambiguous topic result")
        }
        sut = nil

        let restored = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true,
            topicCreationAccess: .fixture(recorder),
            topicDraftStore: draftStore,
            topicCreationTransactionStore: transactionStore
        )
        await restored.topicCreation.present(selectedCategoryID: nil, availableCategories: [])
        guard case .ambiguous = restored.topicCreation.state else {
            return XCTFail("Expected the exact ambiguous attempt after reconstruction")
        }

        await restored.topicCreation.reconcile()

        XCTAssertEqual(restored.topicCreation.state.createdTopic?.id, 808)
        let ambiguousRecords = await recorder.recordedTopicMutations()
        let draftAfterReconciliation = try await draftStore.loadDraft()
        let transactionAfterReconciliation = try await transactionStore.loadTransaction()
        XCTAssertEqual(ambiguousRecords.count, 1)
        XCTAssertNil(draftAfterReconciliation)
        XCTAssertNil(transactionAfterReconciliation)
    }

    func test_topicCreation_responseLossNotAcceptedReconcilesToExactSafeRetry() async throws {
        let recorder = CommunityFixtureTopicCreationRecorder(
            scriptedOutcomes: [.failed(.responseLost)]
        )
        let transactionStore = InMemoryCommunityTopicCreationTransactionStore()
        let sut = CommunityTopicCreationViewModel(
            access: .fixture(recorder),
            draftStore: InMemoryCommunityTopicDraftStore(),
            transactionStore: transactionStore,
            mutationIDProvider: { "not-accepted-topic" }
        )
        await sut.present(selectedCategoryID: nil, availableCategories: [])
        sut.updateTitle("Retry exactly")
        sut.updateBody("First line\n\nSecond line")
        await sut.submit()

        guard case .ambiguous = sut.state else {
            return XCTFail("Expected response loss to block blind retry")
        }
        await sut.reconcile()
        guard case .retryable(let frozen, _) = sut.state else {
            return XCTFail("Expected authoritative not-accepted reconciliation")
        }
        XCTAssertEqual(frozen.id, "not-accepted-topic")
        XCTAssertEqual(frozen.rawBody, "First line\n\nSecond line")

        await sut.submit()

        let records = await recorder.recordedTopicMutations()
        XCTAssertEqual(records.map(\.attempt.id), ["not-accepted-topic", "not-accepted-topic"])
        XCTAssertEqual(sut.state.createdTopic?.id, 201)
        let pending = try await transactionStore.loadTransaction()
        XCTAssertNil(pending)
    }

    func test_topicCreation_successCleanupInterruptionRestoresFrozenAttemptWithoutRedispatch() async throws {
        let gate = CommunityTopicAcceptedCleanupGate()
        let recorder = CommunityFixtureTopicCreationRecorder()
        let draftStore = InMemoryCommunityTopicDraftStore()
        let transactionStore = InMemoryCommunityTopicCreationTransactionStore()
        let sut = CommunityTopicCreationViewModel(
            access: .fixture(recorder),
            draftStore: draftStore,
            transactionStore: transactionStore,
            mutationIDProvider: { "cleanup-topic" },
            afterAcceptedDraftClear: { await gate.suspend() }
        )
        await sut.present(selectedCategoryID: 5, availableCategories: [])
        sut.updateTitle("Crash-safe title")
        sut.updateBody("Crash-safe body")

        let submission = Task { await sut.submit() }
        await gate.waitUntilSuspended()

        let clearedDraft = try await draftStore.loadDraft()
        let retainedTransaction = try await transactionStore.loadTransaction()
        XCTAssertNil(clearedDraft)
        XCTAssertEqual(retainedTransaction?.attempt.id, "cleanup-topic")
        XCTAssertEqual(retainedTransaction?.phase, .pending)

        let relaunched = CommunityTopicCreationViewModel(
            access: .fixture(recorder),
            draftStore: draftStore,
            transactionStore: transactionStore
        )
        await relaunched.present(selectedCategoryID: nil, availableCategories: [])

        guard case .ambiguous(let restoredAttempt) = relaunched.state else {
            await gate.release()
            await submission.value
            return XCTFail("Expected the interrupted accepted request to restore as ambiguous.")
        }
        XCTAssertEqual(restoredAttempt.id, "cleanup-topic")
        XCTAssertEqual(restoredAttempt.title, "Crash-safe title")
        XCTAssertEqual(restoredAttempt.rawBody, "Crash-safe body")
        let requestCountAtRelaunch = await recorder.topicCreationRequestCount()
        XCTAssertEqual(requestCountAtRelaunch, 1)

        await gate.release()
        await submission.value
        XCTAssertEqual(sut.state.createdTopic?.id, 201)
    }

    func test_topicCreation_reconciliationOfflinePersistsFrozenStateAndCanRecover() async throws {
        let attempt = CommunityTopicCreationAttempt(
            id: "reconcile-offline",
            title: "Uncertain title",
            rawBody: "Uncertain body",
            categoryID: nil,
            createdAt: Date(timeIntervalSince1970: 300)
        )
        let draft = CommunityTopicDraft(
            title: attempt.title,
            rawBody: attempt.rawBody,
            categoryID: attempt.categoryID
        )
        let draftStore = InMemoryCommunityTopicDraftStore(draft: draft)
        let transactionStore = InMemoryCommunityTopicCreationTransactionStore(
            transaction: CommunityTopicCreationTransaction(attempt: attempt, phase: .ambiguous)
        )
        let reconciler = ScriptedCommunityTopicCreationReconciler(
            outcomes: [
                .discourseError(.requestNotSent),
                .result(.notAccepted)
            ]
        )
        let recorder = CommunityFixtureTopicCreationRecorder()
        let sut = CommunityTopicCreationViewModel(
            access: .fixture(recorder),
            draftStore: draftStore,
            transactionStore: transactionStore,
            reconciler: reconciler
        )
        await sut.present(selectedCategoryID: nil, availableCategories: [])

        await sut.reconcile()

        XCTAssertEqual(sut.state, .reconciliationOffline(attempt))
        XCTAssertTrue(sut.canReconcile())
        let persistedDraft = try await draftStore.loadDraft()
        let persistedOfflineTransaction = try await transactionStore.loadTransaction()
        XCTAssertEqual(persistedDraft, draft)
        XCTAssertEqual(
            persistedOfflineTransaction?.phase,
            .reconciliationOffline
        )

        let relaunched = CommunityTopicCreationViewModel(
            access: .fixture(recorder),
            draftStore: draftStore,
            transactionStore: transactionStore,
            reconciler: reconciler
        )
        await relaunched.present(selectedCategoryID: nil, availableCategories: [])
        XCTAssertEqual(relaunched.state, .reconciliationOffline(attempt))

        await relaunched.reconcile()

        guard case .retryable(let retryAttempt, _) = relaunched.state else {
            return XCTFail("Expected authoritative not-accepted recovery to permit exact retry.")
        }
        XCTAssertEqual(retryAttempt, attempt)
        let mutationRequests = await recorder.topicCreationRequestCount()
        XCTAssertEqual(mutationRequests, 0)
    }

    func test_topicCreation_reconciliationRateLimitAndServerRemainRetryableButLocalCorruptionBlocks() async throws {
        let now = Date(timeIntervalSince1970: 400)
        let clock = MutableCommunityClock(now: now)
        let attempt = CommunityTopicCreationAttempt(
            id: "reconcile-recovery",
            title: "Frozen",
            rawBody: "Frozen body",
            categoryID: 8,
            createdAt: now
        )
        let transactionStore = InMemoryCommunityTopicCreationTransactionStore(
            transaction: CommunityTopicCreationTransaction(attempt: attempt, phase: .ambiguous)
        )
        let reconciler = ScriptedCommunityTopicCreationReconciler(
            outcomes: [
                .discourseError(.rateLimited(retryAfter: 3)),
                .discourseError(.server(statusCode: 503)),
                .localError(.corruptLedger)
            ]
        )
        let sut = CommunityTopicCreationViewModel(
            clock: clock,
            access: .fixture(CommunityFixtureTopicCreationRecorder()),
            draftStore: InMemoryCommunityTopicDraftStore(),
            transactionStore: transactionStore,
            reconciler: reconciler
        )
        await sut.present(selectedCategoryID: nil, availableCategories: [])

        await sut.reconcile()
        XCTAssertEqual(
            sut.state,
            .reconciliationRateLimited(attempt, retryAt: now.addingTimeInterval(3))
        )
        XCTAssertFalse(sut.canReconcile())
        await sut.reconcile()
        let rateLimitedRequestCount = await reconciler.requestCount()
        XCTAssertEqual(rateLimitedRequestCount, 1)

        clock.now = now.addingTimeInterval(3)
        await sut.reconcile()
        XCTAssertEqual(
            sut.state,
            .reconciliationServerError(attempt, statusCode: 503)
        )
        XCTAssertTrue(sut.canReconcile())
        let persistedServerTransaction = try await transactionStore.loadTransaction()
        XCTAssertEqual(
            persistedServerTransaction?.phase,
            .reconciliationServerError(statusCode: 503)
        )

        await sut.reconcile()

        XCTAssertEqual(sut.state, .corruptLedger)
        let finalReconciliationRequestCount = await reconciler.requestCount()
        XCTAssertEqual(finalReconciliationRequestCount, 3)
    }

    func test_topicCreation_reconciliationInvalidAcceptedIDOrTitlePreservesFrozenUncertainty() async throws {
        let attempt = CommunityTopicCreationAttempt(
            id: "invalid-accepted-result",
            title: "Frozen accepted title",
            rawBody: "Frozen accepted body",
            categoryID: 4,
            createdAt: Date(timeIntervalSince1970: 500)
        )
        let draft = CommunityTopicDraft(
            title: attempt.title,
            rawBody: attempt.rawBody,
            categoryID: attempt.categoryID
        )
        let draftStore = InMemoryCommunityTopicDraftStore(draft: draft)
        let transactionStore = InMemoryCommunityTopicCreationTransactionStore(
            transaction: CommunityTopicCreationTransaction(attempt: attempt, phase: .ambiguous)
        )
        let reconciler = ScriptedCommunityTopicCreationReconciler(
            outcomes: [
                .result(
                    .accepted(
                        CommunityTopic(id: 0, title: attempt.title, postsCount: 1)
                    )
                ),
                .result(
                    .accepted(
                        CommunityTopic(id: 909, title: "Different topic", postsCount: 1)
                    )
                ),
                .result(.notAccepted)
            ]
        )
        let recorder = CommunityFixtureTopicCreationRecorder()
        let sut = CommunityTopicCreationViewModel(
            access: .fixture(recorder),
            draftStore: draftStore,
            transactionStore: transactionStore,
            reconciler: reconciler
        )
        await sut.present(selectedCategoryID: nil, availableCategories: [])

        await sut.reconcile()

        guard case .reconciliationRetryable(let invalidIDAttempt, _) = sut.state else {
            return XCTFail("An invalid accepted ID must remain frozen and reconcilable.")
        }
        XCTAssertEqual(invalidIDAttempt, attempt)
        XCTAssertTrue(sut.canReconcile())

        await sut.reconcile()

        guard case .reconciliationRetryable(let mismatchedTitleAttempt, _) = sut.state else {
            return XCTFail("A mismatched accepted title must remain frozen and reconcilable.")
        }
        XCTAssertEqual(mismatchedTitleAttempt, attempt)
        let persistedTransaction = try await transactionStore.loadTransaction()
        let persistedDraft = try await draftStore.loadDraft()
        XCTAssertEqual(persistedTransaction?.attempt, attempt)
        guard case .some(.reconciliationRetryable) = persistedTransaction?.phase else {
            return XCTFail("Expected the invalid remote result to persist as retryable reconciliation.")
        }
        XCTAssertEqual(persistedDraft, draft)

        await sut.reconcile()

        guard case .retryable(let exactRetryAttempt, _) = sut.state else {
            return XCTFail("An authoritative not-accepted result must permit exact retry.")
        }
        XCTAssertEqual(exactRetryAttempt, attempt)
        let mutationRequests = await recorder.topicCreationRequestCount()
        XCTAssertEqual(mutationRequests, 0)
    }

    func test_topicCreation_corruptOrMismatchedLedgerFailsClosed() async throws {
        let corruptStore = InMemoryCommunityTopicCreationTransactionStore(isCorrupt: true)
        let recorder = CommunityFixtureTopicCreationRecorder()
        let blocked = CommunityHubViewModel(
            repository: CommunityReadRepositoryStub(),
            loadsNativePreview: true,
            topicCreationAccess: .fixture(recorder),
            topicDraftStore: InMemoryCommunityTopicDraftStore(),
            topicCreationTransactionStore: corruptStore
        )

        await blocked.topicCreation.present(selectedCategoryID: nil, availableCategories: [])
        blocked.topicCreation.updateTitle("Must not dispatch")
        blocked.topicCreation.updateBody("Must not dispatch")
        await blocked.topicCreation.submit()

        XCTAssertEqual(blocked.topicCreation.state, .corruptLedger)
        let blockedRecords = await recorder.recordedTopicMutations()
        XCTAssertTrue(blockedRecords.isEmpty)

        let first = CommunityTopicCreationAttempt(
            id: "reused-id",
            title: "First",
            rawBody: "Body",
            categoryID: 1,
            createdAt: Date(timeIntervalSince1970: 1)
        )
        let mismatched = CommunityTopicCreationAttempt(
            id: "reused-id",
            title: "Second",
            rawBody: "Body",
            categoryID: 1,
            createdAt: first.createdAt
        )
        _ = try await recorder.createTopic(first)
        do {
            _ = try await recorder.createTopic(mismatched)
            XCTFail("A stable identity must not accept a different frozen payload.")
        } catch {
            XCTAssertEqual(
                error as? CommunityTopicCreationLocalError,
                .mismatchedIdentity
            )
        }
    }

    func test_topicCreationStores_reconstructionPreservesPartitionAndCorruptBytesFailClosed() async throws {
        let suiteName = "CommunityTopicCreationStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let accountADraftKey = "account-a.run-1.topic-draft"
        let accountATransactionKey = "account-a.run-1.topic-transaction"
        let accountBDraftKey = "account-b.run-1.topic-draft"
        let draft = CommunityTopicDraft(
            title: "Saved across launch",
            rawBody: "Exact\nbody",
            categoryID: 7
        )
        let attempt = CommunityTopicCreationAttempt(
            id: "persisted-topic",
            title: draft.title,
            rawBody: draft.rawBody,
            categoryID: draft.categoryID,
            createdAt: Date(timeIntervalSince1970: 100)
        )

        try await UserDefaultsCommunityTopicDraftStore(
            defaults: defaults,
            key: accountADraftKey
        ).saveDraft(draft)
        try await UserDefaultsCommunityTopicCreationTransactionStore(
            defaults: defaults,
            key: accountATransactionKey
        ).saveTransaction(
            CommunityTopicCreationTransaction(attempt: attempt, phase: .ambiguous)
        )

        let reconstructedDraft = try await UserDefaultsCommunityTopicDraftStore(
            defaults: defaults,
            key: accountADraftKey
        ).loadDraft()
        let reconstructedTransaction = try await UserDefaultsCommunityTopicCreationTransactionStore(
            defaults: defaults,
            key: accountATransactionKey
        ).loadTransaction()
        let otherAccountDraft = try await UserDefaultsCommunityTopicDraftStore(
            defaults: defaults,
            key: accountBDraftKey
        ).loadDraft()

        XCTAssertEqual(reconstructedDraft, draft)
        XCTAssertEqual(reconstructedTransaction?.attempt, attempt)
        XCTAssertEqual(reconstructedTransaction?.phase, .ambiguous)
        XCTAssertNil(otherAccountDraft)

        defaults.set(Data("not-json".utf8), forKey: accountATransactionKey)
        do {
            _ = try await UserDefaultsCommunityTopicCreationTransactionStore(
                defaults: defaults,
                key: accountATransactionKey
            ).loadTransaction()
            XCTFail("Corrupt transaction bytes must block topic creation.")
        } catch {
            XCTAssertEqual(error as? CommunityTopicCreationLocalError, .corruptLedger)
        }
    }

    func test_topicCreationRecorder_failedAttemptRelaunchRejectsPayloadDriftAndRetriesExactRequest() async throws {
        let suiteName = "CommunityTopicCreationRecorderTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recorderKey = "account-a.run-1.topic-recorder"
        let outcomes: [CommunityTopicCreationFixtureOutcome] = [
            .failed(.requestNotSent),
            .accepted(topicID: 707)
        ]
        let exact = CommunityTopicCreationAttempt(
            id: "stable-after-failure",
            title: "Frozen title",
            rawBody: "Frozen body",
            categoryID: 2,
            createdAt: Date(timeIntervalSince1970: 200)
        )
        let firstRecorder = CommunityFixtureTopicCreationRecorder(
            scriptedOutcomes: outcomes,
            persistenceDefaults: defaults,
            persistenceKey: recorderKey
        )
        do {
            _ = try await firstRecorder.createTopic(exact)
            XCTFail("Expected the deterministic proven-not-sent outcome.")
        } catch {
            XCTAssertEqual(error as? DiscourseError, .requestNotSent)
        }

        let relaunchedRecorder = CommunityFixtureTopicCreationRecorder(
            scriptedOutcomes: outcomes,
            persistenceDefaults: defaults,
            persistenceKey: recorderKey
        )
        let changed = CommunityTopicCreationAttempt(
            id: exact.id,
            title: exact.title,
            rawBody: "Changed body",
            categoryID: exact.categoryID,
            createdAt: exact.createdAt
        )
        do {
            _ = try await relaunchedRecorder.createTopic(changed)
            XCTFail("A relaunched stable identity must reject payload drift.")
        } catch {
            XCTAssertEqual(
                error as? CommunityTopicCreationLocalError,
                .mismatchedIdentity
            )
        }

        let topic = try await relaunchedRecorder.createTopic(exact)

        XCTAssertEqual(topic.id, 707)
        XCTAssertEqual(topic.title, exact.title)
        let records = await relaunchedRecorder.recordedTopicMutations()
        XCTAssertEqual(records.map(\.attempt), [exact, exact])
    }

    func test_discourseReadClient_constructionCannotExpressMutationAndSendsOnlyGET() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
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

    func test_editing_postBodyFreezesExactPayloadAndDuplicatePendingTapDispatchesOnce() async {
        let recorder = CommunityFixtureEditingRecorder(holdsFirstRequest: true)
        let sut = CommunityEditingViewModel(
            access: .fixture(recorder),
            draftStore: InMemoryCommunityEditingDraftStore(),
            transactionStore: InMemoryCommunityEditingTransactionStore(),
            mutationIDProvider: { "post-edit-1" }
        )
        await sut.present(
            subject: .post(id: 41, originalRawBody: "Original", canEdit: true),
            availableCategories: []
        )
        sut.updatePostBody("First line\n\nSecond line")

        let firstSubmission = Task { await sut.submit() }
        await recorder.waitUntilFirstRequestIsHeld()
        sut.updatePostBody("Changed after freeze")
        await sut.submit()
        let pendingRequestCount = await recorder.editingRequestCount()
        XCTAssertEqual(pendingRequestCount, 1)

        await recorder.releaseFirstRequest()
        await firstSubmission.value

        let records = await recorder.recordedEditingMutations()
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.attempt.id, "post-edit-1")
        XCTAssertEqual(records.first?.attempt.target, .post(id: 41))
        XCTAssertEqual(
            records.first?.attempt.edited,
            .postBody(raw: "First line\n\nSecond line")
        )
        XCTAssertEqual(
            sut.state.editedResult,
            CommunityEditingResult(
                target: .post(id: 41),
                edited: .postBody(raw: "First line\n\nSecond line")
            )
        )
    }

    func test_editing_completionControls_requireChangedDraftThenSwitchToDoneResult() async {
        let sut = CommunityEditingViewModel(
            access: .fixture(CommunityFixtureEditingRecorder()),
            draftStore: InMemoryCommunityEditingDraftStore(),
            transactionStore: InMemoryCommunityEditingTransactionStore(),
            mutationIDProvider: { "edit-completion-controls" }
        )
        await sut.present(
            subject: .post(id: 41, originalRawBody: "Original", canEdit: true),
            availableCategories: []
        )

        XCTAssertEqual(sut.dismissActionTitle, "Cancel")
        XCTAssertFalse(sut.canDiscardDraft)

        sut.updatePostBody("Changed fixture body")
        XCTAssertTrue(sut.canDiscardDraft)

        await sut.submit()

        XCTAssertNotNil(sut.state.editedResult)
        XCTAssertEqual(sut.dismissActionTitle, "Done")
        XCTAssertFalse(sut.canDiscardDraft)
        XCTAssertNil(sut.draft)
        XCTAssertFalse(sut.canSubmit())
    }

    func test_editing_topicCancelReconstructionAndDiscardPreserveOriginalVsDraft() async throws {
        let draftStore = InMemoryCommunityEditingDraftStore()
        let subject = CommunityEditingSubject.topic(
            id: 17,
            originalTitle: "Original title",
            originalCategoryID: 2,
            canEdit: true
        )
        var sut: CommunityEditingViewModel? = CommunityEditingViewModel(
            access: .fixture(CommunityFixtureEditingRecorder()),
            draftStore: draftStore,
            transactionStore: InMemoryCommunityEditingTransactionStore()
        )
        await sut?.present(
            subject: subject,
            availableCategories: [CommunityCategory(id: 2, name: "Questions")]
        )
        sut?.updateTopicTitle("Edited title")
        sut?.updateTopicCategory(nil)
        await sut?.dismiss()
        sut = nil

        let restored = CommunityEditingViewModel(
            access: .fixture(CommunityFixtureEditingRecorder()),
            draftStore: draftStore,
            transactionStore: InMemoryCommunityEditingTransactionStore()
        )
        await restored.present(subject: subject, availableCategories: [])

        XCTAssertEqual(restored.draft?.subject.original, subject.original)
        XCTAssertEqual(
            restored.draft?.edited,
            .topicMetadata(title: "Edited title", categoryID: nil)
        )
        await restored.discardDraft()
        let discardedDraft = try await draftStore.loadDraft(for: .topic(id: 17))
        XCTAssertNil(discardedDraft)
    }

    func test_editing_whenOpeningDifferentTargetWithFrozenAttempt_exposesConflictWithoutDispatchOrIdentityLoss() async throws {
        let recorder = CommunityFixtureEditingRecorder()
        let frozenSubject = CommunityEditingSubject.post(
            id: 41,
            originalRawBody: "Frozen original",
            canEdit: true
        )
        let frozenAttempt = CommunityEditingAttempt(
            id: "frozen-target-a",
            subject: frozenSubject,
            edited: .postBody(raw: "Frozen edit"),
            createdAt: Date(timeIntervalSince1970: 1_300)
        )
        let transactionStore = InMemoryCommunityEditingTransactionStore(
            transaction: CommunityEditingTransaction(
                attempt: frozenAttempt,
                phase: .ambiguous
            )
        )
        let requestedSubject = CommunityEditingSubject.topic(
            id: 92,
            originalTitle: "Requested target B",
            originalCategoryID: 3,
            canEdit: true
        )
        let sut = CommunityEditingViewModel(
            access: .fixture(recorder),
            draftStore: InMemoryCommunityEditingDraftStore(),
            transactionStore: transactionStore
        )

        await sut.present(
            subject: requestedSubject,
            availableCategories: [CommunityCategory(id: 3, name: "Questions")]
        )

        XCTAssertEqual(
            sut.state,
            .targetConflict(frozen: frozenAttempt, requested: requestedSubject.target)
        )
        XCTAssertEqual(sut.draft?.subject, frozenSubject)
        XCTAssertEqual(sut.draft?.edited, frozenAttempt.edited)
        XCTAssertTrue(sut.isPresented)
        XCTAssertTrue(sut.isDraftLocked)
        XCTAssertFalse(sut.canSubmit())
        XCTAssertFalse(sut.canReconcile())
        XCTAssertFalse(sut.canDiscardDraft)

        sut.updatePostBody("Must not replace the frozen payload")
        await sut.submit()
        await sut.reconcile()

        XCTAssertEqual(sut.draft?.edited, frozenAttempt.edited)
        let persistedTransaction = try await transactionStore.loadTransaction()
        let requestCount = await recorder.editingRequestCount()
        XCTAssertEqual(persistedTransaction?.attempt, frozenAttempt)
        XCTAssertEqual(requestCount, 0)
    }

    func test_editing_validationAndPermissionFailuresNeverInvokeRecorder() async {
        let recorder = CommunityFixtureEditingRecorder()
        let sut = CommunityEditingViewModel(
            access: .fixture(recorder),
            draftStore: InMemoryCommunityEditingDraftStore(),
            transactionStore: InMemoryCommunityEditingTransactionStore()
        )
        await sut.present(
            subject: .post(id: 1, originalRawBody: "Original", canEdit: true),
            availableCategories: []
        )
        XCTAssertEqual(sut.validationMessage, "Make a change before saving.")
        sut.updatePostBody(" \n ")
        XCTAssertEqual(sut.validationMessage, "Enter a post body.")
        await sut.submit()

        let denied = CommunityEditingViewModel(
            access: .fixture(recorder),
            draftStore: InMemoryCommunityEditingDraftStore(),
            transactionStore: InMemoryCommunityEditingTransactionStore()
        )
        await denied.present(
            subject: .topic(
                id: 2,
                originalTitle: "Denied",
                originalCategoryID: nil,
                canEdit: false
            ),
            availableCategories: []
        )
        XCTAssertEqual(denied.state, .permissionDenied)
        XCTAssertFalse(denied.isPresented)
        let requests = await recorder.editingRequestCount()
        XCTAssertEqual(requests, 0)
    }

    func test_editing_responseLossReconcilesAcceptedWithoutRedispatch() async throws {
        let recorder = CommunityFixtureEditingRecorder(
            scriptedOutcomes: [.failed(.responseLost, acceptedDespiteFailure: true)]
        )
        let draftStore = InMemoryCommunityEditingDraftStore()
        let transactionStore = InMemoryCommunityEditingTransactionStore()
        var sut: CommunityEditingViewModel? = CommunityEditingViewModel(
            access: .fixture(recorder),
            draftStore: draftStore,
            transactionStore: transactionStore,
            mutationIDProvider: { "ambiguous-edit" }
        )
        let subject = CommunityEditingSubject.post(
            id: 99,
            originalRawBody: "Before",
            canEdit: true
        )
        await sut?.present(subject: subject, availableCategories: [])
        sut?.updatePostBody("After")
        await sut?.submit()
        guard case .ambiguous = sut?.state else {
            return XCTFail("Expected lost response to remain ambiguous")
        }
        sut = nil

        let relaunched = CommunityEditingViewModel(
            access: .fixture(recorder),
            draftStore: draftStore,
            transactionStore: transactionStore
        )
        await relaunched.present(subject: subject, availableCategories: [])
        guard case .ambiguous = relaunched.state else {
            return XCTFail("Expected relaunch to restore the frozen attempt")
        }
        await relaunched.reconcile()

        XCTAssertEqual(relaunched.state.editedResult?.edited, .postBody(raw: "After"))
        let reconciledRequestCount = await recorder.editingRequestCount()
        let reconciledTransaction = try await transactionStore.loadTransaction()
        XCTAssertEqual(reconciledRequestCount, 1)
        XCTAssertNil(reconciledTransaction)
    }

    func test_editing_offlineRateLimitAndServerRecoveryRetainOneFrozenIdentity() async throws {
        let now = Date(timeIntervalSince1970: 900)
        let clock = MutableCommunityClock(now: now)
        let recorder = CommunityFixtureEditingRecorder(
            scriptedOutcomes: [
                .failed(.requestNotSent),
                .failed(.rateLimited(retryAfter: 3)),
                .failed(.server(statusCode: 503), acceptedDespiteFailure: true)
            ]
        )
        let sut = CommunityEditingViewModel(
            clock: clock,
            access: .fixture(recorder),
            draftStore: InMemoryCommunityEditingDraftStore(),
            transactionStore: InMemoryCommunityEditingTransactionStore(),
            mutationIDProvider: { "recovery-edit" }
        )
        await sut.present(
            subject: .topic(
                id: 5,
                originalTitle: "Before",
                originalCategoryID: 1,
                canEdit: true
            ),
            availableCategories: []
        )
        sut.updateTopicTitle("After")
        await sut.submit()
        guard case .offline(let offlineAttempt) = sut.state else {
            return XCTFail("Expected proven-not-sent offline state")
        }
        await sut.submit()
        guard case .rateLimited(let rateAttempt, let retryAt) = sut.state else {
            return XCTFail("Expected deterministic rate limit")
        }
        XCTAssertEqual(offlineAttempt, rateAttempt)
        XCTAssertEqual(retryAt, now.addingTimeInterval(3))
        await sut.submit()
        let rateLimitedRequestCount = await recorder.editingRequestCount()
        XCTAssertEqual(rateLimitedRequestCount, 2)

        clock.now = retryAt
        await sut.submit()
        guard case .serverError(let serverAttempt, statusCode: 503) = sut.state else {
            return XCTFail("Expected 503 to require reconciliation")
        }
        XCTAssertEqual(serverAttempt, offlineAttempt)
        await sut.reconcile()

        XCTAssertEqual(sut.state.editedResult?.target, .topic(id: 5))
        let records = await recorder.recordedEditingMutations()
        XCTAssertEqual(records.map(\.attempt.id), ["recovery-edit", "recovery-edit", "recovery-edit"])
    }

    func test_editing_successCleanupInterruptionRestoresAmbiguousWithoutRedispatch() async throws {
        let gate = CommunityEditingAcceptedCleanupGate()
        let recorder = CommunityFixtureEditingRecorder()
        let draftStore = InMemoryCommunityEditingDraftStore()
        let transactionStore = InMemoryCommunityEditingTransactionStore()
        let subject = CommunityEditingSubject.post(
            id: 12,
            originalRawBody: "Before",
            canEdit: true
        )
        let sut = CommunityEditingViewModel(
            access: .fixture(recorder),
            draftStore: draftStore,
            transactionStore: transactionStore,
            mutationIDProvider: { "cleanup-edit" },
            afterAcceptedDraftClear: { await gate.suspend() }
        )
        await sut.present(subject: subject, availableCategories: [])
        sut.updatePostBody("After")

        let submission = Task { await sut.submit() }
        await gate.waitUntilSuspended()
        let clearedDraft = try await draftStore.loadDraft(for: .post(id: 12))
        let retainedTransaction = try await transactionStore.loadTransaction()
        XCTAssertNil(clearedDraft)
        XCTAssertEqual(retainedTransaction?.attempt.id, "cleanup-edit")

        let relaunched = CommunityEditingViewModel(
            access: .fixture(recorder),
            draftStore: draftStore,
            transactionStore: transactionStore
        )
        await relaunched.present(subject: subject, availableCategories: [])
        guard case .ambiguous(let attempt) = relaunched.state else {
            await gate.release()
            await submission.value
            return XCTFail("Expected cleanup interruption to restore as ambiguous")
        }
        XCTAssertEqual(attempt.id, "cleanup-edit")
        let interruptedTransaction = try await transactionStore.loadTransaction()
        XCTAssertEqual(interruptedTransaction?.phase, .ambiguous)
        let requestCountAtRelaunch = await recorder.editingRequestCount()
        XCTAssertEqual(requestCountAtRelaunch, 1)

        await gate.release()
        await submission.value
    }

    func test_editingStores_partitionRelaunchAndCorruptBytesFailClosed() async throws {
        let suiteName = "CommunityEditingStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let draftKey = "account-a.run-1.edit-drafts"
        let transactionKey = "account-a.run-1.edit-transaction"
        let otherDraftKey = "account-b.run-1.edit-drafts"
        let subject = CommunityEditingSubject.topic(
            id: 88,
            originalTitle: "Original",
            originalCategoryID: 3,
            canEdit: true
        )
        let draft = CommunityEditingDraft(
            subject: subject,
            edited: .topicMetadata(title: "Edited", categoryID: nil)
        )
        let attempt = CommunityEditingAttempt(
            id: "persisted-edit",
            subject: subject,
            edited: draft.edited,
            createdAt: Date(timeIntervalSince1970: 1_000)
        )

        try await UserDefaultsCommunityEditingDraftStore(
            defaults: defaults,
            key: draftKey
        ).saveDraft(draft)
        try await UserDefaultsCommunityEditingTransactionStore(
            defaults: defaults,
            key: transactionKey
        ).saveTransaction(
            CommunityEditingTransaction(attempt: attempt, phase: .ambiguous)
        )

        let restoredDraft = try await UserDefaultsCommunityEditingDraftStore(
            defaults: defaults,
            key: draftKey
        ).loadDraft(for: .topic(id: 88))
        let restoredTransaction = try await UserDefaultsCommunityEditingTransactionStore(
            defaults: defaults,
            key: transactionKey
        ).loadTransaction()
        let otherPartitionDraft = try await UserDefaultsCommunityEditingDraftStore(
            defaults: defaults,
            key: otherDraftKey
        ).loadDraft(for: .topic(id: 88))
        XCTAssertEqual(restoredDraft, draft)
        XCTAssertEqual(restoredTransaction?.attempt, attempt)
        XCTAssertNil(otherPartitionDraft)

        defaults.set(Data("not-json".utf8), forKey: transactionKey)
        do {
            _ = try await UserDefaultsCommunityEditingTransactionStore(
                defaults: defaults,
                key: transactionKey
            ).loadTransaction()
            XCTFail("Corrupt editing transaction bytes must fail closed")
        } catch {
            XCTAssertEqual(error as? CommunityEditingLocalError, .corruptLedger)
        }
    }

    func test_editingRecorder_relaunchRejectsStableIdentityPayloadDrift() async throws {
        let suiteName = "CommunityEditingRecorderTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recorderKey = "account-a.run-1.edit-recorder"
        let outcomes: [CommunityEditingFixtureOutcome] = [
            .failed(.requestNotSent),
            .accepted
        ]
        let subject = CommunityEditingSubject.post(
            id: 72,
            originalRawBody: "Before",
            canEdit: true
        )
        let exact = CommunityEditingAttempt(
            id: "stable-edit",
            subject: subject,
            edited: .postBody(raw: "After"),
            createdAt: Date(timeIntervalSince1970: 1_100)
        )
        let first = CommunityFixtureEditingRecorder(
            scriptedOutcomes: outcomes,
            persistenceDefaults: defaults,
            persistenceKey: recorderKey
        )
        do {
            _ = try await first.edit(exact)
            XCTFail("Expected deterministic request-not-sent outcome")
        } catch {
            XCTAssertEqual(error as? DiscourseError, .requestNotSent)
        }

        let relaunched = CommunityFixtureEditingRecorder(
            scriptedOutcomes: outcomes,
            persistenceDefaults: defaults,
            persistenceKey: recorderKey
        )
        let changed = CommunityEditingAttempt(
            id: exact.id,
            subject: subject,
            edited: .postBody(raw: "Different"),
            createdAt: exact.createdAt
        )
        do {
            _ = try await relaunched.edit(changed)
            XCTFail("A stable edit identity must reject payload drift")
        } catch {
            XCTAssertEqual(error as? CommunityEditingLocalError, .mismatchedIdentity)
        }

        let result = try await relaunched.edit(exact)
        let records = await relaunched.recordedEditingMutations()
        XCTAssertEqual(result.edited, .postBody(raw: "After"))
        XCTAssertEqual(records.map(\.attempt), [exact, exact])
    }

    func test_editing_invalidAcceptedReconciliationRemainsFrozenAndRetryable() async throws {
        let subject = CommunityEditingSubject.topic(
            id: 44,
            originalTitle: "Original",
            originalCategoryID: 5,
            canEdit: true
        )
        let attempt = CommunityEditingAttempt(
            id: "invalid-result",
            subject: subject,
            edited: .topicMetadata(title: "Edited", categoryID: 6),
            createdAt: Date(timeIntervalSince1970: 1_200)
        )
        let draftStore = InMemoryCommunityEditingDraftStore(
            drafts: [CommunityEditingDraft(subject: subject, edited: attempt.edited)]
        )
        let transactionStore = InMemoryCommunityEditingTransactionStore(
            transaction: CommunityEditingTransaction(attempt: attempt, phase: .ambiguous)
        )
        let reconciler = ScriptedCommunityEditingReconciler(
            results: [
                .accepted(
                    CommunityEditingResult(
                        target: .topic(id: 45),
                        edited: attempt.edited
                    )
                ),
                .unknown,
                .notAccepted
            ]
        )
        let sut = CommunityEditingViewModel(
            access: .fixture(CommunityFixtureEditingRecorder()),
            draftStore: draftStore,
            transactionStore: transactionStore,
            reconciler: reconciler
        )
        await sut.present(subject: subject, availableCategories: [])

        await sut.reconcile()
        guard case .reconciliationRetryable(let mismatched, _) = sut.state else {
            return XCTFail("Mismatched accepted content must stay frozen")
        }
        XCTAssertEqual(mismatched, attempt)
        await sut.reconcile()
        guard case .reconciliationRetryable(let unknown, _) = sut.state else {
            return XCTFail("Unknown reconciliation must stay frozen")
        }
        XCTAssertEqual(unknown, attempt)
        await sut.reconcile()
        guard case .retryable(let retryable, _) = sut.state else {
            return XCTFail("Authoritative rejection must permit exact retry")
        }
        XCTAssertEqual(retryable, attempt)
    }

    func test_plainText_whenPostContainsSupportedStructure_preservesSemanticReadingOrder() {
        let html = "<h2>Guide</h2><p>Hello &amp; welcome.</p><blockquote>Remember this.</blockquote><ul><li>One</li><li>Two</li></ul><pre><code>let x = 1</code></pre>"

        let result = CommunityPostTextParser.plainText(from: html)

        XCTAssertEqual(
            result,
            "Guide\n\nHello & welcome.\n\nQuote: Remember this.\n\n• One\n• Two\n\nCode:\nlet x = 1"
        )
    }
}

private actor CommunityEditingAcceptedCleanupGate {
    private var isSuspended = false
    private var suspensionWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func suspend() async {
        isSuspended = true
        let waiters = suspensionWaiters
        suspensionWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilSuspended() async {
        if isSuspended { return }
        await withCheckedContinuation { suspensionWaiters.append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private actor ScriptedCommunityEditingReconciler: CommunityEditingReconcilerProtocol {
    private var results: [CommunityEditingReconciliation]

    init(results: [CommunityEditingReconciliation]) {
        self.results = results
    }

    func reconcileEditing(
        _ attempt: CommunityEditingAttempt
    ) async throws -> CommunityEditingReconciliation {
        _ = attempt
        guard !results.isEmpty else { return .unknown }
        return results.removeFirst()
    }
}

private actor CommunityTopicAcceptedCleanupGate {
    private var isSuspended = false
    private var suspensionWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func suspend() async {
        isSuspended = true
        let waiters = suspensionWaiters
        suspensionWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilSuspended() async {
        if isSuspended { return }
        await withCheckedContinuation { suspensionWaiters.append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private actor ScriptedCommunityTopicCreationReconciler:
    CommunityTopicCreationReconcilerProtocol
{
    enum Outcome: Sendable {
        case result(CommunityTopicCreationReconciliation)
        case discourseError(DiscourseError)
        case localError(CommunityTopicCreationLocalError)
    }

    private var outcomes: [Outcome]
    private var requests = 0

    init(outcomes: [Outcome]) {
        self.outcomes = outcomes
    }

    func reconcileTopicCreation(
        _ attempt: CommunityTopicCreationAttempt
    ) async throws -> CommunityTopicCreationReconciliation {
        requests += 1
        guard !outcomes.isEmpty else { return .unknown }
        switch outcomes.removeFirst() {
        case .result(let result):
            return result
        case .discourseError(let error):
            throw error
        case .localError(let error):
            throw error
        }
    }

    func requestCount() -> Int { requests }
}

private actor NonResettingQuarantinedReplyDraftStore: CommunityReplyDraftStoreProtocol {
    private var resets = 0

    func draftState(for _: Int) -> CommunityReplyDraftStoreReadResult {
        .quarantined
    }

    func saveDraft(_: CommunityReplyDraft) -> CommunityReplyDraftStoreWriteResult {
        .quarantined
    }

    func clearDraft(for _: Int) -> CommunityReplyDraftStoreWriteResult {
        .quarantined
    }

    func resetQuarantinedDrafts() -> Bool {
        resets += 1
        return true
    }

    func resetCount() -> Int { resets }
}

private actor SuspendingQuarantinedCommunityReplyDraftStore:
    CommunityReplyDraftStoreProtocol
{
    private var drafts: [Int: CommunityReplyDraft] = [:]
    private var isQuarantined = false
    private var suspendsNextSave = true
    private var isFirstSaveSuspended = false
    private var firstSaveRelease: CheckedContinuation<Void, Never>?
    private var firstSaveWaiters: [CheckedContinuation<Void, Never>] = []

    func draftState(for topicID: Int) -> CommunityReplyDraftStoreReadResult {
        guard !isQuarantined else { return .quarantined }
        return drafts[topicID].map(CommunityReplyDraftStoreReadResult.draft) ?? .empty
    }

    func saveDraft(
        _ draft: CommunityReplyDraft
    ) async -> CommunityReplyDraftStoreWriteResult {
        guard !isQuarantined else { return .quarantined }
        if suspendsNextSave {
            suspendsNextSave = false
            await withCheckedContinuation { continuation in
                firstSaveRelease = continuation
                isFirstSaveSuspended = true
                let waiters = firstSaveWaiters
                firstSaveWaiters.removeAll()
                waiters.forEach { $0.resume() }
            }
            isFirstSaveSuspended = false
            isQuarantined = true
            return .quarantined
        }
        drafts[draft.topicID] = draft
        return .stored
    }

    func clearDraft(for topicID: Int) -> CommunityReplyDraftStoreWriteResult {
        guard !isQuarantined else { return .quarantined }
        drafts[topicID] = nil
        return .stored
    }

    func resetQuarantinedDrafts() -> Bool {
        guard isQuarantined else { return false }
        isQuarantined = false
        drafts = [:]
        return true
    }

    func waitUntilFirstSaveSuspends() async {
        if isFirstSaveSuspended { return }
        await withCheckedContinuation { firstSaveWaiters.append($0) }
    }

    func releaseFirstSaveAsQuarantined() {
        firstSaveRelease?.resume()
        firstSaveRelease = nil
    }
}

private actor TriggerableQuarantinedCommunityReplyDraftStore:
    CommunityReplyDraftStoreProtocol
{
    private var drafts: [Int: CommunityReplyDraft] = [:]
    private var isQuarantined = false
    private var quarantinesNextSave = false

    func draftState(for topicID: Int) -> CommunityReplyDraftStoreReadResult {
        guard !isQuarantined else { return .quarantined }
        return drafts[topicID].map(CommunityReplyDraftStoreReadResult.draft) ?? .empty
    }

    func saveDraft(_ draft: CommunityReplyDraft) -> CommunityReplyDraftStoreWriteResult {
        guard !isQuarantined else { return .quarantined }
        if quarantinesNextSave {
            quarantinesNextSave = false
            isQuarantined = true
            return .quarantined
        }
        drafts[draft.topicID] = draft
        return .stored
    }

    func clearDraft(for topicID: Int) -> CommunityReplyDraftStoreWriteResult {
        guard !isQuarantined else { return .quarantined }
        drafts[topicID] = nil
        return .stored
    }

    func resetQuarantinedDrafts() -> Bool {
        guard isQuarantined else { return false }
        isQuarantined = false
        drafts = [:]
        return true
    }

    func quarantineNextSave() {
        quarantinesNextSave = true
    }
}

private actor SuspendingCommunityPendingMutationStore:
    CommunityPendingMutationStoreProtocol
{
    private var records: [String: CommunityPendingMutationRecord] = [:]
    private var suspendsNextJournal = true
    private var isFirstJournalSuspended = false
    private var firstJournalRelease: CheckedContinuation<Void, Never>?
    private var firstJournalWaiters: [CheckedContinuation<Void, Never>] = []

    func pendingMutationState() -> CommunityPendingMutationStoreReadResult {
        .records(records.values.sorted { $0.attempt.createdAt < $1.attempt.createdAt })
    }

    func savePendingMutationRecord(
        _ record: CommunityPendingMutationRecord
    ) async -> CommunityPendingMutationStoreWriteResult {
        if suspendsNextJournal {
            suspendsNextJournal = false
            await withCheckedContinuation { continuation in
                firstJournalRelease = continuation
                isFirstJournalSuspended = true
                let waiters = firstJournalWaiters
                firstJournalWaiters.removeAll()
                waiters.forEach { $0.resume() }
            }
            isFirstJournalSuspended = false
        }
        records[record.id] = record
        return .stored
    }

    func clearPendingAttempt(id: String) -> CommunityPendingMutationStoreWriteResult {
        records[id] = nil
        return .stored
    }

    func resetQuarantinedPendingMutations() -> Bool {
        false
    }

    func waitUntilFirstJournalSuspends() async {
        if isFirstJournalSuspended { return }
        await withCheckedContinuation { firstJournalWaiters.append($0) }
    }

    func releaseFirstJournal() {
        firstJournalRelease?.resume()
        firstJournalRelease = nil
    }
}

private actor ReadThenQuarantiningCommunityPendingMutationStore:
    CommunityPendingMutationStoreProtocol
{
    private let record: CommunityPendingMutationRecord

    init(record: CommunityPendingMutationRecord) {
        self.record = record
    }

    func pendingMutationState() -> CommunityPendingMutationStoreReadResult {
        .records([record])
    }

    func savePendingMutationRecord(
        _ record: CommunityPendingMutationRecord
    ) -> CommunityPendingMutationStoreWriteResult {
        _ = record
        return .quarantined
    }

    func clearPendingAttempt(id: String) -> CommunityPendingMutationStoreWriteResult {
        _ = id
        return .quarantined
    }

    func resetQuarantinedPendingMutations() -> Bool {
        false
    }
}

private actor HeldCommunityMutationDispatchWriter: CommunityMutationWriterProtocol {
    private var attempts: [CommunityMutationAttempt] = []
    private var didReachHandoff = false
    private var handoffRelease: CheckedContinuation<Void, Never>?
    private var handoffWaiters: [CheckedContinuation<Void, Never>] = []

    func perform(_ attempt: CommunityMutationAttempt) async throws -> CommunityBookmark? {
        _ = attempt
        throw DiscourseError.invalidResponse
    }

    func perform(
        _ attempt: CommunityMutationAttempt,
        dispatchHandoff: CommunityMutationDispatchHandoff
    ) async throws -> CommunityBookmark? {
        didReachHandoff = true
        let waiters = handoffWaiters
        handoffWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { continuation in
            handoffRelease = continuation
        }
        guard dispatchHandoff.beginDispatch() else { throw CancellationError() }
        attempts.append(attempt)
        return nil
    }

    func waitUntilDispatchHandoff() async {
        if didReachHandoff { return }
        await withCheckedContinuation { handoffWaiters.append($0) }
    }

    func releaseDispatchHandoff() {
        handoffRelease?.resume()
        handoffRelease = nil
    }

    func dispatchedAttempts() -> [CommunityMutationAttempt] {
        attempts
    }
}

private actor HeldSuccessfulCommunityMutationWriter: CommunityMutationWriterProtocol {
    private var attempts: [CommunityMutationAttempt] = []
    private var didBeginDispatch = false
    private var dispatchWaiters: [CheckedContinuation<Void, Never>] = []
    private var responseRelease: CheckedContinuation<Void, Never>?

    func perform(_ attempt: CommunityMutationAttempt) async throws -> CommunityBookmark? {
        _ = attempt
        throw DiscourseError.invalidResponse
    }

    func perform(
        _ attempt: CommunityMutationAttempt,
        dispatchHandoff: CommunityMutationDispatchHandoff
    ) async throws -> CommunityBookmark? {
        guard dispatchHandoff.beginDispatch() else { throw CancellationError() }
        attempts.append(attempt)
        didBeginDispatch = true
        let waiters = dispatchWaiters
        dispatchWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { continuation in
            responseRelease = continuation
        }
        return nil
    }

    func waitUntilDispatchBegins() async {
        if didBeginDispatch { return }
        await withCheckedContinuation { dispatchWaiters.append($0) }
    }

    func releaseAcceptedResponse() {
        responseRelease?.resume()
        responseRelease = nil
    }

    func dispatchedAttempts() -> [CommunityMutationAttempt] {
        attempts
    }
}

private actor CommunityWriteRepositoryStub:
    CommunityRepositoryProtocol,
    CommunityMutationRepositoryProtocol
{
    struct ReplyRequest: Equatable, Sendable {
        let topicID: Int
        let postNumber: Int
        let raw: String
    }

    private let detail: CommunityTopicDetail
    private var replyResults: [Result<Void, DiscourseError>]
    private var bookmarkResults: [Result<CommunityBookmark, DiscourseError>]
    private let holdsFirstLike: Bool
    private var recordedReplyRequests: [ReplyRequest] = []
    private var recordedLikeRequestCount = 0
    private var recordedUnlikeRequestCount = 0
    private var recordedBookmarkRequestCount = 0
    private var recordedMutationIDs: [String] = []
    private var heldLikeContinuation: CheckedContinuation<Void, Error>?

    init(
        detail: CommunityTopicDetail,
        replyResults: [Result<Void, DiscourseError>] = [],
        bookmarkResults: [Result<CommunityBookmark, DiscourseError>] = [],
        holdsFirstLike: Bool = false
    ) {
        self.detail = detail
        self.replyResults = replyResults
        self.bookmarkResults = bookmarkResults
        self.holdsFirstLike = holdsFirstLike
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [detail.topic] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        guard id == detail.topic.id else { throw DiscourseError.invalidResponse }
        return detail
    }

    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }

    func createReply(topicId: Int, raw: String) async throws {
        try await createReply(topicId: topicId, replyToPostNumber: 1, raw: raw)
    }

    func createReply(topicId: Int, replyToPostNumber: Int, raw: String) async throws {
        recordedReplyRequests.append(
            ReplyRequest(topicID: topicId, postNumber: replyToPostNumber, raw: raw)
        )
        guard !replyResults.isEmpty else { return }
        try replyResults.removeFirst().get()
    }

    func createReply(
        topicId: Int,
        replyToPostNumber: Int,
        raw: String,
        localMutationID: String
    ) async throws {
        recordedMutationIDs.append(localMutationID)
        try await createReply(topicId: topicId, replyToPostNumber: replyToPostNumber, raw: raw)
    }

    func editPost(postId _: Int, raw _: String) async throws {
        throw DiscourseError.permissionDenied
    }

    func likePost(postId _: Int) async throws {
        recordedLikeRequestCount += 1
        guard holdsFirstLike, recordedLikeRequestCount == 1 else { return }
        try await withCheckedThrowingContinuation { continuation in
            heldLikeContinuation = continuation
        }
    }

    func likePost(postId: Int, localMutationID: String) async throws {
        recordedMutationIDs.append(localMutationID)
        try await likePost(postId: postId)
    }

    func unlikePost(postId _: Int) async throws {
        recordedUnlikeRequestCount += 1
    }

    func unlikePost(postId: Int, localMutationID: String) async throws {
        recordedMutationIDs.append(localMutationID)
        try await unlikePost(postId: postId)
    }

    func bookmarkPost(postId _: Int) async throws {
        throw DiscourseError.unsupportedWriteAction("legacy bookmark")
    }

    func createBookmark(postId: Int) async throws -> CommunityBookmark {
        recordedBookmarkRequestCount += 1
        guard !bookmarkResults.isEmpty else {
            return CommunityBookmark(id: 700, postID: postId)
        }
        return try bookmarkResults.removeFirst().get()
    }

    func createBookmark(postId: Int, localMutationID: String) async throws -> CommunityBookmark {
        recordedMutationIDs.append(localMutationID)
        return try await createBookmark(postId: postId)
    }

    func deleteBookmark(bookmarkId _: Int) async throws {}

    func deleteBookmark(bookmarkId: Int, localMutationID: String) async throws {
        recordedMutationIDs.append(localMutationID)
        try await deleteBookmark(bookmarkId: bookmarkId)
    }

    func replyRequests() -> [ReplyRequest] { recordedReplyRequests }
    func replyRequestCount() -> Int { recordedReplyRequests.count }
    func likeRequestCount() -> Int { recordedLikeRequestCount }
    func unlikeRequestCount() -> Int { recordedUnlikeRequestCount }
    func bookmarkRequestCount() -> Int { recordedBookmarkRequestCount }
    func mutationIDs() -> [String] { recordedMutationIDs }

    func waitForLikeRequest() async {
        while heldLikeContinuation == nil { await Task.yield() }
    }

    func finishHeldLike() {
        heldLikeContinuation?.resume()
        heldLikeContinuation = nil
    }
}

private struct AcceptedCommunityMutationReconciler: CommunityMutationReconcilerProtocol {
    let bookmarkID: Int?

    func reconcile(_ attempt: CommunityMutationAttempt) async throws -> CommunityMutationReconciliation {
        .accepted(bookmarkID: bookmarkID)
    }
}

private actor UnknownFailingCommunityMutationWriter: CommunityMutationWriterProtocol {
    enum Failure: String, CaseIterable, Sendable {
        case arbitrary
        case cancellation
    }

    private enum ArbitraryWriterError: Error, Sendable {
        case uncertain
    }

    private let failure: Failure
    private var requests = 0

    init(failure: Failure) {
        self.failure = failure
    }

    func perform(_ attempt: CommunityMutationAttempt) async throws -> CommunityBookmark? {
        _ = attempt
        requests += 1
        switch failure {
        case .arbitrary:
            throw ArbitraryWriterError.uncertain
        case .cancellation:
            throw CancellationError()
        }
    }

    func requestCount() -> Int { requests }
}

@MainActor
private final class MutableCommunityClock: CommunityClockProtocol {
    var now: Date

    init(now: Date) {
        self.now = now
    }
}

@MainActor
private struct WallAdvancingCommunityClock: CommunityClockProtocol {
    let now: Date
    let advancesWithWallClock = true
}

private actor CancellableCommunityPageRepository: CommunityRepositoryProtocol {
    private let suspendsPagination: Bool
    private var topStarted = false
    private var paginationStarted = false
    private var paginationReleased = false
    private var topCancellationCount = 0
    private var paginationCancellationCount = 0
    private var requests = 0

    init(suspendsPagination: Bool = false) {
        self.suspendsPagination = suspendsPagination
    }

    func cancelledTopRequests() -> Int { topCancellationCount }
    func cancelledPaginationRequests() -> Int { paginationCancellationCount }
    func requestCount() -> Int { requests }

    func releasePagination() {
        paginationReleased = true
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        requests += 1
        if continuation != nil, suspendsPagination {
            paginationStarted = true
            do {
                while !paginationReleased {
                    try await Task.sleep(nanoseconds: 1_000_000)
                }
            } catch {
                paginationCancellationCount += 1
                throw error
            }
        }
        if feed == .top(.monthly) {
            topStarted = true
            do {
                try await Task.sleep(nanoseconds: .max)
            } catch {
                topCancellationCount += 1
                throw error
            }
        }
        return CommunityTopicPage(
            topics: [
                CommunityTopic(
                    id: continuation == nil ? 2 : 3,
                    title: continuation == nil ? "Latest" : "Next",
                    postsCount: 1
                )
            ],
            continuation: continuation == nil && suspendsPagination
                ? CommunityPageContinuation(value: "/latest?page=1")
                : nil
        )
    }

    func waitUntilTopStarts() async throws {
        try await waitUntil { topStarted }
    }

    func waitUntilPaginationStarts() async throws {
        try await waitUntil { paginationStarted }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<1_000 {
            if condition() { return }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        throw DiscourseError.invalidResponse
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id: Int) async throws -> CommunityTopicDetail { throw DiscourseError.invalidResponse }
    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor SingleFlightRetryCommunityRepository: CommunityRepositoryProtocol {
    private var requests = 0
    private var retryReleased = false

    func requestCount() -> Int { requests }

    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        requests += 1
        switch requests {
        case 1:
            return CommunityTopicPage(
                topics: [CommunityTopic(id: 1, title: "One", postsCount: 1)],
                continuation: CommunityPageContinuation(value: "/latest?page=1")
            )
        case 2:
            throw DiscourseError.rateLimited(retryAfter: 10)
        case 3:
            while !retryReleased {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
            return CommunityTopicPage(
                topics: [CommunityTopic(id: 2, title: "Two", postsCount: 1)],
                continuation: nil
            )
        default:
            throw DiscourseError.invalidResponse
        }
    }

    func waitUntilRetryStarts() async throws {
        for _ in 0..<1_000 {
            if requests == 3 { return }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        throw DiscourseError.invalidResponse
    }

    func releaseRetry() {
        retryReleased = true
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id: Int) async throws -> CommunityTopicDetail { throw DiscourseError.invalidResponse }
    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor QuarantinedCommunityTopicPaginationRecoveryStore:
    CommunityTopicPaginationRecoveryStoreProtocol {
    func recovery(
        for _: CommunityPaginationRecoveryScope,
        source _: CommunityFeedRecoverySource
    ) -> CommunityTopicPaginationRecoveryReadResult {
        .quarantined
    }

    func replace(_: CommunityTopicPaginationRecovery) {}

    func clear(
        scope _: CommunityPaginationRecoveryScope,
        source _: CommunityFeedRecoverySource
    ) {}

    func clear(scope _: CommunityPaginationRecoveryScope) {}
}

private actor PagedCommunityReadRepositoryStub: CommunityRepositoryProtocol {
    struct Request: Hashable, Sendable {
        let feed: CommunityTopicFeed
        let categoryId: Int?
        let continuation: CommunityPageContinuation?
    }

    private var pageResults: [Request: Result<CommunityTopicPage, DiscourseError>]
    private var capturedRequests: [Request] = []

    init(pages: [Request: Result<CommunityTopicPage, DiscourseError>]) {
        pageResults = pages
    }

    func requests() -> [Request] { capturedRequests }

    func setResult(_ result: Result<CommunityTopicPage, DiscourseError>, for request: Request) {
        pageResults[request] = result
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        let request = Request(feed: feed, categoryId: categoryId, continuation: continuation)
        capturedRequests.append(request)
        guard let result = pageResults[request] else { throw DiscourseError.invalidResponse }
        return try result.get()
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id: Int) async throws -> CommunityTopicDetail { throw DiscourseError.invalidResponse }
    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor CancellableCommunityPostRepository: CommunityRepositoryProtocol {
    private var postPaginationStarted = false
    private var postCancellationCount = 0

    func cancelledPostRequests() -> Int { postCancellationCount }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        switch id {
        case 1:
            return CommunityTopicDetail(
                topic: CommunityTopic(id: 1, title: "First", postsCount: 2),
                posts: [CommunityPost(id: 101, cookedHTML: "<p>First</p>", authorUsername: "first")],
                orderedPostIDs: [101, 102]
            )
        case 2:
            return CommunityTopicDetail(
                topic: CommunityTopic(id: 2, title: "Second", postsCount: 1),
                posts: [CommunityPost(id: 201, cookedHTML: "<p>Second</p>", authorUsername: "second")]
            )
        default:
            throw DiscourseError.invalidResponse
        }
    }

    func fetchTopicPosts(topicID _: Int, postIDs _: [Int]) async throws -> [CommunityPost] {
        postPaginationStarted = true
        do {
            try await Task.sleep(nanoseconds: .max)
            return []
        } catch {
            postCancellationCount += 1
            throw error
        }
    }

    func waitUntilPostPaginationStarts() async throws {
        for _ in 0..<1_000 {
            if postPaginationStarted { return }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        throw DiscourseError.invalidResponse
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor FilteredCommunityTopicRepositoryStub:
    CommunityRepositoryProtocol,
    CommunityTopicFilteringRepositoryProtocol
{
    struct Request: Hashable, Sendable {
        let topicID: Int
        let filter: CommunityTopicPostFilter
    }

    private let reusableDetails: [Request: CommunityTopicDetail]
    private var results: [Request: [Result<CommunityTopicDetail, DiscourseError>]]
    private var heldRequests: Set<Request>
    private var startedRequests: Set<Request> = []
    private var startWaiters: [Request: [CheckedContinuation<Void, Never>]] = [:]
    private var heldContinuations: [Request: CheckedContinuation<Void, Never>] = [:]
    private var requests: [Request] = []

    init(
        details: [Request: CommunityTopicDetail] = [:],
        results: [Request: [Result<CommunityTopicDetail, DiscourseError>]] = [:],
        heldRequests: Set<Request> = []
    ) {
        reusableDetails = details
        self.results = results
        self.heldRequests = heldRequests
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        try await fetchTopic(id: id, filter: .all)
    }

    func fetchTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async throws -> CommunityTopicDetail {
        let request = Request(topicID: id, filter: filter)
        requests.append(request)
        startedRequests.insert(request)
        startWaiters.removeValue(forKey: request)?.forEach { $0.resume() }
        if heldRequests.contains(request) {
            await withCheckedContinuation { continuation in
                heldContinuations[request] = continuation
            }
        }
        if var queue = results[request], !queue.isEmpty {
            let result = queue.removeFirst()
            results[request] = queue
            return try result.get()
        }
        guard let detail = reusableDetails[request] else { throw DiscourseError.invalidResponse }
        return detail
    }

    func recordedRequests() -> [Request] { requests }

    func waitUntilStarted(_ request: Request) async {
        if startedRequests.contains(request) { return }
        await withCheckedContinuation { startWaiters[request, default: []].append($0) }
    }

    func release(_ request: Request) {
        heldRequests.remove(request)
        heldContinuations.removeValue(forKey: request)?.resume()
    }
}

private actor CommunityReadRepositoryStub: CommunityRepositoryProtocol {
    struct TopicPostRequest: Equatable, Sendable {
        let topicID: Int
        let postIDs: [Int]
    }

    private let categories: [CommunityCategory]
    private let topicsByCategory: [Int?: [CommunityTopic]]
    private let searchResults: [CommunityTopic]
    private let topicDetails: [Int: CommunityTopicDetail]
    private let readError: DiscourseError?
    private var categoryFailures: [DiscourseError]
    private var topicPostResults: [Result<[CommunityPost], DiscourseError>]
    private var categoryRequests: [Int?] = []
    private var searchRequests: [String] = []
    private var topicPostRequests: [TopicPostRequest] = []

    init(
        categories: [CommunityCategory] = [],
        topicsByCategory: [Int?: [CommunityTopic]] = [:],
        searchResults: [CommunityTopic] = [],
        topicDetails: [Int: CommunityTopicDetail] = [:],
        readError: DiscourseError? = nil,
        categoryFailures: [DiscourseError] = [],
        topicPostResults: [Result<[CommunityPost], DiscourseError>] = []
    ) {
        self.categories = categories
        self.topicsByCategory = topicsByCategory
        self.searchResults = searchResults
        self.topicDetails = topicDetails
        self.readError = readError
        self.categoryFailures = categoryFailures
        self.topicPostResults = topicPostResults
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        if let readError { throw readError }
        if !categoryFailures.isEmpty { throw categoryFailures.removeFirst() }
        return categories
    }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        if let readError { throw readError }
        categoryRequests.append(categoryId)
        return topicsByCategory[categoryId] ?? []
    }

    func searchTopics(query: String) async throws -> [CommunityTopic] {
        if let readError { throw readError }
        searchRequests.append(query)
        return searchResults
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        if let readError { throw readError }
        guard let detail = topicDetails[id] else { throw DiscourseError.invalidResponse }
        return detail
    }

    func fetchTopicPosts(topicID: Int, postIDs: [Int]) async throws -> [CommunityPost] {
        if let readError { throw readError }
        topicPostRequests.append(TopicPostRequest(topicID: topicID, postIDs: postIDs))
        guard !topicPostResults.isEmpty else { throw DiscourseError.invalidResponse }
        return try topicPostResults.removeFirst().get()
    }

    func requestedCategoryIDs() -> [Int?] { categoryRequests }
    func requestedSearchQueries() -> [String] { searchRequests }
    func requestedTopicPostPages() -> [TopicPostRequest] { topicPostRequests }

    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }

    func createReply(topicId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor MutableCommunityCategoryRepository: CommunityRepositoryProtocol {
    private var categories: [CommunityCategory]

    init(categories: [CommunityCategory]) {
        self.categories = categories
    }

    func replaceCategories(_ categories: [CommunityCategory]) {
        self.categories = categories
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        categories
    }

    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] {
        []
    }

    func searchTopics(query _: String) async throws -> [CommunityTopic] {
        []
    }

    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        throw DiscourseError.invalidResponse
    }

    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }

    func createReply(topicId _: Int, raw _: String) async throws {
        throw DiscourseError.permissionDenied
    }

    func editPost(postId _: Int, raw _: String) async throws {
        throw DiscourseError.permissionDenied
    }

    func likePost(postId _: Int) async throws {
        throw DiscourseError.permissionDenied
    }

    func bookmarkPost(postId _: Int) async throws {
        throw DiscourseError.permissionDenied
    }
}

private actor OutOfOrderPromotedCategoryRepository: CommunityRepositoryProtocol {
    private enum ControlError: Error {
        case categoryRequestDidNotStart(Int)
    }

    private let topicsByCategory: [Int: [CommunityTopic]]
    private var categoryRequestCount = 0
    private var pendingCategoryRequests: [
        Int: CheckedContinuation<[CommunityCategory], Error>
    ] = [:]
    private var categoryIDs: [Int] = []

    init(topicsByCategory: [Int: [CommunityTopic]]) {
        self.topicsByCategory = topicsByCategory
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        categoryRequestCount += 1
        let requestID = categoryRequestCount
        return try await withCheckedThrowingContinuation { continuation in
            pendingCategoryRequests[requestID] = continuation
        }
    }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        guard let categoryId else { return [] }
        categoryIDs.append(categoryId)
        return topicsByCategory[categoryId] ?? []
    }

    func waitUntilCategoryRequestCount(_ expectedCount: Int) async throws {
        for _ in 0..<1_000 {
            if pendingCategoryRequests.count >= expectedCount { return }
            await Task.yield()
        }
        throw ControlError.categoryRequestDidNotStart(expectedCount)
    }

    func finishCategoryRequest(
        _ requestID: Int,
        with categories: [CommunityCategory]
    ) {
        pendingCategoryRequests.removeValue(forKey: requestID)?.resume(returning: categories)
    }

    func requestedCategoryIDs() -> [Int] { categoryIDs }

    func searchTopics(query: String) async throws -> [CommunityTopic] { [] }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        throw DiscourseError.invalidResponse
    }

    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }

    func createReply(topicId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor ControllableCommunityReadRepository: CommunityRepositoryProtocol {
    private enum ControlError: Error {
        case requestDidNotStart(String)
        case waitCancelled(String)
    }

    private var pendingSearches: [String: [CheckedContinuation<[CommunityTopic], Error>]] = [:]
    private var pendingCategories: [Int: [CheckedContinuation<[CommunityTopic], Error>]] = [:]
    private var pendingTopics: [Int: [CheckedContinuation<CommunityTopicDetail, Error>]] = [:]

    func fetchCategories() async throws -> [CommunityCategory] { [] }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        guard let categoryId else { return [] }
        return try await withCheckedThrowingContinuation {
            pendingCategories[categoryId, default: []].append($0)
        }
    }

    func searchTopics(query: String) async throws -> [CommunityTopic] {
        try await withCheckedThrowingContinuation {
            pendingSearches[query, default: []].append($0)
        }
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        try await withCheckedThrowingContinuation {
            pendingTopics[id, default: []].append($0)
        }
    }

    func waitUntilSearchStarts(_ query: String) async throws {
        try await waitUntil("search: \(query)") {
            !(pendingSearches[query]?.isEmpty ?? true)
        }
    }

    func waitUntilCategoryStarts(_ id: Int) async throws {
        try await waitUntil("category: \(id)") {
            !(pendingCategories[id]?.isEmpty ?? true)
        }
    }

    func waitUntilTopicStarts(_ id: Int) async throws {
        try await waitUntil("topic: \(id)") {
            !(pendingTopics[id]?.isEmpty ?? true)
        }
    }

    func finishSearch(_ query: String, with topics: [CommunityTopic]) {
        let waiters = pendingSearches.removeValue(forKey: query) ?? []
        waiters.forEach { $0.resume(returning: topics) }
    }

    func finishCategory(_ id: Int, with topics: [CommunityTopic]) {
        let waiters = pendingCategories.removeValue(forKey: id) ?? []
        waiters.forEach { $0.resume(returning: topics) }
    }

    func finishTopic(_ id: Int, with detail: CommunityTopicDetail) {
        let waiters = pendingTopics.removeValue(forKey: id) ?? []
        waiters.forEach { $0.resume(returning: detail) }
    }

    private func waitUntil(_ description: String, condition: () -> Bool) async throws {
        do {
            for _ in 0..<1_000 {
                if condition() { return }
                try await Task.sleep(nanoseconds: 1_000_000)
            }
        } catch {
            let controlError = ControlError.waitCancelled(description)
            failAllPending(with: controlError)
            throw controlError
        }

        let controlError = ControlError.requestDidNotStart(description)
        failAllPending(with: controlError)
        throw controlError
    }

    private func failAllPending(with error: ControlError) {
        let searchWaiters = pendingSearches.values.flatMap { $0 }
        let categoryWaiters = pendingCategories.values.flatMap { $0 }
        let topicWaiters = pendingTopics.values.flatMap { $0 }
        pendingSearches.removeAll()
        pendingCategories.removeAll()
        pendingTopics.removeAll()
        searchWaiters.forEach { $0.resume(throwing: error) }
        categoryWaiters.forEach { $0.resume(throwing: error) }
        topicWaiters.forEach { $0.resume(throwing: error) }
    }

    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }

    func createReply(topicId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor CountingCommunityReadRepository:
    CommunityRepositoryProtocol,
    CommunityMutationRepositoryProtocol
{
    private var reads = 0

    func readCallCount() -> Int { reads }

    func fetchCategories() async throws -> [CommunityCategory] { reads += 1; return [] }
    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] { reads += 1; return [] }
    func searchTopics(query: String) async throws -> [CommunityTopic] { reads += 1; return [] }
    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        reads += 1
        throw DiscourseError.invalidResponse
    }

    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }

    func createReply(topicId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId: Int, raw: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor HeldRefreshPagedCommunitySearchRepository:
    CommunityRepositoryProtocol,
    CommunityPaginatedSearchRepositoryProtocol
{
    private var initialPage: CommunitySearchPage?
    private let laterPages: [Int: CommunitySearchPage]
    private var capturedPages: [Int] = []
    private var refreshStarted = false
    private var refreshStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var refreshContinuations: [CheckedContinuation<CommunitySearchPage, Error>] = []

    init(
        initialPage: CommunitySearchPage,
        laterPages: [Int: CommunitySearchPage]
    ) {
        self.initialPage = initialPage
        self.laterPages = laterPages
    }

    func requestedPages() -> [Int] { capturedPages }

    func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage {
        capturedPages.append(page)
        if page == 1, let initialPage {
            self.initialPage = nil
            guard initialPage.results.scope == request.scope else {
                throw DiscourseError.invalidResponse
            }
            return initialPage
        }
        if page == 1 {
            refreshStarted = true
            let waiters = refreshStartWaiters
            refreshStartWaiters.removeAll()
            waiters.forEach { $0.resume() }
            let response = try await withCheckedThrowingContinuation { continuation in
                refreshContinuations.append(continuation)
            }
            guard response.results.scope == request.scope else {
                throw DiscourseError.invalidResponse
            }
            return response
        }
        guard let response = laterPages[page], response.results.scope == request.scope else {
            throw DiscourseError.invalidResponse
        }
        return response
    }

    func waitUntilRefreshStarts() async {
        if refreshStarted { return }
        await withCheckedContinuation { continuation in
            if refreshStarted {
                continuation.resume()
            } else {
                refreshStartWaiters.append(continuation)
            }
        }
    }

    func finishRefresh(with page: CommunitySearchPage) {
        let continuations = refreshContinuations
        refreshContinuations.removeAll()
        continuations.forEach { $0.resume(returning: page) }
    }

    func searchCommunity(
        query: String,
        scope: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        let page = try await searchCommunityPage(
            request: CommunityAdvancedSearchRequest(query: query, scope: scope),
            page: 1
        )
        return page.results
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        throw DiscourseError.invalidResponse
    }
}

private actor PagedCommunitySearchRepository:
    CommunityRepositoryProtocol,
    CommunityPaginatedSearchRepositoryProtocol
{
    private let pages: [Int: CommunitySearchPage]
    private var capturedPages: [Int] = []

    init(pages: [Int: CommunitySearchPage]) {
        self.pages = pages
    }

    func requestedPages() -> [Int] { capturedPages }

    func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage {
        capturedPages.append(page)
        guard let result = pages[page], result.results.scope == request.scope else {
            throw DiscourseError.invalidResponse
        }
        return result
    }

    func searchCommunity(
        query: String,
        scope: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        let page = try await searchCommunityPage(
            request: CommunityAdvancedSearchRequest(query: query, scope: scope),
            page: 1
        )
        return page.results
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        throw DiscourseError.invalidResponse
    }
}

private actor SequencedPagedCommunitySearchRepository:
    CommunityRepositoryProtocol,
    CommunityPaginatedSearchRepositoryProtocol
{
    private var pages: [Int: [Result<CommunitySearchPage, DiscourseError>]]
    private var capturedPages: [Int] = []

    init(pages: [Int: [Result<CommunitySearchPage, DiscourseError>]]) {
        self.pages = pages
    }

    func requestedPages() -> [Int] { capturedPages }

    func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage {
        capturedPages.append(page)
        guard var results = pages[page], !results.isEmpty else {
            throw DiscourseError.invalidResponse
        }
        let result = results.removeFirst()
        pages[page] = results
        let response = try result.get()
        guard response.results.scope == request.scope else {
            throw DiscourseError.invalidResponse
        }
        return response
    }

    func searchCommunity(
        query: String,
        scope: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        let response = try await searchCommunityPage(
            request: CommunityAdvancedSearchRequest(query: query, scope: scope),
            page: 1
        )
        return response.results
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        throw DiscourseError.invalidResponse
    }
}

private actor ScopedCommunitySearchRepository: CommunityRepositoryProtocol {
    struct Request: Equatable, Sendable {
        let query: String
        let scope: CommunitySearchScope
    }

    private let results: [CommunitySearchScope: CommunitySearchResults]
    private var capturedRequests: [Request] = []

    init(results: [CommunitySearchScope: CommunitySearchResults]) {
        self.results = results
    }

    func requests() -> [Request] { capturedRequests }

    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults {
        capturedRequests.append(Request(query: query, scope: scope))
        return results[scope] ?? .empty(for: scope)
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail { throw DiscourseError.invalidResponse }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor ControlledCommunityAdvancedSearchStateStore:
    CommunityAdvancedSearchStateStoreProtocol
{
    private var started: [CommunityAdvancedSearchPersistedState] = []
    private var durable: CommunityAdvancedSearchPersistedState?
    private var firstSaveContinuation: CheckedContinuation<Void, Never>?
    private var releasesFirstSaveEarly = false
    private var saveCountWaiters: [(Int, CheckedContinuation<Void, Never>)] = []

    func load() -> CommunityAdvancedSearchPersistedState? { durable }

    func save(_ state: CommunityAdvancedSearchPersistedState) async {
        let index = started.count
        started.append(state)
        resumeSaveCountWaiters()
        if index == 0, !releasesFirstSaveEarly {
            await withCheckedContinuation { continuation in
                firstSaveContinuation = continuation
            }
        }
        durable = state
    }

    func startedStates() -> [CommunityAdvancedSearchPersistedState] { started }

    func durableState() -> CommunityAdvancedSearchPersistedState? { durable }

    func waitUntilSaveCount(_ count: Int) async {
        guard started.count < count else { return }
        await withCheckedContinuation { continuation in
            saveCountWaiters.append((count, continuation))
        }
    }

    func releaseSave(_ index: Int) {
        guard index == 0 else { return }
        if let firstSaveContinuation {
            self.firstSaveContinuation = nil
            firstSaveContinuation.resume()
        } else {
            releasesFirstSaveEarly = true
        }
    }

    private func resumeSaveCountWaiters() {
        var remaining: [(Int, CheckedContinuation<Void, Never>)] = []
        for (count, continuation) in saveCountWaiters {
            if started.count >= count {
                continuation.resume()
            } else {
                remaining.append((count, continuation))
            }
        }
        saveCountWaiters = remaining
    }
}

private actor SequencedScopedCommunitySearchRepository: CommunityRepositoryProtocol {
    struct Request: Equatable, Sendable {
        let query: String
        let scope: CommunitySearchScope
    }

    private var results: [Result<CommunitySearchResults, DiscourseError>]
    private var capturedRequests: [Request] = []

    init(results: [Result<CommunitySearchResults, DiscourseError>]) {
        self.results = results
    }

    func requests() -> [Request] { capturedRequests }

    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults {
        capturedRequests.append(Request(query: query, scope: scope))
        guard !results.isEmpty else { throw DiscourseError.invalidResponse }
        return try results.removeFirst().get()
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail { throw DiscourseError.invalidResponse }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor ControllableScopedCommunitySearchRepository: CommunityRepositoryProtocol {
    struct Request: Hashable, Sendable {
        let query: String
        let scope: CommunitySearchScope
    }

    private enum ControlError: Error {
        case requestDidNotStart
    }

    private var pending: [Request: [CheckedContinuation<CommunitySearchResults, Error>]] = [:]

    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults {
        try await withCheckedThrowingContinuation { continuation in
            pending[Request(query: query, scope: scope), default: []].append(continuation)
        }
    }

    func waitUntilSearchStarts(query: String, scope: CommunitySearchScope) async throws {
        let request = Request(query: query, scope: scope)
        for _ in 0..<1_000 {
            if !(pending[request]?.isEmpty ?? true) { return }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        throw ControlError.requestDidNotStart
    }

    func finish(query: String, scope: CommunitySearchScope, with results: CommunitySearchResults) {
        let continuations = pending.removeValue(forKey: Request(query: query, scope: scope)) ?? []
        continuations.forEach { $0.resume(returning: results) }
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail { throw DiscourseError.invalidResponse }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor SequencedCommunityRecoveryRepository: CommunityRepositoryProtocol {
    private var pageResults: [Result<CommunityTopicPage, DiscourseError>]
    private var searchResults: [Result<CommunitySearchResults, DiscourseError>]
    private var topicResults: [Int: [Result<CommunityTopicDetail, DiscourseError>]]
    private var categoryResults: [Result<[CommunityCategory], DiscourseError>]
    private var pageRequests = 0
    private var searchRequests = 0
    private var categoryRequests = 0
    private var requestedFeeds: [CommunityTopicFeed] = []
    private var requestedCategoryIDs: [Int?] = []
    private var requestedContinuations: [CommunityPageContinuation?] = []

    init(
        pageResults: [Result<CommunityTopicPage, DiscourseError>] = [],
        searchResults: [Result<CommunitySearchResults, DiscourseError>] = [],
        topicResults: [Int: [Result<CommunityTopicDetail, DiscourseError>]] = [:],
        categoryResults: [Result<[CommunityCategory], DiscourseError>] = []
    ) {
        self.pageResults = pageResults
        self.searchResults = searchResults
        self.topicResults = topicResults
        self.categoryResults = categoryResults
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        pageRequests += 1
        requestedFeeds.append(feed)
        requestedCategoryIDs.append(categoryId)
        requestedContinuations.append(continuation)
        guard !pageResults.isEmpty else { throw DiscourseError.invalidResponse }
        return try pageResults.removeFirst().get()
    }

    func searchCommunity(
        query _: String,
        scope _: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        searchRequests += 1
        guard !searchResults.isEmpty else { throw DiscourseError.invalidResponse }
        return try searchResults.removeFirst().get()
    }

    func pageRequestCount() -> Int { pageRequests }
    func searchRequestCount() -> Int { searchRequests }
    func categoryRequestCount() -> Int { categoryRequests }
    func requestedPageFeeds() -> [CommunityTopicFeed] { requestedFeeds }
    func requestedPageCategoryIDs() -> [Int?] { requestedCategoryIDs }
    func requestedPageContinuations() -> [CommunityPageContinuation?] {
        requestedContinuations
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        guard var results = topicResults[id], !results.isEmpty else {
            throw DiscourseError.invalidResponse
        }
        let result = results.removeFirst()
        topicResults[id] = results
        return try result.get()
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        categoryRequests += 1
        guard !categoryResults.isEmpty else { return [] }
        return try categoryResults.removeFirst().get()
    }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor CommunityFeedCooldownCancellationGate {
    private var isSuspended = false
    private var suspensionWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func suspend() async {
        isSuspended = true
        let waiters = suspensionWaiters
        suspensionWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilSuspended() async {
        if isSuspended { return }
        await withCheckedContinuation { suspensionWaiters.append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private final class BlockingCommunityFeedPersistenceGate:
    CommunityFeedRateLimitRecoveryPersistenceGateProtocol,
    @unchecked Sendable {
    private let condition = NSCondition()
    private var isHeld = false
    private var isReleased = false

    func afterLoadBeforeMutation() {
        condition.lock()
        isHeld = true
        condition.broadcast()
        while !isReleased {
            condition.wait()
        }
        condition.unlock()
    }

    func waitUntilHeld() async throws {
        for _ in 0..<1_000 {
            condition.lock()
            let held = isHeld
            condition.unlock()
            if held { return }
            await Task.yield()
        }
        throw DiscourseError.invalidResponse
    }

    func release() {
        condition.lock()
        isReleased = true
        condition.broadcast()
        condition.unlock()
    }
}

private actor TerminalCommunityFeedRateLimitRecoveryStore:
    CommunityFeedRateLimitRecoveryStoreProtocol {
    private let heldSnapshotNumber: Int
    private let recovery: CommunityFeedRateLimitRecovery?
    private var snapshotCalls = 0
    private var replaceCalls = 0
    private var clearCalls = 0
    private var heldContinuation: CheckedContinuation<Void, Never>?
    private var heldWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        heldSnapshotNumber: Int,
        recovery: CommunityFeedRateLimitRecovery? = nil
    ) {
        self.heldSnapshotNumber = heldSnapshotNumber
        self.recovery = recovery
    }

    func snapshot(
        for _: CommunityPaginationRecoveryScope,
        source _: CommunityFeedRecoverySource
    ) async -> CommunityFeedRateLimitRecoverySnapshot {
        snapshotCalls += 1
        if snapshotCalls == heldSnapshotNumber {
            let waiters = heldWaiters
            heldWaiters.removeAll()
            waiters.forEach { $0.resume() }
            await withCheckedContinuation { heldContinuation = $0 }
        }
        return .init(revision: UInt64.max - 1, recovery: recovery)
    }

    func replace(
        _: CommunityFeedRateLimitRecovery,
        ifRevision _: UInt64
    ) -> Bool {
        replaceCalls += 1
        return false
    }

    func clear(
        scope _: CommunityPaginationRecoveryScope,
        source _: CommunityFeedRecoverySource,
        ifRevision _: UInt64
    ) -> Bool {
        clearCalls += 1
        return false
    }

    func clear(
        scope _: CommunityPaginationRecoveryScope
    ) -> CommunityFeedRateLimitRecoveryScopeCleanupResult {
        .failed
    }

    func waitUntilHeld() async throws {
        if heldContinuation != nil { return }
        await withCheckedContinuation { heldWaiters.append($0) }
        guard heldContinuation != nil else { throw DiscourseError.invalidResponse }
    }

    func release() {
        heldContinuation?.resume()
        heldContinuation = nil
    }

    func replaceCallCount() -> Int { replaceCalls }
    func clearCallCount() -> Int { clearCalls }
}

private actor HeldCommunityFeedRateLimitRecoveryStore:
    CommunityFeedRateLimitRecoveryStoreProtocol {
    struct Key: Hashable {
        let scope: CommunityPaginationRecoveryScope
        let source: CommunityFeedRecoverySource
    }

    private struct Entry {
        var revision: UInt64
        var recovery: CommunityFeedRateLimitRecovery?
    }

    private var entries: [Key: Entry]
    private var shouldHoldSnapshot: Bool
    private var shouldHoldReplace: Bool
    private var shouldHoldClear: Bool
    private var shouldHoldClearAfterMutation: Bool
    private var snapshotRelease: CheckedContinuation<Void, Never>?
    private var replaceRelease: CheckedContinuation<Void, Never>?
    private var clearRelease: CheckedContinuation<Void, Never>?
    private var clearAfterMutationRelease: CheckedContinuation<Void, Never>?

    init(
        records: [Key: CommunityFeedRateLimitRecovery] = [:],
        holdNextSnapshot: Bool = false,
        holdNextReplace: Bool = false,
        holdNextClear: Bool = false,
        holdNextClearAfterMutation: Bool = false
    ) {
        entries = records.mapValues { Entry(revision: 0, recovery: $0) }
        shouldHoldSnapshot = holdNextSnapshot
        shouldHoldReplace = holdNextReplace
        shouldHoldClear = holdNextClear
        shouldHoldClearAfterMutation = holdNextClearAfterMutation
    }

    func snapshot(
        for scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) async -> CommunityFeedRateLimitRecoverySnapshot {
        if shouldHoldSnapshot {
            shouldHoldSnapshot = false
            await withCheckedContinuation { snapshotRelease = $0 }
        }
        let entry = entries[Key(scope: scope, source: source)]
        return CommunityFeedRateLimitRecoverySnapshot(
            revision: entry?.revision ?? 0,
            recovery: entry?.recovery
        )
    }

    func replace(
        _ recovery: CommunityFeedRateLimitRecovery,
        ifRevision revision: UInt64
    ) async -> Bool {
        if shouldHoldReplace {
            shouldHoldReplace = false
            await withCheckedContinuation { replaceRelease = $0 }
        }
        let key = Key(scope: recovery.scope, source: recovery.source)
        guard entries[key]?.revision ?? 0 == revision else { return false }
        entries[key] = Entry(revision: revision + 1, recovery: recovery)
        return true
    }

    func clear(
        scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource,
        ifRevision revision: UInt64
    ) async -> Bool {
        if shouldHoldClear {
            shouldHoldClear = false
            await withCheckedContinuation { clearRelease = $0 }
        }
        let key = Key(scope: scope, source: source)
        guard entries[key]?.revision ?? 0 == revision else { return false }
        entries[key] = Entry(revision: revision + 1, recovery: nil)
        if shouldHoldClearAfterMutation {
            shouldHoldClearAfterMutation = false
            await withCheckedContinuation { clearAfterMutationRelease = $0 }
        }
        return true
    }

    func clear(
        scope: CommunityPaginationRecoveryScope
    ) -> CommunityFeedRateLimitRecoveryScopeCleanupResult {
        entries = entries.filter { $0.key.scope != scope }
        return .cleared
    }

    func waitUntilSnapshotHeld() async throws {
        try await waitUntil { snapshotRelease != nil }
    }

    func waitUntilReplaceHeld() async throws {
        try await waitUntil { replaceRelease != nil }
    }

    func waitUntilClearHeld() async throws {
        try await waitUntil { clearRelease != nil }
    }

    func waitUntilClearAfterMutationHeld() async throws {
        try await waitUntil { clearAfterMutationRelease != nil }
    }

    func releaseSnapshot() {
        snapshotRelease?.resume()
        snapshotRelease = nil
    }

    func releaseReplace() {
        replaceRelease?.resume()
        replaceRelease = nil
    }

    func releaseClear() {
        clearRelease?.resume()
        clearRelease = nil
    }

    func releaseClearAfterMutation() {
        clearAfterMutationRelease?.resume()
        clearAfterMutationRelease = nil
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<1_000 {
            if condition() { return }
            await Task.yield()
        }
        throw DiscourseError.invalidResponse
    }
}

private actor SuspendedCommunityRecoveryRepository: CommunityRepositoryProtocol {
    private var fetchCount = 0
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var continuations: [CheckedContinuation<CommunityTopicPage, Error>] = []

    func requestCount() -> Int { fetchCount }

    func fetchTopicPage(
        feed _: CommunityTopicFeed,
        categoryId _: Int?,
        continuation _: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        fetchCount += 1
        if fetchCount == 1 {
            let waiters = startWaiters
            startWaiters.removeAll()
            waiters.forEach { $0.resume() }
        }
        return try await withCheckedThrowingContinuation {
            continuations.append($0)
        }
    }

    func waitUntilRequestStarts() async {
        if fetchCount > 0 { return }
        await withCheckedContinuation { continuation in
            if fetchCount > 0 {
                continuation.resume()
            } else {
                startWaiters.append(continuation)
            }
        }
    }

    func finish(with page: CommunityTopicPage) {
        let pending = continuations
        continuations.removeAll()
        pending.forEach { $0.resume(returning: page) }
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        throw DiscourseError.invalidResponse
    }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor HeldCommunityRefreshRepository: CommunityRepositoryProtocol {
    private var feedStarted = false
    private var searchStarted = false
    private var topicStarted = false
    private var feedStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var searchStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var topicStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var feedContinuations: [CheckedContinuation<CommunityTopicPage, Error>] = []
    private var searchContinuations: [CheckedContinuation<CommunitySearchResults, Error>] = []
    private var topicContinuations: [CheckedContinuation<CommunityTopicDetail, Error>] = []

    func fetchTopicPage(
        feed _: CommunityTopicFeed,
        categoryId _: Int?,
        continuation _: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        feedStarted = true
        let waiters = feedStartWaiters
        feedStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation { feedContinuations.append($0) }
    }

    func searchCommunity(
        query _: String,
        scope _: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        searchStarted = true
        let waiters = searchStartWaiters
        searchStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation { searchContinuations.append($0) }
    }

    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        topicStarted = true
        let waiters = topicStartWaiters
        topicStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation { topicContinuations.append($0) }
    }

    func waitUntilFeedStarts() async {
        if feedStarted { return }
        await withCheckedContinuation { continuation in
            if feedStarted { continuation.resume() } else { feedStartWaiters.append(continuation) }
        }
    }

    func waitUntilSearchStarts() async {
        if searchStarted { return }
        await withCheckedContinuation { continuation in
            if searchStarted { continuation.resume() } else { searchStartWaiters.append(continuation) }
        }
    }

    func waitUntilTopicStarts() async {
        if topicStarted { return }
        await withCheckedContinuation { continuation in
            if topicStarted { continuation.resume() } else { topicStartWaiters.append(continuation) }
        }
    }

    func finishFeed(with page: CommunityTopicPage) {
        let continuations = feedContinuations
        feedContinuations.removeAll()
        continuations.forEach { $0.resume(returning: page) }
    }

    func finishSearch(with results: CommunitySearchResults) {
        let continuations = searchContinuations
        searchContinuations.removeAll()
        continuations.forEach { $0.resume(returning: results) }
    }

    func finishTopic(with detail: CommunityTopicDetail) {
        let continuations = topicContinuations
        topicContinuations.removeAll()
        continuations.forEach { $0.resume(returning: detail) }
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor CommunityRecoveryRegressionRepository: CommunityRepositoryProtocol {
    struct PageRequest: Hashable, Sendable {
        let feed: CommunityTopicFeed
        let continuation: CommunityPageContinuation?
    }

    private var pageResults: [PageRequest: [Result<CommunityTopicPage, DiscourseError>]]
    private var searchResults: [String: [Result<CommunitySearchResults, DiscourseError>]]
    private var topicResults: [Int: [Result<CommunityTopicDetail, DiscourseError>]]
    private var postResults: [Result<[CommunityPost], DiscourseError>]
    private var capturedPageRequests: [PageRequest] = []
    private var capturedSearchRequests: [String] = []
    private var capturedTopicRequests: [Int] = []

    init(
        pageResults: [PageRequest: [Result<CommunityTopicPage, DiscourseError>]] = [:],
        searchResults: [String: [Result<CommunitySearchResults, DiscourseError>]] = [:],
        topicResults: [Int: [Result<CommunityTopicDetail, DiscourseError>]] = [:],
        postResults: [Result<[CommunityPost], DiscourseError>] = []
    ) {
        self.pageResults = pageResults
        self.searchResults = searchResults
        self.topicResults = topicResults
        self.postResults = postResults
    }

    func pageRequests() -> [PageRequest] { capturedPageRequests }
    func searchRequests() -> [String] { capturedSearchRequests }
    func topicRequests() -> [Int] { capturedTopicRequests }

    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId _: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        let request = PageRequest(feed: feed, continuation: continuation)
        capturedPageRequests.append(request)
        guard var results = pageResults[request], !results.isEmpty else {
            throw DiscourseError.invalidResponse
        }
        let result = results.removeFirst()
        pageResults[request] = results
        return try result.get()
    }

    func searchCommunity(
        query: String,
        scope _: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        capturedSearchRequests.append(query)
        guard var results = searchResults[query], !results.isEmpty else {
            throw DiscourseError.invalidResponse
        }
        let result = results.removeFirst()
        searchResults[query] = results
        return try result.get()
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        capturedTopicRequests.append(id)
        guard var results = topicResults[id], !results.isEmpty else {
            throw DiscourseError.invalidResponse
        }
        let result = results.removeFirst()
        topicResults[id] = results
        return try result.get()
    }

    func fetchTopicPosts(
        topicID _: Int,
        postIDs _: [Int]
    ) async throws -> [CommunityPost] {
        guard !postResults.isEmpty else { throw DiscourseError.invalidResponse }
        return try postResults.removeFirst().get()
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor HeldFailingCommunityPaginationRefreshRepository: CommunityRepositoryProtocol {
    private let feedPaginationPage: CommunityTopicPage?
    private let postPaginationResult: [CommunityPost]?
    private var feedRefreshStarted = false
    private var topicRefreshStarted = false
    private var feedStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var topicStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var feedRefreshContinuations: [CheckedContinuation<CommunityTopicPage, Error>] = []
    private var topicRefreshContinuations: [CheckedContinuation<CommunityTopicDetail, Error>] = []

    init(
        feedPaginationPage: CommunityTopicPage? = nil,
        postPaginationResult: [CommunityPost]? = nil
    ) {
        self.feedPaginationPage = feedPaginationPage
        self.postPaginationResult = postPaginationResult
    }

    func fetchTopicPage(
        feed _: CommunityTopicFeed,
        categoryId _: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        if continuation != nil, let feedPaginationPage {
            return feedPaginationPage
        }
        feedRefreshStarted = true
        let waiters = feedStartWaiters
        feedStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation {
            feedRefreshContinuations.append($0)
        }
    }

    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        topicRefreshStarted = true
        let waiters = topicStartWaiters
        topicStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation {
            topicRefreshContinuations.append($0)
        }
    }

    func fetchTopicPosts(
        topicID _: Int,
        postIDs _: [Int]
    ) async throws -> [CommunityPost] {
        guard let postPaginationResult else { throw DiscourseError.invalidResponse }
        return postPaginationResult
    }

    func waitUntilFeedRefreshStarts() async {
        if feedRefreshStarted { return }
        await withCheckedContinuation { continuation in
            if feedRefreshStarted {
                continuation.resume()
            } else {
                feedStartWaiters.append(continuation)
            }
        }
    }

    func waitUntilTopicRefreshStarts() async {
        if topicRefreshStarted { return }
        await withCheckedContinuation { continuation in
            if topicRefreshStarted {
                continuation.resume()
            } else {
                topicStartWaiters.append(continuation)
            }
        }
    }

    func failFeedRefresh(with error: DiscourseError) {
        let continuations = feedRefreshContinuations
        feedRefreshContinuations.removeAll()
        continuations.forEach { $0.resume(throwing: error) }
    }

    func finishFeedRefresh(with page: CommunityTopicPage) {
        let continuations = feedRefreshContinuations
        feedRefreshContinuations.removeAll()
        continuations.forEach { $0.resume(returning: page) }
    }

    func failTopicRefresh(with error: DiscourseError) {
        let continuations = topicRefreshContinuations
        topicRefreshContinuations.removeAll()
        continuations.forEach { $0.resume(throwing: error) }
    }

    func finishTopicRefresh(with detail: CommunityTopicDetail) {
        let continuations = topicRefreshContinuations
        topicRefreshContinuations.removeAll()
        continuations.forEach { $0.resume(returning: detail) }
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor SequencedHeldCommunityRefreshRepository: CommunityRepositoryProtocol {
    private var initialFeedPage: CommunityTopicPage?
    private var initialSearchResults: CommunitySearchResults?
    private var initialTopicDetail: CommunityTopicDetail?
    private var feedRefreshStarted = false
    private var searchRefreshStarted = false
    private var topicRefreshStarted = false
    private var feedStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var searchStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var topicStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var feedContinuations: [CheckedContinuation<CommunityTopicPage, Error>] = []
    private var searchContinuations: [CheckedContinuation<CommunitySearchResults, Error>] = []
    private var topicContinuations: [CheckedContinuation<CommunityTopicDetail, Error>] = []

    init(
        initialFeedPage: CommunityTopicPage? = nil,
        initialSearchResults: CommunitySearchResults? = nil,
        initialTopicDetail: CommunityTopicDetail? = nil
    ) {
        self.initialFeedPage = initialFeedPage
        self.initialSearchResults = initialSearchResults
        self.initialTopicDetail = initialTopicDetail
    }

    func fetchTopicPage(
        feed _: CommunityTopicFeed,
        categoryId _: Int?,
        continuation _: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        if let page = initialFeedPage {
            initialFeedPage = nil
            return page
        }
        feedRefreshStarted = true
        let waiters = feedStartWaiters
        feedStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation { feedContinuations.append($0) }
    }

    func searchCommunity(
        query _: String,
        scope _: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        if let results = initialSearchResults {
            initialSearchResults = nil
            return results
        }
        searchRefreshStarted = true
        let waiters = searchStartWaiters
        searchStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation { searchContinuations.append($0) }
    }

    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        if let detail = initialTopicDetail {
            initialTopicDetail = nil
            return detail
        }
        topicRefreshStarted = true
        let waiters = topicStartWaiters
        topicStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation { topicContinuations.append($0) }
    }

    func waitUntilFeedRefreshStarts() async {
        if feedRefreshStarted { return }
        await withCheckedContinuation { continuation in
            if feedRefreshStarted { continuation.resume() } else { feedStartWaiters.append(continuation) }
        }
    }

    func waitUntilSearchRefreshStarts() async {
        if searchRefreshStarted { return }
        await withCheckedContinuation { continuation in
            if searchRefreshStarted { continuation.resume() } else { searchStartWaiters.append(continuation) }
        }
    }

    func waitUntilTopicRefreshStarts() async {
        if topicRefreshStarted { return }
        await withCheckedContinuation { continuation in
            if topicRefreshStarted { continuation.resume() } else { topicStartWaiters.append(continuation) }
        }
    }

    func finishFeedRefresh(with page: CommunityTopicPage) {
        let continuations = feedContinuations
        feedContinuations.removeAll()
        continuations.forEach { $0.resume(returning: page) }
    }

    func finishSearchRefresh(with results: CommunitySearchResults) {
        let continuations = searchContinuations
        searchContinuations.removeAll()
        continuations.forEach { $0.resume(returning: results) }
    }

    func finishTopicRefresh(with detail: CommunityTopicDetail) {
        let continuations = topicContinuations
        topicContinuations.removeAll()
        continuations.forEach { $0.resume(returning: detail) }
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor OrderedCommunityRefreshPaginationRepository: CommunityRepositoryProtocol {
    private var feedRefreshStarted = false
    private var feedPaginationStarted = false
    private var topicRefreshStarted = false
    private var postPaginationStarted = false
    private var feedPaginationRequests = 0
    private var postPaginationRequests = 0
    private var feedRefreshStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var feedPaginationStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var topicRefreshStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var postPaginationStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var feedRefreshContinuations: [CheckedContinuation<CommunityTopicPage, Error>] = []
    private var feedPaginationContinuations: [CheckedContinuation<CommunityTopicPage, Error>] = []
    private var topicRefreshContinuations: [CheckedContinuation<CommunityTopicDetail, Error>] = []
    private var postPaginationContinuations: [CheckedContinuation<[CommunityPost], Error>] = []

    func fetchTopicPage(
        feed _: CommunityTopicFeed,
        categoryId _: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        if continuation == nil {
            feedRefreshStarted = true
            let waiters = feedRefreshStartWaiters
            feedRefreshStartWaiters.removeAll()
            waiters.forEach { $0.resume() }
            return try await withCheckedThrowingContinuation {
                feedRefreshContinuations.append($0)
            }
        }
        feedPaginationStarted = true
        feedPaginationRequests += 1
        let waiters = feedPaginationStartWaiters
        feedPaginationStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation {
            feedPaginationContinuations.append($0)
        }
    }

    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail {
        topicRefreshStarted = true
        let waiters = topicRefreshStartWaiters
        topicRefreshStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation {
            topicRefreshContinuations.append($0)
        }
    }

    func fetchTopicPosts(
        topicID _: Int,
        postIDs _: [Int]
    ) async throws -> [CommunityPost] {
        postPaginationStarted = true
        postPaginationRequests += 1
        let waiters = postPaginationStartWaiters
        postPaginationStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return try await withCheckedThrowingContinuation {
            postPaginationContinuations.append($0)
        }
    }

    func waitUntilFeedRefreshStarts() async {
        if feedRefreshStarted { return }
        await withCheckedContinuation { continuation in
            if feedRefreshStarted { continuation.resume() } else { feedRefreshStartWaiters.append(continuation) }
        }
    }

    func waitUntilFeedPaginationStarts() async {
        if feedPaginationStarted { return }
        await withCheckedContinuation { continuation in
            if feedPaginationStarted { continuation.resume() } else { feedPaginationStartWaiters.append(continuation) }
        }
    }

    func waitUntilTopicRefreshStarts() async {
        if topicRefreshStarted { return }
        await withCheckedContinuation { continuation in
            if topicRefreshStarted { continuation.resume() } else { topicRefreshStartWaiters.append(continuation) }
        }
    }

    func waitUntilPostPaginationStarts() async {
        if postPaginationStarted { return }
        await withCheckedContinuation { continuation in
            if postPaginationStarted { continuation.resume() } else { postPaginationStartWaiters.append(continuation) }
        }
    }

    func feedPaginationRequestCount() -> Int { feedPaginationRequests }
    func postPaginationRequestCount() -> Int { postPaginationRequests }

    func finishFeedRefresh(with page: CommunityTopicPage) {
        let continuations = feedRefreshContinuations
        feedRefreshContinuations.removeAll()
        continuations.forEach { $0.resume(returning: page) }
    }

    func finishFeedPagination(with page: CommunityTopicPage) {
        let continuations = feedPaginationContinuations
        feedPaginationContinuations.removeAll()
        continuations.forEach { $0.resume(returning: page) }
    }

    func finishTopicRefresh(with detail: CommunityTopicDetail) {
        let continuations = topicRefreshContinuations
        topicRefreshContinuations.removeAll()
        continuations.forEach { $0.resume(returning: detail) }
    }

    func finishPostPagination(with posts: [CommunityPost]) {
        let continuations = postPaginationContinuations
        postPaginationContinuations.removeAll()
        continuations.forEach { $0.resume(returning: posts) }
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func createReply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func likePost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmarkPost(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private actor DelayedCommunitySnapshotStore: CommunitySnapshotStoreProtocol {
    private var feedSnapshots: [CommunitySnapshotSource: CommunitySnapshot<CommunityTopicPage>]
    private var searchSnapshots: [CommunitySnapshotSource: CommunitySnapshot<CommunitySearchSnapshotValue>]
    private var topicSnapshots: [CommunitySnapshotSource: CommunitySnapshot<CommunityTopicDetail>]
    private var heldLookups: Set<CommunitySnapshotSource>
    private var heldSearchReplacements: Set<CommunitySnapshotSource>
    private var startedLookups: Set<CommunitySnapshotSource> = []
    private var startedSearchReplacements: Set<CommunitySnapshotSource> = []
    private var lookupWaiters: [CommunitySnapshotSource: [CheckedContinuation<Void, Never>]] = [:]
    private var replacementWaiters: [CommunitySnapshotSource: [CheckedContinuation<Void, Never>]] = [:]
    private var feedLookupContinuations: [
        CommunitySnapshotSource: CheckedContinuation<CommunitySnapshot<CommunityTopicPage>?, Never>
    ] = [:]
    private var searchLookupContinuations: [
        CommunitySnapshotSource: CheckedContinuation<CommunitySnapshot<CommunitySearchSnapshotValue>?, Never>
    ] = [:]
    private var topicLookupContinuations: [
        CommunitySnapshotSource: CheckedContinuation<CommunitySnapshot<CommunityTopicDetail>?, Never>
    ] = [:]
    private var searchReplacementContinuations: [
        CommunitySnapshotSource: CheckedContinuation<Void, Never>
    ] = [:]
    private var pendingSearchReplacements: [
        CommunitySnapshotSource: CommunitySnapshot<CommunitySearchSnapshotValue>
    ] = [:]

    init(
        feedSnapshots: [CommunitySnapshotSource: CommunitySnapshot<CommunityTopicPage>] = [:],
        searchSnapshots: [CommunitySnapshotSource: CommunitySnapshot<CommunitySearchSnapshotValue>] = [:],
        topicSnapshots: [CommunitySnapshotSource: CommunitySnapshot<CommunityTopicDetail>] = [:],
        heldLookups: Set<CommunitySnapshotSource> = [],
        heldSearchReplacements: Set<CommunitySnapshotSource> = []
    ) {
        self.feedSnapshots = feedSnapshots
        self.searchSnapshots = searchSnapshots
        self.topicSnapshots = topicSnapshots
        self.heldLookups = heldLookups
        self.heldSearchReplacements = heldSearchReplacements
    }

    func feedSnapshot(
        for source: CommunitySnapshotSource,
        in _: CommunitySnapshotPartition
    ) async -> CommunitySnapshot<CommunityTopicPage>? {
        guard heldLookups.contains(source) else { return feedSnapshots[source] }
        markLookupStarted(source)
        return await withCheckedContinuation { feedLookupContinuations[source] = $0 }
    }

    func replaceFeedSnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicPage>,
        in _: CommunitySnapshotPartition
    ) {
        feedSnapshots[snapshot.source] = snapshot
    }

    func searchSnapshot(
        for source: CommunitySnapshotSource,
        in _: CommunitySnapshotPartition
    ) async -> CommunitySnapshot<CommunitySearchSnapshotValue>? {
        guard heldLookups.contains(source) else { return searchSnapshots[source] }
        markLookupStarted(source)
        return await withCheckedContinuation { searchLookupContinuations[source] = $0 }
    }

    func replaceSearchSnapshot(
        _ snapshot: CommunitySnapshot<CommunitySearchSnapshotValue>,
        in _: CommunitySnapshotPartition
    ) async {
        guard heldSearchReplacements.contains(snapshot.source) else {
            searchSnapshots[snapshot.source] = snapshot
            return
        }
        markSearchReplacementStarted(snapshot.source)
        pendingSearchReplacements[snapshot.source] = snapshot
        await withCheckedContinuation { searchReplacementContinuations[snapshot.source] = $0 }
    }

    func topicSnapshot(
        for source: CommunitySnapshotSource,
        in _: CommunitySnapshotPartition
    ) async -> CommunitySnapshot<CommunityTopicDetail>? {
        guard heldLookups.contains(source) else { return topicSnapshots[source] }
        markLookupStarted(source)
        return await withCheckedContinuation { topicLookupContinuations[source] = $0 }
    }

    func replaceTopicSnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicDetail>,
        in _: CommunitySnapshotPartition
    ) {
        topicSnapshots[snapshot.source] = snapshot
    }

    func clear(partition _: CommunitySnapshotPartition) {
        feedSnapshots.removeAll()
        searchSnapshots.removeAll()
        topicSnapshots.removeAll()
    }

    func holdLookup(_ source: CommunitySnapshotSource) {
        heldLookups.insert(source)
        startedLookups.remove(source)
    }

    func waitUntilLookupStarts(_ source: CommunitySnapshotSource) async {
        if startedLookups.contains(source) { return }
        await withCheckedContinuation { continuation in
            if startedLookups.contains(source) {
                continuation.resume()
            } else {
                lookupWaiters[source, default: []].append(continuation)
            }
        }
    }

    func releaseLookup(_ source: CommunitySnapshotSource) {
        heldLookups.remove(source)
        switch source {
        case .feed:
            feedLookupContinuations.removeValue(forKey: source)?.resume(
                returning: feedSnapshots[source]
            )
        case .search, .advancedSearch:
            searchLookupContinuations.removeValue(forKey: source)?.resume(
                returning: searchSnapshots[source]
            )
        case .topic:
            topicLookupContinuations.removeValue(forKey: source)?.resume(
                returning: topicSnapshots[source]
            )
        }
    }

    func waitUntilSearchReplacementStarts(_ source: CommunitySnapshotSource) async {
        if startedSearchReplacements.contains(source) { return }
        await withCheckedContinuation { continuation in
            if startedSearchReplacements.contains(source) {
                continuation.resume()
            } else {
                replacementWaiters[source, default: []].append(continuation)
            }
        }
    }

    func releaseSearchReplacement(_ source: CommunitySnapshotSource) {
        heldSearchReplacements.remove(source)
        if let snapshot = pendingSearchReplacements.removeValue(forKey: source) {
            searchSnapshots[source] = snapshot
        }
        searchReplacementContinuations.removeValue(forKey: source)?.resume()
    }

    private func markLookupStarted(_ source: CommunitySnapshotSource) {
        startedLookups.insert(source)
        let waiters = lookupWaiters.removeValue(forKey: source) ?? []
        waiters.forEach { $0.resume() }
    }

    private func markSearchReplacementStarted(_ source: CommunitySnapshotSource) {
        startedSearchReplacements.insert(source)
        let waiters = replacementWaiters.removeValue(forKey: source) ?? []
        waiters.forEach { $0.resume() }
    }
}

private struct MockDiscourseAPIClient: DiscourseAPIClientProtocol {
    var categories: [CommunityCategory] = []
    var topics: [CommunityTopic] = []
    var topicDetail: CommunityTopicDetail = CommunityTopicDetail(
        topic: CommunityTopic(id: 0, title: "", postsCount: 0),
        posts: []
    )

    func fetchCategories() async throws -> [CommunityCategory] {
        categories
    }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        topics
    }

    func searchTopics(query: String) async throws -> [CommunityTopic] {
        topics
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        topicDetail
    }

    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        CommunityTopic(id: 1, title: title, postsCount: 1)
    }

    func reply(topicId: Int, raw: String) async throws {}

    func editPost(postId: Int, raw: String) async throws {}

    func like(postId: Int) async throws {}

    func bookmark(postId: Int) async throws {}
}

private actor RecordingCommunitySearchAPIClient: DiscourseAPIClientProtocol {
    struct Request: Equatable, Sendable {
        let query: String
        let scope: CommunitySearchScope
    }

    private let result: CommunitySearchResults
    private var capturedRequests: [Request] = []

    init(result: CommunitySearchResults) {
        self.result = result
    }

    func requests() -> [Request] { capturedRequests }

    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults {
        capturedRequests.append(Request(query: query, scope: scope))
        return result
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId _: Int?) async throws -> [CommunityTopic] { [] }
    func searchTopics(query _: String) async throws -> [CommunityTopic] { [] }
    func fetchTopic(id _: Int) async throws -> CommunityTopicDetail { throw DiscourseError.invalidResponse }
    func createTopic(title _: String, raw _: String, categoryId _: Int?) async throws -> CommunityTopic {
        throw DiscourseError.permissionDenied
    }
    func reply(topicId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func editPost(postId _: Int, raw _: String) async throws { throw DiscourseError.permissionDenied }
    func like(postId _: Int) async throws { throw DiscourseError.permissionDenied }
    func bookmark(postId _: Int) async throws { throw DiscourseError.permissionDenied }
}

private struct MockCommunityActionService: CommunityActionServiceProtocol {
    var createdTopic: CommunityTopic

    init(createdTopic: CommunityTopic = CommunityTopic(id: 1, title: "Topic", postsCount: 1)) {
        self.createdTopic = createdTopic
    }

    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        createdTopic
    }

    func createReply(topicId: Int, raw: String) async throws {}

    func editPost(postId: Int, raw: String) async throws {}

    func likePost(postId: Int) async throws {}

    func bookmarkPost(postId: Int) async throws {}
}

@MainActor
private final class CommunityClipboardStub: CommunityClipboardWriting {
    private let result: Bool
    private(set) var values: [String] = []

    init(result: Bool) {
        self.result = result
    }

    func copy(_ value: String) -> Bool {
        values.append(value)
        return result
    }
}

@MainActor
private final class CommunityActivityControllerFactorySpy: CommunityActivityControllerFactory {
    private(set) var constructionCount = 0

    func makeController(
        request _: CommunityShareRequest,
        onResult _: @escaping @MainActor (CommunityLinkActionOutcome) -> Void
    ) -> UIActivityViewController {
        constructionCount += 1
        return UIActivityViewController(activityItems: [], applicationActivities: nil)
    }
}
