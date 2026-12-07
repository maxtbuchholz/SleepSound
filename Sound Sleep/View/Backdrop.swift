//
//  Backdrop.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import SwiftUI

// Slowly drifting mesh gradient in the current sound's colors, with the sound's shader layer on top.
// Dark mode darkens the palette. While a sleep timer runs, `night` (0...1) moves it from dusk to deep night.
struct Backdrop: View {
    let palette: [Color]
    let animating: Bool
    let night: Double
    var shaderMode: Float = 0
    var level: Float = 0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Paused when silent so the app stays idle.
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animating || reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                MeshGradient(width: 3, height: 3, points: points(t), colors: meshColors)
                if animating {
                    GeometryReader { geo in
                        Rectangle().fill(.white).colorEffect(ShaderLibrary.soundscape(
                            .float2(geo.size),
                            .float(Float(t.truncatingRemainder(dividingBy: 3600))),
                            .float(level), .float(shaderMode), .float(Float(night))))
                    }
                    .transition(.opacity)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(.easeInOut(duration: 1.5), value: palette)
        .animation(.easeInOut(duration: 2), value: night)
        .animation(.easeInOut(duration: 1), value: animating)
    }

    private var meshColors: [Color] {
        let c = palette.map(adjusted)
        return [c[0], c[1], c[2],
                c[1], c[2], c[0],
                c[2], c[0], c[1]]
    }

    private func adjusted(_ color: Color) -> Color {
        if night > 0 {
            let dusk = color.mix(with: Color(red: 0.5, green: 0.22, blue: 0.32), by: 0.45).mix(with: .black, by: 0.45)
            let deep = color.mix(with: .black, by: 0.9).mix(with: Color(red: 0.03, green: 0.04, blue: 0.1), by: 0.5)
            return dusk.mix(with: deep, by: night)
        }
        return scheme == .dark ? color.mix(with: .black, by: 0.6) : color
    }

    // Edge points stay on the edges; the inner ones drift on slow sine waves.
    private func points(_ t: Double) -> [SIMD2<Float>] {
        func drift(_ phase: Double, _ amount: Double = 0.15) -> Float {
            Float(0.5 + amount * sin(t * 0.2 + phase))
        }
        return [
            [0, 0], [drift(0.0, 0.2), 0], [1, 0],
            [0, drift(1.3)], [drift(2.1), drift(3.4)], [1, drift(4.2)],
            [0, 1], [drift(5.0, 0.2), 1], [1, 1],
        ]
    }
}
