import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct AppStudyReminderTests {
    @Test
    func rootAdmissionAndProducerOwnerBoundEveryDashboardUpdate() async throws {
        let fixture = ReminderTestFixture()
        let runtime = AppStudyReminders(center: fixture.center, account: { fixture.owner },
            preference: { true }, verify: { _ in }, now: { fixture.date })
        let oldScheduler = try #require(runtime.makeScheduler())
        var value = DashboardNotificationReconciliation(availableLessonsCount: 3,
            nextReviewsAt: fixture.date.addingTimeInterval(3_600), reviewCountAtNextAvailability: 5,
            observedAt: fixture.date)
        await oldScheduler.reconcile(value)
        #expect(fixture.center.pending.isEmpty)
        await runtime.bootstrapSucceeded()
        await oldScheduler.reconcile(value)
        #expect(runtime.coordinator.status.phase == .scheduled)
        #expect(fixture.center.pending.count == 2)
        runtime.invalidateAccount()
        fixture.owner = StudyReminderAccount(scope: "account-b", revision: 1, accessIdentity: "grant-b")
        await runtime.bootstrapSucceeded()
        let newScheduler = try #require(runtime.makeScheduler())
        value.studyRevision = newScheduler.captureStudyRevision()
        await newScheduler.reconcile(value)
        #expect(runtime.coordinator.status.phase == .scheduled)
        #expect(fixture.center.pending.count == 2)
        let replacement = runtime.coordinator.status
        await oldScheduler.reconcile(value)
        #expect(runtime.coordinator.status == replacement)
        runtime.suspend()
        #expect(fixture.center.pending.isEmpty)
        await newScheduler.reconcile(value)
        #expect(fixture.center.pending.isEmpty)
    }

    @Test
    func foregroundFailureCancelsRequestsWithoutChangingSavedIntent() async throws {
        let fixture = ReminderTestFixture()
        var shouldFail = false
        let runtime = AppStudyReminders(center: fixture.center, account: { fixture.owner },
            preference: { fixture.enabled }, verify: { _ in
                if shouldFail { throw ReminderTestCenter.Failure.injected }
            }, now: { fixture.date })
        await runtime.bootstrapSucceeded()
        await runtime.update(fixture.input(), for: fixture.owner)
        #expect(fixture.center.pending.count == 2)
        shouldFail = true
        await runtime.foreground()
        #expect(fixture.center.pending.isEmpty)
        #expect(runtime.coordinator.status.phase == .stale)
        #expect(fixture.enabled)
        shouldFail = false
        await runtime.foreground()
        #expect(runtime.coordinator.status.phase == .waitingForRefresh)
    }

    @Test
    func cleanupInvalidatesRemindersBeforeFallibleAccountStorage() async throws {
        let fixture = ReminderTestFixture()
        let runtime = AppStudyReminders(center: fixture.center, account: { fixture.owner },
            preference: { true }, verify: { _ in }, now: { fixture.date })
        let session = AccountSessionState()
        session.studyReminders = runtime
        session.additionalCleanup = { throw ReminderTestCenter.Failure.injected }
        await runtime.bootstrapSucceeded()
        await runtime.update(fixture.input(), for: fixture.owner)
        #expect(fixture.center.pending.count == 2)
        #expect(throws: ReminderTestCenter.Failure.self) { try session.clearSession() }
        #expect(session.cleanupIncomplete)
        #expect(fixture.center.pending.isEmpty)
        #expect(runtime.coordinator.status.phase == .stale)
    }
}
