//
//  Theme.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/16/26.
//

import SwiftUI

// Lamplight: one warm dark room at night, and a lavender dusk for daytime naps.
struct Theme: Equatable {
    let background: Color
    let room: Color      // the light the orb throws on the wall behind it
    let surface: Color
    let accent: Color    // timer ring, slider fills
    let glow: Color      // whatever is active
    let text: Color
    let muted: Color     // inactive items and captions
    let icon: Color
    let isNight: Bool

    static let night = Theme(background: Color(hex: 0x0D0907), room: Color(hex: 0x3A2215), surface: Color(hex: 0x24160E),
                             accent: Color(hex: 0xE88A4C), glow: Color(hex: 0xFFD7A3), text: Color(hex: 0xF1E7DC),
                             muted: Color(hex: 0x8A7766), icon: Color(hex: 0xA8917C), isNight: true)
    static let dusk = Theme(background: Color(hex: 0x4A4468), room: Color(hex: 0x8D86B0), surface: Color(hex: 0x5B5580),
                            accent: Color(hex: 0xFFD7A3), glow: Color(hex: 0xFFE6C4), text: Color(hex: 0xF1E7DC),
                            muted: Color(hex: 0xCBC5DF), icon: Color(hex: 0xDDD8EA), isNight: false)

    // Dusk from 7:00 to 19:00, night otherwise. Launch with "-themeOverride night" or "dusk" to test either one.
    static func current(at date: Date = .now) -> Theme {
        switch UserDefaults.standard.string(forKey: "themeOverride") {
        case "night": .night
        case "dusk": .dusk
        default: (7..<19).contains(Calendar.current.component(.hour, from: date)) ? .dusk : .night
        }
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme.night
}

// Every button gives a little the moment it's touched. With Reduce Motion it dims instead.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 1), value: configuration.isPressed)
    }
}
