import Foundation

public enum SubjectPaginationError: Error, Equatable {
    case invalidNextURL
    case repeatedPage
}
