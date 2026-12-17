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
    let tint: Color         // leans the orb's glow slightly; the background never changes
}

struct NoiseColorOption: Identifiable, Hashable {
    let id: String          // NoiseTypes key, also the saved "noiseType" value
    let name: String
}

enum SoundCatalog {
    static let sounds: [SoundOption] = [
        SoundOption(id: "whiteNoise", name: "Noise", symbol: "waveform", tint: Color(hex: 0xEBB48C)),
        SoundOption(id: "rainWindow", name: "Rain", symbol: "cloud.rain", tint: Color(hex: 0xD9925F)),
        SoundOption(id: "rainGarage", name: "Rain 2", symbol: "cloud.heavyrain", tint: Color(hex: 0xC98458)),
        SoundOption(id: "trees", name: "Trees", symbol: "tree", tint: Color(hex: 0xC9A04A)),
    ]

    static let noiseColors: [NoiseColorOption] = [
        NoiseColorOption(id: "white", name: "White"),
        NoiseColorOption(id: "pink", name: "Pink"),
        NoiseColorOption(id: "brown", name: "Brown"),
        NoiseColorOption(id: "green", name: "Green"),
        NoiseColorOption(id: "blue", name: "Blue"),
        NoiseColorOption(id: "violet", name: "Violet"),
    ]

    static func sound(_ id: String) -> SoundOption {
        sounds.first { $0.id == id } ?? sounds[0]
    }
}
