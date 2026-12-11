import SwiftUI
import XCTest
@testable import WaniKani

@MainActor
final class AppColorThemeTests: XCTestCase {
    private let schemes: [ColorScheme] = [.light, .dark]
    private let contrasts: [ColorSchemeContrast] = [.standard, .increased]
    private let binCounts = [0, 1, 4, 10, 30]

    func test_promptLabelsRemainReadableAcrossAppearances() {
        for style in StudyPromptStyle.allCases {
            for scheme in schemes {
                for contrast in contrasts {
                    let colors = style.colors(for: scheme, contrast: contrast)
                    XCTAssertGreaterThanOrEqual(
                        contrastRatio(colors.text, colors.fill), contrast == .increased ? 7 : 4.5
                    )
                }
            }
        }
    }

    func test_wanikaniDarkCardsHaveDistinctLuminanceAboveThePage() {
        for contrast in contrasts {
            let palette = AppColorTheme.wanikani.palette(for: .dark, contrast: contrast)
            XCTAssertGreaterThan(luminance(palette.cardBackground), luminance(palette.screenBackground))
            XCTAssertGreaterThanOrEqual(contrastRatio(palette.cardBackground, palette.screenBackground), 1.3)
        }
    }

    func test_activityBins_includeBoundariesAndClampNonpositiveCounts() {
        for preset in AppColorTheme.allCases {
            for scheme in schemes {
                let palette = preset.palette(for: scheme)
                for (count, representative) in [
                    (Int.min, 0), (-1, 0), (0, 0), (1, 1), (3, 1),
                    (4, 4), (9, 4), (10, 10), (29, 10), (30, 30), (Int.max, 30)
                ] {
                    XCTAssertEqual(palette.activityColor(for: count), palette.activityColor(for: representative))
                    XCTAssertEqual(
                        palette.activityForeground(for: count), palette.activityForeground(for: representative)
                    )
                }
            }
        }
    }

    func test_activityIntensity_increasesMonotonicallyInBothAppearances() {
        for preset in AppColorTheme.allCases {
            for scheme in schemes {
                for contrast in contrasts {
                    let palette = preset.palette(for: scheme, contrast: contrast)
                    let levels = binCounts.map { luminance(palette.activityColor(for: $0)) }
                    for (previous, next) in zip(levels, levels.dropFirst()) {
                        if scheme == .light {
                            XCTAssertLessThan(next, previous, "\(preset) \(scheme) \(contrast)")
                        } else {
                            XCTAssertGreaterThan(next, previous, "\(preset) \(scheme) \(contrast)")
                        }
                    }
                }
            }
        }
    }

    func test_activityForegrounds_meetTextContrastForEveryBin() {
        for preset in AppColorTheme.allCases {
            for scheme in schemes {
                for contrast in contrasts {
                    let palette = preset.palette(for: scheme, contrast: contrast)
                    for count in binCounts {
                        XCTAssertGreaterThanOrEqual(
                            contrastRatio(palette.activityForeground(for: count), palette.activityColor(for: count)),
                            4.5,
                            "\(preset) \(scheme) \(contrast), count \(count)"
                        )
                    }
                }
            }
        }
    }

    func test_headerAndAccent_meetTextContrastInEveryVariant() {
        for preset in AppColorTheme.allCases {
            for scheme in schemes {
                for contrast in contrasts {
                    let palette = preset.palette(for: scheme, contrast: contrast)
                    let minimum = contrast == .increased ? 7.0 : 4.5
                    let context = "\(preset) \(scheme) \(contrast)"
                    for text in [AppTheme.primaryText(for: scheme), AppTheme.secondaryText(for: scheme)] {
                        for surface in [palette.cardBackground, palette.screenBackground] {
                            XCTAssertGreaterThanOrEqual(contrastRatio(text, surface), minimum, context)
                        }
                    }
                    XCTAssertGreaterThanOrEqual(contrastRatio(.white, palette.headerStart), minimum, context)
                    XCTAssertGreaterThanOrEqual(contrastRatio(.white, palette.headerEnd), minimum, context)
                    XCTAssertGreaterThanOrEqual(contrastRatio(palette.accent, palette.cardBackground), minimum, context)
                    XCTAssertGreaterThanOrEqual(
                        contrastRatio(palette.accent, palette.screenBackground), minimum, context
                    )
                }
            }
        }
    }

    func test_increasedContrast_strengthensCardBoundaries() {
        for preset in AppColorTheme.allCases {
            for scheme in schemes {
                let standard = preset.palette(for: scheme)
                let increased = preset.palette(for: scheme, contrast: .increased)
                let ratio = contrastRatio(increased.cardBorder, increased.cardBackground)
                XCTAssertGreaterThanOrEqual(ratio, 3)
                XCTAssertGreaterThan(ratio, contrastRatio(standard.cardBorder, standard.cardBackground))
            }
        }
    }

    func test_filledControlForegrounds_meetContrastForAccentsAndDecorations() {
        for theme in AppColorTheme.allCases {
            for scheme in schemes {
                for contrast in contrasts {
                    let palette = theme.palette(for: scheme, contrast: contrast)
                    for fill in [palette.accent, palette.decoration] {
                        XCTAssertGreaterThanOrEqual(contrastRatio(fill.legibleForeground, fill), 4.5)
                    }
                }
            }
        }
        for fill in [WKColor.radical, WKColor.kanji, WKColor.vocabulary, WKColor.error] {
            XCTAssertGreaterThanOrEqual(contrastRatio(fill.legibleForeground, fill), 4.5)
        }
    }

    private func luminance(_ color: Color) -> Double {
        let resolved = color.resolve(in: EnvironmentValues())
        return 0.2126 * Double(resolved.linearRed)
            + 0.7152 * Double(resolved.linearGreen)
            + 0.0722 * Double(resolved.linearBlue)
    }

    private func contrastRatio(_ first: Color, _ second: Color) -> Double {
        let firstLuminance = luminance(first)
        let secondLuminance = luminance(second)
        return (max(firstLuminance, secondLuminance) + 0.05)
            / (min(firstLuminance, secondLuminance) + 0.05)
    }
}
