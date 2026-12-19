//
//  Sleep_SoundApp.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 4/13/24.
//

import SwiftUI

@main
struct Sleep_SoundApp: App {
    // Owned by the App so the audio engine is created once (a View's @State initializer can run again on every view init).
    @State private var viewModel: AudioContentViewModel
    init() {
        // UI tests start from a clean slate.
        if CommandLine.arguments.contains("-uiTestReset"), let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        _viewModel = State(initialValue: AudioContentViewModel(audioFile: UserDefaults.standard.string(forKey: "audioFile").flatMap(Sound.init) ?? .whiteNoise))
    }
    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
                // Everything is on one screen, so cap text growth where the layout still fits.
                // Applied here (not inside ContentView) so its @ScaledMetric sizes are capped too.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}
