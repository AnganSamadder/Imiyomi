import SwiftUI

/// The beta opens real discussions on the official site. Only examples and
/// explicit reader fixtures need a reader, session or navigation history.
@MainActor
final class CommunityPresentation: ObservableObject {
    struct Reader {
        let hub: CommunityHubViewModel
        let session: CommunitySessionViewModel
    }

    let reader: Reader?

    init(mode: RuntimeDependencyMode, initialTab: AppRoute, makeReader: () -> Reader) {
        switch mode {
        case .sample:
            reader = makeReader()
        case .production:
            reader = nil
        case .fixture:
            #if DEBUG
            reader = initialTab == .community ? makeReader() : nil
            #else
            reader = nil
            #endif
        }
    }
}

struct CommunityNavigationStack<Content: View>: View {
    @ObservedObject var hub: CommunityHubViewModel
    @ViewBuilder let content: () -> Content

    var body: some View {
        NavigationStack(path: $hub.navigationPath) { content() }
    }
}
