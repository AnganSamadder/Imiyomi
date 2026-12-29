import SwiftUI
import WaniKaniCore

struct OfflineReferenceBrowserView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: OfflineReferenceBrowserModel
    let preview: CachedReadOnlyAccountSnapshot?
    let onRetrySync: @MainActor () -> Void
    let onSignOut: @MainActor () -> Void
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack(path: $model.path) {
            AppScreen(title: "Offline Library", subtitle: "Read-only saved definitions") {
                content
                AppCard {
                    ConfirmedSignOutButton(accessibilityIdentifier: "cached-sign-out", onConfirm: onSignOut)
                        .buttonStyle(.bordered)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Retry Sync", systemImage: "arrow.clockwise") {
                        model.suspend()
                        onRetrySync()
                    }
                    .labelStyle(.iconOnly)
                    .tint(Color.primary)
                    .accessibilityHint("Reconnects to WaniKani to refresh your account and resume study.")
                    .accessibilityIdentifier("cached-sync-retry")
                }
            }
            .navigationDestination(for: Int.self) { id in
                if let snapshot = model.snapshot(id: id) {
                    OfflineReferenceDefinitionView(subject: snapshot, related: model.relatedSnapshots) { id in
                        Task { await model.select(id: id) }
                    }
                } else {
                    Text("This definition is no longer available. Return to search and Retry Sync.")
                }
            }
        }
        .accessibilityIdentifier("cached-read-only-root")
        .task { await model.open() }
        .onChange(of: model.path) { _, _ in model.pathDidChange() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.search?.refreshPageAvailability()
                Task { await model.revalidate() }
            }
        }
        .alert(
            "Saved subject unavailable",
            isPresented: Binding(
                get: { model.navigationMessage != nil },
                set: { if !$0 { model.navigationMessage = nil } }
            )
        ) {
            Button("OK") { model.navigationMessage = nil }
        } message: {
            Text(model.navigationMessage ?? "")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle, .opening:
            AppCard {
                ProgressView("Opening saved definitions...")
                    .accessibilityIdentifier("offline-reference-loading")
            }
        case .unavailable(let failure):
            AppCard {
                Label("Definitions unavailable", systemImage: "exclamationmark.triangle")
                    .font(.headline)
                Text(failure.message).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("offline-reference-unavailable")
            }
            if failure == .notDownloaded, model.allowsLegacyPreview, let preview {
                AppSectionTitle(icon: "doc.text", text: "Saved preview")
                AppCard {
                    Text("This older preview has names only. It does not contain searchable definitions.")
                        .font(.subheadline).foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    ForEach(preview.subjects) { subject in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(japanese: subject.characters ?? subject.primaryMeaning).font(.headline)
                            Text(subject.primaryMeaning).font(.subheadline)
                        }
                    }
                }
            }
        case .ready:
            if let receipt = model.receipt, let search = model.search {
                AppCard {
                    Text("\(receipt.downloadedSubjectCount) definitions saved").font(.headline)
                        .accessibilityIdentifier("offline-reference-coverage")
                    Text("Saved \(receipt.completedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.subheadline)
                    if receipt.downloadedSubjectCount < receipt.sourceSubjectCount {
                        Text(
                            "\(receipt.downloadedSubjectCount) of \(receipt.sourceSubjectCount) subjects "
                                + "in this download are "
                                + "available to read."
                        )
                        .font(.caption).foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                    Text(
                        "Access was checked through level \(receipt.evidence.access.maximumLevel). "
                            + "Hidden and restricted subjects are excluded. Reconnect for lessons and reviews."
                    )
                    .font(.caption).foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                OfflineReferenceSearchContent(browser: model, search: search)
            }
        }
    }
}

private struct OfflineReferenceSearchContent: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var browser: OfflineReferenceBrowserModel
    @ObservedObject var search: SubjectSearchViewModel

    var body: some View {
        AppCard {
            TextField(
                "Meaning, reading or Japanese",
                text: Binding(
                    get: { search.query }, set: search.updateQuery
                ),
                prompt: Text("Search").foregroundColor(AppTheme.secondaryText(for: colorScheme))
            )
            .textFieldStyle(.roundedBorder)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .onSubmit { Task { await browser.submit() } }
            .accessibilityIdentifier("offline-reference-query")
            AppEntrySubmitButton(title: "Search saved definitions") { Task { await browser.submit() } }
                .disabled(!search.canSubmitCurrentQuery)
                .accessibilityIdentifier("offline-reference-submit")
            if let message = search.guidanceMessage {
                Text(search.state == .idle ? "Enter a meaning, reading or Japanese character." : message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            if let summary = search.resultSummary { Text(summary).font(.subheadline) }
            if let limit = search.resultLimitSummary {
                Text(limit).font(.caption).foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            if search.state == .searching { ProgressView("Searching saved definitions...") }
            if let page = search.pageInfo,
               page.previous != nil || page.next != nil || search.isLoadingPage
                || search.pageNotice != nil || search.pageFailure != nil {
                SubjectSearchPageControls(viewModel: search)
            }
            ForEach(search.results) { subject in
                Button {
                    Task { await browser.select(id: subject.id) }
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Text(japanese: subject.characters ?? "◇").font(.title2.weight(.bold))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(japanese: subject.primaryMeaning ?? subject.slug).font(.headline)
                            Text(SubjectDetailIdentityPresentation(subject: subject).contextText)
                                .font(.caption).foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("offline-reference-result-\(subject.id)")
            }
        }
    }
}
