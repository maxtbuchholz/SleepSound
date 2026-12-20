//
//  Orb.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/16/26.
//

import SwiftUI

// The lamp: play button, visualization and brand in one. It swells slowly with the sound's loudness
// while playing, and sits dim and still when paused. With Reduce Motion the glow is static.
struct Orb: View {
    let viewModel: AudioContentViewModel
    let diameter: CGFloat
    let tint: Color
    let asleep: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var loudness = 0.0

    private var playing: Bool { viewModel.isPlaying }
    private var following: Bool { playing && !reduceMotion && scenePhase != .background }

    var body: some View {
        Button {
            viewModel.setPlaying(!playing)
        } label: {
            TimelineView(.animation(minimumInterval: asleep ? 1 / 15 : 1 / 30, paused: !following)) { context in
                let swell = reduceMotion ? 0.5 : Self.swell(loudness: loudness, at: context.date.timeIntervalSinceReferenceDate)
                sphere
                    .background {
                        Circle()
                            .fill(RadialGradient(colors: [tint.opacity(0.5), tint.opacity(0.14), .clear],
                                                 center: .center, startRadius: diameter * 0.42, endRadius: diameter * 1.15))
                            .frame(width: diameter * 2.3, height: diameter * 2.3)
                            .opacity(playing ? 0.55 + 0.45 * swell : 0.25)
                    }
                    .scaleEffect(1 + 0.06 * swell)
            }
            .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(playing ? "Pause" : "Play")
        .animation(.easeInOut(duration: 1.2), value: playing)
        .task(id: following) { await followLoudness() }
    }

    private var sphere: some View {
        Circle()
            .fill(RadialGradient(stops: [.init(color: Color(hex: 0xFFF0D6), location: 0), .init(color: Color(hex: 0xFFC98C), location: 0.3),
                                         .init(color: Color(hex: 0xE88A4C), location: 0.68), .init(color: Color(hex: 0x9A4A26), location: 1)],
                                 center: UnitPoint(x: 0.4, y: 0.36), startRadius: 0, endRadius: diameter * 0.8))
            .overlay { Circle().fill(tint.opacity(0.12)) }
            .overlay { Circle().fill(Color(hex: 0x4A2210).opacity(playing ? 0 : 0.65)) }  // unlit, still warm
            .overlay {
                Image(systemName: "play.fill")
                    .font(.system(size: diameter * 0.17))
                    .foregroundStyle(Color(hex: 0xFFD7A3))
                    .opacity(playing ? 0 : 0.85)
            }
            .frame(width: diameter, height: diameter)
    }

    // Loudness sets how big the swell is and a 7-second breath carries it, because steady noise
    // has almost no loudness changes of its own.
    nonisolated static func swell(loudness: Double, at t: Double) -> Double {
        let breath = (1 - cos(2 * .pi * t / 7)) / 2
        return min(max(loudness, 0), 1) * (0.4 + 0.6 * breath)
    }

    // Smoothed over about 2.5 seconds so it never flickers.
    private func followLoudness() async {
        while following && !Task.isCancelled {
            loudness += (viewModel.loudness - loudness) * 0.04
            try? await Task.sleep(for: .milliseconds(100))
        }
        if !Task.isCancelled { withAnimation(.easeInOut(duration: 1.2)) { loudness = 0 } }
    }
}
