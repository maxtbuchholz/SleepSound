//
//  SoundIntents.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/7/26.
//

import AppIntents

// Siri and Shortcuts: "Play Rain in Soft Sleep", "Start a 30 minutes sleep timer in Soft Sleep".
// In the Shortcuts app both can be combined: play a sound with a timer.
enum SoundChoice: String, AppEnum {
    case noise = "whiteNoise", rain = "rainWindow", heavyRain = "rainGarage", trees

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Sound"
    static let caseDisplayRepresentations: [SoundChoice: DisplayRepresentation] = [
        .noise: "Noise", .rain: "Rain", .heavyRain: "Heavy Rain", .trees: "Trees",
    ]
}

enum TimerChoice: Int, AppEnum {
    case fifteen = 15, thirty = 30, fortyFive = 45, hour = 60, ninety = 90, twoHours = 120

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Sleep Timer"
    static let caseDisplayRepresentations: [TimerChoice: DisplayRepresentation] = [
        .fifteen: "15 minutes", .thirty: "30 minutes", .fortyFive: "45 minutes",
        .hour: "1 hour", .ninety: "90 minutes", .twoHours: "2 hours",
    ]
}

struct PlaySoundIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play a Sleep Sound"
    static let description = IntentDescription("Plays a sound in Soft Sleep, with an optional sleep timer.")

    @Parameter(title: "Sound") var sound: SoundChoice
    @Parameter(title: "Sleep Timer") var duration: TimerChoice?

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$sound) with a \(\.$duration) timer")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        PlaybackBridge.playSound?(sound.rawValue, duration?.rawValue)
        return .result()
    }
}

struct StartSleepTimerIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Start a Sleep Timer"
    static let description = IntentDescription("Starts the current sound with a sleep timer.")

    @Parameter(title: "Length") var duration: TimerChoice

    @MainActor
    func perform() async throws -> some IntentResult {
        PlaybackBridge.setSleepTimer?(duration.rawValue)
        PlaybackBridge.setPlaying?(true)
        return .result()
    }
}

struct SoftSleepShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: PlaySoundIntent(),
                    phrases: ["Play \(\.$sound) in \(.applicationName)", "Start \(\.$sound) in \(.applicationName)"],
                    shortTitle: "Play Sound", systemImageName: "moon.zzz.fill")
        AppShortcut(intent: StartSleepTimerIntent(),
                    phrases: ["Start a \(\.$duration) sleep timer in \(.applicationName)", "Sleep for \(\.$duration) with \(.applicationName)"],
                    shortTitle: "Sleep Timer", systemImageName: "timer")
    }
}
