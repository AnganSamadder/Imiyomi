import Foundation
@testable import WaniKaniCore

final class ReferenceFaultFiles: OfflineReferenceFiles, @unchecked Sendable {
    private let base: LocalOfflineReferenceFiles
    private let lock = NSLock()
    private var nextFailure: String?
    init(directory: URL) { base = LocalOfflineReferenceFiles(directory: directory) }
    func failNextWrite(containing value: String) {
        lock.lock()
        defer { lock.unlock() }
        nextFailure = value
    }
    func read(_ name: String) throws -> Data? { try base.read(name) }
    func remove(_ name: String) throws { try base.remove(name) }
    func write(_ name: String, data: Data) throws {
        let fails: Bool = {
            lock.lock()
            defer { lock.unlock() }
            guard let match = nextFailure, name.contains(match) else { return false }
            nextFailure = nil
            return true
        }()
        if fails { throw OfflineReferenceError.storageVerificationFailed }
        try base.write(name, data: data)
    }
}
