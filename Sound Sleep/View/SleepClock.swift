//
//  SleepClock.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/16/26.
//

import SwiftUI

// The time, and what's left of the sleep timer, in dim red-amber under the sleeping orb.
struct SleepClock: View {
    let timerRemaining: Int?
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 60  // the app caps the text size

    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(spacing: 8) {
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: timeSize, weight: Typography.lateWeight(context.date), design: .rounded))
                    .foregroundStyle(Color(hex: 0xA04E28))
                if let timerRemaining {
                    Text("\(Typography.hoursMinutes(timerRemaining)) left")
                        .font(.system(.title3, design: .rounded, weight: .light))
                        .foregroundStyle(Color(hex: 0x7A3E22))
                }
            }
            .monospacedDigit()
            .fixedSize()
        }
    }
}
