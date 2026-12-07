//
//  ContentView.swift
//  SleepNoise
//
//  Created by Max Buchholz on 4/7/24.
//

import SwiftUI
import Charts
import Accelerate
struct ContentView: View {
    let viewModel: AudioContentViewModel
    init(viewModel: AudioContentViewModel) { self.viewModel = viewModel }
    @ScaledMetric(relativeTo: .largeTitle) private var playIconSize: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var waveData : [Float] = Array(repeating: 0, count: 100)
    @State private var fftData : [Float] = Array(repeating: 0, count: 30)
    private var soundPlaying: Bool { viewModel.isPlaying }
    // Restored from the last session; written back in the onChange handlers below.
    @State fileprivate var freqEQInner: [Float] = (UserDefaults.standard.array(forKey: "eq") as? [Float]).flatMap { $0.count == 8 ? $0 : nil } ?? [0, -3, -6, -9, -12, -15, -18, -21]
    @State private var pickedNoiseType : String = UserDefaults.standard.string(forKey: "noiseType") ?? "pink"
    @State private var gainSliderValue : Float = UserDefaults.standard.object(forKey: "gain") as? Float ?? 15
    @State private var barChartWidth: CGFloat = 0
    @State private var showAdjust = false
    @State private var showTimer = false
    @State private var lastTouch = Date.now
    @State private var dimmed = false
    private var  noiseTypes : NoiseTypes = NoiseTypes.init()

    private var timerRunning: Bool { soundPlaying && viewModel.timerMinutes > 0 && viewModel.timerRemaining > 0 }
    // Night mode: on while the sleep timer is counting down. It forces the dark palette, then the sky
    // drifts from dusk to deep night as the timer runs out.
    private var nightMode: Bool { timerRunning }
    private var nightAmount: Double {
        guard timerRunning else { return 0 }
        let elapsed = 1 - Double(viewModel.timerRemaining) / Double(viewModel.timerMinutes * 60)
        return max(0.15, elapsed)
    }
    private var currentSound: SoundOption { SoundCatalog.sound(viewModel.audioFile) }
    private var meterColor: Color { nightMode ? Color(red: 0.85, green: 0.55, blue: 0.3) : Color.squinary }
    private var loudness: Float { min(1, fftData.reduce(0, +) / Float(max(fftData.count, 1)) / 4) }

    var body: some View {
        ZStack {
            Backdrop(palette: currentSound.palette, animating: soundPlaying && !dimmed, night: nightAmount,
                     shaderMode: Float(SoundCatalog.sounds.firstIndex(of: currentSound) ?? 0), level: loudness)
            VStack {
                Spacer()
                Chart(Array(fftData.enumerated()), id: \.0){ index, yMag in
                    BarMark(
                        x: .value("index", index),
                        y: .value("value", yMag),
                        width: .fixed(barChartWidth / 40)
                    )
                }.foregroundStyle(meterColor.opacity(0.35)).chartYAxis(.hidden).chartXAxis(.hidden).chartYScale(domain: [0, 8]).chartXScale(domain: [0, 29])
                    .frame(height: 150)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barChartWidth = $0 }
            }
            .ignoresSafeArea(edges: .bottom)
            .accessibilityHidden(true)

            VStack(spacing: 20) {
                SoundMixer(viewModel: viewModel, orbDiameter: orbDiameter + 26) {
                    ZStack {
                        Chart(Array(waveData.enumerated()), id: \.0){ index, yMag in
                            LineMark(
                                x: .value("index", index),
                                y: .value("value", yMag)
                            ).interpolationMethod(.catmullRom)
                        }.foregroundStyle(meterColor.opacity(0.5)).frame(width: 600, height: 160)
                            .chartYAxis(.hidden).chartXAxis(.hidden).chartXScale(domain: [0, 99])
                            .accessibilityHidden(true)
                        playOrb
                    }
                }
                .task(id: soundPlaying) { await animateMeters() }
                timerButton
                adjustButton
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: 620)  // keep the layout phone-sized on big iPads
            .opacity(nightMode ? 0.7 : 1)  // lower contrast at night

            if dimmed {
                RedNightView(soundName: viewModel.mixName,
                             timerRemaining: viewModel.timerMinutes > 0 ? viewModel.timerRemaining : nil) { wake() }
                    .transition(.opacity)
            }
        }
        // The last seconds of the sleep timer dissolve the picture along with the sound.
        .opacity(0.1 + 0.9 * Double(viewModel.fadeLevel))
        .background(.black)
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in lastTouch = .now })
        .preferredColorScheme(nightMode || dimmed ? .dark : nil)
        .statusBarHidden(dimmed)
        .animation(.easeInOut(duration: 2), value: nightMode)
        .animation(.easeInOut(duration: 1.5), value: dimmed)
        .sheet(isPresented: $showAdjust) {
            AdjustSheet(noiseType: $pickedNoiseType, gain: $gainSliderValue, eq: $freqEQInner, frequencies: viewModel.frequencies)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)  // sheets don't inherit the app's cap
        }
        .sheet(isPresented: $showTimer) {
            TimerDialSheet(viewModel: viewModel)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: soundPlaying)
        .onChange(of: soundPlaying) {
            lastTouch = .now
            if !soundPlaying { dimmed = false }
        }
        .onChange(of: pickedNoiseType) {
            UserDefaults.standard.set(pickedNoiseType, forKey: "noiseType")
            if pickedNoiseType == "brown" { Haptics.thump() }
            Task{
                gainSliderValue = noiseTypes.Gains[pickedNoiseType]!
                viewModel.gainChanged(gain: gainSliderValue)
                freqEQInner = noiseTypes.Types[pickedNoiseType]!(viewModel.frequencies)
                await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner)
            }
        }
        .onChange(of: gainSliderValue) {
            UserDefaults.standard.set(gainSliderValue, forKey: "gain")
            viewModel.gainChanged(gain: gainSliderValue)
        }
        .onChange(of: freqEQInner) {
            UserDefaults.standard.set(freqEQInner, forKey: "eq")
            Task { await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner) }
        }
        .task {
            // Apply the starting noise preset; before this the engine played flat at gain 1 while the UI showed Pink.
            viewModel.gainChanged(gain: gainSliderValue)
            await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner)
        }
    }

    private var orbDiameter: CGFloat { playIconSize * 2.7 }

    // A soft glass sphere that breathes in a 4-7-8 rhythm while playing (in 4 s, hold 7 s, out 8 s),
    // ringed by the sleep timer.
    private var playOrb: some View {
        let total = Double(viewModel.timerMinutes * 60)
        let progress = total > 0 ? Double(viewModel.timerRemaining) / total : 0
        return TimelineView(.animation(minimumInterval: 1 / 30, paused: !soundPlaying || reduceMotion || dimmed)) { context in
            let breath = soundPlaying && !reduceMotion ? Self.breath(context.date.timeIntervalSinceReferenceDate) : 1
            ZStack {
                if viewModel.timerMinutes > 0 {
                    // Ring empties as the sleep timer runs down.
                    Circle().stroke(.primary.opacity(0.12), lineWidth: 5)
                    Circle().trim(from: 0, to: progress)
                        .stroke(meterColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: progress)
                }
                Button {
                    viewModel.setPlaying(!soundPlaying)
                } label: {
                    ZStack {
                        // Highlight and rim shading so the glass reads as a sphere.
                        Circle().fill(RadialGradient(colors: [.white.opacity(0.55), .white.opacity(0)],
                                                     center: UnitPoint(x: 0.32, y: 0.28), startRadius: 2, endRadius: orbDiameter * 0.55))
                        Circle().fill(RadialGradient(colors: [.clear, meterColor.opacity(0.3)],
                                                     center: .center, startRadius: orbDiameter * 0.3, endRadius: orbDiameter * 0.5))
                        Image(systemName: soundPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: playIconSize))
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .frame(width: orbDiameter, height: orbDiameter)
                    .scaleEffect(breath)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(soundPlaying ? "Pause" : "Play")
            }
            .frame(width: orbDiameter + 26, height: orbDiameter + 26)
        }
    }

    // 4-7-8 breathing as a scale: grow over 4 s, hold 7 s, shrink over 8 s.
    nonisolated static func breath(_ t: Double) -> CGFloat {
        let c = t.truncatingRemainder(dividingBy: 19)
        func ease(_ x: Double) -> Double { (1 - cos(.pi * x)) / 2 }
        let small = 0.93, big = 1.05
        let v: Double = c < 4 ? small + (big - small) * ease(c / 4)
            : c < 11 ? big
            : big - (big - small) * ease((c - 11) / 8)
        return CGFloat(v)
    }

    private var timerButton: some View {
        Button {
            showTimer = true
        } label: {
            Label(viewModel.timerMinutes == 0 ? "Sleep timer" : Typography.timer(viewModel.timerRemaining),
                  systemImage: viewModel.timerMinutes == 0 ? "moon.zzz" : "moon.zzz.fill")
                .font(.system(.title2, design: .rounded, weight: Typography.lateWeight())).monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .padding(.horizontal, 20).padding(.vertical, 10)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sleep timer")
        .accessibilityValue(viewModel.timerMinutes == 0 ? "Off" : "\(Typography.timer(viewModel.timerRemaining)) left")
    }

    private var adjustButton: some View {
        Button {
            showAdjust = true
        } label: {
            Label("Adjust", systemImage: "slider.horizontal.3")
                .font(.headline)
                .padding(.horizontal, 12).padding(.vertical, 6)
        }
        .buttonStyle(.glass)
        .accessibilityHint("Noise color, gain and equalizer")
    }

    private func wake() {
        lastTouch = .now
        dimmed = false
    }

    // Runs only while playing; .task(id:) cancels it on pause so the app is idle when silent.
    func animateMeters() async {
        while soundPlaying && !Task.isCancelled {
            if !dimmed {
                withAnimation(.linear(duration: 0.18)) {
                    waveData = viewModel.outWave()
                    fftData = viewModel.outFFTMag()
                }
            }
            // A minute without touches while playing: drop to the red night view.
            if !dimmed && Date.now.timeIntervalSince(lastTouch) > 60 {
                dimmed = true
            }
            try? await Task.sleep(for: .milliseconds(160))
        }
        withAnimation(.linear(duration: 0.18)) {
            waveData = Array(repeating: 0, count: waveData.count)
            fftData = Array(repeating: 0, count: fftData.count)
        }
    }
}
#Preview {
    ContentView(viewModel: AudioContentViewModel(audioFile: "whiteNoise"))
}
