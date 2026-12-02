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
    @ScaledMetric(relativeTo: .largeTitle) private var playIconSize: CGFloat = 50
    @State private var waveData : [Float] = Array(repeating: 0, count: 100)
    @State private var fftData : [Float] = Array(repeating: 0, count: 30)
    private var soundPlaying: Bool { viewModel.isPlaying }
    // Restored from the last session; written back in the onChange handlers below.
    @State fileprivate var freqEQInner: [Float] = (UserDefaults.standard.array(forKey: "eq") as? [Float]).flatMap { $0.count == 8 ? $0 : nil } ?? [0, -3, -6, -9, -12, -15, -18, -21]
    @State private var pickedNoiseType : String = UserDefaults.standard.string(forKey: "noiseType") ?? "pink"
    @State private var pickedAudioFile : String = UserDefaults.standard.string(forKey: "audioFile") ?? "whiteNoise"
    @State private var gainSliderValue : Float = UserDefaults.standard.object(forKey: "gain") as? Float ?? 15
    @State private var barChartWidth: CGFloat = 0
    @State private var showAdjust = false
    @Namespace private var soundSelection
    private var  noiseTypes : NoiseTypes = NoiseTypes.init()

    // Night mode: on while the sleep timer is counting down. It forces the dark palette, then dims and warms it.
    private var nightMode: Bool { soundPlaying && viewModel.timerMinutes > 0 && viewModel.timerRemaining > 0 }
    private var currentSound: SoundOption { SoundCatalog.sound(pickedAudioFile) }
    private var meterColor: Color { nightMode ? Color(red: 0.85, green: 0.55, blue: 0.3) : Color.squinary }

    var body: some View {
        ZStack {
            Backdrop(palette: currentSound.palette, animating: soundPlaying, night: nightMode)
            VStack {
                Spacer()
                Chart(Array(fftData.enumerated()), id: \.0){ index, yMag in
                    BarMark(
                        x: .value("index", index),
                        y: .value("value", yMag),
                        width: .fixed(barChartWidth / 40)
                    )
                }.foregroundStyle(meterColor.opacity(0.45)).chartYAxis(.hidden).chartXAxis(.hidden).chartYScale(domain: [0, 8]).chartXScale(domain: [0, 29])
                    .frame(height: 180)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barChartWidth = $0 }
            }
            .ignoresSafeArea(edges: .bottom)
            .accessibilityHidden(true)

            VStack(spacing: 28) {
                soundCards
                Spacer()
                ZStack {
                    Chart(Array(waveData.enumerated()), id: \.0){ index, yMag in
                        LineMark(
                            x: .value("index", index),
                            y: .value("value", yMag)
                        ).interpolationMethod(.catmullRom)
                    }.foregroundStyle(meterColor.opacity(0.6)).frame(maxWidth: .infinity, minHeight: 200, maxHeight: 200)
                        .chartYAxis(.hidden).chartXAxis(.hidden).chartXScale(domain: [0, 99]).task(id: soundPlaying) { await animateMeters() }
                        .padding(.horizontal, -20)
                        .accessibilityHidden(true)
                    playButton
                }
                timerMenu
                Spacer()
                adjustButton
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: 620)  // keep the cards phone-sized on big iPads
            .opacity(nightMode ? 0.7 : 1)  // lower contrast at night
        }
        .preferredColorScheme(nightMode ? .dark : nil)
        .animation(.easeInOut(duration: 2), value: nightMode)
        .sheet(isPresented: $showAdjust) {
            AdjustSheet(noiseType: $pickedNoiseType, gain: $gainSliderValue, eq: $freqEQInner, frequencies: viewModel.frequencies)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)  // sheets don't inherit the app's cap
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: soundPlaying)
        .sensoryFeedback(.selection, trigger: pickedAudioFile)
        .onChange(of: pickedNoiseType) {
            UserDefaults.standard.set(pickedNoiseType, forKey: "noiseType")
            Task{
                gainSliderValue = noiseTypes.Gains[pickedNoiseType]!
                viewModel.gainChanged(gain: gainSliderValue)
                freqEQInner = noiseTypes.Types[pickedNoiseType]!(viewModel.frequencies)
                await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner)
            }
        }
        .onChange(of: pickedAudioFile) {
            UserDefaults.standard.set(pickedAudioFile, forKey: "audioFile")
            viewModel.changeAudioFile(audioFile: pickedAudioFile, currentlyPlaying: soundPlaying)
            // The new sound gets a fresh engine, so carry the current EQ and gain over to it.
            viewModel.gainChanged(gain: gainSliderValue)
            Task { await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner) }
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

    private var soundCards: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                ForEach(SoundCatalog.sounds) { sound in
                    let selected = sound.id == pickedAudioFile
                    Button {
                        withAnimation(.bouncy) { pickedAudioFile = sound.id }
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: sound.symbol)
                                .font(.title2)
                                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: selected && soundPlaying)
                                .symbolEffect(.bounce, value: selected)
                                .frame(height: 30)
                            Text(sound.name).font(.footnote.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 20).fill(.primary.opacity(0.1))
                                    .stroke(.primary.opacity(0.45), lineWidth: 1.5)
                                    .matchedGeometryEffect(id: "soundSelection", in: soundSelection)
                            }
                        }
                        .contentShape(.rect(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
                    .accessibilityLabel(sound.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var playButton: some View {
        let diameter = playIconSize * 2.6
        let total = Double(viewModel.timerMinutes * 60)
        let progress = total > 0 ? Double(viewModel.timerRemaining) / total : 0
        return ZStack {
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
                Image(systemName: soundPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: playIconSize))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: diameter, height: diameter)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel(soundPlaying ? "Pause" : "Play")
        }
        .frame(width: diameter + 26, height: diameter + 26)
    }

    private var timerMenu: some View {
        Menu {
            Picker("Sleep timer", selection: Binding(get: { viewModel.timerMinutes }, set: { viewModel.setSleepTimer(minutes: $0) })) {
                Text("Off").tag(0)
                ForEach([1, 5, 10, 15, 30, 45, 60, 90, 120, 180, 240, 300], id: \.self) { minutes in
                    Text(presetName(minutes)).tag(minutes)
                }
            }
        } label: {
            Label(viewModel.timerMinutes == 0 ? "Sleep timer" : timerText,
                  systemImage: viewModel.timerMinutes == 0 ? "moon.zzz" : "moon.zzz.fill")
                .font(.system(.title2, design: .rounded, weight: .semibold)).monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .padding(.horizontal, 20).padding(.vertical, 10)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sleep timer")
        .accessibilityValue(viewModel.timerMinutes == 0 ? "Off" : "\(timerText) left")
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

    // Runs only while playing; .task(id:) cancels it on pause so the app is idle when silent.
    func animateMeters() async {
        while soundPlaying && !Task.isCancelled {
            withAnimation(.linear(duration: 0.18)) {
                waveData = viewModel.outWave()
                fftData = viewModel.outFFTMag()
            }
            try? await Task.sleep(for: .milliseconds(160))
        }
        withAnimation(.linear(duration: 0.18)) {
            waveData = Array(repeating: 0, count: waveData.count)
            fftData = Array(repeating: 0, count: fftData.count)
        }
    }

    private func presetName(_ minutes: Int) -> String {
        switch minutes {
        case 1: "1 minute"
        case 60: "1 hour"
        case let m where m > 60 && m % 60 == 0: "\(m / 60) hours"
        default: "\(minutes) minutes"
        }
    }

    private var timerText: String {
        let s = viewModel.timerRemaining
        return String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}
#Preview {
    ContentView(viewModel: AudioContentViewModel(audioFile: "whiteNoise"))
}
