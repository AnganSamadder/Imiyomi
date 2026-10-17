import Foundation
import SwiftUI
import Testing
import UIKit
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct ProgressNativeRefreshControlTests {
    @Test
    func attachedControlRefreshesProgressAndEndsRefreshing() async throws {
        let runID = "hosted-progress-refresh-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = makeRuntime(runID: runID)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let model = container.makeProgressOverviewViewModel()
        #expect(model.state == .idle)
        let host = UIHostingController(rootView: NavigationStack {
            ProgressOverviewView(viewModel: model)
        })
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try #require(scenes.first { $0.activationState == .foregroundActive })
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }

        let initial = try await initialSnapshot(model: model, view: host.view, window: window)
        #expect(initial.summary(for: .allTime).completed == 32)
        #expect(initial.lastSyncDate == UITestDashboardFixture.now.addingTimeInterval(-300))
        let scrollView = try await attachedScrollView(in: host.view, window: window)
        let control = try #require(scrollView.refreshControl)
        #expect(scrollView.window === window)
        #expect(scrollView.bounds.width > 0 && scrollView.bounds.height > 0)

        control.beginRefreshing()
        #expect(control.isRefreshing)
        control.sendActions(for: .valueChanged)

        let requestStarted = try await waitUntil { model.isFetching && model.isRefreshing }
        try #require(requestStarted, "The attached control's valueChanged must start the actual Progress request")
        #expect(model.snapshot == initial, "Refresh must retain the visible snapshot while reading")
        let requestCompleted = try await waitUntil {
            !model.isFetching && model.snapshot?.summary(for: .allTime).completed == 33
        }
        try #require(requestCompleted, "The control must drive the fixture's second read")
        #expect(model.state == .loaded)
        #expect(model.errorMessage == nil)
        #expect(model.snapshot?.lastSyncDate == UITestDashboardFixture.now)
        let spinnerEnded = try await waitUntil { !control.isRefreshing }
        #expect(spinnerEnded, "The native spinner must end after its request completes")
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    private func makeRuntime(runID: String) -> RootAppRuntime {
        RootAppRuntime.make(
            arguments: [
                "-UITesting", "-darkModeEnabled", "NO",
                "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState",
                "-FixtureProgressCorrectPercentage"
            ],
            environment: [
                "WANIKANI_UI_TEST_RUN_ID": runID,
                "WANIKANI_UI_TESTING": "1",
                "WANIKANI_NETWORK_DENY_ALL": "1"
            ],
            makeProductionRuntime: {
                preconditionFailure("The hosted Progress probe must not construct production dependencies.")
            }
        )
    }

    private func initialSnapshot(
        model: ProgressOverviewViewModel, view: UIView, window: UIWindow
    ) async throws -> ProgressSnapshot {
        // The actual screen's .task must own its initial fixture read.
        let initiallyLoaded = try await waitUntil {
            window.layoutIfNeeded()
            view.layoutIfNeeded()
            return model.state == .loaded && !model.isFetching
        }
        try #require(initiallyLoaded, "The visible Progress screen must complete its initial task")
        return try #require(model.snapshot)
    }

    private func attachedScrollView(in view: UIView, window: UIWindow) async throws -> UIScrollView {
        var containingScrollView: UIScrollView?
        let controlAttached = try await waitUntil {
            window.layoutIfNeeded()
            view.layoutIfNeeded()
            containingScrollView = scrollViews(in: view).first { $0.refreshControl != nil }
            return containingScrollView != nil
        }
        try #require(controlAttached, "Progress must attach a native refresh control to its scroll view")
        return try #require(containingScrollView)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while !condition(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    private func scrollViews(in view: UIView) -> [UIScrollView] {
        let current = (view as? UIScrollView).map { [$0] } ?? []
        return current + view.subviews.flatMap { scrollViews(in: $0) }
    }
}
