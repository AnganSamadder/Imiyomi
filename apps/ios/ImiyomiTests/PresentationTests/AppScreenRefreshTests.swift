import SwiftUI
import UIKit
import XCTest
@testable import WaniKani

@MainActor
final class AppScreenRefreshTests: XCTestCase {
    func test_publishedContentChangeUpdatesRetainedScreen() async throws {
        let model = ScreenValue()
        let host = UIHostingController(rootView: ScreenFixture(model: model))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        try await waitForLabel("Before refresh", in: host.view)

        model.value = "After refresh"

        try await waitForLabel("After refresh", in: host.view)
    }

    private func waitForLabel(_ text: String, in view: UIView) async throws {
        for _ in 0..<100 {
            view.layoutIfNeeded()
            if labels(in: view).contains(where: { $0.text == text }) { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("The retained screen did not render \(text).")
    }

    private func labels(in view: UIView) -> [UILabel] {
        (view as? UILabel).map { [$0] } ?? view.subviews.flatMap { labels(in: $0) }
    }
}

@MainActor
private final class ScreenValue: ObservableObject {
    @Published var value = "Before refresh"
}

private struct ScreenFixture: View {
    @ObservedObject var model: ScreenValue

    var body: some View {
        AppScreen(title: "Refresh regression") {
            NativeValueLabel(value: model.value)
        }
    }
}

private struct NativeValueLabel: UIViewRepresentable {
    let value: String

    func makeUIView(context: Context) -> UILabel { UILabel() }
    func updateUIView(_ label: UILabel, context: Context) { label.text = value }
}
