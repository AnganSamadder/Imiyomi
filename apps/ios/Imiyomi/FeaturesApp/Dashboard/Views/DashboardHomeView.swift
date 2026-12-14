import SwiftUI
import WaniKaniCore

struct DashboardHomeView: View {
    @Environment(\.isSampleAccount) private var isSampleAccount
    @StateObject private var viewModel: DashboardHomeViewModel
    @State private var isShowingDashboardCustomization = false
    @State private var recentMistakesFlashcardState = DashboardRecentMistakesFlashcardState()
    @State private var foregroundRefreshIntent = AppForegroundRefreshIntent()
    @State private var foregroundRefreshGeneration = 0
    @State private var isScreenVisible = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.appColorTheme) private var appColorTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let onNavigateToTab: (AppRoute) -> Void
    private let onNavigateToProgress: (ProgressDestination) -> Void
    private let onNavigateToExtraStudyMode: ((ExtraStudyMode) -> Void)?
    private let onPresentLessonContentReplay: ((LessonContentReplayRequest) -> Void)?
    private let onNavigateToSubject: ((SubjectSnapshot) -> Void)?
    private let onNavigateToCommunity: ((DashboardCommunityDestination) -> Void)?

    init(
        viewModel: DashboardHomeViewModel,
        onNavigateToTab: @escaping (AppRoute) -> Void = { _ in },
        onNavigateToProgress: @escaping (ProgressDestination) -> Void = { _ in },
        onNavigateToExtraStudyMode: ((ExtraStudyMode) -> Void)? = nil,
        onPresentLessonContentReplay: ((LessonContentReplayRequest) -> Void)? = nil,
        onNavigateToSubject: ((SubjectSnapshot) -> Void)? = nil,
        onNavigateToCommunity: ((DashboardCommunityDestination) -> Void)? = nil
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onNavigateToTab = onNavigateToTab
        self.onNavigateToProgress = onNavigateToProgress
        self.onNavigateToExtraStudyMode = onNavigateToExtraStudyMode
        self.onPresentLessonContentReplay = onPresentLessonContentReplay
        self.onNavigateToSubject = onNavigateToSubject
        self.onNavigateToCommunity = onNavigateToCommunity
    }

    private var palette: AppPalette {
        appColorTheme.palette(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        AppScreen(
            title: "Today",
            subtitle: "Lessons and reviews at a glance",
            headerAction: AppHeroHeader.Action(
                title: "Customize Today",
                systemImage: "slider.horizontal.3",
                accessibilityIdentifier: "dashboard-open-widget-customization",
                accessibilityHint: "Opens visibility, ordering, and restore-default controls",
                perform: { isShowingDashboardCustomization = true }
            ),
            headerSecondaryAction: AppHeroHeader.Action(
                title: "Search",
                systemImage: "magnifyingglass",
                accessibilityIdentifier: "today-tool-search",
                accessibilityHint: "Search subjects",
                perform: { onNavigateToTab(.search) }
            ),
            onRefresh: { await refreshDashboard() }
        ) {
            if let errorMessage = viewModel.dashboardConfigurationErrorMessage {
                dashboardConfigurationErrorCard(errorMessage)
            }

            ForEach(dashboardLayoutItems) { item in
                dashboardLayoutItem(item)
            }
        }
        // Keep the scroll viewport inside both safe-area edges. Otherwise SwiftUI extends it
        // under the status bar and the floating tabs, where forecast rows are still exposed to VoiceOver.
        .padding(.vertical, AppTheme.strokeWidth)
        .background(palette.screenBackground.ignoresSafeArea())
        .tint(palette.accent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        #if DEBUG
        .background(alignment: .topLeading) {
            if FixtureDashboardRenderedCheckpoint.isEnabled {
                FixtureDashboardRenderedCheckpoint(requested: viewModel.isRefreshing)
                    .frame(width: 2, height: 2)
            }
        }
        #endif
        .task(id: foregroundRefreshGeneration) {
            guard !Task.isCancelled else { return }
            // Opening the screen can satisfy a foreground intent left while it was hidden.
            _ = foregroundRefreshIntent.consumeIfReady(
                isActive: scenePhase == .active, isVisible: true, isFetching: viewModel.isFetching
            )
            await refreshDashboard()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { foregroundRefreshIntent.didEnterBackground() }
            requestPendingForegroundRefresh()
        }
        .onChange(of: viewModel.isFetching) { _, _ in
            requestPendingForegroundRefresh()
        }
        .onAppear {
            isScreenVisible = true
            viewModel.refreshSavedExtraStudySession()
        }
        .onDisappear { isScreenVisible = false }
        .sheet(item: forecastDayDetailBinding) { detail in
            ForecastDayDetailView(
                detail: detail,
                dayLabel: viewModel.dayLabel(for: detail.day),
                showPriorityReviews: viewModel.isPriorityReviewsVisible(.next5Days),
                theme: viewModel.forecastTheme(for: .next5Days),
                onDismiss: viewModel.dismissForecastDayDetail
            )
        }
        .sheet(isPresented: $isShowingDashboardCustomization) {
            DashboardCustomizationView(viewModel: viewModel)
        }
    }

    private func requestPendingForegroundRefresh() {
        if foregroundRefreshIntent.consumeIfReady(
            isActive: scenePhase == .active,
            isVisible: isScreenVisible,
            isFetching: viewModel.isFetching
        ) {
            foregroundRefreshGeneration += 1
        }
    }

    private func refreshDashboard() async {
        switch viewModel.state {
        case .idle, .loading, .failed:
            await viewModel.load()
        case .loaded:
            await viewModel.refresh()
        }
    }

    private var dashboardLayoutItems: [DashboardLayoutItem] {
        var items = viewModel.widgetGroups
            .filter { $0.widgets.isEmpty == false }
            .map(DashboardLayoutItem.group)
        if viewModel.shouldShowStandaloneLifecycleControls {
            items.insert(.standaloneLifecycle, at: min(1, items.endIndex))
        }
        return items
    }

    @ViewBuilder
    private func dashboardLayoutItem(_ item: DashboardLayoutItem) -> some View {
        switch item {
        case .group(let group):
            dashboardWidgetGroup(group)
        case .standaloneLifecycle:
            standaloneDashboardLifecycleCard
        }
    }

    private func dashboardWidgetGroup(_ group: DashboardWidgetGroup) -> some View {
        DashboardResponsiveGroupLayout(
            weights: group.layout.columnWeights,
            forcesSingleColumn: dynamicTypeSize.isAccessibilitySize
        ) {
            ForEach(group.widgets) { family in
                VStack(alignment: .leading, spacing: 12) {
                    dashboardWidget(family)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard-widget-group-\(group.id)")
    }

    private func dashboardConfigurationErrorCard(_ errorMessage: String) -> some View {
        AppCard {
            Label("Dashboard changes weren’t saved", systemImage: "exclamationmark.triangle.fill")
                .font(.headline.weight(.semibold))
                .foregroundStyle(.red)
            Text(errorMessage)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    dashboardConfigurationRetryButton
                    dashboardConfigurationDismissButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    dashboardConfigurationRetryButton
                    dashboardConfigurationDismissButton
                }
            }
        }
        .accessibilityIdentifier("dashboard-configuration-save-error")
    }

    private var dashboardConfigurationRetryButton: some View {
        Button("Try Again") {
            viewModel.retryDashboardConfigurationSave()
        }
        .appProminentButtonStyle()
        .accessibilityIdentifier("dashboard-configuration-save-retry")
    }

    private var dashboardConfigurationDismissButton: some View {
        Button("Dismiss") {
            viewModel.dismissDashboardConfigurationError()
        }
        .appSecondaryButtonStyle()
        .accessibilityIdentifier("dashboard-configuration-save-dismiss")
    }

    @ViewBuilder
    private func dashboardWidget(_ family: DashboardWidgetFamily) -> some View {
        switch family {
        case .sessionSummary:
            sessionSummaryWidget
        case .upcoming:
            upcomingWidget
        case .reviewForecast:
            reviewForecastWidget
        case .recentMistakes:
            AppSectionTitle(icon: family.systemImage, text: family.displayName)
            AppCard {
                recentMistakesContent
            }
        case .extraStudy:
            AppSectionTitle(icon: family.systemImage, text: family.displayName)
            AppCard {
                extraStudyContent
            }
        case .progress:
            if let progress = viewModel.progress {
                AppSectionTitle(icon: family.systemImage, text: family.displayName)
                levelProgressCard(progress)
                itemSpreadCard(progress.srsStageCounts)
                reviewsCompletedCard(progress)
            }
        case .itemLists:
            itemListsWidget
        case .community:
            communityWidget
        }
    }

    @ViewBuilder
    private var sessionSummaryWidget: some View {
        AppSectionTitle(icon: DashboardWidgetFamily.sessionSummary.systemImage, text: "Session Summary")
        HStack(spacing: 10) {
            Button {
                onNavigateToTab(.lessons)
            } label: {
                AppMetricTile(
                    label: "Today’s Lessons",
                    value: viewModel.lessonsMetricPresentation.displayValue,
                    tint: palette.accent
                )
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.lessonsMetricPresentation.isActionEnabled)
            .accessibilityLabel("Today’s Lessons")
            .accessibilityValue(viewModel.lessonsMetricPresentation.accessibilityValue)
            .accessibilityHint(
                viewModel.lessonsMetricPresentation.isActionEnabled
                    ? "Opens recommended lessons. An unfinished session resumes first. Advanced selection is available in Lessons."
                    : ""
            )

            Button {
                onNavigateToTab(.reviews)
            } label: {
                AppMetricTile(
                    label: "Reviews",
                    value: viewModel.reviewsMetricPresentation.displayValue,
                    tint: palette.accent
                )
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.reviewsMetricPresentation.isActionEnabled)
            .accessibilityLabel("Reviews")
            .accessibilityValue(viewModel.reviewsMetricPresentation.accessibilityValue)
            .accessibilityHint(
                viewModel.reviewsMetricPresentation.isActionEnabled
                    ? "Starts the available Reviews session"
                    : ""
            )
        }

        if let guidance = viewModel.lessonRecommendationGuidance {
            Text(guidance)
                .font(.footnote)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("dashboard-lesson-recommendation-guidance")
        }

        if viewModel.showsAvailablePriorityReviews {
            DashboardAvailablePriorityReviewsMetric(
                count: viewModel.availablePriorityReviewsCount,
                isLoading: viewModel.state == .idle
                    || viewModel.state == .loading
                    || viewModel.isRefreshing,
                hasError: isDashboardPriorityCountUnavailableAfterFailure
            )
        }
    }

    private var upcomingWidget: some View {
        AppCard {
            Text("Upcoming")
                .font(.headline.weight(.semibold))
            if viewModel.state == .loaded {
                Text(viewModel.nextReviewText)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            dashboardLifecycleControls
        }
    }

    private var standaloneDashboardLifecycleCard: some View {
        AppCard {
            Text("Dashboard Status")
                .font(.headline.weight(.semibold))
            dashboardLifecycleControls
        }
        .accessibilityIdentifier("dashboard-standalone-lifecycle")
    }

    @ViewBuilder
    private var dashboardLifecycleControls: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading summary...")
                .font(.subheadline)
                .accessibilityIdentifier("dashboard-loading")
        case .loaded:
            if viewModel.isRefreshing {
                ProgressView("Refreshing dashboard...")
                    .font(.subheadline)
                    .accessibilityIdentifier("dashboard-refreshing")
            }
            if let refreshErrorMessage = viewModel.refreshErrorMessage {
                Text(refreshErrorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("dashboard-refresh-error")
                Button("Try Again") { Task { await refreshDashboard() } }
                    .appSecondaryButtonStyle()
                    .disabled(viewModel.isRefreshing)
                    .accessibilityIdentifier("dashboard-refresh-retry")
            }
        case .failed(let message):
            Text(message)
                .font(.footnote)
                .foregroundStyle(.red)
                .accessibilityIdentifier("dashboard-error")
            AppPrimaryButton(title: "Retry") {
                Task { await viewModel.load() }
            }
            .accessibilityIdentifier("dashboard-retry")
        }
    }

    @ViewBuilder
    private var reviewForecastWidget: some View {
        AppCard {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    forecastConfigurationCopy
                    Spacer(minLength: 8)
                    forecastCustomizationMenu
                }
                VStack(alignment: .leading, spacing: 12) {
                    forecastConfigurationCopy
                    forecastCustomizationMenu
                }
            }
        }

        if viewModel.isForecastPeriodVisible(.next24Hours) {
            AppCard {
                forecastHeader(for: .next24Hours, title: "Next 24 Hours")

                if let forecast = viewModel.forecast {
                    if forecast.reviewWorkloadAtHorizon == 0 {
                        Text("No reviews due in the next 24 hours")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        if viewModel.isPriorityReviewsVisible(.next24Hours),
                           let assignmentForecast = viewModel.assignmentForecast {
                            Text(
                                "\(assignmentForecast.apprenticeAvailableNowCount) "
                                    + "Apprentice priority reviews available now"
                            )
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("dashboard-24-hour-apprentice-available")
                        }
                        forecastRows(forecast)
                    }
                }
            }
        }

        if viewModel.isForecastPeriodVisible(.next5Days) {
            AppCard {
                forecastHeader(for: .next5Days, title: "Next 5 Days")

                if let assignmentForecast = viewModel.assignmentForecast {
                    if viewModel.isPriorityReviewsVisible(.next5Days) {
                        Text(
                            "\(assignmentForecast.apprenticeAvailableNowCount) "
                                + "Apprentice priority reviews available now"
                        )
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("dashboard-apprentice-priority")
                    }

                    if assignmentForecast.dailyReviews.last?.cumulativeCount == 0 {
                        Text("No reviews scheduled in the next 5 days")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    } else {
                        fiveDayRows(
                            assignmentForecast,
                            showPriorityReviews: viewModel.isPriorityReviewsVisible(.next5Days)
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var itemListsWidget: some View {
        AppSectionTitle(icon: DashboardWidgetFamily.itemLists.systemImage, text: "Item Lists")
        AppCard {
            Text("Review recently changed and vulnerable items")
                .font(.headline.weight(.semibold))
            Text(
                "These read-only lists match the dashboard’s 30-day unlocked and burned windows "
                    + "plus Critical items below 75% correct."
            )
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            progressDestinationButton(
                title: "View recently unlocked",
                accessibilityIdentifier: "dashboard-open-recently-unlocked",
                destination: .recentlyUnlocked
            )
            progressDestinationButton(
                title: "View critical items",
                accessibilityIdentifier: "dashboard-open-critical-items",
                destination: .criticalItems
            )
            progressDestinationButton(
                title: "View recently burned",
                accessibilityIdentifier: "dashboard-open-recently-burned",
                destination: .recentlyBurned
            )
        }
    }

    @ViewBuilder
    private var communityWidget: some View {
        AppSectionTitle(icon: DashboardWidgetFamily.community.systemImage, text: "Community Banner")
        AppCard {
            if isSampleAccount {
                Button {
                    onNavigateToTab(.community)
                } label: {
                    Label("Read a sample discussion", systemImage: "bubble.left.and.bubble.right.fill")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("dashboard-sample-community")
            } else {
                Text("Learn together in the WaniKani Community")
                    .font(.headline.weight(.semibold))
                Text("""
                    Read study journals and book club discussions here. To post or reply, use the official \
                    WaniKani forum.
                    """)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(DashboardCommunityDestination.allCases) { destination in
                    communityDestinationButton(destination)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Community Banner")
    }

    private func communityDestinationButton(_ destination: DashboardCommunityDestination) -> some View {
        let isAvailable = destination.requiresNativeCategoryResolution == false
            || onNavigateToCommunity != nil

        return Button {
            if let onNavigateToCommunity {
                onNavigateToCommunity(destination)
            } else {
                onNavigateToTab(.community)
            }
        } label: {
            HStack(spacing: 10) {
                Label(destination.displayName, systemImage: communityDestinationImage(destination))
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .appSecondaryButtonStyle()
        .tint(palette.accent)
        .disabled(isAvailable == false)
        .accessibilityLabel(destination.displayName)
        .accessibilityHint(communityDestinationHint(destination, isAvailable: isAvailable))
        .accessibilityIdentifier("dashboard-open-community-\(destination.rawValue)")
    }

    private func communityDestinationImage(_ destination: DashboardCommunityDestination) -> String {
        switch destination {
        case .forums: "person.3.fill"
        case .studyJournals: "book.pages.fill"
        case .bookClubs: "books.vertical.fill"
        }
    }

    private func communityDestinationHint(
        _ destination: DashboardCommunityDestination,
        isAvailable: Bool
    ) -> String {
        guard isAvailable else {
            return "Native Community category routing is not connected in this build"
        }
        return destination.requiresNativeCategoryResolution
            ? "Opens this category in the native Community experience"
            : "Opens the native Community topic list"
    }

    private var forecastDayDetailBinding: Binding<DashboardForecastDayDetail?> {
        Binding(
            get: { viewModel.selectedForecastDayDetail },
            set: { detail in
                if detail == nil {
                    viewModel.dismissForecastDayDetail()
                }
            }
        )
    }

    private var isDashboardPriorityCountUnavailableAfterFailure: Bool {
        if case .failed = viewModel.state {
            return true
        }
        return viewModel.refreshErrorMessage != nil
    }

    private var forecastConfigurationCopy: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Review Forecast")
                .font(.headline.weight(.semibold))
            Text("Choose the forecast periods shown on Today.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var forecastCustomizationMenu: some View {
        Menu {
            Section("Next 24 Hours") {
                forecastPeriodToggle(
                    title: "Show Forecast",
                    period: .next24Hours,
                    accessibilityIdentifier: "dashboard-forecast-toggle-next-24-hours"
                )
                priorityReviewsToggle(
                    title: "Show Priority Reviews",
                    period: .next24Hours,
                    accessibilityIdentifier: "dashboard-priority-toggle-next-24-hours"
                )
            }
            Section("Next 5 Days") {
                forecastPeriodToggle(
                    title: "Show Forecast",
                    period: .next5Days,
                    accessibilityIdentifier: "dashboard-forecast-toggle-next-5-days"
                )
                priorityReviewsToggle(
                    title: "Show Priority Reviews",
                    period: .next5Days,
                    accessibilityIdentifier: "dashboard-priority-toggle-next-5-days"
                )
            }
        } label: {
            Label("Customize forecasts", systemImage: "slider.horizontal.3")
        }
        .appSecondaryButtonStyle()
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityIdentifier("dashboard-customize-forecasts")
    }

    private func forecastPeriodVisibilityBinding(_ period: DashboardForecastPeriod) -> Binding<Bool> {
        Binding(
            get: { viewModel.isForecastPeriodVisible(period) },
            set: { viewModel.setForecastPeriod(period, isVisible: $0) }
        )
    }

    private func priorityReviewsVisibilityBinding(_ period: DashboardForecastPeriod) -> Binding<Bool> {
        Binding(
            get: { viewModel.isPriorityReviewsVisible(period) },
            set: { viewModel.setPriorityReviews(period, isVisible: $0) }
        )
    }

    private func forecastPeriodToggle(
        title: String,
        period: DashboardForecastPeriod,
        accessibilityIdentifier: String
    ) -> some View {
        Toggle(title, isOn: forecastPeriodVisibilityBinding(period))
            .accessibilityIdentifier(accessibilityIdentifier)
    }

    private func priorityReviewsToggle(
        title: String,
        period: DashboardForecastPeriod,
        accessibilityIdentifier: String
    ) -> some View {
        Toggle(title, isOn: priorityReviewsVisibilityBinding(period))
            .accessibilityIdentifier(accessibilityIdentifier)
    }

    private func forecastHeader(
        for period: DashboardForecastPeriod,
        title: String
    ) -> some View {
        Text(title)
            .font(.headline.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(palette.decoration.legibleForeground)
            .background(palette.decoration)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityIdentifier("dashboard-forecast-theme-header-\(period.rawValue)")
    }

    @ViewBuilder
    private var recentMistakesContent: some View {
        switch viewModel.extraStudyState {
        case .unavailable:
            Text("Review mistakes are available in Extra Study after synchronization.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            dashboardRouteButton(
                title: "Open Extra Study",
                accessibilityIdentifier: "dashboard-open-recent-mistakes-fallback",
                route: .extraStudy
            )
        case .loading:
            ProgressView("Loading recent mistakes…")
                .font(.subheadline)
                .accessibilityIdentifier("dashboard-recent-mistakes-loading")
        case let .failed(message):
            Label("Couldn’t load Recent Mistakes", systemImage: "exclamationmark.triangle.fill")
                .font(.headline.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button("Try Again") {
                Task { await viewModel.retryExtraStudy() }
            }
            .appSecondaryButtonStyle()
            .accessibilityIdentifier("dashboard-recent-mistakes-retry")
        case .loaded:
            if let card = viewModel.recentMistakesCard {
                HStack(alignment: .firstTextBaseline) {
                    Text(card.guidance)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    if let count = card.count {
                        Text("\(count)")
                            .font(.title2.weight(.bold).monospacedDigit())
                            .foregroundStyle(count == 0 ? AppTheme.secondaryText(for: colorScheme) : palette.accent)
                            .accessibilityHidden(true)
                    }
                }

                if let count = card.count, count > 0 {
                    Text(card.launchBehavior.guidance)
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)

                    recentMistakesPresentation(subjects: viewModel.recentMistakesSubjects)

                    if viewModel.recentMistakesWidgetStyle != .flashcard
                        || !recentMistakesFlashcardState.isComplete {
                        extraStudyModeButton(
                            title: "Practice Recent Mistakes",
                            countDescription: card.countDescription,
                            mode: card.destination,
                            launchBehavior: card.launchBehavior,
                            accessibilityIdentifier: "dashboard-open-recent-mistakes"
                        )
                    }
                    if let request = viewModel.recentMistakesContentReplayRequest,
                       let onPresentLessonContentReplay {
                        Button("Redo Lessons") {
                            onPresentLessonContentReplay(request)
                        }
                        .appSecondaryButtonStyle()
                        .frame(minHeight: 44)
                        .accessibilityLabel("Redo lessons for Recent Mistakes")
                        .accessibilityHint(
                            "Replays lesson content for these items without changing lesson progress"
                        )
                        .accessibilityIdentifier("dashboard-redo-recent-mistakes-lessons")
                    }
                } else if card.count == nil {
                    Button("Refresh Practice Counts") {
                        Task { await viewModel.retryExtraStudy() }
                    }
                    .appSecondaryButtonStyle()
                    .accessibilityIdentifier("dashboard-recent-mistakes-refresh-expired")
                }
            }
        }
    }

    @ViewBuilder
    private func recentMistakesPresentation(subjects: [SubjectSnapshot]) -> some View {
        switch viewModel.recentMistakesWidgetStyle {
        case .itemList:
            DashboardRecentMistakesItemList(
                subjects: subjects,
                onOpenSubject: openRecentMistakeSubject
            )
        case .flashcard:
            DashboardRecentMistakesFlashcard(
                subjects: subjects,
                state: $recentMistakesFlashcardState,
                onOpenExtraStudy: { onNavigateToExtraStudyMode?(.recentMistakes) }
            )
        }
    }

    private func openRecentMistakeSubject(_ subject: SubjectSnapshot) {
        if let onNavigateToSubject {
            onNavigateToSubject(subject)
        } else {
            onNavigateToTab(.subjects)
        }
    }

    @ViewBuilder
    private var extraStudyContent: some View {
        Text("Optional practice outside regular Reviews")
            .font(.headline.weight(.semibold))
        Text("Practice recent lessons, recent mistakes, or burned items without changing SRS stages.")
            .font(.subheadline)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))

        if let savedSession = viewModel.savedExtraStudySession {
            Text("Saved session")
                .font(.subheadline.weight(.semibold))
            Text("Saved progress is separate from current mode availability.")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
            extraStudyModeButton(
                title: savedSession.actionTitle,
                countDescription: savedSession.progressText,
                mode: savedSession.mode,
                launchBehavior: savedSession.launchBehavior,
                accessibilityIdentifier: "dashboard-extra-study-saved-session"
            )
            Divider()
        }

        switch viewModel.extraStudyState {
        case .unavailable:
            dashboardRouteButton(
                title: "Open Extra Study",
                accessibilityIdentifier: "dashboard-open-extra-study",
                route: .extraStudy
            )
        case .loading:
            ProgressView("Loading practice modes…")
                .font(.subheadline)
                .accessibilityIdentifier("dashboard-extra-study-loading")
        case let .failed(message):
            Label("Couldn’t load Extra Study", systemImage: "exclamationmark.triangle.fill")
                .font(.headline.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button("Try Again") {
                Task { await viewModel.retryExtraStudy() }
            }
            .appSecondaryButtonStyle()
            .frame(minHeight: 44)
            .accessibilityHint("Reloads availability for all Extra Study modes")
            .accessibilityIdentifier("dashboard-extra-study-retry")
        case .loaded:
            Text(DashboardExtraStudyLaunchBehavior.requestsModeOrResumesUnfinishedSession.guidance)
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(viewModel.extraStudyModeCards) { card in
                extraStudyModeButton(
                    title: card.title,
                    countDescription: card.countDescription,
                    mode: card.mode,
                    launchBehavior: card.launchBehavior,
                    isAvailable: card.count.map { $0 > 0 } ?? false,
                    accessibilityIdentifier: "dashboard-extra-study-\(card.mode.rawValue)"
                )
                .disabled(card.count.map { $0 == 0 } ?? true)
            }
            if viewModel.extraStudyModeCards.contains(where: {
                $0.mode == .recentMistakes && $0.count == nil
            }) {
                Button("Refresh Practice Counts") {
                    Task { await viewModel.retryExtraStudy() }
                }
                .appSecondaryButtonStyle()
                .accessibilityIdentifier("dashboard-extra-study-refresh-expired")
            }
        }
    }

    @ViewBuilder
    private func levelProgressCard(_ progress: DashboardProgressSnapshot) -> some View {
        AppCard {
            HStack(alignment: .firstTextBaseline) {
                Text("Level Progress")
                    .font(.headline.weight(.semibold))
                    .accessibilityIdentifier("dashboard-level-progress-title")
                Spacer()
                if let currentLevel = progress.currentLevel {
                    Text("Level \(currentLevel)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            }

            levelProgressRow(
                label: "Radicals",
                progress: progress.radicalProgress,
                tint: WKColor.radical,
                identifier: "dashboard-level-radicals"
            )
            levelProgressRow(
                label: "Kanji",
                progress: progress.kanjiProgress,
                tint: WKColor.kanji,
                identifier: "dashboard-level-kanji"
            )
            levelProgressRow(
                label: "Vocabulary",
                progress: progress.vocabularyProgress,
                tint: WKColor.vocabulary,
                identifier: "dashboard-level-vocabulary"
            )

            let requiredKanji = Int(ceil(Double(progress.kanjiProgress.total) * 0.9))
            if requiredKanji > 0 {
                Label(
                    "\(min(progress.kanjiProgress.passed, requiredKanji)) of \(requiredKanji) kanji needed for level up",
                    systemImage: "arrow.up.circle.fill"
                )
                .font(.footnote.weight(.semibold))
                .foregroundStyle(WKColor.success)
                .accessibilityIdentifier("dashboard-level-up-progress")
            } else if progress.radicalProgress.total == 0 && progress.vocabularyProgress.total == 0 {
                Text("Current-level subjects will appear after synchronization")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            } else {
                Text("No kanji in the current-level data")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }

            progressDestinationButton(
                title: "View level details",
                accessibilityIdentifier: "dashboard-open-level-progress",
                destination: .levelProgress
            )
        }
    }

    @ViewBuilder
    private func levelProgressRow(
        label: String,
        progress: DashboardItemProgress,
        tint: Color,
        identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text("\(progress.passed) of \(progress.total) passed")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            ProgressView(
                value: Double(progress.passed),
                total: Double(max(progress.total, 1))
            )
            .tint(tint)
        }
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func itemSpreadCard(_ counts: SRSStageCounts) -> some View {
        AppCard {
            Text("Item Spread")
                .font(.headline.weight(.semibold))
                .accessibilityIdentifier("dashboard-item-spread-title")
            Text("Items by SRS category")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                srsStageTile(label: "Apprentice", value: counts.apprentice, tint: WKColor.radical)
                srsStageTile(label: "Guru", value: counts.guru, tint: WKColor.kanji)
                srsStageTile(label: "Master", value: counts.master, tint: WKColor.vocabulary)
                srsStageTile(label: "Enlightened", value: counts.enlightened, tint: WKColor.warning)
                srsStageTile(label: "Burned", value: counts.burned, tint: WKColor.success)
            }

            progressDestinationButton(
                title: "View item spread details",
                accessibilityIdentifier: "dashboard-open-item-spread",
                destination: .itemSpread
            )
        }
    }

    @ViewBuilder
    private func srsStageTile(label: String, value: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(value)")
                .font(.title3.weight(.bold))
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.09))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func reviewsCompletedCard(_ progress: DashboardProgressSnapshot) -> some View {
        AppCard {
            Text("Reviews Completed")
                .font(.headline.weight(.semibold))
                .accessibilityIdentifier("dashboard-reviews-completed-title")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    completedReviewMetric(label: "Today", value: progress.reviewsCompletedToday)
                    completedReviewMetric(label: "Yesterday", value: progress.reviewsCompletedPreviousDay)
                }
                VStack(spacing: 10) {
                    completedReviewMetric(label: "Today", value: progress.reviewsCompletedToday)
                    completedReviewMetric(label: "Yesterday", value: progress.reviewsCompletedPreviousDay)
                }
            }

            let difference = progress.reviewsCompletedToday - progress.reviewsCompletedPreviousDay
            Text(reviewComparisonText(difference: difference))
                .font(.footnote.weight(.medium))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityIdentifier("dashboard-reviews-comparison")

            progressDestinationButton(
                title: "View review activity",
                accessibilityIdentifier: "dashboard-open-review-activity",
                destination: .reviewActivity
            )
        }
    }

    private func progressDestinationButton(
        title: String,
        accessibilityIdentifier: String,
        destination: ProgressDestination
    ) -> some View {
        Button {
            onNavigateToProgress(destination)
        } label: {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right")
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .appSecondaryButtonStyle()
        .tint(palette.accent)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private func dashboardRouteButton(
        title: String,
        accessibilityIdentifier: String,
        route: AppRoute
    ) -> some View {
        Button {
            onNavigateToTab(route)
        } label: {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right")
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .appSecondaryButtonStyle()
        .tint(palette.accent)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private func extraStudyModeButton(
        title: String,
        countDescription: String,
        mode: ExtraStudyMode,
        launchBehavior: DashboardExtraStudyLaunchBehavior,
        isAvailable: Bool = true,
        accessibilityIdentifier: String
    ) -> some View {
        Button {
            if let onNavigateToExtraStudyMode {
                onNavigateToExtraStudyMode(mode)
            } else {
                onNavigateToTab(.extraStudy)
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Text(countDescription)
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .appSecondaryButtonStyle()
        .tint(palette.accent)
        .accessibilityLabel("\(title), \(countDescription)")
        .accessibilityHint(
            isAvailable
                ? launchBehavior.accessibilityHint
                : "This Extra Study mode is currently unavailable."
        )
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    @ViewBuilder
    private func completedReviewMetric(label: String, value: Int) -> some View {
        AppMetricTile(label: label, value: "\(value)", tint: palette.accent)
    }

    private func reviewComparisonText(difference: Int) -> String {
        if difference == 0 {
            return "Matching yesterday’s pace"
        }
        if difference > 0 {
            return "\(difference) more than yesterday"
        }
        return "\(-difference) fewer than yesterday"
    }

    @ViewBuilder
    private func forecastRows(_ forecast: DashboardForecast) -> some View {
        let barScale = DashboardForecastBarScale(
            buckets: viewModel.next24HourForecastHours
        )

        Text("\(forecast.availableReviewsCount) available now")
            .font(.subheadline.weight(.semibold))

        ForEach(Array(viewModel.next24HourForecastHours.enumerated()), id: \.element.availableAt) { index, hour in
            VStack(alignment: .leading, spacing: 2) {
                Text(
                    "\(hour.availableAt.formatted(date: .omitted, time: .shortened)) · "
                        + "\(hour.incomingCount) new · \(hour.cumulativeCount) total"
                )
                .font(.subheadline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)

                if viewModel.isPriorityReviewsVisible(.next24Hours) {
                    Text("\(hour.apprenticeIncomingCount) Apprentice priority")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }

                ProgressView(
                    value: barScale.fraction(for: hour),
                    total: 1
                )
                    .tint(palette.accent)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                forecastHourAccessibilityLabel(
                    hour,
                    showPriorityReviews: viewModel.isPriorityReviewsVisible(.next24Hours)
                )
            )
            .accessibilityIdentifier("dashboard-forecast-hour-\(index)")
        }

        Divider()
        Text("\(forecast.reviewWorkloadAtHorizon) reviews by the end of the next 24 hours")
            .font(.subheadline.weight(.semibold))
            .accessibilityIdentifier("dashboard-24-hour-workload")
    }

    private func forecastHourAccessibilityLabel(
        _ hour: DashboardForecastHour,
        showPriorityReviews: Bool
    ) -> String {
        var parts = [
            hour.availableAt.formatted(date: .omitted, time: .shortened),
            "\(hour.incomingCount) new reviews"
        ]
        if showPriorityReviews {
            parts.append("\(hour.apprenticeIncomingCount) Apprentice priority")
        }
        parts.append("\(hour.cumulativeCount) total")
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private func fiveDayRows(
        _ forecast: AssignmentReviewForecast,
        showPriorityReviews: Bool
    ) -> some View {
        let barScale = DashboardForecastBarScale(
            buckets: forecast.dailyReviews
        )

        ForEach(Array(forecast.dailyReviews.enumerated()), id: \.element.id) { index, day in
            Divider()
            Button {
                viewModel.selectForecastDay(day.day)
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(viewModel.dayLabel(for: day.day))
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(day.incomingCount) new · \(day.cumulativeCount) total")
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                        if showPriorityReviews {
                            Text("\(day.apprenticeIncomingCount) Apprentice priority")
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ProgressView(
                            value: barScale.fraction(for: day),
                            total: 1
                        )
                            .tint(palette.accent)
                            .accessibilityHidden(true)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(fiveDayAccessibilityLabel(day, showPriorityReviews: showPriorityReviews))
            .accessibilityHint("Opens this day’s hourly review forecast")
            .accessibilityIdentifier("dashboard-five-day-\(index)")
        }
    }

    private func fiveDayAccessibilityLabel(
        _ day: DailyReviewForecast,
        showPriorityReviews: Bool
    ) -> String {
        var parts = [
            viewModel.dayLabel(for: day.day),
            "\(day.incomingCount) new reviews"
        ]
        if showPriorityReviews {
            parts.append("\(day.apprenticeIncomingCount) Apprentice priority")
        }
        parts.append("\(day.cumulativeCount) total")
        return parts.joined(separator: ", ")
    }
}

private struct DashboardRecentMistakesItemList: View {
    let subjects: [SubjectSnapshot]
    let onOpenSubject: (SubjectSnapshot) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var tileSize: CGFloat = 52

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Item List")
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Mistakes from the last 24 hours")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)

            // Measure the start of the list with its heading when the text size changes.
            if let first = subjects.first {
                subjectRow(first)
            }
            if subjects.count > 1 {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(subjects.dropFirst()) { subject in
                        subjectRow(subject)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard-recent-mistakes-item-list")
    }

    private var subjectLayout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        } else {
            AnyLayout(HStackLayout(spacing: 12))
        }
    }

    private func subjectRow(_ subject: SubjectSnapshot) -> some View {
        Button {
            onOpenSubject(subject)
        } label: {
            HStack(spacing: 12) {
                subjectLayout {
                    SubjectGlyphView(subject: subject, font: .title2.bold(), foregroundColor: WKColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: tileSize, maxWidth: dynamicTypeSize.isAccessibilitySize ? nil : tileSize,
                               minHeight: tileSize)
                        .background(WKColor.forSubjectType(subject.object))
                        .compositingGroup()
                        .clipShape(.rect(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(subjectTypeLabel(for: subject))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        Text(japanese: subject.primaryMeaning ?? subject.slug)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                        if let reading = subject.primaryReading {
                            Text(japanese: reading)
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .accessibilityLabel(accessibilityLabel(for: subject))
        .accessibilityHint("Opens this subject")
        .accessibilityIdentifier("dashboard-recent-mistake-item-\(subject.id)")
        .buttonStyle(.plain)
        .frame(minHeight: 44)
    }

    private func subjectTypeLabel(for subject: SubjectSnapshot) -> String {
        switch subject.object {
        case "radical": "Radical"
        case "kanji": "Kanji"
        case "vocabulary": "Vocabulary"
        case "kana_vocabulary": "Kana Vocabulary"
        default: "Subject"
        }
    }

    private func accessibilityLabel(for subject: SubjectSnapshot) -> String {
        let name = subject.characters ?? subject.slug
        let meaning = subject.primaryMeaning ?? subject.slug
        let reading = subject.primaryReading.map { ", reading \($0)" } ?? ""
        return "\(name), \(subjectTypeLabel(for: subject)), meaning \(meaning)\(reading)"
    }
}

private struct DashboardRecentMistakesFlashcard: View {
    let subjects: [SubjectSnapshot]
    @Binding var state: DashboardRecentMistakesFlashcardState
    let onOpenExtraStudy: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.appColorTheme) private var appColorTheme

    private var palette: AppPalette {
        appColorTheme.palette(for: colorScheme, contrast: colorSchemeContrast)
    }

    private var subjectIDs: [Int] {
        subjects.map(\.id)
    }

    private var currentSubject: SubjectSnapshot? {
        guard let currentSubjectID = state.currentSubjectID else { return nil }
        return subjects.first { $0.id == currentSubjectID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Flashcard")
                .font(.headline.weight(.semibold))

            if state.isComplete {
                completionContent
            } else if let currentSubject {
                flashcard(for: currentSubject)
                navigationControls
            }
        }
        .onAppear {
            state.reconcile(subjectIDs: subjectIDs)
        }
        .onChange(of: subjectIDs) { _, updatedSubjectIDs in
            state.reconcile(subjectIDs: updatedSubjectIDs)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard-recent-mistakes-flashcard")
    }

    private func flashcard(for subject: SubjectSnapshot) -> some View {
        Button {
            state.revealOrAdvance()
        } label: {
            VStack(spacing: 14) {
                Text("Card \(state.currentIndex + 1) of \(subjects.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))

                SubjectGlyphView(subject: subject, font: .system(size: 64, weight: .bold))
                    .foregroundStyle(WKColor.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 112)
                    .background(WKColor.forSubjectType(subject.object))
                    .compositingGroup()
                    .clipShape(.rect(cornerRadius: 12))

                if state.isAnswerRevealed {
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("Meaning") { Text(japanese: subject.primaryMeaning ?? subject.slug) }
                        if let reading = subject.primaryReading {
                            LabeledContent("Reading") { Text(japanese: reading) }
                        }
                    }
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Label("Meaning and reading hidden", systemImage: "eye.slash.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .background(.thinMaterial, in: .rect(cornerRadius: 10))
                }

                Text(state.isAnswerRevealed ? "Next Mistake" : "Reveal Answer")
                    .font(.headline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(palette.accent.legibleForeground)
                    .background(palette.accent, in: .rect(cornerRadius: 10))
            }
            .padding(12)
            .background(palette.cardBackground, in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(palette.cardBorder, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(flashcardAccessibilityLabel(for: subject))
        .accessibilityValue(state.isAnswerRevealed ? "Answer shown" : "Answer hidden")
        .accessibilityHint(state.isAnswerRevealed ? "Advances to the next mistake" : "Reveals the answer")
        .accessibilityIdentifier("dashboard-recent-mistakes-flashcard-card")
    }

    private var navigationControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                previousButton
                nextButton
            }
            VStack(alignment: .leading, spacing: 8) {
                previousButton
                nextButton
            }
        }
    }

    private var previousButton: some View {
        Button {
            state.goPrevious()
        } label: {
            Label("Previous", systemImage: "chevron.backward")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .appSecondaryButtonStyle()
        .disabled(!state.canGoPrevious)
        .accessibilityIdentifier("dashboard-recent-mistakes-flashcard-previous")
    }

    private var nextButton: some View {
        Button {
            state.goNextOrComplete()
        } label: {
            Label(state.canGoNext ? "Next" : "Finish", systemImage: "chevron.forward")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .appSecondaryButtonStyle()
        .accessibilityIdentifier("dashboard-recent-mistakes-flashcard-next")
    }

    private var completionContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("All flashcards reviewed", systemImage: "checkmark.circle.fill")
                .font(.headline.weight(.semibold))
                .accessibilityIdentifier("dashboard-recent-mistakes-flashcard-complete")
            Text("Restart the cards or practice these mistakes as an Extra Study quiz.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    restartButton
                    extraStudyButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    restartButton
                    extraStudyButton
                }
            }
        }
    }

    private var restartButton: some View {
        Button {
            state.restart()
        } label: {
            Label("Restart", systemImage: "arrow.counterclockwise")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .appSecondaryButtonStyle()
        .accessibilityIdentifier("dashboard-recent-mistakes-flashcard-restart")
    }

    private var extraStudyButton: some View {
        Button(action: onOpenExtraStudy) {
            Label("Extra Study", systemImage: "bolt.fill")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .appProminentButtonStyle()
        .accessibilityIdentifier("dashboard-recent-mistakes-flashcard-extra-study")
    }

    private func flashcardAccessibilityLabel(for subject: SubjectSnapshot) -> String {
        let position = "Card \(state.currentIndex + 1) of \(subjects.count)"
        let name = subject.characters ?? subject.slug
        let type = subjectTypeLabel(for: subject)
        guard state.isAnswerRevealed else {
            return "\(position), \(name), \(type)"
        }
        let meaning = subject.primaryMeaning ?? subject.slug
        let reading = subject.primaryReading.map { ", reading \($0)" } ?? ""
        return "\(position), \(name), \(type), meaning \(meaning)\(reading)"
    }

    private func subjectTypeLabel(for subject: SubjectSnapshot) -> String {
        switch subject.object {
        case "radical": "Radical"
        case "kanji": "Kanji"
        case "vocabulary": "Vocabulary"
        case "kana_vocabulary": "Kana Vocabulary"
        default: "Subject"
        }
    }
}

private struct DashboardResponsiveGroupLayout: Layout {
    let weights: [Double]
    let forcesSingleColumn: Bool
    private let spacing: CGFloat = 12

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        guard subviews.isEmpty == false else { return .zero }
        let proposedWidth = proposal.width ?? 0
        if forcesSingleColumn || proposedWidth < 620 || subviews.count == 1 {
            let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
            return CGSize(
                width: proposal.width ?? sizes.map(\.width).max() ?? 0,
                height: sizes.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, sizes.count - 1))
            )
        }

        let widths = columnWidths(totalWidth: proposedWidth, count: subviews.count)
        let sizes = zip(subviews, widths).map { subview, width in
            subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
        }
        return CGSize(width: proposedWidth, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard subviews.isEmpty == false else { return }
        if forcesSingleColumn || bounds.width < 620 || subviews.count == 1 {
            var y = bounds.minY
            for subview in subviews {
                let childProposal = ProposedViewSize(width: bounds.width, height: nil)
                subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: childProposal)
                y += subview.sizeThatFits(childProposal).height + spacing
            }
            return
        }

        let widths = columnWidths(totalWidth: bounds.width, count: subviews.count)
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: width, height: nil)
            )
            x += width + spacing
        }
    }

    private func columnWidths(totalWidth: CGFloat, count: Int) -> [CGFloat] {
        let resolvedWeights = Array(weights.prefix(count))
        let weightTotal = max(1, resolvedWeights.reduce(0, +))
        let contentWidth = max(0, totalWidth - spacing * CGFloat(max(0, count - 1)))
        return resolvedWeights.map { contentWidth * CGFloat($0 / weightTotal) }
    }
}

private enum DashboardLayoutItem: Identifiable {
    case group(DashboardWidgetGroup)
    case standaloneLifecycle

    var id: String {
        switch self {
        case .group(let group): "group-\(group.id)"
        case .standaloneLifecycle: "standalone-lifecycle"
        }
    }
}

private struct DashboardCustomizationView: View {
    @ObservedObject var viewModel: DashboardHomeViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.appColorTheme) private var appColorTheme
    @State private var isConfirmingRestore = false
    @State private var pendingGroupRemovalID: String?

    private var palette: AppPalette {
        appColorTheme.palette(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(
                        "Arrange Today with groups of one, two, or three widgets. "
                            + "On a narrow screen, groups collapse to one readable column."
                    )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Toggle(
                        "Show Priority Reviews count",
                        isOn: availablePriorityReviewsVisibilityBinding
                    )
                    .accessibilityHint(
                        "Adds a separate count for currently available Apprentice-stage Reviews; "
                            + "forecast arrivals are unchanged."
                    )
                    .accessibilityIdentifier("dashboard-available-priority-toggle")
                } header: {
                    Text("Reviews")
                } footer: {
                    Text(
                        "Shows the currently available Apprentice-stage subset beside Reviews. "
                            + "Forecast arrival options remain in Customize forecasts."
                    )
                }

                ForEach(Array(viewModel.widgetGroups.enumerated()), id: \.element.id) { index, group in
                    Section {
                        Picker("Layout", selection: layoutBinding(for: group)) {
                            ForEach(DashboardWidgetGroupLayout.allCases) { layout in
                                Text(layout.displayName)
                                    .tag(layout)
                                    .disabled(group.widgets.count > layout.capacity)
                            }
                        }
                        .accessibilityHint("Remove excess widgets before choosing a smaller layout")
                        .accessibilityIdentifier("dashboard-group-layout-\(group.id)")

                        ForEach(group.widgets) { family in
                            widgetRow(family)
                        }

                        if group.widgets.count < group.layout.capacity {
                            NavigationLink {
                                DashboardWidgetPickerView(
                                    viewModel: viewModel,
                                    groupID: group.id,
                                    style: .gallery
                                )
                            } label: {
                                Label("Widget Gallery", systemImage: "square.grid.2x2")
                            }
                            .accessibilityIdentifier("dashboard-widget-gallery-\(group.id)")

                            NavigationLink {
                                DashboardWidgetPickerView(
                                    viewModel: viewModel,
                                    groupID: group.id,
                                    style: .list
                                )
                            } label: {
                                Label("Widget List", systemImage: "list.bullet")
                            }
                            .accessibilityIdentifier("dashboard-widget-list-\(group.id)")
                        }

                        groupMovementControls(group, index: index)

                        Button("Add Group Above", systemImage: "rectangle.topthird.inset.filled") {
                            _ = viewModel.addWidgetGroup(relativeTo: group.id, placement: .above)
                        }
                        .accessibilityIdentifier("dashboard-group-add-above-\(group.id)")

                        Button("Add Group Below", systemImage: "rectangle.bottomthird.inset.filled") {
                            _ = viewModel.addWidgetGroup(relativeTo: group.id, placement: .below)
                        }
                        .accessibilityIdentifier("dashboard-group-add-below-\(group.id)")

                        Button("Remove Group", systemImage: "trash", role: .destructive) {
                            pendingGroupRemovalID = group.id
                        }
                        .disabled(viewModel.placedWidgetFamilies.count - group.widgets.count == 0)
                        .accessibilityHint("Removes every widget in this group after confirmation")
                        .accessibilityIdentifier("dashboard-group-remove-\(group.id)")
                    } header: {
                        Text("Group \(index + 1)")
                    } footer: {
                        if group.widgets.count > 1 {
                            Text(
                                "This group contains \(group.widgets.count) widgets. "
                                    + "Removing the group removes all of them."
                            )
                        } else if group.widgets.isEmpty {
                            Text("Blank group. Choose Gallery or Widget List to add a widget.")
                        } else {
                            Text("One widget in this group.")
                        }
                    }
                }

                if let errorMessage = viewModel.dashboardConfigurationErrorMessage {
                    Section("Save Error") {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("dashboard-widget-save-error")
                        Button("Try Again") {
                            viewModel.retryDashboardConfigurationSave()
                        }
                        .accessibilityIdentifier("dashboard-widget-save-retry")
                        Button("Dismiss Message") {
                            viewModel.dismissDashboardConfigurationError()
                        }
                    }
                }

                Section {
                    Button("Restore Default Order and Visibility", role: .destructive) {
                        isConfirmingRestore = true
                    }
                    .accessibilityHint("Requires confirmation before resetting Today sections")
                    .accessibilityIdentifier("dashboard-widget-restore-default")
                } footer: {
                    Text("Forecast periods and Priority Reviews choices are not changed.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.screenBackground)
            .toolbarBackground(palette.screenBackground, for: .navigationBar)
            .navigationTitle("Customize Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .confirmationDialog(
                "Restore the default Today layout?",
                isPresented: $isConfirmingRestore,
                titleVisibility: .visible
            ) {
                Button("Restore Defaults", role: .destructive) {
                    viewModel.restoreDefaultWidgetLayout()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("All Today widgets and groups will return to their standard layout.")
            }
            .confirmationDialog(
                "Remove this dashboard group?",
                isPresented: groupRemovalBinding,
                titleVisibility: .visible
            ) {
                Button("Remove Group and Its Widgets", role: .destructive) {
                    if let pendingGroupRemovalID {
                        _ = viewModel.removeWidgetGroup(pendingGroupRemovalID)
                    }
                    pendingGroupRemovalID = nil
                }
                Button("Cancel", role: .cancel) {
                    pendingGroupRemovalID = nil
                }
            } message: {
                Text("Removed widgets remain available in Gallery and Widget List.")
            }
        }
        .tint(palette.accent)
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("dashboard-widget-customization-sheet")
    }

    @ViewBuilder
    private func widgetRow(_ family: DashboardWidgetFamily) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(family.displayName, systemImage: family.systemImage)

            if family == .recentMistakes {
                Picker(
                    "Presentation",
                    selection: recentMistakesWidgetStyleBinding
                ) {
                    ForEach(DashboardRecentMistakesWidgetStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .accessibilityHint("Changes how Recent Mistakes appear on Today")
                .accessibilityIdentifier("dashboard-recent-mistakes-presentation")
            }

            Button("Remove Widget", systemImage: "minus.circle", role: .destructive) {
                viewModel.removeWidget(family)
            }
            .disabled(viewModel.canHideWidget(family) == false)
            .accessibilityHint(widgetRemovalHint(family))
            .accessibilityIdentifier("dashboard-widget-remove-\(family.rawValue)")

            if widgetDestinationGroups(for: family).isEmpty == false {
                Menu {
                    ForEach(widgetDestinationGroups(for: family)) { destination in
                        Button("Group \(destination.number)") {
                            _ = viewModel.moveWidget(
                                family,
                                toGroupID: destination.group.id,
                                position: destination.group.widgets.endIndex
                            )
                        }
                    }
                } label: {
                    Label("Move to Group", systemImage: "rectangle.2.swap")
                }
                .accessibilityHint("Moves this widget without requiring a drag gesture")
                .accessibilityIdentifier("dashboard-widget-move-group-\(family.rawValue)")
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    moveButton(family, direction: .earlier, title: "Earlier", systemImage: "arrow.up")
                    moveButton(family, direction: .later, title: "Later", systemImage: "arrow.down")
                }
                VStack(alignment: .leading, spacing: 8) {
                    moveButton(family, direction: .earlier, title: "Move Earlier", systemImage: "arrow.up")
                    moveButton(family, direction: .later, title: "Move Later", systemImage: "arrow.down")
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func layoutBinding(for group: DashboardWidgetGroup) -> Binding<DashboardWidgetGroupLayout> {
        Binding(
            get: { viewModel.widgetGroup(id: group.id)?.layout ?? group.layout },
            set: { _ = viewModel.setWidgetGroupLayout($0, groupID: group.id) }
        )
    }

    private var availablePriorityReviewsVisibilityBinding: Binding<Bool> {
        Binding(
            get: { viewModel.showsAvailablePriorityReviews },
            set: { viewModel.setAvailablePriorityReviewsVisible($0) }
        )
    }

    private var recentMistakesWidgetStyleBinding: Binding<DashboardRecentMistakesWidgetStyle> {
        Binding(
            get: { viewModel.recentMistakesWidgetStyle },
            set: { viewModel.setRecentMistakesWidgetStyle($0) }
        )
    }

    private var groupRemovalBinding: Binding<Bool> {
        Binding(
            get: { pendingGroupRemovalID != nil },
            set: { isPresented in
                if isPresented == false {
                    pendingGroupRemovalID = nil
                }
            }
        )
    }

    private func widgetRemovalHint(_ family: DashboardWidgetFamily) -> String {
        if viewModel.canHideWidget(family) == false {
            return "At least one Today widget must remain"
        }
        return "Removes only this widget; it remains available to add again"
    }

    private func widgetDestinationGroups(
        for family: DashboardWidgetFamily
    ) -> [DashboardWidgetGroupDestination] {
        guard let sourceGroupID = viewModel.widgetGroups.first(where: { $0.widgets.contains(family) })?.id else {
            return []
        }
        return viewModel.widgetGroups.enumerated().compactMap { index, group in
            guard group.id != sourceGroupID, group.widgets.count < group.layout.capacity else { return nil }
            return DashboardWidgetGroupDestination(number: index + 1, group: group)
        }
    }

    @ViewBuilder
    private func groupMovementControls(_ group: DashboardWidgetGroup, index: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                groupMoveButton(
                    group,
                    direction: .earlier,
                    title: "Group Earlier",
                    isDisabled: index == 0,
                    usesIntrinsicLabelWidth: true
                )
                groupMoveButton(
                    group,
                    direction: .later,
                    title: "Group Later",
                    isDisabled: index == viewModel.widgetGroups.index(before: viewModel.widgetGroups.endIndex),
                    usesIntrinsicLabelWidth: true
                )
            }
            // Measure the row using the full intrinsic width of both labels.
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) {
                groupMoveButton(group, direction: .earlier, title: "Move Group Earlier", isDisabled: index == 0)
                groupMoveButton(
                    group,
                    direction: .later,
                    title: "Move Group Later",
                    isDisabled: index == viewModel.widgetGroups.index(before: viewModel.widgetGroups.endIndex)
                )
            }
        }
    }

    private func groupMoveButton(
        _ group: DashboardWidgetGroup,
        direction: DashboardWidgetMoveDirection,
        title: String,
        isDisabled: Bool,
        usesIntrinsicLabelWidth: Bool = false
    ) -> some View {
        Button {
            viewModel.moveWidgetGroup(group.id, direction: direction)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: direction == .earlier ? "arrow.up" : "arrow.down")
                    .accessibilityHidden(true)
                Text(title)
                    .fixedSize(horizontal: usesIntrinsicLabelWidth, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .appSecondaryButtonStyle()
        .disabled(isDisabled)
        .accessibilityLabel(title)
        .accessibilityIdentifier(
            "dashboard-group-move-\(direction == .earlier ? "earlier" : "later")-\(group.id)"
        )
    }

    private func moveButton(
        _ family: DashboardWidgetFamily,
        direction: DashboardWidgetMoveDirection,
        title: String,
        systemImage: String
    ) -> some View {
        Button {
            viewModel.moveWidget(family, direction: direction)
        } label: {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .appSecondaryButtonStyle()
        .disabled(isMoveUnavailable(family, direction: direction))
        .accessibilityLabel("Move \(family.displayName) \(direction == .earlier ? "earlier" : "later")")
        .accessibilityIdentifier(
            "dashboard-widget-move-\(direction == .earlier ? "earlier" : "later")-\(family.rawValue)"
        )
    }

    private func isMoveUnavailable(
        _ family: DashboardWidgetFamily,
        direction: DashboardWidgetMoveDirection
    ) -> Bool {
        guard let index = viewModel.placedWidgetFamilies.firstIndex(of: family) else { return true }
        switch direction {
        case .earlier:
            return index == viewModel.placedWidgetFamilies.startIndex
        case .later:
            return index == viewModel.placedWidgetFamilies.index(before: viewModel.placedWidgetFamilies.endIndex)
        }
    }
}

private struct DashboardWidgetGroupDestination: Identifiable {
    let number: Int
    let group: DashboardWidgetGroup

    var id: String { group.id }
}

private enum DashboardWidgetPickerStyle: Equatable {
    case gallery
    case list
}

private struct DashboardWidgetPickerView: View {
    @ObservedObject var viewModel: DashboardHomeViewModel
    let groupID: String
    let style: DashboardWidgetPickerStyle
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.appColorTheme) private var appColorTheme

    private var palette: AppPalette {
        appColorTheme.palette(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        Group {
            if viewModel.availableWidgetFamilies.isEmpty {
                ContentUnavailableView(
                    "All Widgets Added",
                    systemImage: "checkmark.circle",
                    description: Text("Remove a widget from another group to make it available here.")
                )
            } else if style == .gallery {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: 12) {
                        ForEach(viewModel.availableWidgetFamilies) { family in
                            Button {
                                add(family)
                            } label: {
                                VStack(spacing: 10) {
                                    Image(systemName: family.systemImage)
                                        .font(.title2)
                                    Text(family.displayName)
                                        .font(.headline)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity, minHeight: 120)
                            }
                            .appSecondaryButtonStyle()
                            .accessibilityIdentifier("dashboard-gallery-add-\(family.rawValue)")
                        }
                    }
                    .padding()
                }
            } else {
                List(viewModel.availableWidgetFamilies) { family in
                    Button {
                        add(family)
                    } label: {
                        Label(family.displayName, systemImage: family.systemImage)
                    }
                    .accessibilityIdentifier("dashboard-list-add-\(family.rawValue)")
                }
            }
        }
        .tint(palette.accent)
        .scrollContentBackground(.hidden)
        .background(palette.screenBackground)
        .toolbarBackground(palette.screenBackground, for: .navigationBar)
        .navigationTitle(style == .gallery ? "Widget Gallery" : "Widget List")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func add(_ family: DashboardWidgetFamily) {
        if viewModel.addWidget(family, toGroupID: groupID) {
            dismiss()
        }
    }
}

private struct DashboardAvailablePriorityReviewsMetric: View {
    let count: Int?
    let isLoading: Bool
    let hasError: Bool

    @Environment(\.colorScheme) private var colorScheme

    private var displayValue: String {
        count.map { String($0) } ?? "—"
    }

    private var statusText: String {
        if count != nil {
            return "Currently available Apprentice-stage reviews"
        }
        if isLoading {
            return "Updating the currently available Apprentice-stage count…"
        }
        if hasError {
            return "Count unavailable until the dashboard refresh succeeds."
        }
        return "Currently available Apprentice-stage count unavailable"
    }

    private var accessibilityValue: String {
        if let count {
            let reviewWord = count == 1 ? "review" : "reviews"
            return "\(count) currently available Apprentice-stage \(reviewWord)"
        }
        if isLoading {
            return "Updating"
        }
        return "Unavailable"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AppMetricTile(label: "Priority Reviews", value: displayValue, tint: WKColor.warning)
            Text(statusText)
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Priority Reviews")
        .accessibilityValue(accessibilityValue)
        .accessibilityHint("This is the Apprentice-stage subset of all currently available Reviews.")
        .accessibilityIdentifier("dashboard-available-priority-reviews")
    }
}
