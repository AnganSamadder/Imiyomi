import Foundation

public enum OfficialReadPaginationError: Error, Equatable {
    case invalidNextURL
    case repeatedPage
}
