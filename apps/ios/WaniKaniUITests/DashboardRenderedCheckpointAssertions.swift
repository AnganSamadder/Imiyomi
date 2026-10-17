import UIKit
import Vision
import XCTest

/// Reads the actual window captured while the real pull's native spinner was active.
/// The retained pixels survive XCTest's synchronous postgesture idle wait.
@MainActor
enum DashboardRenderedCheckpointAssertions {
    static func assertRetainedContent(in app: XCUIApplication) throws {
        let checkpoint = app.descendants(matching: .any)
            .matching(identifier: "fixture-dashboard-rendered-checkpoint").firstMatch
        XCTAssertTrue(checkpoint.waitForExistence(timeout: 5))
        let value = try XCTUnwrap(checkpoint.value as? String)
        let report = try JSONDecoder().decode(Report.self, from: Data(value.utf8))
        XCTAssertTrue(report.nativeControlRefreshing)
        let data = try XCTUnwrap(Data(base64Encoded: report.image))
        let image = try XCTUnwrap(UIImage(data: data))
        let attachment = XCTAttachment(image: image)
        attachment.name = "Actual window during native pull refresh"
        attachment.lifetime = .keepAlways
        XCTContext.runActivity(named: "Rendered in-flight Dashboard") { $0.add(attachment) }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        let handler = VNImageRequestHandler(data: data)
        try handler.perform([request])
        let results = request.results ?? []
        let lines = results.compactMap { $0.topCandidates(1).first?.string }
        XCTAssertTrue(lines.contains { $0.contains("Refreshing dashboard") }, lines.joined(separator: "\n"))
        try assertMetric("Today’s Lessons", count: "3", rightColumn: false, in: results)
        try assertMetric("Reviews", count: "12", rightColumn: true, in: results)
    }

    private static func assertMetric(
        _ label: String, count: String, rightColumn: Bool, in results: [VNRecognizedTextObservation]
    ) throws {
        let labels = try boxes(for: label, in: results).filter { rightColumn ? $0.midX > 0.5 : $0.midX < 0.5 }
        let counts = try boxes(for: count, in: results).filter { rightColumn ? $0.midX > 0.5 : $0.midX < 0.5 }
        XCTAssertTrue(labels.contains { labelBox in
            counts.contains { countBox in
                countBox.midY < labelBox.midY && labelBox.midY - countBox.midY < 0.13 &&
                    abs(countBox.minX - labelBox.minX) < 0.06
            }
        }, "The captured pixels must show \(label) above \(count) in its metric card")
    }

    private static func boxes(for text: String, in results: [VNRecognizedTextObservation]) throws -> [CGRect] {
        try results.flatMap { observation -> [CGRect] in
            guard let candidate = observation.topCandidates(1).first else { return [] }
            let variants = [text, text.replacingOccurrences(of: "’", with: "'")]
            return try variants.flatMap { variant -> [CGRect] in
                let pattern = "(?<![\\p{L}\\d])" + NSRegularExpression.escapedPattern(for: variant) + "(?![\\p{L}\\d])"
                let expression = try NSRegularExpression(pattern: pattern)
                let fullRange = NSRange(candidate.string.startIndex..., in: candidate.string)
                return try expression.matches(in: candidate.string, range: fullRange)
                    .compactMap { match in
                        guard let range = Range(match.range, in: candidate.string) else { return nil }
                        return try candidate.boundingBox(for: range)?.boundingBox
                    }
            }
        }
    }

    private struct Report: Decodable {
        let image: String
        let nativeControlRefreshing: Bool
    }
}
