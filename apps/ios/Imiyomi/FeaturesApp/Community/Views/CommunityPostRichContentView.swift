import SwiftUI
import WaniKaniCore

private struct CommunityPostRichContentTaskID: Hashable {
    let html: String
    let postID: Int
    let allowsFixtureMedia: Bool
}

struct CommunityPostRichContentView: View {
    @State private var document: CommunityPostDocument?
    @State private var loadedTaskID: CommunityPostRichContentTaskID?

    let html: String
    let postID: Int
    let allowsFixtureMedia: Bool
    let onShowCommunityHome: () -> Void
    let onSelectCategory: (CommunityCategory) -> Void
    let onRequestExternalConfirmation: (CommunityExternalLinkConfirmation) -> Void

    private var contentID: CommunityPostRichContentTaskID {
        CommunityPostRichContentTaskID(
            html: html, postID: postID, allowsFixtureMedia: allowsFixtureMedia
        )
    }

    var body: some View {
        Group {
            if let document, loadedTaskID == contentID {
                VStack(alignment: .leading, spacing: 14) {
                    CommunityPostDocumentBlocksView(
                        document: document,
                        postID: postID,
                        onShowCommunityHome: onShowCommunityHome,
                        onSelectCategory: onSelectCategory,
                        onRequestExternalConfirmation: onRequestExternalConfirmation
                    )
                    if document.links.isEmpty == false {
                        CommunityPostDocumentLinksView(
                            links: document.links,
                            postID: postID,
                            accessibilityIdentifier: "community-post-links-\(postID)",
                            onShowCommunityHome: onShowCommunityHome,
                            onSelectCategory: onSelectCategory,
                            onRequestExternalConfirmation: onRequestExternalConfirmation
                        )
                    }
                }
                // Revealed state belongs to this exact post payload, not its row slot.
                .id(contentID)
            } else {
                ProgressView("Preparing post content…")
                    .accessibilityIdentifier("community-post-content-loading-\(postID)")
            }
        }
        .task(id: contentID) {
            document = nil
            loadedTaskID = nil
            let sourceID = contentID
            let sourceHTML = html
            let fixtureMediaAllowed = allowsFixtureMedia
            let parseTask = Task.detached(priority: .userInitiated) {
                CommunityPostDocumentParser.document(
                    from: sourceHTML,
                    allowsFixtureMedia: fixtureMediaAllowed,
                    isCancelled: { Task.isCancelled }
                )
            }
            let parsedDocument = await withTaskCancellationHandler {
                await parseTask.value
            } onCancel: {
                parseTask.cancel()
            }
            guard Task.isCancelled == false,
                  parsedDocument.status != .cancelled,
                  sourceID == contentID else { return }
            document = parsedDocument
            loadedTaskID = sourceID
        }
    }
}

private struct CommunityPostDocumentBlocksView: View {
    let document: CommunityPostDocument
    let postID: Int
    let onShowCommunityHome: () -> Void
    let onSelectCategory: (CommunityCategory) -> Void
    let onRequestExternalConfirmation: (CommunityExternalLinkConfirmation) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(document.blocks) { block in
                CommunityPostDocumentBlockView(
                    block: block,
                    postID: postID,
                    onShowCommunityHome: onShowCommunityHome,
                    onSelectCategory: onSelectCategory,
                    onRequestExternalConfirmation: onRequestExternalConfirmation
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("community-rich-document")
    }
}

private struct CommunityPostDocumentBlockView: View {
    @ScaledMetric(relativeTo: .body) private var listIndent: CGFloat = 16

    let block: CommunityPostBlock
    let postID: Int
    let onShowCommunityHome: () -> Void
    let onSelectCategory: (CommunityCategory) -> Void
    let onRequestExternalConfirmation: (CommunityExternalLinkConfirmation) -> Void

    var body: some View {
        switch block.kind {
        case .heading(let level, let text):
            Text(text)
                .font(headingFont(level: level))
                .accessibilityAddTraits(.isHeader)
                .textSelection(.enabled)
        case .paragraph(let text):
            Text(text)
                .font(.body)
                .textSelection(.enabled)
        case .listItem(let marker, let depth, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(marker)
                    .font(.body.monospacedDigit())
                    .accessibilityHidden(true)
                Text(text)
                    .font(.body)
                    .textSelection(.enabled)
            }
            .padding(.leading, listIndent * CGFloat(min(depth, 6)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(marker) \(text)")
        case .quote(let text):
            HStack(alignment: .top, spacing: 10) {
                Capsule()
                    .fill(.secondary)
                    .frame(width: 3)
                    .accessibilityHidden(true)
                Text(text)
                    .font(.body)
                    .italic()
                    .textSelection(.enabled)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Quote")
            .accessibilityValue(text)
        case .code(let text):
            VStack(alignment: .leading, spacing: 6) {
                Label("Code", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.caption.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    Text(text)
                        .font(.system(.body, design: .monospaced))
                        .fixedSize(horizontal: true, vertical: false)
                        .textSelection(.enabled)
                        .padding(10)
                }
                .background(.secondary.opacity(0.12), in: .rect(cornerRadius: 8))
                .accessibilityLabel("Code")
                .accessibilityValue(text)
            }
            .accessibilityElement(children: .contain)
        case .media(let media):
            CommunityPostMediaView(media: media)
        case .spoiler(let spoiler):
            AnyView(
                CommunityPostSpoilerView(
                    spoiler: spoiler,
                    spoilerID: block.id,
                    postID: postID,
                    onShowCommunityHome: onShowCommunityHome,
                    onSelectCategory: onSelectCategory,
                    onRequestExternalConfirmation: onRequestExternalConfirmation
                )
            )
        case .disclosure(let disclosure):
            AnyView(
                CommunityPostDisclosureView(
                    disclosure: disclosure,
                    disclosureID: block.id,
                    postID: postID,
                    onShowCommunityHome: onShowCommunityHome,
                    onSelectCategory: onSelectCategory,
                    onRequestExternalConfirmation: onRequestExternalConfirmation
                )
            )
        case .unsupported(let label, let text):
            VStack(alignment: .leading, spacing: 4) {
                Label(label, systemImage: "exclamationmark.shield.fill")
                    .font(.subheadline.weight(.semibold))
                if let text, text.isEmpty == false {
                    Text(text)
                        .font(.body)
                        .textSelection(.enabled)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.secondary.opacity(0.12), in: .rect(cornerRadius: 8))
            .accessibilityElement(children: .combine)
        }
    }

    private func headingFont(level: Int) -> Font {
        switch level {
        case ...2: .title2.bold()
        case 3: .title3.bold()
        default: .headline
        }
    }
}

private struct CommunityPostSpoilerView: View {
    @State private var isRevealed = false

    let spoiler: CommunityPostSpoiler
    let spoilerID: Int
    let postID: Int
    let onShowCommunityHome: () -> Void
    let onSelectCategory: (CommunityCategory) -> Void
    let onRequestExternalConfirmation: (CommunityExternalLinkConfirmation) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                isRevealed.toggle()
            } label: {
                Label(
                    isRevealed ? "Hide spoiler" : "Reveal spoiler",
                    systemImage: isRevealed ? "eye.slash" : "eye"
                )
                .font(.body.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isRevealed ? "Revealed" : "Concealed")
            .accessibilityIdentifier("community-post-\(postID)-spoiler-\(spoilerID)-toggle")

            // Do not blur or merely hide opacity: absent descendants cannot leak
            // through VoiceOver, text selection, or offscreen link controls.
            if isRevealed {
                ForEach(spoiler.blocks) { block in
                    CommunityPostDocumentBlockView(
                        block: block,
                        postID: postID,
                        onShowCommunityHome: onShowCommunityHome,
                        onSelectCategory: onSelectCategory,
                        onRequestExternalConfirmation: onRequestExternalConfirmation
                    )
                }
                if spoiler.links.isEmpty == false {
                    CommunityPostDocumentLinksView(
                        links: spoiler.links,
                        postID: postID,
                        accessibilityIdentifier:
                            "community-post-links-\(postID)-spoiler-\(spoilerID)",
                        onShowCommunityHome: onShowCommunityHome,
                        onSelectCategory: onSelectCategory,
                        onRequestExternalConfirmation: onRequestExternalConfirmation
                    )
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.secondary.opacity(0.08), in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .contain)
    }
}

private struct CommunityPostDisclosureView: View {
    @State private var isExpanded: Bool

    let disclosure: CommunityPostDisclosure
    let disclosureID: Int
    let postID: Int
    let onShowCommunityHome: () -> Void
    let onSelectCategory: (CommunityCategory) -> Void
    let onRequestExternalConfirmation: (CommunityExternalLinkConfirmation) -> Void

    init(
        disclosure: CommunityPostDisclosure,
        disclosureID: Int,
        postID: Int,
        onShowCommunityHome: @escaping () -> Void,
        onSelectCategory: @escaping (CommunityCategory) -> Void,
        onRequestExternalConfirmation: @escaping (CommunityExternalLinkConfirmation) -> Void
    ) {
        self.disclosure = disclosure
        self.disclosureID = disclosureID
        self.postID = postID
        self.onShowCommunityHome = onShowCommunityHome
        self.onSelectCategory = onSelectCategory
        self.onRequestExternalConfirmation = onRequestExternalConfirmation
        _isExpanded = State(initialValue: disclosure.initiallyExpanded)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(disclosure.blocks) { block in
                    CommunityPostDocumentBlockView(
                        block: block,
                        postID: postID,
                        onShowCommunityHome: onShowCommunityHome,
                        onSelectCategory: onSelectCategory,
                        onRequestExternalConfirmation: onRequestExternalConfirmation
                    )
                }
                if disclosure.links.isEmpty == false {
                    CommunityPostDocumentLinksView(
                        links: disclosure.links,
                        postID: postID,
                        accessibilityIdentifier:
                            "community-post-links-\(postID)-disclosure-\(disclosureID)",
                        onShowCommunityHome: onShowCommunityHome,
                        onSelectCategory: onSelectCategory,
                        onRequestExternalConfirmation: onRequestExternalConfirmation
                    )
                }
            }
            .padding(.top, 8)
        } label: {
            Text(disclosure.summary)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(disclosure.summary)
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
                .accessibilityHint(
                    isExpanded
                        ? "Collapses this Community post section"
                        : "Expands this Community post section"
                )
        }
        .padding(10)
        .background(.secondary.opacity(0.08), in: .rect(cornerRadius: 8))
    }
}

private struct CommunityPostMediaView: View {
    let media: CommunityPostMedia

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch media.source {
            case .fixtureSystemImage(let symbolName):
                Image(systemName: symbolName)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 180)
                    .foregroundStyle(.secondary)
            case .remotePlaceholder:
                Image(systemName: "photo")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Remote image not loaded in native safe mode")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .rejected:
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.title2)
                    .foregroundStyle(.red)
                Text("Unsafe media source blocked")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(media.alternative)
                .font(.caption)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.secondary.opacity(0.08), in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(media.alternative)
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: String {
        switch media.source {
        case .fixtureSystemImage(_): "Local fixture image"
        case .remotePlaceholder: "Remote image not loaded"
        case .rejected: "Unsafe media source blocked"
        }
    }
}

private struct CommunityPostDocumentLinksView: View {
    @Environment(\.colorScheme) private var colorScheme
    let links: [CommunityPostLink]
    let postID: Int
    let accessibilityIdentifier: String
    let onShowCommunityHome: () -> Void
    let onSelectCategory: (CommunityCategory) -> Void
    let onRequestExternalConfirmation: (CommunityExternalLinkConfirmation) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Links", systemImage: "link")
                .font(.headline)
            ForEach(links) { link in
                linkControl(link)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Post links")
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    @ViewBuilder
    private func linkControl(_ link: CommunityPostLink) -> some View {
        switch link.destination {
        case .communityHome:
            Button(action: onShowCommunityHome) {
                linkLabel(link, detail: "Community home")
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
        case .topic(let topicID, let postNumber):
            NavigationLink(
                value: CommunityNavigationDestination.topic(CommunityTopicNavigationDestination(
                    topic: CommunityTopic(
                        id: topicID,
                        title: link.label,
                        postsCount: 0,
                        slug: topicSlug(from: link.url)
                    ),
                    postNumber: postNumber
                ))
            ) {
                linkLabel(
                    link,
                    detail: postNumber.map { "Community topic, post \($0)" }
                        ?? "Community topic"
                )
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityHint(
                postNumber == nil
                    ? "Opens this topic natively"
                    : "Opens the linked topic natively and restores the exact post"
            )
        case .category(let categoryID):
            Button {
                onSelectCategory(CommunityCategory(id: categoryID, name: link.label))
            } label: {
                linkLabel(link, detail: "Community category")
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityHint("Shows this Community category natively")
        case .user(let username):
            NavigationLink(
                value: CommunityNavigationDestination.user(CommunityUserSearchResult(
                    id: 0,
                    username: username,
                    displayName: link.label == username ? nil : link.label
                ))
            ) {
                linkLabel(link, detail: "Community user")
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityHint("Opens this Community user natively")
        case .externalConfirmation(let host):
            Button {
                onRequestExternalConfirmation(
                    CommunityExternalLinkConfirmation(
                        url: link.url,
                        label: link.label,
                        host: host,
                        feedbackID: "external-post-\(postID)"
                    )
                )
            } label: {
                linkLabel(link, detail: host)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityHint("Asks before opening this external website")
        case .rejected:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.shield.fill")
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(link.label)
                        .font(.subheadline.weight(.semibold))
                    Text("Blocked unsafe link")
                        .font(.caption)
                }
            }
            .foregroundStyle(
                colorScheme == .dark
                    ? Color(red: 1.0, green: 0.45, blue: 0.42)
                    : AppTheme.errorText(for: colorScheme)
            )
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(link.label), unsafe link blocked")
        }
    }

    private func linkLabel(_ link: CommunityPostLink, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "link")
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(link.label)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .accessibilityHidden(true)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(link.label), \(detail)")
    }

    private func topicSlug(from url: URL) -> String? {
        let parts = url.pathComponents.filter { $0 != "/" && $0.isEmpty == false }
        guard parts.count >= 3, parts[0] == "t", Int(parts[1]) == nil else { return nil }
        return parts[1]
    }
}
