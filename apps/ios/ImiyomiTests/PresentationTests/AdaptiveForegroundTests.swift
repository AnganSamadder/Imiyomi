import SwiftUI
import UIKit
import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class AdaptiveForegroundTests: XCTestCase {
    func test_subjectGlyphCharactersAndFallbackFollowAppearance() throws {
        for characters in ["内", nil] as [String?] {
            for scheme in [ColorScheme.light, .dark] {
                let subject = makeSubject(characters: characters)
                let image = try render(
                    SubjectGlyphView(subject: subject, font: .system(size: 48, weight: .bold))
                        .frame(width: 200, height: 90)
                        .background(WKColor.radical),
                    scheme: scheme
                )
                try assertForeground(in: image, scheme: scheme)
            }
        }
    }

    func test_templateRadicalArtworkFollowsAppearance() throws {
        let artwork = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 12, y: 12, width: 40, height: 40))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("radical-\(UUID()).png")
        try XCTUnwrap(artwork.pngData()).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let subject = makeSubject(characters: nil, images: [CharacterImage(
            url: url.absoluteString, contentType: "image/png"
        )])
        for scheme in [ColorScheme.light, .dark] {
            let image = try render(
                SubjectGlyphView(subject: subject)
                    .frame(width: 100, height: 90)
                    .background(WKColor.radical),
                scheme: scheme
            )
            try assertForeground(in: image, scheme: scheme)
        }
    }

    func test_primaryButtonLabelsAcrossThemesAndEnabledStatesAtLargerText() throws {
        for theme in AppColorTheme.allCases {
            for scheme in [ColorScheme.light, .dark] {
                var enabledCapture: Data?
                for enabled in [true, false] {
                    let image = try render(
                        AppPrimaryButton(title: "Next Subject") {}
                            .environment(\.appColorTheme, theme)
                            .disabled(!enabled)
                            .dynamicTypeSize(.accessibility1)
                            .frame(width: 340),
                        scheme: scheme
                    )
                    let capture = XCTAttachment(image: image)
                    capture.name = "Primary button \(theme) \(scheme) enabled \(enabled)"
                    capture.lifetime = .keepAlways
                    add(capture)
                    if enabled {
                        enabledCapture = image.pngData()
                    } else {
                        XCTAssertNotEqual(
                            image.pngData(), enabledCapture, "Native inactive dimming must remain visible"
                        )
                    }
                    // Inactive controls are contrast-exempt; their ink must still be visible.
                    try assertFilledControlInk(in: image, minimumContrast: enabled ? 3 : 1.2)
                }
            }
        }
    }

    private func assertFilledControlInk(in image: UIImage, minimumContrast: Double) throws {
        let cgImage = try XCTUnwrap(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: cgImage.width, height: cgImage.height,
            bitsPerComponent: 8, bytesPerRow: cgImage.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        func luminance(at offset: Int) -> Double {
            func linear(_ byte: UInt8) -> Double {
                let channel = Double(byte) / 255
                return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(pixels[offset]) + 0.7152 * linear(pixels[offset + 1])
                + 0.0722 * linear(pixels[offset + 2])
        }
        let fillOffset = (cgImage.width * (cgImage.height / 2) + cgImage.width / 20) * 4
        let fillLuminance = luminance(at: fillOffset)
        var visibleInk = 0
        // Inspect the centered label, excluding rounded edges and the outside background.
        for row in (cgImage.height / 5)..<(cgImage.height * 4 / 5) {
            for column in (cgImage.width / 5)..<(cgImage.width * 4 / 5) {
                let offset = (row * cgImage.width + column) * 4
                guard pixels[offset + 3] > 240 else { continue }
                let ink = luminance(at: offset)
                let contrast = (max(ink, fillLuminance) + 0.05) / (min(ink, fillLuminance) + 0.05)
                if contrast >= minimumContrast { visibleInk += 1 }
            }
        }
        XCTAssertGreaterThan(visibleInk, 100, "Expected visible label ink with at least \(minimumContrast):1 contrast")
    }

    private func makeSubject(characters: String?, images: [CharacterImage] = []) -> SubjectSnapshot {
        SubjectSnapshot(
            id: 1, object: "radical", characters: characters, characterImages: images,
            slug: "inside", level: 4,
            meanings: [MeaningSnapshot(meaning: "Inside", primary: true, acceptedAnswer: true)], readings: []
        )
    }

    private func render<Content: View>(_ content: Content, scheme: ColorScheme) throws -> UIImage {
        // Disabled controls render translucent layers; inspect their displayed composite.
        let renderer = ImageRenderer(content: content
            .background(WKColor.surfacePrimary)
            .environment(\.colorScheme, scheme))
        renderer.scale = 2
        return try XCTUnwrap(renderer.uiImage)
    }

    private func assertForeground(in image: UIImage, scheme: ColorScheme) throws {
        let cgImage = try XCTUnwrap(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: cgImage.width, height: cgImage.height,
            bitsPerComponent: 8, bytesPerRow: cgImage.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        // The left midpoint lies inside the colored fill, clear of centered label ink.
        let fillOffset = (cgImage.width * (cgImage.height / 2) + cgImage.width / 20) * 4
        let fillBrightness = (Double(pixels[fillOffset]) + Double(pixels[fillOffset + 1])
            + Double(pixels[fillOffset + 2])) / 3
        var matchingPixels = 0
        for offset in stride(from: 0, to: pixels.count, by: 4) where pixels[offset + 3] > 240 {
            let brightness = (Double(pixels[offset]) + Double(pixels[offset + 1])
                + Double(pixels[offset + 2])) / 3
            let difference = brightness - fillBrightness
            if scheme == .dark ? difference > 45 : difference < -45 {
                matchingPixels += 1
            }
        }
        XCTAssertGreaterThan(
            matchingPixels, 100,
            "Expected \(scheme == .dark ? "lighter" : "darker") foreground than the colored fill"
        )
    }
}
