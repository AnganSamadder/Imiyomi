import XCTest

@testable import WaniKaniCore

final class OfflineReferenceAdmissionTests: XCTestCase {
    func test_neverDownloadedAdmissionIsDistinctFromDurablyDeniedAuthority() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "ReferenceAdmission-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let scope = OfflineReferenceIdentity.digest("synthetic-admission-token")
        let now = Date()
        XCTAssertNoThrow(try store.authority.validateLegacyPreviewAdmission(credentialScope: scope, at: now))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
        let attempt = try store.authority.begin(credentialScope: scope)
        try store.authority.finishFailure(attempt, allowPrevious: false, at: now)
        let reconstructed = OfflineReferenceStore(directory: directory)
        XCTAssertThrowsError(
            try reconstructed.authority.validateLegacyPreviewAdmission(credentialScope: scope, at: now)
        ) {
            XCTAssertEqual($0 as? OfflineReferenceError, .accessDenied)
        }
        XCTAssertFalse(reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now))
        XCTAssertThrowsError(
            try reconstructed.authority.validateLegacyPreviewAdmission(
                credentialScope: OfflineReferenceIdentity.digest("another-account"), at: now)
        ) {
            XCTAssertEqual($0 as? OfflineReferenceError, .accountChanged)
        }
    }

    func test_futureAuthorityReturnsItsVersionReasonWithoutRewritingBytes() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "ReferenceAdmission-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("authority-v1.json")
        let bytes = Data("{\"version\":99}".utf8)
        try bytes.write(to: file)
        let store = OfflineReferenceStore(directory: directory)
        XCTAssertThrowsError(
            try store.authority.validateLegacyPreviewAdmission(
                credentialScope: OfflineReferenceIdentity.digest("synthetic-admission-token"), at: Date())
        ) {
            XCTAssertEqual($0 as? OfflineReferenceError, .unsupportedVersion)
        }
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }
}
