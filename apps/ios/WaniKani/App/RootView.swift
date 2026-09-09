import SwiftUI

@MainActor
struct RootView: View {
    let account: AccountRuntime
    @State private var answer = ""
    @State private var showsKanaChart = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Current answer") {
                    Text(answer.isEmpty ? "Tap kana in the chart to compose text." : answer)
                        .accessibilityIdentifier("kana-chart-answer")
                }
                NavigationLink("Account") {
                    AuthTokenView(authentication: account.authentication, coordinator: account.coordinator)
                }
                .accessibilityIdentifier("account-open-button")
                Button("Kana Chart") {
                    showsKanaChart = true
                }
                .accessibilityIdentifier("kana-chart-open-button")
            }
            .navigationTitle("WaniKani")
            .safeAreaInset(edge: .bottom) {
                #if DEBUG
                if account.isFixture { FixtureIsolationStatusView() }
                #endif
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
    }
}
