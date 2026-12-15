import Foundation
import Testing
@testable import WaniKaniCore

struct KeychainWrapperTests {
    @Test(arguments: ["", "fixture-token", "日本語テスト", String(repeating: "a", count: 10_000)])
    func test_save_string_roundTrips(value: String) throws {
        try withKeychain { store, key in
            try store.save(value, forKey: key)
            #expect(try store.retrieveString(forKey: key) == value)
        }
    }

    @Test
    func test_save_duplicate_updatesExistingValue() throws {
        try withKeychain { store, key in
            try store.save("fixture-first", forKey: key)
            try store.save("fixture-replacement", forKey: key)
            #expect(try store.retrieveString(forKey: key) == "fixture-replacement")
        }
    }

    @Test
    func test_save_data_roundTripsAndRejectsInvalidUTF8() throws {
        try withKeychain { store, key in
            let bytes = Data([0xFF, 0xFE])
            try store.save(bytes, forKey: key)
            #expect(try store.retrieve(forKey: key) == bytes)
            do {
                _ = try store.retrieveString(forKey: key)
                Issue.record("Expected invalidData for non-UTF8 credential bytes")
            } catch KeychainError.invalidData {
                // The binary credential remains readable through the data API.
            }
        }
    }

    @Test
    func test_delete_isIdempotentAndMissingReadThrows() throws {
        try withKeychain { store, key in
            try store.delete(forKey: key)
            try store.save("fixture-token", forKey: key)
            try store.delete(forKey: key)
            try store.delete(forKey: key)
            do {
                _ = try store.retrieveString(forKey: key)
                Issue.record("Expected itemNotFound after credential deletion")
            } catch KeychainError.itemNotFound {
                // Missing credentials are distinct from other read failures.
            }
        }
    }

    @Test
    func test_differentServices_isolateCredentials() throws {
        try withKeychain { first, key in
            try withKeychain { second, secondKey in
                #expect(key == secondKey)
                try first.save("fixture-first", forKey: key)
                do {
                    _ = try second.retrieveString(forKey: secondKey)
                    Issue.record("A different service must not read the first credential")
                } catch KeychainError.itemNotFound {
                    // Both stores use the same account key and distinct service identifiers.
                }
                try second.save("fixture-second", forKey: secondKey)
                #expect(try first.retrieveString(forKey: key) == "fixture-first")
                #expect(try second.retrieveString(forKey: secondKey) == "fixture-second")
            }
        }
    }
}

private func withKeychain(_ body: (KeychainWrapper, String) throws -> Void) throws {
    let service = "com.wanikani.app.tests.\(UUID().uuidString)"
    let key = "apiToken"
    let store = KeychainWrapper(service: service)
    defer {
        do {
            try store.delete(forKey: key)
        } catch {
            Issue.record("Could not remove the synthetic credential from its unique test service")
        }
    }
    try body(store, key)
}
