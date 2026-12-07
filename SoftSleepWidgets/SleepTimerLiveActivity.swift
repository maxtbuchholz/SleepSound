//
//  SleepTimerLiveActivity.swift
//  SoftSleepWidgets
//
//  Created by Max Buchholz on 12/1/26.
//

import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct SleepTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SleepTimerAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: context.state.symbol)
                    .font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.soundName).font(.headline)
                    Text(context.state.isPlaying ? "Sleep timer" : "Paused")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                TimerText(state: context.state)
                    .font(.system(.title, design: .rounded, weight: .semibold))
                PlayPauseButton(isPlaying: context.state.isPlaying)
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.12, green: 0.08, blue: 0.05).opacity(0.7))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(context.state.soundName)
                    } icon: {
                        Waveform(isPlaying: context.state.isPlaying)
                    }
                    .font(.headline)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 8) {
                        TimerText(state: context.state)
                            .font(.system(.title3, design: .rounded, weight: Typography.lateWeight()))
                        CountdownRing(state: context.state).frame(width: 24, height: 24)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    PlayPauseButton(isPlaying: context.state.isPlaying)
                }
            } compactLeading: {
                Waveform(isPlaying: context.state.isPlaying)
            } compactTrailing: {
                CountdownRing(state: context.state)
            } minimal: {
                CountdownRing(state: context.state)
            }
        }
    }
}

// A tiny animated waveform while the sound plays.
private struct Waveform: View {
    let isPlaying: Bool

    var body: some View {
        Image(systemName: "waveform")
            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: isPlaying)
            .foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.35))
    }
}

// A ring that empties as the sleep timer runs down; the system animates it between updates.
private struct CountdownRing: View {
    let state: SleepTimerAttributes.ContentState

    var body: some View {
        Group {
            if state.isPlaying, state.total > 0 {
                ProgressView(timerInterval: state.endDate.addingTimeInterval(-Double(state.total))...state.endDate,
                             countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
            } else {
                ProgressView(value: state.total > 0 ? Double(state.remaining) / Double(state.total) : 0)
            }
        }
        .progressViewStyle(.circular)
        .tint(Color(red: 0.85, green: 0.6, blue: 0.35))
    }
}

private struct TimerText: View {
    let state: SleepTimerAttributes.ContentState

    var body: some View {
        Group {
            if state.isPlaying {
                // Counts down on its own; the app only updates the activity when something changes.
                Text(timerInterval: state.endDate.addingTimeInterval(-Double(state.remaining))...state.endDate, countsDown: true)
            } else {
                Text(Duration.seconds(state.remaining).formatted(.time(pattern: state.remaining >= 3600 ? .hourMinuteSecond : .minuteSecond)))
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
    }
}

private struct PlayPauseButton: View {
    let isPlaying: Bool

    var body: some View {
        Button(intent: TogglePlaybackIntent()) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.title3)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .background(.white.opacity(0.15), in: .circle)
        .accessibilityLabel(isPlaying ? "Pause" : "Play")
    }
}
