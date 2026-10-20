import Foundation
import SwiftUI
import Testing
import UIKit
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct DashboardRecoveryRefreshControlTests {
    @Test(.timeLimit(.minutes(1)))
    func retryAfterInitialFailureKeepsCurrentNativeControlUsable() async throws {
        let runID = "hosted-dashboard-recovery-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = makeRuntime(runID: runID)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let model = container.makeDashboardViewModel()
        #expect(model.state == .idle)
        let host = UIHostingController(rootView: NavigationStack {
            DashboardHomeView(viewModel: model)
        })
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try #require(scenes.first { $0.activationState == .foregroundActive })
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }

        try await waitForInitialFailure(model, view: host.view, window: window)
        let failedControl = try await attachedControl(in: host.view, window: window)
        #expect(!failedControl.isRefreshing)
        try await retryLikeDashboardButton(model)
        #expect(!failedControl.isRefreshing)
        #expect(await model.pendingFetchWaiterCount == 0)

        // Resolve the current control after error/loading/content have changed the hierarchy.
        let currentControl = try await attachedControl(in: host.view, window: window)
        #expect(!currentControl.allTargets.isEmpty)
        try await refreshThroughCurrentControl(currentControl, model: model)
        #expect(await model.pendingFetchWaiterCount == 0)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    private func makeRuntime(runID: String) -> RootAppRuntime {
        RootAppRuntime.make(
            arguments: [
                "-UITesting", "-darkModeEnabled", "NO",
                "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState",
                "-UITestDashboardRecovery"
            ],
            environment: [
                "WANIKANI_UI_TEST_RUN_ID": runID,
                "WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1"
            ],
            makeProductionRuntime: {
                preconditionFailure("The Dashboard recovery test must not construct production dependencies.")
            }
        )
    }

    private func waitForInitialFailure(
        _ model: DashboardHomeViewModel, view: UIView, window: UIWindow
    ) async throws {
        let failed = try await waitUntil {
            window.layoutIfNeeded()
            view.layoutIfNeeded()
            if case .failed = model.state { return !model.isFetching }
            return false
        }
        try #require(failed, "The real screen's initial task must reach the fixture's first offline failure")
        #expect(model.state == .failed(NetworkError.noConnection.localizedDescription))
        #expect(!model.isRefreshing)
        #expect(await model.pendingFetchWaiterCount == 0)
    }

    private func retryLikeDashboardButton(_ model: DashboardHomeViewModel) async throws {
        // Match Dashboard's Retry button's Task { await viewModel.load() }.
        // This does not claim button-tap or rendered-label coverage.
        let retry = Task { await model.load() }
        defer { retry.cancel() }
        let started = try await waitUntil { model.state == .loading && model.isFetching }
        try #require(started, "Retry must start a new load after the initial owner finishes")
        #expect(!model.isRefreshing)
        let loaded = try await waitUntil { model.state == .loaded && !model.isFetching }
        try #require(loaded, "Retry must load the 3/12 Dashboard before native refresh is attempted")
        await retry.value
        #expect(model.lessonsCount == 3 && model.reviewsCount == 12)
        #expect(model.refreshErrorMessage == nil)
    }

    private func refreshThroughCurrentControl(
        _ control: UIRefreshControl, model: DashboardHomeViewModel
    ) async throws {
        control.beginRefreshing()
        #expect(control.isRefreshing)
        control.sendActions(for: .valueChanged)
        let started = try await waitUntil { model.isFetching && model.isRefreshing }
        try #require(started, "The current attached control must start refresh after failure/retry")
        #expect(model.state == .loaded)
        #expect(model.lessonsCount == 3 && model.reviewsCount == 12)
        #expect(control.isRefreshing, "The native spinner must remain active during the eight-second read")
        let finished = try await waitUntil { !model.isFetching && !model.isRefreshing }
        try #require(finished, "The native refresh owner must finish")
        #expect(model.state == .loaded)
        #expect(model.lessonsCount == 3 && model.reviewsCount == 12)
        #expect(model.refreshErrorMessage == nil)
        let spinnerEnded = try await waitUntil { !control.isRefreshing }
        #expect(spinnerEnded, "The current native control must end its spinner after refresh")
    }

    private func attachedControl(in view: UIView, window: UIWindow) async throws -> UIRefreshControl {
        var control: UIRefreshControl?
        let attached = try await waitUntil {
            window.layoutIfNeeded()
            view.layoutIfNeeded()
            control = scrollViews(in: view).first { $0.window === window && $0.refreshControl != nil }?.refreshControl
            return control != nil
        }
        try #require(attached, "The visible Dashboard must have an attached native refresh control")
        return try #require(control)
    }

    private func waitUntil(_ condition: @MainActor () async throws -> Bool) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(12))
        while clock.now < deadline {
            if try await condition() { return true }
            try await Task.sleep(for: .milliseconds(10))
        }
        return try await condition()
    }

    private func scrollViews(in view: UIView) -> [UIScrollView] {
        let current = (view as? UIScrollView).map { [$0] } ?? []
        return current + view.subviews.flatMap { scrollViews(in: $0) }
    }
}
