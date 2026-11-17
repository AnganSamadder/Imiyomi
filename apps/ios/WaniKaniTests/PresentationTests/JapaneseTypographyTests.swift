import SwiftUI
import XCTest
@testable import WaniKani

@MainActor
final class JapaneseTypographyTests: XCTestCase {
    func test_studyGlyphsUseJapaneseFormsEvenWithChineseLanguagePreference() throws {
        // These Han characters have visibly different Japanese and Chinese forms.
        for sample in ["新", "直", "骨", "新しい"] {
            for size in [DynamicTypeSize.large, .accessibility3] {
                for scheme in [ColorScheme.light, .dark] {
                    let text = Text(verbatim: sample).font(.title.bold())
                    let actual = try render(text.japaneseTypesetting(), size: size, scheme: scheme)
                    let japanese = try render(text.typesettingLanguage(
                        .explicit(Locale.Language(languageCode: .japanese))
                    ), size: size, scheme: scheme)
                    let chinese = try render(text, size: size, scheme: scheme)
                    if sample == "新", size == .large, scheme == .light {
                        for (name, image) in [("Chinese fallback", chinese), ("Japanese glyph", actual)] {
                            let attachment = XCTAttachment(image: image)
                            attachment.name = name
                            attachment.lifetime = .keepAlways
                            add(attachment)
                        }
                    }
                    XCTAssertEqual(actual.pngData(), japanese.pngData(), "Japanese forms: \(sample)")
                    XCTAssertNotEqual(
                        japanese.pngData(), chinese.pngData(),
                        "Control must expose regional fallback: \(sample)"
                    )
                }
            }
        }
    }

    func test_englishFontAndDynamicTypeArePreserved() throws {
        let text = Text(verbatim: "Reviews 1,234").font(.title.bold())
        let actual = try render(text.japaneseTypesetting())
        XCTAssertEqual(actual.pngData(), try render(text).pngData())
        let large = try render(text.japaneseTypesetting(), size: .accessibility3)
        XCTAssertGreaterThan(large.size.width, actual.size.width)
        XCTAssertGreaterThan(large.size.height, actual.size.height)
    }

    private func render<Content: View>(
        _ content: Content, size: DynamicTypeSize = .large, scheme: ColorScheme = .light
    ) throws -> UIImage {
        let renderer = ImageRenderer(content: content
            .fixedSize()
            .padding(8)
            .foregroundStyle(scheme == .light ? Color.black : .white)
            .background(scheme == .light ? Color.white : .black)
            .typesettingLanguage(.explicit(Locale.Language(identifier: "zh-Hans")))
            .environment(\.locale, Locale(identifier: "en_US"))
            .environment(\.dynamicTypeSize, size)
            .environment(\.colorScheme, scheme))
        renderer.scale = 2
        return try XCTUnwrap(renderer.uiImage)
    }
}
