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
    private let strokeOrderProvider: StrokeOrderProvider

    /// Attribution strings for display in Settings.
    public static let attributionEntries: [String] = [
        "JPDict word data from 10ten Japanese Reader (primary pitch source)",
        "Kanjium pitch-accent data by Uros O. (CC BY-SA 4.0)",
        "KanjiVG stroke-order diagrams by Ulrich Apel (CC BY-SA 3.0)"
    ]

    public init() {
        ProductionDependencyConstructionAudit.preconditionProductionMode(
            .linguisticEnrichmentManager
        )
        pitchAccentProvider = PitchAccentProvider()
        strokeOrderProvider = StrokeOrderProvider()
    }

    public func enrich(subject: SubjectSnapshot) async -> EnrichedDetail {
        let characters = subject.characters ?? subject.slug
        let reading = subject.primaryReading ?? ""

        // The provider shares one bounded cold-dictionary load between readers.
        // A three-second UI race used to cancel that load before it could cache.
        async let pitchTask = pitchAccentProvider.patterns(for: characters, reading: reading)

        async let strokeTask: String? = {
            guard let firstChar = characters.first else { return nil as String? }
            return await withTaskGroup(of: String?.self) { group in
                group.addTask {
                    try? await self.strokeOrderProvider.strokeOrderSVG(for: firstChar)
                }
                group.addTask {
                    // Stroke-order network fetches are heavier than pitch lookups.
                    // Give them more time to complete before timing out.
                    try? await Task.sleep(nanoseconds: 8_000_000_000)
                    return nil
                }
                let result = await group.next() ?? nil
                group.cancelAll()
                return result
            }
        }()

        let (pitch, stroke) = await (pitchTask, strokeTask)
        guard !Task.isCancelled else { return .empty }
        return EnrichedDetail(pitchPatterns: pitch, strokeOrderSVG: stroke)
    }
}
