#if DEBUG
import Foundation
import Testing
@testable import WaniKani

struct ReviewWidgetTimelineTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func anEmptyScheduleIsDifferentFromMissingData() {
        let empty = ReviewWidgetSnapshot(dueCount: 0, nextBatch: nil, updatedAt: now)
        #expect(ReviewWidgetEntry.timeline(snapshot: empty, at: now).first?.state == .current(empty))
        #expect(ReviewWidgetEntry.timeline(snapshot: nil, at: now) == [
            ReviewWidgetEntry(date: now, state: .unavailable)
        ])
    }

    @Test func caughtUpCountExpiresExactlyWhenMoreReviewsArrive() {
        let next = now.addingTimeInterval(900)
        let snapshot = ReviewWidgetSnapshot(dueCount: 0, nextBatch: next, updatedAt: now)
        let expired = ReviewWidgetEntry(date: next, state: .stale(updatedAt: now))
        #expect(ReviewWidgetEntry.timeline(snapshot: snapshot, at: now) == [
            ReviewWidgetEntry(date: now, state: .current(snapshot)), expired
        ])
        #expect(ReviewWidgetEntry.timeline(snapshot: snapshot, at: next) == [expired])
    }

    @Test func aLaterReloadDoesNotExtendTheLifetimeOfAnObservation() {
        let updated = now.addingTimeInterval(-2700)
        let snapshot = ReviewWidgetSnapshot(dueCount: 8, nextBatch: now.addingTimeInterval(7200), updatedAt: updated)
        #expect(ReviewWidgetEntry.timeline(snapshot: snapshot, at: now) == [
            ReviewWidgetEntry(date: now, state: .current(snapshot)),
            ReviewWidgetEntry(date: now.addingTimeInterval(900), state: .stale(updatedAt: updated))
        ])
    }

    @Test func staleDataOffersOnlyTheLastUpdateTime() {
        let updated = now.addingTimeInterval(-3600)
        let snapshot = ReviewWidgetSnapshot(dueCount: 8, nextBatch: nil, updatedAt: updated)
        #expect(ReviewWidgetEntry.timeline(snapshot: snapshot, at: now) == [
            ReviewWidgetEntry(date: now, state: .stale(updatedAt: updated))
        ])
    }

    @Test func invalidCountAndClockRollbackCannotProduceACurrentEntry() {
        for snapshot in [
            ReviewWidgetSnapshot(dueCount: -1, nextBatch: nil, updatedAt: now),
            ReviewWidgetSnapshot(dueCount: 4, nextBatch: nil, updatedAt: now.addingTimeInterval(1))
        ] {
            #expect(ReviewWidgetEntry.timeline(snapshot: snapshot, at: now) == [
                ReviewWidgetEntry(date: now, state: .unavailable)
            ])
        }
    }

    @Test func privacyHidesCountsAndTimestampsAcrossTheEntireTimeline() {
        let snapshot = ReviewWidgetSnapshot(dueCount: 43, nextBatch: now.addingTimeInterval(600), updatedAt: now)
        let timeline = ReviewWidgetEntry.timeline(snapshot: snapshot, at: now)
        #expect(timeline.count == 2)
        for entry in timeline {
            #expect(entry.displayState(redacted: true) == .hidden)
            #expect(entry.displayState(redacted: false) == entry.state)
        }
    }
}
#endif
