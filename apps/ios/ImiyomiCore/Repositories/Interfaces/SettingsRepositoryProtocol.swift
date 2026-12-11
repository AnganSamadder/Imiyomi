import Foundation

public protocol SettingsRepositoryProtocol: Sendable {
    func loadStudySettings() async -> StudySettingsSnapshot
    func saveStudySettings(_ settings: StudySettingsSnapshot) async
}
