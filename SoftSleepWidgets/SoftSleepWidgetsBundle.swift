//
//  SoftSleepWidgetsBundle.swift
//  SoftSleepWidgets
//
//  Created by Max Buchholz on 12/1/26.
//

import SwiftUI
import WidgetKit

@main
struct SoftSleepWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SleepTimerLiveActivity()
        NowPlayingWidget()
        NightClockWidget()
        PlaybackControl()
    }
}
