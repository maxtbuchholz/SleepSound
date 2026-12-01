//
//  SharedState.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import Foundation

// What the widgets and the Control Center toggle need to know, shared through the App Group.
// The app writes it on every playback/timer change; the widget extension only reads it.
struct SharedSnapshot: Sendable, Codable {
    var soundName = "Noise"
    var symbol = "waveform"
    var isPlaying = false
    var timerEnd: Date?        // set only while playing with a sleep timer
    var timerTotal = 0         // seconds, for the Lock Screen progress ring
    var timerRemaining = 0     // seconds, shown while paused
}

enum SharedState {
    static let appGroup = "group.com.MaxBuchholz.SoftSleep"
    private static let key = "snapshot"

    static func read() -> SharedSnapshot {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(SharedSnapshot.self, from: data) else { return SharedSnapshot() }
        return snapshot
    }

    static func write(_ snapshot: SharedSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults(suiteName: appGroup)?.set(data, forKey: key)
    }
}
