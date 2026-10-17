#if DEBUG
import SwiftUI
import UIKit

/// Opt-in fixture evidence. Captures pixels, never Dashboard model values.
struct FixtureDashboardRenderedCheckpoint: UIViewRepresentable {
    let requested: Bool

    static var isEnabled: Bool {
        let process = ProcessInfo.processInfo
        return process.arguments.contains("-UITesting") &&
            process.arguments.contains("-FixtureAccount") &&
            process.arguments.contains("-FixtureDashboardRenderedCheckpoint") &&
            process.environment["WANIKANI_UI_TESTING"] == "1" &&
            process.environment["WANIKANI_NETWORK_DENY_ALL"] == "1"
    }

    func makeUIView(context: Context) -> CaptureView { CaptureView() }

    func updateUIView(_ view: CaptureView, context: Context) { view.requestCapture(requested) }

    @MainActor
    final class CaptureView: UIView {
        private var wasRequested = false
        private var task: Task<Void, Never>?

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = true
            accessibilityIdentifier = "fixture-dashboard-rendered-checkpoint"
            accessibilityLabel = "Recorded refresh window"
            accessibilityValue = "Waiting for a native pull refresh"
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { task?.cancel() }
        }

        func requestCapture(_ requested: Bool) {
            defer { wasRequested = requested }
            guard requested, !wasRequested else { return }
            task?.cancel()
            task = Task { @MainActor [weak self] in
                // Let the published state reach the display before recording it.
                // This never controls the repository response or refresh lifetime.
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, let self, let window = self.window else { return }
                window.layoutIfNeeded()
                guard let control = self.refreshControls(in: window).first(where: \.isRefreshing) else {
                    self.accessibilityValue = "No spinning native refresh control at capture"
                    return
                }
                let format = UIGraphicsImageRendererFormat()
                format.scale = 2
                let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
                var rendered = false
                let image = renderer.image { _ in
                    rendered = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }
                guard rendered, control.isRefreshing, let data = image.jpegData(compressionQuality: 0.7) else {
                    self.accessibilityValue = "Window capture failed or refresh finished before capture"
                    return
                }
                let result = Checkpoint(
                    image: data.base64EncodedString(), nativeControlRefreshing: control.isRefreshing
                )
                if let encoded = try? JSONEncoder().encode(result) {
                    self.accessibilityValue = String(data: encoded, encoding: .utf8)
                }
            }
        }

        private func refreshControls(in view: UIView) -> [UIRefreshControl] {
            (view as? UIRefreshControl).map { [$0] } ?? view.subviews.flatMap { refreshControls(in: $0) }
        }
    }

    private struct Checkpoint: Encodable {
        let image: String
        let nativeControlRefreshing: Bool
    }
}
#endif
