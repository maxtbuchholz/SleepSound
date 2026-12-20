//
//  Haptics.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/7/26.
//

import CoreHaptics

// A short haptic "taste" of each sound when it's picked: raindrops for rain, a rustle for trees,
// a soft buzz for noise, and a low thump for brown noise.
@MainActor
enum Haptics {
    private static let engine: CHHapticEngine? = {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        let engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
        return engine
    }()

    static func play(_ sound: Sound) {
        switch sound {
        case .rainWindow: play(drops(at: [0, 0.09, 0.21, 0.27, 0.4, 0.52, 0.61]))
        case .rainGarage: play(drops(at: [0, 0.04, 0.1, 0.13, 0.19, 0.24, 0.3, 0.33, 0.41, 0.46, 0.55, 0.6]))
        case .trees: play([continuous(0.6, intensity: 0.3, sharpness: 0.15)] + drops(at: [0.15, 0.4], intensity: 0.25))
        case .whiteNoise: play([continuous(0.3, intensity: 0.35, sharpness: 0.6)])
        }
    }

    static func thump() {
        play([CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: 1), .init(parameterID: .hapticSharpness, value: 0.05)], relativeTime: 0),
              continuous(0.18, intensity: 0.6, sharpness: 0)])
    }

    private static func drops(at times: [Double], intensity: Float = 0.5) -> [CHHapticEvent] {
        times.enumerated().map { i, t in
            CHHapticEvent(eventType: .hapticTransient,
                          parameters: [.init(parameterID: .hapticIntensity, value: intensity - Float(i % 3) * 0.1),
                                       .init(parameterID: .hapticSharpness, value: 0.85)],
                          relativeTime: t)
        }
    }

    private static func continuous(_ duration: Double, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous,
                      parameters: [.init(parameterID: .hapticIntensity, value: intensity), .init(parameterID: .hapticSharpness, value: sharpness)],
                      relativeTime: 0, duration: duration)
    }

    private static func play(_ events: [CHHapticEvent]) {
        guard let engine, let pattern = try? CHHapticPattern(events: events, parameters: []) else { return }
        try? engine.start()
        try? engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
    }
}
