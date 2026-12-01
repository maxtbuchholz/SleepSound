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
@MainActor
final class Audio {
    weak var delegate: AudioDelegate?
    
    // Variables
    private let player = AVAudioPlayerNode()
    private let audioEngine = AVAudioEngine()
    private var audioFileBuffer: AVAudioPCMBuffer?
    private var EQNode: AVAudioUnitEQ?
    // The audio tap writes these on the render thread while the UI reads them, so they sit behind a lock.
    private let meters = OSAllocatedUnfairLock(initialState: (wave: [Float](), fft: [Float]()))
    public var waveMag : [Float] { meters.withLock { $0.wave } }
    public var fftMag : [Float] { meters.withLock { $0.fft } }
    private var wantsToPlay = false
    private var interruptionObserver: NSObjectProtocol?
    init?(music: String, frequencies: [Int]) {
        setUpEngine(with: music, frequencies: frequencies)
    }
    
    fileprivate func setUpEngine(with name: String, frequencies: [Int]) {
        // Load a music file
        do {
            guard let musicUrl = Bundle.main.url(forResource: name, withExtension: "mp3") else { return }
            let audioFile = try AVAudioFile(forReading: musicUrl)
            audioFileBuffer = AVAudioPCMBuffer(pcmFormat: audioFile.processingFormat, frameCapacity: UInt32(audioFile.length))
            try audioFile.read(into: audioFileBuffer!)
        } catch {
            assertionFailure("failed to load the music. Error: \(error)")
            return
        }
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
        
        // Attach nodes to an engine.
        audioEngine.attach(EQNode!)
        audioEngine.attach(player)
        
        // Connect player to the EQNode.
        let mixer = audioEngine.mainMixerNode
        audioEngine.connect(player, to: EQNode!, format: mixer.outputFormat(forBus: 0))
        
        // Connect the EQNode to the mixer.
        audioEngine.connect(EQNode!, to: mixer, format: mixer.outputFormat(forBus: 0))
        
        // Schedule player to play the buffer on a loop.
        if let audioFileBuffer = audioFileBuffer {
            player.scheduleBuffer(audioFileBuffer, at: nil, options: .loops, completionHandler: nil)
        }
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
            // Re-queue the loop in case the stop dropped it; it restarts from the top, which is fine for ambient loops.
            player.stop()
            if let audioFileBuffer {
                player.scheduleBuffer(audioFileBuffer, at: nil, options: .loops, completionHandler: nil)
            }
        }
        player.play()
        delegate?.audio(didStart: self)
    }
    
    public func stop() {
        wantsToPlay = false
        player.stop()
        delegate?.audio(didStop: self)
    }
    
    public func end(){
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        audioEngine.mainMixerNode.removeTap(onBus: 0)
        audioEngine.stop()
        do {
            try AVAudioSession.sharedInstance().setActive(false)
        } catch {
            assertionFailure("failed to audioEngine stop. Error: \(error)")
        }
    }
    
    public func pause() {
        wantsToPlay = false
        player.pause()
        delegate?.audio(didPause: self)
    }
    public func setEquailizerOptions(gains: [Float]) async {
        guard let EQNode = EQNode else {
            return
        }
        for i in 0...(EQNode.bands.count-1) {
            EQNode.bands[i].gain = gains[i]
        }
    }
    public func setVolume(_ volume: Float) {
        player.volume = volume
    }
    public func setGain(gain : Float){
        guard let EQNode = EQNode else {
            return
        }
        EQNode.globalGain = gain
    }
}
