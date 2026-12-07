//
//  SleepTimerAttributes.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import ActivityKit
import Foundation

// Live Activity for a running sleep timer (Lock Screen banner and Dynamic Island).
struct SleepTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var soundName: String
        var symbol: String
        var isPlaying: Bool
        var endDate: Date          // when the timer runs out if playback continues
        var remaining: Int         // seconds left, shown while paused
        var total: Int = 0         // timer length in seconds, for the countdown ring
    }
}
