import Foundation
@testable import WaniKaniCore

final class ReferenceFaultFiles: OfflineReferenceFiles, @unchecked Sendable {
    private let base: LocalOfflineReferenceFiles
    private let lock = NSLock()
    private var nextFailure: String?
    private var removalFails = false
    init(directory: URL) { base = LocalOfflineReferenceFiles(directory: directory) }
    func failNextWrite(containing value: String) {
        lock.lock()
        defer { lock.unlock() }
        nextFailure = value
    }
    func read(_ name: String) throws -> Data? { try base.read(name) }
    func payloadFilenames() throws -> [String] { try base.payloadFilenames() }
    func failNextRemoval() { lock.lock(); defer { lock.unlock() }; removalFails = true }
    func remove(_ name: String) throws {
        let fails: Bool = {
            lock.lock(); defer { lock.unlock() }
            guard removalFails, name.hasSuffix(".reference.json") else { return false }
            removalFails = false
            return true
        }()
        if fails { throw OfflineReferenceError.storageVerificationFailed }
        try base.remove(name)
    }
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
