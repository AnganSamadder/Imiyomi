import Combine
import Foundation
import WaniKaniCore

/// A cancelled navigation task must neither cache an empty result nor prevent
/// the returning review from starting a replacement request.
@MainActor
final class SubjectEnrichmentViewModel: ObservableObject {
    @Published private(set) var values: [Int: EnrichedDetail] = [:]
    private struct Request {
        let id: UUID
        let task: Task<EnrichedDetail, Never>
    }
    private var requests: [Int: Request] = [:]

    func load(
        subject: SubjectSnapshot,
        provider: any LinguisticEnrichmentProviding,
        isAllowed: @escaping @MainActor () -> Bool = { true }
    ) async {
        guard !Task.isCancelled, isAllowed(), values[subject.id] == nil else { return }
        if let existing = requests[subject.id], !existing.task.isCancelled { return }
        let id = UUID()
        let task = Task { await provider.enrich(subject: subject) }
        requests[subject.id] = Request(id: id, task: task)
        defer {
            if requests[subject.id]?.id == id { requests[subject.id] = nil }
        }
        let value = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        guard !Task.isCancelled, !task.isCancelled, isAllowed(),
              requests[subject.id]?.id == id else { return }
        values[subject.id] = value
    }
}
