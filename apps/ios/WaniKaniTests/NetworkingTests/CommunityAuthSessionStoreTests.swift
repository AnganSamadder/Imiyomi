import Foundation
import XCTest
@testable import WaniKaniCore

final class CommunityAuthSessionStoreTests: XCTestCase {
    func test_currentAuthToken_whenStoreIsNew_returnsNil() async throws {
        let store = InMemoryCommunityAuthSessionStore()

        let token = try await store.currentAuthToken()

        XCTAssertNil(token)
    }

    func test_saveAndDeleteAuthToken_whenPersistenceSucceeds_returnsExplicitOutcomes() async throws {
        let store = InMemoryCommunityAuthSessionStore()

        let saved = try await store.saveAuthToken("test-token")
        let token = try await store.currentAuthToken()
        let deleted = try await store.deleteAuthToken()
        let deletedAgain = try await store.deleteAuthToken()
        let tokenAfterDelete = try await store.currentAuthToken()

        XCTAssertEqual(saved, .saved)
        XCTAssertEqual(token, "test-token")
        XCTAssertEqual(deleted, .deleted)
        XCTAssertEqual(deletedAgain, .alreadyAbsent)
        XCTAssertNil(tokenAfterDelete)
    }

    func test_clearAccountData_whenCalledRepeatedly_distinguishesClearedFromAlreadyClear() async throws {
        let store = InMemoryCommunityAuthSessionStore(token: "initial")

        let cleared = try await store.clearAccountData()
        let clearedAgain = try await store.clearAccountData()
        let tokenAfterClear = try await store.currentAuthToken()

        XCTAssertEqual(cleared, .accountCleared)
        XCTAssertEqual(clearedAgain, .accountAlreadyClear)
        XCTAssertNil(tokenAfterClear)
    }

    func test_setAuthToken_compatibilityEntryPoint_usesTypedSaveAndDeleteOutcomes() async throws {
        let store = InMemoryCommunityAuthSessionStore()

        let saved = try await store.setAuthToken("compatibility-token")
        let deleted = try await store.setAuthToken(nil)
        let tokenAfterDelete = try await store.currentAuthToken()

        XCTAssertEqual(saved, .saved)
        XCTAssertEqual(deleted, .deleted)
        XCTAssertNil(tokenAfterDelete)
    }

    func test_fixtureRecorder_whenSaveFailsOnce_preservesTokenAndRetrySucceeds() async throws {
        let store = CommunityFixtureAuthSessionRecorder(
            token: "original",
            failsOnce: [.save]
        )

        await XCTAssertThrowsErrorAsync(
            try await store.saveAuthToken("replacement")
        ) { error in
            XCTAssertEqual(error as? CommunityAuthSessionPersistenceError, .saveFailed)
        }
        let tokenAfterFailure = try await store.currentAuthToken()
        XCTAssertEqual(tokenAfterFailure, "original")

        let retryOutcome = try await store.saveAuthToken("replacement")
        let tokenAfterRetry = try await store.currentAuthToken()
        let operations = await store.recordedOperations()
        XCTAssertEqual(retryOutcome, .saved)
        XCTAssertEqual(tokenAfterRetry, "replacement")
        XCTAssertEqual(operations, [.save, .load, .save, .load])
    }

    func test_fixtureRecorder_whenDeleteFailsOnce_preservesTokenAndRetrySucceeds() async throws {
        let store = CommunityFixtureAuthSessionRecorder(
            token: "original",
            failsOnce: [.delete]
        )

        await XCTAssertThrowsErrorAsync(
            try await store.deleteAuthToken()
        ) { error in
            XCTAssertEqual(error as? CommunityAuthSessionPersistenceError, .deleteFailed)
        }
        let tokenAfterFailure = try await store.currentAuthToken()
        XCTAssertEqual(tokenAfterFailure, "original")

        let retryOutcome = try await store.deleteAuthToken()
        let tokenAfterRetry = try await store.currentAuthToken()
        XCTAssertEqual(retryOutcome, .deleted)
        XCTAssertNil(tokenAfterRetry)
    }

    func test_fixtureRecorder_whenAccountClearFailsOnce_preservesTokenAndRetrySucceeds() async throws {
        let store = CommunityFixtureAuthSessionRecorder(
            token: "original",
            failsOnce: [.accountClear]
        )

        await XCTAssertThrowsErrorAsync(
            try await store.clearAccountData()
        ) { error in
            XCTAssertEqual(error as? CommunityAuthSessionPersistenceError, .accountClearFailed)
        }
        let tokenAfterFailure = try await store.currentAuthToken()
        XCTAssertEqual(tokenAfterFailure, "original")

        let retryOutcome = try await store.clearAccountData()
        let tokenAfterRetry = try await store.currentAuthToken()
        XCTAssertEqual(retryOutcome, .accountCleared)
        XCTAssertNil(tokenAfterRetry)
    }

    func test_fixtureRecorder_whenLoadFailsOnce_exposesFailureThenReadsWithoutMutation() async throws {
        let store = CommunityFixtureAuthSessionRecorder(
            token: "original",
            failsOnce: [.load]
        )

        await XCTAssertThrowsErrorAsync(
            try await store.currentAuthToken()
        ) { error in
            XCTAssertEqual(error as? CommunityAuthSessionPersistenceError, .loadFailed)
        }

        let tokenAfterRetry = try await store.currentAuthToken()
        XCTAssertEqual(tokenAfterRetry, "original")
    }

    func test_saveAuthToken_whenTokenIsEmpty_rejectsWithoutMutation() async throws {
        let store = InMemoryCommunityAuthSessionStore(token: "original")

        await XCTAssertThrowsErrorAsync(
            try await store.saveAuthToken("")
        ) { error in
            XCTAssertEqual(error as? CommunityAuthSessionPersistenceError, .invalidToken)
        }

        let tokenAfterFailure = try await store.currentAuthToken()
        XCTAssertEqual(tokenAfterFailure, "original")
    }

    func test_saveAuthToken_whenTokenContainsOnlyWhitespace_rejectsWithoutMutation() async throws {
        let stores: [any CommunityAuthSessionStore] = [
            InMemoryCommunityAuthSessionStore(token: "original"),
            CommunityFixtureAuthSessionRecorder(token: "original")
        ]

        for store in stores {
            await XCTAssertThrowsErrorAsync(
                try await store.saveAuthToken(" \n\t ")
            ) { error in
                XCTAssertEqual(error as? CommunityAuthSessionPersistenceError, .invalidToken)
            }

            let tokenAfterFailure = try await store.currentAuthToken()
            XCTAssertEqual(tokenAfterFailure, "original")
        }
    }

    func test_saveAuthToken_whenTokenHasPasteWhitespace_normalizesBeforePersistence() async throws {
        let stores: [any CommunityAuthSessionStore] = [
            InMemoryCommunityAuthSessionStore(),
            CommunityFixtureAuthSessionRecorder()
        ]

        for store in stores {
            let outcome = try await store.saveAuthToken(" \ncommunity-token\t ")
            let persistedToken = try await store.currentAuthToken()

            XCTAssertEqual(outcome, .saved)
            XCTAssertEqual(persistedToken, "community-token")
        }
    }

    func test_authenticatedMutation_whenCredentialLoadFails_doesNotReachTransport() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            MockURLProtocol.requestHandler = nil
        }
        MockURLProtocol.requestHandler = { request in
            XCTFail("Credential failure must prevent outbound transport dispatch")
            return (
                HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 500,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data()
            )
        }
        let authStore = CommunityFixtureAuthSessionRecorder(
            token: "fixture-token",
            failsOnce: [.load]
        )
        let client = DiscourseAPIClient(
            baseURL: URL(string: "https://community.example.test")!,
            session: session,
            authStore: authStore,
            requestPolicy: .allowAll
        )

        await XCTAssertThrowsErrorAsync(
            try await client.like(postId: 42)
        ) { error in
            XCTAssertEqual(error as? CommunityAuthSessionPersistenceError, .loadFailed)
        }
    }
}

private func XCTAssertThrowsErrorAsync<T>(
    _ expression: @autoclosure () async throws -> T,
    _ errorHandler: (Error) -> Void = { _ in },
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        _ = try await expression()
        XCTFail("Expected expression to throw", file: file, line: line)
    } catch {
        errorHandler(error)
    }
}
