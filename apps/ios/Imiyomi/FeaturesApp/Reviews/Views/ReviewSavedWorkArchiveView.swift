import SwiftUI
import WaniKaniCore

/// Checking an interval can make a new review available while retaining the saved answer.
struct ReviewSavedWorkArchiveView: View {
    let archives: [ReviewRecoveryQuarantine]
    let offlineReviews: [OfflineReviewCompletion]
    let offlineStudyAvailability: OfflineStudyAvailability
    let errorMessage: String?
    let load: () async -> Void
    let checkUnconfirmedReview: ((UUID) async -> String)?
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
                        Button("Retry") { isLoading = true }
                            .disabled(checkingReviewID != nil)
                    }
                } else if archives.isEmpty && offlineReviews.isEmpty {
                    Text("No archived review work.")
                }
                if !offlineReviews.isEmpty {
                    Section("Saved offline") {
                        ForEach(offlineReviews.sorted { $0.payload.createdAt > $1.payload.createdAt }) { completion in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(syncStatus(for: completion.syncStatus))
                                    .font(.subheadline.weight(.medium))
                                Text(completion.payload.createdAt.formatted())
                                    .font(.footnote)
                                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                ForEach(completion.attempts) { attempt in
                                    Text(japanese: "\(attempt.characters) · \(attempt.questionType): \(attempt.userAnswer)")
                                    Text(attempt.wasCorrect ? "Correct" : "Incorrect")
                                        .font(.footnote)
                                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                }
                                if completion.syncStatus == .unconfirmed, let checkUnconfirmedReview {
                                    Button(checkingReviewID == completion.id ? "Checking…" : "Check Status") {
                                        checkingReviewID = completion.id
                                        Task {
                                            checkMessage = await checkUnconfirmedReview(completion.id)
                                            checkingReviewID = nil
                                        }
                                    }
                                    .disabled(isLoading || checkingReviewID != nil)
                                    .accessibilityHint("Checks whether this card is due without resending your answer")
                                }
                            }
                        }
                    }
                }
                ForEach(archives.sorted { $0.quarantinedAt > $1.quarantinedAt }) { archive in
                    Section {
                        Text(archive.reason)
                        Text("Archived assignments: " + archive.selections.map {
                            String($0.assignmentID)
                        }.joined(separator: ", "))
                        Text(
                            "These records are preserved for reference. " +
                                "Answers cannot be submitted from this archive. Other saved work may still be active."
                        )
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if let original = archive.originalSession {
                            originalSession(original)
                        }
                        ForEach(archive.pendingReviews, id: \.assignmentID) { pending in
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
                        ForEach(archive.mutations, id: \.assignmentID) { mutation in
                            Text("Submission record \(mutation.assignmentID): \(mutation.phase)")
                        }
                    } header: {
                        Text(archive.quarantinedAt.formatted())
                    }
                }
            }
            .navigationTitle("Saved Work")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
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

    private func syncStatus(for status: OfflineReviewSyncStatus) -> LocalizedStringKey {
        switch status {
        case .waiting:
            offlineStudyAvailability == .enabled ? "Waiting to sync" : "Saved on this device"
        case .synced: "Synced to WaniKani"
        case .scheduleChanged: "Review schedule changed"
        case .unconfirmed: "Upload could not be confirmed"
        case .unconfirmedReviewAvailable: "Upload unconfirmed · returned to Reviews"
        case .needsReview: "Could not sync this answer"
        }
    }

    @ViewBuilder
    private func originalSession(_ evidence: ReviewRecoverySessionEvidence) -> some View {
        if let session = try? JSONDecoder().decode(ReviewSessionSnapshot.self, from: evidence.snapshotData) {
            if !session.userAnswer.isEmpty {
                Text(japanese: "Saved answer or draft: \(session.userAnswer)")
                    .accessibilityIdentifier("review-archived-draft")
            }
            ForEach(session.attemptHistory, id: \.id) { attempt in
                VStack(alignment: .leading, spacing: 4) {
                    Text(japanese: "\(attempt.characters) · \(attempt.questionType)")
                    Text(japanese: "Answer: \(attempt.userAnswer)")
                    Text(attempt.wasCorrect ? "Correct" : "Incorrect")
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Text("The original session is preserved, but this version cannot display its answers.")
        }
    }
}
