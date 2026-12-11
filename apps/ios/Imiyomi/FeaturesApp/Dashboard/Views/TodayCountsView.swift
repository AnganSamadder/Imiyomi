import SwiftUI
import UIKit
import WaniKaniCore

@MainActor
struct TodayCountsView: View {
    let account: AccountRuntime
    @ObservedObject private var model: TodayCountsModel
    @ObservedObject private var authentication: AuthenticationManager
    @Environment(\.scenePhase) private var scenePhase
    @State private var refreshRequest: UUID?
    @State private var credentialAvailable = true

    init(account: AccountRuntime) {
        self.account = account
        model = account.today
        authentication = account.authentication
    }

    var body: some View {
        List {
            if authentication.isAuthenticated && credentialAvailable {
                Section("Available now") {
                    countRow("Lessons", value: model.counts?.lessons, id: "today-lessons-count")
                    countRow("Reviews", value: model.counts?.reviews, id: "today-reviews-count")
                    if model.state == .loading {
                        ProgressView("Loading counts…").accessibilityIdentifier("today-loading")
                    } else if model.counts == .init(lessons: 0, reviews: 0) {
                        Text("No lessons or reviews available.").accessibilityIdentifier("today-empty")
                    }
                }
                Section {
                    if model.isRefreshing {
                        ProgressView("Updating counts…").accessibilityIdentifier("today-refreshing")
                    }
                    if let failure = model.failure {
                        Text(failure.message)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("today-error")
                    }
                    if let fetchedAt = model.fetchedAt {
                        Text("Last successful update: \(fetchedAt.formatted(date: .abbreviated, time: .standard))")
                            .font(.footnote)
                            .accessibilityIdentifier("today-last-update")
                    }
                    if let deadline = model.retryNotBefore {
                        Text("Retry available at \(deadline.formatted(date: .omitted, time: .standard)).")
                            .accessibilityIdentifier("today-retry-deadline")
                    }
                    Button(model.failure == nil ? "Refresh" : "Retry") { refreshRequest = UUID() }
                        .disabled(!model.canRefresh || refreshRequest != nil)
                        .accessibilityIdentifier("today-refresh-button")
                }
            } else {
                Text("Connect your WaniKani account to load counts.")
                    .accessibilityIdentifier("today-account-required")
            }
            NavigationLink("Account", value: RootView.Route.account)
                .accessibilityIdentifier("today-account-button")
            #if DEBUG
            if let fixture = account.todayFixture {
                TodayFixtureControls(controller: fixture, model: model)
            }
            #endif
        }
        .navigationTitle("Today")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.refresh() }
        .task(id: scenePhase) {
            guard scenePhase == .active else { model.deactivate(); return }
            credentialAvailable = account.prepareToday()
            guard credentialAvailable else { return }
            if model.isActive { await model.foreground() }
            else { await model.activate() }
        }
        .task(id: refreshRequest) {
            guard let request = refreshRequest else { return }
            await model.refresh()
            if refreshRequest == request { refreshRequest = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            model.clockChanged()
        }
        .onDisappear {
            refreshRequest = nil
            model.deactivate()
        }
    }

    private func countRow(_ title: String, value: Int?, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(value.map(String.init) ?? "—").font(.largeTitle).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value.map { "\($0) available" } ?? (model.state == .loading ? "Loading" : "Unavailable"))
        .accessibilityIdentifier(id)
    }
}
