import CoreGraphics
import CoreText
import Foundation
import ImageIO
import XCTest

final class DashboardRenderedImageTests: XCTestCase {
    func test_missingMetricDoesNotAcceptRecommendationFooter() throws {
        let results = try DashboardRenderedImage.recognize(DashboardImageFixture.data(showsLessonCount: false))
        XCTAssertTrue(results.contains { $0.topCandidates(1).first?.string.contains("3 recommended") == true })
        XCTAssertTrue(try DashboardRenderedImage.metricIsVisible("Reviews", count: "12", rightColumn: true, in: results))
        XCTAssertFalse(try DashboardRenderedImage.metricIsVisible(
            "Today’s Lessons", count: "3", rightColumn: false, in: results
        ))
    }

    func test_visibleMetricValuesRemainAccepted() throws {
        let results = try DashboardRenderedImage.recognize(DashboardImageFixture.data(showsLessonCount: true))
        XCTAssertTrue(try DashboardRenderedImage.metricIsVisible(
            "Today’s Lessons", count: "3", rightColumn: false, in: results
        ))
        XCTAssertTrue(try DashboardRenderedImage.metricIsVisible("Reviews", count: "12", rightColumn: true, in: results))
    }
}

enum DashboardImageFixture {
    static func data(showsLessonCount: Bool) throws -> Data {
        let width = 804
        let height = 1_748
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        draw("Today’s Lessons", x: 56, y: 780, size: 28, in: context)
        draw("Reviews", x: 436, y: 780, size: 28, in: context)
        if showsLessonCount { draw("3", x: 56, y: 710, size: 40, in: context) }
        draw("12", x: 436, y: 710, size: 40, in: context)
        draw("3 recommended today. 3 available.", x: 32, y: 620, size: 24, in: context)
        draw("Refreshing dashboard...", x: 64, y: 500, size: 28, in: context)
        let image = try XCTUnwrap(context.makeImage())
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private static func draw(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, in context: CGContext) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let string = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ])
        context.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(CTLineCreateWithAttributedString(string), context)
    }
}
