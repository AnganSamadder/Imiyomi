import SwiftUI
import WaniKaniCore

/// Checking an interval can make a new review available while retaining the saved answer.
struct ReviewSavedWorkArchiveView: View {
    let archives: [ReviewRecoveryQuarantine]
    let offlineReviews: [OfflineReviewCompletion]
    let offlineStudyAvailability: OfflineStudyAvailability
    let errorMessage: String?
    let load: () async -> Void
    let checkUnconfirmedReview: @MainActor (OfflineReviewCompletion) -> (() async -> String)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var isLoading = true
    @State private var checkingReviewID: UUID?
    @State private var checkMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if isLoading {
                    ProgressView("Loading saved work…")
                        .accessibilityIdentifier("review-saved-work-loading")
                } else if let errorMessage {
                    Section {
                        Text(errorMessage)
                        if !archives.isEmpty || !offlineReviews.isEmpty {
                            Text("Showing the last records Imiyomi could read. Their status may have changed.")
                        }
                        Button("Retry loading") { isLoading = true }
                            .disabled(checkingReviewID != nil)
                            .accessibilityHint("Reads saved work again without submitting any answers")
                    }
                } else if archives.isEmpty && offlineReviews.isEmpty {
                    Text("No archived review work.")
                }
                if !isLoading {
                    ForEach(offlineReviews.sorted { $0.payload.createdAt > $1.payload.createdAt }) { completion in
                        offlineReview(completion)
                    }
                    ForEach(archives.sorted { $0.quarantinedAt > $1.quarantinedAt }) { archive in
                        archivedSession(archive)
                    }
                }
            }
            .navigationTitle("Saved Work")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .tint(Color.primary)
                }
            }
            .accessibilityIdentifier("review-saved-work-list")
            .task(id: isLoading) {
                guard isLoading else { return }
                await load()
                if !Task.isCancelled { isLoading = false }
            }
            .alert("Review status", isPresented: Binding(
                get: { checkMessage != nil }, set: { if !$0 { checkMessage = nil } }
            )) {
                Button("OK", role: .cancel) { checkMessage = nil }
            } message: {
                Text(checkMessage ?? "")
            }
        }
    }

    private func offlineReview(_ completion: OfflineReviewCompletion) -> some View {
        let check = checkUnconfirmedReview(completion)
        let status = ReviewSavedWorkStatus.offline(
            completion.syncStatus, availability: offlineStudyAvailability,
            checkAvailable: check != nil && errorMessage == nil
        )
        let subject = completion.attempts.last?.characters ?? "Subject \(completion.interval.subjectID)"
        return Section {
            summary(status, subject: subject)
            if status == .unconfirmed(canCheck: true), let check {
                Button(checkingReviewID == completion.id ? "Checking…" : "Check Status") {
                    checkingReviewID = completion.id
                    Task {
                        checkMessage = await check()
                        checkingReviewID = nil
                    }
                }
                .disabled(isLoading || checkingReviewID != nil)
                .accessibilityValue(subject)
                .accessibilityHint("Checks whether this card is due without resending your answer")
            }
            if completion.attempts.isEmpty {
                Text("No individual answers were saved.")
            } else {
                NavigationLink {
                    List {
                        Section {
                            answers(completion.attempts)
                        } footer: {
                            Text("The text you type stays out of review submissions.")
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                    }
                    .accessibilityIdentifier("review-saved-work-detail")
                    .navigationTitle("Local Answers")
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    Text("View local answers")
                }
                .disabled(checkingReviewID != nil)
                .accessibilityIdentifier("review-saved-offline-answers")
                .accessibilityValue(subject)
                .accessibilityHint("Shows your answers and grades on this device without submitting them")
            }
        } header: {
            Text("Completed offline · \(completion.payload.createdAt.formatted())")
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
    }

    private func summary(_ status: ReviewSavedWorkStatus, subject: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(japanese: subject)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(status.title)
                .font(.subheadline.weight(.semibold))
            Text(status.guidance)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
    }

    private func archivedSession(_ archive: ReviewRecoveryQuarantine) -> some View {
        let session = ReviewSavedWorkSession(archive)
        return Section {
            if archive.deferredThrough == nil {
                Text(archive.reason)
            }
            ForEach(archive.selections, id: \.assignmentID) { selection in
                let id = selection.assignmentID
                let attempt = session.snapshot?.attemptHistory.last { $0.assignmentID == id }
                summary(session.status(for: id), subject: attempt?.characters ?? "Assignment \(id)")
            }
            NavigationLink {
                originalSession(session)
            } label: {
                Text("View local session")
            }
            .disabled(checkingReviewID != nil)
            .accessibilityIdentifier("review-saved-original-session")
            .accessibilityValue(archive.quarantinedAt.formatted())
            .accessibilityHint("Shows the original session, including any saved answers and draft")
        } header: {
            Text("Archived on this device · \(archive.quarantinedAt.formatted())")
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        } footer: {
            Text("Archived answers are for reference only. They can’t be submitted from Saved Work.")
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
    }

    private func originalSession(_ session: ReviewSavedWorkSession) -> some View {
        let archive = session.archive
        return List {
            Section {
                Text("Archived assignments: " + archive.selections.map {
                    "#\($0.assignmentID)"
                }.joined(separator: ", "))
                Text("The original session can include other reviews. Grades here show how you answered on this device.")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            Section {
                if let snapshot = session.snapshot {
                    if let draft = session.draftDescription {
                        Text(japanese: draft)
                            .privacySensitive()
                            .accessibilityIdentifier("review-archived-draft")
                    } else if snapshot.attemptHistory.isEmpty {
                        Text("No local answers to display for this archive.")
                    }
                    answers(snapshot.attemptHistory, showAssignment: true)
                } else if archive.originalSession != nil {
                    Text("The original session is preserved, but this version cannot display its answers.")
                } else {
                    Text("No original session was saved with this record.")
                }
            } header: {
                Text("Local answers")
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            if !archive.pendingReviews.isEmpty {
                Section {
                    ForEach(archive.pendingReviews, id: \.assignmentID) { pending in
                        pendingProgress(pending)
                    }
                } header: {
                    Text("Local progress at the time")
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            }
            if !archive.mutations.isEmpty {
                Section {
                    ForEach(archive.mutations, id: \.assignmentID) { mutation in
                        let status = session.status(for: mutation.assignmentID)
                        Text("Assignment \(mutation.assignmentID) · \(status.title)")
                    }
                } header: {
                    Text("Submission status at the time")
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            }
        }
        .accessibilityIdentifier("review-saved-work-detail")
        .navigationTitle("Original Session")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pendingProgress(_ pending: ReviewRecoveryPendingEvidence) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Subject \(pending.subjectID) · assignment \(pending.assignmentID)")
            Text("Meaning: \(pending.meaningCompleted ? "complete" : "unfinished")")
            Text("Reading: " + (pending.hasReadings
                ? (pending.readingCompleted ? "complete" : "unfinished") : "not required"))
            Text(
                "Mistakes: \(pending.incorrectMeaningAnswers) meaning, " +
                    "\(pending.incorrectReadingAnswers) reading"
            )
            if let stage = pending.originalSRSStage { Text("Original SRS stage: \(stage)") }
            if let available = pending.originalAvailableAt {
                Text("Original interval: \(available.formatted())")
            }
        }
        .font(.subheadline)
    }

    private func answers(_ attempts: [ReviewAttemptSnapshot], showAssignment: Bool = false) -> some View {
        ForEach(attempts) { attempt in
            VStack(alignment: .leading, spacing: 4) {
                Text(japanese: "\(attempt.characters) · \(attempt.questionType)")
                    .font(.headline)
                if showAssignment {
                    Text("Assignment \(attempt.assignmentID)")
                        .font(.footnote)
                }
                Text(japanese: "Answer: \(attempt.userAnswer)")
                    .privacySensitive()
                    .accessibilityIdentifier("review-saved-local-answer")
                Text(attempt.wasCorrect ? "Correct" : "Incorrect")
                Text("Answered on this device · \(attempt.timestamp.formatted())")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        }
    }
}
