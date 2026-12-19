//
//  Sleep_SoundUITests.swift
//  Sleep SoundUITests
//
//  Created by Max Buchholz on 4/13/24.
//

import XCTest

final class Sleep_SoundUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTestReset"]
        app.launch()
    }

    override func tearDownWithError() throws {
        if app.buttons["Pause"].exists { app.buttons["Pause"].tap() }
    }

    private var timer: XCUIElement { app.buttons["Sleep timer"] }

    private func chooseTimer(_ name: String) {
        timer.tap()
        let option = app.buttons[name]
        XCTAssertTrue(option.waitForExistence(timeout: 3), "missing timer option \(name)")
        option.tap()
        XCTAssertTrue(timer.waitForExistence(timeout: 3))  // the sheet closes after a preset
    }

    private func dismissSheet() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    }

    func testDefaultsOnFirstLaunch() {
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Noise"].isSelected)
        XCTAssertEqual(timer.value as? String, "Off")
    }

    func testEverySoundCardSelects() {
        for name in ["Rain", "Rain 2", "Trees", "Noise"] {
            app.buttons[name].tap()
            XCTAssertTrue(app.buttons[name].isSelected, "\(name) not selected")
            for other in ["Noise", "Rain", "Rain 2", "Trees"] where other != name {
                XCTAssertFalse(app.buttons[other].isSelected, "\(other) still selected")
            }
        }
    }

    func testPlayPauseAndSwitchSoundsWhilePlaying() {
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 2))
        for name in ["Rain", "Rain 2", "Trees", "Noise"] {
            app.buttons[name].tap()
            XCTAssertTrue(app.buttons["Pause"].exists, "stopped after switching to \(name)")
        }
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 2))
    }

    func testEveryTimerPreset() {
        let presets: [(String, String)] = [
            ("1 minute", "0:01:00 left"), ("5 minutes", "0:05:00 left"), ("10 minutes", "0:10:00 left"),
            ("15 minutes", "0:15:00 left"), ("30 minutes", "0:30:00 left"), ("45 minutes", "0:45:00 left"),
            ("1 hour", "1:00:00 left"), ("90 minutes", "1:30:00 left"), ("2 hours", "2:00:00 left"),
            ("3 hours", "3:00:00 left"), ("4 hours", "4:00:00 left"), ("5 hours", "5:00:00 left"),
            ("Off", "Off"),
        ]
        for (name, expected) in presets {
            chooseTimer(name)
            XCTAssertEqual(timer.value as? String, expected, "after choosing \(name)")
        }
    }

    func testTimerCountsDownWhilePlaying() {
        chooseTimer("5 minutes")
        app.buttons["Play"].tap()
        sleep(3)
        let value = timer.value as? String ?? ""
        XCTAssertTrue(["0:04:57 left", "0:04:58 left", "0:04:56 left"].contains(value), "got \(value)")
        app.buttons["Pause"].tap()
        let paused = timer.value as? String
        sleep(2)
        XCTAssertEqual(timer.value as? String, paused, "kept counting while paused")
    }

    private func openTone() {
        XCTAssertTrue(app.buttons["Tone"].waitForExistence(timeout: 5))
        app.buttons["Tone"].tap()
        XCTAssertTrue(app.sliders["Volume"].waitForExistence(timeout: 8))
    }

    // Drags the knob by a part of the slider's width, wherever the finger lands.
    private func drag(_ slider: String, by part: CGFloat) {
        let from = app.sliders[slider].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        hold(from, movedBy: CGVector(dx: app.sliders[slider].frame.width * part, dy: 0))
    }

    // Stops before letting go, so it isn't a flick.
    private func hold(_ from: XCUICoordinate, movedBy offset: CGVector) {
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(offset), withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    private var noise: String { app.sliders["Noise color"].value as? String ?? "" }

    func testToneSheetControls() {
        openTone()
        for (name, part) in [("White", 0.6), ("Pink", -0.45), ("Brown", -0.6)] {
            drag("Noise color", by: part)
            XCTAssertEqual(noise, name)
        }
        let volume = app.sliders["Volume"].value as? String
        app.sliders["Volume"].coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        XCTAssertEqual(app.sliders["Volume"].value as? String, volume, "a stray tap changed the volume")
        drag("Volume", by: -0.45)
        XCTAssertNotEqual(app.sliders["Volume"].value as? String, volume)
        XCTAssertTrue(app.sliders["Warm to bright"].exists)
        XCTAssertTrue(app.sliders["Close to distant"].exists)

        app.swipeUp()  // to the large detent
        let fineTune = app.buttons["Fine-tune EQ"]
        XCTAssertTrue(fineTune.waitForExistence(timeout: 3))
        fineTune.tap()
        for hz in ["125", "250", "500", "1,000", "2,000", "4,000", "8,000", "16,000"] {
            XCTAssertTrue(app.sliders["\(hz) hertz"].waitForExistence(timeout: 3), "missing \(hz) Hz slider")
        }
        let band = app.sliders["500 hertz"], other = app.sliders["4,000 hertz"]
        let before = band.value as? String, untouched = other.value as? String
        hold(band.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), movedBy: CGVector(dx: 0, dy: 40))
        XCTAssertNotEqual(band.value as? String, before, "dragging the curve didn't move its band")
        XCTAssertEqual(other.value as? String, untouched)
        XCTAssertTrue(app.sliders["Boost"].exists)
        app.swipeUp()
        for name in ["Green", "Blue", "Violet"] {
            app.buttons[name].tap()
            XCTAssertTrue(app.buttons[name].isSelected, "\(name) not selected")
            XCTAssertEqual(noise, name)
        }
    }

    func testControlsFadeWhenIdleAndAnyTouchBringsThemBack() {
        app.buttons["Play"].tap()
        let wake = app.buttons["Show controls"]
        XCTAssertTrue(wake.waitForExistence(timeout: 30))
        // XCUITest still lists elements hidden from VoiceOver, so check that it can't be touched.
        XCTAssertFalse(app.buttons["Tone"].isHittable)
        // Touch the orb itself: it must wake the screen, not pause the sound.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)).tap()
        XCTAssertTrue(wake.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Pause"].exists, "waking the screen paused the sound")
        let touchable = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: app.buttons["Tone"])
        wait(for: [touchable], timeout: 5)   // the controls fade back in
        openTone()
        dismissSheet()
    }

    func testTimerEndsInTheDarkAndATouchBringsTheAppBack() {
        chooseTimer("1 minute")
        app.buttons["Play"].tap()
        sleep(64)
        app.buttons["Show controls"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5), "still playing after the timer ended")
        XCTAssertEqual(timer.value as? String, "0:01:00 left")
    }

    func testDialAndMixer() {
        timer.tap()
        let dial = app.otherElements["Sleep timer dial"]
        XCTAssertTrue(dial.waitForExistence(timeout: 3))
        // Drag from the top of the dial a fifth of the way round: 60 of 300 minutes.
        let r = 0.44, a = 72.0 * .pi / 180
        dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5 - r))
            .press(forDuration: 0.1, thenDragTo: dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + r * sin(a), dy: 0.5 - r * cos(a))))
        XCTAssertEqual(dial.value as? String, "1 hour")
        app.buttons["Off"].tap()
        XCTAssertEqual(timer.value as? String, "Off")

        // Pull Trees halfway toward the orb: it joins the mix while Noise keeps playing.
        let trees = app.buttons["Trees"]
        XCTAssertEqual(trees.value as? String, "Off")
        let orb = app.buttons["Play"]
        let from = trees.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        let dx = (orb.frame.midX - trees.frame.midX) * 0.4, dy = (orb.frame.midY - trees.frame.midY) * 0.4
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: dx, dy: dy)))
        XCTAssertNotEqual(trees.value as? String, "Off")
        XCTAssertTrue(trees.isSelected)
        XCTAssertTrue(app.buttons["Noise"].isSelected)
    }

    // The bubble used to outrun the finger: halfway along its line must be about half volume.
    func testBubbleTracksTheFingerAndAFlickMutes() {
        let trees = app.buttons["Trees"], orb = app.buttons["Play"].frame
        XCTAssertTrue(trees.waitForExistence(timeout: 5))
        func distance(_ frame: CGRect) -> CGFloat { hypot(frame.midX - orb.midX, frame.midY - orb.midY) }
        // Noise starts at full, as close as a bubble gets, and Trees at zero, as far out as it goes.
        let half = (1 - distance(app.buttons["Noise"].frame) / distance(trees.frame)) / 2
        let inward = CGVector(dx: (orb.midX - trees.frame.midX) * half, dy: (orb.midY - trees.frame.midY) * half)
        hold(trees.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)), movedBy: inward)
        let percent = Int((trees.value as? String ?? "").replacingOccurrences(of: " percent", with: "")) ?? 0
        XCTAssertTrue((35...65).contains(percent), "half the way gave \(percent) percent")

        let from = trees.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -inward.dx / 2, dy: -inward.dy / 2)), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertEqual(trees.value as? String, "Off")
    }

    func testSettingsSurviveRelaunch() {
        app.buttons["Rain 2"].tap()
        chooseTimer("45 minutes")
        openTone()
        drag("Noise color", by: -0.6)
        XCTAssertEqual(noise, "Brown")
        drag("Volume", by: -0.45)
        let volume = app.sliders["Volume"].value as? String
        XCTAssertNotEqual(volume, "1")
        dismissSheet()

        app.terminate()
        app.launchArguments = []
        app.launch()

        XCTAssertTrue(app.buttons["Rain 2"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Rain 2"].isSelected)
        XCTAssertEqual(timer.value as? String, "0:45:00 left")
        openTone()
        XCTAssertEqual(noise, "Brown")
        XCTAssertEqual(app.sliders["Volume"].value as? String, volume)
    }
}
