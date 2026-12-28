#if DEBUG
import Foundation

/// Only aggregates cross the widget boundary. The next batch is strictly in the future
/// at observation, even when some reviews are already due.
struct ReviewWidgetSnapshot: Equatable, Sendable {
    let dueCount: Int
    let nextBatch: Date?
    let updatedAt: Date
}

struct ReviewWidgetEntry: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case current(ReviewWidgetSnapshot)
        case stale(updatedAt: Date)
        case unavailable
        case hidden
    }

    let date: Date
    let state: State

    func displayState(redacted: Bool) -> State {
        redacted ? .hidden : state
    }

    static func timeline(snapshot: ReviewWidgetSnapshot?, at now: Date) -> [Self] {
        guard let snapshot, snapshot.dueCount >= 0, snapshot.updatedAt <= now else {
            return [Self(date: now, state: .unavailable)]
        }

        // A snapshot doesn't say how many reviews the next batch will add.
        // Retire the old count at that boundary, or after one hour at most.
        let limit = snapshot.updatedAt.addingTimeInterval(60 * 60)
        let expiry = min(snapshot.nextBatch ?? limit, limit)
        let stale = State.stale(updatedAt: snapshot.updatedAt)
        guard now < expiry else { return [Self(date: now, state: stale)] }
        return [
            Self(date: now, state: .current(snapshot)),
            Self(date: expiry, state: stale)
        ]
    }
}
#endif
