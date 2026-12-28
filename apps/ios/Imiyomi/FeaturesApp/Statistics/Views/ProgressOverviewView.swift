import Combine
import SwiftUI
import UIKit
import WaniKaniCore

private struct ProgressRecoveryAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private struct ProgressRecoveryViewport: Equatable {
    let observationID: UUID
    let size: CGSize
    let isRecoveryVisible: Bool

    init?(observationID: UUID, size: CGSize, recovery: CGRect) {
        guard size.width > 0, size.height > 0, recovery.width > 0, recovery.height > 0 else {
            return nil
        }
        self.observationID = observationID
        self.size = size
        let visible = CGRect(origin: .zero, size: size).intersection(recovery)
        // A control-height of recovery content counts as context, not a clipped edge sliver.
        isRecoveryVisible = visible.width > 0 && visible.height >= min(44, recovery.height)
    }
}

private struct ProgressRecoveryViewportKey: PreferenceKey {
    static var defaultValue: ProgressRecoveryViewport? { nil }

    static func reduce(value: inout ProgressRecoveryViewport?, nextValue: () -> ProgressRecoveryViewport?) {
        value = nextValue() ?? value
    }
}

struct ProgressOverviewView: View {
    @StateObject private var viewModel: ProgressOverviewViewModel
    @Environment(\.appColorTheme) private var appColorTheme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ScaledMetric(relativeTo: .body) private var compactHeightTabBarClearance = 64.0
    private let makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)?
    private let onOpenSubjects: (@MainActor () -> Void)?
    private let isRouteActive: Bool
    @Binding private var requestedDestination: ProgressDestination?
    @State private var scrollRequest: AppScreenScrollRequest?
    @State private var recoveryViewport: ProgressRecoveryViewport?
    @State private var recoveryObservationID = UUID()
    @State private var isScreenVisible = false
    @State private var foregroundRefreshIntent = AppForegroundRefreshIntent()
    @State private var foregroundRefreshGeneration = 0
    @Environment(\.scenePhase) private var scenePhase
    @State private var presentedItemList: ProgressItemListConfiguration?
    @State private var presentedItemSpreadStage: ProgressItemSpreadStagePresentation?
    @State private var itemListPendingRemoval: ProgressItemListConfiguration?
    @State private var isShowingItemListRemoval = false

    init(
        viewModel: ProgressOverviewViewModel,
        makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)? = nil,
        onOpenSubjects: (@MainActor () -> Void)? = nil,
        requestedDestination: Binding<ProgressDestination?> = .constant(nil),
        isRouteActive: Bool = true
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.makeSubjectDetailViewModel = makeSubjectDetailViewModel
        self.onOpenSubjects = onOpenSubjects
        self.isRouteActive = isRouteActive
        _requestedDestination = requestedDestination
    }

    private var palette: AppPalette {
        appColorTheme.palette(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        AppScreen(
            title: "Progress",
            subtitle: "Saved account data and recorded activity",
            scrollRequest: scrollRequest,
            onRefresh: { await viewModel.loadForRouteEntry() }
        ) {
            if let onOpenSubjects {
                subjectBrowserShortcut(action: onOpenSubjects)
            }
            content
        }
        .overlayPreferenceValue(ProgressRecoveryAnchorKey.self) { anchor in
            GeometryReader { geometry in
                Color.clear.preference(
                    key: ProgressRecoveryViewportKey.self,
                    value: anchor.flatMap {
                        ProgressRecoveryViewport(
                            observationID: recoveryObservationID,
                            size: geometry.size,
                            recovery: geometry[$0]
                        )
                    }
                )
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .onPreferenceChange(ProgressRecoveryViewportKey.self, perform: preserveVisibleRecovery)
        .tint(palette.accent)
        .background(palette.screenBackground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: isRouteActive ? foregroundRefreshGeneration : nil) {
            guard isRouteActive, !Task.isCancelled else { return }
            _ = foregroundRefreshIntent.consumeIfReady(
                isActive: scenePhase == .active, isVisible: true, isFetching: viewModel.isFetching
            )
            await viewModel.loadForRouteEntry()
            guard !Task.isCancelled else { return }
            focusRequestedDestinationIfReady()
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
            resetRecoveryViewport()
            focusRequestedDestinationIfReady()
        }
        .onDisappear {
            isScreenVisible = false
            resetRecoveryViewport()
        }
        .onChange(of: presentedItemList?.id) { _, _ in resetRecoveryViewport() }
        .onChange(of: presentedItemSpreadStage?.id) { _, _ in resetRecoveryViewport() }
        .onChange(of: isShowingItemListRemoval) { _, _ in resetRecoveryViewport() }
        .onChange(of: requestedDestination) { _, _ in
            focusRequestedDestinationIfReady()
        }
        .onChange(of: viewModel.state) { _, _ in
            focusRequestedDestinationIfReady()
        }
        .onReceive(viewModel.heatMapViewModel.$selection) { selection in
            guard let target = ProgressViewportReachabilityPolicy.scrollTarget(
                for: selection
            ) else { return }
            resetRecoveryViewport()
            scrollRequest = AppScreenScrollRequest(target: target)
        }
        .onChange(of: viewModel.widgetConfigurationErrorMessage) { _, error in
            guard let error else { return }
            UIAccessibility.post(notification: .announcement, argument: error)
        }
        .onChange(of: viewModel.daysStudiedAppearanceErrorMessage) { _, error in
            guard let error else { return }
            UIAccessibility.post(notification: .announcement, argument: error)
        }
        .onChange(of: viewModel.studyStreakPreferenceErrorMessage) { _, error in
            guard let error else { return }
            UIAccessibility.post(notification: .announcement, argument: error)
        }
        .onReceive(viewModel.$itemListConfigurationErrorMessage.dropFirst()) { error in
            resetRecoveryViewport()
            guard let error else { return }
            // Reveal each failed save, including repeated messages, but not an old error on return.
            scrollRequest = AppScreenScrollRequest(target: "progress-item-list-save-recovery")
            UIAccessibility.post(notification: .announcement, argument: error)
        }
        .onChange(of: viewModel.levelSelectionErrorMessage) { _, error in
            guard let error else { return }
            UIAccessibility.post(notification: .announcement, argument: error)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if ProgressViewportReachabilityPolicy.shouldReserveTabBarClearance(
                dynamicTypeSize: dynamicTypeSize,
                verticalSizeClass: verticalSizeClass
            ) {
                Color.clear
                    .frame(height: compactHeightTabBarClearance)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .sheet(item: $presentedItemList) { itemList in
            ProgressItemListAllView(
                itemList: itemList.category,
                items: viewModel.items(for: itemList.category),
                makeSubjectDetailViewModel: makeSubjectDetailViewModel
            )
        }
        .sheet(item: $presentedItemSpreadStage) { stage in
            ProgressItemSpreadStageDetail(stage: stage)
        }
        .confirmationDialog(
            "Remove Item List?",
            isPresented: $isShowingItemListRemoval,
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                guard let itemListPendingRemoval else { return }
                viewModel.removeItemList(id: itemListPendingRemoval.id)
                self.itemListPendingRemoval = nil
            }
            Button("Cancel", role: .cancel) {
                itemListPendingRemoval = nil
            }
        } message: {
            if let itemListPendingRemoval {
                Text(
                    "Remove this \(itemListPendingRemoval.category.officialDisplayName) instance? "
                        + "You can add it again later."
                )
            }
        }
    }

    private func subjectBrowserShortcut(action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) {
            AppCard {
                HStack(spacing: 12) {
                    Image(systemName: "text.book.closed.fill")
                        .font(.title2)
                        .foregroundStyle(palette.accent)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Browse Subjects")
                            .font(.headline)
                            .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                        Text("Radicals, kanji, and vocabulary by level")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Browse Subjects")
        .accessibilityHint("Browse radicals, kanji, and vocabulary across all levels")
        .accessibilityIdentifier("progress-browse-subjects")
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading progress…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
                .accessibilityIdentifier("progress-loading")
        case .failed(let message):
            AppCard {
                Label("Unable to load progress", systemImage: "wifi.exclamationmark")
                    .font(.headline.weight(.semibold))
                    .accessibilityIdentifier("progress-error")
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                AppPrimaryButton(title: "Retry") {
                    Task { await viewModel.refresh() }
                }
                .accessibilityIdentifier("progress-retry")
            }
        case .loaded:
            if let snapshot = viewModel.snapshot {
                if let error = viewModel.errorMessage {
                    refreshError(error)
                }
                if snapshot.subjects.isEmpty && snapshot.assignments.isEmpty
                    && !ProgressEmptyStatePresentation.showsRetainedActivity(for: snapshot) {
                    freshnessCard(snapshot)
                    ProgressEmptyStateCard(
                        presentation: ProgressEmptyStatePresentation.resolve(
                            for: snapshot,
                            hasCompleteStudyHistory: viewModel.hasCompleteStudyHistory
                        )
                    )
                    studyStreakSection
                } else {
                    loadedContent(snapshot)
                }
            }
        }
    }

    private func requestPendingForegroundRefresh() {
        if foregroundRefreshIntent.consumeIfReady(
            isActive: scenePhase == .active,
            isVisible: isRouteActive && isScreenVisible,
            isFetching: viewModel.isFetching
        ) {
            foregroundRefreshGeneration += 1
        }
    }

    private func refreshError(_ message: String) -> some View {
        AppCard {
            Label("Showing the last loaded progress", systemImage: "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90")
                .font(.headline.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            AppPrimaryButton(title: "Retry") {
                Task { await viewModel.refresh() }
            }
            .frame(minHeight: 44)
            .disabled(viewModel.isRefreshing)
            .accessibilityLabel("Retry Progress refresh")
            .accessibilityHint("Retries loading progress while keeping the last loaded content available")
            .accessibilityIdentifier("progress-refresh-retry")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress-refresh-error")
    }

    @ViewBuilder
    private func loadedContent(_ snapshot: ProgressSnapshot) -> some View {
        freshnessCard(snapshot)
        if snapshot.subjects.isEmpty && snapshot.assignments.isEmpty {
            ProgressEmptyStateCard(presentation: .historyUnavailable)
        } else {
            Group { levelProgressSection(snapshot) }
                .id(ProgressDestination.levelProgress.rawValue)
            Group { itemSpreadSection(snapshot) }
                .id(ProgressDestination.itemSpread.rawValue)
        }
        Group { reviewActivitySection(snapshot) }
            .id(ProgressDestination.reviewActivity.rawValue)
        daysStudiedSection(snapshot)
        studyStreakSection
        heatMapSection
        if !snapshot.subjects.isEmpty || !snapshot.assignments.isEmpty {
            Group { itemListsSection }
                .id(ProgressOverviewViewModel.itemListsSectionScrollTarget)
        }
    }

    private func focusRequestedDestinationIfReady() {
        guard viewModel.state == .loaded, let requestedDestination else { return }
        let resolvedScrollTarget: String
        switch requestedDestination {
        case .criticalItems:
            resolvedScrollTarget = viewModel.focusItemList(.critical)
        case .recentlyUnlocked:
            resolvedScrollTarget = viewModel.focusItemList(.recentlyUnlocked)
        case .recentlyBurned:
            resolvedScrollTarget = viewModel.focusItemList(.recentlyBurned)
        case .levelProgress, .itemSpread, .reviewActivity:
            resolvedScrollTarget = requestedDestination.rawValue
        }
        resetRecoveryViewport()
        scrollRequest = AppScreenScrollRequest(target: resolvedScrollTarget)
        self.requestedDestination = nil
    }

    private func resetRecoveryViewport() {
        recoveryViewport = nil
        // Re-deliver equal geometry after lifecycle/modal changes or repeated save failures.
        recoveryObservationID = UUID()
    }

    private func preserveVisibleRecovery(_ viewport: ProgressRecoveryViewport?) {
        guard isScreenVisible, presentedItemList == nil, presentedItemSpreadStage == nil,
              !isShowingItemListRemoval,
              requestedDestination == nil, viewModel.itemListConfigurationErrorMessage != nil,
              viewport?.observationID == recoveryObservationID else {
            recoveryViewport = nil
            return
        }
        let previous = recoveryViewport
        recoveryViewport = viewport
        // Resolve size and visibility in one layout pass. Rotation's new offscreen bounds must
        // not erase the old visible context; ordinary scrolling away must not pull it back.
        guard let previous, let viewport, previous.size != viewport.size,
              previous.isRecoveryVisible else { return }
        scrollRequest = AppScreenScrollRequest(target: "progress-item-list-save-recovery")
    }

    private func freshnessCard(_ snapshot: ProgressSnapshot) -> some View {
        AppCard {
            LabeledContent("Current Level", value: snapshot.currentLevel.map(String.init) ?? "—")
            if let lastSyncDate = snapshot.lastSyncDate {
                LabeledContent("Core data synced", value: lastSyncDate.formatted(date: .abbreviated, time: .shortened))
            }
            ProgressCoverageNote(source: .savedAccountSnapshot, isStale: viewModel.isSnapshotStale)
                .accessibilityIdentifier("progress-account-coverage")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress-freshness")
    }

    @ViewBuilder
    private func levelProgressSection(_ snapshot: ProgressSnapshot) -> some View {
        AppSectionTitle(icon: "arrow.up.right.circle.fill", text: "Level Progress")
            .accessibilityIdentifier("progress-level-card")
        levelOverview()
        AppCard {
            ProgressCoverageNote(source: .savedAccountSnapshot, isStale: viewModel.isSnapshotStale)
                .accessibilityIdentifier("progress-level-coverage")
            Picker("Level", selection: selectedLevelBinding) {
                ForEach(viewModel.levelPresentations) { presentation in
                    Text(presentation.pickerTitle).tag(Optional(presentation.level))
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("progress-level-picker")

            if let error = viewModel.levelSelectionErrorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("progress-level-selection-save-error")
                Button("Retry saving selected level") {
                    viewModel.retryLevelSelectionSave()
                }
                .accessibilityIdentifier("progress-level-selection-save-retry")
            }

            if let presentation = viewModel.selectedLevelPresentation,
               let summary = presentation.summary {
                levelStatusBanner(presentation)
                levelRow("Radicals", count: summary.radicals, tint: WKColor.radical)
                levelRow("Kanji", count: summary.kanji, tint: WKColor.kanji)
                if presentation.status != .current {
                    Text("Pass 90% of the level’s kanji to unlock the next level.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                levelRow("Vocabulary", count: summary.vocabulary, tint: WKColor.vocabulary)
                if presentation.status == .current, let forecast = snapshot.levelUpForecast {
                    Divider()
                    LevelUpForecastView(
                        forecast: forecast, referenceDate: snapshot.referenceDate,
                        isStale: viewModel.isSnapshotStale
                    )
                } else if snapshot.currentLevel == nil {
                    Text("Sync your current level to see a level-up forecast.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            } else if let presentation = viewModel.selectedLevelPresentation,
                      presentation.status == .lockedNext {
                ProgressLockedNextLevelCard(presentation: presentation, forecast: snapshot.levelUpForecast)
            }
        }
        if let level = viewModel.selectedLevelSummary?.level {
            let subjects = snapshot.subjects.filter { $0.level == level }
            if !subjects.isEmpty {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Most mastered first")
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        ForEach(snapshot.levelBreakdown(for: level)) { group in
                            levelBreakdownGroup(group, snapshot: snapshot)
                        }
                    }
                    .padding(.top, 8)
                    .id(level)
                } label: {
                    Text("Level \(level) item breakdown")
                        .frame(minHeight: 44, alignment: .leading)
                        .accessibilityIdentifier("progress-level-breakdown")
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func levelBreakdownGroup(
        _ group: ProgressLevelItemGroup,
        snapshot: ProgressSnapshot
    ) -> some View {
        let tint: Color = switch group.category {
        case .radicals: WKColor.radical
        case .kanji: WKColor.kanji
        case .vocabulary: WKColor.vocabulary
        }
        return AppCard {
            DisclosureGroup {
                if group.subjects.isEmpty {
                    Text("No \(group.category.displayName.lowercased()) in this level.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .padding(.top, 8)
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 150 : 110), spacing: 8)],
                        spacing: 12
                    ) {
                        ForEach(group.subjects) { subject in
                            progressSubjectDestination(subject, snapshot: snapshot)
                        }
                    }
                    .padding(.top, 8)
                }
            } label: {
                HStack(spacing: 10) {
                    Circle().fill(tint).frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                    Text(group.category.displayName)
                        .font(.headline)
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text(group.subjects.count, format: .number)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    "\(group.category.displayName), \(group.subjects.count) "
                        + (group.subjects.count == 1 ? "item" : "items")
                )
                .accessibilityIdentifier("progress-level-breakdown-\(group.category.rawValue)")
            }
            .tint(tint)
        }
    }

    private var selectedLevelBinding: Binding<Int?> {
        Binding(
            get: { viewModel.selectedLevel },
            set: { level in
                guard let level else { return }
                viewModel.selectLevel(level)
            }
        )
    }

    private func levelOverview() -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(viewModel.levelPresentations) { presentation in
                    let isSelected = viewModel.selectedLevelPresentation?.level == presentation.level
                    Button {
                        viewModel.selectLevel(presentation.level)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text("Level \(presentation.level)")
                                if presentation.status == .lockedNext {
                                    Image(systemName: "lock.fill")
                                        .accessibilityHidden(true)
                                }
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(palette.accent)
                                        .accessibilityHidden(true)
                                }
                            }
                                .font(.subheadline.weight(.semibold))
                            Text(presentation.statusTitle)
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                        .frame(minWidth: 96, alignment: .leading)
                        .padding(10)
                        .background(
                            isSelected
                                ? palette.accent.opacity(0.16)
                                : palette.cardBackground
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(presentation.accessibilityLabel)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityHint(
                        presentation.status == .lockedNext
                            ? "Shows how to unlock this level."
                            : "Shows progress for this level."
                    )
                    .accessibilityIdentifier("progress-level-overview-\(presentation.level)")
                }
            }
        }
        .accessibilityIdentifier("progress-level-overview")
    }

    @ViewBuilder
    private func levelStatusBanner(_ presentation: ProgressLevelPresentation) -> some View {
        switch presentation.status {
        case .current:
            EmptyView()
        case .passedWithItemsRemaining:
            Label(
                presentation.message ?? "",
                systemImage: "checkmark.circle"
            )
                .font(.subheadline)
                .foregroundStyle(WKColor.kanji)
                .accessibilityIdentifier("progress-level-passed-banner")
        case .complete:
            Label(
                presentation.message ?? "",
                systemImage: "checkmark.seal.fill"
            )
                .font(.subheadline)
                .foregroundStyle(WKColor.success)
                .accessibilityIdentifier("progress-level-complete-banner")
        case .lockedNext:
            EmptyView()
        }
    }

    private func levelRow(_ title: String, count: ProgressItemCount, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(count.completed) / \(count.total)")
                    .font(.subheadline.monospacedDigit())
            }
            ProgressView(value: count.fraction)
                .tint(tint)
                .accessibilityLabel("\(title) progress")
                .accessibilityValue("\(count.completed) of \(count.total) passed")
        }
    }

    @ViewBuilder
    private func itemSpreadSection(_ snapshot: ProgressSnapshot) -> some View {
        AppSectionTitle(icon: "square.grid.3x3.fill", text: "Item Spread")
            .accessibilityIdentifier("progress-item-spread")
        AppCard {
            ProgressCoverageNote(source: .savedAccountSnapshot, isStale: viewModel.isSnapshotStale)
                .accessibilityIdentifier("progress-item-spread-coverage")
            Picker("Item Spread Display", selection: $viewModel.itemSpreadDisplay) {
                ForEach(ProgressOverviewViewModel.ItemSpreadDisplay.allCases) { display in
                    Text(display.rawValue).tag(display)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("progress-item-spread-display")

            if viewModel.itemSpreadDisplay == .table {
                if dynamicTypeSize.isAccessibilitySize {
                    itemSpreadExpandedTable(snapshot)
                } else {
                    ViewThatFits(in: .horizontal) {
                        itemSpreadCompactTable(snapshot)
                        itemSpreadExpandedTable(snapshot)
                    }
                }
            } else {
                itemSpreadTypeLegend
                let maximum = max(1, viewModel.itemSpreadGraphStages.map(\.counts.total).max() ?? 1)
                ForEach(viewModel.itemSpreadGraphStages) { stage in
                    let count = stage.counts.total
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(stage.displayName)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 12)
                            Text("\(count)").monospacedDigit().fixedSize()
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(stage.displayName)
                        .accessibilityValue(
                            "\(count) total: \(stage.counts.radicals) radicals, "
                                + "\(stage.counts.kanji) kanji, \(stage.counts.vocabulary) vocabulary"
                        )

                        itemSpreadStackedBar(stage.counts, maximum: maximum)

                        Button {
                            presentedItemSpreadStage = stage
                        } label: {
                            Label("Details", systemImage: "list.bullet")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .appSecondaryButtonStyle()
                        .accessibilityLabel("Details for \(stage.displayName)")
                        .accessibilityHint("Shows radical, kanji, vocabulary and total counts for this stage")
                        .accessibilityIdentifier("progress-item-spread-stage-details-\(stage.id)")
                    }
                }
                Text("Like the website graph, Burned items are available in Table view but omitted here.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        }
    }

    private var itemSpreadTypeLegend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                itemSpreadTypeLabel("Radicals", tint: WKColor.radical)
                itemSpreadTypeLabel("Kanji", tint: WKColor.kanji)
                itemSpreadTypeLabel("Vocabulary", tint: WKColor.vocabulary)
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) {
                itemSpreadTypeLabel("Radicals", tint: WKColor.radical)
                itemSpreadTypeLabel("Kanji", tint: WKColor.kanji)
                itemSpreadTypeLabel("Vocabulary", tint: WKColor.vocabulary)
            }
        }
        .font(.caption)
    }

    private func itemSpreadTypeLabel(_ title: LocalizedStringKey, tint: Color) -> some View {
        Label {
            Text(title).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "circle.fill").foregroundStyle(tint)
        }
    }

    private func itemSpreadStackedBar(_ counts: ProgressTypeCounts, maximum: Int) -> some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                Rectangle().fill(WKColor.radical)
                    .frame(width: geometry.size.width * CGFloat(counts.radicals) / CGFloat(maximum))
                Rectangle().fill(WKColor.kanji)
                    .frame(width: geometry.size.width * CGFloat(counts.kanji) / CGFloat(maximum))
                Rectangle().fill(WKColor.vocabulary)
                    .frame(width: geometry.size.width * CGFloat(counts.vocabulary) / CGFloat(maximum))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary)
            .clipShape(.capsule)
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }

    private func itemSpreadCompactTable(_ snapshot: ProgressSnapshot) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 12) {
            GridRow {
                Text("Stage")
                    .padding(.trailing, 8)
                    .gridColumnAlignment(.leading)
                Text("R").padding(.horizontal, 8)
                Text("K").padding(.horizontal, 8)
                Text("V").padding(.horizontal, 8)
                Text("All").padding(.horizontal, 8)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            .accessibilityHidden(true)

            ForEach(ProgressSRSCategory.allCases) { category in
                itemSpreadTableRow(category.displayName, counts: snapshot.srsCategories[category] ?? .empty)
            }
        }
        // Measure the full table before choosing the labeled fallback; never compress digits.
        .fixedSize(horizontal: true, vertical: false)
    }

    private func itemSpreadTableRow(_ label: String, counts: ProgressTypeCounts) -> some View {
        GridRow {
            Text(label)
                .padding(.trailing, 8)
                .accessibilityLabel("\(label): \(counts.radicals) radicals, \(counts.kanji) kanji, \(counts.vocabulary) vocabulary, \(counts.total) total")
            Text("\(counts.radicals)").padding(.horizontal, 8).accessibilityHidden(true)
            Text("\(counts.kanji)").padding(.horizontal, 8).accessibilityHidden(true)
            Text("\(counts.vocabulary)").padding(.horizontal, 8).accessibilityHidden(true)
            Text("\(counts.total)").padding(.horizontal, 8).accessibilityHidden(true)
        }
        .font(.subheadline.monospacedDigit())
    }

    private func itemSpreadExpandedTable(_ snapshot: ProgressSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(ProgressSRSCategory.allCases) { category in
                let counts = snapshot.srsCategories[category] ?? .empty
                VStack(alignment: .leading, spacing: 8) {
                    Text(category.displayName)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    itemSpreadLabeledCount("Radicals", count: counts.radicals)
                    itemSpreadLabeledCount("Kanji", count: counts.kanji)
                    itemSpreadLabeledCount("Vocabulary", count: counts.vocabulary)
                    itemSpreadLabeledCount("All", count: counts.total)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(category.displayName): \(counts.radicals) radicals, \(counts.kanji) kanji, \(counts.vocabulary) vocabulary, \(counts.total) total")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func itemSpreadLabeledCount(_ label: LocalizedStringKey, count: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).fixedSize()
                Spacer(minLength: 12)
                Text("\(count)").fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).fixedSize(horizontal: false, vertical: true)
                Text("\(count)").fixedSize()
            }
        }
        .font(.subheadline.monospacedDigit())
    }

    @ViewBuilder
    private func reviewActivitySection(_ snapshot: ProgressSnapshot) -> some View {
        AppSectionTitle(icon: "checkmark.circle.fill", text: "Review Activity")
            .accessibilityIdentifier("progress-review-activity")
        VStack(alignment: .leading, spacing: 8) {
            Text("Each period compares retained review counts and available correct percentages. Earlier or other-device reviews may be missing.")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .frame(maxWidth: .infinity, alignment: .leading)

            Menu {
                if !viewModel.availableOfficialCorrectPercentagePeriods.isEmpty {
                    Section("Correct Percentage periods") {
                        ForEach(viewModel.availableOfficialCorrectPercentagePeriods) { period in
                            Button(period.displayName) {
                                viewModel.addReviewComparison(period: period)
                            }
                        }
                    }
                }
                if viewModel.isAllTimeReviewExtensionAvailable {
                    Section("Native Reviews Completed extension") {
                        Button("All Time") {
                            viewModel.addReviewComparison(period: .allTime)
                        }
                    }
                }
            } label: {
                Label("Add Period", systemImage: "plus.circle.fill")
            }
            .disabled(viewModel.availableReviewPeriods.isEmpty)
            .accessibilityLabel("Add review period")
            .accessibilityIdentifier("progress-add-review-period")
        }

        if let error = viewModel.widgetConfigurationErrorMessage,
           let affectedPeriod = viewModel.widgetConfigurationErrorPeriod,
           !viewModel.reviewComparisons.contains(where: { $0.period == affectedPeriod }) {
            widgetConfigurationError(error)
        }

        ForEach(viewModel.reviewComparisons) { comparison in
            reviewComparisonCard(
                comparison,
                summary: snapshot.summary(for: comparison.period)
            )
        }
    }

    private func reviewComparisonCard(
        _ comparison: ProgressReviewComparison,
        summary: ProgressPeriodSummary
    ) -> some View {
        AppCard {
            RoundedRectangle(cornerRadius: 3)
                .fill(palette.headerGradient)
                .frame(height: 6)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(comparison.period.displayName)
                    .font(.headline)
                ProgressCoverageNote(source: .reviewEvents, isStale: viewModel.isSnapshotStale)
                    .accessibilityIdentifier("progress-review-coverage-\(comparison.period.rawValue)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if viewModel.reviewComparisons.count > 1 {
                HStack(alignment: .center, spacing: 12) {
                    Spacer(minLength: 0)

                    Menu {
                        Button("Move Up", systemImage: "arrow.up") {
                            viewModel.moveReviewComparison(period: comparison.period, offset: -1)
                        }
                        .disabled(viewModel.reviewComparisons.first?.period == comparison.period)
                        Button("Move Down", systemImage: "arrow.down") {
                            viewModel.moveReviewComparison(period: comparison.period, offset: 1)
                        }
                        .disabled(viewModel.reviewComparisons.last?.period == comparison.period)
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Reorder \(comparison.period.displayName)")
                    .accessibilityHint("Move this configured period up or down")
                    .accessibilityIdentifier("progress-reorder-review-\(comparison.period.rawValue)")

                    Button(role: .destructive) {
                        viewModel.removeReviewComparison(period: comparison.period)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Remove \(comparison.period.displayName) comparison")
                    .accessibilityIdentifier("progress-remove-review-\(comparison.period.rawValue)")
                }
            }

            if comparison.period == viewModel.widgetConfigurationErrorPeriod,
               let error = viewModel.widgetConfigurationErrorMessage {
                widgetConfigurationError(error)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 10)], spacing: 10) {
                AppMetricTile(
                    label: "Reviews Completed",
                    value: "\(summary.completed)",
                    tint: palette.accent
                )
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("progress-reviews-completed-\(comparison.period.rawValue)")
                if ProgressOverviewViewModel.showsPreviousReviewComparison(
                    for: comparison.period
                ) {
                    AppMetricTile(
                        label: "Previous Reviews",
                        value: "\(summary.previousCompleted)",
                        tint: palette.decoration
                    )
                }
                if ProgressOverviewViewModel.showsCorrectPercentageMetrics(
                    for: comparison.period
                ) {
                    AppMetricTile(
                        label: "Correct Percentage",
                        value: summary.correctPercentage.map { "\($0)%" } ?? "—",
                        tint: correctTint(summary.correctPercentage)
                    )
                    AppMetricTile(
                        label: "Previous Correct",
                        value: summary.previousCorrectPercentage.map { "\($0)%" } ?? "—",
                        tint: correctTint(summary.previousCorrectPercentage)
                    )
                }
            }

            if ProgressOverviewViewModel.showsCorrectPercentageMetrics(for: comparison.period) {
                correctPercentageGuidance(
                    ProgressOverviewViewModel.correctPercentageGuidance(
                        for: summary.correctPercentage,
                        completed: summary.completed
                    ),
                    period: comparison.period
                )
                if summary.previousCorrectPercentage == nil {
                    correctPercentageGuidance(
                        ProgressOverviewViewModel.correctPercentageGuidance(
                            for: summary.previousCorrectPercentage,
                            completed: summary.previousCompleted
                        ),
                        period: comparison.period,
                        isPreviousPeriod: true
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress-review-comparison-\(comparison.period.rawValue)")
    }

    private func correctPercentageGuidance(
        _ guidance: ProgressOverviewViewModel.CorrectPercentageGuidance,
        period: ProgressPeriod,
        isPreviousPeriod: Bool = false
    ) -> some View {
        let content: (message: String, symbol: String, tint: Color) = switch guidance {
        case .noData:
            (
                "No retained reviews in this period. Correct percentage is unavailable.",
                "chart.bar.xaxis",
                AppTheme.secondaryText(for: colorScheme)
            )
        case .questionDetailsUnavailable:
            (
                "Correct percentage is unavailable because question details are missing for some retained reviews in this period.",
                "chart.bar.xaxis",
                AppTheme.secondaryText(for: colorScheme)
            )
        case .belowLearningZone:
            (
                "Below the 85–95% learning zone. Consider slowing new lessons, taking more time during Reviews, practicing recognition with mnemonics, and using Extra Study.",
                "arrow.down.circle.fill",
                WKColor.warning
            )
        case .learningZone:
            (
                "Within the 85–95% learning zone. Keep your current lesson pace while recall stays steady.",
                "checkmark.circle.fill",
                WKColor.success
            )
        case .aboveLearningZone:
            (
                "Above the 85–95% learning zone. You may have capacity for more lessons. If you’re new and have finished all available lessons, this can still be normal.",
                "arrow.up.circle.fill",
                WKColor.kanji
            )
        }

        return VStack(alignment: .leading, spacing: 5) {
            Text(isPreviousPeriod ? "Previous period" : "This period")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Label {
                Text(content.message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            } icon: {
                Image(systemName: content.symbol)
                    .foregroundStyle(content.tint)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(period.displayName), \(isPreviousPeriod ? "previous" : "this") period's retained correct percentage guidance: \(content.message)")
        .accessibilityIdentifier(isPreviousPeriod ? "progress-previous-correct-guidance-\(period.rawValue)" : "progress-correct-guidance-\(period.rawValue)")
    }

    private func widgetConfigurationError(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Layout change not saved", systemImage: "exclamationmark.triangle.fill")
                .font(.headline.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(WKColor.warning.opacity(colorScheme == .dark ? 0.18 : 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progress-widget-configuration-error")
    }

    @ViewBuilder
    private func daysStudiedSection(_ snapshot: ProgressSnapshot) -> some View {
        AppSectionTitle(icon: "calendar.badge.checkmark", text: "Days Studied")
        AppCard {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(daysStudiedBackground)

                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .bottom, spacing: 16) {
                        daysStudiedMetric(snapshot)
                        Spacer(minLength: 0)
                        daysStudiedDecorativeScene
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        daysStudiedMetric(snapshot)
                        daysStudiedDecorativeScene
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityIdentifier("progress-days-studied-preview")

            ProgressCoverageNote(source: .mixedActivity, isStale: viewModel.isSnapshotStale)
                .accessibilityIdentifier("progress-days-coverage")

            if let error = viewModel.daysStudiedAppearanceErrorMessage {
                widgetConfigurationError(error)
                Button("Retry appearance save") {
                    viewModel.retryDaysStudiedAppearanceSave()
                }
                .appSecondaryButtonStyle()
                .frame(minHeight: 44)
                .accessibilityIdentifier("progress-days-studied-appearance-retry")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress-days-studied-card")
    }

    private func daysStudiedMetric(_ snapshot: ProgressSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(snapshot.daysStudied)")
                .font(.largeTitle.bold().monospacedDigit())
                .accessibilityIdentifier("progress-days-studied-count")
            Text("Recorded Days Studied")
                .font(.headline)
            if let accountStartedAt = snapshot.accountStartedAt {
                Text(viewModel.accountOriginText(for: accountStartedAt))
                    .font(.caption)
                    .accessibilityIdentifier("progress-days-studied-origin")
            } else {
                Text("Account start date unavailable")
                    .font(.caption)
                    .accessibilityIdentifier("progress-days-studied-origin-unavailable")
            }
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var daysStudiedBackground: LinearGradient {
        LinearGradient(
            colors: [palette.cardBackground, palette.decoration.opacity(colorScheme == .dark ? 0.2 : 0.12)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var daysStudiedDecorativeScene: some View {
        HStack(alignment: .bottom, spacing: 6) {
            Image(systemName: "person.crop.circle.fill")
                .font(.title2)
            Image(systemName: "paperplane.fill")
                .font(.largeTitle)
                .rotationEffect(.degrees(-8))
        }
        .foregroundStyle(palette.decoration)
        .opacity(0.9)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var studyStreakSection: some View {
        AppSectionTitle(icon: "flame.fill", text: "Study Streak")
        AppCard {
            switch viewModel.studyStreakPresentation {
            case .unavailable(let reason):
                Label("Study Streak unavailable", systemImage: "exclamationmark.shield.fill")
                    .font(.headline.weight(.semibold))
                    .accessibilityIdentifier("progress-study-streak-unavailable")
                Text(reason)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Text("Recorded activity does not establish your official streak or offering balance.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            case .available(let summary):
                studyStreakAvailableContent(summary)
            }
        }
        .accessibilityIdentifier("progress-study-streak-card")
    }

    private func studyStreakAvailableContent(
        _ summary: ProgressStudyStreakSummary
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(summary.todayStatus == .studied ? "Studied today" : "Today is incomplete")
                    .font(.headline.weight(.semibold))
            } icon: {
                Image(
                    systemName: summary.todayStatus == .studied
                        ? "checkmark.seal.fill"
                        : "circle.dashed"
                )
                .foregroundStyle(summary.todayStatus == .studied ? WKColor.success : WKColor.warning)
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("progress-study-streak-today")

            Text(
                "One lesson or review keeps a day in the streak. "
                    + "A missed day uses one of two offerings automatically; "
                    + "each returns after seven days."
            )
            .font(.subheadline)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            .accessibilityIdentifier("progress-study-streak-explanation")

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 10)], spacing: 10) {
                AppMetricTile(
                    label: "Current Streak",
                    value: viewModel.studyStreakDayCountText(for: summary.currentStreak),
                    tint: WKColor.warning
                )
                AppMetricTile(
                    label: "Offerings",
                    value: "\(summary.remainingOfferings) of 2",
                    tint: WKColor.radical
                )
                if viewModel.showsBestStudyStreak {
                    AppMetricTile(
                        label: "Best Streak",
                        value: viewModel.studyStreakDayCountText(for: summary.bestStreak),
                        tint: WKColor.kanji
                    )
                    .accessibilityIdentifier("progress-study-streak-best")
                }
            }

            if let nextOfferingAt = summary.nextOfferingAt {
                LabeledContent(
                    "Next offering returns",
                    value: viewModel.studyStreakOfferingReturnText(for: nextOfferingAt)
                )
                .accessibilityIdentifier("progress-study-streak-next-offering")
            } else {
                Text("All offerings are available.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityIdentifier("progress-study-streak-offerings-full")
            }

            Toggle("Show Best Streak", isOn: studyStreakBestSelection)
                .frame(minHeight: 44)
                .accessibilityHint("Shows or hides the best streak metric on this card")
                .accessibilityIdentifier("progress-study-streak-show-best")

            if let error = viewModel.studyStreakPreferenceErrorMessage {
                widgetConfigurationError(error)
                Button("Retry Study Streak preference save") {
                    viewModel.retryStudyStreakPreferenceSave()
                }
                .appSecondaryButtonStyle()
                .frame(minHeight: 44)
                .accessibilityIdentifier("progress-study-streak-preference-retry")
            }

            Text("Calculated locally from complete read-only Lesson and Review activity history.")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
    }

    private var studyStreakBestSelection: Binding<Bool> {
        Binding(
            get: { viewModel.showsBestStudyStreak },
            set: viewModel.setShowsBestStudyStreak
        )
    }

    @ViewBuilder
    private var heatMapSection: some View {
        AppSectionTitle(icon: "calendar", text: "Activity Heat Map")
        AppCard {
            ReviewHeatmapView(viewModel: viewModel.heatMapViewModel, isStale: viewModel.isSnapshotStale)
                .padding(.vertical, 4)
            Text(
                "Color intensity combines recorded reviews and saved lesson starts. "
                    + "Tap a day or Year View month to lock recorded totals."
            )
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress-heat-map")
    }

    @ViewBuilder
    private var itemListsSection: some View {
        AppSectionTitle(icon: "list.bullet.rectangle.fill", text: "Item Lists")
            .accessibilityIdentifier("progress-item-lists")
        Menu {
            ForEach(ProgressOverviewViewModel.ItemList.allCases) { category in
                Button(category.officialDisplayName) {
                    viewModel.addItemList(category: category)
                }
            }
        } label: {
            Label("Add Item List", systemImage: "plus")
                .frame(maxWidth: .infinity)
        }
        .appProminentButtonStyle()
        .controlSize(.large)
        .accessibilityHint("Choose a category for a new independent Item List")
        .accessibilityIdentifier("progress-item-list-add")

        if let error = viewModel.itemListConfigurationErrorMessage {
            VStack(alignment: .leading, spacing: AppTheme.spacing) {
                widgetConfigurationError(error)
                Button {
                    viewModel.retryItemListConfigurationSave()
                } label: {
                    Text("Retry Item List save")
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                }
                .appSecondaryButtonStyle()
                .frame(minHeight: 44)
                .accessibilityIdentifier("progress-item-list-save-retry")
            }
            .id("progress-item-list-save-recovery")
            .anchorPreference(key: ProgressRecoveryAnchorKey.self, value: .bounds) { $0 }
        }

        if viewModel.itemListConfigurations.isEmpty {
            AppCard {
                Label("No Item Lists added", systemImage: "list.bullet.rectangle")
                    .font(.headline)
                Text("Add Critical Items, Recent Unlocks, or Burned Items whenever you want them here.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            .accessibilityIdentifier("progress-item-lists-none")
        } else {
            ForEach(viewModel.itemListConfigurations) { configuration in
                itemListCard(configuration)
                    .id(configuration.id)
            }
        }
    }

    private func itemListCard(_ configuration: ProgressItemListConfiguration) -> some View {
        let items = viewModel.items(for: configuration.category)
        let summaryItems = Array(items.prefix(ProgressOverviewViewModel.itemListSummaryLimit))

        return AppCard {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(configuration.category.officialDisplayName)
                        .font(.headline.weight(.semibold))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                itemListConfigurationMenu(configuration)
            }

            if items.isEmpty {
                if let message = ProgressItemListEmptyMessagePolicy.message(
                    for: configuration.category,
                    snapshot: viewModel.snapshot
                ) {
                    itemListEmptyState(configuration, message: message)
                }
            } else {
                if configuration.category == .critical {
                    CriticalItemsPracticeButton(viewModel: viewModel)
                }
                ForEach(summaryItems) { item in
                    subjectListDestination(item)
                    if item.id != summaryItems.last?.id { Divider() }
                }
                if items.count > ProgressOverviewViewModel.itemListSummaryLimit {
                    Text(
                        "Showing \(ProgressOverviewViewModel.itemListSummaryLimit) "
                            + "of \(items.count) items."
                    )
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                Button {
                    presentedItemList = configuration
                } label: {
                    Label("Show All", systemImage: "list.bullet")
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                        .frame(maxWidth: .infinity)
                }
                .appSecondaryButtonStyle()
                .controlSize(.large)
                .accessibilityLabel("Show all \(configuration.category.officialDisplayName)")
                .accessibilityValue("\(items.count) items")
                .accessibilityIdentifier("progress-item-list-show-all-\(configuration.id)")
            }
        }
        .accessibilityIdentifier("progress-item-list-card-\(configuration.id)")
    }

    private func itemListConfigurationMenu(
        _ configuration: ProgressItemListConfiguration
    ) -> some View {
        Menu {
            Section("Category") {
                ForEach(ProgressOverviewViewModel.ItemList.allCases) { category in
                    Button {
                        viewModel.setItemListCategory(category, for: configuration.id)
                    } label: {
                        if category == configuration.category {
                            Label(category.officialDisplayName, systemImage: "checkmark")
                        } else {
                            Text(category.officialDisplayName)
                        }
                    }
                }
            }
            Section("Position") {
                Button("Move Up", systemImage: "arrow.up") {
                    viewModel.moveItemList(id: configuration.id, offset: -1)
                }
                .disabled(viewModel.itemListConfigurations.first?.id == configuration.id)
                Button("Move Down", systemImage: "arrow.down") {
                    viewModel.moveItemList(id: configuration.id, offset: 1)
                }
                .disabled(viewModel.itemListConfigurations.last?.id == configuration.id)
            }
            Section {
                Button("Remove Item List", role: .destructive) {
                    itemListPendingRemoval = configuration
                    isShowingItemListRemoval = true
                }
            }
        } label: {
            Label("Configure Item List", systemImage: "slider.horizontal.3")
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("Configure \(configuration.category.officialDisplayName)")
        .accessibilityHint("Change category or position, or remove this Item List")
        .accessibilityIdentifier("progress-item-list-configure-\(configuration.id)")
    }

    private func itemListEmptyState(
        _ configuration: ProgressItemListConfiguration,
        message: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text("No items")
            } icon: {
                Image(systemName: itemListEmptySymbol(configuration.category))
                    .foregroundStyle(palette.decoration)
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(palette.decoration.opacity(colorScheme == .dark ? 0.2 : 0.12), in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(configuration.category.officialDisplayName), empty. \(message)"
        )
        .accessibilityIdentifier("progress-item-list-empty-\(configuration.id)")
    }

    private func itemListEmptySymbol(_ category: ProgressOverviewViewModel.ItemList) -> String {
        switch category {
        case .critical: "exclamationmark.triangle"
        case .recentlyUnlocked: "lock.open"
        case .recentlyBurned: "flame"
        }
    }

    @ViewBuilder
    private func subjectDestination(_ subject: SubjectSnapshot) -> some View {
        if let makeSubjectDetailViewModel {
            NavigationLink {
                SubjectDetailView(
                    viewModel: makeSubjectDetailViewModel(subject.id),
                    makeDetailViewModel: makeSubjectDetailViewModel
                )
            } label: {
                SubjectResultCard(subject: subject, showsCatalogState: false)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("progress-subject-\(subject.id)")
        } else {
            SubjectResultCard(subject: subject, showsCatalogState: false)
        }
    }

    @ViewBuilder
    private func progressSubjectDestination(
        _ subject: SubjectSnapshot,
        snapshot: ProgressSnapshot
    ) -> some View {
        if let makeSubjectDetailViewModel {
            NavigationLink {
                SubjectDetailView(
                    viewModel: makeSubjectDetailViewModel(subject.id),
                    makeDetailViewModel: makeSubjectDetailViewModel
                )
            } label: {
                progressSubjectCard(
                    subject, state: snapshot.learningState(for: subject.id),
                    srsStage: snapshot.currentSRSStage(for: subject.id)
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("progress-subject-\(subject.id)")
        } else {
            progressSubjectCard(
                subject, state: snapshot.learningState(for: subject.id),
                srsStage: snapshot.currentSRSStage(for: subject.id)
            )
        }
    }

    private func progressSubjectCard(
        _ subject: SubjectSnapshot,
        state: ProgressSubjectLearningState,
        srsStage: Int?
    ) -> some View {
        VStack(spacing: 4) {
            SubjectResultCard(subject: subject, showsCatalogState: false)
            Text(subjectStateTitle(state, srsStage: srsStage))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            if case .inReviews(let stage) = state {
                ProgressView(value: Double(min(stage, 4)), total: 4)
                    .tint(WKColor.kanji)
                    .accessibilityLabel("Progress to Guru")
                    .accessibilityValue("Apprentice stage \(stage) of 4")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progress-subject-state-\(subject.id)")
    }

    private func subjectStateTitle(_ state: ProgressSubjectLearningState, srsStage: Int?) -> String {
        switch state {
        case .locked: "Locked"
        case .lessons: "Lessons"
        case .inReviews(let stage): "Apprentice \(stage)"
        case .passed:
            switch srsStage ?? 0 {
            case 1...4: "Guru’d · Apprentice \(srsStage ?? 1)"
            case 5: "Guru 1"
            case 6: "Guru 2"
            case 7: "Master"
            case 8: "Enlightened"
            case 9: "Burned"
            default: "Guru’d"
            }
        }
    }

    @ViewBuilder
    private func subjectListDestination(_ item: ProgressSubjectItem) -> some View {
        if let makeSubjectDetailViewModel {
            NavigationLink {
                SubjectDetailView(
                    viewModel: makeSubjectDetailViewModel(item.subject.id),
                    makeDetailViewModel: makeSubjectDetailViewModel
                )
            } label: { subjectListRow(item) }
            .buttonStyle(.plain)
        } else {
            subjectListRow(item)
        }
    }

    private func subjectListRow(_ item: ProgressSubjectItem) -> some View {
        HStack(spacing: 12) {
            ProgressItemListGlyph(subject: item.subject)
            VStack(alignment: .leading, spacing: 3) {
                Text(japanese: item.subject.primaryMeaning ?? item.subject.slug)
                    .font(.subheadline.weight(.semibold))
                Text("Level \(item.subject.level) · \(item.subject.object.capitalized)")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                if dynamicTypeSize.isAccessibilitySize {
                    subjectListMetadata(item)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            Spacer()
            if !dynamicTypeSize.isAccessibilitySize {
                subjectListMetadata(item)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progress-item-\(item.id)")
    }

    @ViewBuilder
    private func subjectListMetadata(_ item: ProgressSubjectItem) -> some View {
        if let percentage = item.percentageCorrect {
            Text("\(percentage)%").font(.subheadline.monospacedDigit())
        } else if let date = item.date {
            Text(date, format: .dateTime.month(.abbreviated).day())
                .font(.caption.monospacedDigit())
        }
    }

    private func correctTint(_ percentage: Int?) -> Color {
        guard let percentage else { return .secondary }
        return (85...95).contains(percentage) ? WKColor.success : WKColor.warning
    }
}

private struct ProgressLockedNextLevelCard: View {
    @Environment(\.appColorTheme) private var appColorTheme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    let presentation: ProgressLevelPresentation
    let forecast: LevelUpForecast?

    private var message: String? {
        if case .accessLimit(let limit) = forecast?.timing {
            return "Your saved account access ends at Level \(limit)."
        }
        return presentation.message
    }

    private var palette: AppPalette {
        appColorTheme.palette(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Level \(presentation.level) is Locked", systemImage: "lock.fill")
                .font(.headline)
            if let message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(palette.cardBackground)
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityValue(message ?? "")
        .accessibilityIdentifier("progress-level-locked-banner")
    }
}

private struct ProgressItemListGlyph: View {
    @ScaledMetric(relativeTo: .title2) private var size = 48.0
    let subject: SubjectSnapshot

    var body: some View {
        SubjectGlyphView(subject: subject)
            .lineLimit(1)
            .minimumScaleFactor(0.25)
            .frame(width: max(48, size), height: max(48, size))
            .background(WKColor.forSubjectType(subject.object))
            .clipShape(.rect(cornerRadius: 8))
    }
}

private struct ProgressItemListAllView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appColorTheme) private var appColorTheme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let itemList: ProgressOverviewViewModel.ItemList
    let items: [ProgressSubjectItem]
    let makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)?

    private var palette: AppPalette {
        appColorTheme.palette(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(items) { item in
                        subjectDestination(item)
                            .listRowBackground(palette.cardBackground)
                    }
                } header: {
                    Text("\(items.count) \(items.count == 1 ? "item" : "items")")
                } footer: {
                    Text(metadataExplanation)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.screenBackground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.screenBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("progress-item-list-done")
                }
            }
            .accessibilityIdentifier("progress-item-list-all")
        }
        .tint(palette.accent)
    }

    @ViewBuilder
    private func subjectDestination(_ item: ProgressSubjectItem) -> some View {
        if let makeSubjectDetailViewModel {
            NavigationLink {
                SubjectDetailView(
                    viewModel: makeSubjectDetailViewModel(item.subject.id),
                    makeDetailViewModel: makeSubjectDetailViewModel
                )
            } label: {
                row(item)
            }
            .accessibilityHint("Opens subject details")
        } else {
            row(item)
        }
    }

    private func row(_ item: ProgressSubjectItem) -> some View {
        HStack(spacing: 12) {
            ProgressItemListGlyph(subject: item.subject)
            VStack(alignment: .leading, spacing: 3) {
                Text(japanese: item.subject.primaryMeaning ?? item.subject.slug)
                    .font(.headline)
                Text(SubjectDetailIdentityPresentation(subject: item.subject).contextText)
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                if dynamicTypeSize.isAccessibilitySize {
                    metadata(item)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            Spacer(minLength: 12)
            if !dynamicTypeSize.isAccessibilitySize {
                metadata(item)
                    .multilineTextAlignment(.trailing)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: item))
        .accessibilityIdentifier("progress-item-list-all-item-\(item.id)")
    }

    @ViewBuilder
    private func metadata(_ item: ProgressSubjectItem) -> some View {
        switch itemList {
        case .critical:
            if let percentage = item.percentageCorrect {
                Text("\(percentage)% correct")
                    .font(.subheadline.monospacedDigit())
            } else {
                Text("Percentage unavailable")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        case .recentlyUnlocked, .recentlyBurned:
            if let date = item.date {
                Text(date, format: .dateTime.month(.abbreviated).day().year())
                    .font(.caption.monospacedDigit())
            } else {
                Text("Date unavailable")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        }
    }

    private var title: String {
        switch itemList {
        case .critical: "Critical Condition Items"
        case .recentlyUnlocked: "Recently Unlocked"
        case .recentlyBurned: "Recently Burned"
        }
    }

    private var metadataExplanation: String {
        switch itemList {
        case .critical:
            "Ordered from lowest to highest correct percentage below 75%."
        case .recentlyUnlocked:
            "Ordered from most recently to least recently unlocked in the last 30 days."
        case .recentlyBurned:
            "Ordered from most recently to least recently burned in the last 30 days."
        }
    }

    private func accessibilityLabel(for item: ProgressSubjectItem) -> String {
        let subject = item.subject.primaryMeaning ?? item.subject.slug
        let typeLabel = SubjectDetailIdentityPresentation(subject: item.subject).subjectTypeLabel
        let context = "Level \(item.subject.level), \(typeLabel)"
        switch itemList {
        case .critical:
            let percentage = item.percentageCorrect.map { "\($0) percent correct" }
                ?? "percentage unavailable"
            return "\(subject), \(context), \(percentage)"
        case .recentlyUnlocked:
            let date = item.date?.formatted(date: .long, time: .omitted) ?? "date unavailable"
            return "\(subject), \(context), unlocked \(date)"
        case .recentlyBurned:
            let date = item.date?.formatted(date: .long, time: .omitted) ?? "date unavailable"
            return "\(subject), \(context), burned \(date)"
        }
    }
}


private struct ProgressItemSpreadStageDetail: View {
    let stage: ProgressItemSpreadStagePresentation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appColorTheme) private var appColorTheme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var palette: AppPalette {
        appColorTheme.palette(for: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(stage.displayName)
                        .font(.title2.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)

                    AppCard {
                        countRow("Radicals", count: stage.counts.radicals, tint: WKColor.radical)
                        countRow("Kanji", count: stage.counts.kanji, tint: WKColor.kanji)
                        countRow("Vocabulary", count: stage.counts.vocabulary, tint: WKColor.vocabulary)
                        Divider()
                        countRow("Total", count: stage.counts.total, tint: nil)
                    }

                    if stage.counts.total == 0 {
                        Text("No items in this stage")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
            }
            .background(palette.screenBackground)
            .navigationTitle("Stage Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.screenBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .frame(minWidth: 44, minHeight: 44)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("progress-item-spread-stage-done")
                }
            }
        }
        .tint(palette.accent)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("progress-item-spread-stage-detail-\(stage.id)")
    }

    private func countRow(_ title: LocalizedStringKey, count: Int, tint: Color?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                typeLabel(title, tint: tint).fixedSize()
                Spacer(minLength: 0)
                Text("\(count)").monospacedDigit().fixedSize()
            }
            VStack(alignment: .leading, spacing: 4) {
                typeLabel(title, tint: tint)
                Text("\(count)").monospacedDigit().fixedSize()
            }
        }
        .font(.body)
        .accessibilityElement(children: .combine)
    }

    private func typeLabel(_ title: LocalizedStringKey, tint: Color?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let tint {
                Image(systemName: "circle.fill")
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
            }
            Text(title).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct ProgressEmptyStateCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let presentation: ProgressEmptyStatePresentation

    var body: some View {
        AppCard {
            Label(presentation.title, systemImage: presentation.systemImage)
                .font(.headline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(presentation.message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityIdentifier(presentation.accessibilityIdentifier)
    }
}
