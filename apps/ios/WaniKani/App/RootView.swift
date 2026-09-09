import SwiftUI

struct RootView: View {
    @State private var answer = ""
    @State private var showsKanaChart = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Current answer") {
                    Text(answer.isEmpty ? "Tap kana in the chart to compose text." : answer)
                        .accessibilityIdentifier("kana-chart-answer")
                }
                Button("Kana Chart") {
                    showsKanaChart = true
                }
                .accessibilityIdentifier("kana-chart-open-button")
            }
            .navigationTitle("WaniKani")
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
