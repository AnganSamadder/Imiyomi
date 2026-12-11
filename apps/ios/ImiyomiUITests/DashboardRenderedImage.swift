import CoreGraphics
import Foundation
import Vision

enum DashboardRenderedImage {
    static func recognize(_ data: Data) throws -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(data: data).perform([request])
        return request.results ?? []
    }

    static func metricIsVisible(
        _ label: String, count: String, rightColumn: Bool, in results: [VNRecognizedTextObservation]
    ) throws -> Bool {
        let labels = try boxes(for: label, in: results).filter { rightColumn ? $0.midX > 0.5 : $0.midX < 0.5 }
        // Metric values occupy their own line. A numeral inside recommendation
        // prose is not evidence that the card's value remained visible.
        let valueLines = results.filter {
            $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) == count
        }
        let counts = try boxes(for: count, in: valueLines).filter { rightColumn ? $0.midX > 0.5 : $0.midX < 0.5 }
        return labels.contains { labelBox in
            counts.contains { countBox in
                countBox.midY < labelBox.midY && labelBox.midY - countBox.midY < 0.13 &&
                    abs(countBox.minX - labelBox.minX) < 0.06
            }
        }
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
}
