import Foundation

enum DashboardRecentMistakesWidgetStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case itemList
    case flashcard

    var id: Self { self }

    var displayName: String {
        switch self {
        case .itemList: "Item List"
        case .flashcard: "Flashcard"
        }
    }
}

enum DashboardForecastPeriod: String, CaseIterable, Codable, Hashable, Sendable {
    case next24Hours
    case next5Days
}

enum DashboardWidgetFamily: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case sessionSummary
    case upcoming
    case reviewForecast
    case recentMistakes
    case extraStudy
    case progress
    case itemLists
    case community

    // Legacy decoding and omitted-family normalization retain the original order.
    static let defaultOrder = allCases

    static let freshAndResetOrder: [Self] = [
        .sessionSummary, .upcoming, .recentMistakes, .extraStudy,
        .reviewForecast, .progress, .itemLists, .community
    ]

    var id: Self { self }

    var displayName: String {
        switch self {
        case .sessionSummary: "Session Summary"
        case .upcoming: "Upcoming Reviews"
        case .reviewForecast: "Review Forecast"
        case .recentMistakes: "Recent Mistakes"
        case .extraStudy: "Extra Study"
        case .progress: "Progress"
        case .itemLists: "Item Lists"
        case .community: "Community Banner"
        }
    }

    var systemImage: String {
        switch self {
        case .sessionSummary: "chart.pie.fill"
        case .upcoming: "clock.fill"
        case .reviewForecast: "calendar.badge.clock"
        case .recentMistakes: "arrow.uturn.backward.circle.fill"
        case .extraStudy: "bolt.fill"
        case .progress: "chart.bar.fill"
        case .itemLists: "clock.arrow.circlepath"
        case .community: "person.3.fill"
        }
    }
}

enum DashboardWidgetMoveDirection: Equatable, Sendable {
    case earlier
    case later
}

enum DashboardWidgetGroupPlacement: Equatable, Sendable {
    case above
    case below
}

enum DashboardWidgetGroupLayout: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case single
    case twoEqual
    case twoLeadingWide
    case twoTrailingWide
    case threeEqual

    var id: Self { self }

    var capacity: Int {
        switch self {
        case .single: 1
        case .twoEqual, .twoLeadingWide, .twoTrailingWide: 2
        case .threeEqual: 3
        }
    }

    var displayName: String {
        switch self {
        case .single: "One full width"
        case .twoEqual: "Two equal"
        case .twoLeadingWide: "Two, first wider"
        case .twoTrailingWide: "Two, second wider"
        case .threeEqual: "Three equal"
        }
    }

    var columnWeights: [Double] {
        switch self {
        case .single: [1]
        case .twoEqual: [1, 1]
        case .twoLeadingWide: [2, 1]
        case .twoTrailingWide: [1, 2]
        case .threeEqual: [1, 1, 1]
        }
    }
}

struct DashboardWidgetGroup: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let layout: DashboardWidgetGroupLayout
    let widgets: [DashboardWidgetFamily]

    init(
        id: String,
        layout: DashboardWidgetGroupLayout,
        widgets: [DashboardWidgetFamily]
    ) {
        self.id = id
        self.layout = layout
        self.widgets = Array(widgets.prefix(layout.capacity))
    }

    func replacing(
        layout: DashboardWidgetGroupLayout? = nil,
        widgets: [DashboardWidgetFamily]? = nil
    ) -> Self {
        return Self(
            id: id,
            layout: layout ?? self.layout,
            widgets: widgets ?? self.widgets
        )
    }

    static var defaults: [Self] {
        DashboardWidgetFamily.freshAndResetOrder.map {
            Self(id: "default-\($0.rawValue)", layout: .single, widgets: [$0])
        }
    }
}

struct DashboardForecastConfiguration: Codable, Equatable, Sendable {
    static let defaultThemesByPeriod = Dictionary(
        uniqueKeysWithValues: DashboardForecastPeriod.allCases.map {
            ($0, DashboardForecastTheme.bloodAndMatcha)
        }
    )

    static let defaults = DashboardForecastConfiguration(
        visiblePeriods: Set(DashboardForecastPeriod.allCases),
        priorityReviewPeriods: Set(DashboardForecastPeriod.allCases),
        showsAvailablePriorityReviews: false,
        recentMistakesWidgetStyle: .itemList,
        themesByPeriod: defaultThemesByPeriod,
        widgetOrder: DashboardWidgetFamily.freshAndResetOrder,
        hiddenWidgetFamilies: [],
        widgetGroups: DashboardWidgetGroup.defaults
    )

    let visiblePeriods: Set<DashboardForecastPeriod>
    let priorityReviewPeriods: Set<DashboardForecastPeriod>
    let showsAvailablePriorityReviews: Bool
    let recentMistakesWidgetStyle: DashboardRecentMistakesWidgetStyle
    let themesByPeriod: [DashboardForecastPeriod: DashboardForecastTheme]
    let widgetOrder: [DashboardWidgetFamily]
    let hiddenWidgetFamilies: Set<DashboardWidgetFamily>
    let widgetGroups: [DashboardWidgetGroup]

    init(
        visiblePeriods: Set<DashboardForecastPeriod>,
        priorityReviewPeriods: Set<DashboardForecastPeriod>,
        showsAvailablePriorityReviews: Bool = false,
        recentMistakesWidgetStyle: DashboardRecentMistakesWidgetStyle = .itemList,
        themesByPeriod: [DashboardForecastPeriod: DashboardForecastTheme] = Self.defaultThemesByPeriod,
        widgetOrder: [DashboardWidgetFamily] = DashboardWidgetFamily.defaultOrder,
        hiddenWidgetFamilies: Set<DashboardWidgetFamily> = [],
        widgetGroups: [DashboardWidgetGroup]? = nil
    ) {
        self.visiblePeriods = visiblePeriods
        self.priorityReviewPeriods = priorityReviewPeriods
        self.showsAvailablePriorityReviews = showsAvailablePriorityReviews
        self.recentMistakesWidgetStyle = recentMistakesWidgetStyle
        self.themesByPeriod = Self.defaultThemesByPeriod.merging(
            themesByPeriod,
            uniquingKeysWith: { _, configured in configured }
        )
        let normalizedOrder = Self.normalizedWidgetOrder(widgetOrder)
        let normalizedHiddenFamilies = Self.normalizedHiddenWidgetFamilies(
            hiddenWidgetFamilies,
            order: normalizedOrder
        )
        let proposedGroups = widgetGroups ?? Self.legacyGroups(
            order: normalizedOrder,
            hiddenFamilies: normalizedHiddenFamilies
        )
        let normalizedGroups = Self.normalizedWidgetGroups(proposedGroups)
        let placedFamilies = normalizedGroups.flatMap(\.widgets)
        if widgetGroups == nil {
            self.widgetOrder = normalizedOrder
        } else {
            self.widgetOrder = placedFamilies + normalizedOrder.filter { placedFamilies.contains($0) == false }
        }
        self.hiddenWidgetFamilies = Set(normalizedOrder).subtracting(placedFamilies)
        self.widgetGroups = normalizedGroups
    }

    private enum CodingKeys: String, CodingKey {
        case visiblePeriods
        case priorityReviewPeriods
        case showsAvailablePriorityReviews
        case recentMistakesWidgetStyle
        case themesByPeriod
        case widgetOrder
        case hiddenWidgetFamilies
        case widgetGroups
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            visiblePeriods: try container.decode(Set<DashboardForecastPeriod>.self, forKey: .visiblePeriods),
            priorityReviewPeriods: try container.decode(
                Set<DashboardForecastPeriod>.self,
                forKey: .priorityReviewPeriods
            ),
            showsAvailablePriorityReviews: try container.decodeIfPresent(
                Bool.self,
                forKey: .showsAvailablePriorityReviews
            ) ?? false,
            recentMistakesWidgetStyle: try container.decodeIfPresent(
                DashboardRecentMistakesWidgetStyle.self,
                forKey: .recentMistakesWidgetStyle
            ) ?? .itemList,
            themesByPeriod: try container.decodeIfPresent(
                [DashboardForecastPeriod: DashboardForecastTheme].self,
                forKey: .themesByPeriod
            ) ?? [:],
            widgetOrder: try container.decodeIfPresent(
                [DashboardWidgetFamily].self,
                forKey: .widgetOrder
            ) ?? DashboardWidgetFamily.defaultOrder,
            hiddenWidgetFamilies: try container.decodeIfPresent(
                Set<DashboardWidgetFamily>.self,
                forKey: .hiddenWidgetFamilies
            ) ?? [],
            widgetGroups: try container.decodeIfPresent(
                [DashboardWidgetGroup].self,
                forKey: .widgetGroups
            )
        )
    }

    func replacing(
        visiblePeriods: Set<DashboardForecastPeriod>? = nil,
        priorityReviewPeriods: Set<DashboardForecastPeriod>? = nil,
        showsAvailablePriorityReviews: Bool? = nil,
        recentMistakesWidgetStyle: DashboardRecentMistakesWidgetStyle? = nil,
        themesByPeriod: [DashboardForecastPeriod: DashboardForecastTheme]? = nil,
        widgetOrder: [DashboardWidgetFamily]? = nil,
        hiddenWidgetFamilies: Set<DashboardWidgetFamily>? = nil,
        widgetGroups: [DashboardWidgetGroup]? = nil
    ) -> Self {
        let replacesLegacyLayout = widgetOrder != nil || hiddenWidgetFamilies != nil
        let resolvedWidgetGroups: [DashboardWidgetGroup]?
        if let widgetGroups {
            resolvedWidgetGroups = widgetGroups
        } else if replacesLegacyLayout {
            resolvedWidgetGroups = nil
        } else {
            resolvedWidgetGroups = self.widgetGroups
        }
        return Self(
            visiblePeriods: visiblePeriods ?? self.visiblePeriods,
            priorityReviewPeriods: priorityReviewPeriods ?? self.priorityReviewPeriods,
            showsAvailablePriorityReviews: showsAvailablePriorityReviews ?? self.showsAvailablePriorityReviews,
            recentMistakesWidgetStyle: recentMistakesWidgetStyle ?? self.recentMistakesWidgetStyle,
            themesByPeriod: themesByPeriod ?? self.themesByPeriod,
            widgetOrder: widgetOrder ?? self.widgetOrder,
            hiddenWidgetFamilies: hiddenWidgetFamilies ?? self.hiddenWidgetFamilies,
            widgetGroups: resolvedWidgetGroups
        )
    }

    private static func normalizedWidgetOrder(
        _ proposedOrder: [DashboardWidgetFamily]
    ) -> [DashboardWidgetFamily] {
        var seen: Set<DashboardWidgetFamily> = []
        let knownConfiguredFamilies = proposedOrder.filter { seen.insert($0).inserted }
        let missingFamilies = DashboardWidgetFamily.defaultOrder.filter { seen.insert($0).inserted }
        return knownConfiguredFamilies + missingFamilies
    }

    private static func normalizedHiddenWidgetFamilies(
        _ proposedHiddenFamilies: Set<DashboardWidgetFamily>,
        order: [DashboardWidgetFamily]
    ) -> Set<DashboardWidgetFamily> {
        let knownFamilies = Set(order)
        var normalized = proposedHiddenFamilies.intersection(knownFamilies)
        if normalized.count == order.count, let firstFamily = order.first {
            normalized.remove(firstFamily)
        }
        return normalized
    }

    private static func legacyGroups(
        order: [DashboardWidgetFamily],
        hiddenFamilies: Set<DashboardWidgetFamily>
    ) -> [DashboardWidgetGroup] {
        order.filter { hiddenFamilies.contains($0) == false }.map {
            DashboardWidgetGroup(id: "default-\($0.rawValue)", layout: .single, widgets: [$0])
        }
    }

    private static func normalizedWidgetGroups(
        _ proposedGroups: [DashboardWidgetGroup]
    ) -> [DashboardWidgetGroup] {
        var usedGroupIDs: Set<String> = []
        var seenFamilies: Set<DashboardWidgetFamily> = []
        var groups = proposedGroups.map { group in
            let baseID = group.id.isEmpty ? "group" : group.id
            var id = baseID
            var suffix = 2
            while usedGroupIDs.insert(id).inserted == false {
                id = "\(baseID)-\(suffix)"
                suffix += 1
            }
            let widgets = group.widgets.filter { seenFamilies.insert($0).inserted }
            return DashboardWidgetGroup(id: id, layout: group.layout, widgets: widgets)
        }

        if groups.isEmpty {
            groups = [DashboardWidgetGroup.defaults[0]]
        } else if groups.allSatisfy({ $0.widgets.isEmpty }) {
            groups[0] = groups[0].replacing(widgets: [DashboardWidgetFamily.defaultOrder[0]])
        }
        return groups
    }
}

@MainActor
protocol DashboardForecastConfigurationStoring: AnyObject {
    func loadConfiguration() -> DashboardForecastConfiguration
    @discardableResult
    func saveConfiguration(_ configuration: DashboardForecastConfiguration) -> Bool
}

@MainActor
final class InMemoryDashboardForecastConfigurationStore: DashboardForecastConfigurationStoring {
    private var configuration: DashboardForecastConfiguration

    init(configuration: DashboardForecastConfiguration = .defaults) {
        self.configuration = configuration
    }

    func loadConfiguration() -> DashboardForecastConfiguration {
        configuration
    }

    @discardableResult
    func saveConfiguration(_ configuration: DashboardForecastConfiguration) -> Bool {
        self.configuration = configuration
        return true
    }
}

@MainActor
final class UserDefaultsDashboardForecastConfigurationStore: DashboardForecastConfigurationStoring {
    private struct Envelope: Codable {
        let version: Int
        let configuration: DashboardForecastConfiguration
    }

    private static let currentVersion = 1

    private let defaults: UserDefaults
    private let key: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func loadConfiguration() -> DashboardForecastConfiguration {
        guard let data = defaults.data(forKey: key) else { return .defaults }

        do {
            let envelope = try decoder.decode(Envelope.self, from: data)
            guard envelope.version == Self.currentVersion else {
                defaults.removeObject(forKey: key)
                return .defaults
            }
            return envelope.configuration
        } catch {
            defaults.removeObject(forKey: key)
            return .defaults
        }
    }

    @discardableResult
    func saveConfiguration(_ configuration: DashboardForecastConfiguration) -> Bool {
        do {
            defaults.set(
                try encoder.encode(
                    Envelope(version: Self.currentVersion, configuration: configuration)
                ),
                forKey: key
            )
            return true
        } catch {
            return false
        }
    }
}
