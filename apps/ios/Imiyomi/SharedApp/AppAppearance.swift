import SwiftUI
import UIKit

/// Resolves the current palette from the same environment as the rendered view.
@propertyWrapper
struct AppAppearance: DynamicProperty {
    @Environment(\.appColorTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var wrappedValue: AppPalette {
        theme.palette(for: scheme, contrast: contrast)
    }
}

extension Color {
    /// Chooses the higher-contrast label color for filled controls, including semantic tints.
    var legibleForeground: Color {
        let resolved = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return .primary
        }
        func linear(_ component: CGFloat) -> CGFloat {
            component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return luminance > 0.179 ? .black : .white
    }
}

@MainActor
struct LegibleToolbarAction: ToolbarContent {
    let title: LocalizedStringKey
    let placement: ToolbarItemPlacement
    let background: Color
    let id: String
    let hint: LocalizedStringKey
    let action: () -> Void

    var body: some ToolbarContent {
        let item = ToolbarItem(placement: placement) {
            Button(action: action) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(background.legibleForeground)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(background)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(id)
            .accessibilityHint(hint)
        }
        if #available(iOS 26.0, *) {
            item.sharedBackgroundVisibility(.hidden)
        } else {
            item
        }
    }
}

/// Keeps native prominent-button behavior while pairing theme fills with readable labels.
private struct AppProminentButtonAppearance: ViewModifier {
    @AppAppearance private var appearance

    func body(content: Content) -> some View {
        content
            .buttonStyle(.borderedProminent)
            .tint(appearance.accent)
            .foregroundStyle(appearance.accent.legibleForeground)
    }
}

/// Adds a gentle boundary without replacing native pressed, disabled or sizing behavior.
private struct AppSecondaryButtonAppearance: ViewModifier {
    @AppAppearance private var appearance
    @Environment(\.appColorTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .buttonStyle(.bordered)
            .overlay {
                if theme == .wanikani && colorScheme == .dark {
                    RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                        .strokeBorder(
                            appearance.secondaryControlBorder.opacity(isEnabled ? 1 : 0.35),
                            lineWidth: AppTheme.strokeWidth
                        )
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    func appSecondaryButtonStyle() -> some View {
        modifier(AppSecondaryButtonAppearance())
    }

    func appProminentButtonStyle() -> some View {
        modifier(AppProminentButtonAppearance())
    }
}

/// Read the owning scene above the window's light/dark override. Keep observing
/// while an explicit mode is active so returning to System uses the latest trait.
struct SceneAppearanceReader: UIViewRepresentable {
    @Binding var scheme: ColorScheme?

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.didChange = { scheme = $0 }
        return view
    }

    func updateUIView(_ uiView: Probe, context: Context) {}

    final class Probe: UIView {
        var didChange: ((ColorScheme?) -> Void)?
        private weak var observedScene: UIWindowScene?
        private var registration: (any UITraitChangeRegistration)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let registration { observedScene?.unregisterForTraitChanges(registration) }
            observedScene = window?.windowScene
            registration = observedScene?.registerForTraitChanges(
                [UITraitUserInterfaceStyle.self]
            ) { [weak self] (_: UIWindowScene, _: UITraitCollection) in
                self?.refresh()
            }
            refresh()
        }

        private func refresh() {
            Task { @MainActor [weak self] in
                guard let self, let scene = observedScene else { return }
                didChange?(ColorScheme(scene.traitCollection.userInterfaceStyle))
            }
        }
    }
}
