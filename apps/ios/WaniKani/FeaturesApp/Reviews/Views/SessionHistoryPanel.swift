import SwiftUI

struct SessionHistoryPanel: View {
    @State private var showingSavedWork = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let records: [ReviewSessionViewModel.ReviewAttemptRecord]
    let cooldownRecords: [ReviewSessionViewModel.CooldownLastAnswer]
    @ObservedObject var reviewViewModel: ReviewSessionViewModel
    let presentationEffects: ReviewPresentationEffects
    var makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)? = nil

    var body: some View {
        NavigationStack {
            List {
                if records.isEmpty, cooldownRecords.isEmpty {
                    Text("No attempts yet.")
                        .foregroundStyle(.secondary)
                } else if !records.isEmpty,
                          presentationEffects.isAllowed || reviewViewModel.state == .complete {
                    ForEach(records.reversed()) { record in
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
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(record.characters)
                                        .font(.headline)
                                    Text("\(record.questionType.rawValue): \(record.userAnswer)")
                                        .font(.subheadline)
                                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                    if reviewViewModel.shouldDisplaySRSIndicator,
                                       let srsTransitionText = record.srsTransitionText {
                                        Text(srsTransitionText)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                    } else if reviewViewModel.shouldDisplaySRSIndicator {
                                        Text("SRS updates after the full review is saved")
                                            .font(.caption)
                                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                    }
                                }
                                Spacer()
                                Image(systemName: record.wasCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(record.wasCorrect ? WKColor.success : WKColor.error)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(
                            "review-history-item-\(record.assignmentID)-\(record.questionType.rawValue.lowercased())"
                        )
                        .accessibilityLabel(
                            "\(record.characters), \(record.questionType.rawValue), "
                                + "\(record.userAnswer), \(record.wasCorrect ? "correct" : "incorrect")"
                        )
                        .accessibilityValue(
                            reviewViewModel.shouldDisplaySRSIndicator
                                ? (record.srsTransitionText ?? "SRS update pending")
                                : "SRS update indicator hidden"
                        )
                        .accessibilityHint("Opens native subject details")
                    }
                } else {
                    ForEach(cooldownRecords.reversed()) { record in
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
                errorMessage: reviewViewModel.archiveReadError,
                retry: { await reviewViewModel.loadArchivedReviewWork() }
            )
        }
    }
}

private struct CooldownHistoryRow: View {
    let record: ReviewSessionViewModel.CooldownLastAnswer
    let displaysSRSIndicator: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(record.characters)
                    .font(.headline)
                Text("\(record.questionType.rawValue): \(record.userAnswer)")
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
