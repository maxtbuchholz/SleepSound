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
    @ScaledMetric(relativeTo: .callout) private var bandLabelWidth: CGFloat = 40
    @State private var waveData : [Float] = Array(repeating: 0, count: 100)
    @State private var fftData : [Float] = Array(repeating: 0, count: 30)
    @State private var longTimeWaveData : [Float] = Array(repeating: 0, count: 50)
    @State private var longTimeFftData : [Float] = Array(repeating: 0, count: 30)
    @State private var prevLongTimeWaveData : [Float] = Array(repeating: 0, count: 50)
    @State private var prevLongTimeFftData : [Float] = Array(repeating: 0, count: 30)
    private var soundPlaying: Bool { viewModel.isPlaying }
    // Restored from the last session; written back in the onChange handlers below.
    @State fileprivate var freqEQInner: [Float] = (UserDefaults.standard.array(forKey: "eq") as? [Float]).flatMap { $0.count == 8 ? $0 : nil } ?? [0, -3, -6, -9, -12, -15, -18, -21]
    @State private var pickedNoiseType : String = UserDefaults.standard.string(forKey: "noiseType") ?? "pink"
    @State private var pickedAudioFile : String = UserDefaults.standard.string(forKey: "audioFile") ?? "whiteNoise"
    @State private var gainSliderValue : Float = UserDefaults.standard.object(forKey: "gain") as? Float ?? 15
    @State var backgroundRotation = 0.0
    @State private var barChartWidth: CGFloat = 0
    private var  noiseTypes : NoiseTypes = NoiseTypes.init()
    //var timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack {
            ZStack{
                GeometryReader{ proxy in
                    let size = proxy.size
                    Circle()
                        .fill(Color.squinary)
                        .padding(20)
                        .blur(radius: 250)
                        .offset(x: -size.width/5, y: -size.height/5)
                    Circle()
                        .fill(Color.stertiary)
                        .padding(20)
                        .blur(radius: 200)
                        .offset(x: size.width/1.8, y: size.height/3)
                    Circle()
                        .fill(Color.squaternary)
                        .padding(20)
                        .blur(radius: 200)
                        .offset(x: -size.width/4, y: size.height/2)
                }.rotationEffect(Angle(degrees: backgroundRotation))
                VStack{
                    GlassEffectContainer {
                    HStack{
                        Picker("Noise Type", selection: $pickedNoiseType) {
                            Text("White").tag("white")
                            Text("Pink").tag("pink")
                            Text("Brown").tag("brown")
                            Text("Green").tag("green")
                            Text("Blue").tag("blue")
                            Text("Violet").tag("violet")
                        }.tint(Color.splain).glassEffect(.regular.interactive(), in: .capsule)
                        .onChange(of: pickedNoiseType) {
                            UserDefaults.standard.set(pickedNoiseType, forKey: "noiseType")
                            Task{
                                gainSliderValue = noiseTypes.Gains[pickedNoiseType]!
                                viewModel.gainChanged(gain: gainSliderValue)
                                freqEQInner = noiseTypes.Types[pickedNoiseType]!(viewModel.frequencies)
                                await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner)
                            }
                        }
                        Picker("Audio", selection: $pickedAudioFile) {
                            Text("Noise").tag("whiteNoise")
                            Text("Rain").tag("rainWindow")
                            Text("Rain 2").tag("rainGarage")
                            Text("Trees").tag("trees")
                        }.tint(Color.splain).glassEffect(.regular.interactive(), in: .capsule)
                        .onChange(of: pickedAudioFile) {
                            UserDefaults.standard.set(pickedAudioFile, forKey: "audioFile")
                            viewModel.changeAudioFile(audioFile: pickedAudioFile, currentlyPlaying: soundPlaying)
                            // The new sound gets a fresh engine, so carry the current EQ and gain over to it.
                            viewModel.gainChanged(gain: gainSliderValue)
                            Task { await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner) }
                        }
                    }
                    }
                    Menu {
                        Picker("Sleep timer", selection: Binding(get: { viewModel.timerMinutes }, set: { viewModel.setSleepTimer(minutes: $0) })) {
                            Text("Off").tag(0)
                            ForEach([15, 30, 45, 60, 90, 120], id: \.self) { minutes in
                                Text("\(minutes) minutes").tag(minutes)
                            }
                        }
                    } label: {
                        Label(timerText, systemImage: viewModel.timerRemaining == 0 ? "moon.zzz" : "moon.zzz.fill")
                            .font(.system(.largeTitle, design: .rounded, weight: .medium)).monospacedDigit()
                            .foregroundStyle(Color.plain)
                            .padding(.horizontal, 22).padding(.vertical, 10)
                            .glassEffect(.regular.interactive(), in: .capsule)
                    }
                    .accessibilityLabel("Sleep timer")
                    .accessibilityValue(viewModel.timerRemaining == 0 ? "Off" : "\(timerText) left")
                    ZStack{
                        Chart(Array(waveData.enumerated()), id: \.0){ index, yMag in
                            LineMark(
                                x: .value("index", index),
                                y: .value("value", yMag)
                            ).interpolationMethod(.catmullRom)
                        }.foregroundStyle(Color.squinary).frame(maxWidth: .infinity, minHeight: 200, maxHeight: 200)
                            //.onReceive(waveTimer, perform: updateWaveData)
                            .chartYAxis(.hidden).chartXAxis(.hidden).chartXScale(domain: [0, 99]).task(id: soundPlaying) { await animateMeters() }
                            .accessibilityHidden(true)
                        Button{
                            viewModel.setPlaying(!soundPlaying)
                        } label :{
                            Image(systemName: soundPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: playIconSize))
                                .contentTransition(.symbolEffect(.replace))
                                .foregroundStyle(Color.splain)
                                .frame(width: playIconSize * 1.7, height: playIconSize * 1.7)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .accessibilityLabel(soundPlaying ? "Pause" : "Play")
                    }.containerRelativeFrame(.vertical) { height, _ in height / 6 }
                    VStack(spacing: 6) {
                    HStack{
                        Text("Gain").font(.headline)
                        Slider(value: $gainSliderValue, in: 0...30) { Text("Gain") }
                            .tint(.gray)
                    }
                        .onChange(of: gainSliderValue) {
                            UserDefaults.standard.set(gainSliderValue, forKey: "gain")
                            viewModel.gainChanged(gain: gainSliderValue)
                        }
                        .task {
                            // Apply the starting noise preset; before this the engine played flat at gain 1 while the UI showed Pink.
                            viewModel.gainChanged(gain: gainSliderValue)
                            await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner)
                        }
                    Divider()
                        VStack{
                            ForEach(viewModel.frequencies.indices, id: \.self) { i in
                                HStack{
                                    Slider(value: $freqEQInner[i], in: -42...0) { Text("\(viewModel.frequencies[i]) hertz") }
                                        .tint(.gray)
                                    Text(bandName(viewModel.frequencies[i]))
                                        .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                                        .frame(minWidth: bandLabelWidth, alignment: .trailing)
                                        .accessibilityHidden(true)  // the slider already says "125 hertz"
                                }
                            }
                        }
                            .onChange(of: freqEQInner) {
                                UserDefaults.standard.set(freqEQInner, forKey: "eq")
                                Task { await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner) }
                            }
                    }
                        .padding(.horizontal, 20).padding(.vertical, 14)
                        .glassEffect(.regular, in: .rect(cornerRadius: 28))
                        .padding(.horizontal, 15)
                    Spacer()
                    Chart(Array(fftData.enumerated()), id: \.0){ index, yMag in
                        BarMark(
                            x: .value("index", index),
                            y: .value("value", yMag),
                            width: .fixed(barChartWidth / 40)
                        )
                    }.foregroundStyle(Color.squinary).chartYAxis(.hidden).chartXAxis(.hidden).chartYScale(domain: [0, 8]).chartXScale(domain: [0, 29]).frame(maxHeight: .infinity)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barChartWidth = $0 }.ignoresSafeArea(edges: .bottom)
                        .accessibilityHidden(true)
                }.frame(maxHeight: .infinity).ignoresSafeArea(edges: .bottom)
            }
        }
        // Everything is on one screen, so cap text growth where nine sliders still fit.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
    // Runs only while playing; .task(id:) cancels it on pause so the app is idle when silent.
    func animateMeters() async {
        while soundPlaying && !Task.isCancelled {
            backgroundRotation += 1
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
    //let waveTimer = Timer.publish(every: 0.2, on: RunLoop.main, in: .common).autoconnect()
    private func bandName(_ hz: Int) -> String {
        hz >= 1000 ? "\(hz / 1000)k" : "\(hz)"
    }
    private var timerText: String {
        let s = viewModel.timerRemaining
        return String(format: "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}
#Preview {
    ContentView(viewModel: AudioContentViewModel(audioFile: "whiteNoise"))
}
