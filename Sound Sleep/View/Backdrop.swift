//
//  Backdrop.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import SwiftUI

// The room behind the orb: its light on the wall, fading to the theme's background, with a faint
// shader layer for the sound. The hue never changes with the sound. Asleep, it goes almost black.
struct Backdrop: View {
    let shaderMode: Float
    let animating: Bool
    let asleep: Bool
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            theme.background
            GeometryReader { geo in
                RadialGradient(colors: [theme.room, theme.background], center: UnitPoint(x: 0.5, y: 0.42),
                               startRadius: 0, endRadius: min(geo.size.width, geo.size.height) * 0.75)
            }
            if animating && !asleep {
                // Very faint, so it never competes with the orb.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    GeometryReader { geo in
                        // Black, so if the shader ever fails to load the room stays dark.
                        Rectangle().fill(.black).colorEffect(ShaderLibrary.soundscape(
                            .float2(geo.size), .float(Float(t.truncatingRemainder(dividingBy: 3600))), .float(shaderMode)))
                    }
                }
                .opacity(theme.isNight ? 0.25 : 0.5)
                .transition(.opacity)
            }
            Color(hex: 0x050302).opacity(asleep ? 1 : 0)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(.easeInOut(duration: 1), value: animating)
    }
}
