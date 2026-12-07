//
//  ContentViewModel.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 4/13/24.
//

import Foundation
import AVFoundation
import Observation
import MediaPlayer
import ActivityKit
import WidgetKit

@MainActor @Observable
final class AudioContentViewModel {
    public let backFrequencies: [Int] = [63, 94, 125, 187, 250, 375, 500, 750, 1000, 1500, 2000, 3000, 4000, 6000, 8000, 12000, 16000, 20000]
    private var freqEQOuter: [Float] = Array(repeating: Float(0.0), count: 17)
    public let frequencies: [Int] = [125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    var audio : Audio
    private var logarithmicBinsFreq : [Float] = []
    private var linearToLogarithmicBins : [[Int]] = [[]]
    private var fftBinFreq : [Float] = []
    private var sampleRate : Double = 44100.0
    let bufferSize = 1024
    var halfbufferSize = 256
    private var outerInnerFrequencyPercentages: [[Int : Float]] = []
    private var liveActivity: Activity<SleepTimerAttributes>?
    // How loud each sound is in the mix (0...1), saved between launches. audioFile is the loudest one,
    // which picks the background and the name shown on the Lock Screen.
    private(set) var levels: [String: Float]
    private(set) var audioFile: String
    private(set) var isPlaying = false
    // Follows the audio fade at the end of the sleep timer, so the visuals dissolve with the sound.
    private(set) var fadeLevel: Float = 1
    // Sleep timer: the chosen length (saved) and the seconds left; 0 minutes means off.
    private(set) var timerMinutes = UserDefaults.standard.integer(forKey: "sleepMinutes")
    private(set) var timerRemaining = 0
    private var countdown: Task<Void, Never>?
    init(audioFile: String) {
        let saved = (UserDefaults.standard.dictionary(forKey: "mix") as? [String: Float])?
            .filter { id, level in SoundCatalog.sounds.contains { $0.id == id } && (0...1).contains(level) }
        let mix = saved.flatMap { $0.values.contains { $0 > 0 } ? $0 : nil } ?? [audioFile: 1]
        levels = mix
        self.audioFile = Self.loudest(in: mix) ?? audioFile
        audio = Audio(frequencies: backFrequencies)
        for (id, level) in mix {
            audio.setLevel(level, for: id)
        }
        //audio.setEquailizerOptions(gains: [0, -3, -6, -9, -12, -15, -18, -21, -24, -27, -30])
        //audio.setEquailizerOptions(gains: [0, -6, -12, -18, -24, -30, -36, -42, -48, -52, -58])
        settupFFTBinFrequencies()
        var testFreq = Float(110.0)
        while testFreq < fftBinFreq[fftBinFreq.count - 1]{
            logarithmicBinsFreq.append(testFreq)
            testFreq *= pow(2, 3/12)
        }
        linearToLogarithmicBins = Array(repeating: [], count: logarithmicBinsFreq.count)
        for i in 0..<(fftBinFreq.count) {
            var closestBin = 0
            var closestDst = Float(-1.0)
            for j in 0..<(logarithmicBinsFreq.count){
                let dst = abs(fftBinFreq[i] - logarithmicBinsFreq[j])
                if(dst < closestDst) || (closestDst == -1){
                    closestDst = dst
                    closestBin = j
                }
            }
            if closestDst != -1{
                linearToLogarithmicBins[closestBin].append(i)
            }
        }
        outerInnerFrequencyPercentages = Array(repeating: [:], count: backFrequencies.count)
        for i in 0..<(backFrequencies.count){
            var start = -1
            for j in 0..<(frequencies.count){
                if(backFrequencies[i] >= frequencies[j]){
                    start = j
                }
            }
            if(start == -1){
                outerInnerFrequencyPercentages[i][0] = 1
            } else if(start + 1 == frequencies.count){
                outerInnerFrequencyPercentages[i][frequencies.count - 1] = 1
            } else{   //in between inner frequencies
                let distanceAbove = backFrequencies[i] - frequencies[start]
                let distanceBetween = frequencies[start + 1] - frequencies[start]
                let perToUpper = Float(distanceAbove) / Float(distanceBetween)
                
                outerInnerFrequencyPercentages[i][start] = 1 - perToUpper
                outerInnerFrequencyPercentages[i][start + 1] = perToUpper
            }
        }
        timerRemaining = timerMinutes * 60
        audio.delegate = self
        setupRemoteCommands()
        PlaybackBridge.setPlaying = { [weak self] play in self?.setPlaying(play) }
        PlaybackBridge.isPlaying = { [weak self] in self?.isPlaying ?? false }
        PlaybackBridge.playSound = { [weak self] id, minutes in
            guard let self else { return }
            self.changeAudioFile(audioFile: id, currentlyPlaying: self.isPlaying)
            if let minutes { self.setSleepTimer(minutes: minutes) }
            self.setPlaying(true)
        }
        PlaybackBridge.setSleepTimer = { [weak self] minutes in self?.setSleepTimer(minutes: minutes) }
        // A Live Activity left over from a previous run (app killed) no longer matches anything.
        Task {
            for stale in Activity<SleepTimerAttributes>.activities {
                await stale.end(nil, dismissalPolicy: .immediate)
            }
        }
        publishState()
    }
    
    // MARK: Playback state, lock screen and sleep timer
    
    func setPlaying(_ play: Bool) {
        isPlaying = play
        countdown?.cancel()
        setFade(1)
        PlayPause(play: play)
        if play && timerRemaining > 0 {
            startCountdown()
        }
        updateNowPlaying()
    }
    
    func setSleepTimer(minutes: Int) {
        timerMinutes = minutes
        UserDefaults.standard.set(minutes, forKey: "sleepMinutes")
        timerRemaining = minutes * 60
        countdown?.cancel()
        setFade(1)
        if isPlaying && timerRemaining > 0 {
            startCountdown()
        }
        publishState()
    }
    
    // Tells the Lock Screen widget, the Control Center toggle and the Live Activity what's going on.
    // "Rain + Trees" when sounds are mixed.
    var mixName: String {
        let names = SoundCatalog.sounds.filter { (levels[$0.id] ?? 0) > 0.05 }.map(\.name)
        return names.isEmpty ? SoundCatalog.sound(audioFile).name : names.joined(separator: " + ")
    }
    
    private func publishState() {
        let sound = SoundOption(id: audioFile, name: mixName, symbol: SoundCatalog.sound(audioFile).symbol, palette: [])
        let timerOn = timerMinutes > 0 && timerRemaining > 0
        let endDate = Date.now.addingTimeInterval(Double(timerRemaining))
        SharedState.write(SharedSnapshot(soundName: sound.name, symbol: sound.symbol, isPlaying: isPlaying,
                                         timerEnd: timerOn && isPlaying ? endDate : nil,
                                         timerTotal: timerMinutes * 60, timerRemaining: timerRemaining))
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()

        // Live Activity only while a sleep timer is set and has been started; it stays (paused) until the timer is cleared or ends.
        guard timerOn, isPlaying || liveActivity != nil else {
            endLiveActivity()
            return
        }
        let state = SleepTimerAttributes.ContentState(soundName: sound.name, symbol: sound.symbol, isPlaying: isPlaying,
                                                      endDate: endDate, remaining: timerRemaining, total: timerMinutes * 60)
        if let liveActivity {
            // Activity isn't Sendable, so look it up by id inside the task rather than capturing it.
            let id = liveActivity.id
            Task { await Self.activity(id)?.update(ActivityContent(state: state, staleDate: nil)) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            liveActivity = try? Activity.request(attributes: SleepTimerAttributes(), content: ActivityContent(state: state, staleDate: nil))
        }
    }
    
    private func endLiveActivity() {
        guard let liveActivity else { return }
        self.liveActivity = nil
        let id = liveActivity.id
        Task { await Self.activity(id)?.end(nil, dismissalPolicy: .immediate) }
    }
    
    private nonisolated static func activity(_ id: String) -> Activity<SleepTimerAttributes>? {
        Activity<SleepTimerAttributes>.activities.first { $0.id == id }
    }
    
    // Fade out at the end so the sound doesn't cut off abruptly: the last 30 s,
    // or the last quarter of a short timer (15 s for 1 minute).
    nonisolated static func fadeVolume(remaining: Int, totalMinutes: Int) -> Float {
        let fade = max(1, min(30, totalMinutes * 60 / 4))
        return Float(min(max(remaining, 0), fade)) / Float(fade)
    }
    
    private func setFade(_ level: Float) {
        fadeLevel = level
        audio.setVolume(level)
    }
    
    private func startCountdown() {
        countdown = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                timerRemaining -= 1
                setFade(Self.fadeVolume(remaining: timerRemaining, totalMinutes: timerMinutes))
                if timerRemaining <= 0 {
                    setPlaying(false)
                    timerRemaining = timerMinutes * 60  // ready for next time
                    endLiveActivity()
                    publishState()
                    return
                }
            }
        }
    }
    
    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.setPlaying(true) }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.setPlaying(false) }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.setPlaying(!self.isPlaying)
            }
            return .success
        }
    }
    
    private func updateNowPlaying() {
        publishState()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: mixName,
            MPMediaItemPropertyArtist: "Soft Sleep",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
    }
    private func settupFFTBinFrequencies(){
        fftBinFreq = Array(repeating: Float(0.0), count: halfbufferSize)
        let offset = Float(sampleRate / Double(bufferSize))
        for i in 0..<(halfbufferSize){
            fftBinFreq[i] = Float(i) * offset
        }
    }
    public func PlayPause(play: Bool){
        if(play){
            audio.play()
        }else{
            audio.pause()
        }
    }
    public func outWave() -> [Float]{
        return audio.waveMag
    }
    public func outFFTMag() -> [Float]{
        return audio.fftMag// fftToVisual(data: audio.fftMag)
    }
    private func fftToVisual(data : [Float]) -> [Float]{
        var visual = Array(repeating: Float(0.0), count: logarithmicBinsFreq.count)
        if(data.count == 0){
            return visual
        }
        for i in 0..<(logarithmicBinsFreq.count){
            for j in 0..<(linearToLogarithmicBins[i].count){
                visual[i] += data[linearToLogarithmicBins[i][j]]
            }
            visual[i] /= Float(linearToLogarithmicBins[i].count)
        }
        return visual
    }
    private func updateFreqEQValues(freqEQ: [Float]) async {
        await audio.setEquailizerOptions(gains: freqEQ)
    }
    public func gainChanged(gain : Float){
        audio.setGain(gain: gain)
    }
    public func SpreadEQFromValues(innerFreqEQ : [Float]) async {
        freqEQOuter = Array(repeating: Float(0.0), count: backFrequencies.count)
        for i in 0..<(outerInnerFrequencyPercentages.count){
            for (index, percentage) in outerInnerFrequencyPercentages[i] {
                freqEQOuter[i] += innerFreqEQ[index] * percentage
            }
        } 
        await updateFreqEQValues(freqEQ: freqEQOuter)
    }
    // Solo one sound: it plays at full level and every other sound goes silent.
    public func changeAudioFile(audioFile: String, currentlyPlaying _: Bool){
        for sound in SoundCatalog.sounds {
            setLevel(sound.id == audioFile ? 1 : 0, for: sound.id, publish: false)
        }
        updateNowPlaying()
    }
    
    public func setLevel(_ level: Float, for id: String, publish: Bool = true) {
        let level = min(max(level, 0), 1)
        levels[id] = level
        audio.setLevel(level, for: id)
        if let loudest = Self.loudest(in: levels) {
            audioFile = loudest
        }
        UserDefaults.standard.set(levels, forKey: "mix")
        UserDefaults.standard.set(audioFile, forKey: "audioFile")
        if publish { updateNowPlaying() }
    }
    
    private static func loudest(in mix: [String: Float]) -> String? {
        mix.filter { $0.value > 0 }.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key
    }
}

// Keeps isPlaying in sync when the system pauses or resumes us (calls, Siri).
extension AudioContentViewModel: AudioDelegate {
    func audio(didStart manager: Audio) {
        guard !isPlaying else { return }
        isPlaying = true
        if timerRemaining > 0 {
            startCountdown()
        }
        updateNowPlaying()
    }
    func audio(didPause manager: Audio) {
        guard isPlaying else { return }
        isPlaying = false
        countdown?.cancel()
        updateNowPlaying()
    }
    func audio(didStop manager: Audio) {}
}
