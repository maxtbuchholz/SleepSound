//
//  SoundCatalog.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import SwiftUI

// The bundled loops. The raw value is the mp3's name and what's saved in settings and Shortcuts, so don't rename the cases.
enum Sound: String, CaseIterable {
    case whiteNoise, rainWindow, rainGarage, trees

    var name: String {
        switch self {
        case .whiteNoise: "Noise"
        case .rainWindow: "Rain"
        case .rainGarage: "Rain 2"
        case .trees: "Trees"
        }
    }

    var symbol: String {
        switch self {
        case .whiteNoise: "waveform"
        case .rainWindow: "cloud.rain"
        case .rainGarage: "cloud.heavyrain"
        case .trees: "tree"
        }
    }

    // Leans the orb's glow slightly; the background never changes.
    var tint: Color {
        switch self {
        case .whiteNoise: Color(hex: 0xEBB48C)
        case .rainWindow: Color(hex: 0xD9925F)
        case .rainGarage: Color(hex: 0xC98458)
        case .trees: Color(hex: 0xC9A04A)
        }
    }
}

struct NoiseColorOption: Identifiable, Hashable {
    let id: String          // NoiseTypes key, also the saved "noiseType" value
    let name: String
}

enum SoundCatalog {
    static let noiseColors: [NoiseColorOption] = [
        NoiseColorOption(id: "white", name: "White"),
        NoiseColorOption(id: "pink", name: "Pink"),
        NoiseColorOption(id: "brown", name: "Brown"),
        NoiseColorOption(id: "green", name: "Green"),
        NoiseColorOption(id: "blue", name: "Blue"),
        NoiseColorOption(id: "violet", name: "Violet"),
    ]
}
