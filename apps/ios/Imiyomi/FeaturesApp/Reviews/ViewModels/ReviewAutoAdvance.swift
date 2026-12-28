import Foundation
import WaniKaniCore

/// A narrower presentation choice after grading. The checker remains the only
/// authority on correctness, including synonyms and spelling tolerance.
enum ReviewAutoAdvance {
    /// Bind the opt-in to the user verified at bootstrap and the credential
    /// used for that sync. Replacing a token requires a new opt-in.
    static func verifiedOwner(accountScope: String?, userIDs: [String], manifestData: Data?) -> String? {
        guard let accountScope, !accountScope.isEmpty, userIDs.count == 1,
              let userID = userIDs.first, !userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let manifestData, let manifest = try? JSONDecoder().decode(CachedAccountManifest.self, from: manifestData),
              manifest.version == CachedAccountManifest.currentVersion, manifest.successfulSyncAt != nil,
              manifest.accountScope == accountScope,
              manifest.userIdentityHash == CachedAccountIdentityHasher.hash(userID) else { return nil }
        return CachedAccountIdentityHasher.hash("reviewAutoAdvance.\(accountScope).\(manifest.userIdentityHash)")
    }

    static func isExactPrimaryAnswer(
        _ answer: String, evaluation: AnswerChecker.Evaluation,
        subject: SubjectSnapshot, kind: AnswerChecker.QuestionKind
    ) -> Bool {
        guard evaluation == .correct else { return false }
        let response = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !response.isEmpty else { return false }
        switch kind {
        case .meaning:
            let primary = subject.meanings.filter(\.primary)
            guard primary.count == 1, let meaning = primary.first, meaning.acceptedAnswer else { return false }
            return response.lowercased() == meaning.meaning.lowercased() &&
                !subject.acceptedReadings.contains { kana($0) == kana(response) }
        case .reading:
            // The saved answer already includes terminal-n conversion and may
            // be displayed in katakana for an on'yomi prompt.
            let primary = subject.readings.filter(\.primary)
            guard primary.count == 1, let reading = primary.first, reading.acceptedAnswer else { return false }
            let submitted = kana(response)
            return submitted == kana(reading.reading) &&
                !subject.acceptedMeanings.contains { kana($0) == submitted }
        }
    }

    // The checker prioritizes the requested kind when both sides match.
    // Keep that grade but wait for the learner to confirm an ambiguous answer.
    private static func kana(_ input: String) -> String {
        let converted = RomajiKanaConverter.convert(input, targetScript: .hiragana)
        return converted.applyingTransform(.hiraganaToKatakana, reverse: true) ?? converted
    }
}
