//
//  NightClockWidget.swift
//  SoftSleepWidgets
//
//  Created by Max Buchholz on 12/7/26.
//

import SwiftUI
import WidgetKit

// A dim red clock on black for StandBy and the nightstand, with the sleep timer under it.
struct NightClockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NightClock", provider: NightClockProvider()) { entry in
            NightClockView(entry: entry)
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Night Clock")
        .description("A dim red clock for StandBy, with your sleep timer.")
        .supportedFamilies([.systemSmall])
    }
}

struct NightClockProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowPlayingEntry {
        NowPlayingEntry(date: .now, snapshot: SharedSnapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (NowPlayingEntry) -> Void) {
        completion(NowPlayingEntry(date: .now, snapshot: SharedState.read()))
    }

    // One entry per minute for the next hour; the app also reloads it whenever playback changes.
    func getTimeline(in context: Context, completion: @escaping (Timeline<NowPlayingEntry>) -> Void) {
        let snapshot = SharedState.read()
        let start = Calendar.current.dateInterval(of: .minute, for: .now)?.start ?? .now
        let entries = (0..<60).map { NowPlayingEntry(date: start.addingTimeInterval(Double($0) * 60), snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct NightClockView: View {
    let entry: NowPlayingEntry
    private let red = Color(red: 0.75, green: 0.1, blue: 0.05)

    var body: some View {
        VStack(spacing: 6) {
            Text(entry.date, format: .dateTime.hour().minute())
                .font(.system(size: 44, weight: Typography.lateWeight(entry.date), design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if entry.snapshot.isPlaying, let end = entry.snapshot.timerEnd, end > entry.date {
                Label { Text(timerInterval: entry.date...end, countsDown: true) } icon: { Image(systemName: "moon.zzz.fill") }
                    .font(.caption.monospacedDigit())
            } else if entry.snapshot.isPlaying {
                Label(entry.snapshot.soundName, systemImage: "moon.zzz.fill").font(.caption)
            }
        }
        .foregroundStyle(red)
        .widgetAccentable()
    }
}
