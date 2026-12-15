import SwiftUI
import WaniKaniCore

@MainActor
struct SubjectSearchView: View {
    let account: AccountRuntime
    @ObservedObject private var model: SubjectSearchModel
    @ObservedObject private var authentication: AuthenticationManager
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var fieldFocused: Bool
    @State private var credentialAvailable = true

    init(account: AccountRuntime) {
        self.account = account
        model = account.search
        authentication = account.authentication
    }

    var body: some View {
        List {
            if authentication.isAuthenticated && credentialAvailable {
                Section("Subject search") {
                    TextField("Try: room, へや, or 部屋", text: Binding(get: { model.query }, set: model.updateQuery))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($fieldFocused)
                        .accessibilityIdentifier("subject-search-field")
                        .onSubmit { submit() }
                    Button("Search") { submit() }
                        .disabled(!model.canSubmit)
                        .accessibilityIdentifier("subject-search-submit")
                    Text("Search by characters, meaning, reading, slug or word type. The first submitted search downloads the subject catalog.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                Text("Connect your WaniKani account to search subjects.")
                    .accessibilityIdentifier("subject-search-account-required")
            }
            #if DEBUG
            if let fixture = account.searchFixture {
                SearchFixtureControls(controller: fixture, model: model)
            }
            #endif
            if authentication.isAuthenticated && credentialAvailable { searchContent }
        }
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            NavigationLink("Account", value: RootView.Route.account)
                .accessibilityIdentifier("subject-search-account")
        }
        .onAppear {
            credentialAvailable = account.prepareSearch()
            model.refreshRetryAvailability()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refreshRetryAvailability() }
        }
        .onDisappear { fieldFocused = false }
    }

    @ViewBuilder private var searchContent: some View {
        switch model.state {
        case .idle:
            Text("Use the search bar to perform a search.").accessibilityIdentifier("subject-search-guidance")
        case .shortQuery:
            Text("Enter at least two Latin characters, or use a Japanese character.")
                .accessibilityIdentifier("subject-search-short-query-guidance")
        case .searching:
            ProgressView("Searching…").accessibilityIdentifier("subject-search-loading")
        case .empty:
            Text("Nothing was found for \(model.submittedQuery)").accessibilityIdentifier("subject-search-summary")
        case .failed:
            Section {
                Text(model.failureMessage ?? "Search is unavailable.").accessibilityIdentifier("subject-search-failure")
                if let deadline = model.retryNotBefore {
                    Text("Retry available at \(deadline.formatted(date: .omitted, time: .standard)).")
                        .accessibilityIdentifier("subject-search-retry-deadline")
                }
                Button(model.retryNotBefore == nil ? "Retry" : "Retry after wait") { submit() }
                    .disabled(model.retryNotBefore != nil)
                    .accessibilityIdentifier("subject-search-retry")
            }
        case .loaded:
            Section {
                Text("\(model.totalResultCount) \(model.totalResultCount == 1 ? "result" : "results") found for \(model.submittedQuery)")
                    .accessibilityIdentifier("subject-search-summary")
                if model.totalResultCount > model.results.count {
                    Text("Showing the first \(model.results.count) results.")
                        .accessibilityIdentifier("subject-search-limit-summary")
                }
                ForEach(model.results) { subject in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(japanese: subject.characters ?? subject.slug).font(.title2)
                        Text(japanese: subject.primaryMeaning ?? subject.slug).font(.headline)
                        if let reading = subject.primaryReading { Text(japanese: reading) }
                        Text("\(subject.object.replacingOccurrences(of: "_", with: " ").capitalized) · Level \(subject.level)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("subject-search-result-\(subject.id)")
                }
            }
        }
    }

    private func submit() {
        fieldFocused = false
        Task { await model.submitCurrentQuery() }
    }
}
