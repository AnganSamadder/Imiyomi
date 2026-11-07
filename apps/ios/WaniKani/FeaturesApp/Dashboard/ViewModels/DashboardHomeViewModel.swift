import Foundation
import SwiftUI
import UserNotifications
import WaniKaniCore


struct DashboardNotificationReconciliation: Equatable, Sendable {
    let availableLessonsCount: Int
    let nextReviewsAt: Date?
    let reviewCountAtNextAvailability: Int
    var observedAt: Date = Date()
    var studyRevision: UInt = 0
    var reviewAvailability: [StudyReminderReviewAvailability] = []
}

struct DashboardSessionMetricPresentation: Equatable, Sendable {
    let displayValue: String
    let accessibilityValue: String
    let isActionEnabled: Bool
}

enum DashboardExtraStudyLaunchBehavior: Equatable, Sendable {
    case requestsModeOrResumesUnfinishedSession

    var guidance: String {
        "Selecting a mode requests it, but an unfinished Extra Study session resumes first."
    }

    var accessibilityHint: String {
        "Requests this Extra Study mode. An unfinished session may resume first."
    }
}

struct DashboardExtraStudyModeCard: Equatable, Identifiable, Sendable {
    let mode: ExtraStudyMode
    let title: String
    let count: Int?
    let countDescription: String
    let launchBehavior = DashboardExtraStudyLaunchBehavior.requestsModeOrResumesUnfinishedSession

    var id: ExtraStudyMode { mode }
}

struct DashboardExtraStudySavedSessionCard: Equatable, Sendable {
    let mode: ExtraStudyMode
    let title: String
    let progressText: String
    let isCompleted: Bool
    let launchBehavior = DashboardExtraStudyLaunchBehavior.requestsModeOrResumesUnfinishedSession

    var actionTitle: String {
        isCompleted ? "Open completed \(title)" : "Resume \(title)"
    }
}

struct DashboardRecentMistakesCard: Equatable, Sendable {
    let count: Int?
    let countDescription: String
    let guidance: String
    let destination: ExtraStudyMode
    let launchBehavior = DashboardExtraStudyLaunchBehavior.requestsModeOrResumesUnfinishedSession
}


struct DashboardRecentMistakesFlashcardState: Equatable, Sendable {
    private(set) var subjectIDs: [Int]
    private(set) var currentIndex = 0
    private(set) var isAnswerRevealed = false
    private(set) var isComplete = false

    init(subjectIDs: [Int] = []) {
        self.subjectIDs = subjectIDs
    }

    var currentSubjectID: Int? {
        guard !isComplete, subjectIDs.indices.contains(currentIndex) else { return nil }
        return subjectIDs[currentIndex]
    }

    var canGoPrevious: Bool {
        isComplete ? !subjectIDs.isEmpty : currentIndex > 0
    }

    var canGoNext: Bool {
        !isComplete && !subjectIDs.isEmpty && currentIndex < subjectIDs.index(before: subjectIDs.endIndex)
    }

    mutating func revealOrAdvance() {
        guard currentSubjectID != nil else { return }
        if !isAnswerRevealed {
            isAnswerRevealed = true
        } else {
            goNextOrComplete()
        }
    }

    mutating func goPrevious() {
        guard canGoPrevious else { return }
        if isComplete {
            isComplete = false
            currentIndex = subjectIDs.index(before: subjectIDs.endIndex)
        } else {
            currentIndex -= 1
        }
        isAnswerRevealed = false
    }

    mutating func goNextOrComplete() {
        guard currentSubjectID != nil else { return }
        if canGoNext {
            currentIndex += 1
            isAnswerRevealed = false
        } else {
            isComplete = true
            isAnswerRevealed = false
        }
    }

    mutating func restart() {
        currentIndex = 0
        isAnswerRevealed = false
        isComplete = subjectIDs.isEmpty
    }

    mutating func reconcile(subjectIDs newSubjectIDs: [Int]) {
        guard subjectIDs != newSubjectIDs else { return }
        subjectIDs = newSubjectIDs
        restart()
    }
}

enum DashboardExtraStudyState: Equatable, Sendable {
    case unavailable
    case loading
    case loaded(ExtraStudySnapshot)
    case failed(String)
}


enum DashboardCommunityDestination: String, CaseIterable, Hashable, Identifiable, Sendable {
    case forums
    case studyJournals
    case bookClubs

    var id: Self { self }

    var displayName: String {
        switch self {
        case .forums: "WaniKani Forums"
        case .studyJournals: "Study Journals"
        case .bookClubs: "Book Clubs"
        }
    }

    var requiresNativeCategoryResolution: Bool {
        self != .forums
    }
}


@MainActor
protocol DashboardNotificationScheduling {
    func captureStudyRevision() -> UInt
    func reconcile(_ reconciliation: DashboardNotificationReconciliation) async
}

extension DashboardNotificationScheduling {
    func captureStudyRevision() -> UInt { 0 }
}

@MainActor
final class DashboardNotificationScheduler: DashboardNotificationScheduling {
    private let preferencesManager: PreferencesManager
    private let notificationManager: NotificationManager

    init(
        preferencesManager: PreferencesManager = PreferencesManager(),
        notificationManager: NotificationManager = NotificationManager()
    ) {
        self.preferencesManager = preferencesManager
        self.notificationManager = notificationManager
    }

    func reconcile(_ reconciliation: DashboardNotificationReconciliation) async {
        guard !Task.isCancelled else { return }
        let settings: StudySettingsSnapshot
        do {
            settings = try preferencesManager.loadStudySettingsSnapshot()
        } catch {
            notificationManager.cancelAllNotifications()
            #if DEBUG
            SmartLogger.shared.error("Study notification settings could not be loaded")
            #endif
            return
        }

        guard settings.notificationsEnabled else {
            notificationManager.cancelAllNotifications()
            return
        }

        let authorizationStatus = await notificationManager.getAuthorizationStatus()
        guard !Task.isCancelled else { return }
        guard authorizationStatus == .authorized ||
                authorizationStatus == .provisional ||
                authorizationStatus == .ephemeral else {
            do {
                try preferencesManager.updateStudyNotificationsEnabled(false)
            } catch {
                #if DEBUG
                SmartLogger.shared.error("Study notification preference could not be reconciled")
                #endif
            }
            notificationManager.cancelAllNotifications()
            return
        }

        notificationManager.cancelAllNotifications()

        if let nextReviewsAt = reconciliation.nextReviewsAt,
           reconciliation.reviewCountAtNextAvailability > 0 {
            do {
                try await notificationManager.scheduleReviewReminder(
                    at: nextReviewsAt,
                    reviewCount: reconciliation.reviewCountAtNextAvailability
                )
            } catch {
                #if DEBUG
                SmartLogger.shared.error("Failed to schedule the next review reminder")
                #endif
            }
        }

        if reconciliation.availableLessonsCount > 0 {
            guard !Task.isCancelled else { return }
            do {
                try await notificationManager.scheduleLessonReminder(
                    lessonCount: reconciliation.availableLessonsCount
                )
            } catch {
                #if DEBUG
                SmartLogger.shared.error("Failed to schedule the lesson reminder")
                #endif
            }
        }
    }
}

@MainActor
final class DashboardHomeViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var forecast: DashboardForecast?
    @Published private(set) var next24HourForecastHours: [DashboardForecastHour] = []
    @Published private(set) var assignmentForecast: AssignmentReviewForecast?
    @Published private(set) var progress: DashboardProgressSnapshot?
    @Published private(set) var extraStudyState: DashboardExtraStudyState = .unavailable
    @Published private(set) var savedExtraStudySession: DashboardExtraStudySavedSessionCard?
    @Published private(set) var selectedForecastDayDetail: DashboardForecastDayDetail?
    @Published private(set) var visibleForecastPeriods: Set<DashboardForecastPeriod>
    @Published private(set) var priorityReviewForecastPeriods: Set<DashboardForecastPeriod>
    @Published private(set) var showsAvailablePriorityReviews: Bool
    @Published private(set) var recentMistakesWidgetStyle: DashboardRecentMistakesWidgetStyle
    @Published private(set) var availablePriorityReviewsCount: Int?
    @Published private(set) var forecastThemesByPeriod: [DashboardForecastPeriod: DashboardForecastTheme]
    @Published private(set) var widgetOrder: [DashboardWidgetFamily]
    @Published private(set) var hiddenWidgetFamilies: Set<DashboardWidgetFamily>
    @Published private(set) var widgetGroups: [DashboardWidgetGroup]
    @Published private(set) var dashboardConfigurationErrorMessage: String?
    @Published private(set) var isRefreshing = false
    @Published private(set) var isFetching = false
    @Published private(set) var refreshErrorMessage: String?
    @Published private(set) var recentMistakesCountIsCurrent = false

    private let repository: DashboardRepositoryProtocol
    private let lessonRepository: LessonSessionRepositoryProtocol?
    @Published private(set) var dailyLessonAllowance: Int?
    private let extraStudyRepository: ExtraStudyRepositoryProtocol?
    private let savedExtraStudySessionProvider:
        @MainActor () -> ExtraStudySavedSessionProjection?
    private let clock: DashboardClock
    private let calendar: Calendar
    private let locale: Locale
    private let notificationScheduler: DashboardNotificationScheduling?
    private let forecastConfigurationStore: DashboardForecastConfigurationStoring
    private var reviewAssignments: [AssignmentSnapshot] = []
    private var pendingConfigurationRetry: DashboardForecastConfiguration?
    private var recentMistakesExpiryTask: Task<Void, Never>?
    private var extraStudyLoadGeneration = 0
    private var activeFetchCompletion: DashboardFetchCompletion?

    init(
        repository: DashboardRepositoryProtocol,
        lessonRepository: LessonSessionRepositoryProtocol? = nil,
        extraStudyRepository: ExtraStudyRepositoryProtocol? = nil,
        clock: DashboardClock = SystemDashboardClock(),
        calendar: Calendar = .current,
        locale: Locale = .current,
        notificationScheduler: DashboardNotificationScheduling? = nil,
        forecastConfigurationStore: DashboardForecastConfigurationStoring? = nil,
        savedExtraStudySessionProvider:
            @escaping @MainActor () -> ExtraStudySavedSessionProjection? = { nil }
    ) {
        let resolvedForecastConfigurationStore = forecastConfigurationStore
            ?? InMemoryDashboardForecastConfigurationStore()
        let forecastConfiguration = resolvedForecastConfigurationStore.loadConfiguration()
        self.repository = repository
        self.lessonRepository = lessonRepository
        self.extraStudyRepository = extraStudyRepository
        self.savedExtraStudySessionProvider = savedExtraStudySessionProvider
        self.clock = clock
        self.calendar = calendar
        self.locale = locale
        self.notificationScheduler = notificationScheduler
        self.forecastConfigurationStore = resolvedForecastConfigurationStore
        self.visibleForecastPeriods = forecastConfiguration.visiblePeriods
        self.priorityReviewForecastPeriods = forecastConfiguration.priorityReviewPeriods
        self.showsAvailablePriorityReviews = forecastConfiguration.showsAvailablePriorityReviews
        self.recentMistakesWidgetStyle = forecastConfiguration.recentMistakesWidgetStyle
        self.availablePriorityReviewsCount = nil
        self.forecastThemesByPeriod = forecastConfiguration.themesByPeriod
        self.widgetOrder = forecastConfiguration.widgetOrder
        self.hiddenWidgetFamilies = forecastConfiguration.hiddenWidgetFamilies
        self.widgetGroups = forecastConfiguration.widgetGroups
        self.dashboardConfigurationErrorMessage = nil
        self.savedExtraStudySession = Self.makeSavedExtraStudySessionCard(
            from: savedExtraStudySessionProvider()
        )
    }

    /// A read-only diagnostic for observing clients waiting on the current owner.
    var pendingFetchWaiterCount: Int {
        get async { await activeFetchCompletion?.waiterCount ?? 0 }
    }

    func load() async {
        guard !Task.isCancelled else { return }
        while let completion = activeFetchCompletion {
            guard await completion.wait() == true, !Task.isCancelled else { return }
        }
        let completion = DashboardFetchCompletion()
        activeFetchCompletion = completion
        isFetching = true
        refreshSavedExtraStudySession()
        state = .loading
        availablePriorityReviewsCount = nil
        refreshErrorMessage = nil
        let extraStudyGeneration = beginExtraStudyLoading()
        async let dashboardLoad: Void = fetch(retainingLoadedDashboardOnFailure: false)
        async let extraStudyLoad: Void = fetchExtraStudyAvailability(
            generation: extraStudyGeneration
        )
        _ = await (dashboardLoad, extraStudyLoad)
        activeFetchCompletion = nil
        isFetching = false
        await completion.finish(wasCancelled: Task.isCancelled)
    }

    /// Confirmed study changes need a new snapshot even when an earlier read
    /// completes normally. Ordinary foreground/route refreshes keep coalescing.
    func refreshAfterConfirmedStudy() async {
        while let completion = activeFetchCompletion {
            guard await completion.wait() != nil, !Task.isCancelled else { return }
        }
        await refresh()
    }

    func refresh() async {
        guard !Task.isCancelled else { return }
        while let completion = activeFetchCompletion {
            guard await completion.wait() == true, !Task.isCancelled else { return }
        }
        guard state == .loaded, !isRefreshing else { return }
        let completion = DashboardFetchCompletion()
        activeFetchCompletion = completion
        isFetching = true
        refreshSavedExtraStudySession()
        isRefreshing = true
        availablePriorityReviewsCount = nil
        refreshErrorMessage = nil
        let extraStudyGeneration = beginExtraStudyLoading()
        async let dashboardRefresh: Void = fetch(retainingLoadedDashboardOnFailure: true)
        async let extraStudyRefresh: Void = fetchExtraStudyAvailability(
            generation: extraStudyGeneration
        )
        _ = await (dashboardRefresh, extraStudyRefresh)
        isRefreshing = false
        activeFetchCompletion = nil
        isFetching = false
        await completion.finish(wasCancelled: Task.isCancelled)
    }

    func retryExtraStudy() async {
        let generation = beginExtraStudyLoading()
        await fetchExtraStudyAvailability(generation: generation)
    }

    func refreshSavedExtraStudySession() {
        savedExtraStudySession = Self.makeSavedExtraStudySessionCard(
            from: savedExtraStudySessionProvider()
        )
    }

    func isForecastPeriodVisible(_ period: DashboardForecastPeriod) -> Bool {
        visibleForecastPeriods.contains(period)
    }

    func setForecastPeriod(_ period: DashboardForecastPeriod, isVisible: Bool) {
        updateConfiguration { configuration in
            var visiblePeriods = configuration.visiblePeriods
            if isVisible {
                visiblePeriods.insert(period)
            } else {
                visiblePeriods.remove(period)
            }
            return configuration.replacing(visiblePeriods: visiblePeriods)
        }
    }

    func isPriorityReviewsVisible(_ period: DashboardForecastPeriod) -> Bool {
        priorityReviewForecastPeriods.contains(period)
    }

    func setPriorityReviews(_ period: DashboardForecastPeriod, isVisible: Bool) {
        updateConfiguration { configuration in
            var priorityPeriods = configuration.priorityReviewPeriods
            if isVisible {
                priorityPeriods.insert(period)
            } else {
                priorityPeriods.remove(period)
            }
            return configuration.replacing(priorityReviewPeriods: priorityPeriods)
        }
    }

    func setAvailablePriorityReviewsVisible(_ isVisible: Bool) {
        updateConfiguration { $0.replacing(showsAvailablePriorityReviews: isVisible) }
    }

    func setRecentMistakesWidgetStyle(_ style: DashboardRecentMistakesWidgetStyle) {
        updateConfiguration { $0.replacing(recentMistakesWidgetStyle: style) }
    }

    func forecastTheme(for period: DashboardForecastPeriod) -> DashboardForecastTheme {
        forecastThemesByPeriod[period] ?? .bloodAndMatcha
    }

    func setForecastTheme(_ theme: DashboardForecastTheme, for period: DashboardForecastPeriod) {
        updateConfiguration { configuration in
            var themes = configuration.themesByPeriod
            themes[period] = theme
            return configuration.replacing(themesByPeriod: themes)
        }
    }

    var visibleWidgetFamilies: [DashboardWidgetFamily] {
        widgetGroups.flatMap(\.widgets)
    }

    var placedWidgetFamilies: [DashboardWidgetFamily] {
        visibleWidgetFamilies
    }

    var availableWidgetFamilies: [DashboardWidgetFamily] {
        widgetOrder.filter { hiddenWidgetFamilies.contains($0) }
    }

    var shouldShowStandaloneLifecycleControls: Bool {
        !isWidgetVisible(.upcoming) && (state != .loaded || isRefreshing || refreshErrorMessage != nil)
    }

    func isWidgetVisible(_ family: DashboardWidgetFamily) -> Bool {
        visibleWidgetFamilies.contains(family)
    }

    func canHideWidget(_ family: DashboardWidgetFamily) -> Bool {
        isWidgetVisible(family) && visibleWidgetFamilies.count > 1
    }

    func setWidget(_ family: DashboardWidgetFamily, isVisible: Bool) {
        guard isVisible || canHideWidget(family) else { return }
        if isVisible {
            restoreWidgetToLegacyPosition(family)
        } else {
            removeWidget(family)
        }
    }

    func moveWidget(_ family: DashboardWidgetFamily, direction: DashboardWidgetMoveDirection) {
        let placedFamilies = placedWidgetFamilies
        guard let currentIndex = placedFamilies.firstIndex(of: family) else { return }
        let destinationIndex: Int
        switch direction {
        case .earlier:
            destinationIndex = currentIndex - 1
        case .later:
            destinationIndex = currentIndex + 1
        }
        guard placedFamilies.indices.contains(destinationIndex) else { return }

        let destinationFamily = placedFamilies[destinationIndex]

        updateConfiguration { configuration in
            var groups = configuration.widgetGroups
            guard let source = Self.widgetLocation(family, in: groups),
                  let destination = Self.widgetLocation(destinationFamily, in: groups) else {
                return configuration
            }
            let sourceFamily = groups[source.groupIndex].widgets[source.widgetIndex]
            groups[source.groupIndex] = groups[source.groupIndex].replacing(
                widgets: replacingWidget(
                    in: groups[source.groupIndex].widgets,
                    at: source.widgetIndex,
                    with: groups[destination.groupIndex].widgets[destination.widgetIndex]
                )
            )
            groups[destination.groupIndex] = groups[destination.groupIndex].replacing(
                widgets: replacingWidget(
                    in: groups[destination.groupIndex].widgets,
                    at: destination.widgetIndex,
                    with: sourceFamily
                )
            )
            return configuration.replacing(widgetGroups: groups)
        }
    }

    func widgetGroup(id: String) -> DashboardWidgetGroup? {
        widgetGroups.first { $0.id == id }
    }

    @discardableResult
    func addWidgetGroup(
        relativeTo groupID: String,
        placement: DashboardWidgetGroupPlacement
    ) -> String? {
        guard let anchorIndex = widgetGroups.firstIndex(where: { $0.id == groupID }) else { return nil }
        let newGroupID = "group-\(UUID().uuidString.lowercased())"
        let insertionIndex = placement == .above ? anchorIndex : anchorIndex + 1
        updateConfiguration { configuration in
            var groups = configuration.widgetGroups
            groups.insert(
                DashboardWidgetGroup(id: newGroupID, layout: .single, widgets: []),
                at: insertionIndex
            )
            return configuration.replacing(widgetGroups: groups)
        }
        return widgetGroups.contains(where: { $0.id == newGroupID }) ? newGroupID : nil
    }

    @discardableResult
    func removeWidgetGroup(_ groupID: String) -> Bool {
        guard let group = widgetGroup(id: groupID),
              placedWidgetFamilies.count - group.widgets.count > 0 else {
            return false
        }
        updateConfiguration { configuration in
            configuration.replacing(
                widgetGroups: configuration.widgetGroups.filter { $0.id != groupID }
            )
        }
        return widgetGroup(id: groupID) == nil
    }

    @discardableResult
    func setWidgetGroupLayout(
        _ layout: DashboardWidgetGroupLayout,
        groupID: String
    ) -> Bool {
        guard let group = widgetGroup(id: groupID), group.widgets.count <= layout.capacity else {
            return false
        }
        updateConfiguration { configuration in
            var groups = configuration.widgetGroups
            guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return configuration }
            groups[index] = groups[index].replacing(layout: layout)
            return configuration.replacing(widgetGroups: groups)
        }
        return widgetGroup(id: groupID)?.layout == layout
    }

    @discardableResult
    func addWidget(_ family: DashboardWidgetFamily, toGroupID groupID: String) -> Bool {
        guard availableWidgetFamilies.contains(family),
              let group = widgetGroup(id: groupID),
              group.widgets.count < group.layout.capacity else {
            return false
        }
        updateConfiguration { configuration in
            var groups = configuration.widgetGroups
            guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return configuration }
            groups[index] = groups[index].replacing(widgets: groups[index].widgets + [family])
            return configuration.replacing(widgetGroups: groups)
        }
        return widgetGroup(id: groupID)?.widgets.contains(family) == true
    }

    func removeWidget(_ family: DashboardWidgetFamily) {
        guard canHideWidget(family) else { return }
        updateConfiguration { configuration in
            var groups = configuration.widgetGroups
            guard let location = Self.widgetLocation(family, in: groups) else { return configuration }
            groups[location.groupIndex] = groups[location.groupIndex].replacing(
                widgets: groups[location.groupIndex].widgets.filter { $0 != family }
            )
            return configuration.replacing(widgetGroups: groups)
        }
    }

    @discardableResult
    func moveWidget(
        _ family: DashboardWidgetFamily,
        toGroupID groupID: String,
        position: Int
    ) -> Bool {
        guard let source = Self.widgetLocation(family, in: widgetGroups),
              let destinationIndex = widgetGroups.firstIndex(where: { $0.id == groupID }) else {
            return false
        }
        let destination = widgetGroups[destinationIndex]
        let isSameGroup = source.groupIndex == destinationIndex
        guard isSameGroup || destination.widgets.count < destination.layout.capacity else { return false }

        updateConfiguration { configuration in
            var groups = configuration.widgetGroups
            guard let liveSource = Self.widgetLocation(family, in: groups),
                  let liveDestination = groups.firstIndex(where: { $0.id == groupID }) else {
                return configuration
            }
            var sourceWidgets = groups[liveSource.groupIndex].widgets
            sourceWidgets.remove(at: liveSource.widgetIndex)
            groups[liveSource.groupIndex] = groups[liveSource.groupIndex].replacing(widgets: sourceWidgets)

            var destinationWidgets = groups[liveDestination].widgets
            let insertionIndex = min(max(0, position), destinationWidgets.endIndex)
            destinationWidgets.insert(family, at: insertionIndex)
            groups[liveDestination] = groups[liveDestination].replacing(widgets: destinationWidgets)
            return configuration.replacing(widgetGroups: groups)
        }
        return widgetGroup(id: groupID)?.widgets.contains(family) == true
    }

    func moveWidgetGroup(_ groupID: String, direction: DashboardWidgetMoveDirection) {
        guard let currentIndex = widgetGroups.firstIndex(where: { $0.id == groupID }) else { return }
        let destinationIndex = direction == .earlier ? currentIndex - 1 : currentIndex + 1
        guard widgetGroups.indices.contains(destinationIndex) else { return }
        updateConfiguration { configuration in
            var groups = configuration.widgetGroups
            groups.swapAt(currentIndex, destinationIndex)
            return configuration.replacing(widgetGroups: groups)
        }
    }

    func restoreDefaultWidgetLayout() {
        updateConfiguration {
            $0.replacing(
                widgetOrder: DashboardWidgetFamily.freshAndResetOrder,
                hiddenWidgetFamilies: [],
                widgetGroups: DashboardWidgetGroup.defaults
            )
        }
    }

    private func restoreWidgetToLegacyPosition(_ family: DashboardWidgetFamily) {
        guard availableWidgetFamilies.contains(family) else { return }
        updateConfiguration { configuration in
            var groups = configuration.widgetGroups
            if let retainedGroupIndex = groups.firstIndex(where: {
                $0.widgets.isEmpty && (
                    $0.id == "default-\(family.rawValue)"
                        || $0.id.hasPrefix("restored-\(family.rawValue)-")
                )
            }) {
                groups[retainedGroupIndex] = groups[retainedGroupIndex].replacing(widgets: [family])
                return configuration.replacing(widgetGroups: groups)
            }
            let familyOrder = configuration.widgetOrder
            guard let familyIndex = familyOrder.firstIndex(of: family) else { return configuration }
            let previousPlacedFamily = familyOrder[..<familyIndex].last {
                configuration.hiddenWidgetFamilies.contains($0) == false
            }
            let insertionIndex: Int
            if let previousPlacedFamily,
               let previousGroupIndex = groups.firstIndex(where: { $0.widgets.contains(previousPlacedFamily) }) {
                insertionIndex = previousGroupIndex + 1
            } else {
                insertionIndex = 0
            }
            groups.insert(
                DashboardWidgetGroup(
                    id: "restored-\(family.rawValue)-\(UUID().uuidString.lowercased())",
                    layout: .single,
                    widgets: [family]
                ),
                at: insertionIndex
            )
            return configuration.replacing(widgetGroups: groups)
        }
    }

    private static func widgetLocation(
        _ family: DashboardWidgetFamily,
        in groups: [DashboardWidgetGroup]
    ) -> (groupIndex: Int, widgetIndex: Int)? {
        for (groupIndex, group) in groups.enumerated() {
            if let widgetIndex = group.widgets.firstIndex(of: family) {
                return (groupIndex, widgetIndex)
            }
        }
        return nil
    }

    private func replacingWidget(
        in widgets: [DashboardWidgetFamily],
        at index: Int,
        with family: DashboardWidgetFamily
    ) -> [DashboardWidgetFamily] {
        var updatedWidgets = widgets
        updatedWidgets[index] = family
        return updatedWidgets
    }

    func retryDashboardConfigurationSave() {
        guard let pendingConfigurationRetry else { return }
        if forecastConfigurationStore.saveConfiguration(pendingConfigurationRetry) {
            applyConfiguration(pendingConfigurationRetry)
            self.pendingConfigurationRetry = nil
            dashboardConfigurationErrorMessage = nil
        }
    }

    func dismissDashboardConfigurationError() {
        pendingConfigurationRetry = nil
        dashboardConfigurationErrorMessage = nil
    }

    private var currentConfiguration: DashboardForecastConfiguration {
        DashboardForecastConfiguration(
            visiblePeriods: visibleForecastPeriods,
            priorityReviewPeriods: priorityReviewForecastPeriods,
            showsAvailablePriorityReviews: showsAvailablePriorityReviews,
            recentMistakesWidgetStyle: recentMistakesWidgetStyle,
            themesByPeriod: forecastThemesByPeriod,
            widgetOrder: widgetOrder,
            hiddenWidgetFamilies: hiddenWidgetFamilies,
            widgetGroups: widgetGroups
        )
    }

    private func updateConfiguration(
        _ update: (DashboardForecastConfiguration) -> DashboardForecastConfiguration
    ) {
        let previousConfiguration = currentConfiguration
        let updatedConfiguration = update(previousConfiguration)
        guard updatedConfiguration != previousConfiguration else { return }

        if forecastConfigurationStore.saveConfiguration(updatedConfiguration) {
            applyConfiguration(updatedConfiguration)
            pendingConfigurationRetry = nil
            dashboardConfigurationErrorMessage = nil
        } else {
            applyConfiguration(previousConfiguration)
            pendingConfigurationRetry = updatedConfiguration
            dashboardConfigurationErrorMessage = "Dashboard changes couldn’t be saved. Try again."
        }
    }

    private func applyConfiguration(_ configuration: DashboardForecastConfiguration) {
        visibleForecastPeriods = configuration.visiblePeriods
        priorityReviewForecastPeriods = configuration.priorityReviewPeriods
        showsAvailablePriorityReviews = configuration.showsAvailablePriorityReviews
        recentMistakesWidgetStyle = configuration.recentMistakesWidgetStyle
        forecastThemesByPeriod = configuration.themesByPeriod
        widgetOrder = configuration.widgetOrder
        hiddenWidgetFamilies = configuration.hiddenWidgetFamilies
        widgetGroups = configuration.widgetGroups
    }

    private func fetch(retainingLoadedDashboardOnFailure: Bool) async {
        let reminderRevision = notificationScheduler?.captureStudyRevision() ?? 0
        do {
            let now = clock.currentDate()
            async let summaryRequest = repository.fetchDashboardSummary()
            async let assignmentsRequest = repository.fetchDashboardAssignments()
            async let progressRequest = repository.fetchDashboardProgress(now: now)
            async let allowanceRequest = lessonRepository?.fetchDailyLessonAllowance()
            let (summary, assignments, progressSnapshot, allowance) = try await (
                summaryRequest,
                assignmentsRequest,
                progressRequest,
                allowanceRequest
            )
            // A cancelled screen/account task must not publish late values or reconcile reminders.
            try Task.checkCancellation()
            let loadedForecast = DashboardForecast(summary: summary.data, now: now)
            let loadedAssignmentForecast = AssignmentReviewForecast(
                assignments: assignments,
                now: now,
                calendar: calendar
            )
            let loadedAvailablePriorityReviewsCount = makeAvailablePriorityReviewsCount(
                reviewBuckets: summary.data.reviews,
                assignments: assignments,
                now: now
            )
            // Capture the latest sheet intent after the requests finish so a
            // user dismissal or newer selection made during refresh wins.
            let selectedForecastDay = selectedForecastDayDetail?.day
            forecast = loadedForecast
            dailyLessonAllowance = allowance
            reviewAssignments = assignments
            next24HourForecastHours = makeNext24HourForecastHours(
                forecast: loadedForecast,
                reviewBuckets: summary.data.reviews,
                assignments: assignments,
                now: now
            )
            assignmentForecast = loadedAssignmentForecast
            availablePriorityReviewsCount = loadedAvailablePriorityReviewsCount
            if let selectedForecastDay {
                selectForecastDay(selectedForecastDay)
            } else {
                selectedForecastDayDetail = nil
            }
            progress = progressSnapshot
            state = .loaded

            if let notificationScheduler {
                let firstUpcomingReviews = loadedForecast.hourlyReviews.first {
                    $0.availableAt > now && $0.cumulativeCount > 0
                }
                await notificationScheduler.reconcile(
                    DashboardNotificationReconciliation(
                        availableLessonsCount: loadedForecast.availableLessonsCount,
                        nextReviewsAt: firstUpcomingReviews?.availableAt,
                        reviewCountAtNextAvailability: firstUpcomingReviews?.cumulativeCount ?? 0,
                        observedAt: now,
                        studyRevision: reminderRevision,
                        reviewAvailability: loadedForecast.hourlyReviews.filter { $0.availableAt > now }.map {
                            StudyReminderReviewAvailability(date: $0.availableAt, count: $0.cumulativeCount)
                        }
                    )
                )
            }
        } catch {
            if Task.isCancelled || error is CancellationError {
                refreshErrorMessage = nil
                state = forecast == nil ? .idle : .loaded
            } else if retainingLoadedDashboardOnFailure {
                refreshErrorMessage = error.localizedDescription
                state = .loaded
            } else {
                state = .failed(error.localizedDescription)
            }
        }
    }

    private func makeNext24HourForecastHours(
        forecast: DashboardForecast,
        reviewBuckets: [ReviewSummary],
        assignments: [AssignmentSnapshot],
        now: Date
    ) -> [DashboardForecastHour] {
        let horizon = now.addingTimeInterval(24 * 60 * 60)
        let apprenticeSubjectIDs = Set(assignments.compactMap { assignment -> Int? in
            guard !assignment.hidden,
                  assignment.startedAt != nil,
                  assignment.burnedAt == nil,
                  (1...4).contains(assignment.srsStage) else {
                return nil
            }
            return assignment.subjectID
        })
        let summarySubjectIDsByAvailability = reviewBuckets.reduce(into: [Date: Set<Int>]()) { buckets, review in
            guard review.availableAt > now, review.availableAt <= horizon else { return }
            buckets[review.availableAt, default: []].formUnion(review.subjectIDs)
        }

        return forecast.hourlyReviews.map { hour in
            let bucketSubjectIDs = summarySubjectIDsByAvailability[hour.availableAt, default: []]
            return DashboardForecastHour(
                availableAt: hour.availableAt,
                incomingCount: hour.incomingCount,
                apprenticeIncomingCount: bucketSubjectIDs.intersection(apprenticeSubjectIDs).count,
                cumulativeCount: hour.cumulativeCount
            )
        }
    }

    private func makeAvailablePriorityReviewsCount(
        reviewBuckets: [ReviewSummary],
        assignments: [AssignmentSnapshot],
        now: Date
    ) -> Int {
        let availableSubjectIDs = Set(
            reviewBuckets
                .filter { $0.availableAt <= now }
                .flatMap(\.subjectIDs)
        )
        let availableApprenticeSubjectIDs = Set(assignments.compactMap { assignment -> Int? in
            guard availableSubjectIDs.contains(assignment.subjectID),
                  !assignment.hidden,
                  assignment.startedAt != nil,
                  assignment.burnedAt == nil,
                  (1...4).contains(assignment.srsStage) else {
                return nil
            }
            return assignment.subjectID
        })
        return availableApprenticeSubjectIDs.count
    }

    var lessonsCount: Int {
        min(availableLessonsCount, dailyLessonAllowance ?? availableLessonsCount)
    }

    var availableLessonsCount: Int {
        forecast?.availableLessonsCount ?? 0
    }

    var lessonRecommendationGuidance: String? {
        guard state == .loaded, dailyLessonAllowance != nil else { return nil }
        return "\(lessonsCount) recommended today · \(availableLessonsCount) available in Advanced. An unfinished session resumes first."
    }

    var reviewsCount: Int {
        forecast?.availableReviewsCount ?? 0
    }

    var lessonsMetricPresentation: DashboardSessionMetricPresentation {
        sessionMetricPresentation(count: lessonsCount)
    }

    var reviewsMetricPresentation: DashboardSessionMetricPresentation {
        sessionMetricPresentation(count: reviewsCount)
    }

    var nextReviewsAt: Date? {
        forecast?.nextReviewsAt
    }

    private func sessionMetricPresentation(count: Int) -> DashboardSessionMetricPresentation {
        switch state {
        case .idle, .loading:
            DashboardSessionMetricPresentation(
                displayValue: "—",
                accessibilityValue: "Loading",
                isActionEnabled: false
            )
        case .loaded:
            DashboardSessionMetricPresentation(
                displayValue: "\(count)",
                accessibilityValue: "\(count) available",
                isActionEnabled: true
            )
        case .failed:
            DashboardSessionMetricPresentation(
                displayValue: "—",
                accessibilityValue: "Unavailable",
                isActionEnabled: false
            )
        }
    }

    var extraStudyModeCards: [DashboardExtraStudyModeCard] {
        guard case let .loaded(snapshot) = extraStudyState else { return [] }
        return ExtraStudyMode.allCases.map { mode in
            let count = snapshot.subjects(for: mode).count
            if mode == .recentMistakes, !recentMistakesCountIsCurrent {
                return DashboardExtraStudyModeCard(
                    mode: mode,
                    title: extraStudyTitle(for: mode),
                    count: nil,
                    countDescription: "Count unavailable until practice queues refresh"
                )
            }
            return DashboardExtraStudyModeCard(
                mode: mode,
                title: extraStudyTitle(for: mode),
                count: count,
                countDescription: extraStudyCountDescription(for: mode, count: count)
            )
        }
    }

    var recentMistakesCard: DashboardRecentMistakesCard? {
        guard case let .loaded(snapshot) = extraStudyState else { return nil }
        guard recentMistakesCountIsCurrent else {
            return DashboardRecentMistakesCard(
                count: nil,
                countDescription: "Count unavailable until practice queues refresh",
                guidance: "Recent Mistakes may have changed. Refresh practice counts to continue.",
                destination: .recentMistakes
            )
        }
        let count = snapshot.recentMistakes.count
        let guidance: String
        switch count {
        case 0:
            guidance = "No recent mistakes. Incorrect reviews from the past 24 hours will appear here."
        case 1:
            guidance = "1 item from an incorrect review in the past 24 hours"
        default:
            guidance = "\(count) items from incorrect reviews in the past 24 hours"
        }
        return DashboardRecentMistakesCard(
            count: count,
            countDescription: extraStudyCountDescription(for: .recentMistakes, count: count),
            guidance: guidance,
            destination: .recentMistakes
        )
    }

    var recentMistakesContentReplayRequest: LessonContentReplayRequest? {
        let subjects = recentMistakesSubjects
        guard !subjects.isEmpty else { return nil }

        return LessonContentReplayRequest(
            orderedSubjectIDs: subjects.map(\.id),
            subjects: subjects
        )
    }

    var recentMistakesSubjects: [SubjectSnapshot] {
        guard case let .loaded(snapshot) = extraStudyState,
              recentMistakesCountIsCurrent else {
            return []
        }

        var seenSubjectIDs: Set<Int> = []
        return snapshot.recentMistakes.filter { subject in
            seenSubjectIDs.insert(subject.id).inserted
        }
    }

    var nextReviewText: String {
        if reviewsCount > 0 {
            return "Reviews are ready now"
        }

        guard let nextReviewsAt else {
            return "No upcoming reviews"
        }

        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: nextReviewsAt, relativeTo: clock.currentDate())
    }

    func dayLabel(for day: Date) -> String {
        let now = clock.currentDate()
        if calendar.isDate(day, inSameDayAs: now) {
            return "Today"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(day, inSameDayAs: tomorrow) {
            return "Tomorrow"
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEE MMM d")
        return formatter.string(from: day)
    }

    func selectForecastDay(_ day: Date) {
        guard let selectedDay = assignmentForecast?.dailyReviews.first(where: {
            calendar.isDate($0.day, inSameDayAs: day)
        }) else {
            selectedForecastDayDetail = nil
            return
        }

        let now = clock.currentDate()
        let eligibleIncomingAssignments = reviewAssignments.filter { assignment in
            guard let availableAt = assignment.availableAt else { return false }
            return !assignment.hidden &&
                assignment.startedAt != nil &&
                assignment.burnedAt == nil &&
                (1...8).contains(assignment.srsStage) &&
                availableAt > now &&
                calendar.isDate(availableAt, inSameDayAs: selectedDay.day)
        }

        let groupedAssignments = Dictionary(grouping: eligibleIncomingAssignments) { assignment in
            calendar.dateInterval(of: .hour, for: assignment.availableAt ?? selectedDay.day)?.start
                ?? assignment.availableAt
                ?? selectedDay.day
        }
        var cumulativeCount = selectedDay.cumulativeCount - selectedDay.incomingCount
        let hours = groupedAssignments.keys.sorted().map { hour -> DashboardForecastHour in
            let assignments = groupedAssignments[hour] ?? []
            let incomingCount = assignments.count
            cumulativeCount += incomingCount
            return DashboardForecastHour(
                availableAt: hour,
                incomingCount: incomingCount,
                apprenticeIncomingCount: assignments.count { (1...4).contains($0.srsStage) },
                cumulativeCount: cumulativeCount
            )
        }

        selectedForecastDayDetail = DashboardForecastDayDetail(
            day: selectedDay.day,
            incomingCount: selectedDay.incomingCount,
            apprenticeIncomingCount: selectedDay.apprenticeIncomingCount,
            cumulativeCount: selectedDay.cumulativeCount,
            hours: hours
        )
    }

    func dismissForecastDayDetail() {
        selectedForecastDayDetail = nil
    }

    private func beginExtraStudyLoading() -> Int {
        extraStudyLoadGeneration += 1
        recentMistakesExpiryTask?.cancel()
        recentMistakesExpiryTask = nil
        recentMistakesCountIsCurrent = false
        extraStudyState = extraStudyRepository == nil ? .unavailable : .loading
        return extraStudyLoadGeneration
    }

    private func fetchExtraStudyAvailability(generation: Int) async {
        guard let extraStudyRepository else { return }
        do {
            let snapshot = try await extraStudyRepository.fetchExtraStudy(now: clock.currentDate())
            try Task.checkCancellation()
            guard generation == extraStudyLoadGeneration else { return }
            markRecentMistakesObserved(snapshot)
            extraStudyState = .loaded(snapshot)
        } catch {
            guard generation == extraStudyLoadGeneration else { return }
            if Task.isCancelled || error is CancellationError {
                extraStudyState = .unavailable
            } else {
                extraStudyState = .failed(error.localizedDescription)
            }
        }
    }

    private func extraStudyTitle(for mode: ExtraStudyMode) -> String {
        switch mode {
        case .recentLessons:
            "Recent Lessons"
        case .recentMistakes:
            "Recent Mistakes"
        case .burnedItems:
            "Burned Items"
        }
    }

    private static func makeSavedExtraStudySessionCard(
        from projection: ExtraStudySavedSessionProjection?
    ) -> DashboardExtraStudySavedSessionCard? {
        guard let projection else { return nil }
        let title: String
        switch projection.mode {
        case .recentLessons:
            title = "Recent Lessons"
        case .recentMistakes:
            title = "Recent Mistakes"
        case .burnedItems:
            title = "Burned Items"
        }
        return DashboardExtraStudySavedSessionCard(
            mode: projection.mode,
            title: title,
            progressText: projection.progressText,
            isCompleted: projection.isCompleted
        )
    }

    private func extraStudyCountDescription(for mode: ExtraStudyMode, count: Int) -> String {
        switch mode {
        case .recentMistakes:
            count == 1
                ? "1 item with a mistake in the last 24 hours"
                : "\(count) items with mistakes in the last 24 hours"
        case .recentLessons, .burnedItems:
            "\(count) \(count == 1 ? "item" : "items") available"
        }
    }

    private func markRecentMistakesObserved(_ snapshot: ExtraStudySnapshot) {
        recentMistakesExpiryTask?.cancel()
        recentMistakesExpiryTask = nil

        guard let deadline = snapshot.recentMistakesValidUntil else {
            recentMistakesCountIsCurrent = snapshot.recentMistakes.isEmpty
            return
        }
        guard clock.currentDate() < deadline else {
            recentMistakesCountIsCurrent = false
            return
        }

        recentMistakesCountIsCurrent = true
        let clock = self.clock
        recentMistakesExpiryTask = Task { @MainActor [weak self] in
            do {
                try await clock.sleep(until: deadline)
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            self.recentMistakesCountIsCurrent = false
        }
    }
}
