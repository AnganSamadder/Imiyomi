import SwiftUI

@MainActor
struct SessionHistoryPanel: View {
    @State private var showingSavedWork = false
    @State private var showingReplayUnavailable = false
    @State private var lessonReplayPresentation: ReviewHistoryLessonReplayPresentation?
    // Retain the dismissed item until SwiftUI's interactive-dismiss callback.
    @State private var replayRetirementOwner: ReviewHistoryLessonReplayPresentation?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let records: [ReviewSessionViewModel.ReviewAttemptRecord]
    let cooldownRecords: [ReviewSessionViewModel.CooldownLastAnswer]
    @ObservedObject var reviewViewModel: ReviewSessionViewModel
    let presentationEffects: ReviewPresentationEffects
    var makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)? = nil
    var lessonReplayRouting: ReviewHistoryLessonReplayRouting?

    private var lessonReplayDecision: ReviewHistoryLessonReplayPolicy.Decision {
        ReviewHistoryLessonReplayPolicy.decision(
            records: records,
            presentationEffectsAllowed: presentationEffects.isAllowed,
            isComplete: reviewViewModel.state == .complete,
            isGenerationOpen: lessonReplayRouting?.isGenerationOpen() ?? false
        )
    }

    var body: some View {
        let visibleRecords = reviewViewModel.visibleHistoryRecords(records)
        let visibleCooldownRecords = reviewViewModel.isReviewingOffline ? [] : cooldownRecords
        NavigationStack {
            List {
                if lessonReplayDecision != .hidden {
                    Section {
                        Button("Redo Lessons", systemImage: "book.pages") {
                            presentLessonReplay()
                        }
                        .accessibilityIdentifier("review-history-redo-lessons")
                        .disabled(showingSavedWork || replayRetirementOwner != nil)
                    } footer: {
                        Text("Revisit lesson content for these answers without changing your WaniKani progress.")
                    }
                }
                if visibleRecords.isEmpty, visibleCooldownRecords.isEmpty {
                    Text("No attempts yet.")
                        .foregroundStyle(.secondary)
                } else if reviewViewModel.isReviewingOffline {
                    ForEach(visibleRecords.reversed()) { record in
                        historyAnswerLabel(record)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(historyAnswerDescription(record))
                            .accessibilityIdentifier("review-offline-history-answer")
                    }
                } else if !visibleRecords.isEmpty,
                          presentationEffects.isAllowed || reviewViewModel.state == .complete {
                    ForEach(visibleRecords.reversed()) { record in
                        NavigationLink {
                            ScrollView {
                                SubjectDetailsPanel(
                                    subject: record.subject,
                                    reviewViewModel: reviewViewModel,
                                    presentationEffects: presentationEffects,
                                    makeSubjectDetailViewModel: makeSubjectDetailViewModel
                                )
                                .padding()
                            }
                            .accessibilityIdentifier("review-history-subject-details")
                            .navigationTitle(record.subjectMeaning)
                            .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            historyAnswerLabel(record)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(
                            "review-history-item-\(record.assignmentID)-\(record.questionType.rawValue.lowercased())"
                        )
                        .accessibilityLabel(historyAnswerDescription(record))
                        .accessibilityValue(
                            reviewViewModel.shouldDisplaySRSIndicator
                                ? (record.srsTransitionText ?? "SRS update pending")
                                : "SRS update indicator hidden"
                        )
                        .accessibilityHint("Opens native subject details")
                    }
                } else {
                    ForEach(visibleCooldownRecords.reversed()) { record in
                        CooldownHistoryRow(
                            record: record,
                            displaysSRSIndicator: reviewViewModel.shouldDisplaySRSIndicator
                        )
                    }
                }
                Section {
                    Button("Saved Work") {
                        showingSavedWork = true
                        Task { await reviewViewModel.loadArchivedReviewWork() }
                    }
                    .accessibilityIdentifier("review-saved-work-button")
                    .disabled(replayRetirementOwner != nil)
                }
            }
            .navigationTitle("Last Answers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("review-history-done")
                }
            }
        }
        .sheet(isPresented: $showingSavedWork) {
            ReviewSavedWorkArchiveView(
                archives: reviewViewModel.archivedReviewWork,
                offlineReviews: reviewViewModel.savedOfflineReviewWork,
                offlineStudyAvailability: reviewViewModel.offlineStudyAvailability,
                errorMessage: reviewViewModel.archiveReadError,
                retry: { await reviewViewModel.loadArchivedReviewWork() },
                checkUnconfirmedReview: reviewViewModel.offlineStudyAvailability == .enabled && !reviewViewModel.isReviewingOffline
                    ? { id in await reviewViewModel.checkUnconfirmedOfflineReview(id: id) } : nil
            )
        }
        .sheet(item: $lessonReplayPresentation, onDismiss: {
            replayRetirementOwner?.retire()
            replayRetirementOwner = nil
        }, content: { presentation in
            ReviewHistoryLessonReplaySheet(presentation: presentation) {
                dismissLessonReplay()
            }
            .presentationDetents([.large])
        })
        .alert("Lesson replay unavailable", isPresented: $showingReplayUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("These answers include a subject type this version of the app cannot show as a lesson. "
                + "You can still open its History details.")
        }
        .onChange(of: lessonReplayRouting?.isGenerationOpen() ?? false) { _, isOpen in
            if !isOpen {
                dismissLessonReplay()
                showingReplayUnavailable = false
            }
        }
    }

    private func historyAnswerDescription(_ record: ReviewSessionViewModel.ReviewAttemptRecord) -> String {
        "\(record.characters), \(record.questionType.rawValue), \(record.userAnswer), " +
            (record.wasCorrect ? "correct" : "incorrect")
    }

    private func historyAnswerLabel(_ record: ReviewSessionViewModel.ReviewAttemptRecord) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(japanese: record.characters)
                    .font(.headline)
                Text(japanese: "\(record.questionType.rawValue): \(record.userAnswer)")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                if reviewViewModel.shouldDisplaySRSIndicator {
                    if let transition = record.srsTransitionText {
                        Text(transition)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    } else if !reviewViewModel.isReviewingOffline {
                        Text("SRS updates after the full review is saved")
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                }
            }
            Spacer()
            Image(systemName: record.wasCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(record.wasCorrect ? WKColor.success : WKColor.error)
        }
    }

    private func presentLessonReplay() {
        guard !showingSavedWork, replayRetirementOwner == nil else { return }
        switch lessonReplayDecision {
        case .hidden:
            return
        case .unavailable:
            showingReplayUnavailable = true
        case .available(let request):
            guard let presentation = lessonReplayRouting?.activate(
                request: request,
                onGenerationClosed: { dismissLessonReplay() }
            ) else { return }
            replayRetirementOwner = presentation
            lessonReplayPresentation = presentation
        }
    }

    private func dismissLessonReplay() {
        replayRetirementOwner?.retire()
        lessonReplayPresentation = nil
    }
}

/// Done sits outside the definition stack so it remains available while content
/// loads, after Finish, and at every depth of recursive subject navigation.
@MainActor
private struct ReviewHistoryLessonReplaySheet: View {
    let presentation: ReviewHistoryLessonReplayPresentation
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Redo Lessons")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done", action: onDone)
                    .accessibilityIdentifier("review-history-replay-done")
            }
            .padding()
            Divider()
            NavigationStack {
                LessonSessionView(
                    viewModel: presentation.viewModel,
                    onContentReplayPositionChanged: presentation.savePosition,
                    makeSubjectDetailViewModel: presentation.makeSubjectDetailViewModel
                )
            }
        }
    }
}

private struct CooldownHistoryRow: View {
    let record: ReviewSessionViewModel.CooldownLastAnswer
    let displaysSRSIndicator: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(japanese: record.characters)
                    .font(.headline)
                Text(japanese: "\(record.questionType.rawValue): \(record.userAnswer)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if displaysSRSIndicator, let transition = record.srsTransitionText {
                    Text(transition)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else if displaysSRSIndicator {
                    Text("SRS update pending")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
            Image(systemName: record.wasCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(record.wasCorrect ? WKColor.success : WKColor.error)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(
            "review-history-item-\(record.assignmentID)-\(record.questionType.rawValue.lowercased())"
        )
        .accessibilityLabel(
            "\(record.characters), \(record.questionType.rawValue), "
                + "\(record.userAnswer), \(record.wasCorrect ? "correct" : "incorrect")"
        )
        .accessibilityValue(
            displaysSRSIndicator
                ? (record.srsTransitionText ?? "SRS update pending")
                : "SRS update indicator hidden"
        )
    }
}
