//
//  NowPlayingWidget.swift
//  SoftSleepWidgets
//
//  Created by Max Buchholz on 12/1/26.
//

import SwiftUI
import WidgetKit

// Lock Screen widget: the current sound and the sleep timer.
struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NowPlaying", provider: NowPlayingProvider()) { entry in
            NowPlayingView(snapshot: entry.snapshot)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Soft Sleep")
        .description("Your sleep sound and timer.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct NowPlayingEntry: TimelineEntry {
    let date: Date
    let snapshot: SharedSnapshot
}

struct NowPlayingProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowPlayingEntry {
        NowPlayingEntry(date: .now, snapshot: SharedSnapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (NowPlayingEntry) -> Void) {
        completion(NowPlayingEntry(date: .now, snapshot: SharedState.read()))
    }

    // The app reloads the timeline whenever playback or the timer changes, so one entry is enough.
    func getTimeline(in context: Context, completion: @escaping (Timeline<NowPlayingEntry>) -> Void) {
        completion(Timeline(entries: [NowPlayingEntry(date: .now, snapshot: SharedState.read())], policy: .never))
    }
}

struct NowPlayingView: View {
    let snapshot: SharedSnapshot
    @Environment(\.widgetFamily) private var family

    private var timerRange: ClosedRange<Date>? {
        guard snapshot.isPlaying, let end = snapshot.timerEnd, end > .now else { return nil }
        return end.addingTimeInterval(-Double(snapshot.timerTotal))...end
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            if let timerRange {
                ProgressView(timerInterval: timerRange, countsDown: true) {
                    Image(systemName: snapshot.symbol)
                } currentValueLabel: {
                    Image(systemName: snapshot.symbol)
                }
                .progressViewStyle(.circular)
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: snapshot.isPlaying ? snapshot.symbol : "moon.zzz")
                        .font(.title3)
                }
            }
        case .accessoryInline:
            if let timerRange {
                Label { Text("\(snapshot.soundName) · \(timerRange.upperBound, style: .timer)") } icon: { Image(systemName: "moon.zzz.fill") }
            } else {
                Label(snapshot.isPlaying ? snapshot.soundName : "Soft Sleep", systemImage: "moon.zzz")
            }
        default:
            VStack(alignment: .leading, spacing: 2) {
                Label(snapshot.soundName, systemImage: snapshot.symbol)
                    .font(.headline)
                    .widgetAccentable()
                if let timerRange {
                    Text(timerInterval: timerRange, countsDown: true)
                        .font(.title3.monospacedDigit())
                } else {
                    Text(snapshot.isPlaying ? "Playing" : "Paused")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
