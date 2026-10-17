import UIKit
import Vision
import XCTest

/// Reads the actual window captured while the real pull's native spinner was active.
/// The retained pixels survive XCTest's synchronous postgesture idle wait.
@MainActor
enum DashboardRenderedCheckpointAssertions {
    static func generation(in app: XCUIApplication) throws -> Int { try report(in: app).generation }

    static func assertRetainedContent(in app: XCUIApplication, after generation: Int) throws {
        let report = try report(in: app)
        XCTAssertGreaterThan(report.generation, generation, "The pull must produce a new window capture")
        XCTAssertTrue(report.nativeControlRefreshing)
        let data = try XCTUnwrap(Data(base64Encoded: report.image))
        let image = try XCTUnwrap(UIImage(data: data))
        let attachment = XCTAttachment(image: image)
        attachment.name = "Actual window during native pull refresh"
        attachment.lifetime = .keepAlways
        XCTContext.runActivity(named: "Rendered in-flight Dashboard") { $0.add(attachment) }

        let results = try DashboardRenderedImage.recognize(data)
        let lines = results.compactMap { $0.topCandidates(1).first?.string }
        XCTAssertTrue(lines.contains { $0.contains("Refreshing dashboard") }, lines.joined(separator: "\n"))
        try assertMetric("Today’s Lessons", count: "3", rightColumn: false, in: results)
        try assertMetric("Reviews", count: "12", rightColumn: true, in: results)
    }

    private static func report(in app: XCUIApplication) throws -> Report {
        let checkpoint = app.descendants(matching: .any)
            .matching(identifier: "fixture-dashboard-rendered-checkpoint").firstMatch
        XCTAssertTrue(checkpoint.waitForExistence(timeout: 5))
        let value = try XCTUnwrap(checkpoint.value as? String)
        return try JSONDecoder().decode(Report.self, from: Data(value.utf8))
    }

    private static func assertMetric(
        _ label: String, count: String, rightColumn: Bool, in results: [VNRecognizedTextObservation]
    ) throws {
        XCTAssertTrue(
            try DashboardRenderedImage.metricIsVisible(label, count: count, rightColumn: rightColumn, in: results),
            "The captured pixels must show \(label) above \(count) in its metric card"
        )
    }

    private struct Report: Decodable {
        let image: String
        let nativeControlRefreshing: Bool
        let generation: Int
    }
}
