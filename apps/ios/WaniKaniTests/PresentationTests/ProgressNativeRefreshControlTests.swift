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
        let script = try HermeticFixtureReadScript(
            phase: .refresh, gate: .heldUntilReleased, outcome: .succeeds, dataPolicy: .retainLoadedData
        )
        let selector = HermeticFixtureScriptSelector.read(surface: .progress, script: script)
        let runtime = makeRuntime(runID: runID, selector: selector)
        let executor = try #require(runtime.fixtureScriptExecutor)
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

        let screen = HostedScreen(model: model, view: host.view, window: window, control: control)
        try await assertRefresh(screen, executor: executor, selector: selector, initial: initial)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    private struct HostedScreen {
        let model: ProgressOverviewViewModel
        let view: UIView
        let window: UIWindow
        let control: UIRefreshControl
    }

    private func assertRefresh(
        _ screen: HostedScreen, executor: HermeticFixtureScriptExecutor,
        selector: HermeticFixtureScriptSelector, initial: ProgressSnapshot
    ) async throws {
        let initialDate = try #require(initial.lastSyncDate)
        let initialText = try await renderedFreshness(date: initialDate, on: screen)
        screen.control.beginRefreshing()
        #expect(screen.control.isRefreshing)
        screen.control.sendActions(for: .valueChanged)
        let requestHeld = try await waitUntil { try await executor.waitingExecutionCount(for: selector) == 1 }
        try #require(requestHeld, "The attached control must start the actual held Progress request")
        assertLoadedAndRefreshing(screen)
        #expect(screen.model.snapshot == initial)
        let retainedText = try await renderedFreshness(date: initialDate, on: screen)
        #expect(retainedText == initialText, "The actual visible sync content must remain rendered while held")
        assertLoadedAndRefreshing(screen)

        let released = try await executor.release(selector)
        #expect(released == .resumedWaitingExecution)
        let requestCompleted = try await waitUntil {
            !screen.model.isFetching && screen.model.snapshot?.summary(for: .allTime).completed == 33
        }
        try #require(requestCompleted, "The control must drive the fixture's second read")
        #expect(screen.model.state == .loaded)
        #expect(screen.model.errorMessage == nil)
        #expect(screen.model.snapshot?.lastSyncDate == UITestDashboardFixture.now)
        let refreshedText = try await renderedFreshness(date: UITestDashboardFixture.now, on: screen)
        #expect(refreshedText != initialText, "The actual rendered sync value must advance after refresh")
        let spinnerEnded = try await waitUntil { !screen.control.isRefreshing }
        #expect(spinnerEnded, "The native spinner must end after its request completes")
    }

    private func assertLoadedAndRefreshing(_ screen: HostedScreen) {
        #expect(screen.model.state == .loaded, "Retained content must stay in the loaded state while held")
        #expect(screen.model.isFetching && screen.model.isRefreshing)
        #expect(screen.control.isRefreshing, "The native spinner must remain active during its held request")
    }

    private func makeRuntime(runID: String, selector: HermeticFixtureScriptSelector) -> RootAppRuntime {
        let arguments = [
            "-UITesting", "-darkModeEnabled", "NO",
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState",
            "-FixtureProgressCorrectPercentage", FixtureScriptLaunchSelection.argument,
            selector.stateKey.storageIdentifier
        ]
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID,
            "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        return RootAppRuntime.make(
            arguments: arguments, environment: environment,
            makeFixtureScriptCapability: { accountID in
                try .testingFixtureProcess(
                    arguments: arguments, environment: environment, boundaryIsActive: true, accountID: accountID
                )
            },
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

    private func renderedFreshness(date: Date, on screen: HostedScreen) async throws -> String {
        let expectedDate = date.formatted(date: .abbreviated, time: .shortened)
        var renderedText: String?
        let found = try await waitUntil {
            screen.window.layoutIfNeeded()
            screen.view.layoutIfNeeded()
            var visited: Set<ObjectIdentifier> = []
            let visibleFrame = screen.window.convert(screen.window.bounds, to: screen.window.screen.coordinateSpace)
            renderedText = accessibilityTexts(in: screen.view, visibleFrame: visibleFrame, visited: &visited)
                .first { $0.hasPrefix("Core data synced") && $0.contains(expectedDate) }
            return renderedText != nil
        }
        try #require(found, "The visible UIKit accessibility tree must render the expected sync date")
        return try #require(renderedText)
    }

    private func accessibilityTexts(
        in object: NSObject, visibleFrame: CGRect, visited: inout Set<ObjectIdentifier>
    ) -> [String] {
        guard visited.insert(ObjectIdentifier(object)).inserted else { return [] }
        if let view = object as? UIView, view.isHidden || view.alpha <= 0 { return [] }
        guard !object.accessibilityElementsHidden else { return [] }
        var texts: [String] = []
        if object.isAccessibilityElement, let label = object.accessibilityLabel,
           object.accessibilityFrame.intersects(visibleFrame), !object.accessibilityFrame.isEmpty {
            texts.append([label, object.accessibilityValue].compactMap { $0 }.joined(separator: ", "))
        }
        var children = (object.automationElements ?? object.accessibilityElements ?? []).compactMap { $0 as? NSObject }
        let count = object.accessibilityElementCount()
        if count > 0, count != NSNotFound {
            children += (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
        }
        if let view = object as? UIView { children += view.subviews }
        for child in children {
            texts += accessibilityTexts(in: child, visibleFrame: visibleFrame, visited: &visited)
        }
        return texts
    }

    private func waitUntil(_ condition: @MainActor () async throws -> Bool) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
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
