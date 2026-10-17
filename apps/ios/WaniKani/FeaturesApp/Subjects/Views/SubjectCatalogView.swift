import SwiftUI
import WaniKaniCore

struct SubjectCatalogView: View {
    @ObservedObject private var viewModel: SubjectCatalogViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    private let makeDetailViewModel: @MainActor (Int) -> SubjectDetailViewModel

    init(
        viewModel: SubjectCatalogViewModel,
        makeDetailViewModel: @escaping @MainActor (Int) -> SubjectDetailViewModel
    ) {
        self.viewModel = viewModel
        self.makeDetailViewModel = makeDetailViewModel
    }

    var body: some View {
        AppScreen(title: "Subjects", subtitle: "Radicals, kanji, and vocabulary") {
            SubjectContextualHelpSectionTitle(
                icon: "books.vertical.fill",
                text: "Browse Catalog",
                context: .browse
            )
            AppCard {
                LabeledContent("Subject Type") {
                    Picker("Subject Type", selection: $viewModel.selectedType) {
                        ForEach(SubjectCatalogViewModel.SubjectType.allCases) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                    .pickerStyle(.menu)
                    .modifier(CatalogPickerContrast())
                    .accessibilityIdentifier("subject-catalog-type-picker")
                }

                Divider()

                LabeledContent("Level") {
                    Picker("Level", selection: $viewModel.selectedLevel) {
                        ForEach(1...60, id: \.self) { level in
                            Text("Level \(level)").tag(level)
                        }
                    }
                    .pickerStyle(.menu)
                    .modifier(CatalogPickerContrast())
                    .accessibilityIdentifier("subject-catalog-level-picker")
                    .onChange(of: viewModel.selectedLevel) { _, level in
                        Task { await viewModel.load(level: level) }
                    }
                }
            }
            .labeledContentStyle(CatalogFilterLabeledContentStyle())

            catalogLevelHeader
            catalogSections
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Int.self) { subjectID in
            SubjectDetailView(
                viewModel: makeDetailViewModel(subjectID),
                makeDetailViewModel: makeDetailViewModel
            )
        }
        .task {
            await viewModel.load()
        }
    }

    private var catalogLevelHeader: some View {
        AppCard {
            Text("Level \(viewModel.selectedLevel)")
                .font(.title2.weight(.bold))
            if let progress = viewModel.selectedLevelProgress {
                Text("\(progress.subjectTypeName) · \(progress.summary)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            } else {
                Text(viewModel.selectedType.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            viewModel.selectedLevelProgress?.accessibilityLabel
                ?? "Level \(viewModel.selectedLevel), \(viewModel.selectedType.displayName)"
        )
        .accessibilityIdentifier("subject-catalog-level-progress")
    }

    @ViewBuilder
    private var catalogSections: some View {
        switch viewModel.state {
        case .idle, .loading, .empty, .failed:
            catalogContent
            catalogStateLegend
        case .loaded:
            staleCacheNotice
            catalogStateLegend
            catalogContent
        }
    }

    @ViewBuilder
    private var staleCacheNotice: some View {
        if viewModel.isShowingStaleData, let lastSyncDate = viewModel.lastSyncDate {
            AppCard {
                Label("Showing cached subject data", systemImage: "clock.arrow.circlepath")
                    .font(.headline.weight(.semibold))
                Text("Last synced \(lastSyncDate.formatted(date: .abbreviated, time: .shortened)). Refresh from Settings when a connection is available.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("subject-catalog-stale-cache")
        }
    }

    private var catalogStateLegend: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            ForEach(SubjectCatalogState.allCases, id: \.self) { state in
                catalogStateChip(state)
            }
        }
        .accessibilityLabel("Subject availability legend")
    }

    private func catalogStateChip(_ state: SubjectCatalogState) -> some View {
        Label(state.displayName, systemImage: state.systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color(.tertiarySystemBackground))
            .clipShape(Capsule())
            .accessibilityIdentifier("subject-catalog-state-\(state.rawValue)")
    }

    @ViewBuilder
    private var catalogContent: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading subjects...")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .accessibilityIdentifier("subject-catalog-loading")
        case .empty:
            AppCard {
                Text("No subjects available")
                    .font(.headline.weight(.semibold))
                    .accessibilityIdentifier("subject-catalog-empty")
                AppPrimaryButton(title: "Reload") {
                    Task { await viewModel.load() }
                }
                Text("No subjects were found for Level \(viewModel.selectedLevel). Try another level or reload after syncing.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        case .failed(let message):
            AppCard {
                Text("Unable to load subjects")
                    .font(.headline.weight(.semibold))
                    .accessibilityIdentifier("subject-catalog-error")
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                AppPrimaryButton(title: "Retry") {
                    Task { await viewModel.load() }
                }
                .accessibilityIdentifier("subject-catalog-retry")
            }
        case .loaded:
            if viewModel.visibleSubjects.isEmpty {
                AppCard {
                    Text("No \(viewModel.selectedType.displayName.lowercased()) found for Level \(viewModel.selectedLevel).")
                }
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: catalogCardMinimumWidth), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(viewModel.visibleSubjects) { subject in
                        NavigationLink(value: subject.id) {
                            SubjectResultCard(
                                subject: subject,
                                showsCatalogState: true,
                                displayedReading: viewModel.catalogCardReading(for: subject)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("subject-cell-\(subject.id)")
                    }
                }
            }
        }
    }

    private var catalogCardMinimumWidth: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 140 : 100
    }
}

private struct CatalogPickerContrast: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if colorScheme == .light {
            content.tint(AppTheme.primaryText(for: colorScheme))
        } else {
            content
        }
    }
}

private struct CatalogFilterLabeledContentStyle: LabeledContentStyle {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeBody(configuration: Configuration) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                configuration.label
                configuration.content
                    .labelsHidden()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            LabeledContent {
                configuration.content
            } label: {
                configuration.label
            }
            .labeledContentStyle(.automatic)
        }
    }
}

struct SubjectResultCard: View {
    let subject: SubjectSnapshot
    var showsCatalogState = false
    var displayedReading: String? = nil
    var usesDefinitionGlyphColor = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 6) {
            SubjectGlyphView(
                subject: subject,
                foregroundColor: usesDefinitionGlyphColor && colorScheme == .dark ? .white : .black
            )
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .padding(.vertical, 8)
                .background(WKColor.forSubjectType(subject.object))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            if let displayedReading {
                Text(displayedReading)
                    .font(.caption2)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .lineLimit(1)
            }
            Text(subject.primaryMeaning ?? subject.slug)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            if showsCatalogState, let state = subject.catalogState {
                Label(state.displayName, systemImage: state.systemImage)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(8)
        .background(Color(.tertiarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        let reading = displayedReading.map { "\($0), " } ?? ""
        let identity = "\(subject.characters ?? subject.slug), \(reading)\(subject.primaryMeaning ?? subject.slug), Level \(subject.level)"
        guard showsCatalogState, let state = subject.catalogState else { return identity }
        return "\(identity), \(state.displayName)"
    }
}
