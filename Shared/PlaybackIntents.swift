//
//  PlaybackIntents.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import AppIntents

// Compiled into the app and the widget extension. Because these are AudioPlaybackIntents,
// iOS runs perform() in the app's process, where the view model has set up PlaybackBridge.
@MainActor
enum PlaybackBridge {
    static var setPlaying: ((Bool) -> Void)?
    static var isPlaying: () -> Bool = { false }
    static var playSound: ((String, Int?) -> Void)?
    static var setSleepTimer: ((Int) -> Void)?
}

struct TogglePlaybackIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play or Pause Soft Sleep"

    @MainActor
    func perform() async throws -> some IntentResult {
        PlaybackBridge.setPlaying?(!PlaybackBridge.isPlaying())
        return .result()
    }
}

// Used by the Control Center toggle, which passes the new on/off value.
struct SetPlaybackIntent: SetValueIntent, AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Soft Sleep Playback"

    @Parameter(title: "Playing")
    var value: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        PlaybackBridge.setPlaying?(value)
        return .result()
    }
}
