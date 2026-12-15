import SwiftUI

struct AppMetricTile: View {
    let label: String
    let value: String
    let tint: Color
    @AppAppearance private var appearance
    @Environment(\.appColorTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var usesNeutralSurface: Bool {
        theme == .wanikani && colorScheme == .dark && tint == appearance.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(usesNeutralSurface ? appearance.cardBackground : tint.opacity(colorScheme == .dark ? 0.16 : 0.08))
        .overlay {
            if usesNeutralSurface {
                RoundedRectangle(cornerRadius: max(8, AppTheme.cardRadius - 4), style: .continuous)
                    .strokeBorder(appearance.cardBorder, lineWidth: AppTheme.strokeWidth)
                    .allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: max(8, AppTheme.cardRadius - 4), style: .continuous))
    }
}
