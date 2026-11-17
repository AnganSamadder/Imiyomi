import SwiftUI

/// A fail-closed local-only surface. It intentionally has no container, repository,
/// navigation path, token validator, URL opener, prefetch task, or study mutation input.
struct CachedRootAppFlowView: View {
    let snapshot: CachedReadOnlyAccountSnapshot
    let presentation: CachedContinuationPresentation
    let syncFailureMessage: String
    let onRetrySync: @MainActor () -> Void
    let onSignOut: @MainActor () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            AppScreen(title: "Cached Data", subtitle: "Read-only offline snapshot") {
                AppCard {
                    Label("Sync unavailable", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                        .foregroundStyle(AppTheme.errorText(for: colorScheme))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("cached-sync-failure-title")
                    Text(syncFailureMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("cached-sync-failure-message")
                    AppPrimaryButton(title: "Retry Sync", action: onRetrySync)
                        .accessibilityHint("Retries the account synchronization.")
                        .accessibilityIdentifier("cached-sync-retry")
                }

                AppCard {
                    Label("Read-only mode", systemImage: "lock.fill")
                        .font(.headline)
                    Text(presentation.details)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                AppSectionTitle(icon: "chart.bar.fill", text: "Local Snapshot")
                AppCard {
                    LabeledContent("Current level", value: String(snapshot.currentLevel))
                    Divider()
                    LabeledContent("Subjects", value: String(snapshot.subjectCount))
                    Divider()
                    LabeledContent("Assignments", value: String(snapshot.assignmentCount))
                }

                if !snapshot.subjects.isEmpty {
                    AppSectionTitle(icon: "character.book.closed.fill", text: "Cached Subjects")
                    AppCard {
                        ForEach(snapshot.subjects) { subject in
                            HStack {
                                Text(japanese: subject.characters ?? "—")
                                    .font(.title3.weight(.bold))
                                VStack(alignment: .leading) {
                                    Text(subject.primaryMeaning)
                                    Text(subject.object.capitalized)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .accessibilityElement(children: .combine)
                            if subject.id != snapshot.subjects.last?.id {
                                Divider()
                            }
                        }
                    }
                }

                AppCard {
                    ConfirmedSignOutButton(
                        accessibilityIdentifier: "cached-sign-out",
                        onConfirm: onSignOut
                    )
                    .buttonStyle(.bordered)
                    .accessibilityHint("Asks before signing out and clearing account data on this device.")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityIdentifier("cached-read-only-root")
    }
}
