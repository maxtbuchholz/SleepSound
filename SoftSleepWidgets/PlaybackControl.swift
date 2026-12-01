//
//  PlaybackControl.swift
//  SoftSleepWidgets
//
//  Created by Max Buchholz on 12/1/26.
//

import AppIntents
import SwiftUI
import WidgetKit

// Control Center / Lock Screen / Action button toggle for playback.
struct PlaybackControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.MaxBuchholz.SoftSleep.playback", provider: Provider()) { isPlaying in
            ControlWidgetToggle("Soft Sleep", isOn: isPlaying, action: SetPlaybackIntent()) { on in
                Label(on ? "Playing" : "Paused", systemImage: on ? "moon.zzz.fill" : "moon.zzz")
            }
        }
        .displayName("Soft Sleep")
        .description("Play or pause your sleep sound.")
    }

    struct Provider: ControlValueProvider {
        var previewValue: Bool { false }

        func currentValue() async throws -> Bool {
            SharedState.read().isPlaying
        }
    }
}
