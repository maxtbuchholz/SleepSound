//
//  Sleep_SoundTests.swift
//  Sleep SoundTests
//
//  Created by Max Buchholz on 4/13/24.
//

import Foundation
import Testing
import Accelerate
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
            #expect(sound.palette.count == 3)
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

struct FFTTests {
    private func spectrum(_ samples: [Float]) -> [Float] {
        let setup = vDSP_DFT_zop_CreateSetup(nil, 1024, .FORWARD)!
        defer { vDSP_DFT_DestroySetup(setup) }
        var data = samples
        return data.withUnsafeMutableBufferPointer { FFT.vfft(data: $0.baseAddress!, setup: setup) }
    }

    @Test func silenceGivesZeroBars() {
        let bars = spectrum(Array(repeating: 0, count: 1024))
        #expect(bars.count == 30)
        #expect(bars.allSatisfy { $0 == 0 })
    }

    @Test func toneGivesFiniteNonNegativeBars() {
        let tone = (0..<1024).map { Float(sin(2 * Double.pi * 5 * Double($0) / 1024)) * 0.5 }
        let bars = spectrum(tone)
        #expect(bars.count == 30)
        #expect(bars.allSatisfy { $0.isFinite && $0 >= 0 })
        #expect(bars.firstIndex(of: bars.max()!) == 5)  // energy lands in bin 5
    }
}

struct FadeTests {
    @Test func longTimersFadeOverTheLast30Seconds() {
        #expect(SoftSleepFade.volume(remaining: 600, minutes: 30) == 1)
        #expect(SoftSleepFade.volume(remaining: 30, minutes: 30) == 1)
        #expect(SoftSleepFade.volume(remaining: 15, minutes: 30) == 0.5)
        #expect(SoftSleepFade.volume(remaining: 0, minutes: 30) == 0)
    }

    @Test func oneMinuteFadesOverTheLast15Seconds() {
        #expect(SoftSleepFade.volume(remaining: 45, minutes: 1) == 1)
        #expect(SoftSleepFade.volume(remaining: 15, minutes: 1) == 1)
        #expect(abs(SoftSleepFade.volume(remaining: 5, minutes: 1) - 1.0 / 3) < 0.001)
    }

    @Test func fiveMinutesUseTheFull30Seconds() {
        #expect(SoftSleepFade.volume(remaining: 15, minutes: 5) == 0.5)
    }
}

// Thin alias so the tests read naturally.
enum SoftSleepFade {
    static func volume(remaining: Int, minutes: Int) -> Float {
        AudioContentViewModel.fadeVolume(remaining: remaining, totalMinutes: minutes)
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
        try await Task.sleep(for: .milliseconds(500))
        #expect(vm.outWave().count == 100)     // the meter tap is delivering audio
        #expect(vm.outFFTMag().count == 30)
        vm.setPlaying(false)
        #expect(!vm.isPlaying)
        #expect(!SharedState.read().isPlaying)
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
        try await Task.sleep(for: .milliseconds(500))
        #expect(vm.outWave().count == 100)
    }

    @Test func eqAcceptsEveryNoiseCurve() async {
        let vm = AudioContentViewModel(audioFile: "whiteNoise")
        let noise = NoiseTypes()
        for option in SoundCatalog.noiseColors {
            await vm.SpreadEQFromValues(innerFreqEQ: noise.Types[option.id]!(vm.frequencies))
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
        try await Task.sleep(for: .milliseconds(500))
        #expect(vm.outFFTMag().contains { $0 > 0 })
    }
}

struct BreathingAndTypeTests {
    @Test func orbFollowsFourSevenEight() {
        #expect(abs(ContentView.breath(0) - 0.93) < 0.001)       // start of inhale
        #expect(abs(ContentView.breath(4) - 1.05) < 0.001)       // full after 4 s
        #expect(abs(ContentView.breath(10.9) - 1.05) < 0.001)    // held for 7 s
        #expect(ContentView.breath(15) < 1.05 && ContentView.breath(15) > 0.93)  // exhaling
        #expect(abs(ContentView.breath(19) - 0.93) < 0.001)      // cycle repeats
    }

    @Test func numeralsGetLighterLater() {
        func at(_ hour: Int) -> Date { Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now)! }
        #expect(Typography.lateWeight(at(12)) == .semibold)
        #expect(Typography.lateWeight(at(23)) == .light)
        #expect(Typography.lateWeight(at(2)) == .thin)
        #expect(Typography.timer(3725) == "1:02:05")
    }
}
