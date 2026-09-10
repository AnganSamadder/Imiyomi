import Foundation
import WaniKaniCore

enum LessonRelatedSubjectIdentity: Equatable {
    case characters(String)
    case artwork(URL)
    case slug(String)
}

struct LessonRelatedSubjectPresentation: Identifiable, Equatable {
    enum Context: Equatable {
        case study
        case quiz
    }

    let subject: SubjectSnapshot
    let identity: LessonRelatedSubjectIdentity
    let context: Context

    init(subject: SubjectSnapshot, context: Context = .study) {
        self.subject = subject
        self.context = context
        if let characters = subject.characters?.trimmingCharacters(in: .whitespacesAndNewlines),
           !characters.isEmpty {
            identity = .characters(characters)
        } else if let artworkURL = subject.preferredCharacterImageURL {
            identity = .artwork(artworkURL)
        } else {
            // A radical's slug can be its answer, not a safe missing-glyph fallback.
            identity = .slug(context == .quiz ? "Character unavailable" : subject.slug)
        }
    }

    var id: Int { subject.id }

    var headerTitle: String {
        if context == .quiz {
            if case .characters(let characters) = identity { return characters }
            return "Lesson Quiz"
        }
        return subject.characters ?? subject.primaryMeaning ?? "Lessons"
    }

    var meaning: String {
        subject.primaryMeaning ?? subject.slug
    }

    var accessibilityLabel: String {
        let type = subject.object.replacingOccurrences(of: "_", with: " ").capitalized
        // The quiz prompt must not announce the meaning before the learner answers.
        // Answered-side details remain available through the separate feedback flow.
        if context == .quiz {
            switch identity {
            case .characters(let characters): return "\(characters), \(type)"
            case .artwork: return "\(type), image character"
            case .slug: return "\(type), character unavailable"
            }
        }
        switch identity {
        case .characters(let characters):
            return "\(characters), \(type), \(meaning)"
        case .artwork:
            return "\(type) \(meaning), image character"
        case .slug(let slug):
            return "\(slug), \(type), \(meaning)"
        }
    }
}
