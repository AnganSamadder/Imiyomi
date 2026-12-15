import Foundation
import Testing
import UserNotifications
@testable import WaniKaniCore

@MainActor
struct StudyReminderCoordinatorTests {
    @Test
    func bootstrapAdmissionAndCurrentReadbackAreRequired() async {
        let fixture = ReminderTestFixture()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.center.pending.isEmpty)
        #expect(fixture.coordinator.status.phase == .waitingForRefresh)
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.refresh()
        #expect(fixture.coordinator.status.phase == .waitingForRefresh)
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.coordinator.status.phase == .scheduled)
        #expect(Set(fixture.coordinator.status.requests.map(\.kind)) == [.review, .lesson])
        #expect(fixture.coordinator.status.requests.allSatisfy { fixture.center.pending[$0.id] != nil })
    }

    @Test
    func permissionLossRetainsIntentAndRemovesOnlyOwnedPendingAndDeliveredWork() async {
        let fixture = ReminderTestFixture()
        fixture.center.pending["unrelated"] = fixture.request(id: "unrelated")
        fixture.center.pending["review-reminder-legacy"] = fixture.request(id: "review-reminder-legacy")
        fixture.center.delivered = ["lesson-reminder", "unrelated-delivered"]
        fixture.center.authorization = .denied
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.enabled)
        #expect(fixture.coordinator.status.phase == .permissionDenied)
        #expect(Set(fixture.center.pending.keys) == ["unrelated"])
        #expect(fixture.center.delivered == ["unrelated-delivered"])
        #expect(fixture.center.badgeClearCount > 0)
    }

    @Test
    func failedAddShowsPartialAcceptanceAndRetryReplacesIt() async {
        let fixture = ReminderTestFixture()
        fixture.center.failingKind = .review
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.coordinator.status.phase == .failed)
        #expect(fixture.coordinator.status.issue == .schedulingFailed)
        #expect(fixture.coordinator.status.requests.map(\.kind) == [.lesson])
        let old = Set(fixture.center.pending.keys)
        fixture.center.failingKind = nil
        await fixture.coordinator.refresh()
        #expect(fixture.coordinator.status.phase == .scheduled)
        #expect(fixture.coordinator.status.requests.count == 2)
        #expect(old.isDisjoint(with: fixture.center.pending.keys))
    }

    @Test(.timeLimit(.minutes(1)))
    func lateAddFromRetiredAccountCannotDeleteItsReplacement() async {
        let fixture = ReminderTestFixture()
        fixture.center.holdNextAdd = true
        fixture.coordinator.activateVerifiedAccount()
        let old = Task { await fixture.coordinator.update(fixture.input(), for: fixture.owner) }
        await fixture.center.waitForHeldAdd()
        fixture.owner = StudyReminderAccount(scope: "account-b", revision: 1, accessIdentity: "grant-b")
        fixture.coordinator.invalidateAccount()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let replacement = Set(fixture.center.pending.keys)
        #expect(replacement.count == 2)
        fixture.center.releaseAdd()
        await old.value
        #expect(Set(fixture.center.pending.keys) == replacement)
        #expect(fixture.coordinator.status.phase == .scheduled)
    }

    @Test(.timeLimit(.minutes(1)))
    func permissionLossDuringAHeldAddClearsTheAcceptedRequest() async {
        let fixture = ReminderTestFixture()
        fixture.center.holdNextAdd = true
        fixture.coordinator.activateVerifiedAccount()
        let pending = Task { await fixture.coordinator.update(fixture.input(), for: fixture.owner) }
        await fixture.center.waitForHeldAdd()
        fixture.center.authorization = .denied
        fixture.center.releaseAdd()
        await pending.value
        #expect(fixture.coordinator.status.phase == .permissionDenied)
        #expect(fixture.center.pending.isEmpty)
        #expect(fixture.enabled)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelledCleanupCannotLeaveSchedulingStatus() async {
        let fixture = ReminderTestFixture()
        // A fresh coordinator has no admission cleanup task competing for this read.
        fixture.center.holdNextPendingRead = true
        let pending = Task { await fixture.coordinator.refresh() }
        await fixture.center.waitForHeldRead()
        pending.cancel()
        fixture.center.releaseRead()
        await pending.value
        #expect(fixture.coordinator.status.phase == .stale)
        #expect(fixture.center.pending.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func inputAgingDuringHeldAddCannotBecomeScheduled() async {
        let fixture = ReminderTestFixture()
        fixture.coordinator.activateVerifiedAccount()
        fixture.center.holdNextAdd = true
        let pending = Task { await fixture.coordinator.update(fixture.input(), for: fixture.owner) }
        await fixture.center.waitForHeldAdd()
        fixture.date = fixture.date.addingTimeInterval(86_400)
        fixture.center.releaseAdd()
        await pending.value
        #expect(fixture.coordinator.status.phase == .waitingForRefresh)
        #expect(fixture.center.pending.isEmpty)
    }

    @Test
    func systemRequestUsesTypedMetadataAndNeverClaimsACurrentBadge() throws {
        let fixture = ReminderTestFixture()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        let plan = fixture.request(id: "wanikani.study.v1.synthetic")
        let request = SystemStudyReminderCenter.notificationRequest(plan, calendar: calendar)
        #expect(request.identifier == plan.id)
        #expect(request.content.badge == nil)
        #expect(request.content.userInfo["count"] as? Int == 42)
        #expect(request.content.body.contains("last refresh"))
        #expect(request.content.body.contains("Open Imiyomi to see your reviews"))
        let lesson = StudyReminderRequest(id: "wanikani.study.v1.lesson", kind: .lesson, date: plan.date, count: 3)
        let reminder = SystemStudyReminderCenter.notificationRequest(lesson, calendar: calendar)
        #expect(reminder.identifier == lesson.id)
        #expect(reminder.content.body.contains("Open Imiyomi to see your lessons"))
        #expect(reminder.content.userInfo["kind"] as? String == "lesson")
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.dateComponents.timeZone == .gmt)
        #expect(trigger.dateComponents.second == calendar.component(.second, from: plan.date))
    }

    @Test
    func failedExplicitDisableSuppressesTheStillEnabledDurableValue() async {
        let fixture = ReminderTestFixture()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let owner = fixture.owner
        fixture.coordinator.beginDisable(for: owner)
        await fixture.coordinator.refresh()
        #expect(fixture.enabled)
        #expect(fixture.center.pending.isEmpty)
        #expect(fixture.coordinator.status.phase == .disabled)
        // Revalidation of the same account must not discard the safe-off latch.
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.center.pending.isEmpty)
        await fixture.coordinator.preferenceDidCommit(enabled: true, for: owner)
        #expect(fixture.coordinator.status.phase == .scheduled)
    }

    @Test
    func retiredProducerCannotReplaceNewAccountInputOrRequests() async {
        let fixture = ReminderTestFixture()
        let oldOwner = fixture.owner
        let oldInput = fixture.input()
        fixture.owner = StudyReminderAccount(scope: "account-b", revision: 1, accessIdentity: "grant-b")
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let replacement = fixture.coordinator.status
        await fixture.coordinator.update(oldInput, for: oldOwner)
        #expect(fixture.coordinator.status == replacement)
        #expect(Set(fixture.center.pending.keys) == Set(replacement.requests.map(\.id)))
    }

    @Test
    func oldPreferenceEffectsCannotSuppressANewAccount() async {
        let fixture = ReminderTestFixture()
        let old = fixture.owner
        fixture.owner = StudyReminderAccount(scope: "account-b", revision: 1, accessIdentity: "grant-b")
        fixture.coordinator.activateVerifiedAccount()
        fixture.coordinator.beginDisable(for: old)
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.coordinator.status.phase == .scheduled)
    }

    @Test
    func knownAccessExpiryBoundsEveryPlannedRequestAndForegroundValidation() async {
        let fixture = ReminderTestFixture()
        fixture.owner = StudyReminderAccount(scope: "account-a", revision: 0, accessIdentity: "grant-a",
            expiresAt: fixture.date.addingTimeInterval(7_200))
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.coordinator.status.requests.map(\.kind) == [.review])
        fixture.date = fixture.date.addingTimeInterval(7_201)
        await fixture.coordinator.refresh()
        #expect(fixture.coordinator.status.phase == .stale)
        #expect(fixture.center.pending.isEmpty)
    }

    @Test
    func staleOrFutureDatedInputCannotScheduleAndEmptyWorkIsExplicit() async {
        let fixture = ReminderTestFixture()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(StudyReminderInput(lessonCount: 1, nextReviewAt: nil,
            reviewCount: 0, observedAt: fixture.date.addingTimeInterval(1)), for: fixture.owner)
        #expect(fixture.coordinator.status.phase == .waitingForRefresh)
        await fixture.coordinator.update(StudyReminderInput(lessonCount: 1, nextReviewAt: nil,
            reviewCount: 0, observedAt: fixture.date.addingTimeInterval(-86_400)), for: fixture.owner)
        #expect(fixture.coordinator.status.phase == .waitingForRefresh)
        await fixture.coordinator.update(StudyReminderInput(lessonCount: 0,
            nextReviewAt: fixture.date.addingTimeInterval(-1), reviewCount: 42,
            observedAt: fixture.date), for: fixture.owner)
        #expect(fixture.coordinator.status.phase == .empty)
    }

    @Test
    func pendingReadbackAndBadgeFailuresCannotClaimCleanSuccess() async {
        let fixture = ReminderTestFixture()
        fixture.center.dropAddedRequests = true
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.coordinator.status.phase == .failed)
        #expect(fixture.coordinator.status.issue == .pendingReadbackFailed)
        fixture.center.dropAddedRequests = false
        fixture.center.failBadgeClear = true
        await fixture.coordinator.refresh()
        #expect(fixture.coordinator.status.phase == .failed)
        #expect(fixture.coordinator.status.issue == .badgeResetFailed)
        #expect(fixture.coordinator.status.requests.count == 2)
    }

    @Test
    func foregroundRevalidationDoesNotPostponeAnEligibleFutureLesson() async throws {
        let fixture = ReminderTestFixture()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let original = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        fixture.date = fixture.date.addingTimeInterval(86_400)
        #expect(original.date > fixture.date)
        fixture.coordinator.suspend()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let renewed = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        #expect(renewed.date == original.date)
        #expect(renewed.count == 3)
    }

    @Test
    func changedChoicesAndTimeZoneRetireTheEarlierLessonAnchor() async throws {
        let fixture = ReminderTestFixture()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let original = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        fixture.date = fixture.date.addingTimeInterval(86_400)
        fixture.configuration = StudyReminderConfiguration(lessonMinuteOfDay: 480)
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let changed = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        #expect(changed.date > original.date)
        #expect(fixture.calendar.component(.hour, from: changed.date) == 8)
        fixture.calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        await fixture.coordinator.refresh()
        let moved = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        #expect(moved.date != changed.date)
        #expect(fixture.calendar.component(.hour, from: moved.date) == 8)
    }

    @Test
    func failedLessonAddDoesNotCreateAnAcceptedAnchor() async throws {
        let fixture = ReminderTestFixture()
        fixture.center.failingKind = .lesson
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.coordinator.status.requests.map(\.kind) == [.review])
        fixture.date = fixture.date.addingTimeInterval(86_400)
        fixture.center.failingKind = nil
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let lesson = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        let tomorrow = try #require(fixture.calendar.date(byAdding: .day, value: 1, to: fixture.date))
        #expect(fixture.calendar.isDate(lesson.date, inSameDayAs: tomorrow))
    }

    @Test
    func configuredPlansStillRespectKnownAccessExpiry() async {
        let fixture = ReminderTestFixture()
        fixture.owner = StudyReminderAccount(scope: "account-a", revision: 0, accessIdentity: "grant-a",
            expiresAt: fixture.date.addingTimeInterval(7_200))
        fixture.configuration = StudyReminderConfiguration(minimumReviewCount: 6)
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.coordinator.status.phase == .empty)
        #expect(fixture.coordinator.status.noPlanReason == .accessExpiresBeforePlan)
        #expect(fixture.center.pending.isEmpty)
    }

    @Test
    func invalidSavedConfigurationFailsClosed() async {
        let fixture = ReminderTestFixture()
        fixture.configuration = StudyReminderConfiguration(minimumReviewCount: 0)
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        #expect(fixture.coordinator.status.phase == .failed)
        #expect(fixture.coordinator.status.issue == .preferencesUnavailable)
        #expect(fixture.center.pending.isEmpty)
    }

    @Test
    func deniedPermissionDoesNotKeepAnAnchorAfterObservedLessonsReachZero() async throws {
        let fixture = ReminderTestFixture()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        fixture.center.authorization = .denied
        await fixture.coordinator.update(StudyReminderInput(lessonCount: 0, nextReviewAt: nil,
            reviewCount: 0, observedAt: fixture.date), for: fixture.owner)
        fixture.date = fixture.date.addingTimeInterval(86_400)
        fixture.center.authorization = .allowed
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let lesson = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        let tomorrow = try #require(fixture.calendar.date(byAdding: .day, value: 1, to: fixture.date))
        #expect(fixture.calendar.isDate(lesson.date, inSameDayAs: tomorrow))
    }

    @Test
    func backwardClockChangeKeepsAnAlreadyAcceptedFutureLessonAnchor() async throws {
        let fixture = ReminderTestFixture()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let original = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        fixture.date = fixture.date.addingTimeInterval(-86_400)
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let renewed = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        #expect(renewed.date == original.date)
    }

    enum BlockedAnchorChange: CaseIterable { case choices, calendar }

    @Test(arguments: BlockedAnchorChange.allCases)
    func blockedChangesCannotResurrectAnEarlierLessonAnchor(change: BlockedAnchorChange) async throws {
        let fixture = ReminderTestFixture()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        fixture.center.authorization = .denied
        switch change {
        case .choices: fixture.configuration = StudyReminderConfiguration(lessonMinuteOfDay: 660)
        case .calendar: fixture.calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        }
        await fixture.coordinator.refresh()
        fixture.configuration = .defaults
        fixture.calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        fixture.date = fixture.date.addingTimeInterval(86_400)
        fixture.center.authorization = .allowed
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let lesson = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        let tomorrow = try #require(fixture.calendar.date(byAdding: .day, value: 1, to: fixture.date))
        #expect(fixture.calendar.isDate(lesson.date, inSameDayAs: tomorrow))
    }

    enum HeldAnchorExit: CaseIterable { case authorityChanged, taskCancelled }

    @Test(arguments: HeldAnchorExit.allCases)
    func heldSchedulingRetiresOnlyInvalidAuthorityAnchors(exit: HeldAnchorExit) async throws {
        let fixture = ReminderTestFixture()
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let originalOwner = fixture.owner
        let original = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        fixture.center.holdNextAdd = true
        let pending = Task { await fixture.coordinator.refresh() }
        await fixture.center.waitForHeldAdd()
        switch exit {
        case .authorityChanged:
            fixture.owner = StudyReminderAccount(scope: originalOwner.scope, revision: originalOwner.revision,
                accessIdentity: "changed-access", canSchedule: false)
        case .taskCancelled: pending.cancel()
        }
        fixture.center.releaseAdd()
        await pending.value
        fixture.owner = originalOwner
        fixture.date = fixture.date.addingTimeInterval(86_400)
        fixture.coordinator.activateVerifiedAccount()
        await fixture.coordinator.update(fixture.input(), for: fixture.owner)
        let renewed = try #require(fixture.coordinator.status.requests.first { $0.kind == .lesson })
        switch exit {
        case .authorityChanged: #expect(renewed.date > original.date)
        case .taskCancelled: #expect(renewed.date == original.date)
        }
    }

    @Test
    func nextDayLessonTimeUsesInjectedCalendarAcrossMonthAndDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        for date in [DateComponents(year: 2026, month: 1, day: 31, hour: 20),
                     DateComponents(year: 2026, month: 3, day: 7, hour: 20),
                     DateComponents(year: 2026, month: 10, day: 31, hour: 20)] {
            let now = try #require(calendar.date(from: date))
            let input = StudyReminderInput(lessonCount: 3, nextReviewAt: nil, reviewCount: 0, observedAt: now)
            let plan = try #require(StudyReminderPlanning.requests(input: input, prefix: "test", now: now,
                calendar: calendar).first)
            #expect(calendar.component(.hour, from: plan.date) == 9)
            #expect(calendar.component(.minute, from: plan.date) == 0)
            let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: now))
            #expect(calendar.isDate(plan.date, inSameDayAs: tomorrow))
        }
    }
}
