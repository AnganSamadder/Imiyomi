import SwiftUI

@main
@MainActor
struct WaniKaniApp: App {
    @StateObject private var account = AccountRuntime.make()

    var body: some Scene {
        WindowGroup {
            RootView(account: account)
        }
    }
}
