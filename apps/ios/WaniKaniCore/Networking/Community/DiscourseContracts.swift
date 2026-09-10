import Foundation

public struct CommunityCategory: Codable, Hashable, Sendable {
    public let id: Int
    public let name: String
    /// Server-authored route component. Display names are never used as route identity.
    public let slug: String?
    /// Server-authored parent identity for native category hierarchy and route validation.
    public let parentCategoryID: Int?
    /// Plain-text catalog description shown on the official Categories surface.
    public let descriptionText: String?
    /// Six-digit server-authored semantic color, without assuming a leading `#`.
    public let colorHex: String?
    /// Total public topic count when the catalog response provides it.
    public let topicCount: Int?
    /// Recent topic rate shown by the official category catalog.
    public let topicsPerWeek: Int?
    /// Server-authored topic previews nested in a top-level category catalog row.
    /// `nil` preserves compatibility with older cached category values.
    public let catalogTopics: [CommunityTopic]?

    public init(
        id: Int,
        name: String,
        slug: String? = nil,
        parentCategoryID: Int? = nil,
        descriptionText: String? = nil,
        colorHex: String? = nil,
        topicCount: Int? = nil,
        topicsPerWeek: Int? = nil,
        catalogTopics: [CommunityTopic]? = nil
    ) {
        self.id = id
        self.name = name
        self.slug = slug
        self.parentCategoryID = parentCategoryID
        self.descriptionText = descriptionText
        self.colorHex = colorHex
        self.topicCount = topicCount
        self.topicsPerWeek = topicsPerWeek
        self.catalogTopics = catalogTopics
    }
}

/// One public participant attached to a Community topic-list row.
public struct CommunityTopicParticipant: Codable, Hashable, Sendable {
    public let userID: Int
    public let username: String
    public let displayName: String?
    /// Server-authored avatar template retained for a policy-enforced image loader.
    public let avatarTemplate: String?
    /// Whether Discourse explicitly identified this user as the topic's most recent poster.
    /// `nil` preserves the unknown role of older cached topic snapshots.
    public let isLatestPoster: Bool?

    public init(
        userID: Int,
        username: String,
        displayName: String? = nil,
        avatarTemplate: String? = nil,
        isLatestPoster: Bool? = nil
    ) {
        self.userID = userID
        self.username = username
        self.displayName = displayName
        self.avatarTemplate = avatarTemplate
        self.isLatestPoster = isLatestPoster
    }
}

public struct CommunityTopic: Codable, Hashable, Sendable {
    public let id: Int
    public let title: String
    public let postsCount: Int
    /// Server-authored route component used when constructing canonical Community links.
    public let slug: String?
    public let categoryID: Int?
    public let isPinned: Bool
    public let isClosed: Bool
    public let isSolved: Bool
    public let createdAt: Date?
    public let lastPostedAt: Date?
    public let viewCount: Int?
    public let likeCount: Int?
    public let participants: [CommunityTopicParticipant]
    /// Optional server-authored topic-list excerpt. Consumers must sanitize HTML.
    public let excerptHTML: String?

    public init(
        id: Int,
        title: String,
        postsCount: Int,
        slug: String? = nil,
        categoryID: Int? = nil,
        isPinned: Bool = false,
        isClosed: Bool = false,
        isSolved: Bool = false,
        createdAt: Date? = nil,
        lastPostedAt: Date? = nil,
        viewCount: Int? = nil,
        likeCount: Int? = nil,
        participants: [CommunityTopicParticipant] = [],
        excerptHTML: String? = nil
    ) {
        self.id = id
        self.title = title
        self.postsCount = postsCount
        self.slug = slug
        self.categoryID = categoryID
        self.isPinned = isPinned
        self.isClosed = isClosed
        self.isSolved = isSolved
        self.createdAt = createdAt
        self.lastPostedAt = lastPostedAt
        self.viewCount = viewCount
        self.likeCount = likeCount
        self.participants = participants
        self.excerptHTML = excerptHTML
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case postsCount
        case slug
        case categoryID
        case isPinned
        case isClosed
        case isSolved
        case createdAt
        case lastPostedAt
        case viewCount
        case likeCount
        case participants
        case excerptHTML
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(Int.self, forKey: .id),
            title: try container.decode(String.self, forKey: .title),
            postsCount: try container.decode(Int.self, forKey: .postsCount),
            slug: try container.decodeIfPresent(String.self, forKey: .slug),
            categoryID: try container.decodeIfPresent(Int.self, forKey: .categoryID),
            isPinned: try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false,
            isClosed: try container.decodeIfPresent(Bool.self, forKey: .isClosed) ?? false,
            isSolved: try container.decodeIfPresent(Bool.self, forKey: .isSolved) ?? false,
            createdAt: try container.decodeIfPresent(Date.self, forKey: .createdAt),
            lastPostedAt: try container.decodeIfPresent(Date.self, forKey: .lastPostedAt),
            viewCount: try container.decodeIfPresent(Int.self, forKey: .viewCount),
            likeCount: try container.decodeIfPresent(Int.self, forKey: .likeCount),
            participants: try container.decodeIfPresent(
                [CommunityTopicParticipant].self,
                forKey: .participants
            ) ?? [],
            excerptHTML: try container.decodeIfPresent(String.self, forKey: .excerptHTML)
        )
    }
}

/// A time window accepted by Discourse's Top topics feed.
public enum CommunityTopPeriod: String, Codable, CaseIterable, Hashable, Sendable {
    case daily
    case weekly
    case monthly
    case quarterly
    case yearly
    case all
}

/// A native Community topic-list destination.
public enum CommunityTopicFeed: Codable, Hashable, Sendable {
    case latest
    case top(CommunityTopPeriod)
}

/// A server-authored projection of one Community topic's post stream.
public enum CommunityTopicPostFilter: String, Codable, CaseIterable, Hashable, Sendable {
    /// The complete canonical post stream, loaded in bounded pages where necessary.
    case all
    /// Discourse's server-ranked summary projection, requested with `filter=summary`.
    case topReplies

    /// Query value accepted by the official Discourse topic endpoint.
    public var websiteQueryValue: String? {
        switch self {
        case .all: nil
        case .topReplies: "summary"
        }
    }
}

/// Optional capability for repositories that expose Discourse's topic projections.
///
/// Keeping this separate from the baseline read repository lets older read-only
/// integrations fail closed instead of silently treating Top Replies as All Posts.
public protocol CommunityTopicFilteringRepositoryProtocol: Sendable {
    func fetchTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async throws -> CommunityTopicDetail
}

/// An opaque, server-issued continuation for the next Community topic page.
public struct CommunityPageContinuation: Codable, Hashable, Sendable {
    public let value: String

    public init(value: String) {
        self.value = value
    }
}

/// One server page of Community topics and its optional next-page continuation.
public struct CommunityTopicPage: Codable, Hashable, Sendable {
    public let topics: [CommunityTopic]
    public let continuation: CommunityPageContinuation?

    public init(topics: [CommunityTopic], continuation: CommunityPageContinuation?) {
        self.topics = topics
        self.continuation = continuation
    }
}

/// The three public result families exposed by the official Community Search surface.
public enum CommunitySearchScope: String, Codable, CaseIterable, Hashable, Sendable {
    case topicsAndPosts
    case categories
    case users

    /// The exact label used by the current official signed-out search scope control.
    public var displayName: String {
        switch self {
        case .topicsAndPosts: "Posts"
        case .categories: "Categories"
        case .users: "Users"
        }
    }

    /// The public website query value used when a non-default scope is selected.
    public var websiteSearchType: String? {
        switch self {
        case .topicsAndPosts: nil
        case .categories: "categories_tags"
        case .users: "users"
        }
    }
}

/// A server-authored category identity used by Community advanced search.
public struct CommunitySearchCategoryFilter: Codable, Hashable, Sendable {
    public let id: Int
    public let slug: String

    public init(id: Int, slug: String) {
        self.id = id
        self.slug = slug
    }
}

/// Topic/post predicates exposed by the official signed-out advanced-search form.
public enum CommunitySearchTopicPostFilter:
    String,
    Codable,
    CaseIterable,
    Hashable,
    Sendable
{
    case firstPost
    case pinned
    case wiki
    case includesImages
    case titleOnly

    public var displayName: String {
        switch self {
        case .firstPost: "are the very first post"
        case .pinned: "are pinned"
        case .wiki: "are wiki"
        case .includesImages: "include images"
        case .titleOnly: "Matching in title only"
        }
    }

    /// The exact Discourse search term represented by this selector value.
    public var queryTerm: String {
        switch self {
        case .firstPost: "in:first"
        case .pinned: "in:pinned"
        case .wiki: "in:wiki"
        case .includesImages: "with:images"
        case .titleOnly: "in:title"
        }
    }

    /// Removes duplicates and returns selected values in the official selector order.
    public static func officialOrder(
        _ filters: [CommunitySearchTopicPostFilter]
    ) -> [CommunitySearchTopicPostFilter] {
        let selected = Set(filters)
        return allCases.filter(selected.contains)
    }
}

/// Topic-location predicates exposed by the official signed-out advanced-search form.
public enum CommunitySearchTopicLocation:
    String,
    Codable,
    CaseIterable,
    Hashable,
    Sendable
{
    case any
    case open
    case closed
    case publiclyVisible = "public"
    case archived
    case zeroReplies = "noreplies"
    case singleUser = "single_user"
    case solved
    case unsolved

    public var displayName: String {
        switch self {
        case .any: "any"
        case .open: "are open"
        case .closed: "are closed"
        case .publiclyVisible: "are public"
        case .archived: "are archived"
        case .zeroReplies: "have zero replies"
        case .singleUser: "contain a single user"
        case .solved: "are solved"
        case .unsolved: "are unsolved"
        }
    }

    /// The exact Discourse search term, or nil when no location predicate is selected.
    public var queryTerm: String? {
        guard self != .any else { return nil }
        return "status:\(rawValue)"
    }
}

/// Date comparisons exposed by the official advanced-search form.
public enum CommunitySearchDateRelation: String, Codable, CaseIterable, Hashable, Sendable {
    case before
    case after

    public var displayName: String { rawValue }
}

/// Sort values exposed by the official signed-out advanced-search form.
public enum CommunitySearchSort: String, Codable, CaseIterable, Hashable, Sendable {
    case relevance
    case latestPost = "latest"
    case mostLiked = "likes"
    case mostViewed = "views"
    case latestTopic = "latest_topic"
    case mostVotes = "votes"

    public var displayName: String {
        switch self {
        case .relevance: "Relevance"
        case .latestPost: "Latest Post"
        case .mostLiked: "Most Liked"
        case .mostViewed: "Most Viewed"
        case .latestTopic: "Latest Topic"
        case .mostVotes: "Most Votes"
        }
    }

    /// The exact Discourse search term, or nil for the server's relevance default.
    public var queryTerm: String? {
        guard self != .relevance else { return nil }
        return "order:\(rawValue)"
    }
}

/// Raw numeric range fields retained by the form until local validation succeeds.
public struct CommunitySearchNumericRangeInput: Codable, Hashable, Sendable {
    public var minimum: String
    public var maximum: String

    public init(minimum: String = "", maximum: String = "") {
        self.minimum = minimum
        self.maximum = maximum
    }

    public var isEmpty: Bool {
        minimum.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && maximum.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// A locally validated, nonnegative numeric range sent to Community Search.
public struct CommunitySearchNumericRange: Codable, Hashable, Sendable {
    public let minimum: Int?
    public let maximum: Int?

    public init(minimum: Int? = nil, maximum: Int? = nil) {
        self.minimum = minimum
        self.maximum = maximum
    }
}

/// Locally editable advanced-search fields. Selectors expose only observed values.
public struct CommunityAdvancedSearchFilters: Codable, Hashable, Sendable {
    public var category: CommunitySearchCategoryFilter?
    public var topicPostFilters: [CommunitySearchTopicPostFilter] {
        didSet {
            topicPostFilters = CommunitySearchTopicPostFilter.officialOrder(topicPostFilters)
        }
    }
    public var topicLocation: CommunitySearchTopicLocation
    public var authorInput: String
    public var postedDateRelation: CommunitySearchDateRelation?
    public var postedDateInput: String
    public var postCount: CommunitySearchNumericRangeInput
    public var viewCount: CommunitySearchNumericRangeInput

    public init(
        category: CommunitySearchCategoryFilter? = nil,
        topicPostFilters: [CommunitySearchTopicPostFilter] = [],
        topicLocation: CommunitySearchTopicLocation = .any,
        authorInput: String = "",
        postedDateRelation: CommunitySearchDateRelation? = nil,
        postedDateInput: String = "",
        postCount: CommunitySearchNumericRangeInput = .init(),
        viewCount: CommunitySearchNumericRangeInput = .init()
    ) {
        self.category = category
        self.topicPostFilters = CommunitySearchTopicPostFilter.officialOrder(topicPostFilters)
        self.topicLocation = topicLocation
        self.authorInput = authorInput
        self.postedDateRelation = postedDateRelation
        self.postedDateInput = postedDateInput
        self.postCount = postCount
        self.viewCount = viewCount
    }

    public var activeFilterCount: Int {
        var count = 0
        if category != nil { count += 1 }
        count += topicPostFilters.count
        if topicLocation != .any { count += 1 }
        if !authorInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { count += 1 }
        if postedDateRelation != nil
            || !postedDateInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            count += 1
        }
        if !postCount.isEmpty { count += 1 }
        if !viewCount.isEmpty { count += 1 }
        return count
    }

    private enum CodingKeys: String, CodingKey {
        case category
        case topicPostFilters
        case topicPostFilter
        case topicLocation
        case authorInput
        case postedDateRelation
        case postedDateInput
        case postCount
        case viewCount
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        category = try container.decodeIfPresent(
            CommunitySearchCategoryFilter.self,
            forKey: .category
        )
        if let filters = try container.decodeIfPresent(
            [CommunitySearchTopicPostFilter].self,
            forKey: .topicPostFilters
        ) {
            topicPostFilters = CommunitySearchTopicPostFilter.officialOrder(filters)
        } else if let legacyFilter = try container.decodeIfPresent(
            CommunitySearchTopicPostFilter.self,
            forKey: .topicPostFilter
        ) {
            topicPostFilters = [legacyFilter]
        } else {
            topicPostFilters = []
        }
        topicLocation = try container.decodeIfPresent(
            CommunitySearchTopicLocation.self,
            forKey: .topicLocation
        ) ?? .any
        authorInput = try container.decodeIfPresent(String.self, forKey: .authorInput) ?? ""
        postedDateRelation = try container.decodeIfPresent(
            CommunitySearchDateRelation.self,
            forKey: .postedDateRelation
        )
        postedDateInput = try container.decodeIfPresent(
            String.self,
            forKey: .postedDateInput
        ) ?? ""
        postCount = try container.decodeIfPresent(
            CommunitySearchNumericRangeInput.self,
            forKey: .postCount
        ) ?? .init()
        viewCount = try container.decodeIfPresent(
            CommunitySearchNumericRangeInput.self,
            forKey: .viewCount
        ) ?? .init()
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(category, forKey: .category)
        if !topicPostFilters.isEmpty {
            try container.encode(topicPostFilters, forKey: .topicPostFilters)
        }
        try container.encode(topicLocation, forKey: .topicLocation)
        try container.encode(authorInput, forKey: .authorInput)
        try container.encodeIfPresent(postedDateRelation, forKey: .postedDateRelation)
        try container.encode(postedDateInput, forKey: .postedDateInput)
        try container.encode(postCount, forKey: .postCount)
        try container.encode(viewCount, forKey: .viewCount)
    }

    /// Normalizes all fields and rejects invalid input before repository dispatch.
    public func validatedRequest(
        query: String,
        scope: CommunitySearchScope,
        sort: CommunitySearchSort
    ) throws -> CommunityAdvancedSearchRequest {
        let normalizedQuery = Self.normalizedWords(query)
        guard !normalizedQuery.isEmpty else {
            throw CommunityAdvancedSearchValidationError.emptyQuery
        }
        try Self.validateReservedOperators(in: normalizedQuery)
        let category = try validatedCategory()
        let author = try validatedAuthor()
        let postedDate = try validatedPostedDate()
        let postCount = try validatedRange(
            postCount,
            invalidMinimum: .invalidPostCountMinimum,
            invalidMaximum: .invalidPostCountMaximum,
            descending: .descendingPostCountRange
        )
        let viewCount = try validatedRange(
            viewCount,
            invalidMinimum: .invalidViewCountMinimum,
            invalidMaximum: .invalidViewCountMaximum,
            descending: .descendingViewCountRange
        )
        return CommunityAdvancedSearchRequest(
            query: normalizedQuery,
            scope: scope,
            category: category,
            topicPostFilters: topicPostFilters,
            topicLocation: topicLocation,
            authorUsername: author,
            postedDate: postedDate,
            postCount: postCount,
            viewCount: viewCount,
            sort: sort
        )
    }

    private func validatedCategory() throws -> CommunitySearchCategoryFilter? {
        guard let category else { return nil }
        let slug = category.slug.trimmingCharacters(in: .whitespacesAndNewlines)
        guard category.id > 0,
              !slug.isEmpty,
              slug.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
            throw CommunityAdvancedSearchValidationError.invalidCategory
        }
        return CommunitySearchCategoryFilter(id: category.id, slug: slug)
    }

    private func validatedAuthor() throws -> String? {
        var author = authorInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if author.hasPrefix("@") { author.removeFirst() }
        guard !author.isEmpty else { return nil }
        guard author.allSatisfy({
            $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == "."
        }) else {
            throw CommunityAdvancedSearchValidationError.invalidAuthor
        }
        return author
    }

    private func validatedPostedDate() throws -> CommunitySearchPostedDate? {
        let rawDate = postedDateInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard postedDateRelation != nil || !rawDate.isEmpty else { return nil }
        guard let relation = postedDateRelation, !rawDate.isEmpty else {
            throw CommunityAdvancedSearchValidationError.incompletePostedDate
        }
        guard CommunitySearchPostedDate.isValidISODate(rawDate) else {
            throw CommunityAdvancedSearchValidationError.invalidPostedDate
        }
        return CommunitySearchPostedDate(relation: relation, isoDate: rawDate)
    }

    private func validatedRange(
        _ input: CommunitySearchNumericRangeInput,
        invalidMinimum: CommunityAdvancedSearchValidationError,
        invalidMaximum: CommunityAdvancedSearchValidationError,
        descending: CommunityAdvancedSearchValidationError
    ) throws -> CommunitySearchNumericRange {
        let minimum = try Self.validatedInteger(input.minimum, error: invalidMinimum)
        let maximum = try Self.validatedInteger(input.maximum, error: invalidMaximum)
        if let minimum, let maximum, minimum > maximum { throw descending }
        return CommunitySearchNumericRange(minimum: minimum, maximum: maximum)
    }

    private static func validatedInteger(
        _ rawValue: String,
        error: CommunityAdvancedSearchValidationError
    ) throws -> Int? {
        let normalized = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }
        guard let value = Int(normalized), value >= 0 else { throw error }
        return value
    }

    private static func normalizedWords(_ value: String) -> String {
        value.split(whereSeparator: \Character.isWhitespace).joined(separator: " ")
    }

    private static func validateReservedOperators(in query: String) throws {
        let tokens = Set(query.split(whereSeparator: \Character.isWhitespace).map {
            $0.lowercased()
        })
        let topicPostTerms = Set(CommunitySearchTopicPostFilter.allCases.map(\.queryTerm))
        if !tokens.isDisjoint(with: topicPostTerms) {
            throw CommunityAdvancedSearchValidationError.reservedTopicPostOperator
        }
        let topicStatusTerms = Set(CommunitySearchTopicLocation.allCases.compactMap(\.queryTerm))
        if !tokens.isDisjoint(with: topicStatusTerms) {
            throw CommunityAdvancedSearchValidationError.reservedTopicStatusOperator
        }
        let sortTerms = Set(CommunitySearchSort.allCases.compactMap(\.queryTerm))
        if !tokens.isDisjoint(with: sortTerms) {
            throw CommunityAdvancedSearchValidationError.reservedSortOperator
        }
    }
}

/// A complete calendar date paired with its observed advanced-search relation.
public struct CommunitySearchPostedDate: Codable, Hashable, Sendable {
    public let relation: CommunitySearchDateRelation
    public let isoDate: String

    public init(relation: CommunitySearchDateRelation, isoDate: String) {
        self.relation = relation
        self.isoDate = isoDate
    }

    fileprivate static func isValidISODate(_ value: String) -> Bool {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4,
              parts[1].count == 2,
              parts[2].count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else { return false }
        var calendar = Calendar(identifier: .gregorian)
        if let utc = TimeZone(secondsFromGMT: 0) {
            calendar.timeZone = utc
        }
        let components = DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: year,
            month: month,
            day: day
        )
        guard let date = calendar.date(from: components) else { return false }
        let resolved = calendar.dateComponents([.year, .month, .day], from: date)
        return resolved.year == year && resolved.month == month && resolved.day == day
    }
}

/// A normalized, deterministic, GET-only Community advanced-search request.
public struct CommunityAdvancedSearchRequest: Codable, Hashable, Sendable {
    public let query: String
    public let scope: CommunitySearchScope
    public let category: CommunitySearchCategoryFilter?
    public let topicPostFilters: [CommunitySearchTopicPostFilter]
    public let topicLocation: CommunitySearchTopicLocation
    public let authorUsername: String?
    public let postedDate: CommunitySearchPostedDate?
    public let postCount: CommunitySearchNumericRange
    public let viewCount: CommunitySearchNumericRange
    public let sort: CommunitySearchSort

    public init(
        query: String,
        scope: CommunitySearchScope,
        category: CommunitySearchCategoryFilter? = nil,
        topicPostFilters: [CommunitySearchTopicPostFilter] = [],
        topicLocation: CommunitySearchTopicLocation = .any,
        authorUsername: String? = nil,
        postedDate: CommunitySearchPostedDate? = nil,
        postCount: CommunitySearchNumericRange = .init(),
        viewCount: CommunitySearchNumericRange = .init(),
        sort: CommunitySearchSort = .relevance
    ) {
        self.query = query
        self.scope = scope
        self.category = category
        self.topicPostFilters = CommunitySearchTopicPostFilter.officialOrder(topicPostFilters)
        self.topicLocation = topicLocation
        self.authorUsername = authorUsername
        self.postedDate = postedDate
        self.postCount = postCount
        self.viewCount = viewCount
        self.sort = sort
    }

    public var hasAdvancedFilters: Bool {
        category != nil
            || !topicPostFilters.isEmpty
            || topicLocation != .any
            || authorUsername != nil
            || postedDate != nil
            || postCount.minimum != nil
            || postCount.maximum != nil
            || viewCount.minimum != nil
            || viewCount.maximum != nil
            || sort != .relevance
    }

    /// Discourse's documented search terms in one stable order.
    public var composedQuery: String {
        var terms = [query]
        if let category { terms.append("category:\(category.slug)") }
        terms.append(contentsOf: topicPostFilters.map(\.queryTerm))
        if let topicLocation = topicLocation.queryTerm { terms.append(topicLocation) }
        if let authorUsername { terms.append("@\(authorUsername)") }
        if let postedDate { terms.append("\(postedDate.relation.rawValue):\(postedDate.isoDate)") }
        if let minimum = postCount.minimum { terms.append("min_posts:\(minimum)") }
        if let maximum = postCount.maximum { terms.append("max_posts:\(maximum)") }
        if let minimum = viewCount.minimum { terms.append("min_views:\(minimum)") }
        if let maximum = viewCount.maximum { terms.append("max_views:\(maximum)") }
        if let sort = sort.queryTerm { terms.append(sort) }
        return terms.joined(separator: " ")
    }

    private enum CodingKeys: String, CodingKey {
        case query
        case scope
        case category
        case topicPostFilters
        case topicPostFilter
        case topicLocation
        case authorUsername
        case postedDate
        case postCount
        case viewCount
        case sort
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        query = try container.decode(String.self, forKey: .query)
        scope = try container.decode(CommunitySearchScope.self, forKey: .scope)
        category = try container.decodeIfPresent(
            CommunitySearchCategoryFilter.self,
            forKey: .category
        )
        if let filters = try container.decodeIfPresent(
            [CommunitySearchTopicPostFilter].self,
            forKey: .topicPostFilters
        ) {
            topicPostFilters = CommunitySearchTopicPostFilter.officialOrder(filters)
        } else if let legacyFilter = try container.decodeIfPresent(
            CommunitySearchTopicPostFilter.self,
            forKey: .topicPostFilter
        ) {
            topicPostFilters = [legacyFilter]
        } else {
            topicPostFilters = []
        }
        topicLocation = try container.decodeIfPresent(
            CommunitySearchTopicLocation.self,
            forKey: .topicLocation
        ) ?? .any
        authorUsername = try container.decodeIfPresent(String.self, forKey: .authorUsername)
        postedDate = try container.decodeIfPresent(
            CommunitySearchPostedDate.self,
            forKey: .postedDate
        )
        postCount = try container.decodeIfPresent(
            CommunitySearchNumericRange.self,
            forKey: .postCount
        ) ?? .init()
        viewCount = try container.decodeIfPresent(
            CommunitySearchNumericRange.self,
            forKey: .viewCount
        ) ?? .init()
        sort = try container.decodeIfPresent(
            CommunitySearchSort.self,
            forKey: .sort
        ) ?? .relevance
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(query, forKey: .query)
        try container.encode(scope, forKey: .scope)
        try container.encodeIfPresent(category, forKey: .category)
        if !topicPostFilters.isEmpty {
            try container.encode(topicPostFilters, forKey: .topicPostFilters)
        }
        try container.encode(topicLocation, forKey: .topicLocation)
        try container.encodeIfPresent(authorUsername, forKey: .authorUsername)
        try container.encodeIfPresent(postedDate, forKey: .postedDate)
        try container.encode(postCount, forKey: .postCount)
        try container.encode(viewCount, forKey: .viewCount)
        try container.encode(sort, forKey: .sort)
    }
}

public enum CommunityAdvancedSearchValidationError: Error, Codable, Equatable, Sendable {
    case emptyQuery
    case invalidCategory
    case invalidAuthor
    case incompletePostedDate
    case invalidPostedDate
    case invalidPostCountMinimum
    case invalidPostCountMaximum
    case descendingPostCountRange
    case invalidViewCountMinimum
    case invalidViewCountMaximum
    case descendingViewCountRange
    case reservedTopicPostOperator
    case reservedTopicStatusOperator
    case reservedSortOperator

    public var message: String {
        switch self {
        case .emptyQuery: "Enter a search query."
        case .invalidCategory: "Choose a valid Community category."
        case .invalidAuthor: "Enter one valid Community username."
        case .incompletePostedDate: "Choose before or after and enter a complete date."
        case .invalidPostedDate: "Enter a valid date as YYYY-MM-DD."
        case .invalidPostCountMinimum: "Enter a nonnegative minimum post count."
        case .invalidPostCountMaximum: "Enter a nonnegative maximum post count."
        case .descendingPostCountRange: "Minimum posts cannot exceed maximum posts."
        case .invalidViewCountMinimum: "Enter a nonnegative minimum view count."
        case .invalidViewCountMaximum: "Enter a nonnegative maximum view count."
        case .descendingViewCountRange: "Minimum views cannot exceed maximum views."
        case .reservedTopicPostOperator:
            "Remove in: or with: from the query and use Only return topics/posts."
        case .reservedTopicStatusOperator:
            "Remove status: from the query and use Where topics."
        case .reservedSortOperator:
            "Remove order: from the query and use Sort by."
        }
    }
}

/// One public topic or post match returned by Community Search.
public struct CommunityTopicPostSearchResult: Codable, Hashable, Sendable {
    public let topic: CommunityTopic
    public let postID: Int?
    public let postNumber: Int?
    public let authorUsername: String?
    public let authorDisplayName: String?
    public let avatarTemplate: String?
    public let categoryName: String?
    public let parentCategoryName: String?
    public let createdAt: Date?
    public let excerptHTML: String?

    /// Stable identity that distinguishes multiple matching posts in one topic.
    public var id: String {
        postID.map { "post-\($0)" } ?? "topic-\(topic.id)"
    }

    public init(
        topic: CommunityTopic,
        postID: Int? = nil,
        postNumber: Int? = nil,
        authorUsername: String? = nil,
        authorDisplayName: String? = nil,
        avatarTemplate: String? = nil,
        categoryName: String? = nil,
        parentCategoryName: String? = nil,
        createdAt: Date? = nil,
        excerptHTML: String? = nil
    ) {
        self.topic = topic
        self.postID = postID
        self.postNumber = postNumber
        self.authorUsername = authorUsername
        self.authorDisplayName = authorDisplayName
        self.avatarTemplate = avatarTemplate
        self.categoryName = categoryName
        self.parentCategoryName = parentCategoryName
        self.createdAt = createdAt
        self.excerptHTML = excerptHTML
    }
}

/// One public category match returned by Community Search.
public struct CommunityCategorySearchResult: Codable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let slug: String
    public let description: String?
    public let colorHex: String?
    public let parentCategoryID: Int?

    public init(
        id: Int,
        name: String,
        slug: String,
        description: String? = nil,
        colorHex: String? = nil,
        parentCategoryID: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.slug = slug
        self.description = description
        self.colorHex = colorHex
        self.parentCategoryID = parentCategoryID
    }

    /// The existing native category value used to open its latest-topic list.
    public var category: CommunityCategory {
        CommunityCategory(
            id: id,
            name: name,
            slug: slug,
            parentCategoryID: parentCategoryID,
            colorHex: colorHex
        )
    }
}

/// One public user match returned by Community Search.
public struct CommunityUserSearchResult: Codable, Hashable, Sendable {
    public let id: Int
    public let username: String
    public let displayName: String?
    public let avatarTemplate: String?

    public init(
        id: Int,
        username: String,
        displayName: String? = nil,
        avatarTemplate: String? = nil
    ) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.avatarTemplate = avatarTemplate
    }
}

/// A scope-safe Community Search response. Result families cannot be mixed accidentally.
public enum CommunitySearchResults: Codable, Hashable, Sendable {
    case topicsAndPosts([CommunityTopicPostSearchResult])
    case categories([CommunityCategorySearchResult])
    case users([CommunityUserSearchResult])

    public var scope: CommunitySearchScope {
        switch self {
        case .topicsAndPosts: .topicsAndPosts
        case .categories: .categories
        case .users: .users
        }
    }

    public var count: Int {
        switch self {
        case .topicsAndPosts(let results): results.count
        case .categories(let results): results.count
        case .users(let results): results.count
        }
    }

    /// Creates an empty response whose result family still matches the selected scope.
    public static func empty(for scope: CommunitySearchScope) -> Self {
        switch scope {
        case .topicsAndPosts: .topicsAndPosts([])
        case .categories: .categories([])
        case .users: .users([])
        }
    }
}

/// One full-page Community Search response and the server-authored continuation signal.
///
/// `hasMoreResults` comes only from Discourse's `more_full_page_results` field. Callers
/// must not infer continuation from a result count or page size.
public struct CommunitySearchPage: Codable, Hashable, Sendable {
    public let results: CommunitySearchResults
    public let page: Int
    public let hasMoreResults: Bool

    public init(
        results: CommunitySearchResults,
        page: Int,
        hasMoreResults: Bool
    ) {
        self.results = results
        self.page = page
        self.hasMoreResults = hasMoreResults
    }
}

/// Optional repository capability for Discourse's full-page Community Search contract.
public protocol CommunityPaginatedSearchRepositoryProtocol: Sendable {
    func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage
}

/// GET-only API capability for server-authored full-page Community Search pagination.
public protocol DiscoursePaginatedSearchAPIClientProtocol: Sendable {
    func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage
}

public struct CommunityPost: Codable, Hashable, Sendable {
    public let id: Int
    public let cookedHTML: String
    /// Exact editable source when the authenticated Community response includes it.
    public let rawBody: String?
    public let authorUsername: String
    public let postNumber: Int?
    public let authorDisplayName: String?
    public let authorTitle: String?
    public let authorTrustLevel: Int?
    public let revisionNumber: Int?
    public let createdAt: Date?
    public let updatedAt: Date?
    public let replyCount: Int?
    public let readCount: Int?
    public let likeCount: Int?
    public let linkCount: Int?
    /// Whether the current Community session may create a Like action for this post.
    public let canLike: Bool?
    /// Whether the current Community session already owns a Like action for this post.
    public let isLiked: Bool?
    /// Whether the current Community session may create a bookmark for this post.
    public let canBookmark: Bool?
    /// Whether the current Community session has bookmarked this post.
    public let isBookmarked: Bool?
    /// The server-issued bookmark resource identity required to remove a bookmark.
    public let bookmarkID: Int?
    /// Whether the current Community session may edit this post.
    public let canEdit: Bool?

    public init(
        id: Int,
        cookedHTML: String,
        rawBody: String? = nil,
        authorUsername: String,
        postNumber: Int? = nil,
        authorDisplayName: String? = nil,
        authorTitle: String? = nil,
        authorTrustLevel: Int? = nil,
        revisionNumber: Int? = nil,
        createdAt: Date? = nil,
        updatedAt: Date? = nil,
        replyCount: Int? = nil,
        readCount: Int? = nil,
        likeCount: Int? = nil,
        linkCount: Int? = nil,
        canLike: Bool? = nil,
        isLiked: Bool? = nil,
        canBookmark: Bool? = nil,
        isBookmarked: Bool? = nil,
        bookmarkID: Int? = nil,
        canEdit: Bool? = nil
    ) {
        self.id = id
        self.cookedHTML = cookedHTML
        self.rawBody = rawBody
        self.authorUsername = authorUsername
        self.postNumber = postNumber
        self.authorDisplayName = authorDisplayName
        self.authorTitle = authorTitle
        self.authorTrustLevel = authorTrustLevel
        self.revisionNumber = revisionNumber
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.replyCount = replyCount
        self.readCount = readCount
        self.likeCount = likeCount
        self.linkCount = linkCount
        self.canLike = canLike
        self.isLiked = isLiked
        self.canBookmark = canBookmark
        self.isBookmarked = isBookmarked
        self.bookmarkID = bookmarkID
        self.canEdit = canEdit
    }

    /// The number of server-authored revisions after the original post body.
    public var editCount: Int? {
        revisionNumber.map { max($0 - 1, 0) }
    }

    /// Whether Discourse reports at least one revision after the original post body.
    public var isEdited: Bool {
        editCount.map { $0 > 0 } ?? false
    }
}

/// The identity returned after creating a Discourse bookmark resource.
public struct CommunityBookmark: Codable, Hashable, Sendable {
    public let id: Int
    public let postID: Int

    public init(id: Int, postID: Int) {
        self.id = id
        self.postID = postID
    }
}

public struct CommunityTopicDetail: Codable, Hashable, Sendable {
    public let topic: CommunityTopic
    public let posts: [CommunityPost]
    /// Every post ID in the server-authored topic stream, in canonical display order.
    public let orderedPostIDs: [Int]
    /// Whether the current Community session may reply to this topic.
    public let canReply: Bool?
    /// Whether the current Community session may edit topic title/category metadata.
    public let canEditMetadata: Bool?
    /// Server-ranked topic suggestions, preserved in the order returned by Discourse.
    public let relatedTopics: [CommunityTopic]

    /// Creates a detail snapshot while preserving loaded posts and the server's full stream order.
    public init(
        topic: CommunityTopic,
        posts: [CommunityPost],
        orderedPostIDs: [Int]? = nil,
        canReply: Bool? = nil,
        canEditMetadata: Bool? = nil,
        relatedTopics: [CommunityTopic] = []
    ) {
        self.topic = topic
        self.posts = Self.deduplicated(posts)
        self.orderedPostIDs = Self.deduplicatedIDs(orderedPostIDs ?? posts.map(\.id))
        self.canReply = canReply
        self.canEditMetadata = canEditMetadata
        self.relatedTopics = Self.deduplicatedTopics(relatedTopics)
    }

    private enum CodingKeys: String, CodingKey {
        case topic
        case posts
        case orderedPostIDs
        case canReply
        case canEditMetadata
        case relatedTopics
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let topic = try container.decode(CommunityTopic.self, forKey: .topic)
        let posts = try container.decode([CommunityPost].self, forKey: .posts)
        let orderedPostIDs = try container.decodeIfPresent([Int].self, forKey: .orderedPostIDs)
        let canReply = try container.decodeIfPresent(Bool.self, forKey: .canReply)
        let canEditMetadata = try container.decodeIfPresent(Bool.self, forKey: .canEditMetadata)
        let relatedTopics = try container.decodeIfPresent([CommunityTopic].self, forKey: .relatedTopics) ?? []
        self.init(
            topic: topic,
            posts: posts,
            orderedPostIDs: orderedPostIDs,
            canReply: canReply,
            canEditMetadata: canEditMetadata,
            relatedTopics: relatedTopics
        )
    }

    private static func deduplicated(_ posts: [CommunityPost]) -> [CommunityPost] {
        var seen = Set<Int>()
        return posts.filter { seen.insert($0.id).inserted }
    }

    private static func deduplicatedIDs(_ order: [Int]) -> [Int] {
        var seen = Set<Int>()
        return order.filter { seen.insert($0).inserted }
    }

    private static func deduplicatedTopics(_ topics: [CommunityTopic]) -> [CommunityTopic] {
        var seen = Set<Int>()
        return topics.filter { seen.insert($0.id).inserted }
    }
}

/// GET-only Community client boundary used by production read factories.
public protocol DiscourseReadAPIClientProtocol: Sendable {
    func fetchCategories() async throws -> [CommunityCategory]
    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic]
    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage
    func searchTopics(query: String) async throws -> [CommunityTopic]
    /// Searches one exact public Community result family without requiring an authenticated session.
    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults
    /// Searches using a locally validated and deterministically composed advanced request.
    func searchCommunity(request: CommunityAdvancedSearchRequest) async throws -> CommunitySearchResults
    func fetchTopic(id: Int) async throws -> CommunityTopicDetail
    /// Fetches one topic using an explicit server-authored post projection.
    func fetchTopic(id: Int, filter: CommunityTopicPostFilter) async throws -> CommunityTopicDetail
    /// Fetches the requested omitted posts for one topic without changing their requested identity.
    func fetchTopicPosts(topicID: Int, postIDs: [Int]) async throws -> [CommunityPost]
}

/// Mutation-only Community client boundary. Read factories must not construct
/// or retain a value conforming to this protocol.
public protocol DiscourseMutationAPIClientProtocol: Sendable {
    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic
    func reply(topicId: Int, raw: String) async throws
    func reply(topicId: Int, replyToPostNumber: Int, raw: String) async throws
    func editPost(postId: Int, raw: String) async throws
    func editTopicMetadata(topicId: Int, title: String, categoryId: Int?) async throws
    func like(postId: Int) async throws
    func unlike(postId: Int) async throws
    func bookmark(postId: Int) async throws
    func createBookmark(postId: Int) async throws -> CommunityBookmark
    func deleteBookmark(bookmarkId: Int) async throws
}

public extension DiscourseReadAPIClientProtocol {
    func searchCommunity(
        request: CommunityAdvancedSearchRequest
    ) async throws -> CommunitySearchResults {
        try await searchCommunity(query: request.composedQuery, scope: request.scope)
    }

    func fetchTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async throws -> CommunityTopicDetail {
        guard filter == .all else { throw DiscourseError.invalidResponse }
        return try await fetchTopic(id: id)
    }

    func searchCommunity(query: String, scope: CommunitySearchScope) async throws -> CommunitySearchResults {
        guard scope == .topicsAndPosts else {
            throw DiscourseError.unsupportedSearchScope(scope)
        }
        return .topicsAndPosts(
            try await searchTopics(query: query).map {
                CommunityTopicPostSearchResult(topic: $0)
            }
        )
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        guard feed == .latest, continuation == nil else {
            throw DiscourseError.invalidResponse
        }
        return CommunityTopicPage(
            topics: try await fetchTopics(categoryId: categoryId),
            continuation: nil
        )
    }

    func fetchTopicPosts(topicID _: Int, postIDs: [Int]) async throws -> [CommunityPost] {
        guard postIDs.isEmpty else { throw DiscourseError.invalidResponse }
        return []
    }

}

public extension DiscourseMutationAPIClientProtocol {
    func reply(topicId _: Int, replyToPostNumber _: Int, raw _: String) async throws {
        throw DiscourseError.unsupportedWriteAction("exact post reply")
    }

    func unlike(postId _: Int) async throws {
        throw DiscourseError.unsupportedWriteAction("unlike")
    }

    func editTopicMetadata(topicId _: Int, title _: String, categoryId _: Int?) async throws {
        throw DiscourseError.unsupportedWriteAction("edit topic metadata")
    }

    func createBookmark(postId _: Int) async throws -> CommunityBookmark {
        throw DiscourseError.unsupportedWriteAction("create bookmark resource")
    }

    func deleteBookmark(bookmarkId _: Int) async throws {
        throw DiscourseError.unsupportedWriteAction("delete bookmark resource")
    }
}

/// Backward-compatible combined boundary for explicitly mutation-capable clients
/// and existing focused test doubles. Production read factories use
/// `DiscourseReadAPIClientProtocol` directly.
public protocol DiscourseAPIClientProtocol:
    DiscourseReadAPIClientProtocol,
    DiscourseMutationAPIClientProtocol
{}

/// A persistence operation performed for the Community authorization session.
public enum CommunityAuthSessionPersistenceOperation: String, Hashable, Sendable {
    case load
    case save
    case delete
    case accountClear
}

/// The explicit durable-state result of a Community credential mutation.
public enum CommunityAuthSessionPersistenceOutcome: Equatable, Sendable {
    case saved
    case deleted
    case alreadyAbsent
    case accountCleared
    case accountAlreadyClear
}

/// A fail-closed Community credential persistence failure.
///
/// Underlying Keychain details are intentionally not exposed so callers cannot
/// accidentally log credential-adjacent system diagnostics.
public enum CommunityAuthSessionPersistenceError: Error, Equatable, LocalizedError, Sendable {
    case invalidToken
    case loadFailed
    case saveFailed
    case deleteFailed
    case accountClearFailed

    public var errorDescription: String? {
        switch self {
        case .invalidToken:
            "The Community credential is empty."
        case .loadFailed:
            "The Community session could not be read securely."
        case .saveFailed:
            "The Community session could not be saved securely."
        case .deleteFailed:
            "The Community session could not be removed securely."
        case .accountClearFailed:
            "Community account data could not be cleared securely."
        }
    }
}

/// Secure persistence boundary for a Community authorization session.
public protocol CommunityAuthSessionStore: Sendable {
    func currentAuthToken() async throws -> String?

    @discardableResult
    func saveAuthToken(_ token: String) async throws -> CommunityAuthSessionPersistenceOutcome

    @discardableResult
    func deleteAuthToken() async throws -> CommunityAuthSessionPersistenceOutcome

    @discardableResult
    func clearAccountData() async throws -> CommunityAuthSessionPersistenceOutcome
}

public extension CommunityAuthSessionStore {
    /// Compatibility entry point that preserves the former optional-token call shape
    /// while making persistence failures and outcomes explicit.
    @discardableResult
    func setAuthToken(_ token: String?) async throws -> CommunityAuthSessionPersistenceOutcome {
        if let token {
            return try await saveAuthToken(token)
        }
        return try await deleteAuthToken()
    }
}

public protocol CommunityActionServiceProtocol: Sendable {
    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic
    func createReply(topicId: Int, raw: String) async throws
    func createReply(topicId: Int, replyToPostNumber: Int, raw: String) async throws
    func editPost(postId: Int, raw: String) async throws
    func editTopicMetadata(topicId: Int, title: String, categoryId: Int?) async throws
    func likePost(postId: Int) async throws
    func unlikePost(postId: Int) async throws
    func bookmarkPost(postId: Int) async throws
    func createBookmark(postId: Int) async throws -> CommunityBookmark
    func deleteBookmark(bookmarkId: Int) async throws
}

public extension CommunityActionServiceProtocol {
    func createReply(topicId _: Int, replyToPostNumber _: Int, raw _: String) async throws {
        throw DiscourseError.unsupportedWriteAction("exact post reply")
    }

    func unlikePost(postId _: Int) async throws {
        throw DiscourseError.unsupportedWriteAction("unlike")
    }

    func editTopicMetadata(topicId _: Int, title _: String, categoryId _: Int?) async throws {
        throw DiscourseError.unsupportedWriteAction("edit topic metadata")
    }

    func createBookmark(postId _: Int) async throws -> CommunityBookmark {
        throw DiscourseError.unsupportedWriteAction("create bookmark resource")
    }

    func deleteBookmark(bookmarkId _: Int) async throws {
        throw DiscourseError.unsupportedWriteAction("delete bookmark resource")
    }
}
