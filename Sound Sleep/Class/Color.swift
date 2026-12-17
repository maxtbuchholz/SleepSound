//
//  Color.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 4/16/24.
//

import Foundation
import UIKit
import SwiftUI

extension Color {
    static let saccent = Color("Accent")
    static let smuted_accent = Color("Muted_Accent")
    static let sbackground = Color("Background")
    static let splain = Color("Plain")
    static let ssecondary = Color("SoftSecondary")
    static let stertiary = Color("Tertiary")
    static let squaternary = Color("Quaternary")
    static let squinary = Color("Quinary")
    static let sdisabled_text = Color("DisabledText")

    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
