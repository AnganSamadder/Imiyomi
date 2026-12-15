import UIKit
import XCTest

@MainActor
final class AdaptiveForegroundUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { application?.terminate() }

    func test_lessonGlyphAndNavigationAdaptToAppearance() throws {
        for (appearance, largeText) in [(UITestAppearance.light, false), (.dark, false), (.dark, true)] {
            let arguments = ["-UITestingInitialLessons"] + (largeText ? [
                "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityMedium.rawValue
            ] : [])
            let app = launch(appearance: appearance, arguments: arguments)
            let glyph = app.descendants(matching: .any)["lesson-subject-identity"].firstMatch
            let next = app.buttons["lesson-next-subject-button"]
            XCTAssertTrue(glyph.waitForExistence(timeout: 8))
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            try assertInk(glyph, light: appearance == .dark)
            // The locked WaniKani palette has dark fills in Light and pale fills
            // in Dark, so a filled action uses the opposite ink to body text.
            try assertInk(next, light: appearance == .light)
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Lesson foreground \(appearance) large text \(largeText)"
            capture.lifetime = .keepAlways
            add(capture)
            let previousSubject = glyph.label
            XCTAssertTrue(next.isHittable && next.isEnabled)
            next.tap()
            wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label != %@", previousSubject),
                object: glyph
            )], timeout: 5)
            let previous = app.buttons["lesson-previous-subject-button"]
            XCTAssertTrue(previous.isEnabled && previous.isHittable)
            previous.tap()
            wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label == %@", previousSubject),
                object: glyph
            )], timeout: 5)
            try assertInk(glyph, light: appearance == .dark)
            app.terminate()
        }
    }

    private func assertInk(_ element: XCUIElement, light: Bool) throws {
        let ink = try inkCounts(element, light: light)
        XCTAssertGreaterThan(ink.matching, 100, "The subject/action must use visible adaptive ink")
        XCTAssertLessThan(ink.opposite, 100, "Fixed ink from the opposite appearance must be absent")
    }

    private func inkCounts(_ element: XCUIElement, light: Bool) throws -> (matching: Int, opposite: Int) {
        let screenshot = try XCTUnwrap(element.screenshot().image.cgImage)
        // Rounded corners and surrounding surfaces must not count as label ink.
        let bounds = CGRect(x: 0, y: 0, width: screenshot.width, height: screenshot.height)
        let cgImage = try XCTUnwrap(screenshot.cropping(to: bounds.insetBy(
            dx: bounds.width * 0.12, dy: bounds.height * 0.15
        )))
        var pixels = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: cgImage.width, height: cgImage.height,
            bitsPerComponent: 8, bytesPerRow: cgImage.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        let matches = stride(from: 0, to: pixels.count, by: 4).filter { offset in
            let channels = [pixels[offset], pixels[offset + 1], pixels[offset + 2]]
            return light ? channels.allSatisfy { $0 > 210 } : channels.allSatisfy { $0 < 65 }
        }.count
        let oppositeInk = stride(from: 0, to: pixels.count, by: 4).filter { offset in
            let channels = [pixels[offset], pixels[offset + 1], pixels[offset + 2]]
            return light ? channels.allSatisfy { $0 < 65 } : channels.allSatisfy { $0 > 210 }
        }.count
        return (matches, oppositeInk)
    }

    private func launch(appearance: UITestAppearance, arguments: [String]) -> XCUIApplication {
        application?.terminate()
        let app = UITestApplicationFactory.make(colorTheme: "wanikani", appearance: appearance)
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"
        ] + arguments
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        return app
    }
}
