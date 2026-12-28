import SwiftUI
import UIKit
import WaniKaniCore

struct AppScreenScrollRequest: Equatable {
    let target: String
    let anchor: UnitPoint
    let animation: Animation?
    private let id: UUID

    init(target: String, anchor: UnitPoint = .top, animation: Animation? = .easeInOut(duration: 0.25)) {
        self.target = target
        self.anchor = anchor
        self.animation = animation
        id = UUID()
    }
}

enum AppScreenScrollAnchor {
    static let header = "app-screen-header"
    static let contentTop = "app-screen-content-top"
}

extension View {
    @ViewBuilder
    func centeredContentColumn(maxWidth: CGFloat?) -> some View {
        if let maxWidth {
            self.frame(maxWidth: maxWidth)
                .frame(maxWidth: .infinity)
        } else {
            self
        }
    }
}

@MainActor
struct AppScreen<Content: View>: View {
    @AppAppearance private var appearance
    let title: String
    let subtitle: String?
    let headerTint: Color?
    let studyQuestion: String?
    let headerTrailingText: String?
    let headerAction: AppHeroHeader.Action?
    let headerSecondaryAction: AppHeroHeader.Action?
    let headerSubject: SubjectSnapshot?
    let showsHeader: Bool
    private let maximumContentWidth: CGFloat?
    private let contentInsets: EdgeInsets
    private let addsScrollTail: Bool
    private let contentTopPadding: CGFloat?
    private let protectsBottomSafeArea: Bool
    private let scrollTarget: Binding<String?>?
    private let scrollRequest: AppScreenScrollRequest?
    private let onRefresh: (@MainActor @Sendable () async -> Void)?
    private let content: Content
    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        subtitle: String? = nil,
        headerTint: Color? = nil,
        studyQuestion: String? = nil,
        headerTrailingText: String? = nil,
        headerAction: AppHeroHeader.Action? = nil,
        headerSecondaryAction: AppHeroHeader.Action? = nil,
        headerSubject: SubjectSnapshot? = nil,
        showsHeader: Bool = true,
        maximumContentWidth: CGFloat? = nil,
        contentInsets: EdgeInsets = EdgeInsets(),
        contentTopPadding: CGFloat? = nil,
        addsScrollTail: Bool = true,
        protectsBottomSafeArea: Bool = false,
        scrollTarget: Binding<String?>? = nil,
        scrollRequest: AppScreenScrollRequest? = nil,
        onRefresh: (@MainActor @Sendable () async -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.headerTint = headerTint
        self.studyQuestion = studyQuestion
        self.headerTrailingText = headerTrailingText
        self.headerAction = headerAction
        self.headerSecondaryAction = headerSecondaryAction
        self.headerSubject = headerSubject
        self.showsHeader = showsHeader
        self.maximumContentWidth = maximumContentWidth
        self.contentInsets = contentInsets
        self.addsScrollTail = addsScrollTail
        self.contentTopPadding = contentTopPadding
        self.protectsBottomSafeArea = protectsBottomSafeArea
        self.scrollTarget = scrollTarget
        self.scrollRequest = scrollRequest
        self.onRefresh = onRefresh
        // Materialize values while the observing parent updates, rather than retaining its closure.
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AppTheme.spacing) {
                    if showsHeader {
                        AppHeroHeader(
                            title: title,
                            subtitle: subtitle,
                            tint: headerTint,
                            trailingText: headerTrailingText,
                            action: headerAction,
                            secondaryAction: headerSecondaryAction,
                            subject: headerSubject,
                            studyQuestion: studyQuestion
                        )
                    }
                    content
                }
                .centeredContentColumn(maxWidth: maximumContentWidth)
                .padding([.horizontal, .bottom], AppTheme.screenPadding)
                .padding(contentInsets)
                .padding(.top, contentTopPadding ?? AppTheme.screenPadding)
                .padding(.bottom, addsScrollTail ? 80 : 0)
                .id(AppScreenScrollAnchor.contentTop)
                .background {
                    if let onRefresh {
                        AppRefreshControl(action: onRefresh)
                    }
                }
            }
            .scrollBounceBehavior(onRefresh == nil ? .automatic : .always, axes: .vertical)
            .onChange(of: scrollTarget?.wrappedValue) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(scrollDestination(target), anchor: .top)
                }
                scrollTarget?.wrappedValue = nil
            }
            .onChange(of: scrollRequest) { _, request in
                guard let request else { return }
                // Repeated destinations are separate commands, including after keyboard layout.
                // Keep this value one-way: clearing a binding can race the caller's next request.
                withAnimation(request.animation) {
                    proxy.scrollTo(scrollDestination(request.target), anchor: request.anchor)
                }
            }
            .appTopScrollEdgeProtection()
        }
        .background(appearance.screenBackground.ignoresSafeArea())
        .overlay {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    appearance.screenBackground
                        .frame(height: geometry.safeAreaInsets.top)
                    Spacer(minLength: 0)
                    if protectsBottomSafeArea {
                        appearance.screenBackground
                            .frame(height: geometry.safeAreaInsets.bottom)
                    }
                }
                .ignoresSafeArea()
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func scrollDestination(_ target: String) -> String {
        showsHeader && target == AppScreenScrollAnchor.header ? AppScreenScrollAnchor.contentTop : target
    }
}

private extension View {
    @ViewBuilder
    func appTopScrollEdgeProtection() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

// Attach to the containing SwiftUI scroll view so nested screen wrappers do not
// swallow pull-to-refresh. The coordinator owns and cancels only its own request.
@MainActor
private struct AppRefreshControl: UIViewRepresentable {
    let action: @MainActor @Sendable () async -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeUIView(context: Context) -> AttachmentView {
        let view = AttachmentView()
        view.isUserInteractionEnabled = false
        view.onAttachment = { [weak coordinator = context.coordinator] view in
            if view.window == nil {
                coordinator?.detach()
            } else {
                coordinator?.attach(toAncestorOf: view)
            }
        }
        return view
    }

    func updateUIView(_ view: AttachmentView, context: Context) {
        context.coordinator.action = action
        context.coordinator.attach(toAncestorOf: view)
    }

    static func dismantleUIView(_ view: AttachmentView, coordinator: Coordinator) {
        view.onAttachment = nil
        coordinator.detach()
    }

    final class AttachmentView: UIView {
        var onAttachment: ((UIView) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            onAttachment?(self)
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var action: @MainActor @Sendable () async -> Void
        private let control = UIRefreshControl()
        private weak var scrollView: UIScrollView?
        private var task: Task<Void, Never>?
        private var generation = 0

        init(action: @escaping @MainActor @Sendable () async -> Void) {
            self.action = action
            super.init()
            control.addTarget(self, action: #selector(refresh), for: .valueChanged)
        }

        func attach(toAncestorOf view: UIView) {
            var ancestor = view.superview
            while let current = ancestor {
                if let scrollView = current as? UIScrollView {
                    if self.scrollView !== scrollView {
                        detach()
                        self.scrollView = scrollView
                    }
                    if scrollView.refreshControl !== control {
                        scrollView.refreshControl = control
                    }
                    return
                }
                ancestor = current.superview
            }
        }

        func detach() {
            generation += 1
            task?.cancel()
            task = nil
            control.endRefreshing()
            if scrollView?.refreshControl === control { scrollView?.refreshControl = nil }
            scrollView = nil
        }

        @objc private func refresh() {
            guard task == nil else { return }
            let action = action
            let owner = generation
            task = Task { [weak self] in
                await action()
                guard let self, self.generation == owner else { return }
                self.control.endRefreshing()
                self.task = nil
            }
        }
    }
}

struct AppHeroHeader: View {
    @AppAppearance private var appearance
    @Environment(\.colorSchemeContrast) private var contrast

    struct Action {
        let title: String
        let systemImage: String
        let accessibilityIdentifier: String
        let accessibilityHint: String
        let perform: () -> Void
    }

    struct CompactPresentation {
        let titleIdentifier: String
        let subtitleIdentifier: String
        var stacksSubtitle = false
        var twoLineSubject: String?
    }

    let title: String
    let subtitle: String?
    let tint: Color?
    let trailingText: String?
    var action: Action?
    var secondaryAction: Action?
    var subject: SubjectSnapshot? = nil
    var studyQuestion: String?
    var compactPresentation: CompactPresentation?

    private var titleFont: Font {
        compactPresentation == nil ? .largeTitle.bold() : .headline.bold()
    }

    private var headerLayout: AnyLayout {
        guard let compactPresentation else {
            return AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        }
        if compactPresentation.stacksSubtitle {
            return AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        }
        return AnyLayout(HStackLayout(spacing: 8))
    }

    private var subtitleText: Text? {
        guard let subtitle, !subtitle.isEmpty else { return nil }
        guard let studyQuestion else { return Text(subtitle).fontWeight(.medium) }
        return Text("\(subtitle) \(Text(studyQuestion).bold())")
    }

    // Keep the question readable even at the light end of the blue radical card.
    static func subjectBackground(_ tint: Color, contrast: ColorSchemeContrast) -> some View {
        LinearGradient(
            colors: [tint.opacity(0.96), tint.opacity(0.82)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(Color.black.opacity(contrast == .increased ? 0.51 : 0.34))
    }

    var body: some View {
        headerLayout {
            HStack(alignment: .top, spacing: 12) {
                Group {
                    if let subject,
                       subject.characters?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
                        // Preserve the one-glyph footprint even if artwork is unavailable.
                        Text(japanese: "字")
                            .font(titleFont)
                            .foregroundStyle(.clear)
                            .accessibilityLabel("")
                            .overlay {
                                SubjectGlyphView(subject: subject, font: titleFont, foregroundColor: .white,
                                                 fallbackText: "Character unavailable", allowsRetry: true)
                            }
                            .accessibilityElement(children: .contain)
                            .accessibilityLabel("Radical, image character")
                    } else {
                        Text(japanese: title)
                            .font(titleFont)
                            .foregroundStyle(.white)
                    }
                }
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(compactPresentation?.titleIdentifier ?? "app-screen-title")
                if compactPresentation == nil { Spacer(minLength: 0) }
                if let trailingText, !trailingText.isEmpty {
                    Text(trailingText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.24))
                        .clipShape(Capsule())
                }
                if let secondaryAction { actionButton(secondaryAction) }
                if let action { actionButton(action) }
            }
            if let subtitleText {
                if let compactPresentation {
                    Group {
                        if let shortSubject = compactPresentation.twoLineSubject, let studyQuestion {
                            // Reserve a line for the answer type beside the editor at accessibility sizes.
                            VStack(alignment: .leading, spacing: 0) {
                                Text(shortSubject)
                                Text(studyQuestion).bold()
                            }
                            .lineLimit(1)
                            .fontWidth(.condensed)
                            .allowsTightening(true)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(subtitleText)
                            .accessibilityAddTraits(.isStaticText)
                        } else {
                            subtitleText
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.white)
                    .accessibilityIdentifier(compactPresentation.subtitleIdentifier)
                } else {
                    subtitleText
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(
            maxWidth: compactPresentation == nil || compactPresentation?.stacksSubtitle == true ? .infinity : nil,
            alignment: .leading
        )
        .padding(.horizontal, compactPresentation == nil ? 20 : 8)
        .padding(.vertical, compactPresentation == nil ? 20 : 4)
        .background {
            if let tint {
                Self.subjectBackground(tint, contrast: studyQuestion == nil ? .standard : contrast)
            } else {
                appearance.headerGradient.overlay(Color.black.opacity(0.34))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous))
    }

    private func actionButton(_ action: Action) -> some View {
        Button(action: action.perform) {
            Label(action.title, systemImage: action.systemImage)
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(minWidth: 44, minHeight: 44)
                .background(.white.opacity(0.14), in: .rect(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityHint(action.accessibilityHint)
        .accessibilityIdentifier(action.accessibilityIdentifier)
    }

}

struct AppCard<Content: View>: View {
    @AppAppearance private var appearance
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    private let verticalPadding: CGFloat

    init(verticalPadding: CGFloat = 16, @ViewBuilder content: @escaping () -> Content) {
        self.verticalPadding = verticalPadding
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, verticalPadding)
        .background(appearance.cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                .stroke(appearance.cardBorder, lineWidth: AppTheme.strokeWidth)
        )
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous))
    }
}

struct AppSectionTitle: View {
    let icon: String
    let text: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var layout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        } else {
            AnyLayout(HStackLayout(alignment: .center, spacing: 6))
        }
    }

    var body: some View {
        layout {
            Image(systemName: icon)
                .font(.caption.bold())
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                .accessibilityHidden(true)
            Text(text.uppercased())
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                .accessibilityLabel(text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AppActionButtonLabel: View {
    static var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: max(10, AppTheme.cardRadius), style: .continuous)
    }

    let title: String
    var expands = true

    var body: some View {
        Text(japanese: title)
            .font(.headline.weight(.semibold))
            .frame(minWidth: 44, maxWidth: expands ? .infinity : nil)
            .padding(.vertical, 14)
            .frame(minHeight: 44)
    }
}

/// Keep the submit label legible before the learner types a query or answer.
struct AppEntrySubmitButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AppActionButtonLabel(title: title)
                .padding(.horizontal, 12)
        }
        .buttonStyle(EntrySubmitStyle())
    }

    private struct EntrySubmitStyle: ButtonStyle {
        @AppAppearance private var appearance
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.colorScheme) private var colorScheme

        func makeBody(configuration: Configuration) -> some View {
            let accent = appearance.accent
            configuration.label
                .foregroundStyle(isEnabled ? accent.legibleForeground : AppTheme.secondaryText(for: colorScheme))
                .background(isEnabled ? accent : Color.primary.opacity(0.07))
                .clipShape(AppActionButtonLabel.shape)
                .contentShape(AppActionButtonLabel.shape)
                .opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}

struct AppPrimaryButton: View {
    @AppAppearance private var appearance
    let title: String
    let tint: Color?
    let action: () -> Void

    init(title: String, tint: Color? = nil, action: @escaping () -> Void) {
        self.title = title
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            AppActionButtonLabel(title: title)
                .foregroundStyle(foregroundStyle)
                .background(tint ?? appearance.accent)
                .clipShape(AppActionButtonLabel.shape)
        }
        .buttonStyle(.plain)
    }

    private var foregroundStyle: Color {
        (tint ?? appearance.accent).legibleForeground
    }
}
