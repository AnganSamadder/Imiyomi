import Foundation
import Testing
@testable import WaniKaniCore

@MainActor
struct StudyMaterialUpsertAPITests {
    @Test
    func createsOnlyAfterAuthoritativeEmptyRead() async throws {
        let client = MockNetworkClient()
        client.responses = [collection([]), material()]
        let result = try await save(client)

        #expect(result.id == 99)
        #expect(client.capturedEndpoints.map(\.method) == [.get, .post])
        #expect(client.capturedEndpoints.map(\.path) == ["/study_materials", "/study_materials"])
        #expect(client.capturedEndpoints.first?.queryParameters == ["subject_ids": "42"])
        let body = try requestBody(client)
        #expect(body["subject_id"] as? Int == 42)
        #expect(body["meaning_note"] as? String == "Meaning note")
        #expect(body["reading_note"] as? String == "Reading note")
        #expect(body["meaning_synonyms"] as? [String] == ["Alias"])
    }

    @Test
    func updatesExistingResourceAndExplicitlyClearsNotes() async throws {
        let client = MockNetworkClient()
        client.responses = [collection([material()]), material()]
        let result = try await save(client, meaningNote: nil, readingNote: nil)

        #expect(result.id == 99)
        #expect(client.capturedEndpoints.map(\.method) == [.get, .put])
        #expect(client.capturedEndpoints.last?.path == "/study_materials/99")
        let body = try requestBody(client)
        #expect(body["subject_id"] == nil)
        #expect(body["meaning_note"] is NSNull)
        #expect(body["reading_note"] is NSNull)
        #expect(body["meaning_synonyms"] as? [String] == ["Alias"])
    }

    @Test(arguments: ["wrongSubject", "duplicate", "invalidID", "wrongObject"])
    func invalidLookupNeverWrites(_ scenario: String) async throws {
        let client = MockNetworkClient()
        let records: [StudyMaterial]
        switch scenario {
        case "wrongSubject": records = [material(subjectID: 43)]
        case "duplicate": records = [material(), material(id: 100)]
        case "invalidID": records = [material(id: 0)]
        default: records = [material(object: "review")]
        }
        client.responses = [collection(records)]
        await #expect(throws: StudyMaterialUpsertError.invalidLookup) {
            _ = try await save(client)
        }
        #expect(client.capturedEndpoints.map(\.method) == [.get])
    }

    @Test(arguments: [WaniKaniAccessDenial.readStudyMaterials, .createStudyMaterials, .updateStudyMaterials])
    func denialIdentifiesOnlyTheAttemptedOperation(_ denial: WaniKaniAccessDenial) async throws {
        let client = MockNetworkClient()
        let forbidden = NetworkError.unknown(NSError(domain: "NetworkClient", code: 403))
        let methods: [HTTPMethod]
        switch denial {
        case .readStudyMaterials:
            client.responses = [forbidden]
            methods = [.get]
        case .createStudyMaterials:
            client.responses = [collection([]), forbidden]
            methods = [.get, .post]
        case .updateStudyMaterials:
            client.responses = [collection([material()]), forbidden]
            methods = [.get, .put]
        default:
            Issue.record("Unexpected study material operation")
            return
        }
        await #expect(throws: denial) { _ = try await save(client) }
        #expect(client.capturedEndpoints.map(\.method) == methods)
        #expect(denial.localizedDescription.contains("notes and synonyms"))
        #expect(denial.localizedDescription.contains("Manage API Tokens"))
    }

    @Test(arguments: [false, true])
    func transportFailureNeverFallsBackToAnotherWrite(afterLookup: Bool) async throws {
        let client = MockNetworkClient()
        client.responses = afterLookup
            ? [collection([material()]), NetworkError.noConnection]
            : [NetworkError.noConnection]
        await #expect(throws: NetworkError.noConnection) {
            _ = try await save(client)
        }
        #expect(client.capturedEndpoints.map(\.method) == (afterLookup ? [.get, .put] : [.get]))
    }

    @Test(arguments: ["wrongSubject", "wrongID", "invalidID", "wrongObject"])
    func invalidWriteResponseIsNotReturned(_ scenario: String) async throws {
        let client = MockNetworkClient()
        let response: StudyMaterial
        switch scenario {
        case "wrongSubject": response = material(subjectID: 43)
        case "wrongID": response = material(id: 100)
        case "invalidID": response = material(id: 0)
        default: response = material(object: "review")
        }
        client.responses = [collection([material()]), response]
        await #expect(throws: StudyMaterialUpsertError.invalidResponse) {
            _ = try await save(client)
        }
        #expect(client.capturedEndpoints.map(\.method) == [.get, .put])
    }

    @Test
    func cancellationPreventsAnyRequest() async throws {
        let client = MockNetworkClient()
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            await #expect(throws: CancellationError.self) {
                _ = try await save(client)
            }
        }
        await task.value
        #expect(client.capturedEndpoints.isEmpty)
    }

    @Test
    func revokedAdmissionAfterLookupPreventsWrite() async throws {
        let client = MockNetworkClient()
        client.responses = [collection([])]
        let api = WaniKaniAPI(networkClient: client, apiToken: "test-token")
        await #expect(throws: AdmissionFailure.revoked) {
            _ = try await api.upsertStudyMaterial(
                subjectID: 42, meaningNote: nil, readingNote: nil, meaningSynonyms: [],
                beforeWrite: { throw AdmissionFailure.revoked }
            )
        }
        #expect(client.capturedEndpoints.map(\.method) == [.get])
    }

    @Test
    func cancellationDuringAdmissionPreventsWrite() async throws {
        let client = MockNetworkClient()
        client.responses = [collection([])]
        let task = Task { @MainActor in
            let api = WaniKaniAPI(networkClient: client, apiToken: "test-token")
            await #expect(throws: CancellationError.self) {
                _ = try await api.upsertStudyMaterial(
                    subjectID: 42, meaningNote: nil, readingNote: nil, meaningSynonyms: [],
                    beforeWrite: { withUnsafeCurrentTask { $0?.cancel() } }
                )
            }
        }
        await task.value
        #expect(client.capturedEndpoints.map(\.method) == [.get])
    }

    private enum AdmissionFailure: Error { case revoked }

    private func save(
        _ client: MockNetworkClient,
        meaningNote: String? = "Meaning note",
        readingNote: String? = "Reading note"
    ) async throws -> StudyMaterial {
        try await WaniKaniAPI(networkClient: client, apiToken: "test-token").upsertStudyMaterial(
            subjectID: 42, meaningNote: meaningNote, readingNote: readingNote,
            meaningSynonyms: ["Alias"]
        )
    }

    private func material(id: Int = 99, subjectID: Int = 42, object: String = "study_material") -> StudyMaterial {
        StudyMaterial(
            id: id, object: object, url: "https://api.wanikani.com/v2/study_materials/\(id)",
            dataUpdatedAt: nil,
            data: StudyMaterialData(createdAt: nil, subjectID: subjectID,
                                    meaningNote: "Meaning note", readingNote: "Reading note",
                                    meaningSynonyms: ["Alias"])
        )
    }

    private func collection(_ records: [StudyMaterial]) -> CollectionEnvelope<StudyMaterial> {
        CollectionEnvelope(
            object: "collection", url: "https://api.wanikani.com/v2/study_materials",
            pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
            totalCount: records.count, dataUpdatedAt: nil, data: records
        )
    }

    private func requestBody(_ client: MockNetworkClient) throws -> [String: Any] {
        let data = try #require(client.capturedEndpoints.last?.body)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try #require(json["study_material"] as? [String: Any])
    }
}
