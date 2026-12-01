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
    @State private var transparency = 0.0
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
                    HStack{
                        Picker("Noise Type", selection: $pickedNoiseType) {
                            Text("White").tag("white")
                            Text("Pink").tag("pink")
                            Text("Brown").tag("brown")
                            Text("Green").tag("green")
                            Text("Blue").tag("blue")
                            Text("Violet").tag("violet")
                        }.tint(Color.splain).overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.splain, lineWidth: 1).fill(.white).opacity(0.1).allowsHitTesting(false)
                        ).onChange(of: pickedNoiseType) {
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
                        }.tint(Color.splain).overlay(
RoundedRectangle(cornerRadius: 10).stroke(Color.splain, lineWidth: 1).fill(.white).opacity(0.1).allowsHitTesting(false)
                        ).onChange(of: pickedAudioFile) {
                            UserDefaults.standard.set(pickedAudioFile, forKey: "audioFile")
                            viewModel.changeAudioFile(audioFile: pickedAudioFile, currentlyPlaying: soundPlaying)
                            // The new sound gets a fresh engine, so carry the current EQ and gain over to it.
                            viewModel.gainChanged(gain: gainSliderValue)
                            Task { await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner) }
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
                        Text(timerText).foregroundStyle(Color.plain).font(.system(size: 40)).monospacedDigit().padding(10).overlay(
                            RoundedRectangle(cornerRadius: 10).stroke(Color.splain, lineWidth: 1).fill(.white).opacity(0.1).allowsHitTesting(false)
                        )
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
                        Button{
                            viewModel.setPlaying(!soundPlaying)
                            transparency = 0.4
                            withAnimation(.easeOut(duration: 0.2)){
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2){
                                    transparency = 0.0
                                }
                            }
                        } label :{
                            ZStack{
                                Circle().frame(width: 110, height: 110).opacity(transparency).tint(Color.saccent)
                                Image(systemName: "pause.fill").font(.system(size: 64)).scaleEffect(soundPlaying ? 1 : 0).opacity(soundPlaying ? 1 : 0).animation(.interpolatingSpring(stiffness: 170, damping: 15), value: soundPlaying).tint(Color.splain)
                                Image(systemName: "play.fill").font(.system(size: 64)).scaleEffect(soundPlaying ? 0 : 1).opacity(soundPlaying ? 0 : 1).animation(.interpolatingSpring(stiffness: 170, damping: 15), value: !soundPlaying).tint(Color.splain)
                            }//.overlay(Circle().stroke(Color.splain, lineWidth: 1)).background(Color.sbackground)
                        }
                    }.containerRelativeFrame(.vertical) { height, _ in height / 6 }
                    HStack{
                        Text("Gain")
                        Slider(value: $gainSliderValue, in: 0...30) { Text("Gain") }
                            .tint(.gray)
                    }.padding(EdgeInsets(top: -5, leading: 15, bottom: -5, trailing: 15))
                        .onChange(of: gainSliderValue) {
                            UserDefaults.standard.set(gainSliderValue, forKey: "gain")
                            viewModel.gainChanged(gain: gainSliderValue)
                        }
                        .task {
                            // Apply the starting noise preset; before this the engine played flat at gain 1 while the UI showed Pink.
                            viewModel.gainChanged(gain: gainSliderValue)
                            await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner)
                        }
                    VStack{
                        VStack{
                            ForEach(viewModel.frequencies.indices, id: \.self) { i in
                                HStack{
                                    Slider(value: $freqEQInner[i], in: -42...0) { Text("\(viewModel.frequencies[i]) hertz") }
                                        .tint(.gray)
                                    Text(toStringWithLength(num: viewModel.frequencies[i], length: 5))
                                }.padding(.leading, 20)
                                    .padding(.trailing, 20)
                            }
                        }.padding(.top, 10).padding(.bottom, 10)
                            .onChange(of: freqEQInner) {
                                UserDefaults.standard.set(freqEQInner, forKey: "eq")
                                Task { await viewModel.SpreadEQFromValues(innerFreqEQ: freqEQInner) }
                            }
                    }.frame(maxHeight: .infinity)//.background(Color.sbackground)
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.splain, lineWidth: 1).fill(.white).opacity(0.1).shadow(radius: 10).allowsHitTesting(false))
                        .padding(EdgeInsets(top: 0, leading: 15, bottom: 0, trailing: 15))
                    Spacer()
                    Chart(Array(fftData.enumerated()), id: \.0){ index, yMag in
                        BarMark(
                            x: .value("index", index),
                            y: .value("value", yMag),
                            width: .fixed(barChartWidth / 40)
                        )
                    }.foregroundStyle(Color.squinary).chartYAxis(.hidden).chartXAxis(.hidden).chartYScale(domain: [0, 8]).chartXScale(domain: [0, 29]).frame(maxHeight: .infinity)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barChartWidth = $0 }.ignoresSafeArea(edges: .bottom)
                }.frame(maxHeight: .infinity).ignoresSafeArea(edges: .bottom)
            }
        }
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
    private func toStringWithLength(num: Int, length: Int) -> String {
        var sNum = "\(num)"
        for _ in sNum.count..<(length){
            sNum = " " + sNum
        }
        return sNum
    }
    private var timerText: String {
        let s = viewModel.timerRemaining
        return String(format: "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}
#Preview {
    ContentView(viewModel: AudioContentViewModel(audioFile: "whiteNoise"))
}
