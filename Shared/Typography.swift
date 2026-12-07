//
//  Typography.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/7/26.
//

import SwiftUI

enum Typography {
    // Clock and timer numerals get lighter as the night goes on.
    static func lateWeight(_ date: Date = .now) -> Font.Weight {
        switch Calendar.current.component(.hour, from: date) {
        case 6..<20: .semibold
        case 20..<22: .medium
        case 22: .regular
        case 23: .light
        default: .thin
        }
    }

    static func timer(_ seconds: Int) -> String {
        String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}
