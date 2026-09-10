import AVFoundation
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
        let audioURL = URL(string: "https://example.invalid/audio.mp3")!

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
        let audioURL = URL(string: "https://example.invalid/audio.mp3")!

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
        let firstURL = URL(string: "https://example.invalid/first.mp3")!
        let secondURL = URL(string: "https://example.invalid/second.mp3")!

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
        let audioURL = URL(string: "https://example.invalid/shared.mp3")!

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
        let sharedURL = URL(string: "https://example.invalid/shared.mp3")!

        service.play(url: sharedURL, owner: .reviews)
        service.toggle(url: sharedURL, owner: .lessons)

        XCTAssertEqual(reviewPlayer.pauseCallCount, 1)
        XCTAssertEqual(lessonPlayer.playCallCount, 1)
        XCTAssertTrue(service.isPlaying)
        XCTAssertEqual(service.currentURL, sharedURL)
        XCTAssertEqual(service.currentOwner, .lessons)
    }
}
