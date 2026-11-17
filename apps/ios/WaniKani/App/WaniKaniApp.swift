import SwiftUI

@main
@MainActor
struct WaniKaniApp: App {
    private let runtime: RootAppRuntime

    init() {
        // Fixture selection and its deny-all boundary precede any production
        // authentication, persistence, or feature dependency construction.
        runtime = RootAppRuntime.make()
    }

    var body: some Scene {
        WindowGroup {
            RootView(runtime: runtime)
                .japaneseTypesetting()
        }
    }
}
