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
    public let frequencies: [Int] = Tone.bands
    var audio : Audio
    private var outerInnerFrequencyPercentages: [[Int : Float]] = []
    private var liveActivity: Activity<SleepTimerAttributes>?
    // How loud each sound is in the mix (0...1), saved between launches. audioFile is the loudest one,
    // which picks the background and the name shown on the Lock Screen.
    private(set) var levels: [Sound: Float]
    private(set) var audioFile: Sound
    private(set) var isPlaying = false
    // Saved here rather than in the view so a cold start from Siri or Control Center gets them too.
    var tone = Tone.load() {
        didSet {
            guard tone != oldValue else { return }
            saveSoon()
            applyTone()
        }
    }
    var volume = UserDefaults.standard.object(forKey: "volume") as? Float ?? 1 {
        didSet {
            saveSoon()
            applyVolume()
        }
    }
    private var pendingSave: Task<Void, Never>?
    // 0...1 over the end of the sleep timer: the sound eases down and the screen darkens with it.
    private(set) var windDown = 0.0
    // The timer ran out: the screen stays black until it's touched.
    var timerEnded = false
    // Sleep timer: the chosen length (saved) and the seconds left; 0 minutes means off.
    private(set) var timerMinutes = UserDefaults.standard.integer(forKey: "sleepMinutes")
    private(set) var timerRemaining = 0
    private(set) var timerEnd: Date?   // set while counting down
    private var countdown: Task<Void, Never>?
    init(audioFile: Sound) {
        let stored = UserDefaults.standard.dictionary(forKey: "mix") as? [String: Float] ?? [:]
        let saved = Dictionary(uniqueKeysWithValues: stored.compactMap { id, level in Sound(rawValue: id).map { ($0, level) } })
            .filter { (0...1).contains($0.value) }
        let mix = saved.values.contains { $0 > 0 } ? saved : [audioFile: 1]
        levels = mix
        self.audioFile = Self.loudest(in: mix) ?? audioFile
        audio = Audio(frequencies: backFrequencies)
        for (sound, level) in mix {
            audio.setLevel(level, for: sound)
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
        applyTone()
        applyVolume()
        audio.delegate = self
        setupRemoteCommands()
        PlaybackBridge.setPlaying = { [weak self] play in self?.setPlaying(play) }
        PlaybackBridge.isPlaying = { [weak self] in self?.isPlaying ?? false }
        PlaybackBridge.playSound = { [weak self] id, minutes in
            guard let self else { return }
            self.solo(Sound(rawValue: id) ?? .whiteNoise)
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
    
    func setPlaying(_ play: Bool, fadingOver seconds: Double = 1) {
        isPlaying = play
        stopCountdown()
        if play {
            timerEnded = false
            updateWindDown()
            audio.play()
            if timerRemaining > 0 { startCountdown() }
        } else {
            audio.pause(fadingOver: seconds)
        }
        updateNowPlaying()
    }
    
    func setSleepTimer(minutes: Int) {
        timerMinutes = minutes
        UserDefaults.standard.set(minutes, forKey: "sleepMinutes")
        timerRemaining = minutes * 60
        stopCountdown()
        updateWindDown()
        if isPlaying && timerRemaining > 0 {
            startCountdown()
        }
        publishState()
    }
    
    // Tells the Lock Screen widget, the Control Center toggle and the Live Activity what's going on.
    // "Rain + Trees" when sounds are mixed.
    var mixName: String {
        let names = Sound.allCases.filter { (levels[$0] ?? 0) > 0.05 }.map(\.name)
        return names.isEmpty ? audioFile.name : names.joined(separator: " + ")
    }
    
    private func publishState() {
        let name = mixName, symbol = audioFile.symbol
        let timerOn = timerMinutes > 0 && timerRemaining > 0
        let endDate = Date.now.addingTimeInterval(Double(timerRemaining))
        SharedState.write(SharedSnapshot(soundName: name, symbol: symbol, isPlaying: isPlaying,
                                         timerEnd: timerOn && isPlaying ? endDate : nil,
                                         timerTotal: timerMinutes * 60, timerRemaining: timerRemaining))
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()

        // Live Activity only while a sleep timer is set and has been started; it stays (paused) until the timer is cleared or ends.
        guard timerOn, isPlaying || liveActivity != nil else {
            endLiveActivity()
            return
        }
        let state = SleepTimerAttributes.ContentState(soundName: name, symbol: symbol, isPlaying: isPlaying,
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
    
    // How far into the wind-down we are: the last 10 minutes, or the final third of a timer under 30 minutes.
    nonisolated static func windDown(remaining: Int, totalMinutes: Int) -> Double {
        guard totalMinutes > 0 else { return 0 }
        let window = totalMinutes >= 30 ? 600 : totalMinutes * 60 / 3
        return 1 - Double(min(max(remaining, 0), window)) / Double(window)
    }
    
    // Eases down 12 dB by the time the timer runs out.
    nonisolated static func windDownVolume(_ windDown: Double) -> Float {
        Float(pow(10, -12 * windDown / 20))
    }
    
    private func updateWindDown() {
        windDown = Self.windDown(remaining: timerRemaining, totalMinutes: timerMinutes)
        audio.setWindDownVolume(Self.windDownVolume(windDown))
    }
    
    // Sliders change 60 times a second while dragged, so write once they rest.
    private func saveSoon() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.saveSliders() }
        }
    }
    
    // Also called when the app leaves the screen, so a change made just before isn't lost.
    func saveSliders() {
        guard let pendingSave else { return }
        pendingSave.cancel()
        self.pendingSave = nil
        tone.save()
        UserDefaults.standard.set(volume, forKey: "volume")
    }
    
    private func applyVolume() {
        audio.setVolume(volume * volume)  // squared: closer to how loudness is heard
    }
    
    private func applyTone() {
        gainChanged(gain: tone.appliedGain)
        spreadEQ(tone.appliedEQ)
    }
    
    private func stopCountdown() {
        countdown?.cancel()
        timerEnd = nil
    }
    
    private func startCountdown() {
        countdown?.cancel()
        // Counts to a fixed end time, so long timers don't drift away from the Live Activity.
        let end = Date.now.addingTimeInterval(Double(timerRemaining))
        timerEnd = end
        countdown = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                timerRemaining = max(0, Int(end.timeIntervalSinceNow.rounded()))
                updateWindDown()
                if timerRemaining <= 0 {
                    timerEnded = true
                    setPlaying(false, fadingOver: 5)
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
    // Live loudness as 0...1, from -55 dB (quiet Trees) to -10 dB (loud Rain).
    var loudness: Double { Self.loudness(rms: audio.rms) }
    nonisolated static func loudness(rms: Float) -> Double {
        rms > 0 ? min(max((20 * log10(Double(rms)) + 55) / 45, 0), 1) : 0
    }
    public func gainChanged(gain : Float){
        audio.setGain(gain: gain)
    }
    public func spreadEQ(_ innerFreqEQ: [Float]) {
        freqEQOuter = Array(repeating: Float(0.0), count: backFrequencies.count)
        for i in 0..<(outerInnerFrequencyPercentages.count){
            for (index, percentage) in outerInnerFrequencyPercentages[i] {
                freqEQOuter[i] += innerFreqEQ[index] * percentage
            }
        } 
        audio.setEqualizerGains(freqEQOuter)
    }
    // Solo one sound: it plays at full level and every other sound goes silent.
    func solo(_ sound: Sound) {
        for other in Sound.allCases where other != sound {
            setLevel(0, for: other, publish: false)
        }
        setLevel(1, for: sound)
    }
    
    // While a bubble is dragged, publish is false: the sound follows, saving and the widgets wait for the end.
    func setLevel(_ level: Float, for sound: Sound, publish: Bool = true) {
        let level = min(max(level, 0), 1)
        levels[sound] = level
        audio.setLevel(level, for: sound)
        if let loudest = Self.loudest(in: levels) {
            audioFile = loudest
        }
        guard publish else { return }
        UserDefaults.standard.set(Dictionary(uniqueKeysWithValues: levels.map { ($0.key.rawValue, $0.value) }), forKey: "mix")
        UserDefaults.standard.set(audioFile.rawValue, forKey: "audioFile")
        updateNowPlaying()
    }
    
    private static func loudest(in mix: [Sound: Float]) -> Sound? {
        mix.filter { $0.value > 0 }.max { $0.value < $1.value || ($0.value == $1.value && $0.key.rawValue > $1.key.rawValue) }?.key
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
        stopCountdown()
        updateNowPlaying()
    }
}
