//
//  Sleep_SoundTests.swift
//  Sleep SoundTests
//
//  Created by Max Buchholz on 4/13/24.
//

import Foundation
import Testing
@testable import Soft_Sleep

struct NoiseCurveTests {
    let bands = [125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    let noise = NoiseTypes()

    @Test func everyNoiseColorHasACurveAndGain() {
        for option in SoundCatalog.noiseColors {
            #expect(noise.Types[option.id] != nil, "\(option.id) has no EQ curve")
            #expect(noise.Gains[option.id] != nil, "\(option.id) has no gain")
            #expect(noise.Types[option.id]!(bands).count == bands.count)
        }
    }

    @Test func whiteIsFlat() {
        #expect(noise.Types["white"]!(bands).allSatisfy { $0 == 0 })
    }

    @Test(arguments: [("pink", Float(-3)), ("brown", Float(-6))])
    func lowFrequencyNoiseFallsPerOctave(name: String, perOctave: Float) {
        let curve = noise.Types[name]!(bands)
        for (i, value) in curve.enumerated() {
            #expect(abs(value - perOctave * Float(i)) < 0.01, "\(name) band \(bands[i])")
        }
    }

    @Test(arguments: ["blue", "violet"])
    func highFrequencyNoiseRisesToTheTop(name: String) {
        let curve = noise.Types[name]!(bands)
        #expect(abs(curve.last!) < 0.01)
        #expect(zip(curve, curve.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func greenPeaksAt500Hz() {
        let curve = noise.Types["green"]!(bands)
        #expect(abs(curve[2]) < 0.01)
        #expect(curve.max() == curve[2])
    }

    @Test func curvesStayInsideTheSliderRange() {
        for (name, curve) in noise.Types {
            #expect(curve(bands).allSatisfy { (-42...0).contains($0) }, "\(name) leaves -42...0 dB")
        }
    }
}

struct CatalogTests {
    @Test func everySoundIsBundled() {
        for sound in SoundCatalog.sounds {
            #expect(Bundle.main.url(forResource: sound.id, withExtension: "mp3") != nil, "\(sound.id).mp3 missing")
        }
    }

    @Test func idsAndNamesAreUnique() {
        #expect(Set(SoundCatalog.sounds.map(\.id)).count == SoundCatalog.sounds.count)
        #expect(Set(SoundCatalog.sounds.map(\.name)).count == SoundCatalog.sounds.count)
        #expect(Set(SoundCatalog.noiseColors.map(\.id)).count == SoundCatalog.noiseColors.count)
    }

    @Test func unknownSoundFallsBackToNoise() {
        #expect(SoundCatalog.sound("nope").id == "whiteNoise")
    }
}

struct LoudnessTests {
    @Test func loudnessMapsTheUsefulRange() {
        #expect(AudioContentViewModel.loudness(rms: 0) == 0)
        #expect(AudioContentViewModel.loudness(rms: 0.001) == 0)            // -60 dB
        #expect(AudioContentViewModel.loudness(rms: 1) == 1)
        #expect(abs(AudioContentViewModel.loudness(rms: 0.0237) - 0.5) < 0.01)  // -32.5 dB, the middle
    }

    @Test func orbSwellsSlowlyAndOnlyWithSound() {
        #expect(Orb.swell(loudness: 0, at: 3.5) == 0)
        #expect(abs(Orb.swell(loudness: 1, at: 3.5) - 1) < 0.001)           // top of the 7-second breath
        #expect(abs(Orb.swell(loudness: 1, at: 7) - Orb.swell(loudness: 1, at: 0)) < 0.001)
        #expect(Orb.swell(loudness: 0.5, at: 3.5) < Orb.swell(loudness: 1, at: 3.5))
        for t in stride(from: 0.0, to: 14, by: 0.1) {
            #expect((0...1).contains(Orb.swell(loudness: 5, at: t)))         // so the scale stays 1.0...1.06
        }
    }
}

struct WindDownTests {
    private func wind(_ remaining: Int, _ minutes: Int) -> Double {
        AudioContentViewModel.windDown(remaining: remaining, totalMinutes: minutes)
    }

    @Test func longTimersWindDownOverTheLastTenMinutes() {
        #expect(wind(3600, 60) == 0)
        #expect(wind(600, 60) == 0)
        #expect(wind(300, 60) == 0.5)
        #expect(wind(0, 60) == 1)
        #expect(wind(600, 30) == 0 && wind(300, 30) == 0.5)
    }

    @Test func shortTimersUseTheFinalThird() {
        #expect(wind(300, 15) == 0)
        #expect(wind(150, 15) == 0.5)
        #expect(wind(20, 1) == 0 && wind(10, 1) == 0.5)
    }

    @Test func noTimerNeverWindsDown() {
        #expect(wind(0, 0) == 0)
    }

    @Test func windDownIsTwelveDecibels() {
        #expect(AudioContentViewModel.windDownVolume(0) == 1)
        #expect(abs(20 * log10(AudioContentViewModel.windDownVolume(1)) + 12) < 0.01)
    }
}

struct ToneTests {
    @Test(arguments: [("brown", 0.0), ("pink", 0.5), ("white", 1.0)])
    func spectrumPassesThroughTheNamedColors(name: String, position: Double) {
        let noise = NoiseTypes()
        var tone = Tone()
        tone.setSpectrum(position)
        #expect(tone.noiseType == name)
        #expect(zip(tone.eq, noise.Types[name]!(Tone.bands)).allSatisfy { abs($0 - $1) < 0.01 })
        #expect(tone.gain == noise.Gains[name]!)
    }

    @Test func centeredPadLeavesTheCurveAlone() {
        let tone = Tone()
        #expect(tone.appliedEQ == tone.eq && tone.appliedGain == tone.gain)
    }

    @Test func padTiltsAndSoftens() {
        var tone = Tone()
        tone.choose("white")
        tone.warmth = -1
        #expect(tone.appliedEQ.first! == 6 && tone.appliedEQ.last! == -6)
        tone.warmth = 1
        #expect(tone.appliedEQ.first! == -6 && tone.appliedEQ.last! == 6)
        tone.warmth = 0
        tone.distance = 1
        #expect(tone.appliedEQ.first! == 0 && tone.appliedEQ.last! == -14)
        #expect(tone.appliedGain == -6)
        #expect(tone.eq.allSatisfy { $0 == 0 }, "the pad must not overwrite the curve")
    }

    @Test func toneSurvivesSavingAndReadsOlderSettings() {
        let name = "ToneTests", defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("brown", forKey: "noiseType")   // what 1.0.2 saved
        defaults.set(Float(28), forKey: "gain")
        var tone = Tone.load(from: defaults)
        #expect(tone.spectrum == 0 && tone.gain == 28 && tone.onSpectrum)
        tone.choose("violet")
        tone.warmth = -0.5
        tone.distance = 0.25
        tone.save(to: defaults)
        #expect(Tone.load(from: defaults) == tone)
    }
}

struct ThemeTests {
    @Test func duskOnlyByDay() {
        func at(_ hour: Int) -> Theme { .current(at: Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now)!) }
        #expect(at(7) == .dusk && at(12) == .dusk && at(18) == .dusk)
        #expect(at(19) == .night && at(2) == .night && at(6) == .night)
    }
}

struct SharedStateTests {
    @Test func snapshotRoundTrips() {
        let original = SharedState.read()
        defer { SharedState.write(original) }
        let end = Date(timeIntervalSince1970: 2_000_000_000)
        SharedState.write(SharedSnapshot(soundName: "Trees", symbol: "tree.fill", isPlaying: true,
                                         timerEnd: end, timerTotal: 900, timerRemaining: 600))
        let read = SharedState.read()
        #expect(read.soundName == "Trees")
        #expect(read.isPlaying)
        #expect(read.timerEnd == end)
        #expect(read.timerTotal == 900 && read.timerRemaining == 600)
    }
}

@MainActor
@Suite(.serialized)
struct ViewModelTests {
    init() { UserDefaults.standard.removeObject(forKey: "sleepMinutes") }

    @Test func playPauseUpdatesStateAndWidgets() async throws {
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        defer { vm.setPlaying(false) }
        vm.setPlaying(true)
        #expect(vm.isPlaying)
        #expect(SharedState.read().isPlaying)
        try await Task.sleep(for: .milliseconds(1500))
        #expect(vm.loudness > 0)     // the meter tap is delivering audio
        vm.setPlaying(false)
        #expect(!vm.isPlaying)
        #expect(!SharedState.read().isPlaying)
        #expect(vm.loudness > 0, "stopping should fade, not cut")
        try await Task.sleep(for: .milliseconds(1800))
        #expect(vm.loudness == 0)
    }

    @Test func sleepTimerIsSavedAndCountsDownOnlyWhilePlaying() async throws {
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        defer { vm.setPlaying(false); vm.setSleepTimer(minutes: 0) }
        vm.setSleepTimer(minutes: 5)
        #expect(vm.timerRemaining == 300)
        #expect(UserDefaults.standard.integer(forKey: "sleepMinutes") == 5)
        try await Task.sleep(for: .milliseconds(1500))
        #expect(vm.timerRemaining == 300, "counted down while paused")
        vm.setPlaying(true)
        try await Task.sleep(for: .milliseconds(2300))
        #expect((297...298).contains(vm.timerRemaining))
        #expect(SharedState.read().timerEnd != nil)
        vm.setPlaying(false)
        let paused = vm.timerRemaining
        try await Task.sleep(for: .milliseconds(1500))
        #expect(vm.timerRemaining == paused, "kept counting after pause")
    }

    @Test func turningTheTimerOffClearsIt() {
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        vm.setSleepTimer(minutes: 30)
        vm.setSleepTimer(minutes: 0)
        #expect(vm.timerMinutes == 0 && vm.timerRemaining == 0)
        #expect(SharedState.read().timerEnd == nil)
    }

    @Test func switchingSoundsKeepsPlaying() async throws {
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        defer { vm.setPlaying(false) }
        vm.setPlaying(true)
        for sound in SoundCatalog.sounds {
            vm.changeAudioFile(audioFile: sound.id, currentlyPlaying: vm.isPlaying)
            #expect(vm.isPlaying)
            #expect(SharedState.read().soundName == sound.name)
        }
        try await Task.sleep(for: .milliseconds(1500))
        #expect(vm.loudness > 0)
    }

    @Test func eqAcceptsEveryNoiseCurve() {
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        let noise = NoiseTypes()
        for option in SoundCatalog.noiseColors {
            vm.SpreadEQFromValues(innerFreqEQ: noise.Types[option.id]!(vm.frequencies))
            vm.gainChanged(gain: noise.Gains[option.id]!)
        }
    }
}

@MainActor
@Suite(.serialized)
struct MixTests {
    init() { UserDefaults.standard.removeObject(forKey: "mix") }

    @Test func mixingKeepsTheLoudestAsTheMainSound() {
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        defer { UserDefaults.standard.removeObject(forKey: "mix") }
        vm.setLevel(0.5, for: "rainWindow")
        #expect(vm.audioFile == "whiteNoise")
        #expect(vm.mixName == "Noise + Rain")
        vm.setLevel(0.2, for: "whiteNoise")
        #expect(vm.audioFile == "rainWindow")
        #expect((UserDefaults.standard.dictionary(forKey: "mix") as? [String: Float])?["rainWindow"] == 0.5)
    }

    @Test func levelsAreClampedAndSoloResetsTheMix() {
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        defer { UserDefaults.standard.removeObject(forKey: "mix") }
        vm.setLevel(3, for: "trees")
        vm.setLevel(-1, for: "rainGarage")
        #expect(vm.levels["trees"] == 1 && vm.levels["rainGarage"] == 0)
        vm.changeAudioFile(audioFile: "rainGarage", currentlyPlaying: false)
        #expect(vm.levels.filter { $0.value > 0 }.keys.sorted() == ["rainGarage"])
        #expect(vm.mixName == "Rain 2")
    }

    @Test func savedMixIsRestored() {
        UserDefaults.standard.set(["trees": Float(0.7), "rainWindow": Float(0.3)], forKey: "mix")
        defer { UserDefaults.standard.removeObject(forKey: "mix") }
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        #expect(vm.audioFile == "trees")
        #expect(vm.levels["rainWindow"] == 0.3)
    }

    @Test func playingAMixDeliversAudio() async throws {
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        defer { vm.setPlaying(false); UserDefaults.standard.removeObject(forKey: "mix") }
        vm.setLevel(0.6, for: "trees")
        vm.setPlaying(true)
        try await Task.sleep(for: .milliseconds(1500))
        #expect(vm.loudness > 0)
    }
}

struct TypeTests {
    @Test func numeralsGetLighterLater() {
        func at(_ hour: Int) -> Date { Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now)! }
        #expect(Typography.lateWeight(at(12)) == .semibold)
        #expect(Typography.lateWeight(at(23)) == .light)
        #expect(Typography.lateWeight(at(2)) == .thin)
        #expect(Typography.timer(3725) == "1:02:05")
        #expect(Typography.hoursMinutes(2700) == "0:45" && Typography.hoursMinutes(2699) == "0:45")
        #expect(Typography.hoursMinutes(1) == "0:01" && Typography.hoursMinutes(0) == "0:00")
    }
}
