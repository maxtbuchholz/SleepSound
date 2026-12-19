//
//  ContentView.swift
//  SleepNoise
//
//  Created by Max Buchholz on 4/7/24.
//

import SwiftUI
struct ContentView: View {
    let viewModel: AudioContentViewModel
    @ScaledMetric(relativeTo: .largeTitle) private var orbDiameter: CGFloat = 132
    @ScaledMetric(relativeTo: .largeTitle) private var readoutSize: CGFloat = 44
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @Environment(\.scenePhase) private var scenePhase
    @State private var theme = Theme.current()
    @State private var showTone = false
    @State private var showTimer = false
    @State private var lastTouch = Date.now
    @State private var asleep = false    // controls gone, dim orb and clock
    @State private var settled = false   // a minute later: dimmer still

    private var dark: Bool { asleep || viewModel.timerEnded }
    private var soundPlaying: Bool { viewModel.isPlaying }
    private var timerSet: Bool { viewModel.timerMinutes > 0 }
    private var windDown: Double { soundPlaying ? viewModel.windDown : 0 }
    private var currentSound: Sound { viewModel.audioFile }
    private var ringDiameter: CGFloat { orbDiameter * 1.32 }
    // Fading to sleep is slow, waking is quick.
    private var sleepAnimation: Animation { asleep ? .easeInOut(duration: 3) : .easeOut(duration: 0.6) }

    var body: some View {
        ZStack {
            Backdrop(shaderMode: Float(Sound.allCases.firstIndex(of: currentSound) ?? 0),
                     animating: soundPlaying, asleep: asleep)
            VStack(spacing: 12) {
                SoundMixer(viewModel: viewModel, orbDiameter: ringDiameter, hidden: asleep) { lamp }
                    .accessibilityHidden(dark)
                timerReadout.opacity(asleep ? 0 : 1)
                tools
                    .accessibilityElement(children: .contain)  // without it the buttons stay hidden after waking
                    .accessibilityHidden(dark)
                    .opacity(asleep ? 0 : 1)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: 620)  // keep the layout phone-sized on big iPads

            // The screen darkens with the sound at the end of the timer, then goes black.
            Color.black
                .opacity(viewModel.timerEnded ? 1 : windDown * (asleep ? 0.75 : 0.3))
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(viewModel.timerEnded ? .easeInOut(duration: 5) : .easeOut(duration: 0.8), value: viewModel.timerEnded)
                .animation(.linear(duration: 1), value: windDown)
            if dark { wakeLayer }
        }
        .animation(sleepAnimation, value: asleep)
        .animation(.easeInOut(duration: 3), value: settled)
        .animation(.easeInOut(duration: 2), value: theme)
        .background(.black)
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in lastTouch = .now })
        .statusBarHidden(dark)
        .persistentSystemOverlays(dark ? .hidden : .automatic)
        .sheet(isPresented: $showTone, onDismiss: wake) {
            ToneSheet(viewModel: viewModel)
                .modifier(SheetStyle(theme: theme))
        }
        .sheet(isPresented: $showTimer, onDismiss: wake) {
            TimerDialSheet(viewModel: viewModel)
                .presentationDetents([.large])
                .modifier(SheetStyle(theme: theme))
        }
        .environment(\.theme, theme)
        .fontDesign(.rounded)
        .tint(theme.accent)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: soundPlaying)
        .onChange(of: soundPlaying) {
            // When the timer ends the screen stays dark; any other stop brings the controls back.
            if !viewModel.timerEnded { wake() }
        }
        .onChange(of: viewModel.timerEnded) {
            if viewModel.timerEnded { showTone = false; showTimer = false }
        }
        .onChange(of: scenePhase) { old, new in
            theme = .current()
            if new == .background { viewModel.saveSliders() }
            // Opening the app again should show the app, not last night's black screen
            // (the timer usually ends while the phone is locked).
            if old == .background || new == .background { wake() }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in theme = .current() }
        .task(id: soundPlaying && scenePhase == .active) { await watchForSleep() }
    }

    // The orb and its timer ring. Asleep, the same orb shrinks and dims, with the clock under it.
    private var lamp: some View {
        ZStack {
            if timerSet {
                let progress = Double(viewModel.timerRemaining) / Double(viewModel.timerMinutes * 60)
                ZStack {
                    Circle().stroke(theme.accent.opacity(0.15), lineWidth: 2)
                    // Empties as the sleep timer runs down.
                    Circle().trim(from: 0, to: progress)
                        .stroke(theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: progress)
                }
                .opacity(asleep ? 0 : 1)
                .transition(.opacity)
            }
            Orb(viewModel: viewModel, diameter: orbDiameter, tint: currentSound.tint, asleep: asleep)
                .scaleEffect((asleep ? 0.5 : 1) * (1 - 0.4 * windDown))
                .opacity(asleep ? (settled ? 0.35 : 0.6) : 1)
                .animation(.linear(duration: 1), value: windDown)
            if asleep {
                SleepClock(timerRemaining: timerSet ? viewModel.timerRemaining : nil)
                    .opacity(settled ? 0.65 : 1)
                    .offset(y: orbDiameter)
                    .transition(.opacity)
            }
        }
        .frame(width: ringDiameter, height: ringDiameter)
        .animation(.easeInOut(duration: 1), value: timerSet)
    }

    // Time left, without ticking seconds. The moon button below carries the accessible value.
    private var timerReadout: some View {
        VStack(spacing: 2) {
            Text(Typography.hoursMinutes(viewModel.timerRemaining))
                .font(.system(size: readoutSize, weight: .light, design: .rounded)).monospacedDigit()
                .foregroundStyle(theme.text)
                .contentTransition(.numericText(countsDown: true))
            Text(viewModel.timerEnd.map { "fades out at \($0.formatted(date: .omitted, time: .shortened))" } ?? "sleep timer")
                .font(.footnote).foregroundStyle(theme.muted)
        }
        .opacity(timerSet ? 1 : 0)
        .contentShape(.rect)
        .onTapGesture { showTimer = true }
        .allowsHitTesting(timerSet)
        .accessibilityHidden(true)
    }

    private var tools: some View {
        HStack {
            toolButton("Tone", symbol: "slider.horizontal.3") { showTone = true }
                .accessibilityHint("Volume, tone and noise color")
            Spacer()
            toolButton("Sleep timer", symbol: "moon.zzz") { showTimer = true }
                .accessibilityValue(timerSet ? "\(Typography.timer(viewModel.timerRemaining)) left" : "Off")
        }
        .padding(.horizontal, 12)
    }

    private func toolButton(_ name: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title2.weight(.light))
                .foregroundStyle(theme.icon)
                .frame(minWidth: 48, minHeight: 48)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(name)
    }

    // Covers everything while asleep, so the touch that wakes the screen can't also press a control.
    private var wakeLayer: some View {
        Color.clear
            .contentShape(.rect)
            .ignoresSafeArea()
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in wake() })
            .accessibilityElement()
            .accessibilityLabel("Show controls")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { wake() }
    }

    private func wake() {
        lastTouch = .now
        asleep = false
        settled = false
        viewModel.timerEnded = false
    }

    // Runs only while playing on screen. 20 seconds without a touch fades the controls away.
    private func watchForSleep() async {
        guard soundPlaying, scenePhase == .active else {
            UIApplication.shared.isIdleTimerDisabled = false
            return
        }
        lastTouch = .now
        UIDevice.current.isBatteryMonitoringEnabled = true
        while !Task.isCancelled {
            // On a charger the lamp stays lit all night; on battery iOS locks the screen as usual.
            UIApplication.shared.isIdleTimerDisabled = [.charging, .full].contains(UIDevice.current.batteryState)
            // Screen readers don't count as touches, so never hide the controls from them.
            if showTone || showTimer || voiceOver || switchControl { lastTouch = .now }
            let idle = Date.now.timeIntervalSince(lastTouch)
            if idle > 20 { asleep = true }
            if idle > 80 { settled = true }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}

// Sheets don't inherit the app's environment, type cap or colors.
private struct SheetStyle: ViewModifier {
    let theme: Theme

    func body(content: Content) -> some View {
        content
            .presentationDragIndicator(.visible)
            .presentationBackground(theme.isNight ? Color(hex: 0x1A110B) : theme.background)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .environment(\.theme, theme)
            .fontDesign(.rounded)
            .foregroundStyle(theme.text)
            .tint(theme.accent)
    }
}

#Preview {
    ContentView(viewModel: AudioContentViewModel(audioFile: .whiteNoise))
}
