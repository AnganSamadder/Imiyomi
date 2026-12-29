import Foundation
import Combine
import WaniKaniCore

enum ProgressHeatMapMode: String, Codable, CaseIterable, Identifiable {
    case month
    case year

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .month: "Month View"
        case .year: "Year View"
        }
    }
}

enum ProgressHeatMapYearPeriod: Codable, Equatable, Hashable {
    case pastYear
    case fixed(Int)
}

struct ProgressHeatMapYearPeriodGroup: Identifiable, Equatable {
    enum Kind: String, Hashable {
        case rolling
        case years

        var title: String {
            switch self {
            case .rolling: "Rolling"
            case .years: "Years"
            }
        }
    }

    let kind: Kind
    let periods: [ProgressHeatMapYearPeriod]

    var id: Kind { kind }
    var title: String { kind.title }
}

enum ProgressHeatMapTheme: String, Codable, CaseIterable, Identifiable {
    case bloodAndMatcha
    case pastelProphecy
    case crabCandy
    case vintageCult

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bloodAndMatcha: "Blood and Matcha"
        case .pastelProphecy: "Pastel Prophecy"
        case .crabCandy: "Crab Candy"
        case .vintageCult: "Vintage Cult"
        }
    }
}

struct ProgressHeatMapConfiguration: Codable, Equatable {
    var mode: ProgressHeatMapMode
    var theme: ProgressHeatMapTheme
    var monthAnchor: Date?
    var yearPeriod: ProgressHeatMapYearPeriod

    static let `default` = ProgressHeatMapConfiguration(
        mode: .month,
        theme: .bloodAndMatcha,
        monthAnchor: nil,
        yearPeriod: .pastYear
    )
}

struct ProgressHeatMapTotals: Equatable {
    let reviews: Int
    let lessons: Int

    static let zero = ProgressHeatMapTotals(reviews: 0, lessons: 0)
}

struct ProgressHeatMapDaySlot: Identifiable, Equatable {
    let date: Date
    let isInPeriod: Bool

    var id: Date { date }
}

struct ProgressHeatMapWeek: Identifiable, Equatable {
    let start: Date
    let days: [ProgressHeatMapDaySlot]

    var id: Date { start }
}

struct ProgressHeatMapMonthGroup: Identifiable, Equatable {
    let year: Int
    let months: [Date]

    var id: Int { year }
}

enum ProgressHeatMapSelection: Equatable {
    case day(Date)
    case month(Date)
}

enum ProgressLevelPresentationStatus: Equatable {
    case current
    case passedWithItemsRemaining
    case complete
    case lockedNext
}

struct ProgressLevelPresentation: Identifiable, Equatable {
    let level: Int
    let status: ProgressLevelPresentationStatus
    let summary: ProgressLevelSummary?
    let currentLevel: Int

    var id: Int { level }

    var statusTitle: String {
        switch status {
        case .current: "Current"
        case .passedWithItemsRemaining: "Passed · items remain"
        case .complete: "Complete"
        case .lockedNext: "Locked"
        }
    }

    var pickerTitle: String {
        status == .lockedNext ? "Level \(level) · Locked" : "Level \(level)"
    }

    var message: String? {
        switch status {
        case .current:
            nil
        case .passedWithItemsRemaining:
            "You’ve passed this level, but there are items you haven’t Guru’d yet."
        case .complete:
            "You’ve passed this level, and you’ve Guru’d all items. Great job!"
        case .lockedNext:
            "Pass 90% of Level \(currentLevel)’s kanji to unlock Level \(level)."
        }
    }

    var accessibilityLabel: String {
        "Level \(level), \(statusTitle)"
    }
}

enum ProgressItemSpreadStage: Int, CaseIterable, Identifiable, Sendable {
    case apprenticeOne = 1
    case apprenticeTwo
    case apprenticeThree
    case apprenticeFour
    case guruOne
    case guruTwo
    case master
    case enlightened

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .apprenticeOne: "Apprentice I"
        case .apprenticeTwo: "Apprentice II"
        case .apprenticeThree: "Apprentice III"
        case .apprenticeFour: "Apprentice IV"
        case .guruOne: "Guru I"
        case .guruTwo: "Guru II"
        case .master: "Master"
        case .enlightened: "Enlightened"
        }
    }

    var category: ProgressSRSCategory {
        switch self {
        case .apprenticeOne, .apprenticeTwo, .apprenticeThree, .apprenticeFour:
            .apprentice
        case .guruOne, .guruTwo:
            .guru
        case .master:
            .master
        case .enlightened:
            .enlightened
        }
    }
}

struct ProgressItemSpreadStagePresentation: Identifiable, Equatable, Sendable {
    let stage: Int
    let displayName: String
    let category: ProgressSRSCategory
    let counts: ProgressTypeCounts

    var id: Int { stage }
}

@MainActor
protocol ProgressHeatMapConfigurationStore: AnyObject {
    func loadConfiguration() -> ProgressHeatMapConfiguration
    func saveConfiguration(_ configuration: ProgressHeatMapConfiguration)
}

@MainActor
final class InMemoryProgressHeatMapConfigurationStore: ProgressHeatMapConfigurationStore {
    private var configuration: ProgressHeatMapConfiguration

    init(configuration: ProgressHeatMapConfiguration = .default) {
        self.configuration = configuration
    }

    func loadConfiguration() -> ProgressHeatMapConfiguration {
        configuration
    }

    func saveConfiguration(_ configuration: ProgressHeatMapConfiguration) {
        self.configuration = configuration
    }
}

@MainActor
final class UserDefaultsProgressHeatMapConfigurationStore: ProgressHeatMapConfigurationStore {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        precondition(!key.isEmpty, "Heat Map configuration requires an explicit account-scoped key.")
        self.defaults = defaults
        self.key = key
    }

    func loadConfiguration() -> ProgressHeatMapConfiguration {
        guard let data = defaults.data(forKey: key),
              let configuration = try? JSONDecoder().decode(ProgressHeatMapConfiguration.self, from: data) else {
            return .default
        }
        return configuration
    }

    func saveConfiguration(_ configuration: ProgressHeatMapConfiguration) {
        guard let data = try? JSONEncoder().encode(configuration) else {
            assertionFailure("Unable to encode Heat Map configuration.")
            return
        }
        defaults.set(data, forKey: key)
    }
}

@MainActor
final class ProgressHeatMapViewModel: ObservableObject {
    @Published private(set) var configuration: ProgressHeatMapConfiguration
    @Published private(set) var selection: ProgressHeatMapSelection?
    @Published private(set) var activity: [Date: ProgressDailyActivity]
    @Published private(set) var now: Date

    let calendar: Calendar
    let locale: Locale

    private let configurationStore: ProgressHeatMapConfigurationStore
    private var hasLoadedActivityContext: Bool
    private var historyStart: Date?

    init(
        activity: [Date: ProgressDailyActivity] = [:],
        now: Date,
        calendar: Calendar = .current,
        locale: Locale? = nil,
        configurationStore: ProgressHeatMapConfigurationStore,
        hasLoadedActivityContext: Bool = true
    ) {
        var resolvedCalendar = calendar
        let resolvedLocale = locale ?? calendar.locale ?? .current
        resolvedCalendar.locale = resolvedLocale
        self.calendar = resolvedCalendar
        self.locale = resolvedLocale
        self.configurationStore = configurationStore
        self.configuration = configurationStore.loadConfiguration()
        self.now = resolvedCalendar.startOfDay(for: now)
        self.activity = Self.normalized(activity, calendar: resolvedCalendar)
        self.hasLoadedActivityContext = hasLoadedActivityContext
        historyStart = nil
        sanitizeConfiguration()
    }

    var visibleDates: [Date] {
        switch configuration.mode {
        case .month:
            let month = selectedMonth
            guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
            let end = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
            return dates(from: interval.start, through: end)
        case .year:
            switch configuration.yearPeriod {
            case .pastYear:
                let start = calendar.date(byAdding: .day, value: -364, to: today) ?? today
                return dates(from: start, through: today)
            case .fixed(let year):
                guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
                      let nextYear = calendar.date(byAdding: .year, value: 1, to: start),
                      let calendarYearEnd = calendar.date(byAdding: .day, value: -1, to: nextYear) else {
                    return []
                }
                return dates(from: start, through: min(calendarYearEnd, today))
            }
        }
    }

    var interactiveDates: [Date] {
        visibleDates.filter { $0 <= today }
    }

    var monthGridSlots: [ProgressHeatMapDaySlot] {
        guard let first = visibleDates.first, let last = visibleDates.last,
              let firstWeek = calendar.dateInterval(of: .weekOfYear, for: first),
              let lastWeek = calendar.dateInterval(of: .weekOfYear, for: last) else {
            return []
        }
        let gridDates = dates(
            from: firstWeek.start,
            through: calendar.date(byAdding: .day, value: -1, to: lastWeek.end) ?? last
        )
        let period = Set(visibleDates)
        return gridDates.map { ProgressHeatMapDaySlot(date: $0, isInPeriod: period.contains($0)) }
    }

    var yearWeeks: [ProgressHeatMapWeek] {
        guard let first = visibleDates.first, let last = visibleDates.last,
              let firstWeek = calendar.dateInterval(of: .weekOfYear, for: first),
              let lastWeek = calendar.dateInterval(of: .weekOfYear, for: last) else {
            return []
        }
        let range = dates(
            from: firstWeek.start,
            through: calendar.date(byAdding: .day, value: -1, to: lastWeek.end) ?? last
        )
        let period = Set(visibleDates)
        return stride(from: 0, to: range.count, by: 7).map { index in
            let days = Array(range[index..<min(index + 7, range.count)]).map { date in
                ProgressHeatMapDaySlot(date: date, isInPeriod: period.contains(date))
            }
            return ProgressHeatMapWeek(start: days[0].date, days: days)
        }
    }

    var yearMonthAnchors: [Date] {
        var seen = Set<Date>()
        return interactiveDates.compactMap { date in
            let month = startOfMonth(date)
            return seen.insert(month).inserted ? month : nil
        }
    }

    var availableYearPeriods: [ProgressHeatMapYearPeriod] {
        let currentYear = calendar.component(.year, from: today)
        let earliestKnownDate = (Array(activity.keys) + [historyStart].compactMap { $0 }).min()
        let earliestYear = earliestKnownDate.map {
            min(calendar.component(.year, from: $0), currentYear)
        } ?? currentYear
        return [.pastYear] + stride(from: currentYear, through: earliestYear, by: -1)
            .map(ProgressHeatMapYearPeriod.fixed)
    }

    var availableYearPeriodGroups: [ProgressHeatMapYearPeriodGroup] {
        let fixedYears = availableYearPeriods.filter { period in
            if case .fixed = period { return true }
            return false
        }
        return [
            ProgressHeatMapYearPeriodGroup(kind: .rolling, periods: [.pastYear]),
            ProgressHeatMapYearPeriodGroup(kind: .years, periods: fixedYears)
        ]
    }

    var availableMonths: [Date] {
        let knownMonths = activity.keys.map(startOfMonth)
            + [historyStart].compactMap { $0 }.map(startOfMonth)
        let earliest = knownMonths.min() ?? currentMonth
        let selected = selectedMonth
        let start = min(earliest, selected)
        return Array(datesByMonth(from: start, through: currentMonth).reversed())
    }

    var availableMonthGroups: [ProgressHeatMapMonthGroup] {
        var groups: [ProgressHeatMapMonthGroup] = []
        for month in availableMonths {
            let year = calendar.component(.year, from: month)
            if groups.last?.year == year {
                let previous = groups.removeLast()
                groups.append(ProgressHeatMapMonthGroup(year: year, months: previous.months + [month]))
            } else {
                groups.append(ProgressHeatMapMonthGroup(year: year, months: [month]))
            }
        }
        return groups
    }

    var selectedMonth: Date {
        min(startOfMonth(configuration.monthAnchor ?? now), currentMonth)
    }

    var periodTotals: ProgressHeatMapTotals {
        totals(for: interactiveDates)
    }

    var selectedTotals: ProgressHeatMapTotals? {
        guard let selection else { return nil }
        switch selection {
        case .day(let date):
            return totals(for: [date])
        case .month(let month):
            return totals(for: interactiveDates.filter { startOfMonth($0) == month })
        }
    }

    var canNavigateBackward: Bool {
        switch configuration.mode {
        case .month:
            guard let last = availableMonths.last else { return false }
            return selectedMonth > last
        case .year:
            guard let index = availableYearPeriods.firstIndex(of: configuration.yearPeriod) else { return false }
            return index < availableYearPeriods.count - 1
        }
    }

    var canNavigateForward: Bool {
        switch configuration.mode {
        case .month:
            return selectedMonth < currentMonth
        case .year:
            guard let index = availableYearPeriods.firstIndex(of: configuration.yearPeriod) else { return false }
            return index > 0
        }
    }

    func update(
        activity: [Date: ProgressDailyActivity],
        now: Date,
        historyStart: Date? = nil
    ) {
        self.now = calendar.startOfDay(for: now)
        self.activity = Self.normalized(activity, calendar: calendar)
        self.historyStart = historyStart.map {
            min(calendar.startOfDay(for: $0), self.now)
        }
        hasLoadedActivityContext = true
        sanitizeConfiguration()
        reconcileSelection()
    }

    func setMode(_ mode: ProgressHeatMapMode) {
        guard configuration.mode != mode else { return }
        switch mode {
        case .month:
            switch configuration.yearPeriod {
            case .pastYear:
                configuration.monthAnchor = currentMonth
            case .fixed(let year):
                let currentYear = calendar.component(.year, from: today)
                let month = year == currentYear ? calendar.component(.month, from: today) : 12
                configuration.monthAnchor = calendar.date(
                    from: DateComponents(year: min(year, currentYear), month: month, day: 1)
                )
            }
        case .year:
            let anchorYear = calendar.component(.year, from: selectedMonth)
            configuration.yearPeriod = .fixed(anchorYear)
        }
        configuration.mode = mode
        sanitizeConfiguration()
        persistConfiguration()
        reconcileSelection()
    }

    func setTheme(_ theme: ProgressHeatMapTheme) {
        guard configuration.theme != theme else { return }
        configuration.theme = theme
        persistConfiguration()
    }

    func setMonth(_ date: Date) {
        let month = startOfMonth(date)
        guard month <= currentMonth else { return }
        configuration.monthAnchor = month
        persistConfiguration()
        reconcileSelection()
    }

    func setYearPeriod(_ period: ProgressHeatMapYearPeriod) {
        guard availableYearPeriods.contains(period) else { return }
        configuration.yearPeriod = period
        persistConfiguration()
        reconcileSelection()
    }

    func navigate(by offset: Int) {
        guard offset == -1 || offset == 1 else { return }
        switch configuration.mode {
        case .month:
            guard (offset < 0 ? canNavigateBackward : canNavigateForward),
                  let adjacent = calendar.date(byAdding: .month, value: offset, to: selectedMonth) else {
                return
            }
            setMonth(adjacent)
        case .year:
            guard let currentIndex = availableYearPeriods.firstIndex(of: configuration.yearPeriod) else { return }
            let adjacentIndex = currentIndex - offset
            guard availableYearPeriods.indices.contains(adjacentIndex) else { return }
            setYearPeriod(availableYearPeriods[adjacentIndex])
        }
    }

    func periodLabel(afterNavigationBy offset: Int) -> String? {
        guard offset == -1 || offset == 1 else { return nil }
        switch configuration.mode {
        case .month:
            guard (offset < 0 ? canNavigateBackward : canNavigateForward),
                  let adjacent = calendar.date(byAdding: .month, value: offset, to: selectedMonth) else {
                return nil
            }
            return formattedMonthYear(adjacent)
        case .year:
            guard let currentIndex = availableYearPeriods.firstIndex(of: configuration.yearPeriod) else { return nil }
            let adjacentIndex = currentIndex - offset
            guard availableYearPeriods.indices.contains(adjacentIndex) else { return nil }
            return formattedYearPeriod(availableYearPeriods[adjacentIndex])
        }
    }

    func toggleDay(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        guard interactiveDates.contains(day) else { return }
        selection = selection == .day(day) ? nil : .day(day)
    }

    func toggleMonth(_ date: Date) {
        guard configuration.mode == .year else { return }
        let month = startOfMonth(date)
        guard yearMonthAnchors.contains(month) else { return }
        selection = selection == .month(month) ? nil : .month(month)
    }

    func clearSelection() {
        selection = nil
    }

    func activity(on date: Date) -> ProgressDailyActivity {
        activity[calendar.startOfDay(for: date)] ?? ProgressDailyActivity(reviews: 0, lessons: 0)
    }

    func isSelected(_ date: Date) -> Bool {
        selection == .day(calendar.startOfDay(for: date))
    }

    func isSelectedMonth(_ date: Date) -> Bool {
        selection == .month(startOfMonth(date))
    }

    func totals(forMonth date: Date) -> ProgressHeatMapTotals {
        let month = startOfMonth(date)
        return totals(for: interactiveDates.filter { startOfMonth($0) == month })
    }

    func monthAnchor(for week: ProgressHeatMapWeek) -> Date? {
        let inPeriod = week.days.filter(\.isInPeriod)
        guard let first = inPeriod.first else { return nil }
        if let firstOfMonth = inPeriod.first(where: { calendar.component(.day, from: $0.date) == 1 }) {
            return startOfMonth(firstOfMonth.date)
        }
        guard week.id == yearWeeks.first?.id else { return nil }
        return startOfMonth(first.date)
    }

    func formattedCompleteDate(_ date: Date) -> String {
        completeDateFormatter.string(from: date)
    }

    func formattedMonthYear(_ date: Date) -> String {
        monthYearFormatter.string(from: date)
    }

    func formattedAbbreviatedMonth(_ date: Date) -> String {
        abbreviatedMonthFormatter.string(from: date)
    }

    func formattedDayNumber(_ date: Date) -> String {
        dayNumberFormatter.string(from: date)
    }

    func formattedYearPeriod(_ period: ProgressHeatMapYearPeriod) -> String {
        switch period {
        case .pastYear: "Past Year"
        case .fixed(let year): formattedYear(year)
        }
    }

    func formattedYear(_ year: Int) -> String {
        yearNumberFormatter.string(from: NSNumber(value: year)) ?? String(year)
    }

    private var today: Date { calendar.startOfDay(for: now) }

    private var currentMonth: Date { startOfMonth(today) }

    private lazy var completeDateFormatter: DateFormatter = configuredDateFormatter(dateFormat: "EEEE, MMMM d, y")

    private lazy var monthYearFormatter: DateFormatter = configuredDateFormatter(dateFormat: "MMMM y")

    private lazy var abbreviatedMonthFormatter: DateFormatter = configuredDateFormatter(dateFormat: "MMM")

    private lazy var dayNumberFormatter: DateFormatter = configuredDateFormatter(dateFormat: "d")

    private lazy var yearNumberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        return formatter
    }()

    private func reconcileSelection() {
        guard let selection else { return }
        switch selection {
        case .day(let date):
            if !interactiveDates.contains(date) { self.selection = nil }
        case .month(let month):
            if configuration.mode != .year || !yearMonthAnchors.contains(month) {
                self.selection = nil
            }
        }
    }

    private func sanitizeConfiguration() {
        let original = configuration
        if let anchor = configuration.monthAnchor {
            configuration.monthAnchor = min(startOfMonth(anchor), currentMonth)
        }
        if hasLoadedActivityContext, case .fixed(let year) = configuration.yearPeriod {
            if year < 1 || !availableYearPeriods.contains(.fixed(year)) {
                configuration.yearPeriod = .pastYear
            }
        }
        if configuration != original {
            persistConfiguration()
        }
    }

    private func persistConfiguration() {
        configurationStore.saveConfiguration(configuration)
    }

    private func configuredDateFormatter(dateFormat: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(dateFormat)
        return formatter
    }

    private func totals(for dates: [Date]) -> ProgressHeatMapTotals {
        dates.reduce(.zero) { result, date in
            let value = activity(on: date)
            return ProgressHeatMapTotals(
                reviews: result.reviews + value.reviews,
                lessons: result.lessons + value.lessons
            )
        }
    }

    private func dates(from start: Date, through end: Date) -> [Date] {
        guard start <= end else { return [] }
        var result: [Date] = []
        var date = calendar.startOfDay(for: start)
        let last = calendar.startOfDay(for: end)
        while date <= last {
            result.append(date)
            guard let next = calendar.date(byAdding: .day, value: 1, to: date), next > date else { break }
            date = next
        }
        return result
    }

    private func datesByMonth(from start: Date, through end: Date) -> [Date] {
        guard start <= end else { return [] }
        var result: [Date] = []
        var date = startOfMonth(start)
        let last = startOfMonth(end)
        while date <= last {
            result.append(date)
            guard let next = calendar.date(byAdding: .month, value: 1, to: date), next > date else { break }
            date = next
        }
        return result
    }

    private func startOfMonth(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date))
            ?? calendar.startOfDay(for: date)
    }

    private static func normalized(
        _ activity: [Date: ProgressDailyActivity],
        calendar: Calendar
    ) -> [Date: ProgressDailyActivity] {
        Dictionary(
            activity.map { (calendar.startOfDay(for: $0.key), $0.value) },
            uniquingKeysWith: { first, second in
                ProgressDailyActivity(
                    reviews: first.reviews + second.reviews,
                    lessons: first.lessons + second.lessons
                )
            }
        )
    }
}

enum ProgressItemListCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case critical = "Critical"
    case recentlyUnlocked = "Recently Unlocked"
    case recentlyBurned = "Recently Burned"

    var id: String { rawValue }

    var officialDisplayName: String {
        switch self {
        case .critical: "Critical Items"
        case .recentlyUnlocked: "Recent Unlocks"
        case .recentlyBurned: "Burned Items"
        }
    }
}

enum ProgressItemListTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case bloodAndMatcha
    case pastelProphecy
    case crabCandy
    case vintageCult

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bloodAndMatcha: "Blood and Matcha"
        case .pastelProphecy: "Pastel Prophecy"
        case .crabCandy: "Crab Candy"
        case .vintageCult: "Vintage Cult"
        }
    }
}

struct ProgressItemListConfiguration: Codable, Equatable, Identifiable, Sendable {
    let id: String
    var category: ProgressItemListCategory
    var theme: ProgressItemListTheme

    static let defaultConfigurations = [
        ProgressItemListConfiguration(
            id: "item-list-1",
            category: .critical,
            theme: .bloodAndMatcha
        )
    ]
}

@MainActor
protocol ProgressItemListConfigurationStore: AnyObject {
    func loadConfigurations() -> [ProgressItemListConfiguration]
    @discardableResult
    func saveConfigurations(_ configurations: [ProgressItemListConfiguration]) -> Bool
}

@MainActor
final class InMemoryProgressItemListConfigurationStore: ProgressItemListConfigurationStore {
    private var configurations: [ProgressItemListConfiguration]

    init(
        configurations: [ProgressItemListConfiguration] =
            ProgressItemListConfiguration.defaultConfigurations
    ) {
        self.configurations = configurations
    }

    func loadConfigurations() -> [ProgressItemListConfiguration] {
        configurations
    }

    @discardableResult
    func saveConfigurations(_ configurations: [ProgressItemListConfiguration]) -> Bool {
        self.configurations = configurations
        return true
    }
}

@MainActor
final class UserDefaultsProgressItemListConfigurationStore: ProgressItemListConfigurationStore {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        precondition(!key.isEmpty, "Item List configuration requires an explicit account-scoped key.")
        self.defaults = defaults
        self.key = key
    }

    func loadConfigurations() -> [ProgressItemListConfiguration] {
        guard let data = defaults.data(forKey: key) else {
            return ProgressItemListConfiguration.defaultConfigurations
        }
        guard let configurations = try? JSONDecoder().decode(
            [ProgressItemListConfiguration].self,
            from: data
        ) else {
            assertionFailure("Unable to decode Item List configuration.")
            return ProgressItemListConfiguration.defaultConfigurations
        }
        return configurations
    }

    @discardableResult
    func saveConfigurations(_ configurations: [ProgressItemListConfiguration]) -> Bool {
        guard let data = try? JSONEncoder().encode(configurations) else {
            assertionFailure("Unable to encode Item List configuration.")
            return false
        }
        defaults.set(data, forKey: key)
        return defaults.data(forKey: key) == data
    }
}

#if DEBUG
/// Root opts in after seeding an isolated fixture store; production never wraps its store.
@MainActor
final class FixtureFailOnceProgressItemListConfigurationStore: ProgressItemListConfigurationStore {
    private let base: any ProgressItemListConfigurationStore
    private let defaults: UserDefaults
    private let consumedKey: String

    init(base: any ProgressItemListConfigurationStore, defaults: UserDefaults, consumedKey: String) {
        precondition(!consumedKey.isEmpty, "Item List failure requires an explicit fixture-scoped key.")
        self.base = base
        self.defaults = defaults
        self.consumedKey = consumedKey
    }

    func loadConfigurations() -> [ProgressItemListConfiguration] {
        base.loadConfigurations()
    }

    @discardableResult
    func saveConfigurations(_ configurations: [ProgressItemListConfiguration]) -> Bool {
        if !defaults.bool(forKey: consumedKey), configurations != base.loadConfigurations() {
            defaults.set(true, forKey: consumedKey)
            return false
        }
        return base.saveConfigurations(configurations)
    }
}
#endif

enum ProgressDaysStudiedVoidTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case automatic
    case deepSpace

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .automatic: "Automatic"
        case .deepSpace: "Deep Space"
        }
    }
}

enum ProgressDaysStudiedSceneTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case matcha
    case sakura

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .matcha: "Matcha"
        case .sakura: "Sakura"
        }
    }
}

struct ProgressDaysStudiedAppearance: Codable, Equatable, Sendable {
    var voidTheme: ProgressDaysStudiedVoidTheme
    var sceneTheme: ProgressDaysStudiedSceneTheme

    static let `default` = ProgressDaysStudiedAppearance(
        voidTheme: .automatic,
        sceneTheme: .matcha
    )
}

enum ProgressStudyStreakHistoryCoverage: Equatable, Sendable {
    case unavailable(reason: String)
    /// The caller guarantees every qualifying Lesson and Review day is present.
    case complete(startedAt: Date)

    static let productionUnavailable = ProgressStudyStreakHistoryCoverage.unavailable(
        reason: "The official API no longer returns Review history and does not expose Study Streak offerings."
    )
}

enum ProgressStudyStreakTodayStatus: Equatable, Sendable {
    case incomplete
    case studied
}

struct ProgressStudyStreakSummary: Equatable, Sendable {
    let currentStreak: Int
    let bestStreak: Int
    let todayStatus: ProgressStudyStreakTodayStatus
    let remainingOfferings: Int
    let nextOfferingAt: Date?
}

enum ProgressStudyStreakPresentation: Equatable, Sendable {
    case unavailable(reason: String)
    case available(ProgressStudyStreakSummary)
}

struct ProgressStudyStreakPresentationFormatter {
    private let locale: Locale
    private let numberFormatter: NumberFormatter

    init(locale: Locale) {
        let numberFormatter = NumberFormatter()
        numberFormatter.locale = locale
        numberFormatter.numberStyle = .decimal
        self.locale = locale
        self.numberFormatter = numberFormatter
    }

    func dayCount(_ count: Int) -> String {
        let nonnegativeCount = max(count, 0)
        let formattedCount = numberFormatter.string(from: NSNumber(value: nonnegativeCount))
            ?? String(nonnegativeCount)
        let unit = nonnegativeCount == 1
            ? String(localized: "day", locale: locale)
            : String(localized: "days", locale: locale)
        return "\(formattedCount) \(unit)"
    }
}

struct ProgressStudyStreakDateText {
    private let formatter: DateFormatter

    init(
        calendar: Calendar,
        locale: Locale
    ) {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        self.formatter = formatter
    }

    func offeringReturnDate(_ date: Date) -> String {
        formatter.string(from: date)
    }
}

struct ProgressStudyStreakCalculator {
    private static let maximumOfferings = 2
    private static let replenishmentDays = 7

    static func resolve(
        activity: [Date: ProgressDailyActivity],
        referenceDate: Date,
        calendar: Calendar,
        historyCoverage: ProgressStudyStreakHistoryCoverage
    ) -> ProgressStudyStreakPresentation {
        let startedAt: Date
        switch historyCoverage {
        case .unavailable(let reason):
            return .unavailable(reason: reason)
        case .complete(let completeHistoryStart):
            startedAt = completeHistoryStart
        }

        let today = calendar.startOfDay(for: referenceDate)
        let accountStart = min(calendar.startOfDay(for: startedAt), today)
        let studiedDays = Set(activity.compactMap { date, value -> Date? in
            let day = calendar.startOfDay(for: date)
            guard value.total > 0, day >= accountStart, day <= today else { return nil }
            return day
        })

        guard let firstStudiedDay = studiedDays.min() else {
            return .available(
                ProgressStudyStreakSummary(
                    currentStreak: 0,
                    bestStreak: 0,
                    todayStatus: .incomplete,
                    remainingOfferings: maximumOfferings,
                    nextOfferingAt: nil
                )
            )
        }

        var currentStreak = 0
        var bestStreak = 0
        var consumedOfferings: [Date] = []
        var cursor = firstStudiedDay

        while cursor <= today {
            consumedOfferings.removeAll { consumedAt in
                guard let replenishmentDate = calendar.date(
                    byAdding: .day,
                    value: replenishmentDays,
                    to: consumedAt
                ) else {
                    return false
                }
                return replenishmentDate <= cursor
            }

            if studiedDays.contains(cursor) {
                currentStreak += 1
                bestStreak = max(bestStreak, currentStreak)
            } else if cursor < today, currentStreak > 0 {
                if consumedOfferings.count < maximumOfferings {
                    consumedOfferings.append(cursor)
                    currentStreak += 1
                    bestStreak = max(bestStreak, currentStreak)
                } else {
                    currentStreak = 0
                }
            }

            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: cursor),
                  nextDay > cursor else {
                break
            }
            cursor = nextDay
        }

        let nextOfferingAt = consumedOfferings.compactMap { consumedAt in
            calendar.date(byAdding: .day, value: replenishmentDays, to: consumedAt)
        }.min()

        return .available(
            ProgressStudyStreakSummary(
                currentStreak: currentStreak,
                bestStreak: bestStreak,
                todayStatus: studiedDays.contains(today) ? .studied : .incomplete,
                remainingOfferings: maximumOfferings - consumedOfferings.count,
                nextOfferingAt: nextOfferingAt
            )
        )
    }
}

struct ProgressWidgetConfiguration: Codable, Equatable {
    static let currentVersion = 4
    static let `default` = ProgressWidgetConfiguration(
        version: currentVersion,
        comparisons: [
            ProgressReviewComparison(period: .today, theme: .bloodAndMatcha)
        ],
        daysStudiedAppearance: .default,
        showsBestStudyStreak: true,
        selectedLevel: nil
    )

    let version: Int
    let comparisons: [ProgressReviewComparison]
    let daysStudiedAppearance: ProgressDaysStudiedAppearance
    let showsBestStudyStreak: Bool
    let selectedLevel: Int?

    init(
        version: Int = currentVersion,
        comparisons: [ProgressReviewComparison],
        daysStudiedAppearance: ProgressDaysStudiedAppearance = .default,
        showsBestStudyStreak: Bool = true,
        selectedLevel: Int? = nil
    ) {
        self.version = version
        self.comparisons = comparisons
        self.daysStudiedAppearance = daysStudiedAppearance
        self.showsBestStudyStreak = showsBestStudyStreak
        self.selectedLevel = selectedLevel
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case comparisons
        case daysStudiedAppearance
        case showsBestStudyStreak
        case selectedLevel
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        comparisons = try container.decode([ProgressReviewComparison].self, forKey: .comparisons)
        daysStudiedAppearance = try container.decodeIfPresent(
            ProgressDaysStudiedAppearance.self,
            forKey: .daysStudiedAppearance
        ) ?? .default
        showsBestStudyStreak = try container.decodeIfPresent(
            Bool.self,
            forKey: .showsBestStudyStreak
        ) ?? true
        selectedLevel = try container.decodeIfPresent(Int.self, forKey: .selectedLevel)
    }

    static func normalizedComparisons(
        _ comparisons: [ProgressReviewComparison]
    ) -> [ProgressReviewComparison] {
        var seenPeriods = Set<ProgressPeriod>()
        let normalized = comparisons.compactMap { comparison -> ProgressReviewComparison? in
            guard seenPeriods.insert(comparison.period).inserted else { return nil }
            return ProgressReviewComparison(
                period: comparison.period,
                theme: comparison.theme.officialTheme
            )
        }
        return normalized.isEmpty ? Self.default.comparisons : normalized
    }
}

@MainActor
protocol ProgressWidgetConfigurationStoring: AnyObject {
    func loadComparisons() -> [ProgressReviewComparison]
    func saveComparisons(_ comparisons: [ProgressReviewComparison]) throws
    func loadDaysStudiedAppearance() -> ProgressDaysStudiedAppearance
    func saveDaysStudiedAppearance(_ appearance: ProgressDaysStudiedAppearance) throws
    func loadShowsBestStudyStreak() -> Bool
    func saveShowsBestStudyStreak(_ isVisible: Bool) throws
    func loadSelectedLevel() -> Int?
    func saveSelectedLevel(_ level: Int?) throws
}

private enum ProgressWidgetConfigurationStoreError: LocalizedError {
    case persistenceFailed

    var errorDescription: String? {
        "The Progress layout could not be saved."
    }
}

extension ProgressWidgetConfigurationStoring {
    func loadSelectedLevel() -> Int? {
        nil
    }

    func saveSelectedLevel(_ level: Int?) throws {
        throw ProgressWidgetConfigurationStoreError.persistenceFailed
    }
}

@MainActor
final class InMemoryProgressWidgetConfigurationStore: ProgressWidgetConfigurationStoring {
    private var comparisons: [ProgressReviewComparison]
    private var daysStudiedAppearance: ProgressDaysStudiedAppearance
    private var showsBestStudyStreak: Bool
    private var selectedLevel: Int?

    init(
        comparisons: [ProgressReviewComparison] =
            ProgressWidgetConfiguration.default.comparisons,
        daysStudiedAppearance: ProgressDaysStudiedAppearance = .default,
        showsBestStudyStreak: Bool = true,
        selectedLevel: Int? = nil
    ) {
        self.comparisons = ProgressWidgetConfiguration.normalizedComparisons(comparisons)
        self.daysStudiedAppearance = daysStudiedAppearance
        self.showsBestStudyStreak = showsBestStudyStreak
        self.selectedLevel = selectedLevel
    }

    func loadComparisons() -> [ProgressReviewComparison] {
        comparisons
    }

    func saveComparisons(_ comparisons: [ProgressReviewComparison]) throws {
        self.comparisons = ProgressWidgetConfiguration.normalizedComparisons(comparisons)
    }

    func loadDaysStudiedAppearance() -> ProgressDaysStudiedAppearance {
        daysStudiedAppearance
    }

    func saveDaysStudiedAppearance(_ appearance: ProgressDaysStudiedAppearance) throws {
        daysStudiedAppearance = appearance
    }

    func loadShowsBestStudyStreak() -> Bool {
        showsBestStudyStreak
    }

    func saveShowsBestStudyStreak(_ isVisible: Bool) throws {
        showsBestStudyStreak = isVisible
    }

    func loadSelectedLevel() -> Int? {
        selectedLevel
    }

    func saveSelectedLevel(_ level: Int?) throws {
        selectedLevel = level
    }
}

@MainActor
final class UserDefaultsProgressWidgetConfigurationStore: ProgressWidgetConfigurationStoring {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        precondition(
            !key.isEmpty,
            "Progress widget configuration requires an explicit account-scoped key."
        )
        self.defaults = defaults
        self.key = key
    }

    func loadComparisons() -> [ProgressReviewComparison] {
        if let payload = loadPayload() {
            return ProgressWidgetConfiguration.normalizedComparisons(payload.comparisons)
        }

        guard let data = defaults.data(forKey: key) else {
            return ProgressWidgetConfiguration.default.comparisons
        }

        if let legacyComparisons = try? JSONDecoder().decode(
            [ProgressReviewComparison].self,
            from: data
        ) {
            return ProgressWidgetConfiguration.normalizedComparisons(legacyComparisons)
        }

        return ProgressWidgetConfiguration.default.comparisons
    }

    func saveComparisons(_ comparisons: [ProgressReviewComparison]) throws {
        let payload = ProgressWidgetConfiguration(
            comparisons: ProgressWidgetConfiguration.normalizedComparisons(comparisons),
            daysStudiedAppearance: loadDaysStudiedAppearance(),
            showsBestStudyStreak: loadShowsBestStudyStreak(),
            selectedLevel: loadSelectedLevel()
        )
        try savePayload(payload)
    }

    func loadDaysStudiedAppearance() -> ProgressDaysStudiedAppearance {
        loadPayload()?.daysStudiedAppearance ?? .default
    }

    func saveDaysStudiedAppearance(_ appearance: ProgressDaysStudiedAppearance) throws {
        let payload = ProgressWidgetConfiguration(
            comparisons: loadComparisons(),
            daysStudiedAppearance: appearance,
            showsBestStudyStreak: loadShowsBestStudyStreak(),
            selectedLevel: loadSelectedLevel()
        )
        try savePayload(payload)
    }

    func loadShowsBestStudyStreak() -> Bool {
        loadPayload()?.showsBestStudyStreak ?? true
    }

    func saveShowsBestStudyStreak(_ isVisible: Bool) throws {
        let payload = ProgressWidgetConfiguration(
            comparisons: loadComparisons(),
            daysStudiedAppearance: loadDaysStudiedAppearance(),
            showsBestStudyStreak: isVisible,
            selectedLevel: loadSelectedLevel()
        )
        try savePayload(payload)
    }

    func loadSelectedLevel() -> Int? {
        loadPayload()?.selectedLevel
    }

    func saveSelectedLevel(_ level: Int?) throws {
        let payload = ProgressWidgetConfiguration(
            comparisons: loadComparisons(),
            daysStudiedAppearance: loadDaysStudiedAppearance(),
            showsBestStudyStreak: loadShowsBestStudyStreak(),
            selectedLevel: level
        )
        try savePayload(payload)
    }

    private func loadPayload() -> ProgressWidgetConfiguration? {
        guard let data = defaults.data(forKey: key),
              let payload = try? JSONDecoder().decode(
                  ProgressWidgetConfiguration.self,
                  from: data
              ),
              (1...ProgressWidgetConfiguration.currentVersion).contains(payload.version) else {
            return nil
        }
        return payload
    }

    private func savePayload(_ payload: ProgressWidgetConfiguration) throws {
        let data = try JSONEncoder().encode(payload)
        defaults.set(data, forKey: key)
        guard defaults.data(forKey: key) == data else {
            throw ProgressWidgetConfigurationStoreError.persistenceFailed
        }
    }
}

@MainActor
final class ProgressOverviewViewModel: ObservableObject {
    static let itemListSummaryLimit = 10
    static let itemListsSectionScrollTarget = "progress-destination-critical-items"
    static let maximumLevel = 60

    enum State: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    typealias ItemList = ProgressItemListCategory

    enum ItemSpreadDisplay: String, CaseIterable, Identifiable {
        case table = "Table"
        case graph = "Graph"

        var id: String { rawValue }
    }

    enum CorrectPercentageGuidance: Equatable {
        case noData
        case questionDetailsUnavailable
        case belowLearningZone
        case learningZone
        case aboveLearningZone
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var snapshot: ProgressSnapshot?
    @Published private(set) var errorMessage: String?
    @Published private(set) var isSnapshotStale = false
    @Published private(set) var widgetConfigurationErrorMessage: String?
    @Published private(set) var widgetConfigurationErrorPeriod: ProgressPeriod?
    @Published private(set) var daysStudiedAppearance: ProgressDaysStudiedAppearance
    @Published private(set) var daysStudiedAppearanceErrorMessage: String?
    @Published private(set) var showsBestStudyStreak: Bool
    @Published private(set) var studyStreakPreferenceErrorMessage: String?
    @Published private(set) var isRefreshing = false
    @Published private(set) var isFetching = false
    @Published private(set) var reviewComparisons: [ProgressReviewComparison]
    @Published private(set) var itemListConfigurations: [ProgressItemListConfiguration]
    @Published private(set) var itemListConfigurationErrorMessage: String?
    @Published private(set) var selectedLevel: Int?
    @Published private(set) var levelSelectionErrorMessage: String?
    @Published var selectedItemList: ItemList = .critical
    @Published var itemSpreadDisplay: ItemSpreadDisplay = .table

    let heatMapViewModel: ProgressHeatMapViewModel

    let criticalPracticeMaximumLevel: @MainActor () -> Int
    private let repository: ProgressRepositoryProtocol
    private let clock: DashboardClock
    private let widgetConfigurationStore: ProgressWidgetConfigurationStoring
    private let itemListConfigurationStore: ProgressItemListConfigurationStore
    private let studyStreakHistoryCoverage: ProgressStudyStreakHistoryCoverage
    private let studyStreakDateText: ProgressStudyStreakDateText
    private let studyStreakPresentationFormatter: ProgressStudyStreakPresentationFormatter
    private var pendingDaysStudiedAppearance: ProgressDaysStudiedAppearance?
    private var pendingShowsBestStudyStreak: Bool?
    private var pendingItemListConfigurationSave: (
        configurations: [ProgressItemListConfiguration],
        selectedItemList: ItemList
    )?
    private var pendingSelectedLevel: Int?
    private var fetchGeneration = 0
    private var activeFetchCompletion: ProgressFetchCompletion?

    init(
        repository: ProgressRepositoryProtocol,
        criticalPracticeMaximumLevel: @escaping @MainActor () -> Int = { 3 },
        clock: DashboardClock = SystemDashboardClock(),
        widgetConfigurationStore: ProgressWidgetConfigurationStoring? = nil,
        heatMapConfigurationStore: ProgressHeatMapConfigurationStore? = nil,
        itemListConfigurationStore: ProgressItemListConfigurationStore? = nil,
        calendar: Calendar = .current,
        locale: Locale? = nil,
        studyStreakHistoryCoverage: ProgressStudyStreakHistoryCoverage = .productionUnavailable
    ) {
        let resolvedWidgetConfigurationStore = widgetConfigurationStore
            ?? InMemoryProgressWidgetConfigurationStore()
        let resolvedItemListConfigurationStore = itemListConfigurationStore
            ?? InMemoryProgressItemListConfigurationStore()
        let storedItemListConfigurations = resolvedItemListConfigurationStore.loadConfigurations()
        let normalizedItemListConfigurations = Self.normalizedItemListConfigurations(
            storedItemListConfigurations
        )
        self.repository = repository
        self.criticalPracticeMaximumLevel = criticalPracticeMaximumLevel
        self.clock = clock
        self.widgetConfigurationStore = resolvedWidgetConfigurationStore
        self.itemListConfigurationStore = resolvedItemListConfigurationStore
        self.studyStreakHistoryCoverage = studyStreakHistoryCoverage
        let resolvedLocale = locale ?? calendar.locale ?? .current
        self.studyStreakDateText = ProgressStudyStreakDateText(
            calendar: calendar,
            locale: resolvedLocale
        )
        self.studyStreakPresentationFormatter = ProgressStudyStreakPresentationFormatter(
            locale: resolvedLocale
        )
        reviewComparisons = ProgressWidgetConfiguration.normalizedComparisons(
            resolvedWidgetConfigurationStore.loadComparisons()
        )
        daysStudiedAppearance = resolvedWidgetConfigurationStore.loadDaysStudiedAppearance()
        daysStudiedAppearanceErrorMessage = nil
        showsBestStudyStreak = resolvedWidgetConfigurationStore.loadShowsBestStudyStreak()
        studyStreakPreferenceErrorMessage = nil
        selectedLevel = resolvedWidgetConfigurationStore.loadSelectedLevel()
        levelSelectionErrorMessage = nil
        itemListConfigurations = normalizedItemListConfigurations
        selectedItemList = normalizedItemListConfigurations.first?.category ?? .critical
        itemListConfigurationErrorMessage = nil
        heatMapViewModel = ProgressHeatMapViewModel(
            now: clock.currentDate(),
            calendar: calendar,
            locale: locale,
            configurationStore: heatMapConfigurationStore ?? InMemoryProgressHeatMapConfigurationStore(),
            hasLoadedActivityContext: false
        )
        if normalizedItemListConfigurations != storedItemListConfigurations {
            resolvedItemListConfigurationStore.saveConfigurations(normalizedItemListConfigurations)
        }
    }

    var availableReviewPeriods: [ProgressPeriod] {
        ProgressPeriod.allCases.filter { period in
            !reviewComparisons.contains(where: { $0.period == period })
        }
    }

    var availableOfficialCorrectPercentagePeriods: [ProgressPeriod] {
        availableReviewPeriods.filter { $0 != .allTime }
    }

    var isAllTimeReviewExtensionAvailable: Bool {
        availableReviewPeriods.contains(.allTime)
    }

    var selectedLevelSummary: ProgressLevelSummary? {
        selectedLevelPresentation?.summary
    }

    var itemSpreadGraphStages: [ProgressItemSpreadStagePresentation] {
        guard let snapshot else { return [] }
        return ProgressItemSpreadStage.allCases.map { stage in
            ProgressItemSpreadStagePresentation(
                stage: stage.rawValue,
                displayName: stage.displayName,
                category: stage.category,
                counts: snapshot.srsStages[stage.rawValue] ?? .empty
            )
        }
    }

    var studyStreakPresentation: ProgressStudyStreakPresentation {
        guard let snapshot else {
            return .unavailable(reason: "Study Streak activity has not loaded yet.")
        }
        return ProgressStudyStreakCalculator.resolve(
            activity: snapshot.activityByDay,
            referenceDate: snapshot.referenceDate,
            calendar: heatMapViewModel.calendar,
            historyCoverage: studyStreakHistoryCoverage
        )
    }

    func studyStreakOfferingReturnText(for date: Date) -> String {
        studyStreakDateText.offeringReturnDate(date)
    }

    func accountOriginText(for date: Date) -> String {
        "Account created \(studyStreakDateText.offeringReturnDate(date))"
    }

    /// Only explicitly injected complete history can establish a true new-user state.
    var hasCompleteStudyHistory: Bool {
        if case .complete = studyStreakHistoryCoverage { return true }
        return false
    }

    func studyStreakDayCountText(for count: Int) -> String {
        studyStreakPresentationFormatter.dayCount(count)
    }

    var levelPresentations: [ProgressLevelPresentation] {
        guard let snapshot else { return [] }
        let currentLevel = snapshot.currentLevel ?? snapshot.levels.last?.level
        guard let currentLevel else { return [] }

        var presentations = snapshot.levels
            .filter { $0.level <= currentLevel }
            .map { summary in
                ProgressLevelPresentation(
                    level: summary.level,
                    status: Self.presentationStatus(
                        for: snapshot.levelState(for: summary.level)
                    ),
                    summary: summary,
                    currentLevel: currentLevel
                )
            }

        if snapshot.currentLevel != nil, currentLevel < Self.maximumLevel {
            presentations.append(
                ProgressLevelPresentation(
                    level: currentLevel + 1,
                    status: .lockedNext,
                    summary: nil,
                    currentLevel: currentLevel
                )
            )
        }
        return presentations
    }

    var selectedLevelPresentation: ProgressLevelPresentation? {
        let requestedLevel = selectedLevel
            ?? snapshot?.currentLevel
            ?? levelPresentations.last(where: { $0.status != .lockedNext })?.level
        return levelPresentations.first { $0.level == requestedLevel }
    }

    var selectedItems: [ProgressSubjectItem] {
        items(for: selectedItemList)
    }

    var selectedSummaryItems: [ProgressSubjectItem] {
        Array(selectedItems.prefix(Self.itemListSummaryLimit))
    }

    func items(for itemList: ItemList) -> [ProgressSubjectItem] {
        guard let snapshot else { return [] }
        switch itemList {
        case .critical: return snapshot.criticalItems
        case .recentlyUnlocked: return snapshot.recentlyUnlocked
        case .recentlyBurned: return snapshot.recentlyBurned
        }
    }

    func makeCriticalItemsPractice() -> CriticalItemsPractice {
        CriticalItemsPractice(items: items(for: .critical), maximumLevel: criticalPracticeMaximumLevel())
    }

    @discardableResult
    func addItemList(
        category: ItemList,
        theme: ProgressItemListTheme = .bloodAndMatcha
    ) -> String {
        let previousConfigurations = itemListConfigurations
        let previousSelection = selectedItemList
        let id = nextItemListIdentifier()
        itemListConfigurations.append(
            ProgressItemListConfiguration(id: id, category: category, theme: theme)
        )
        selectedItemList = category
        persistItemListConfigurations(
            rollingBackTo: previousConfigurations,
            selectedItemList: previousSelection
        )
        return id
    }

    func removeItemList(id: String) {
        guard itemListConfigurations.contains(where: { $0.id == id }) else { return }
        let previousConfigurations = itemListConfigurations
        let previousSelection = selectedItemList
        itemListConfigurations.removeAll { $0.id == id }
        if !itemListConfigurations.contains(where: { $0.category == selectedItemList }) {
            selectedItemList = itemListConfigurations.first?.category ?? .critical
        }
        persistItemListConfigurations(
            rollingBackTo: previousConfigurations,
            selectedItemList: previousSelection
        )
    }

    func moveItemList(id: String, offset: Int) {
        guard let sourceIndex = itemListConfigurations.firstIndex(where: { $0.id == id }) else {
            return
        }
        let destinationIndex = sourceIndex + offset
        guard itemListConfigurations.indices.contains(destinationIndex) else { return }
        let previousConfigurations = itemListConfigurations
        let previousSelection = selectedItemList
        itemListConfigurations.swapAt(sourceIndex, destinationIndex)
        persistItemListConfigurations(
            rollingBackTo: previousConfigurations,
            selectedItemList: previousSelection
        )
    }

    func setItemListCategory(_ category: ItemList, for id: String) {
        guard let index = itemListConfigurations.firstIndex(where: { $0.id == id }),
              itemListConfigurations[index].category != category else {
            return
        }
        let previousConfigurations = itemListConfigurations
        let previousSelection = selectedItemList
        itemListConfigurations[index].category = category
        selectedItemList = category
        persistItemListConfigurations(
            rollingBackTo: previousConfigurations,
            selectedItemList: previousSelection
        )
    }

    func setItemListTheme(_ theme: ProgressItemListTheme, for id: String) {
        guard let index = itemListConfigurations.firstIndex(where: { $0.id == id }),
              itemListConfigurations[index].theme != theme else {
            return
        }
        let previousConfigurations = itemListConfigurations
        let previousSelection = selectedItemList
        itemListConfigurations[index].theme = theme
        persistItemListConfigurations(
            rollingBackTo: previousConfigurations,
            selectedItemList: previousSelection
        )
    }

    func retryItemListConfigurationSave() {
        guard let pendingItemListConfigurationSave else { return }
        let previousConfigurations = itemListConfigurations
        let previousSelection = selectedItemList
        itemListConfigurations = pendingItemListConfigurationSave.configurations
        selectedItemList = pendingItemListConfigurationSave.selectedItemList
        persistItemListConfigurations(
            rollingBackTo: previousConfigurations,
            selectedItemList: previousSelection
        )
    }

    @discardableResult
    func focusItemList(_ category: ItemList) -> String {
        if let configuration = itemListConfigurations.first(where: { $0.category == category }) {
            selectedItemList = category
            return configuration.id
        }
        let addedID = addItemList(category: category)
        if itemListConfigurations.contains(where: { $0.id == addedID }) {
            return addedID
        }
        return itemListConfigurations.first?.id ?? Self.itemListsSectionScrollTarget
    }

    func selectLevel(_ level: Int) {
        guard levelPresentations.contains(where: { $0.level == level }) else { return }
        selectedLevel = level
        persistSelectedLevel(level)
    }

    func retryLevelSelectionSave() {
        guard let pendingSelectedLevel else { return }
        persistSelectedLevel(pendingSelectedLevel)
    }

    static func correctPercentageGuidance(for percentage: Int?, completed: Int = 0) -> CorrectPercentageGuidance {
        guard let percentage else {
            return completed > 0 ? .questionDetailsUnavailable : .noData
        }
        if percentage < 85 { return .belowLearningZone }
        if percentage > 95 { return .aboveLearningZone }
        return .learningZone
    }

    static func showsCorrectPercentageMetrics(for period: ProgressPeriod) -> Bool {
        period != .allTime
    }

    static func showsPreviousReviewComparison(for period: ProgressPeriod) -> Bool {
        period != .allTime
    }

    /// A read-only diagnostic for observing clients waiting on the current owner.
    var pendingFetchWaiterCount: Int {
        get async { await activeFetchCompletion?.waiterCount ?? 0 }
    }

    func loadForRouteEntry() async {
        guard !Task.isCancelled else { return }
        while let completion = activeFetchCompletion {
            // A concurrent entry uses the current result, unless its owner was cancelled.
            guard await completion.wait() == true, !Task.isCancelled else { return }
        }
        if snapshot == nil, state == .idle {
            await load()
        } else {
            await refresh()
        }
    }

    func load() async {
        guard state == .idle else { return }
        let (generation, completion) = beginFetch()
        state = .loading
        let wasCancelled = await fetch(retainingSnapshotOnFailure: false, generation: generation)
        if generation == fetchGeneration {
            activeFetchCompletion = nil
            isFetching = false
        }
        await completion.finish(wasCancelled: wasCancelled)
    }

    func refresh() async {
        guard !isRefreshing else { return }
        let (generation, completion) = beginFetch()
        isRefreshing = true
        let wasCancelled = await fetch(
            retainingSnapshotOnFailure: snapshot != nil,
            generation: generation
        )
        if generation == fetchGeneration {
            isRefreshing = false
            activeFetchCompletion = nil
            isFetching = false
        }
        await completion.finish(wasCancelled: wasCancelled)
    }

    func addReviewComparison(period: ProgressPeriod) {
        guard !reviewComparisons.contains(where: { $0.period == period }) else { return }
        persistReviewComparisons(
            reviewComparisons + [
                ProgressReviewComparison(period: period, theme: .bloodAndMatcha)
            ],
            affectedPeriod: period
        )
    }

    func removeReviewComparison(period: ProgressPeriod) {
        guard reviewComparisons.count > 1 else { return }
        persistReviewComparisons(
            reviewComparisons.filter { $0.period != period },
            affectedPeriod: period
        )
    }

    func setReviewComparisonTheme(_ theme: ProgressReviewComparisonTheme, for period: ProgressPeriod) {
        guard let index = reviewComparisons.firstIndex(where: { $0.period == period }) else { return }
        var nextComparisons = reviewComparisons
        nextComparisons[index] = ProgressReviewComparison(
            period: period,
            theme: theme.officialTheme
        )
        persistReviewComparisons(nextComparisons, affectedPeriod: period)
    }

    func moveReviewComparison(period: ProgressPeriod, offset: Int) {
        guard let sourceIndex = reviewComparisons.firstIndex(where: { $0.period == period }) else {
            return
        }
        let destinationIndex = sourceIndex + offset
        guard reviewComparisons.indices.contains(destinationIndex) else { return }
        var nextComparisons = reviewComparisons
        nextComparisons.swapAt(sourceIndex, destinationIndex)
        persistReviewComparisons(nextComparisons, affectedPeriod: period)
    }

    func setDaysStudiedVoidTheme(_ theme: ProgressDaysStudiedVoidTheme) {
        guard daysStudiedAppearance.voidTheme != theme else { return }
        var nextAppearance = daysStudiedAppearance
        nextAppearance.voidTheme = theme
        persistDaysStudiedAppearance(nextAppearance)
    }

    func setDaysStudiedSceneTheme(_ theme: ProgressDaysStudiedSceneTheme) {
        guard daysStudiedAppearance.sceneTheme != theme else { return }
        var nextAppearance = daysStudiedAppearance
        nextAppearance.sceneTheme = theme
        persistDaysStudiedAppearance(nextAppearance)
    }

    func retryDaysStudiedAppearanceSave() {
        guard let pendingDaysStudiedAppearance else { return }
        persistDaysStudiedAppearance(pendingDaysStudiedAppearance)
    }

    func setShowsBestStudyStreak(_ isVisible: Bool) {
        guard showsBestStudyStreak != isVisible else { return }
        persistShowsBestStudyStreak(isVisible)
    }

    func retryStudyStreakPreferenceSave() {
        guard let pendingShowsBestStudyStreak else { return }
        persistShowsBestStudyStreak(pendingShowsBestStudyStreak)
    }

    private func beginFetch() -> (Int, ProgressFetchCompletion) {
        fetchGeneration += 1
        let completion = ProgressFetchCompletion()
        activeFetchCompletion = completion
        isFetching = true
        return (fetchGeneration, completion)
    }

    private func fetch(retainingSnapshotOnFailure: Bool, generation: Int) async -> Bool {
        errorMessage = nil
        do {
            try Task.checkCancellation()
            let fetched = try await repository.fetchProgress(now: clock.currentDate())
            try Task.checkCancellation()
            guard generation == fetchGeneration else { return false }
            snapshot = fetched
            isSnapshotStale = false
            let previousSelection = selectedLevel
            let requestedLevel = selectedLevel ?? fetched.currentLevel
            let resolvedSelection = levelPresentations.contains(where: { $0.level == requestedLevel })
                ? requestedLevel
                : fetched.currentLevel
            selectedLevel = resolvedSelection
            if previousSelection != nil, previousSelection != resolvedSelection {
                persistSelectedLevel(resolvedSelection)
            }
            heatMapViewModel.update(
                activity: fetched.activityByDay,
                now: fetched.referenceDate,
                historyStart: fetched.accountStartedAt
            )
            state = .loaded
            return false
        } catch is CancellationError {
            guard generation == fetchGeneration else { return true }
            errorMessage = nil
            state = snapshot == nil ? .idle : .loaded
            return true
        } catch {
            guard generation == fetchGeneration else { return false }
            if Task.isCancelled {
                errorMessage = nil
                state = snapshot == nil ? .idle : .loaded
                return true
            }
            let message = error.localizedDescription
            errorMessage = message
            isSnapshotStale = snapshot != nil
            state = retainingSnapshotOnFailure ? .loaded : .failed(message)
            return false
        }
    }

    private func persistReviewComparisons(
        _ comparisons: [ProgressReviewComparison],
        affectedPeriod: ProgressPeriod
    ) {
        let normalized = ProgressWidgetConfiguration.normalizedComparisons(comparisons)
        do {
            try widgetConfigurationStore.saveComparisons(normalized)
            reviewComparisons = normalized
            widgetConfigurationErrorMessage = nil
            widgetConfigurationErrorPeriod = nil
        } catch {
            widgetConfigurationErrorMessage =
                "Your Progress layout wasn’t saved. No changes were applied. Try again."
            widgetConfigurationErrorPeriod = affectedPeriod
        }
    }

    private func persistSelectedLevel(_ level: Int?) {
        do {
            try widgetConfigurationStore.saveSelectedLevel(level)
            pendingSelectedLevel = nil
            levelSelectionErrorMessage = nil
        } catch {
            pendingSelectedLevel = level
            levelSelectionErrorMessage =
                "Your selected Progress level wasn’t saved. It won’t restore after relaunch. Try again."
        }
    }

    private func persistDaysStudiedAppearance(_ appearance: ProgressDaysStudiedAppearance) {
        do {
            try widgetConfigurationStore.saveDaysStudiedAppearance(appearance)
            daysStudiedAppearance = appearance
            pendingDaysStudiedAppearance = nil
            daysStudiedAppearanceErrorMessage = nil
        } catch {
            pendingDaysStudiedAppearance = appearance
            daysStudiedAppearanceErrorMessage =
                "Your Days Studied appearance wasn’t saved. No changes were applied. Try again."
        }
    }

    private func persistShowsBestStudyStreak(_ isVisible: Bool) {
        do {
            try widgetConfigurationStore.saveShowsBestStudyStreak(isVisible)
            showsBestStudyStreak = isVisible
            pendingShowsBestStudyStreak = nil
            studyStreakPreferenceErrorMessage = nil
        } catch {
            pendingShowsBestStudyStreak = isVisible
            studyStreakPreferenceErrorMessage =
                "Your Study Streak preference wasn’t saved. No changes were applied. Try again."
        }
    }

    private func persistItemListConfigurations(
        rollingBackTo previousConfigurations: [ProgressItemListConfiguration],
        selectedItemList previousSelection: ItemList
    ) {
        let intendedConfigurations = itemListConfigurations
        let intendedSelection = selectedItemList
        guard itemListConfigurationStore.saveConfigurations(intendedConfigurations) else {
            pendingItemListConfigurationSave = (
                configurations: intendedConfigurations,
                selectedItemList: intendedSelection
            )
            itemListConfigurations = previousConfigurations
            selectedItemList = previousSelection
            itemListConfigurationErrorMessage =
                "Your Item List changes weren’t saved. No changes were applied. Try again."
            return
        }
        pendingItemListConfigurationSave = nil
        itemListConfigurationErrorMessage = nil
    }

    private func nextItemListIdentifier() -> String {
        let existing = Set(itemListConfigurations.map(\.id))
        var sequence = 1
        while existing.contains("item-list-\(sequence)") {
            sequence += 1
        }
        return "item-list-\(sequence)"
    }

    private static func normalizedItemListConfigurations(
        _ configurations: [ProgressItemListConfiguration]
    ) -> [ProgressItemListConfiguration] {
        var identifiers = Set<String>()
        var nextSequence = 1
        return configurations.map { configuration in
            var identifier = configuration.id
            if identifier.isEmpty || identifiers.contains(identifier) {
                while identifiers.contains("item-list-\(nextSequence)") {
                    nextSequence += 1
                }
                identifier = "item-list-\(nextSequence)"
                nextSequence += 1
            }
            identifiers.insert(identifier)
            return ProgressItemListConfiguration(
                id: identifier,
                category: configuration.category,
                theme: configuration.theme
            )
        }
    }

    private static func presentationStatus(
        for state: ProgressLevelState
    ) -> ProgressLevelPresentationStatus {
        switch state {
        case .current: .current
        case .passedWithItemsRemaining: .passedWithItemsRemaining
        case .complete: .complete
        }
    }
}

/// Coordinates route entrants without retaining a ViewModel in cancellation cleanup.
private actor ProgressFetchCompletion {
    private var wasCancelled: Bool?
    private var waiters: [UUID: CheckedContinuation<Bool?, Never>] = [:]

    var waiterCount: Int { waiters.count }

    func wait() async -> Bool? {
        let id = UUID()
        return await withTaskCancellationHandler {
            guard !Task.isCancelled else { return nil }
            if let wasCancelled { return wasCancelled }
            return await withCheckedContinuation { waiters[id] = $0 }
        } onCancel: {
            // The synchronous cancellation callback can only enqueue actor cleanup.
            // This task owns no repository or ViewModel and resumes just this waiter.
            Task { await self.cancelWaiter(id) }
        }
    }

    func finish(wasCancelled: Bool) {
        guard self.wasCancelled == nil else { return }
        self.wasCancelled = wasCancelled
        let pending = Array(waiters.values)
        waiters.removeAll()
        pending.forEach { $0.resume(returning: wasCancelled) }
    }

    private func cancelWaiter(_ id: UUID) {
        waiters.removeValue(forKey: id)?.resume(returning: nil)
    }
}
