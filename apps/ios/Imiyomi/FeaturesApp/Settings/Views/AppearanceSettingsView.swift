import SwiftUI

struct AppearanceSettingsView: View {
    @ObservedObject var themeController: ThemeController
    @AppAppearance private var appearance
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var themeColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        AppScreen(
            title: "Appearance", showsHeader: false,
            contentTopPadding: 0, addsScrollTail: false
        ) {
            AppSectionTitle(icon: "circle.lefthalf.filled", text: "Display mode")
            AppCard {
                Picker("Display mode", selection: $themeController.themeMode) {
                    ForEach(ThemeMode.allCases, id: \.self) { mode in
                        Label(mode.displayName, systemImage: mode.icon).tag(mode)
                    }
                }
                .accessibilityIdentifier("settings-theme-mode")
                .accessibilityLabel("Display mode")
                .accessibilityValue(themeController.themeMode.displayName)
                Text("System follows your iPhone's light or dark appearance.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            AppSectionTitle(icon: "paintpalette.fill", text: "Color theme")
            LazyVGrid(columns: themeColumns, alignment: .leading, spacing: 12) {
                ForEach(AppColorTheme.allCases) { theme in
                    themeChoice(theme)
                }
            }
            Text("This theme applies only to Imiyomi on this iPhone.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            AppSectionTitle(icon: "eye", text: "Preview")
            AppearancePreview()
                .accessibilityIdentifier("appearance-preview")
            Text("Subject types and answer feedback keep their familiar colors.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            AppCard {
                Button("Restore defaults") {
                    themeController.resetAppearance()
                }
                .frame(minHeight: 44)
                .disabled(themeController.themeMode == .system && themeController.colorTheme == .imiyomi)
                .accessibilityIdentifier("appearance-restore-defaults")
                Text("Restores Imiyomi colors and System display mode.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        // Keep the scroll viewport below the opaque bar. Moving the existing
        // inset outside the scroll view preserves the initial content position.
        .clipped()
        .padding(.top, AppTheme.screenPadding)
        .background(appearance.screenBackground.ignoresSafeArea())
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(appearance.screenBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .accessibilityIdentifier("appearance-settings")
    }

    private func themeChoice(_ theme: AppColorTheme) -> some View {
        let selected = themeController.colorTheme == theme
        let palette = theme.palette(for: colorScheme, contrast: colorSchemeContrast)
        return Button {
            themeController.colorTheme = theme
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                AppearanceThemeThumbnail(palette: palette)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(theme.displayName)
                        .font(.headline)
                        .foregroundStyle(appearance.cardBackground.legibleForeground)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? appearance.accent : .secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(appearance.cardBackground, in: .rect(cornerRadius: AppTheme.cardRadius))
            .overlay {
                RoundedRectangle(cornerRadius: AppTheme.cardRadius)
                    .strokeBorder(selected ? appearance.accent : .primary.opacity(0.65), lineWidth: selected ? 2 : 1)
            }
            .contentShape(Rectangle())
            .modifier(ThemeChoiceFocus())
        }
        .buttonStyle(.plain)
        .accessibilityValue(selected ? "Selected" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint("Applies this color theme throughout the app")
        .accessibilityIdentifier("appearance-theme-\(theme.rawValue)")
    }
}

/// Focus the name and selection indicator, separate from the decorative palette.
/// Keep the full bounds while scrolling a card into view so its preview comes with it.
private struct ThemeChoiceFocus: ViewModifier {
    @State private var showsLabel = false

    func body(content: Content) -> some View {
        content
            .contentShape(.accessibility, LabelBounds(showsLabel: showsLabel))
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.frame(in: .scrollView).maxY > 0
            } action: { showsLabel = $0 }
    }

    private struct LabelBounds: Shape {
        let showsLabel: Bool

        func path(in rect: CGRect) -> Path {
            let sample = showsLabel ? min(60, max(0, rect.height - 44)) : 0
            return Path(rect.divided(atDistance: sample, from: .minYEdge).remainder)
        }
    }
}

private struct AppearanceThemeThumbnail: View {
    let palette: AppPalette

    var body: some View {
        VStack(spacing: 6) {
            Capsule()
                .fill(.white.opacity(0.9))
                .frame(width: 34, height: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .background {
                    ZStack(alignment: .topTrailing) {
                        palette.headerGradient
                        Circle()
                            .fill(palette.decoration.opacity(0.45))
                            .frame(width: 68, height: 68)
                            .offset(x: 12, y: -28)
                    }
                }
                .frame(height: 27)
                .clipShape(.rect(cornerRadius: 4))

            HStack(spacing: 8) {
                Capsule()
                    .fill(palette.cardBorder)
                    .frame(width: 22, height: 4)
                Spacer(minLength: 0)
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 38, height: 8)
            }
            .padding(.horizontal, 8)
            .frame(height: 17)
            .background(palette.cardBackground, in: .rect(cornerRadius: 4))
            .overlay {
                RoundedRectangle(cornerRadius: 4).strokeBorder(palette.cardBorder, lineWidth: 1)
            }
        }
        .padding(5)
        .background(palette.screenBackground, in: .rect(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6).strokeBorder(palette.cardBorder, lineWidth: 1)
        }
    }
}

/// Static sample content never starts a session or accesses an account.
private struct AppearancePreview: View {
    @AppAppearance private var appearance
    @Environment(\.appColorTheme) private var colorTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var metricLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
    }

    var body: some View {
        AppCard {
            Text(colorTheme.displayName)
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("appearance-current-theme")
            AppHeroHeader(title: "Today", subtitle: nil, tint: nil, trailingText: nil)
            metricLayout {
                VStack(alignment: .leading, spacing: 4) {
                    Text("24").font(.title.bold())
                    Text("Reviews ready").font(.subheadline)
                }
                Spacer(minLength: 0)
                Text("Start reviews")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .foregroundStyle(appearance.accent.legibleForeground)
                    .background(appearance.accent, in: .rect(cornerRadius: 8))
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Example: 24 reviews ready")
            HStack(alignment: .bottom, spacing: 6) {
                ForEach([1, 3, 5, 9, 12, 20, 30], id: \.self) { count in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(appearance.activityColor(for: count))
                        .frame(height: CGFloat(12 + count))
                }
            }
            .frame(height: 48, alignment: .bottom)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Example activity colors, from lower to higher activity")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { subjectTypes }
                VStack(alignment: .leading, spacing: 8) { subjectTypes }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Appearance preview, example content")
    }

    private var subjectTypes: some View {
        Group {
            subjectType("Radical", color: WKColor.radical)
            subjectType("Kanji", color: WKColor.kanji)
            subjectType("Vocabulary", color: WKColor.vocabulary)
        }
    }

    private func subjectType(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .foregroundStyle(color.legibleForeground)
            .background(color, in: .rect(cornerRadius: 6))
    }
}
