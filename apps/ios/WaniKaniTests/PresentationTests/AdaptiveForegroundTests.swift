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

    func test_primaryButtonFollowsAppearanceForEnabledAndDisabledStatesAtLargerText() throws {
        for scheme in [ColorScheme.light, .dark] {
            for enabled in [true, false] {
                let image = try render(
                    AppPrimaryButton(title: "Next Subject") {}
                        .disabled(!enabled)
                        .dynamicTypeSize(.accessibility1)
                        .frame(width: 340),
                    scheme: scheme
                )
                try assertForeground(in: image, scheme: scheme)
            }
        }
    }

    private func makeSubject(characters: String?, images: [CharacterImage] = []) -> SubjectSnapshot {
        SubjectSnapshot(
            id: 1, object: "radical", characters: characters, characterImages: images,
            slug: "inside", level: 4,
            meanings: [MeaningSnapshot(meaning: "Inside", primary: true, acceptedAnswer: true)], readings: []
        )
    }

    private func render<Content: View>(_ content: Content, scheme: ColorScheme) throws -> UIImage {
        let renderer = ImageRenderer(content: content.environment(\.colorScheme, scheme))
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
        var matchingPixels = 0
        for offset in stride(from: 0, to: pixels.count, by: 4) where pixels[offset + 3] > 240 {
            let channels = [pixels[offset], pixels[offset + 1], pixels[offset + 2]]
            if scheme == .dark ? channels.allSatisfy({ $0 > 210 }) : channels.allSatisfy({ $0 < 65 }) {
                matchingPixels += 1
            }
        }
        XCTAssertGreaterThan(matchingPixels, 100, "Expected visible \(scheme == .dark ? "light" : "dark") foreground")
    }
}
