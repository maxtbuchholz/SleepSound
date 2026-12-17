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
    // The make-up gain pushes loud sounds (Rain with pink or brown) past full scale; this keeps them from distorting.
    private let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
        componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
    // shortcut: each loop is decoded on first use and kept (~115 MB with all four mixed); stream from disk if memory becomes a problem.
    private var players: [String: (node: AVAudioPlayerNode, buffer: AVAudioPCMBuffer)] = [:]
    private var levels: [String: Float] = [:]
    // The audio tap writes this on the render thread while the UI reads it, so it sits behind a lock.
    private let meter = OSAllocatedUnfairLock(initialState: Float(0))
    public var rms: Float { meter.withLock { $0 } }
    private var windDownVolume: Float = 1
    private var playFade: Float = 0   // 0 stopped ... 1 playing; ramps so starting and stopping never cut
    private var ramp: Task<Void, Never>?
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
        audioEngine.attach(limiter)
        let mixer = audioEngine.mainMixerNode
        audioEngine.connect(mixNode, to: EQNode!, format: mixer.outputFormat(forBus: 0))
        audioEngine.connect(EQNode!, to: limiter, format: mixer.outputFormat(forBus: 0))
        audioEngine.connect(limiter, to: mixer, format: mixer.outputFormat(forBus: 0))

        // Before the main mixer, so the orb follows the sound and its fades but still breathes at a low Volume.
        Audio.installMeterTap(on: limiter, meter: meter)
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
    private nonisolated static func installMeterTap(on node: AVAudioNode, meter: OSAllocatedUnfairLock<Float>) {
        node.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var rms: Float = 0
            vDSP_rmsqv(samples, 1, &rms, vDSP_Length(buffer.frameLength))
            meter.withLock { [rms] in $0 = rms }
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
            ramp?.cancel()
            playFade = 0  // the system already silenced us; fade back in on resume
            applyFades()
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
        fade(to: 1, over: 1)
        delegate?.audio(didStart: self)
    }

    public func pause(fadingOver seconds: Double = 1) {
        wantsToPlay = false
        fade(to: 0, over: seconds) { [weak self] in
            for player in self?.players.values.map(\.node) ?? [] {
                player.pause()
            }
        }
        delegate?.audio(didPause: self)
    }
    // The Volume slider.
    public func setVolume(_ volume: Float) {
        audioEngine.mainMixerNode.outputVolume = volume
    }
    // The sleep timer easing the sound down.
    public func setWindDownVolume(_ volume: Float) {
        windDownVolume = volume
        applyFades()
    }
    private func applyFades() {
        mixNode.outputVolume = windDownVolume * playFade
    }
    // A new fade replaces the running one and starts from where it got to, so quick play/pause taps stay smooth.
    private func fade(to target: Float, over seconds: Double, then done: (() -> Void)? = nil) {
        ramp?.cancel()
        let start = playFade, steps = max(1, Int(seconds * 50))
        ramp = Task { [weak self] in
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(20))
                guard let self, !Task.isCancelled else { return }
                playFade = start + (target - start) * Float(step) / Float(steps)
                applyFades()
            }
            done?()
        }
    }
    public func setEquailizerOptions(gains: [Float]) {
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
