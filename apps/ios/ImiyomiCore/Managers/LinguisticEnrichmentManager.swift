import Foundation
import Combine

public struct EnrichedDetail: Sendable {
    public let pitchPatterns: [PitchPattern]
    public let strokeOrderSVG: String?

    public init(pitchPatterns: [PitchPattern], strokeOrderSVG: String?) {
        self.pitchPatterns = pitchPatterns
        self.strokeOrderSVG = strokeOrderSVG
    }

    public static let empty = EnrichedDetail(pitchPatterns: [], strokeOrderSVG: nil)
}

/// Owns pitch accent and stroke order providers, enriching subjects with linguistic data.
@MainActor
public final class LinguisticEnrichmentManager: ObservableObject {
    private let pitchAccentProvider: PitchAccentProvider
    private let loadStrokeOrder: @Sendable (Character) async throws -> String?

    /// Attribution strings for display in Settings.
    public static let attributionEntries: [String] = [
        """
        Stroke diagrams use KanjiVG © 2009–2026 Ulrich Apel. Imiyomi resized, centered, \
        restyled and animated the paths. The original diagrams and these adaptations are \
        licensed under CC BY-SA 3.0.
        """
    ]

    public init() {
        ProductionDependencyConstructionAudit.preconditionProductionMode(
            .linguisticEnrichmentManager
        )
        pitchAccentProvider = PitchAccentProvider()
        let strokes = StrokeOrderProvider()
        loadStrokeOrder = { try await strokes.strokeOrderSVG(for: $0) }
    }

    init(
        pitchAccentProvider: PitchAccentProvider,
        loadStrokeOrder: @escaping @Sendable (Character) async throws -> String?
    ) {
        self.pitchAccentProvider = pitchAccentProvider
        self.loadStrokeOrder = loadStrokeOrder
    }

    public func enrich(subject: SubjectSnapshot) async -> EnrichedDetail {
        guard !Task.isCancelled else { return .empty }
        let characters = subject.characters ?? subject.slug
        let pitch = await pitchAccentProvider.patterns(for: characters, reading: subject.primaryReading ?? "")
        guard !Task.isCancelled else { return .empty }

        // Only kanji details display stroke diagrams.
        guard subject.object == "kanji", let firstChar = characters.first else {
            return EnrichedDetail(pitchPatterns: pitch, strokeOrderSVG: nil)
        }
        let stroke = await withTaskGroup(of: String?.self) { group in
            group.addTask { [loadStrokeOrder] in
                try? await loadStrokeOrder(firstChar)
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(8))
                return nil
            }
            let result = await group.next() ?? nil
            group.cancelAll()
            return result
        }
        guard !Task.isCancelled else { return .empty }
        return EnrichedDetail(pitchPatterns: pitch, strokeOrderSVG: stroke)
    }
}
