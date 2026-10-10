import SwiftUI

struct AppScreenScrollRequest: Equatable {
    let target: String
    let anchor: UnitPoint
    private let id: UUID

    init(target: String, anchor: UnitPoint = .top) {
        self.target = target
        self.anchor = anchor
        id = UUID()
    }
}

enum AppScreenScrollAnchor {
    static let header = "app-screen-header"
}

struct AppScreen<Content: View>: View {
    let title: String
    let subtitle: String?
    let headerTint: Color?
    let headerTrailingText: String?
    let showsHeader: Bool
    private let protectsBottomSafeArea: Bool
    private let scrollTarget: Binding<String?>?
    private let scrollRequest: AppScreenScrollRequest?
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        subtitle: String? = nil,
        headerTint: Color? = nil,
        headerTrailingText: String? = nil,
        showsHeader: Bool = true,
        protectsBottomSafeArea: Bool = false,
        scrollTarget: Binding<String?>? = nil,
        scrollRequest: AppScreenScrollRequest? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.headerTint = headerTint
        self.headerTrailingText = headerTrailingText
        self.showsHeader = showsHeader
        self.protectsBottomSafeArea = protectsBottomSafeArea
        self.scrollTarget = scrollTarget
        self.scrollRequest = scrollRequest
        self.content = content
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
                            trailingText: headerTrailingText
                        )
                        .id(AppScreenScrollAnchor.header)
                    }
                    content()
                }
                .padding(AppTheme.screenPadding)
                .padding(.bottom, 80)
            }
            .onChange(of: scrollTarget?.wrappedValue) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(target, anchor: .top)
                }
                scrollTarget?.wrappedValue = nil
            }
            .onChange(of: scrollRequest) { _, request in
                guard let request else { return }
                // Repeated destinations are separate commands, including after keyboard layout.
                // Keep this value one-way: clearing a binding can race the caller's next request.
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(request.target, anchor: request.anchor)
                }
            }
            .appTopScrollEdgeProtection()
        }
        .background(AppTheme.screenBackground(for: colorScheme).ignoresSafeArea())
        .overlay {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    AppTheme.screenBackground(for: colorScheme)
                        .frame(height: geometry.safeAreaInsets.top)
                    Spacer(minLength: 0)
                    if protectsBottomSafeArea {
                        AppTheme.screenBackground(for: colorScheme)
                            .frame(height: geometry.safeAreaInsets.bottom)
                    }
                }
                .ignoresSafeArea()
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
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

struct AppHeroHeader: View {
    let title: String
    let subtitle: String?
    let tint: Color?
    let trailingText: String?

    private var backgroundGradient: LinearGradient {
        if let tint {
            return LinearGradient(
                colors: [tint.opacity(0.96), tint.opacity(0.82)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return AppTheme.topGradient
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Text(title)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                if let trailingText, !trailingText.isEmpty {
                    Text(trailingText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.24))
                        .clipShape(Capsule())
                }
            }
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background {
            backgroundGradient
                .overlay(Color.black.opacity(0.34))
        }
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous))
    }
}

struct AppCard<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(AppTheme.cardBackground(for: colorScheme))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: AppTheme.strokeWidth)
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

struct AppPrimaryButton: View {
    let title: String
    let tint: Color
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    init(title: String, tint: Color = AppTheme.accent, action: @escaping () -> Void) {
        self.title = title
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(foregroundStyle)
                .background(tint)
                .clipShape(RoundedRectangle(cornerRadius: max(10, AppTheme.cardRadius), style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var foregroundStyle: Color {
        if colorScheme == .dark, !isEnabled {
            return .white
        }
        return .black
    }
}
