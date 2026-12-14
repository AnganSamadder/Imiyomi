//
//  ImiyomiUITestsLaunchTests.swift
//  ImiyomiUITests
//
//  Created by Angan Samadder on 1/25/26.
//

import UIKit
import Vision
import XCTest

final class ImiyomiUITestsLaunchTests: XCTestCase {

    // XCTest requires this override to remain a class property.
    // swiftlint:disable:next static_over_final_class
    override class var runsForEachTargetApplicationUIConfiguration: Bool { false }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunch() throws {
        let light = try launchEvidence(for: .light, attachmentName: "Portrait Light Launch")
        let dark = try launchEvidence(for: .dark, attachmentName: "Portrait Dark Launch")

        XCTAssertNotEqual(
            light.screenshot.pngRepresentation,
            dark.screenshot.pngRepresentation,
            "Retained light and dark launch screenshots must be distinct."
        )
        XCTAssertGreaterThan(
            light.averageLuminance, dark.averageLuminance + 0.15,
            "The requested light appearance must render materially lighter than dark appearance."
        )
    }

    @MainActor
    private func launchEvidence(
        for appearance: UITestAppearance,
        attachmentName: String
    ) throws -> LaunchEvidence {
        let app = UITestApplicationFactory.make(appearance: appearance)
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        XCTAssertEqual(XCUIDevice.shared.appearance, appearance.deviceAppearance)
        XCTAssertEqual(
            Array(app.launchArguments.suffix(2)),
            ["-darkModeEnabled", appearance.darkModePreferenceArgument]
        )
        app.launch()

        XCTAssertTrue(
            app.secureTextFields["wanikani-api-token-field"].waitForExistence(timeout: 5),
            "The synthetic signed-out fixture must reach its stable launch screen."
        )
        let welcomeTitle = app.staticTexts["Imiyomi"]
        let welcomeSubtitle = app.staticTexts["Unofficial WaniKani client"]
        XCTAssertTrue(
            welcomeTitle.waitForExistence(timeout: 5) && welcomeTitle.isHittable,
            "The welcome title must be visible before launch evidence is captured."
        )
        XCTAssertTrue(
            welcomeSubtitle.waitForExistence(timeout: 5) && welcomeSubtitle.isHittable,
            "The welcome subtitle must be visible before launch evidence is captured."
        )
        let screenshot = try waitForRenderedSemanticHeader(of: app)
        try app.performAccessibilityAudit()
        XCTAssertEqual(XCUIDevice.shared.orientation, .portrait)
        XCTAssertGreaterThan(screenshot.image.size.height, screenshot.image.size.width)

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = attachmentName
        attachment.lifetime = .keepAlways
        add(attachment)

        app.terminate()
        return try LaunchEvidence(
            screenshot: screenshot,
            averageLuminance: averageLuminance(of: screenshot)
        )
    }

    private func waitForRenderedSemanticHeader(
        of app: XCUIApplication,
        requiredText: [String] = ["Imiyomi", "Unofficial WaniKani client"],
        maximumAttempts: Int = 3
    ) throws -> XCUIScreenshot {
        var lastRecognizedText: [String] = []
        for _ in 0..<maximumAttempts {
            let screenshot = app.screenshot()
            lastRecognizedText = recognizedText(in: screenshot)
            let renderedText = lastRecognizedText.joined(separator: " ")
            if requiredText.allSatisfy(renderedText.localizedCaseInsensitiveContains) {
                return screenshot
            }
        }

        XCTFail(
            "The launch screen must settle with its semantic header rendered before capture. " +
                "Recognized text: \(lastRecognizedText)"
        )
        throw LaunchEvidenceError.semanticHeaderNotRendered
    }

    private func recognizedText(in screenshot: XCUIScreenshot) -> [String] {
        guard let image = UIImage(data: screenshot.pngRepresentation),
              let cgImage = image.cgImage else {
            return []
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        do {
            try VNImageRequestHandler(cgImage: cgImage).perform([request])
        } catch {
            return []
        }
        return request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
    }

    private func averageLuminance(of screenshot: XCUIScreenshot) throws -> Double {
        guard let image = UIImage(data: screenshot.pngRepresentation),
              let cgImage = image.cgImage else {
            XCTFail("The retained launch screenshot must decode as a CGImage.")
            return 0
        }

        let sampleWidth = 32
        let sampleHeight = max(1, sampleWidth * cgImage.height / cgImage.width)
        let bytesPerRow = sampleWidth * 4
        var pixels = [UInt8](repeating: 0, count: sampleHeight * bytesPerRow)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue |
            CGBitmapInfo.byteOrder32Big.rawValue

        guard let context = CGContext(
            data: &pixels,
            width: sampleWidth,
            height: sampleHeight,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo
        ) else {
            XCTFail("The retained launch screenshot must support luminance sampling.")
            return 0
        }

        context.interpolationQuality = .high
        context.draw(
            cgImage,
            in: CGRect(x: 0, y: 0, width: sampleWidth, height: sampleHeight)
        )

        var luminance = 0.0
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let red = Double(pixels[offset]) / 255
            let green = Double(pixels[offset + 1]) / 255
            let blue = Double(pixels[offset + 2]) / 255
            luminance += (0.2126 * red) + (0.7152 * green) + (0.0722 * blue)
        }
        return luminance / Double(sampleWidth * sampleHeight)
    }
}

private struct LaunchEvidence {
    let screenshot: XCUIScreenshot
    let averageLuminance: Double
}

private enum LaunchEvidenceError: Error {
    case semanticHeaderNotRendered
}
