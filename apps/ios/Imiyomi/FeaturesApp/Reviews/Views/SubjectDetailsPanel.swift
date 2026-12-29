import Foundation
import SwiftUI
import WaniKaniCore

/// The API supplies a whole-word reading, not per-character ruby alignment.
enum SubjectRelatedCardPresentation {
    static func accessibilityLabel(for subject: SubjectSnapshot) -> String {
        [subject.characters ?? subject.slug, vocabularyReading(for: subject), subject.primaryMeaning ?? subject.slug]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    static func vocabularyReading(for subject: SubjectSnapshot) -> String? {
        guard subject.object == "vocabulary",
              let characters = subject.characters,
              !characters.isEmpty,
              let reading = subject.readings.first(where: { $0.primary && $0.acceptedAnswer })
                ?? subject.readings.first(where: \.acceptedAnswer) else { return nil }
        let annotation = reading.reading.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !annotation.isEmpty, annotation != characters else { return nil }
        return annotation
    }
}

/// Enrichment currently describes the subject's primary reading only. Missing
/// or incompatible data must not become a guessed pronunciation claim.
@MainActor
enum SubjectReadingPitchPresentation {
    static func accents(
        for reading: String,
        primaryReading: String?,
        patterns: [PitchPattern]
    ) -> [Int] {
        guard let primaryReading else { return [] }
        let normalized = normalizedReading(reading)
        guard !normalized.isEmpty,
              normalized == normalizedReading(primaryReading),
              normalized.unicodeScalars.allSatisfy({
                  (0x3041...0x3096).contains($0.value) || $0.value == 0x30FC
              }) else { return [] }

        let moraCount = PitchAccentContourLayout.moras(from: normalized).count
        var ordered: [Int] = []
        for pattern in patterns where pattern.moraCount == moraCount {
            let values = pattern.pattern
                .split(separator: ",")
                .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            for value in values where (0...moraCount).contains(value) && !ordered.contains(value) {
                ordered.append(value)
            }
        }
        return ordered
    }

    private static func normalizedReading(_ reading: String) -> String {
        let hiragana = reading.applyingTransform(.hiraganaToKatakana, reverse: true) ?? reading
        return hiragana.precomposedStringWithCanonicalMapping
    }
}

/// The exact effect boundary owned by SubjectDetailsPanel. Every repository
/// load/write, enrichment call, and audio action in that panel passes through
/// this policy so a cooldown cannot reach a raw dependency.
@MainActor
final class ReviewSubjectDetailsEffectPolicy {
    private let presentationEffects: ReviewPresentationEffects

    init(presentationEffects: ReviewPresentationEffects) {
        self.presentationEffects = presentationEffects
    }

    var isAllowed: Bool { presentationEffects.isAllowed }

    @discardableResult
    func load(_ operation: @MainActor () async -> Void) async -> Bool {
        guard isAllowed, !Task.isCancelled else { return false }
        await operation()
        return isAllowed && !Task.isCancelled
    }

    @discardableResult
    func write(_ operation: @MainActor () async -> Void) async -> Bool {
        guard isAllowed, !Task.isCancelled else { return false }
        await operation()
        return isAllowed && !Task.isCancelled
    }

    func enrich(subject: SubjectSnapshot) async -> EnrichedDetail {
        guard isAllowed, !Task.isCancelled else { return .empty }
        let result = await presentationEffects.enrich(subject: subject)
        guard isAllowed, !Task.isCancelled else { return .empty }
        return result
    }

    func toggleAudio(url: URL) {
        presentationEffects.toggleIfAllowed(url: url)
    }
}

@MainActor
struct SubjectDetailsPanel: View {
    let prefetchedEnrichment: EnrichedDetail?
    let focusedQuestionType: ReviewSessionViewModel.QuestionType?
    let showsPronunciationAudio: Bool
    @State private var isExpanded = true
    @State private var isMeaningDetailsExpanded = true
    @State private var isReadingDetailsExpanded = true
    @State private var fetchedEnrichment: EnrichedDetail = .empty
    @State private var showsNotesEditor = false
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var audioService: AudioPlaybackService
    private let effectPolicy: ReviewSubjectDetailsEffectPolicy
    private let makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)?
    @ObservedObject private var reviewViewModel: ReviewSessionViewModel
    @StateObject private var detailsViewModel: SubjectDetailsViewModel
    private let maxInlinePitchPatterns = 1

    init(
        subject: SubjectSnapshot,
        reviewViewModel: ReviewSessionViewModel,
        prefetchedEnrichment: EnrichedDetail? = nil,
        initiallyExpanded: Bool = true,
        focusedQuestionType: ReviewSessionViewModel.QuestionType? = nil,
        showsPronunciationAudio: Bool = true,
        presentationEffects: ReviewPresentationEffects,
        makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)? = nil
    ) {
        self.prefetchedEnrichment = prefetchedEnrichment
        self.focusedQuestionType = focusedQuestionType
        self.showsPronunciationAudio = showsPronunciationAudio
        effectPolicy = ReviewSubjectDetailsEffectPolicy(
            presentationEffects: presentationEffects
        )
        self.makeSubjectDetailViewModel = makeSubjectDetailViewModel
        _reviewViewModel = ObservedObject(wrappedValue: reviewViewModel)
        _isExpanded = State(initialValue: initiallyExpanded)
        _isMeaningDetailsExpanded = State(initialValue: focusedQuestionType != .reading)
        _isReadingDetailsExpanded = State(initialValue: focusedQuestionType == .reading)
        _detailsViewModel = StateObject(
            wrappedValue: SubjectDetailsViewModel(subject: subject, reviewViewModel: reviewViewModel)
        )
    }

    private var displaySubject: SubjectSnapshot {
        detailsViewModel.subject
    }

    private var pronunciationRecordings: [PronunciationAudio] {
        PronunciationAudioSelector.playableRecordings(from: displaySubject.pronunciationAudios)
    }

    private var subjectTint: Color {
        WKColor.forSubjectType(displaySubject.object)
    }

    private var userSynonyms: [String] {
        detailsViewModel.studyMaterial?.meaningSynonyms ?? []
    }

    private var relatedAmalgamationsTitle: String {
        displaySubject.object == "radical" ? "Found In Kanji" : "Found In Vocabulary"
    }

    private var effectiveEnrichment: EnrichedDetail {
        let prefetched = prefetchedEnrichment ?? .empty
        return EnrichedDetail(
            pitchPatterns: fetchedEnrichment.pitchPatterns.isEmpty ? prefetched.pitchPatterns : fetchedEnrichment.pitchPatterns,
            strokeOrderSVG: fetchedEnrichment.strokeOrderSVG ?? prefetched.strokeOrderSVG
        )
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 16) {
                if displaySubject.object == "vocabulary", !detailsViewModel.relatedComponents.isEmpty {
                    subjectGridSection(title: "Kanji Composition", subjects: detailsViewModel.relatedComponents)
                }

                if focusedQuestionType != nil, displaySubject.hasReadings {
                    focusedReviewSections
                } else {
                    overviewSection
                    if effectPolicy.isAllowed { synonymSection }

                    if !displaySubject.partsOfSpeech.isEmpty {
                        partsOfSpeechSection
                    }

                    if let mnemonic = displaySubject.meaningMnemonic {
                        mnemonicSection(family: .meaning, text: mnemonic, hint: displaySubject.meaningHint)
                    }
                    if let mnemonic = displaySubject.readingMnemonic {
                        mnemonicSection(family: .reading, text: mnemonic, hint: displaySubject.readingHint)
                    }
                }

                if effectPolicy.isAllowed { notesSection }

                if !displaySubject.contextSentences.isEmpty {
                    contextSentencesSection
                }

                if displaySubject.object == "kanji", !detailsViewModel.relatedComponents.isEmpty {
                    subjectGridSection(title: "Radical Combination", subjects: detailsViewModel.relatedComponents)
                }

                if displaySubject.object == "kanji", !detailsViewModel.visuallySimilar.isEmpty {
                    subjectGridSection(title: "Visually Similar Kanji", subjects: detailsViewModel.visuallySimilar)
                }

                if !detailsViewModel.relatedAmalgamations.isEmpty {
                    subjectGridSection(title: relatedAmalgamationsTitle, subjects: detailsViewModel.relatedAmalgamations)
                }
            }
            .padding(.top, 8)
        } label: {
            Text("Details")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityIdentifier("review-item-info-button")
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onChange(of: isExpanded) { _, expanded in
            if expanded { reviewViewModel.cancelAutoAdvance() }
        }
        .task(id: reviewViewModel.presentationEffectsAllowed) {
            let didLoad = await effectPolicy.load {
                await detailsViewModel.load(
                    isAllowed: { effectPolicy.isAllowed },
                    makeStudyMaterialEditor: makeSubjectDetailViewModel
                )
            }
            guard didLoad else { return }
            let subject = displaySubject
            let enrichment = await effectPolicy.enrich(subject: subject)
            guard !Task.isCancelled, effectPolicy.isAllowed,
                  displaySubject.id == subject.id,
                  displaySubject.primaryReading == subject.primaryReading else { return }
            fetchedEnrichment = enrichment
        }
        .sheet(isPresented: $showsNotesEditor) {
            if let editor = detailsViewModel.studyMaterialEditor {
                ReviewNotesEditorSheet(
                    viewModel: editor,
                    isAllowed: { effectPolicy.isAllowed },
                    performSave: reviewViewModel.performStudyMaterialEditorSave,
                    reload: { await detailsViewModel.reloadStudyMaterialEditor(isAllowed: { effectPolicy.isAllowed }) }
                )
            }
        }
        .onChange(of: reviewViewModel.presentationEffectsAllowed) { _, allowed in
            if !allowed { showsNotesEditor = false }
        }
    }

    @ViewBuilder
    private var focusedReviewSections: some View {
        if focusedQuestionType == .reading {
            readingDetailsGroup
            meaningDetailsGroup
        } else {
            meaningDetailsGroup
            readingDetailsGroup
        }
    }

    private var meaningDetailsGroup: some View {
        DisclosureGroup(isExpanded: $isMeaningDetailsExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                meaningsSection(showsHeading: false)
                if effectPolicy.isAllowed { synonymSection }
                if !displaySubject.partsOfSpeech.isEmpty {
                    partsOfSpeechSection
                }
                if let mnemonic = displaySubject.meaningMnemonic {
                    mnemonicSection(
                        family: .meaning,
                        nested: true,
                        text: mnemonic,
                        hint: displaySubject.meaningHint
                    )
                }
            }
            .padding(.top, 8)
        } label: {
            Text(StudyContentLabels.title(for: .meaning, subjectObject: displaySubject.object))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityIdentifier("review-meaning-details")
        }
    }

    private var readingDetailsGroup: some View {
        DisclosureGroup(isExpanded: $isReadingDetailsExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                readingsSection(showsHeading: false)
                if effectPolicy.isAllowed,
                   showsPronunciationAudio,
                   !pronunciationRecordings.isEmpty {
                    audioSection
                }
                if let mnemonic = displaySubject.readingMnemonic {
                    mnemonicSection(
                        family: .reading,
                        nested: true,
                        text: mnemonic,
                        hint: displaySubject.readingHint
                    )
                }
            }
            .padding(.top, 8)
        } label: {
            Text("Reading")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityIdentifier("review-reading-details")
        }
    }

    // MARK: - Meanings

    @ViewBuilder
    private var overviewSection: some View {
        if displaySubject.object == "radical" {
            meaningsSection()
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    leftColumnSection.fixedSize(horizontal: true, vertical: true)
                    rightColumnSection.fixedSize(horizontal: true, vertical: true)
                }
                VStack(alignment: .leading, spacing: 16) {
                    leftColumnSection
                    rightColumnSection
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private var leftColumnSection: some View {
        meaningsSection()
    }

    private var rightColumnSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if displaySubject.hasReadings { readingsSection() }
            if effectPolicy.isAllowed,
               showsPronunciationAudio,
               !pronunciationRecordings.isEmpty {
                audioSection
            }
            if displaySubject.object == "kanji" {
                strokeOrderSection
            }
        }
    }

    private func meaningsSection(showsHeading: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsHeading {
                Text(StudyContentLabels.title(for: .meaning, subjectObject: displaySubject.object))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            ForEach(displaySubject.meanings.sorted { $0.primary && !$1.primary }, id: \.meaning) { meaning in
                VStack(alignment: .leading, spacing: 3) {
                    Text(meaning.meaning)
                        .font(meaning.primary ? .body.weight(.semibold) : .body)
                    if displaySubject.meanings.count > 1 || !meaning.acceptedAnswer {
                        Text(StudyContentLabels.answerRole(primary: meaning.primary, accepted: meaning.acceptedAnswer))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if !displaySubject.auxiliaryMeanings.isEmpty {
                let accepted = displaySubject.auxiliaryMeanings.filter { $0.type == "whitelist" }.map(\.meaning)
                if !accepted.isEmpty {
                    Text("Also accepted: \(accepted.joined(separator: ", "))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your Notes")
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if let note = detailsViewModel.studyMaterial?.meaningNote, !note.isEmpty {
                Text("Meaning Note").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(japanese: note).font(.subheadline)
            }
            if displaySubject.hasReadings, let note = detailsViewModel.studyMaterial?.readingNote, !note.isEmpty {
                Text("Reading Note").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(japanese: note).font(.subheadline)
            }
            if detailsViewModel.studyMaterialEditor != nil {
                Button {
                    guard effectPolicy.isAllowed else { return }
                    showsNotesEditor = true
                } label: {
                    Label("Edit Notes", systemImage: "square.and.pencil")
                        .font(.subheadline)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .accessibilityIdentifier("review-edit-notes")
            }
        }
    }

    @ViewBuilder
    private var synonymSection: some View {
        if let editor = detailsViewModel.studyMaterialEditor {
            ReviewSynonymsView(
                viewModel: editor,
                initialSynonyms: userSynonyms,
                isAllowed: { effectPolicy.isAllowed },
                performSave: reviewViewModel.performStudyMaterialEditorSave,
                showsRecovery: !showsNotesEditor,
                reload: { await detailsViewModel.reloadStudyMaterialEditor(isAllowed: { effectPolicy.isAllowed }) }
            )
            .id(displaySubject.id)
        } else {
            StudySynonymsView(synonyms: userSynonyms, identifiers: .review)
        }
    }

    // MARK: - Readings

    private func readingsSection(showsHeading: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsHeading {
                Text("Reading")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(StudyReadingGroup.make(from: displaySubject.readings)) { group in
                readingCategory(group: group)
            }
        }
    }

    @ViewBuilder
    private func readingCategory(group: StudyReadingGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title = group.title {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(group.readings.sorted { $0.reading.primary && !$1.reading.primary }) { presentation in
                let reading = presentation.reading
                let readingText = formattedReading(reading.reading, type: reading.type)
                let displayAccents = SubjectReadingPitchPresentation.accents(
                    for: reading.reading,
                    primaryReading: displaySubject.primaryReading,
                    patterns: effectiveEnrichment.pitchPatterns
                )
                let isBold = reading.primary
                let readingLabel = Text(japanese: readingText)
                    .font(isBold ? .body.weight(.semibold) : .body)
                Group {
                    if displayAccents.isEmpty {
                        readingLabel
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 8) {
                                readingLabel.fixedSize()
                                pitchAccentInline(reading: readingText, accents: displayAccents)
                            }
                            .fixedSize(horizontal: true, vertical: true)

                            VStack(alignment: .leading, spacing: 8) {
                                readingLabel.fixedSize(horizontal: false, vertical: true)
                                ViewThatFits(in: .horizontal) {
                                    pitchAccentInline(reading: readingText, accents: displayAccents)
                                    ScrollView(.horizontal) {
                                        pitchAccentInline(reading: readingText, accents: displayAccents)
                                            .padding(.bottom, 4)
                                    }
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityHint("Scroll horizontally to see the full pitch contour.")
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let status = presentation.statusLabel {
                    Text(status)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func pitchAccentInline(reading: String, accents: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(accents.prefix(maxInlinePitchPatterns)), id: \.self) { accent in
                PitchAccentContourView(
                    reading: reading,
                    accent: accent,
                    tint: subjectTint
                )
            }
        }
    }

    private var partsOfSpeechSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Word Type")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(displaySubject.partsOfSpeech.joined(separator: ", "))
                .font(.body)
        }
    }

    private func formattedReading(_ reading: String, type: String?) -> String {
        guard type?.lowercased() == "onyomi" else { return reading }
        return reading.applyingTransform(.hiraganaToKatakana, reverse: false) ?? reading
    }

    // MARK: - Mnemonics

    private func mnemonicSection(
        family: StudyContentFamily, nested: Bool = false, text: String, hint: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(StudyContentLabels.mnemonicTitle(
                for: family, subjectObject: displaySubject.object, nested: nested
            ))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            WKMarkupText(text: text)
            if let hint, !hint.isEmpty {
                DisclosureGroup("Hints") {
                    WKMarkupText(text: hint, font: .caption)
                        .padding(.top, 4)
                }
                .font(.caption)
            }
        }
        .accessibilityIdentifier(
            family == .meaning ? "review-meaning-mnemonic" : "review-reading-mnemonic"
        )
    }

    // MARK: - Context

    private var contextSentencesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Context Sentences")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(displaySubject.contextSentences, id: \.ja) { sentence in
                VStack(alignment: .leading, spacing: 2) {
                    Text(japanese: sentence.ja)
                        .font(.body)
                    Text(sentence.en)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Stroke Order

    @ViewBuilder
    private var strokeOrderSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Stroke Order")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if let svg = effectiveEnrichment.strokeOrderSVG,
               let character = (displaySubject.characters ?? displaySubject.slug).first,
               let source = StrokeOrderProvider.sourceURL(for: character) {
                KanjiStrokeAnimationView(svgString: svg)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 220, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    Text("""
                        [KanjiVG](https://kanjivg.tagaini.net/) © 2009–2026 Ulrich Apel. \
                        Imiyomi resized, centered, restyled and animated the paths. \
                        The original diagram and this adaptation are licensed under \
                        [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/).
                        """)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    Link("Original SVG and notices", destination: source)
                }
                .font(.caption)
                .frame(maxWidth: 220, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .disabled(!effectPolicy.isAllowed)
            } else {
                Text("Stroke order data unavailable.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Audio

    private var audioSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Pronunciation")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(pronunciationRecordings, id: \.url) { audio in
                if let url = URL(string: audio.url) {
                    Button {
                        effectPolicy.toggleAudio(url: url)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: audioService.isPlaying && audioService.currentURL == url
                                  ? "stop.circle.fill"
                                  : "play.circle.fill")
                            Text(audio.metadata?.voiceActorName ?? "Audio")
                                .font(.caption)
                        }
                    }
                    .buttonStyle(.plain)
                    .tint(subjectTint)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
            }
        }
    }

    // MARK: - Related subjects

    private func subjectGridSection(title: String, subjects: [SubjectSnapshot]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8)], spacing: 8) {
                ForEach(subjects) { related in
                    if let makeSubjectDetailViewModel, effectPolicy.isAllowed {
                        NavigationLink {
                            SubjectDetailView(
                                viewModel: makeSubjectDetailViewModel(related.id),
                                makeDetailViewModel: makeSubjectDetailViewModel,
                                showsAdjacentNavigation: false
                            )
                        } label: {
                            relatedSubjectTile(related)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("review-related-subject-\(related.id)")
                        .accessibilityHint("Opens the native subject definition. Swipe back to return to this review.")
                    } else {
                        relatedSubjectTile(related)
                    }
                }
            }
        }
    }

    private func relatedSubjectTile(_ related: SubjectSnapshot) -> some View {
        VStack(spacing: 2) {
            if let reading = SubjectRelatedCardPresentation.vocabularyReading(for: related) {
                Text(japanese: reading)
                    .font(.caption2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("review-related-reading-\(related.id)")
            }
            Text(japanese: related.characters ?? related.slug)
                .font(.headline)
                .frame(maxWidth: .infinity)
            Text(japanese: related.primaryMeaning ?? related.slug)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(WKColor.backgroundForSubjectType(related.object))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SubjectRelatedCardPresentation.accessibilityLabel(for: related))
    }

}

@MainActor
private struct ReviewSynonymsView: View {
    @ObservedObject var viewModel: SubjectDetailViewModel
    let initialSynonyms: [String]
    let isAllowed: @MainActor () -> Bool
    let performSave: @MainActor (StudyMaterialSaveAction) async -> Bool
    let showsRecovery: Bool
    let reload: @MainActor () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if viewModel.state == .loaded {
                SubjectStudySynonymsView(
                    viewModel: viewModel, identifiers: .review, isAllowed: isAllowed,
                    performSave: performSave, showsRecovery: showsRecovery
                )
            } else {
                StudySynonymsView(synonyms: initialSynonyms, identifiers: .review)
                switch viewModel.state {
                case .idle, .loading:
                    ProgressView("Loading synonyms…")
                case .failed, .unavailable:
                    Button("Reload Synonyms") {
                        Task { await reload() }
                    }
                    .buttonStyle(.bordered)
                case .loaded:
                    EmptyView()
                }
            }
        }
    }
}

@MainActor
private struct ReviewNotesEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: SubjectDetailViewModel
    let isAllowed: @MainActor () -> Bool
    let performSave: @MainActor (StudyMaterialSaveAction) async -> Bool
    let reload: @MainActor () async -> Void

    var body: some View {
        Group {
            if viewModel.state == .loaded, let subject = viewModel.subject, isAllowed() {
                SubjectNotesEditorView(
                    subject: subject, viewModel: viewModel, isAllowed: isAllowed, performSave: performSave
                )
            } else {
                NavigationStack {
                    VStack(spacing: 16) {
                        if viewModel.state == .idle || viewModel.state == .loading {
                            ProgressView("Loading notes…")
                        } else {
                            Text("Couldn’t load your notes.")
                            Button("Retry") {
                                Task { await reload() }
                            }
                            .disabled(!isAllowed())
                        }
                    }
                    .padding()
                    .navigationTitle("Notes")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                        }
                    }
                }
            }
        }
    }
}

/// Uses the same cell centers for the contour and its mora labels.
struct PitchAccentContourLayout {
    let moras: [String]
    let cellWidth: CGFloat

    var width: CGFloat { CGFloat(moras.count) * cellWidth }

    /// Every label keeps its intrinsic width, including combined kana and Dynamic Type.
    static func fitting(
        moras: [String], minimumCellWidth: CGFloat, labelWidths: [CGFloat], labelPadding: CGFloat
    ) -> Self {
        Self(moras: moras, cellWidth: max(minimumCellWidth, (labelWidths.max() ?? 0) + labelPadding))
    }

    func centerX(at index: Int) -> CGFloat {
        (CGFloat(index) + 0.5) * cellWidth
    }

    func isHigh(at index: Int, accent: Int) -> Bool {
        if accent == 1 { return index == 0 }
        return index > 0 && (accent == 0 || index < accent)
    }

    static func moras(from reading: String) -> [String] {
        let smallKana = Set("ゃゅょぁぃぅぇぉャュョァィゥェォゎヮ")
        var result: [String] = []
        for scalar in reading {
            let char = String(scalar)
            if smallKana.contains(scalar), let last = result.last {
                result[result.count - 1] = last + char
            } else {
                result.append(char)
            }
        }
        return result
    }
}

/// Measures intrinsic text and shares the same equal-width grid with the canvas.
private struct PitchAccentMoraLayout: Layout {
    let moras: [String]
    let minimumCellWidth: CGFloat
    let labelPadding: CGFloat
    let contourHeight: CGFloat
    let labelSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let metrics = measurements(for: subviews)
        return CGSize(width: metrics.grid.width, height: contourHeight + labelSpacing + metrics.labelHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let contour = subviews.first else { return }
        let grid = measurements(for: subviews).grid
        contour.place(
            at: bounds.origin, anchor: .topLeading,
            proposal: ProposedViewSize(width: grid.width, height: contourHeight)
        )
        for (index, label) in subviews.dropFirst().enumerated() {
            label.place(
                at: CGPoint(x: bounds.minX + grid.centerX(at: index), y: bounds.minY + contourHeight + labelSpacing),
                anchor: .top, proposal: .unspecified
            )
        }
    }

    private func measurements(for subviews: Subviews) -> (grid: PitchAccentContourLayout, labelHeight: CGFloat) {
        let labels = subviews.dropFirst().map { $0.sizeThatFits(.unspecified) }
        let grid = PitchAccentContourLayout.fitting(
            moras: moras, minimumCellWidth: minimumCellWidth,
            labelWidths: labels.map(\.width), labelPadding: labelPadding
        )
        return (grid, labels.map(\.height).max() ?? 0)
    }
}

private struct PitchAccentContourView: View {
    let reading: String
    let accent: Int
    let tint: Color

    @ScaledMetric(relativeTo: .caption2) private var step: CGFloat = 24
    @ScaledMetric(relativeTo: .caption2) private var highY: CGFloat = 4
    @ScaledMetric(relativeTo: .caption2) private var lowY: CGFloat = 13
    @ScaledMetric(relativeTo: .caption2) private var dotRadius: CGFloat = 2.7
    @ScaledMetric(relativeTo: .caption2) private var labelSpacing: CGFloat = 5
    @ScaledMetric(relativeTo: .caption2) private var labelPadding: CGFloat = 6

    var body: some View {
        let moras = PitchAccentContourLayout.moras(from: reading)
        PitchAccentMoraLayout(
            moras: moras, minimumCellWidth: step, labelPadding: labelPadding,
            contourHeight: lowY + dotRadius, labelSpacing: labelSpacing
        ) {
            Canvas { context, size in
                let layout = PitchAccentContourLayout(
                    moras: moras, cellWidth: size.width / CGFloat(max(moras.count, 1))
                )
                let points = moras.indices.map { index in
                    CGPoint(x: layout.centerX(at: index), y: layout.isHigh(at: index, accent: accent) ? highY : lowY)
                }
                guard !points.isEmpty else { return }

                let contourPath = contourPath(for: points, cellWidth: layout.cellWidth)
                context.stroke(
                    contourPath,
                    with: .color(tint.opacity(0.98)),
                    style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round)
                )

                for point in points {
                    let dotRect = CGRect(
                        x: point.x - dotRadius,
                        y: point.y - dotRadius,
                        width: dotRadius * 2,
                        height: dotRadius * 2
                    )
                    context.fill(Path(ellipseIn: dotRect), with: .color(tint.opacity(0.98)))
                }
            }

            ForEach(Array(moras.enumerated()), id: \.offset) { _, mora in
                Text(japanese: mora)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pitch accent for \(reading): \(accent)")
        .accessibilityIdentifier("review-pitch-contour-\(reading)-\(accent)")
    }

    private func contourPath(for points: [CGPoint], cellWidth: CGFloat) -> Path {
        var path = Path()
        guard let first = points.first else { return path }

        let leftGuideX = max(0, first.x - cellWidth * 0.4)
        path.move(to: CGPoint(x: leftGuideX, y: first.y))
        path.addLine(to: first)

        var previous = first
        for current in points.dropFirst() {
            if abs(previous.y - current.y) < .ulpOfOne {
                path.addLine(to: current)
            } else {
                // Keep diagonal transitions at exactly 45° by using equal run/rise.
                let rise = current.y - previous.y
                let diagonalRun = abs(rise)
                let diagonalStartX = max(previous.x, current.x - diagonalRun)

                if diagonalStartX > previous.x {
                    path.addLine(to: CGPoint(x: diagonalStartX, y: previous.y))
                }

                path.addLine(to: CGPoint(x: diagonalStartX + diagonalRun, y: current.y))
            }
            previous = current
        }

        if let last = points.last {
            path.addLine(to: CGPoint(x: last.x + cellWidth * 0.45, y: last.y))
        }

        return path
    }

}

// MARK: - Native Stroke Animation

private struct KanjiStrokePathModel: Identifiable {
    let id: Int
    let path: Path
    let length: CGFloat
}

private struct KanjiStrokeAnimationView: View {
    private struct StrokeTiming {
        let start: TimeInterval
        let duration: TimeInterval
        var end: TimeInterval { start + duration }
    }

    private let strokes: [KanjiStrokePathModel]
    private let timings: [StrokeTiming]
    private let totalDuration: TimeInterval
    private let strokeWidth: CGFloat
    private let viewBoxSize: CGFloat = Self.defaultViewBoxSize
    private static let defaultViewBoxSize: CGFloat = 109

    @State private var isPlaying = false
    @State private var animationStart = Date()
    @State private var pausedPosition: TimeInterval
    @State private var animationTask: Task<Void, Never>?

    init(svgString: String) {
        let rawModels = StrokeOrderSVGExtractor.makeStrokeModels(from: svgString)
        let models = Self.centeredStrokeModels(rawModels, in: Self.defaultViewBoxSize)
        self.strokes = models
        self.strokeWidth = models.count > 16 ? 4 : 5

        let speed: CGFloat = 150
        let gap: TimeInterval = 0.25
        let freeze: TimeInterval = 1

        var builtTimings: [StrokeTiming] = []
        builtTimings.reserveCapacity(models.count)

        var cursor: TimeInterval = 0
        for model in models {
            let duration = max(TimeInterval(model.length / speed), 0.08)
            builtTimings.append(StrokeTiming(start: cursor, duration: duration))
            cursor += duration + gap
        }

        if !builtTimings.isEmpty {
            cursor -= gap
            cursor += freeze
        }

        let finalDuration = max(cursor, 0)
        self.timings = builtTimings
        self.totalDuration = finalDuration
        _pausedPosition = State(initialValue: finalDuration)
    }

    private static func centeredStrokeModels(
        _ models: [KanjiStrokePathModel],
        in side: CGFloat
    ) -> [KanjiStrokePathModel] {
        guard !models.isEmpty else { return [] }

        var unionBounds = CGRect.null
        for model in models {
            unionBounds = unionBounds.union(model.path.boundingRect)
        }

        guard !unionBounds.isNull, unionBounds.width > 0, unionBounds.height > 0 else {
            return models
        }

        let inset: CGFloat = 6
        let availableSide = max(side - (inset * 2), 1)
        let scale = min(availableSide / unionBounds.width, availableSide / unionBounds.height)
        let scaledWidth = unionBounds.width * scale
        let scaledHeight = unionBounds.height * scale
        let offsetX = ((side - scaledWidth) / 2) - (unionBounds.minX * scale)
        let offsetY = ((side - scaledHeight) / 2) - (unionBounds.minY * scale)
        var transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: offsetX, ty: offsetY)

        return models.map { model in
            guard let transformedPath = model.path.cgPath.copy(using: &transform) else {
                return model
            }
            return KanjiStrokePathModel(
                id: model.id,
                path: Path(transformedPath),
                length: max(model.length * scale, 1)
            )
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isPlaying)) { timeline in
            GeometryReader { proxy in
                let elapsed = playbackPosition(at: timeline.date)
                let side = min(proxy.size.width, proxy.size.height)
                let scale = side / viewBoxSize

                ZStack {
                    if isPlaying {
                        ForEach(strokes) { stroke in
                            stroke.path
                                .stroke(
                                    Color.white.opacity(0.2),
                                    style: StrokeStyle(
                                        lineWidth: strokeWidth,
                                        lineCap: .round,
                                        lineJoin: .round
                                    )
                                )
                        }

                        ForEach(Array(strokes.enumerated()), id: \.offset) { index, stroke in
                            let trim = trimProgress(for: index, elapsed: elapsed)
                            if trim > 0 {
                                stroke.path
                                    .trim(from: 0, to: trim)
                                    .stroke(
                                        Color.white,
                                        style: StrokeStyle(
                                            lineWidth: strokeWidth,
                                            lineCap: .round,
                                            lineJoin: .round
                                        )
                                    )
                            }
                        }
                    } else {
                        ForEach(strokes) { stroke in
                            stroke.path
                                .stroke(
                                    Color.white,
                                    style: StrokeStyle(
                                        lineWidth: strokeWidth,
                                        lineCap: .round,
                                        lineJoin: .round
                                    )
                                )
                        }
                    }
                }
                .frame(width: viewBoxSize, height: viewBoxSize)
                .scaleEffect(scale)
                .frame(width: side, height: side, alignment: .center)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .onTapGesture {
                    startOneShotAnimation()
                }
            }
        }
        .background(Color(.tertiarySystemBackground))
        .contentShape(Rectangle())
        .onDisappear {
            animationTask?.cancel()
            animationTask = nil
            isPlaying = false
            pausedPosition = totalDuration
        }
    }

    private func playbackPosition(at date: Date) -> TimeInterval {
        guard totalDuration > 0 else { return 0 }
        if isPlaying {
            return min(max(date.timeIntervalSince(animationStart), 0), totalDuration)
        }
        return pausedPosition
    }

    private func trimProgress(for index: Int, elapsed: TimeInterval) -> CGFloat {
        guard timings.indices.contains(index) else { return 0 }
        let timing = timings[index]
        if elapsed <= timing.start { return 0 }
        if elapsed >= timing.end { return 1 }
        return CGFloat((elapsed - timing.start) / timing.duration)
    }

    private func startOneShotAnimation() {
        guard totalDuration > 0 else { return }
        animationTask?.cancel()
        pausedPosition = 0
        animationStart = Date()
        isPlaying = true

        animationTask = Task { @MainActor in
            let nanos = UInt64(totalDuration * 1_000_000_000)
            if nanos > 0 {
                try? await Task.sleep(nanoseconds: nanos)
            }
            guard !Task.isCancelled else { return }
            isPlaying = false
            pausedPosition = totalDuration
            animationTask = nil
        }
    }
}

private enum StrokeOrderSVGExtractor {
    static func makeStrokeModels(from svgString: String) -> [KanjiStrokePathModel] {
        let pathData = strokePathData(from: svgString)
        return pathData.enumerated().compactMap { index, d in
            var parser = SVGPathParser(pathData: d)
            let cgPath = parser.parse()
            guard !cgPath.isEmpty else { return nil }

            let length = max(cgPath.approximateLength(), 1)
            return KanjiStrokePathModel(
                id: index,
                path: Path(cgPath),
                length: length
            )
        }
    }

    private static func strokePathData(from svgString: String) -> [String] {
        let strokePaths = capture(
            pattern: #"<path[^>]*id=['"][^'"]*-s\d+[^'"]*['"][^>]*d=['"]([^'"]+)['"][^>]*>"#,
            in: svgString
        )
        if !strokePaths.isEmpty {
            return strokePaths
        }

        return capture(
            pattern: #"<path[^>]*d=['"]([^'"]+)['"][^>]*>"#,
            in: svgString
        )
    }

    private static func capture(pattern: String, in input: String) -> [String] {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else {
            return []
        }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        let matches = regex.matches(in: input, options: [], range: range)
        return matches.compactMap { match in
            guard match.numberOfRanges > 1,
                  let captureRange = Range(match.range(at: 1), in: input) else {
                return nil
            }
            return String(input[captureRange])
        }
    }
}

private struct SVGPathParser {
    private let characters: [Character]
    private var index = 0
    private var previousCommand: Character?
    private var currentPoint = CGPoint.zero
    private var subpathStart = CGPoint.zero
    private var lastCubicControl: CGPoint?
    private var lastQuadControl: CGPoint?

    init(pathData: String) {
        self.characters = Array(pathData)
    }

    mutating func parse() -> CGPath {
        let path = CGMutablePath()

        while true {
            skipSeparators()
            guard index < characters.count else { break }

            let command: Character
            if characters[index].isLetter {
                command = characters[index]
                previousCommand = command
                index += 1
            } else if let previousCommand {
                command = previousCommand
            } else {
                break
            }

            switch command {
            case "M", "m":
                parseMove(path: path, relative: command == "m")
                lastCubicControl = nil
                lastQuadControl = nil
            case "L", "l":
                parseLine(path: path, relative: command == "l")
                lastCubicControl = nil
                lastQuadControl = nil
            case "H", "h":
                parseHorizontal(path: path, relative: command == "h")
                lastCubicControl = nil
                lastQuadControl = nil
            case "V", "v":
                parseVertical(path: path, relative: command == "v")
                lastCubicControl = nil
                lastQuadControl = nil
            case "C", "c":
                parseCubic(path: path, relative: command == "c")
                lastQuadControl = nil
            case "S", "s":
                parseSmoothCubic(path: path, relative: command == "s")
                lastQuadControl = nil
            case "Q", "q":
                parseQuadratic(path: path, relative: command == "q")
                lastCubicControl = nil
            case "T", "t":
                parseSmoothQuadratic(path: path, relative: command == "t")
                lastCubicControl = nil
            case "A", "a":
                parseArcAsLine(path: path, relative: command == "a")
                lastCubicControl = nil
                lastQuadControl = nil
            case "Z", "z":
                path.closeSubpath()
                currentPoint = subpathStart
                lastCubicControl = nil
                lastQuadControl = nil
            default:
                previousCommand = nil
            }
        }

        return path
    }

    private mutating func parseMove(path: CGMutablePath, relative: Bool) {
        var isFirst = true
        while let point = readPoint() {
            let resolved = resolve(point: point, relative: relative)
            if isFirst {
                path.move(to: resolved)
                subpathStart = resolved
                isFirst = false
            } else {
                path.addLine(to: resolved)
            }
            currentPoint = resolved
        }
    }

    private mutating func parseLine(path: CGMutablePath, relative: Bool) {
        while let point = readPoint() {
            let resolved = resolve(point: point, relative: relative)
            path.addLine(to: resolved)
            currentPoint = resolved
        }
    }

    private mutating func parseHorizontal(path: CGMutablePath, relative: Bool) {
        while let value = readCGFloat() {
            let x = relative ? currentPoint.x + value : value
            let resolved = CGPoint(x: x, y: currentPoint.y)
            path.addLine(to: resolved)
            currentPoint = resolved
        }
    }

    private mutating func parseVertical(path: CGMutablePath, relative: Bool) {
        while let value = readCGFloat() {
            let y = relative ? currentPoint.y + value : value
            let resolved = CGPoint(x: currentPoint.x, y: y)
            path.addLine(to: resolved)
            currentPoint = resolved
        }
    }

    private mutating func parseCubic(path: CGMutablePath, relative: Bool) {
        while let control1 = readPoint(),
              let control2 = readPoint(),
              let end = readPoint() {
            let c1 = resolve(point: control1, relative: relative)
            let c2 = resolve(point: control2, relative: relative)
            let resolvedEnd = resolve(point: end, relative: relative)
            path.addCurve(to: resolvedEnd, control1: c1, control2: c2)
            currentPoint = resolvedEnd
            lastCubicControl = c2
        }
    }

    private mutating func parseSmoothCubic(path: CGMutablePath, relative: Bool) {
        while let control2 = readPoint(),
              let end = readPoint() {
            let control1: CGPoint
            if let lastCubicControl {
                control1 = reflected(point: lastCubicControl, around: currentPoint)
            } else {
                control1 = currentPoint
            }

            let c2 = resolve(point: control2, relative: relative)
            let resolvedEnd = resolve(point: end, relative: relative)
            path.addCurve(to: resolvedEnd, control1: control1, control2: c2)
            currentPoint = resolvedEnd
            lastCubicControl = c2
        }
    }

    private mutating func parseQuadratic(path: CGMutablePath, relative: Bool) {
        while let control = readPoint(),
              let end = readPoint() {
            let c = resolve(point: control, relative: relative)
            let resolvedEnd = resolve(point: end, relative: relative)
            path.addQuadCurve(to: resolvedEnd, control: c)
            currentPoint = resolvedEnd
            lastQuadControl = c
        }
    }

    private mutating func parseSmoothQuadratic(path: CGMutablePath, relative: Bool) {
        while let end = readPoint() {
            let control: CGPoint
            if let lastQuadControl {
                control = reflected(point: lastQuadControl, around: currentPoint)
            } else {
                control = currentPoint
            }
            let resolvedEnd = resolve(point: end, relative: relative)
            path.addQuadCurve(to: resolvedEnd, control: control)
            currentPoint = resolvedEnd
            lastQuadControl = control
        }
    }

    private mutating func parseArcAsLine(path: CGMutablePath, relative: Bool) {
        while let _ = readCGFloat(),
              let _ = readCGFloat(),
              let _ = readCGFloat(),
              let _ = readCGFloat(),
              let _ = readCGFloat(),
              let x = readCGFloat(),
              let y = readCGFloat() {
            let resolved = relative
                ? CGPoint(x: currentPoint.x + x, y: currentPoint.y + y)
                : CGPoint(x: x, y: y)
            path.addLine(to: resolved)
            currentPoint = resolved
        }
    }

    private func reflected(point: CGPoint, around center: CGPoint) -> CGPoint {
        CGPoint(x: center.x * 2 - point.x, y: center.y * 2 - point.y)
    }

    private func resolve(point: CGPoint, relative: Bool) -> CGPoint {
        guard relative else { return point }
        return CGPoint(x: currentPoint.x + point.x, y: currentPoint.y + point.y)
    }

    private mutating func readPoint() -> CGPoint? {
        guard let x = readCGFloat(), let y = readCGFloat() else { return nil }
        return CGPoint(x: x, y: y)
    }

    private mutating func readCGFloat() -> CGFloat? {
        skipSeparators()
        guard index < characters.count else { return nil }

        let start = index
        var hasDigits = false

        if characters[index] == "+" || characters[index] == "-" {
            index += 1
        }

        while index < characters.count, characters[index].isNumber {
            hasDigits = true
            index += 1
        }

        if index < characters.count, characters[index] == "." {
            index += 1
            while index < characters.count, characters[index].isNumber {
                hasDigits = true
                index += 1
            }
        }

        guard hasDigits else {
            index = start
            return nil
        }

        if index < characters.count, characters[index] == "e" || characters[index] == "E" {
            let exponentStart = index
            index += 1
            if index < characters.count, characters[index] == "+" || characters[index] == "-" {
                index += 1
            }
            var hasExponentDigits = false
            while index < characters.count, characters[index].isNumber {
                hasExponentDigits = true
                index += 1
            }
            if !hasExponentDigits {
                index = exponentStart
            }
        }

        let token = String(characters[start..<index])
        guard let value = Double(token) else {
            index = start
            return nil
        }
        return CGFloat(value)
    }

    private mutating func skipSeparators() {
        while index < characters.count {
            let char = characters[index]
            if char == " " || char == "," || char == "\n" || char == "\r" || char == "\t" {
                index += 1
            } else {
                break
            }
        }
    }
}

private extension CGPath {
    func approximateLength(samplesPerCurve: Int = 20) -> CGFloat {
        var totalLength: CGFloat = 0
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero

        forEach { element in
            switch element.type {
            case .moveToPoint:
                current = element.points[0]
                subpathStart = current
            case .addLineToPoint:
                let next = element.points[0]
                totalLength += current.distance(to: next)
                current = next
            case .addQuadCurveToPoint:
                let control = element.points[0]
                let end = element.points[1]
                var previous = current
                for step in 1...samplesPerCurve {
                    let t = CGFloat(step) / CGFloat(samplesPerCurve)
                    let point = CGPoint.quadraticBezier(t: t, p0: current, p1: control, p2: end)
                    totalLength += previous.distance(to: point)
                    previous = point
                }
                current = end
            case .addCurveToPoint:
                let control1 = element.points[0]
                let control2 = element.points[1]
                let end = element.points[2]
                var previous = current
                for step in 1...samplesPerCurve {
                    let t = CGFloat(step) / CGFloat(samplesPerCurve)
                    let point = CGPoint.cubicBezier(
                        t: t,
                        p0: current,
                        p1: control1,
                        p2: control2,
                        p3: end
                    )
                    totalLength += previous.distance(to: point)
                    previous = point
                }
                current = end
            case .closeSubpath:
                totalLength += current.distance(to: subpathStart)
                current = subpathStart
            @unknown default:
                break
            }
        }

        return totalLength
    }

    func forEach(_ body: @escaping (CGPathElement) -> Void) {
        let callbackInfo = CGPathCallbackBox(body)
        let info = Unmanaged.passRetained(callbackInfo)
        apply(info: info.toOpaque()) { info, element in
            guard let info else { return }
            let callbackInfo = Unmanaged<CGPathCallbackBox>.fromOpaque(info).takeUnretainedValue()
            callbackInfo.callback(element.pointee)
        }
        info.release()
    }
}

private final class CGPathCallbackBox {
    let callback: (CGPathElement) -> Void

    init(_ callback: @escaping (CGPathElement) -> Void) {
        self.callback = callback
    }
}

private extension CGPoint {
    func distance(to point: CGPoint) -> CGFloat {
        let dx = point.x - x
        let dy = point.y - y
        return sqrt(dx * dx + dy * dy)
    }

    static func quadraticBezier(t: CGFloat, p0: CGPoint, p1: CGPoint, p2: CGPoint) -> CGPoint {
        let oneMinusT = 1 - t
        let x = oneMinusT * oneMinusT * p0.x + 2 * oneMinusT * t * p1.x + t * t * p2.x
        let y = oneMinusT * oneMinusT * p0.y + 2 * oneMinusT * t * p1.y + t * t * p2.y
        return CGPoint(x: x, y: y)
    }

    static func cubicBezier(t: CGFloat, p0: CGPoint, p1: CGPoint, p2: CGPoint, p3: CGPoint) -> CGPoint {
        let oneMinusT = 1 - t
        let x = oneMinusT * oneMinusT * oneMinusT * p0.x
            + 3 * oneMinusT * oneMinusT * t * p1.x
            + 3 * oneMinusT * t * t * p2.x
            + t * t * t * p3.x
        let y = oneMinusT * oneMinusT * oneMinusT * p0.y
            + 3 * oneMinusT * oneMinusT * t * p1.y
            + 3 * oneMinusT * t * t * p2.y
            + t * t * t * p3.y
        return CGPoint(x: x, y: y)
    }
}
