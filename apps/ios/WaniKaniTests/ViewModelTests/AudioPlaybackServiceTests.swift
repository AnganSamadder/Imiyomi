import AVFoundation
import Testing
import XCTest
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
private final class MockAudioPlayer: AudioPlayerHandling {
    private(set) var playCallCount = 0
    private(set) var pauseCallCount = 0

    var finishNotificationObject: AnyObject? {
        self
    }

    func play() {
        playCallCount += 1
    }

    func pause() {
        pauseCallCount += 1
    }
}

@MainActor
final class AudioPlaybackServiceTests: XCTestCase {
    func test_fixtureAudio_whenPlaybackReachesNaturalEnd_resetsPlaybackWithoutExternalRequest() async throws {
        let isolation = FixtureIsolationBoundary()
        let service = isolation.makeDeniedAudioService(
            naturalCompletionDelay: .milliseconds(10)
        )
        let localURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("lesson-pronunciation.wav")

        service.play(url: localURL, owner: .lessons)

        XCTAssertTrue(service.isPlaying)
        XCTAssertEqual(service.currentURL, localURL)
        XCTAssertEqual(service.currentOwner, .lessons)

        try await Task.sleep(for: .milliseconds(30))
        for _ in 0..<3 { await Task.yield() }

        XCTAssertFalse(service.isPlaying)
        XCTAssertNil(service.currentURL)
        XCTAssertNil(service.currentOwner)
        XCTAssertNil(service.playbackErrorMessage)
        XCTAssertTrue(isolation.snapshot().externalRequests.isEmpty)
    }

    func test_play_whenDenyAllPolicyUsesLocalFixture_startsPlayerWithoutNetwork() throws {
        let player = MockAudioPlayer()
        let service = AudioPlaybackService(
            requestPolicy: .denyAll,
            playerFactory: { _, _ in player }
        )
        let localURL = FileManager.default.temporaryDirectory.appendingPathComponent("review-audio.wav")

        service.play(url: localURL)

        XCTAssertEqual(player.playCallCount, 1)
        XCTAssertTrue(service.isPlaying)
        XCTAssertEqual(service.currentURL, localURL)
    }

    func test_play_whenDenyAllPolicyRejects_neverConstructsPlayer() throws {
        let player = MockAudioPlayer()
        var playerConstructionCount = 0
        var deniedRequestCount = 0
        let service = AudioPlaybackService(
            requestPolicy: .denyAll,
            deniedRequestHandler: { _ in deniedRequestCount += 1 },
            playerFactory: { _, _ in
                playerConstructionCount += 1
                return player
            }
        )

        service.play(url: URL(string: "https://example.invalid/audio.mp3")!)

        XCTAssertEqual(playerConstructionCount, 0)
        XCTAssertEqual(player.playCallCount, 0)
        XCTAssertEqual(deniedRequestCount, 1)
        XCTAssertFalse(service.isPlaying)
        XCTAssertNil(service.currentURL)
    }

    func test_play_whenPolicyAllows_constructsAndStartsPlayer() {
        let player = MockAudioPlayer()
        var playerConstructionCount = 0
        let service = AudioPlaybackService(
            requestPolicy: .allowAll,
            playerFactory: { _, _ in
                playerConstructionCount += 1
                return player
            }
        )
        let audioURL = FileManager.default.temporaryDirectory.appendingPathComponent("audio.mp3")

        service.play(url: audioURL)

        XCTAssertEqual(playerConstructionCount, 1)
        XCTAssertEqual(player.playCallCount, 1)
        XCTAssertTrue(service.isPlaying)
        XCTAssertEqual(service.currentURL, audioURL)

        service.stop()
        XCTAssertEqual(player.pauseCallCount, 1)
        XCTAssertFalse(service.isPlaying)
        XCTAssertNil(service.currentURL)
    }

    func test_play_whenPlayerFails_resetsPlaybackStateAndExposesRetryableError() async {
        let player = MockAudioPlayer()
        let service = AudioPlaybackService(
            requestPolicy: .allowAll,
            playerFactory: { _, _ in player }
        )
        let audioURL = FileManager.default.temporaryDirectory.appendingPathComponent("audio.mp3")

        service.play(url: audioURL)
        NotificationCenter.default.post(
            name: AVPlayerItem.failedToPlayToEndTimeNotification,
            object: player,
            userInfo: [
                AVPlayerItemFailedToPlayToEndTimeErrorKey: NSError(
                    domain: "AudioPlaybackServiceTests",
                    code: 1
                )
            ]
        )
        for _ in 0..<3 { await Task.yield() }

        XCTAssertFalse(service.isPlaying)
        XCTAssertNil(service.currentURL)
        XCTAssertEqual(service.playbackErrorMessage, "Pronunciation audio couldn’t be played. Try again.")
        XCTAssertEqual(service.playbackErrorURL, audioURL)

        service.play(url: audioURL)

        XCTAssertNil(service.playbackErrorMessage)
        XCTAssertNil(service.playbackErrorURL)
        XCTAssertTrue(service.isPlaying)
    }

    func test_play_whenOldPlayerFinishesAfterNewPlayerStarts_keepsNewPlaybackActive() async {
        let firstPlayer = MockAudioPlayer()
        let secondPlayer = MockAudioPlayer()
        var players = [firstPlayer, secondPlayer]
        let service = AudioPlaybackService(
            requestPolicy: .allowAll,
            playerFactory: { _, _ in players.removeFirst() }
        )
        let firstURL = FileManager.default.temporaryDirectory.appendingPathComponent("first.mp3")
        let secondURL = FileManager.default.temporaryDirectory.appendingPathComponent("second.mp3")

        service.play(url: firstURL)
        NotificationCenter.default.post(
            name: AVPlayerItem.failedToPlayToEndTimeNotification,
            object: firstPlayer
        )
        service.play(url: secondURL)
        for _ in 0..<3 { await Task.yield() }

        XCTAssertTrue(service.isPlaying)
        XCTAssertEqual(service.currentURL, secondURL)
        XCTAssertNil(service.playbackErrorMessage)
        XCTAssertEqual(secondPlayer.pauseCallCount, 0)

        NotificationCenter.default.post(
            name: AVPlayerItem.didPlayToEndTimeNotification,
            object: secondPlayer
        )
        for _ in 0..<3 { await Task.yield() }

        XCTAssertFalse(service.isPlaying)
        XCTAssertNil(service.currentURL)
        XCTAssertEqual(secondPlayer.pauseCallCount, 1)
    }

    func test_stop_whenRequestedOwnerDoesNotMatch_preservesCurrentPlayback() {
        let player = MockAudioPlayer()
        let service = AudioPlaybackService(
            requestPolicy: .allowAll,
            playerFactory: { _, _ in player }
        )
        let audioURL = FileManager.default.temporaryDirectory.appendingPathComponent("shared.mp3")

        service.play(url: audioURL, owner: .reviews)
        service.stop(owner: .lessons)

        XCTAssertTrue(service.isPlaying)
        XCTAssertEqual(service.currentURL, audioURL)
        XCTAssertEqual(service.currentOwner, .reviews)
        XCTAssertEqual(player.pauseCallCount, 0)

        service.stop(owner: .reviews)

        XCTAssertFalse(service.isPlaying)
        XCTAssertNil(service.currentURL)
        XCTAssertNil(service.currentOwner)
        XCTAssertEqual(player.pauseCallCount, 1)
    }

    func test_toggle_whenSameURLBelongsToAnotherOwner_takesOwnershipInsteadOfStoppingIt() {
        let reviewPlayer = MockAudioPlayer()
        let lessonPlayer = MockAudioPlayer()
        var players = [reviewPlayer, lessonPlayer]
        let service = AudioPlaybackService(
            requestPolicy: .allowAll,
            playerFactory: { _, _ in players.removeFirst() }
        )
        let sharedURL = FileManager.default.temporaryDirectory.appendingPathComponent("shared.mp3")

        service.play(url: sharedURL, owner: .reviews)
        service.toggle(url: sharedURL, owner: .lessons)

        XCTAssertEqual(reviewPlayer.pauseCallCount, 1)
        XCTAssertEqual(lessonPlayer.playCallCount, 1)
        XCTAssertTrue(service.isPlaying)
        XCTAssertEqual(service.currentURL, sharedURL)
        XCTAssertEqual(service.currentOwner, .lessons)
    }
}

@MainActor
private final class MockPronunciationAudioSession: PronunciationAudioSessionHandling {
    enum Failure: Error, Equatable, Sendable {
        case configuration
        case activation
        case deactivation
    }

    private(set) var categories: [AVAudioSession.Category] = []
    private(set) var modes: [AVAudioSession.Mode] = []
    private(set) var categoryOptions: [AVAudioSession.CategoryOptions] = []
    private(set) var activations: [Bool] = []
    private(set) var activationOptions: [AVAudioSession.SetActiveOptions] = []
    var failure: Failure?

    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) throws {
        categories.append(category)
        modes.append(mode)
        categoryOptions.append(options)
        if failure == .configuration { throw Failure.configuration }
    }

    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws {
        activations.append(active)
        activationOptions.append(options)
        if active && failure == .activation { throw Failure.activation }
        if active == false && failure == .deactivation { throw Failure.deactivation }
    }
}

@MainActor
struct PronunciationAudioSessionTests {
    @Test func test_activate_whenFirstClipStarts_playsInSilentModeWithoutInterruptingOtherAudio() throws {
        let session = MockPronunciationAudioSession()
        let sut = PronunciationAudioSession(session: session)

        try sut.activate()

        #expect(session.categories == [.playback])
        #expect(session.modes == [.default])
        #expect(session.categoryOptions == [[.mixWithOthers]])
        #expect(session.activations == [true])
        #expect(session.activationOptions == [[]])
        sut.deactivate()
    }

    @Test func test_deactivate_whenAnotherClipStillOwnsSession_keepsSessionActiveUntilLastClipStops() throws {
        let session = MockPronunciationAudioSession()
        let sut = PronunciationAudioSession(session: session)

        try sut.activate()
        try sut.activate()
        sut.deactivate()

        #expect(session.categories == [.playback])
        #expect(session.activations == [true])

        sut.deactivate()
        sut.deactivate()

        #expect(session.activations == [true, false])
        #expect(session.activationOptions == [[], [.notifyOthersOnDeactivation]])
    }

    @Test(arguments: [
        MockPronunciationAudioSession.Failure.configuration,
        MockPronunciationAudioSession.Failure.activation
    ])
    fileprivate func test_activate_whenSetupFails_doesNotRetainOwnershipAndCanRetry(
        failure: MockPronunciationAudioSession.Failure
    ) throws {
        let session = MockPronunciationAudioSession()
        session.failure = failure
        let sut = PronunciationAudioSession(session: session)

        #expect(throws: failure) { try sut.activate() }
        sut.deactivate()

        #expect(session.activations == (failure == .configuration ? [] : [true]))

        session.failure = nil
        try sut.activate()
        sut.deactivate()

        #expect(session.categories == [.playback, .playback])
        #expect(session.activations == (failure == .configuration ? [true, false] : [true, true, false]))
    }

    @Test func test_deactivate_whenSystemTeardownFails_releasesOwnershipForNextClip() throws {
        let session = MockPronunciationAudioSession()
        let sut = PronunciationAudioSession(session: session)
        try sut.activate()
        session.failure = .deactivation

        sut.deactivate()
        session.failure = nil
        try sut.activate()
        sut.deactivate()

        #expect(session.categories == [.playback, .playback])
        #expect(session.activations == [true, false, true, false])
    }
}

@MainActor
struct AudioPlaybackServiceSetupTests {
    @Test func test_play_whenSessionSetupFails_exposesOwnerScopedRetryAndStartsOnNextAttempt() throws {
        let player = MockAudioPlayer()
        var attempts = 0
        let sut = AudioPlaybackService(
            requestPolicy: .denyAll,
            playerFactory: { _, _ in
                attempts += 1
                if attempts == 1 { throw MockPronunciationAudioSession.Failure.activation }
                return player
            }
        )
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pronunciation.wav")

        sut.play(url: url, owner: .lessons)

        #expect(sut.isPlaying == false)
        #expect(sut.currentURL == nil)
        #expect(sut.currentOwner == nil)
        #expect(sut.playbackErrorMessage == "Pronunciation audio couldn’t be played. Try again.")
        #expect(sut.playbackErrorURL == url)
        #expect(sut.playbackErrorOwner == .lessons)
        #expect(player.playCallCount == 0)
        sut.stop(owner: .reviews)
        #expect(sut.playbackErrorOwner == .lessons)

        sut.toggle(url: url, owner: .lessons)

        #expect(attempts == 2)
        #expect(player.playCallCount == 1)
        #expect(sut.isPlaying == true)
        #expect(sut.currentURL == url)
        #expect(sut.currentOwner == .lessons)
        #expect(sut.playbackErrorMessage == nil)
        #expect(sut.playbackErrorURL == nil)
        #expect(sut.playbackErrorOwner == nil)
        sut.stop()
    }

    @Test func test_play_whenReplacementSetupFails_stopsPreviousClipAndIgnoresItsQueuedCompletion() async throws {
        let player = MockAudioPlayer()
        var attempts = 0
        let sut = AudioPlaybackService(
            requestPolicy: .denyAll,
            playerFactory: { _, _ in
                attempts += 1
                if attempts == 2 { throw MockPronunciationAudioSession.Failure.configuration }
                return player
            }
        )
        let firstURL = FileManager.default.temporaryDirectory.appendingPathComponent("first.wav")
        let secondURL = FileManager.default.temporaryDirectory.appendingPathComponent("second.wav")
        sut.play(url: firstURL, owner: .reviews)
        NotificationCenter.default.post(name: AVPlayerItem.didPlayToEndTimeNotification, object: player)

        sut.play(url: secondURL, owner: .lessons)
        for _ in 0..<3 { await Task.yield() }

        #expect(player.pauseCallCount == 1)
        #expect(sut.isPlaying == false)
        #expect(sut.currentURL == nil)
        #expect(sut.currentOwner == nil)
        #expect(sut.playbackErrorURL == secondURL)
        #expect(sut.playbackErrorOwner == .lessons)
        #expect(sut.playbackErrorMessage == "Pronunciation audio couldn’t be played. Try again.")

        sut.stop(owner: .lessons)

        #expect(sut.playbackErrorMessage == nil)
        #expect(sut.playbackErrorURL == nil)
        #expect(sut.playbackErrorOwner == nil)
    }
}
