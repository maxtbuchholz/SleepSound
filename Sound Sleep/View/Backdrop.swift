//
//  Backdrop.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import SwiftUI

// Slowly drifting mesh gradient in the current sound's colors.
// Dark mode darkens the palette; night mode starts from dark and dims and warms it further.
struct Backdrop: View {
    let palette: [Color]
    let animating: Bool
    let night: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Paused when silent so the app stays idle.
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !animating)) { context in
            MeshGradient(width: 3, height: 3,
                         points: points(context.date.timeIntervalSinceReferenceDate),
                         colors: meshColors)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 1.5), value: palette)
        .animation(.easeInOut(duration: 2), value: night)
    }

    private var meshColors: [Color] {
        let c = palette.map(adjusted)
        return [c[0], c[1], c[2],
                c[1], c[2], c[0],
                c[2], c[0], c[1]]
    }

    private func adjusted(_ color: Color) -> Color {
        if night {
            return color.mix(with: .black, by: 0.8).mix(with: Color(red: 0.45, green: 0.22, blue: 0.08), by: 0.3)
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
