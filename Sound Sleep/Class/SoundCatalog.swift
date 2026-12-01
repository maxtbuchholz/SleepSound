//
//  SoundCatalog.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import SwiftUI

// The bundled loops and noise colors, with what the UI needs to show them.
struct SoundOption: Identifiable, Hashable {
    let id: String          // bundled mp3 name, also the saved "audioFile" value
    let name: String
    let symbol: String
    let palette: [Color]    // three light-mode colors for the animated background
}

struct NoiseColorOption: Identifiable, Hashable {
    let id: String          // NoiseTypes key, also the saved "noiseType" value
    let name: String
    let color: Color
}

enum SoundCatalog {
    static let sounds: [SoundOption] = [
        SoundOption(id: "whiteNoise", name: "Noise", symbol: "waveform",
                    palette: [Color(red: 0.85, green: 0.80, blue: 0.94), Color(red: 0.92, green: 0.76, blue: 0.85), Color(red: 0.75, green: 0.88, blue: 0.95)]),
        SoundOption(id: "rainWindow", name: "Rain", symbol: "cloud.rain.fill",
                    palette: [Color(red: 0.73, green: 0.83, blue: 0.92), Color(red: 0.62, green: 0.72, blue: 0.84), Color(red: 0.81, green: 0.89, blue: 0.91)]),
        SoundOption(id: "rainGarage", name: "Rain 2", symbol: "cloud.heavyrain.fill",
                    palette: [Color(red: 0.66, green: 0.72, blue: 0.91), Color(red: 0.61, green: 0.79, blue: 0.81), Color(red: 0.78, green: 0.76, blue: 0.90)]),
        SoundOption(id: "trees", name: "Trees", symbol: "tree.fill",
                    palette: [Color(red: 0.75, green: 0.87, blue: 0.72), Color(red: 0.89, green: 0.87, blue: 0.69), Color(red: 0.62, green: 0.80, blue: 0.71)]),
    ]

    static let noiseColors: [NoiseColorOption] = [
        NoiseColorOption(id: "white", name: "White", color: .white),
        NoiseColorOption(id: "pink", name: "Pink", color: .pink),
        NoiseColorOption(id: "brown", name: "Brown", color: .brown),
        NoiseColorOption(id: "green", name: "Green", color: .green),
        NoiseColorOption(id: "blue", name: "Blue", color: .blue),
        NoiseColorOption(id: "violet", name: "Violet", color: .purple),
    ]

    static func sound(_ id: String) -> SoundOption {
        sounds.first { $0.id == id } ?? sounds[0]
    }
}
