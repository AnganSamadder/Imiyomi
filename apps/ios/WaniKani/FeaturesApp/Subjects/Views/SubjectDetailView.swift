import SwiftUI
import WaniKaniCore

struct SubjectDetailIdentityPresentation: Equatable {
    let primaryMeaning: String
    let subjectTypeLabel: String
    let levelText: String

    init(subject: SubjectSnapshot) {
        primaryMeaning = subject.primaryMeaning ?? subject.slug
        subjectTypeLabel = switch subject.object {
        case "radical": "Radical"
        case "kanji": "Kanji"
        case "vocabulary": "Vocabulary"
        case "kana_vocabulary": "Kana Vocabulary"
        default: subject.object.replacingOccurrences(of: "_", with: " ").capitalized
        }
        levelText = "Level \(subject.level)"
    }

    var contextText: String {
        "\(levelText) · \(subjectTypeLabel)"
    }

    var accessibilityLabel: String {
        "\(primaryMeaning), \(subjectTypeLabel), \(levelText)"
    }
}

struct SubjectDetailPrimaryContentPresentation: Equatable {
    let sectionTitle: String
    let primaryRoleLabel: String?
    let mnemonicTitle: String
    let embedsMnemonicInPrimarySection: Bool

    init(subject: SubjectSnapshot) {
        let isRadical = subject.object == "radical"
        sectionTitle = isRadical ? "Name" : "Meanings"
        primaryRoleLabel = isRadical ? "Primary" : nil
        mnemonicTitle = isRadical ? "Mnemonic" : "Meaning Mnemonic"
        embedsMnemonicInPrimarySection = isRadical
    }
}

struct SubjectResurrectionStatusPresentation: Equatable {
    enum Tone: Hashable {
        case progress
        case success
        case failure
    }

    let text: String
    let accessibilityLabel: String
    let accessibilityIdentifier: String
    let tone: Tone

    init?(state: SubjectDetailViewModel.ResurrectionState) {
        switch state {
        case .idle:
            return nil
        case .submitting:
            text = "Resurrecting..."
            accessibilityLabel = "Resurrecting subject. Please wait."
            accessibilityIdentifier = "subject-detail-resurrect-loading"
            tone = .progress
        case .succeeded:
            text = "Resurrected. This item is back in Apprentice."
            accessibilityLabel = text
            accessibilityIdentifier = "subject-detail-resurrect-success"
            tone = .success
        case .failed(let message):
            text = "Unable to resurrect: \(message)"
            accessibilityLabel = "Resurrection failed. \(message)"
            accessibilityIdentifier = "subject-detail-resurrect-error"
            tone = .failure
        }
    }
}

struct SubjectResurrectionAccessibilityPolicy {
    static func focusTarget(
        presentation: SubjectResurrectionStatusPresentation?
    ) -> SubjectResurrectionStatusPresentation.Tone? {
        presentation?.tone
    }
}

struct SubjectDetailView: View {
    @AppAppearance private var appearance
    @StateObject private var viewModel: SubjectDetailViewModel
    @EnvironmentObject private var audioService: AudioPlaybackService
    @State private var isStudyMaterialPresented = false
    @State private var isResurrectionConfirmationPresented = false
    @State private var scrollTarget: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let makeDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)?
    private let showsAdjacentNavigation: Bool

    init(
        viewModel: SubjectDetailViewModel,
        makeDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)? = nil,
        showsAdjacentNavigation: Bool = true
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.makeDetailViewModel = makeDetailViewModel
        self.showsAdjacentNavigation = showsAdjacentNavigation
    }

    var body: some View {
        AppScreen(
            title: viewModel.subject?.characters ?? viewModel.subject?.slug ?? "Subject",
            subtitle: viewModel.subject?.primaryMeaning ?? "Details",
            showsHeader: false,
            scrollTarget: $scrollTarget
        ) {
            detailContent
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
        }
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(appearance.screenBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .task { await viewModel.load(includesAdjacentSubjects: showsAdjacentNavigation) }
        .sheet(isPresented: $isStudyMaterialPresented) {
            if let subject = viewModel.subject {
                SubjectStudyMaterialEditorView(subject: subject, viewModel: viewModel)
            }
        }
        .alert(
            "Resurrect this subject?",
            isPresented: $isResurrectionConfirmationPresented
        ) {
            Button("Resurrect Subject", role: .destructive) {
                Task { await viewModel.resurrect() }
            }
            .accessibilityIdentifier("subject-detail-resurrect-confirm")
            Button("Cancel", role: .cancel) { }
                .accessibilityIdentifier("subject-detail-resurrect-cancel")
        } message: {
            Text(
                "Return this burned item to Apprentice I in this isolated fixture? "
                    + "This does not contact WaniKani or change your account."
            )
        }
    }

    private var navigationTitle: String {
        guard let subject = viewModel.subject else { return "Subject Details" }
        let name = subject.characters ?? subject.slug
        return "\(name), \(subject.primaryMeaning ?? subject.slug)"
    }

    @ViewBuilder
    private var detailContent: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading subject...")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .accessibilityIdentifier("subject-detail-loading")
        case .unavailable:
            AppCard {
                Text("Subject details are unavailable")
                    .font(.headline.weight(.semibold))
                    .accessibilityIdentifier("subject-detail-unavailable")
                Text("Return to Subjects and try another item, or reload after syncing.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        case .failed(let message):
            AppCard {
                Text("Unable to load subject")
                    .font(.headline.weight(.semibold))
                    .accessibilityIdentifier("subject-detail-error")
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                AppPrimaryButton(title: "Retry") {
                    Task { await viewModel.retry(includesAdjacentSubjects: showsAdjacentNavigation) }
                }
                .accessibilityIdentifier("subject-detail-retry")
            }
        case .loaded:
            if let subject = viewModel.subject {
                loadedContent(subject)
            }
        }
    }

    @ViewBuilder
    private func loadedContent(_ subject: SubjectSnapshot) -> some View {
        let meanings = subject.meanings.map(\.meaning).joined(separator: " • ")
        let identity = SubjectDetailIdentityPresentation(subject: subject)
        let primaryContent = SubjectDetailPrimaryContentPresentation(subject: subject)
        staleCacheNotice

        AppCard {
            Text(identity.contextText)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .frame(maxWidth: .infinity, alignment: .leading)
            SubjectGlyphView(
                subject: subject, font: .system(size: 64, weight: .bold), foregroundColor: .white
            )
                .frame(maxWidth: .infinity)
                .frame(height: 112)
                .padding(.vertical, 12)
                .background(WKColor.forSubjectType(subject.object))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(identity.primaryMeaning)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(identity.accessibilityLabel)
        .accessibilityIdentifier("subject-detail-identity")

        if showsAdjacentNavigation { adjacentNavigationSection }
        sectionJumpControl(subject)

        AppSectionTitle(icon: "quote.bubble.fill", text: primaryContent.sectionTitle)
            .id(DetailSection.meaning.rawValue)
        AppCard {
            if let primaryRoleLabel = primaryContent.primaryRoleLabel {
                LabeledContent(primaryRoleLabel, value: meanings)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("subject-detail-meanings")
            } else {
                Text(meanings)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("subject-detail-meanings")
            }

            if !subject.auxiliaryMeanings.isEmpty {
                Divider()
                ForEach(Array(subject.auxiliaryMeanings.enumerated()), id: \.offset) { index, meaning in
                    let label = auxiliaryMeaningLabel(meaning.type)
                    LabeledContent(label, value: meaning.meaning)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(label), \(meaning.meaning)")
                        .accessibilityIdentifier("subject-detail-alternative-\(index)")
                }
            }

            if primaryContent.embedsMnemonicInPrimarySection,
               let meaningMnemonic = subject.meaningMnemonic,
               !meaningMnemonic.isEmpty {
                Divider()
                Text(primaryContent.mnemonicTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                WKMarkupText(text: meaningMnemonic)
                    .accessibilityIdentifier("subject-detail-meaning-mnemonic")
                if let hint = subject.meaningHint, !hint.isEmpty {
                    DisclosureGroup("Hint") {
                        WKMarkupText(text: hint, font: .subheadline)
                            .padding(.top, 4)
                    }
                }
            }
        }

        if !subject.readings.isEmpty {
            AppSectionTitle(icon: "book.closed.fill", text: "Readings")
                .id(DetailSection.reading.rawValue)
            AppCard {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(groupedReadings(subject).enumerated()), id: \.offset) { _, group in
                        LabeledContent(group.label, value: group.values.joined(separator: " • "))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(subject.readings.map(\.reading).joined(separator: ", "))
                .accessibilityIdentifier("subject-detail-readings")
            }
        }

        if !primaryContent.embedsMnemonicInPrimarySection,
           let meaningMnemonic = subject.meaningMnemonic,
           !meaningMnemonic.isEmpty {
            AppSectionTitle(icon: "brain.head.profile", text: primaryContent.mnemonicTitle)
            AppCard {
                WKMarkupText(text: meaningMnemonic)
                    .accessibilityIdentifier("subject-detail-meaning-mnemonic")
                if let hint = subject.meaningHint, !hint.isEmpty {
                    DisclosureGroup("Hint") {
                        WKMarkupText(text: hint, font: .subheadline)
                            .padding(.top, 4)
                    }
                }
            }
        }

        if let readingMnemonic = subject.readingMnemonic, !readingMnemonic.isEmpty {
            AppSectionTitle(icon: "waveform", text: "Reading Mnemonic")
            AppCard {
                WKMarkupText(text: readingMnemonic)
                    .accessibilityIdentifier("subject-detail-reading-mnemonic")
                if let hint = subject.readingHint, !hint.isEmpty {
                    DisclosureGroup("Hint") {
                        WKMarkupText(text: hint, font: .subheadline)
                            .padding(.top, 4)
                    }
                }
            }
        }

        studyMaterialSection(subject)

        if hasContextContent(subject) {
            Color.clear
                .frame(height: 0)
                .id(DetailSection.context.rawValue)
        }

        if !subject.partsOfSpeech.isEmpty {
            AppSectionTitle(icon: "tag.fill", text: "Parts of Speech")
            AppCard {
                Text(subject.partsOfSpeech.map { $0.replacingOccurrences(of: "_", with: " ") }.joined(separator: " • "))
            }
        }

        if !subject.contextSentences.isEmpty {
            AppSectionTitle(icon: "text.quote", text: "Context")
            ForEach(Array(subject.contextSentences.enumerated()), id: \.offset) { index, sentence in
                AppCard {
                    Text(sentence.ja)
                        .font(.headline)
                        .accessibilityIdentifier("subject-detail-context-japanese-\(index)")
                    Text(sentence.en)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityIdentifier("subject-detail-context-english-\(index)")
                }
            }
        }

        usagePatternsSection

        let pronunciationRecordings = PronunciationAudioSelector.playableRecordings(from: subject.pronunciationAudios)
        if !pronunciationRecordings.isEmpty {
            AppSectionTitle(icon: "speaker.wave.2.fill", text: "Pronunciation")
            AppCard {
                ForEach(pronunciationRecordings, id: \.url) { audio in
                    if let url = URL(string: audio.url) {
                        Button {
                            audioService.toggle(url: url)
                        } label: {
                            HStack {
                                Label(
                                    audioService.isPlaying && audioService.currentURL == url
                                        ? "Stop pronunciation"
                                        : "Play pronunciation",
                                    systemImage: audioService.isPlaying && audioService.currentURL == url
                                        ? "stop.circle.fill"
                                        : "play.circle.fill"
                                )
                                Spacer()
                                if let voice = audio.metadata?.voiceActorName {
                                    Text(voice)
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("subject-detail-audio-\(audio.url)")
                    }
                }
            }
        }

        if hasRelatedContent {
            Color.clear
                .frame(height: 0)
                .id(DetailSection.related.rawValue)
        }

        relatedSection(
            title: componentRelationshipTitle(for: subject),
            icon: "square.grid.2x2.fill",
            state: viewModel.componentRelatedState,
            family: .components,
            identifier: "subject-detail-components"
        )
        relatedSection(
            title: "Visually Similar",
            icon: "rectangle.on.rectangle.angled",
            state: viewModel.visuallySimilarRelatedState,
            family: .visuallySimilar,
            identifier: "subject-detail-similar"
        )
        relatedSection(
            title: subject.object == "radical" ? "Found In Kanji" : "Found In Vocabulary",
            icon: "rectangle.stack.fill",
            state: viewModel.amalgamationRelatedState,
            family: .amalgamations,
            identifier: "subject-detail-amalgamations"
        )

        progressSection

        if let rawURL = subject.documentURL,
           let url = URL(string: rawURL),
           SubjectExternalHandoffPolicy.isAllowed(url) {
            AppSectionTitle(icon: "safari.fill", text: "Official Page")
            AppCard {
                SecureSubjectExternalHandoffButton(url: url)
            }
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
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("subject-detail-stale-cache")
        }
    }

    private enum DetailSection: String {
        case meaning = "subject-detail-section-meaning"
        case reading = "subject-detail-section-reading"
        case notes = "subject-detail-section-notes"
        case context = "subject-detail-section-context"
        case related = "subject-detail-section-related"
        case progress = "subject-detail-section-progress"

        var title: String {
            switch self {
            case .meaning: "Meaning"
            case .reading: "Reading"
            case .notes: "Notes"
            case .context: "Context"
            case .related: "Related"
            case .progress: "Progress"
            }
        }

        var accessibilityIdentifier: String {
            rawValue.replacingOccurrences(of: "section", with: "jump")
        }
    }

    private func sectionJumpControl(_ subject: SubjectSnapshot) -> some View {
        let sections = availableSections(for: subject)
        return VStack(alignment: .leading, spacing: 8) {
            AppSectionTitle(icon: "location.fill", text: "Go To")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(sections, id: \.rawValue) { section in
                        Button(sectionTitle(section, for: subject)) {
                            scrollTarget = section.rawValue
                        }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier(section.accessibilityIdentifier)
                    }
                }
            }
        }
    }

    private func sectionTitle(_ section: DetailSection, for subject: SubjectSnapshot) -> String {
        guard section == .meaning else { return section.title }
        return SubjectDetailPrimaryContentPresentation(subject: subject).sectionTitle
    }

    private func availableSections(for subject: SubjectSnapshot) -> [DetailSection] {
        var sections: [DetailSection] = [.meaning]
        if !subject.readings.isEmpty { sections.append(.reading) }
        sections.append(.notes)
        if hasContextContent(subject) { sections.append(.context) }
        if hasRelatedContent { sections.append(.related) }
        sections.append(.progress)
        return sections
    }

    private func hasContextContent(_ subject: SubjectSnapshot) -> Bool {
        !subject.partsOfSpeech.isEmpty
            || !subject.contextSentences.isEmpty
            || !PronunciationAudioSelector.playableRecordings(from: subject.pronunciationAudios).isEmpty
            || viewModel.isUsagePatternsLoading
            || viewModel.usagePatternsError != nil
            || !viewModel.usagePatterns.isEmpty
    }

    private var hasRelatedContent: Bool {
        viewModel.componentRelatedState.isPresented
            || viewModel.visuallySimilarRelatedState.isPresented
            || viewModel.amalgamationRelatedState.isPresented
            || viewModel.relatedContentError != nil
    }

    @ViewBuilder
    private var adjacentNavigationSection: some View {
        if viewModel.isAdjacentContentLoading {
            AppCard {
                ProgressView {
                    Text("Loading adjacent subjects...")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("subject-detail-adjacent-loading")
            }
        } else if previousOrNextSubjectExists, let makeDetailViewModel {
            AppCard {
                HStack(spacing: 12) {
                    if let previous = viewModel.previousSubject {
                        NavigationLink {
                            SubjectDetailView(
                                viewModel: makeDetailViewModel(previous.id),
                                makeDetailViewModel: makeDetailViewModel
                            )
                        } label: {
                            adjacentSubjectLabel(previous, direction: .previous)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("subject-detail-previous")
                    }

                    if viewModel.previousSubject != nil, viewModel.nextSubject != nil {
                        Divider()
                    }

                    if let next = viewModel.nextSubject {
                        NavigationLink {
                            SubjectDetailView(
                                viewModel: makeDetailViewModel(next.id),
                                makeDetailViewModel: makeDetailViewModel
                            )
                        } label: {
                            adjacentSubjectLabel(next, direction: .next)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("subject-detail-next")
                    }
                }
            }
        } else if viewModel.isAdjacentContentInterrupted {
            AppCard {
                Text("Adjacent subject loading interrupted")
                    .font(.headline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("subject-detail-adjacent-interrupted")
                Text("Retry to load previous and next subjects.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Retry") {
                    Task { await viewModel.retryAdjacentContent() }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("subject-detail-adjacent-retry")
            }
        } else if let message = viewModel.adjacentContentError {
            AppCard {
                Text("Unable to load adjacent subjects")
                    .font(.headline.weight(.semibold))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry") {
                    Task { await viewModel.retryAdjacentContent() }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("subject-detail-adjacent-retry")
            }
        }
    }

    private var previousOrNextSubjectExists: Bool {
        viewModel.previousSubject != nil || viewModel.nextSubject != nil
    }

    private enum AdjacentDirection: Equatable {
        case previous
        case next
    }

    private func adjacentSubjectLabel(
        _ subject: SubjectSnapshot,
        direction: AdjacentDirection
    ) -> some View {
        let title = subject.characters ?? subject.slug
        let meaning = subject.primaryMeaning ?? subject.slug
        return HStack(spacing: 8) {
            if direction == .previous {
                Image(systemName: "chevron.left")
                    .accessibilityHidden(true)
            }
            VStack(alignment: direction == .previous ? .leading : .trailing, spacing: 2) {
                Text(direction == .previous ? "Previous" : "Next")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Text("\(title), \(meaning)")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: direction == .previous ? .leading : .trailing)
            if direction == .next {
                Image(systemName: "chevron.right")
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(direction == .previous ? "Previous" : "Next") subject, \(title), \(meaning)")
    }

    @ViewBuilder
    private var progressSection: some View {
        AppSectionTitle(icon: "chart.line.uptrend.xyaxis", text: "Your Progression")
            .id(DetailSection.progress.rawValue)
        AppCard {
            if viewModel.isProgressLoading {
                ProgressView("Loading progression...")
            } else if let assignment = viewModel.assignment {
                HStack {
                    Text("SRS Stage")
                        .font(.headline.weight(.semibold))
                    Spacer()
                    WKBadge.srsStage(assignment.srsStage)
                        .accessibilityIdentifier("subject-detail-srs-stage-value")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("subject-detail-srs-stage")

                if let unlockedAt = assignment.unlockedAt {
                    progressionDate("Unlocked", date: unlockedAt)
                }
                if let startedAt = assignment.startedAt {
                    progressionDate("Lessons started", date: startedAt)
                }
                if let passedAt = assignment.passedAt {
                    progressionDate("Passed", date: passedAt)
                }
                if let availableAt = assignment.availableAt, assignment.srsStage < 9 {
                    progressionDate("Next review", date: availableAt)
                }
                if let burnedAt = assignment.burnedAt {
                    progressionDate("Burned", date: burnedAt)
                }
                if viewModel.supportsNativeResurrection {
                    Divider()
                    AppPrimaryButton(title: "Resurrect") {
                        isResurrectionConfirmationPresented = true
                    }
                    .disabled(!viewModel.canResurrect)
                    .accessibilityIdentifier("subject-detail-resurrect-native")
                    Text("Return this burned item to Apprentice without contacting the live account.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                } else if (assignment.burnedAt != nil || assignment.srsStage == 9),
                          let rawURL = viewModel.subject?.documentURL,
                          let subjectURL = URL(string: rawURL),
                          SubjectResurrectionHandoffPolicy.isAllowed(subjectURL) {
                    Divider()
                    SecureSubjectResurrectionHandoffButton(subjectURL: subjectURL)
                }

                SubjectResurrectionStatusView(state: viewModel.resurrectionState)
            } else if let message = viewModel.progressError {
                Text("Unable to load progression")
                    .font(.headline.weight(.semibold))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry") {
                    Task { await viewModel.retryProgress() }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("subject-detail-progress-retry")
            } else {
                Text("This subject is not yet unlocked in your account.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        }

        if viewModel.isStatisticsLoading {
            AppCard { ProgressView("Loading answer statistics...") }
        } else if let statistic = viewModel.reviewStatistic {
            AppCard {
                Text("Answered Correct")
                    .font(.headline.weight(.semibold))
                answerAccuracyRow("Combined", percentage: statistic.percentageCorrect)
                if let percentage = statistic.meaningPercentageCorrect {
                    answerAccuracyRow("Meaning", percentage: percentage)
                }
                if let percentage = statistic.readingPercentageCorrect {
                    answerAccuracyRow("Reading", percentage: percentage)
                }

                Divider()
                Text("Answer Streaks")
                    .font(.headline.weight(.semibold))
                answerStreakRow(
                    "Meaning",
                    current: statistic.meaningCurrentStreak,
                    longest: statistic.meaningMaxStreak
                )
                if statistic.readingCorrect + statistic.readingIncorrect > 0 {
                    answerStreakRow(
                        "Reading",
                        current: statistic.readingCurrentStreak,
                        longest: statistic.readingMaxStreak
                    )
                }
            }
        } else if let message = viewModel.statisticsError {
            AppCard {
                Text("Unable to load answer statistics")
                    .font(.headline.weight(.semibold))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry") {
                    Task { await viewModel.retryStatistics() }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("subject-detail-statistics-retry")
            }
        }
    }

    private func answerAccuracyRow(_ label: String, percentage: Int) -> some View {
        LabeledContent(label, value: "\(percentage)%")
            .font(.subheadline)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(label) answered correctly, \(percentage) percent")
            .accessibilityIdentifier("subject-detail-accuracy-\(label.lowercased())")
    }

    private func answerStreakRow(_ label: String, current: Int, longest: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.subheadline.weight(.semibold))
            HStack {
                LabeledContent("Current", value: "\(current)")
                LabeledContent("Longest", value: "\(longest)")
            }
            .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) streak, current \(current), longest \(longest)")
        .accessibilityIdentifier("subject-detail-streak-\(label.lowercased())")
    }

    private func progressionDate(_ label: String, date: Date) -> some View {
        LabeledContent(label) {
            Text(date, format: .dateTime.month(.abbreviated).day().year().hour().minute())
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private func studyMaterialSection(_ subject: SubjectSnapshot) -> some View {
        AppSectionTitle(icon: "note.text", text: "Your Study Material")
            .id(DetailSection.notes.rawValue)
        AppCard {
            if viewModel.isStudyMaterialLoading {
                ProgressView("Loading notes and synonyms...")
            } else {
                if viewModel.studyMaterialMutationState.shouldPresentStatus {
                    SubjectStudyMaterialMutationStatusView(viewModel: viewModel)
                    Divider()
                }

                if let material = viewModel.studyMaterial {
                    if let note = material.meaningNote, !note.isEmpty {
                        studyMaterialValue(title: "Meaning Note", value: note)
                    }
                    if subject.hasReadings, let note = material.readingNote, !note.isEmpty {
                        studyMaterialValue(title: "Reading Note", value: note)
                    }
                    if !material.meaningSynonyms.isEmpty {
                        studyMaterialValue(
                            title: "User Synonyms",
                            value: material.meaningSynonyms.joined(separator: " • ")
                        )
                    }
                } else if viewModel.studyMaterialError == nil {
                    Text("Add personal notes or a meaning synonym for this subject.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }

                if let message = viewModel.studyMaterialError {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(WKColor.error)
                    Button("Retry") {
                        Task { await viewModel.retryStudyMaterial() }
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("subject-detail-study-material-retry")
                }

                Button {
                    isStudyMaterialPresented = true
                } label: {
                    Label("Edit Study Material", systemImage: "square.and.pencil")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("subject-detail-study-material-button")
            }
        }
    }

    private func studyMaterialValue(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Text(value)
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var usagePatternsSection: some View {
        if viewModel.isUsagePatternsLoading {
            AppSectionTitle(icon: "square.grid.2x2.fill", text: "Patterns of Use")
            AppCard { ProgressView("Loading usage patterns...") }
        } else if let message = viewModel.usagePatternsError {
            AppSectionTitle(icon: "square.grid.2x2.fill", text: "Patterns of Use")
            AppCard {
                Text("Unable to load usage patterns")
                    .font(.headline.weight(.semibold))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry") {
                    Task { await viewModel.retryUsagePatterns() }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("subject-detail-patterns-retry")
            }
        } else if !viewModel.usagePatterns.isEmpty {
            AppSectionTitle(icon: "square.grid.2x2.fill", text: "Patterns of Use")
            AppCard {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(viewModel.usagePatterns.enumerated()), id: \.element.id) { index, pattern in
                            let isSelected = pattern.name == viewModel.selectedUsagePattern?.name
                            Button {
                                viewModel.selectUsagePattern(named: pattern.name)
                            } label: {
                                Text(pattern.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(
                                        isSelected ? appearance.accent.legibleForeground : appearance.accent
                                    )
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(isSelected ? appearance.accent : appearance.accent.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("subject-detail-pattern-\(index)")
                            .accessibilityValue(isSelected ? "Selected" : "Not selected")
                        }
                    }
                }

                if let pattern = viewModel.selectedUsagePattern {
                    Divider()
                    Text("Common Word Combinations")
                        .font(.headline.weight(.semibold))
                    ForEach(Array(pattern.combinations.enumerated()), id: \.element) { index, combination in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(combination.japanese)
                                .font(.headline)
                                .accessibilityIdentifier("subject-detail-pattern-combination-japanese-\(index)")
                            Text(combination.meaning)
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                .accessibilityIdentifier("subject-detail-pattern-combination-meaning-\(index)")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func relatedSection(
        title: String,
        icon: String,
        state: RelatedSubjectState,
        family: RelatedSubjectFamily,
        identifier: String
    ) -> some View {
        switch state {
        case .empty:
            EmptyView()
        case .loading:
            AppSectionTitle(icon: icon, text: title)
            AppCard {
                ProgressView("Loading \(title.lowercased())...")
                    .accessibilityIdentifier("\(identifier)-loading")
            }
        case .failed(let message):
            AppSectionTitle(icon: icon, text: title)
            AppCard {
                Text("Unable to load \(title.lowercased())")
                    .font(.headline.weight(.semibold))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry \(title)") {
                    Task { await viewModel.retryRelatedContent(family) }
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Reloads only this relationship section.")
                .accessibilityIdentifier("\(identifier)-retry")
            }
            .accessibilityIdentifier("\(identifier)-error")
        case .loaded(let items):
            AppSectionTitle(icon: icon, text: title)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: relatedCardMinimumWidth), spacing: 10)],
                spacing: 10
            ) {
                ForEach(items) { item in
                    if let related = item.subject {
                        if let makeDetailViewModel {
                            NavigationLink {
                                SubjectDetailView(
                                    viewModel: makeDetailViewModel(related.id),
                                    makeDetailViewModel: makeDetailViewModel,
                                    showsAdjacentNavigation: showsAdjacentNavigation
                                )
                            } label: {
                                SubjectResultCard(
                                    subject: related,
                                    displayedReading: related.primaryReading,
                                    usesDefinitionGlyphColor: true
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("\(identifier)-\(related.id)")
                        } else {
                            SubjectResultCard(
                                subject: related,
                                displayedReading: related.primaryReading,
                                usesDefinitionGlyphColor: true
                            )
                        }
                    } else {
                        unavailableRelatedSubjectCard(
                            item,
                            family: family,
                            identifier: identifier
                        )
                    }
                }
            }
        }
    }

    private var relatedCardMinimumWidth: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 140 : 100
    }

    private func componentRelationshipTitle(for subject: SubjectSnapshot) -> String {
        switch subject.object {
        case "kanji":
            return "Radical Combination"
        case "vocabulary", "kana_vocabulary":
            return "Kanji Composition"
        default:
            return "Component Subjects"
        }
    }

    private func unavailableRelatedSubjectCard(
        _ item: RelatedSubjectItem,
        family: RelatedSubjectFamily,
        identifier: String
    ) -> some View {
        AppCard {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text("Related subject unavailable")
                .font(.subheadline.weight(.semibold))
            Text("Subject #\(item.id) could not be loaded.")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button {
                Task { await viewModel.retryRelatedContent(family) }
            } label: {
                Text("Retry")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityHint("Reloads only this relationship section without leaving this detail.")
            .accessibilityIdentifier("\(identifier)-unavailable-retry-\(item.id)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifier)-unavailable-\(item.id)")
    }

    private func groupedReadings(_ subject: SubjectSnapshot) -> [(label: String, values: [String])] {
        var order: [String] = []
        var valuesByLabel: [String: [String]] = [:]
        for reading in subject.readings {
            let label = readingTypeLabel(reading.type, object: subject.object)
            if valuesByLabel[label] == nil { order.append(label) }
            valuesByLabel[label, default: []].append(reading.reading)
        }
        return order.map { ($0, valuesByLabel[$0] ?? []) }
    }

    private func readingTypeLabel(_ type: String?, object: String) -> String {
        guard object == "kanji", let type else { return "Primary" }
        switch type.lowercased() {
        case "onyomi": return "On’yomi"
        case "kunyomi": return "Kun’yomi"
        case "nanori": return "Nanori"
        default: return type.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private func auxiliaryMeaningLabel(_ type: String) -> String {
        switch type.lowercased() {
        case "whitelist": return "Accepted Alternative"
        case "blacklist": return "Not Accepted"
        case "warning": return "Answer Warning"
        default: return type.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

struct SubjectStudyMaterialEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let subject: SubjectSnapshot
    @ObservedObject var viewModel: SubjectDetailViewModel
    private let isAllowed: @MainActor () -> Bool

    @State private var draft: SubjectStudyMaterialEditorDraft

    init(
        subject: SubjectSnapshot,
        viewModel: SubjectDetailViewModel,
        isAllowed: @escaping @MainActor () -> Bool = { true }
    ) {
        self.subject = subject
        self.viewModel = viewModel
        self.isAllowed = isAllowed
        _draft = State(initialValue: SubjectStudyMaterialEditorDraft(
            material: viewModel.studyMaterial, frozen: viewModel.frozenStudyMaterialPayload
        ))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let attempt = viewModel.studyMaterialMutationState.attempt,
                   draft.differs(from: attempt, hasReadings: subject.hasReadings) {
                    Section {
                        sectionHeading("Your Unsaved Draft")
                        Text(
                            "Your draft is kept in these fields. Save Status shows a separate change; "
                                + "recovery actions apply only to that change."
                        )
                            .accessibilityIdentifier("subject-detail-separate-draft-notice")
                    }
                }
                Section {
                    sectionHeading("Meaning Note")
                    noteEditor($draft.meaningNote, identifier: "subject-detail-meaning-note-editor")
                }

                if subject.hasReadings {
                    Section {
                        sectionHeading("Reading Note")
                        noteEditor($draft.readingNote, identifier: "subject-detail-reading-note-editor")
                    }
                }

                Section {
                    sectionHeading("User Synonyms")
                    ForEach(draft.meaningSynonyms, id: \.self) { synonym in
                        HStack {
                            Text(synonym)
                            Spacer()
                            Button {
                                draft.meaningSynonyms.removeAll {
                                    $0.caseInsensitiveCompare(synonym) == .orderedSame
                                }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .disabled(viewModel.isStudyMaterialDraftLocked)
                            .accessibilityLabel("Remove \(synonym)")
                        }
                    }

                    if viewModel.isStudyMaterialDraftLocked {
                        LabeledContent(
                            "Unadded synonym", value: draft.synonymInput.isEmpty ? "None" : draft.synonymInput
                        )
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("subject-detail-synonym-field")
                    } else {
                        HStack {
                            TextField("Add meaning synonym", text: $draft.synonymInput)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .onSubmit(addSynonym)
                                .disabled(viewModel.isStudyMaterialDraftLocked)
                                .accessibilityIdentifier("subject-detail-synonym-field")
                            Button("Add", action: addSynonym)
                                .disabled(
                                    viewModel.isStudyMaterialDraftLocked ||
                                        draft.synonymInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                )
                                .accessibilityIdentifier("subject-detail-add-synonym-button")
                        }
                    }
                    Text("Meaning synonyms are accepted as correct lesson and review answers.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if viewModel.studyMaterialMutationState.shouldPresentStatus {
                    Section {
                        sectionHeading("Save Status")
                        SubjectStudyMaterialMutationStatusView(viewModel: viewModel, layout: .form)
                    }
                }

                if let message = viewModel.studyMaterialError {
                    Section {
                        Text(message)
                            .foregroundStyle(WKColor.error)
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if viewModel.canRetryStudyMaterialMutation ||
                    viewModel.canReconcileStudyMaterialMutation ||
                    viewModel.canCancelStudyMaterialMutation {
                    VStack(spacing: 0) {
                        Divider()
                        SubjectStudyMaterialMutationStatusView(viewModel: viewModel, layout: .actions)
                            .padding()
                    }
                    .background(.regularMaterial)
                }
            }
            .navigationTitle("Study Material")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(viewModel.isStudyMaterialSaving ? "Saving..." : "Save") {
                        Task {
                            guard isAllowed() else { return }
                            await viewModel.saveStudyMaterial(
                                meaningNote: draft.meaningNote,
                                readingNote: subject.hasReadings ? draft.readingNote : nil,
                                meaningSynonyms: draft.meaningSynonyms,
                                baseline: draft.baseline,
                                isAllowed: isAllowed
                            )
                            if viewModel.canDismissStudyMaterialEditorAfterSave { dismiss() }
                        }
                    }
                    .disabled(
                        viewModel.isStudyMaterialSaving ||
                            viewModel.isStudyMaterialDraftLocked || !isAllowed()
                    )
                    .accessibilityIdentifier("subject-detail-save-study-material-button")
                }
            }
        }
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func noteEditor(_ note: Binding<String>, identifier: String) -> some View {
        if viewModel.isStudyMaterialDraftLocked {
            let isEmpty = note.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            Text(isEmpty ? "No note" : note.wrappedValue)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                .accessibilityIdentifier(identifier)
        } else {
            TextEditor(text: note)
                .frame(minHeight: 96)
                .accessibilityIdentifier(identifier)
        }
    }

    private func addSynonym() {
        let trimmed = draft.synonymInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !draft.meaningSynonyms.contains(where: {
                  $0.caseInsensitiveCompare(trimmed) == .orderedSame
              }) else {
            draft.synonymInput = ""
            return
        }
        draft.meaningSynonyms.append(trimmed)
        draft.synonymInput = ""
    }
}

private struct SubjectStudyMaterialMutationStatusView: View {
    @ObservedObject var viewModel: SubjectDetailViewModel
    enum Layout { case card, form, actions }
    let layout: Layout
    @State private var isConfirmingCancellation = false

    init(viewModel: SubjectDetailViewModel, layout: Layout = .card) {
        self.viewModel = viewModel
        self.layout = layout
    }

    @ViewBuilder
    var body: some View {
        if case .rateLimited = viewModel.studyMaterialMutationState, layout != .form {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                statusContent
            }
        } else {
            statusContent
        }
    }

    @ViewBuilder
    private var statusContent: some View {
        switch layout {
        case .form: statusRows(formRows: true)
        case .actions: recoveryControls
        case .card: groupedStatusContent
        }
    }

    private var groupedStatusContent: some View {
        VStack(alignment: .leading, spacing: 10) { statusRows(formRows: false) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("subject-detail-study-material-mutation-status")
    }

    @ViewBuilder
    private func statusRows(formRows: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if case .pending = viewModel.studyMaterialMutationState {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: statusSymbol)
                    .accessibilityHidden(true)
            }
            Text(statusTitle)
                .font(.subheadline.weight(.semibold))
        }
        .accessibilityIdentifier(formRows
            ? "subject-detail-study-material-mutation-status"
            : "subject-detail-study-material-mutation-title")

        Text(statusMessage)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

        if let attempt = viewModel.studyMaterialMutationState.attempt {
            savedChangeSummary(attempt.payload, formRows: formRows)
        }

        if !formRows && (viewModel.canRetryStudyMaterialMutation ||
            viewModel.canReconcileStudyMaterialMutation ||
            viewModel.canCancelStudyMaterialMutation) {
            recoveryControls
        }
    }

    private var recoveryControls: some View {
        VStack(alignment: .leading, spacing: 8) { recoveryActions }
    }

    @ViewBuilder
    private var recoveryActions: some View {
        if viewModel.canRetryStudyMaterialMutation {
            Button {
                Task { await viewModel.retryStudyMaterialMutation() }
            } label: {
                Text(retryTitle)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("subject-detail-study-material-mutation-retry")
        }

        if viewModel.canReconcileStudyMaterialMutation {
            Button {
                Task { await viewModel.reconcileStudyMaterialMutation() }
            } label: {
                Text(viewModel.isStudyMaterialReconciling ? "Checking..." : "Check Status")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isStudyMaterialReconciling)
            .accessibilityIdentifier("subject-detail-study-material-mutation-reconcile")
        }

        if viewModel.canCancelStudyMaterialMutation {
            Button(role: .destructive) {
                isConfirmingCancellation = true
            } label: {
                Text("Cancel Change")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("subject-detail-study-material-mutation-cancel")
            .modifier(SubjectStudyMaterialMutationStatusModifier(
                isConfirmingCancellation: $isConfirmingCancellation, viewModel: viewModel
            ))
        }
    }

    @ViewBuilder
    private func savedChangeSummary(
        _ payload: SubjectStudyMaterialMutationPayload, formRows: Bool
    ) -> some View {
        if formRows {
            savedChangeRows(payload)
        } else {
            VStack(alignment: .leading, spacing: 6) { savedChangeRows(payload) }
        }
    }

    private func savedChangeRows(_ payload: SubjectStudyMaterialMutationPayload) -> some View {
        Group {
            Text("Change for This Save")
                .font(.caption.weight(.semibold))
            LabeledContent("Meaning Note", value: payload.meaningNote ?? "None")
                .accessibilityIdentifier("subject-detail-saved-change-meaning-note")
            LabeledContent("Reading Note", value: payload.readingNote ?? "None")
                .accessibilityIdentifier("subject-detail-saved-change-reading-note")
            LabeledContent(
                "Synonyms",
                value: payload.meaningSynonyms.isEmpty ? "None" : payload.meaningSynonyms.joined(separator: ", ")
            )
            .accessibilityIdentifier("subject-detail-saved-change-synonyms")
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var retryTitle: String {
        guard case .acceptedPendingCleanup = viewModel.studyMaterialMutationState else {
            return "Retry Save"
        }
        return "Finish Cleanup"
    }

    private var statusTitle: String {
        switch viewModel.studyMaterialMutationState {
        case .idle: "Ready"
        case .pending: "Saving Study Material"
        case .succeeded: "Study Material Saved"
        case .offline: "Save Not Sent"
        case .rateLimited: "Save Paused"
        case .retryable: "Save Ready to Retry"
        case .ambiguous: "Save Status Unknown"
        case .acceptedPendingCleanup: "Saved, Cleanup Pending"
        case .corruptLedger: "Saved Change Unavailable"
        case .failed: "Study Material Save Failed"
        }
    }

    private var statusMessage: String {
        switch viewModel.studyMaterialMutationState {
        case .idle:
            "No Study Material change is pending."
        case .pending:
            "The change shown below is frozen until this save finishes."
        case .succeeded:
            "The change shown below was saved once."
        case .offline:
            "The request did not leave this device. Retry or cancel the exact frozen change."
        case .rateLimited(_, let retryAt):
            "WaniKani asked the app to wait until \(retryAt.formatted(date: .omitted, time: .shortened))."
        case .retryable(_, let message):
            message
        case .ambiguous:
            "The request may have been accepted. Check status before retrying; cancellation is disabled."
        case .acceptedPendingCleanup:
            "The save was accepted. Finish local cleanup; the request will not be sent again."
        case .corruptLedger:
            "The local save record could not be trusted. No request will be retried."
        case .failed(let message):
            message
        }
    }

    private var statusSymbol: String {
        switch viewModel.studyMaterialMutationState {
        case .idle: "circle"
        case .pending: "clock.fill"
        case .succeeded: "checkmark.circle.fill"
        case .offline: "wifi.slash"
        case .rateLimited: "timer"
        case .retryable: "arrow.clockwise.circle.fill"
        case .ambiguous: "questionmark.circle.fill"
        case .acceptedPendingCleanup: "externaldrive.badge.checkmark"
        case .corruptLedger, .failed: "exclamationmark.triangle.fill"
        }
    }
}

private struct SubjectResurrectionStatusView: View {
    let state: SubjectDetailViewModel.ResurrectionState
    @AccessibilityFocusState private var focusedTone:
        SubjectResurrectionStatusPresentation.Tone?

    var body: some View {
        Group {
            if let presentation = SubjectResurrectionStatusPresentation(state: state) {
                switch presentation.tone {
                case .progress:
                    ProgressView(presentation.text)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(presentation.accessibilityLabel)
                        .accessibilityIdentifier(presentation.accessibilityIdentifier)
                        .accessibilityFocused($focusedTone, equals: .progress)
                case .success:
                    Text(presentation.text)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                        .accessibilityLabel(presentation.accessibilityLabel)
                        .accessibilityIdentifier(presentation.accessibilityIdentifier)
                        .accessibilityFocused($focusedTone, equals: .success)
                case .failure:
                    Text(presentation.text)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .accessibilityLabel(presentation.accessibilityLabel)
                        .accessibilityIdentifier(presentation.accessibilityIdentifier)
                        .accessibilityFocused($focusedTone, equals: .failure)
                }
            }
        }
        .onChange(of: state, initial: true) { _, state in
            focusedTone =
                SubjectResurrectionAccessibilityPolicy.focusTarget(
                    presentation: SubjectResurrectionStatusPresentation(state: state)
                )
        }
    }
}

private struct SubjectStudyMaterialMutationStatusModifier: ViewModifier {
    @Binding var isConfirmingCancellation: Bool
    @ObservedObject var viewModel: SubjectDetailViewModel

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Cancel this saved change?",
                isPresented: $isConfirmingCancellation
            ) {
                Button("Cancel Change", role: .destructive) {
                    Task { await viewModel.cancelStudyMaterialMutation() }
                }
                Button("Keep Change", role: .cancel) { }
            } message: {
                Text("The frozen notes and synonyms will be discarded. No request was accepted.")
            }
    }
}

private extension SubjectDetailViewModel.StudyMaterialMutationState {
    var shouldPresentStatus: Bool {
        guard case .idle = self else { return true }
        return false
    }
}
