import SwiftUI
import WaniKaniCore

@MainActor
struct RootView: View {
    typealias Route = AccountFoundationRootView.Route
    private enum Content {
        case account(AccountRuntime)
        case native(RootAppRuntime)
    }
    private let content: Content

    init(account: AccountRuntime) { content = .account(account) }
    init(runtime: RootAppRuntime) { content = .native(runtime) }

    var body: some View {
        switch content {
        case .account(let account): AccountFoundationRootView(account: account)
        case .native(let runtime): NativeRootView(runtime: runtime)
        }
    }
}

@MainActor
struct AccountFoundationRootView: View {
    enum Route: Hashable { case account, today, search, lessons }
    let account: AccountRuntime
    @ObservedObject private var authentication: AuthenticationManager
    @State private var path: [Route] = []
    @State private var answer = ""
    @State private var showsKanaChart = false

    init(account: AccountRuntime) {
        self.account = account
        authentication = account.authentication
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section("Current answer") {
                    Text(japanese: answer.isEmpty ? "Tap kana in the chart to compose text." : answer)
                        .accessibilityIdentifier("kana-chart-answer")
                }
                if authentication.isAuthenticated {
                    NavigationLink("Subject search", value: Route.search)
                        .accessibilityIdentifier("subject-search-open")
                    NavigationLink("Lessons", value: Route.lessons)
                        .accessibilityIdentifier("lessons-open-button")
                    NavigationLink("Today", value: Route.today)
                        .accessibilityIdentifier("today-open-button")
                }
                NavigationLink("Account", value: Route.account)
                    .accessibilityIdentifier("account-open-button")
                Button("Kana Chart") {
                    showsKanaChart = true
                }
                .accessibilityIdentifier("kana-chart-open-button")
            }
            .navigationTitle("WaniKani")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .account:
                    AuthTokenView(authentication: account.authentication, coordinator: account.coordinator)
                case .today:
                    TodayCountsView(account: account)
                case .search:
                    SubjectSearchView(account: account)
                case .lessons:
                    LessonEntryView(account: account, onReturnToToday: { path = [.today] },
                                    onOpenAccount: { path = [.account] })
                }
            }
            .sheet(isPresented: $showsKanaChart) {
                ReviewKanaChartView(
                    answer: answer,
                    onInsert: { answer += $0 },
                    onBackspace: {
                        if !answer.isEmpty { answer.removeLast() }
                    }
                )
            }
        }
        .safeAreaInset(edge: .bottom) {
            #if DEBUG
            if account.isFixture {
                VStack(spacing: 0) {
                    if path.isEmpty || path.last == .lessons { FixtureIsolationStatusView() }
                    if account.todayFixture != nil {
                        TodayFixtureEvidenceView(model: account.today, session: account.session)
                    }
                }
            }
            #endif
        }
    }
}
