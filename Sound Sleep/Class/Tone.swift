//
//  Tone.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/16/26.
//

import Foundation

// Everything the Tone sheet shapes except volume. The noise color picks the EQ curve and its make-up gain,
// Fine-tune edits them, and the tone pad is added on top so it never overwrites the curve.
struct Tone: Equatable {
    static let bands = [125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let eqRange: ClosedRange<Float> = -42...0

    private(set) var noiseType = "pink"   // NoiseTypes key; on the spectrum, the nearest named color
    private(set) var spectrum = 0.5       // 0 brown, 0.5 pink, 1 white
    var gain: Float = 15
    var eq: [Float] = [0, -3, -6, -9, -12, -15, -18, -21]
    var warmth = 0.0                      // -1 warm ... 1 bright
    var distance = 0.0                    // 0 close ... 1 distant

    var onSpectrum: Bool { ["brown", "pink", "white"].contains(noiseType) }

    // Brown falls 6 dB per octave, pink 3 and white 0, so the colors between them are just slopes in between.
    mutating func setSpectrum(_ position: Double) {
        spectrum = min(max(position, 0), 1)
        noiseType = spectrum < 0.25 ? "brown" : spectrum < 0.75 ? "pink" : "white"
        eq = Self.bands.indices.map { -6 * Float(1 - spectrum) * Float($0) }
        gain = 30 * Float(1 - spectrum)
    }

    // Green, blue and violet aren't on the brown-to-white line; they come from Fine-tune.
    mutating func choose(_ type: String) {
        let noise = NoiseTypes()
        guard let curve = noise.Types[type], let makeUp = noise.Gains[type] else { return }
        noiseType = type
        eq = curve(Self.bands)
        gain = makeUp
    }

    // What the EQ really plays: warm/bright tilts the curve up to 6 dB each way around the middle,
    // distant rolls off the top bands like air does.
    var appliedEQ: [Float] {
        eq.enumerated().map { i, value in
            let tilt = Float(warmth) * 6 * (Float(i) - 3.5) / 3.5
            let shelf = Float(distance) * -14 * max(0, Float(i) - 3) / 4
            return value + tilt + shelf
        }
    }

    // AVAudioUnitEQ stops at 24 dB, so clamp first or "distant" would do nothing for brown noise.
    var appliedGain: Float { min(gain, 24) - 6 * Float(distance) }

    // MARK: Saved settings

    static func load(from defaults: UserDefaults = .standard) -> Tone {
        var tone = Tone()
        tone.noiseType = defaults.string(forKey: "noiseType") ?? tone.noiseType
        // Saved by versions before the spectrum slider: use the named color's spot.
        tone.spectrum = defaults.object(forKey: "noiseSpectrum") as? Double ?? ["brown": 0, "white": 1][tone.noiseType] ?? 0.5
        tone.gain = defaults.object(forKey: "gain") as? Float ?? tone.gain
        if let eq = defaults.array(forKey: "eq") as? [Float], eq.count == bands.count { tone.eq = eq }
        tone.warmth = defaults.double(forKey: "toneWarmth")
        tone.distance = defaults.double(forKey: "toneDistance")
        return tone
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(noiseType, forKey: "noiseType")
        defaults.set(spectrum, forKey: "noiseSpectrum")
        defaults.set(gain, forKey: "gain")
        defaults.set(eq, forKey: "eq")
        defaults.set(warmth, forKey: "toneWarmth")
        defaults.set(distance, forKey: "toneDistance")
    }
}
