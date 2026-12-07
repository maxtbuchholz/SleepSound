//
//  ContentViewModel.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 4/13/24.
//

import Foundation
import AVFoundation
import Accelerate
import os
@MainActor
protocol AudioDelegate: AnyObject {
    func audio(didStart manager: Audio)
    func audio(didStop manager: Audio)
    func audio(didPause manager: Audio)
}
// One engine for every sound: each loop has its own player node, mixed by level into a
// shared mixer, then the EQ, then the output.
@MainActor
final class Audio {
    weak var delegate: AudioDelegate?

    // Variables
    private let audioEngine = AVAudioEngine()
    private let mixNode = AVAudioMixerNode()
    private var EQNode: AVAudioUnitEQ?
    // shortcut: each loop is decoded on first use and kept (~115 MB with all four mixed); stream from disk if memory becomes a problem.
    private var players: [String: (node: AVAudioPlayerNode, buffer: AVAudioPCMBuffer)] = [:]
    private var levels: [String: Float] = [:]
    // The audio tap writes these on the render thread while the UI reads them, so they sit behind a lock.
    private let meters = OSAllocatedUnfairLock(initialState: (wave: [Float](), fft: [Float]()))
    public var waveMag : [Float] { meters.withLock { $0.wave } }
    public var fftMag : [Float] { meters.withLock { $0.fft } }
    private var wantsToPlay = false
    private var interruptionObserver: NSObjectProtocol?
    init(frequencies: [Int]) {
        setUpEngine(frequencies: frequencies)
    }

    fileprivate func setUpEngine(frequencies: [Int]) {
        do{
            let audioSession = AVAudioSession.sharedInstance()

            try audioSession.setCategory(AVAudioSession.Category.soloAmbient)
            // No .mixWithOthers: iOS only gives lock-screen / Control Center controls to non-mixable audio.
            do { try AVAudioSession.sharedInstance().setCategory(AVAudioSession.Category.playback);
            try AVAudioSession.sharedInstance().setActive(true) } catch { print(error) }
        } catch{

        }
        // initial Equalizer.
        EQNode = AVAudioUnitEQ(numberOfBands: frequencies.count)
        EQNode!.globalGain = 1
        for i in 0...(EQNode!.bands.count-1) {
            EQNode!.bands[i].frequency  = Float(frequencies[i])
            EQNode!.bands[i].gain       = 0
            EQNode!.bands[i].bypass     = false
            EQNode!.bands[i].filterType = .parametric
        }

        audioEngine.attach(mixNode)
        audioEngine.attach(EQNode!)
        let mixer = audioEngine.mainMixerNode
        audioEngine.connect(mixNode, to: EQNode!, format: mixer.outputFormat(forBus: 0))
        audioEngine.connect(EQNode!, to: mixer, format: mixer.outputFormat(forBus: 0))

        Audio.installMeterTap(on: audioEngine.mainMixerNode, meters: meters)
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            // Read the plain values here; Notification itself isn't Sendable.
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated {
                self?.handleInterruption(type: type, options: options)
            }
        }
        engineStart()
    }
    // nonisolated so the tap closure isn't main-actor isolated: it runs on the audio render thread,
    // and Swift 6 would trap if a main-actor closure ran there.
    private nonisolated static func installMeterTap(on mixer: AVAudioMixerNode, meters: OSAllocatedUnfairLock<(wave: [Float], fft: [Float])>) {
        let bufferSize = 1024
        let waveDisplaySize = 100
        nonisolated(unsafe) let fftSetup = vDSP_DFT_zop_CreateSetup(nil, UInt(bufferSize), vDSP_DFT_Direction.FORWARD)
        mixer.installTap(onBus: 0, bufferSize: UInt32(bufferSize), format: nil) { buffer, _ in
            // The tap's buffer size is only a request; skip short buffers so the FFT never reads past the end.
            guard let samples = buffer.floatChannelData?[0], let fftSetup, buffer.frameLength >= UInt32(bufferSize) else { return }
            let wave = Array(UnsafeBufferPointer(start: samples, count: waveDisplaySize))
            let fft = FFT.vfft(data: samples, setup: fftSetup)
            meters.withLock { $0 = (wave, fft) }
        }
    }
    public func isEngineRunning() -> Bool {
        return audioEngine.isRunning
    }

    public func engineStart() {
        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            assertionFailure("failed to audioEngine start. Error: \(error)")
        }
    }

    // Sets how loud one loop is in the mix (0 = silent). Loads it the first time it's heard.
    public func setLevel(_ level: Float, for name: String) {
        levels[name] = level
        if level > 0, players[name] == nil {
            load(name)
        }
        guard let player = players[name] else { return }
        player.node.volume = level
        if wantsToPlay, level > 0, !player.node.isPlaying {
            player.node.play()
        }
    }

    private func load(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3"),
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else {
            assertionFailure("failed to load \(name).mp3")
            return
        }
        let node = AVAudioPlayerNode()
        audioEngine.attach(node)
        audioEngine.connect(node, to: mixNode, format: buffer.format)
        node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        players[name] = (node, buffer)
    }

    // A call or Siri stops the engine; resume afterwards if the system says to and we were playing.
    private func handleInterruption(type: UInt?, options: UInt?) {
        if let type, AVAudioSession.InterruptionType(rawValue: type) == .began {
            delegate?.audio(didPause: self)  // keep wantsToPlay so we can resume
            return
        }
        guard let raw = type,
              AVAudioSession.InterruptionType(rawValue: raw) == .ended,
              let opts = options,
              AVAudioSession.InterruptionOptions(rawValue: opts).contains(.shouldResume),
              wantsToPlay else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        play()
    }

    public func play() {
        wantsToPlay = true
        // The engine can be stopped by an interruption or a route change; restart it so play isn't silent.
        if !audioEngine.isRunning {
            engineStart()
            // Re-queue the loops in case the stop dropped them; they restart from the top, which is fine for ambient loops.
            for player in players.values {
                player.node.stop()
                player.node.scheduleBuffer(player.buffer, at: nil, options: .loops, completionHandler: nil)
            }
        }
        for (name, player) in players where (levels[name] ?? 0) > 0 {
            player.node.play()
        }
        delegate?.audio(didStart: self)
    }

    public func pause() {
        wantsToPlay = false
        for player in players.values {
            player.node.pause()
        }
        delegate?.audio(didPause: self)
    }
    // Master volume for the sleep-timer fade.
    public func setVolume(_ volume: Float) {
        mixNode.outputVolume = volume
    }
    public func setEquailizerOptions(gains: [Float]) async {
        guard let EQNode = EQNode else {
            return
        }
        for i in 0...(EQNode.bands.count-1) {
            EQNode.bands[i].gain = gains[i]
        }
    }
    public func setGain(gain : Float){
        guard let EQNode = EQNode else {
            return
        }
        EQNode.globalGain = gain
    }
}
