//
//  RedNightView.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/7/26.
//

import SwiftUI

// After a minute without touches while playing, the screen drops to deep red on true black so it
// won't wreck night vision. Tap anywhere to bring the app back.
struct RedNightView: View {
    let soundName: String
    let timerRemaining: Int?
    let wake: () -> Void
    private let red = Color(red: 0.6, green: 0.06, blue: 0.03)

    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(spacing: 14) {
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: 92, weight: Typography.lateWeight(context.date), design: .rounded))
                    .monospacedDigit()
                if let timerRemaining {
                    Label(Typography.timer(timerRemaining), systemImage: "moon.zzz.fill")
                        .font(.system(.title3, design: .rounded, weight: Typography.lateWeight(context.date)))
                        .monospacedDigit()
                }
                Text(soundName).font(.callout)
            }
            .foregroundStyle(red)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
        }
        .ignoresSafeArea()
        .contentShape(.rect)
        .onTapGesture(perform: wake)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Night view. Double-tap to show the controls.")
        .accessibilityAction { wake() }
    }
}
