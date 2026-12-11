import Foundation
import AVFoundation
import SwiftUI
import WaniKaniCore

@MainActor
protocol AudioPlayerHandling: AnyObject {
    var finishNotificationObject: AnyObject? { get }
    func play()
    func pause()
}

enum AudioPlaybackOwner: Equatable, Sendable {
    case unspecified
    case lessons
    case reviews
    case extraStudy
    case subjectDetails
}

@MainActor
protocol PronunciationAudioSessionHandling: AnyObject {
    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) throws
    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws
}

extension AVAudioSession: PronunciationAudioSessionHandling {}

@MainActor
final class PronunciationAudioSession {
    private let session: PronunciationAudioSessionHandling
    private var activePlayerCount = 0

    init(session: PronunciationAudioSessionHandling) {
        self.session = session
    }

    func activate() throws {
        if activePlayerCount == 0 {
            // Playback ignores the silent switch; mixing preserves video/PiP audio.
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true, options: [])
        }
        activePlayerCount += 1
    }

    func deactivate() {
        guard activePlayerCount > 0 else { return }
        activePlayerCount -= 1
        guard activePlayerCount == 0 else { return }
        // A failed teardown must not retain a stopped clip's session ownership.
        try? session.setActive(false, options: [.notifyOthersOnDeactivation])
    }
}

@MainActor
private final class SystemAudioPlayer: AudioPlayerHandling {
    // Accessed only after the production-construction guard, never by fixture players.
    private static let sharedAudioSession = PronunciationAudioSession(session: AVAudioSession.sharedInstance())
    private let item: AVPlayerItem
    private let player: AVPlayer
    private let audioSession: PronunciationAudioSession
    private var ownsAudioSession = true

    init(url: URL) throws {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.systemAudioPlayer)
        let audioSession = Self.sharedAudioSession
        try audioSession.activate()
        self.audioSession = audioSession
        item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
    }

    deinit {
        guard ownsAudioSession else { return }
        Task { @MainActor [player, audioSession] in
            player.pause()
            audioSession.deactivate()
        }
    }

    var finishNotificationObject: AnyObject? {
        item
    }

    func play() {
        player.play()
    }

    func pause() {
        player.pause()
        guard ownsAudioSession else { return }
        ownsAudioSession = false
        audioSession.deactivate()
    }
}

@MainActor
final class AudioPlaybackService: ObservableObject {
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var currentURL: URL?
    @Published private(set) var currentOwner: AudioPlaybackOwner?
    @Published private(set) var playbackErrorMessage: String?
    @Published private(set) var playbackErrorURL: URL?
    @Published private(set) var playbackErrorOwner: AudioPlaybackOwner?
    private var player: AudioPlayerHandling?
    private var finishObserver: Any?
    private var failureObserver: Any?
    private var playbackGeneration: UInt = 0
    private let requestPolicy: NetworkRequestPolicy
    private let playerFactory: @MainActor (URL, AudioPlaybackOwner) throws -> AudioPlayerHandling
    private let deniedRequestHandler: @MainActor (URL) -> Void

    init(
        requestPolicy: NetworkRequestPolicy = .currentProcess,
        deniedRequestHandler: @escaping @MainActor (URL) -> Void = { _ in },
        playerFactory: @escaping @MainActor (URL, AudioPlaybackOwner) throws -> AudioPlayerHandling = {
            url, _ in try SystemAudioPlayer(url: url)
        }
    ) {
        self.requestPolicy = requestPolicy
        self.playerFactory = playerFactory
        self.deniedRequestHandler = deniedRequestHandler
    }

    func play(url: URL, owner: AudioPlaybackOwner = .unspecified) {
        do {
            try requestPolicy.validate(URLRequest(url: url))
        } catch {
            deniedRequestHandler(url)
            return
        }

        stop()
        let player: AudioPlayerHandling
        do {
            player = try playerFactory(url, owner)
        } catch {
            resetPlayback(
                errorMessage: "Pronunciation audio couldn’t be played. Try again.",
                failedURL: url,
                errorOwner: owner
            )
            return
        }
        playbackGeneration &+= 1
        let generation = playbackGeneration
        self.player = player
        currentURL = url
        currentOwner = owner
        isPlaying = true

        finishObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: player.finishNotificationObject,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.finishPlayback(
                    generation: generation,
                    errorMessage: nil,
                    failedURL: nil,
                    errorOwner: nil
                )
            }
        }

        failureObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification,
            object: player.finishNotificationObject,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.finishPlayback(
                    generation: generation,
                    errorMessage: "Pronunciation audio couldn’t be played. Try again.",
                    failedURL: url,
                    errorOwner: owner
                )
            }
        }

        player.play()
    }

    func stop() {
        resetPlayback(errorMessage: nil, failedURL: nil, errorOwner: nil)
    }

    func stop(owner: AudioPlaybackOwner) {
        guard currentOwner == owner || playbackErrorOwner == owner else { return }
        resetPlayback(errorMessage: nil, failedURL: nil, errorOwner: nil)
    }

    private func finishPlayback(
        generation: UInt,
        errorMessage: String?,
        failedURL: URL?,
        errorOwner: AudioPlaybackOwner?
    ) {
        guard playbackGeneration == generation else { return }
        resetPlayback(
            errorMessage: errorMessage,
            failedURL: failedURL,
            errorOwner: errorOwner
        )
    }

    private func resetPlayback(
        errorMessage: String?,
        failedURL: URL?,
        errorOwner: AudioPlaybackOwner?
    ) {
        playbackGeneration &+= 1
        if let observer = finishObserver {
            NotificationCenter.default.removeObserver(observer)
            finishObserver = nil
        }
        if let observer = failureObserver {
            NotificationCenter.default.removeObserver(observer)
            failureObserver = nil
        }
        player?.pause()
        player = nil
        isPlaying = false
        currentURL = nil
        currentOwner = nil
        playbackErrorMessage = errorMessage
        playbackErrorURL = failedURL
        playbackErrorOwner = errorOwner
    }

    func toggle(url: URL, owner: AudioPlaybackOwner = .unspecified) {
        if isPlaying && currentURL == url && currentOwner == owner {
            stop(owner: owner)
        } else {
            play(url: url, owner: owner)
        }
    }
}
