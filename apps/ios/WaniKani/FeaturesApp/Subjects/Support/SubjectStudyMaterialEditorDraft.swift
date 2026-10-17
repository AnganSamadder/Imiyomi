import Foundation
import WaniKaniCore

/// The editor's original values stay fixed while fresh material is loaded.
/// Unchanged fields inherit the newest saved value; deliberately cleared fields
/// remain cleared. No draft is rewritten as a side effect of refresh.
struct SubjectStudyMaterialEditBaseline {
    let meaningNote: String?
    let readingNote: String?
    let meaningSynonyms: [String]

    init(material: StudyMaterialSnapshot?) {
        let normalized = SubjectStudyMaterialMutationPayload(
            subjectID: material?.subjectID ?? 0, meaningNote: material?.meaningNote,
            readingNote: material?.readingNote, meaningSynonyms: material?.meaningSynonyms ?? []
        ).normalized
        meaningNote = normalized.meaningNote
        readingNote = normalized.readingNote
        meaningSynonyms = normalized.meaningSynonyms
    }

    func merging(
        _ edited: SubjectStudyMaterialMutationPayload,
        with fresh: StudyMaterialSnapshot?
    ) -> SubjectStudyMaterialMutationPayload {
        let edited = edited.normalized
        return SubjectStudyMaterialMutationPayload(
            subjectID: edited.subjectID,
            meaningNote: edited.meaningNote == meaningNote ? fresh?.meaningNote : edited.meaningNote,
            readingNote: edited.readingNote == readingNote ? fresh?.readingNote : edited.readingNote,
            meaningSynonyms: edited.meaningSynonyms == meaningSynonyms
                ? fresh?.meaningSynonyms ?? [] : edited.meaningSynonyms
        )
    }
}

/// Owns the editable text independently from the shared mutation ledger.
/// Adopting or recovering another page's frozen attempt never replaces it.
struct SubjectStudyMaterialEditorDraft {
    var meaningNote: String
    var readingNote: String
    var meaningSynonyms: [String]
    var synonymInput = ""
    let baseline: SubjectStudyMaterialEditBaseline

    init(material: StudyMaterialSnapshot?, frozen: SubjectStudyMaterialMutationPayload? = nil) {
        baseline = SubjectStudyMaterialEditBaseline(material: material)
        if let frozen {
            meaningNote = frozen.meaningNote ?? ""
            readingNote = frozen.readingNote ?? ""
            meaningSynonyms = frozen.meaningSynonyms
        } else {
            meaningNote = material?.meaningNote ?? ""
            readingNote = material?.readingNote ?? ""
            meaningSynonyms = material?.meaningSynonyms ?? []
        }
    }

    func differs(from attempt: SubjectStudyMaterialMutationAttempt, hasReadings: Bool) -> Bool {
        SubjectStudyMaterialMutationPayload(
            subjectID: attempt.payload.subjectID, meaningNote: meaningNote,
            readingNote: hasReadings ? readingNote : nil, meaningSynonyms: meaningSynonyms
        ).normalized != attempt.payload.normalized
    }
}
