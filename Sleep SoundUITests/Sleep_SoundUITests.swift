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

    func testAdjustSheetControls() {
        app.buttons["Adjust"].tap()
        let gain = app.sliders["Gain"]
        XCTAssertTrue(gain.waitForExistence(timeout: 3))
        for name in ["White", "Pink", "Brown", "Green", "Blue", "Violet"] {
            let chip = app.buttons[name]
            if !chip.isHittable { app.scrollViews.firstMatch.swipeLeft() }
            chip.tap()
            XCTAssertTrue(chip.isSelected, "\(name) not selected")
        }
        for hz in ["125", "250", "500", "1,000", "2,000", "4,000", "8,000", "16,000"] {
            XCTAssertTrue(app.sliders["\(hz) hertz"].exists, "missing \(hz) Hz slider")
        }
        gain.adjust(toNormalizedSliderPosition: 0.2)
        app.sliders["1,000 hertz"].adjust(toNormalizedSliderPosition: 0.5)
        dismissSheet()
        XCTAssertTrue(app.buttons["Adjust"].waitForExistence(timeout: 3))
    }

    func testSettingsSurviveRelaunch() {
        app.buttons["Rain 2"].tap()
        chooseTimer("45 minutes")
        app.buttons["Adjust"].tap()
        XCTAssertTrue(app.buttons["Brown"].waitForExistence(timeout: 3))
        app.buttons["Brown"].tap()
        dismissSheet()

        app.terminate()
        app.launchArguments = []
        app.launch()

        XCTAssertTrue(app.buttons["Rain 2"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Rain 2"].isSelected)
        XCTAssertEqual(timer.value as? String, "0:45:00 left")
        app.buttons["Adjust"].tap()
        XCTAssertTrue(app.buttons["Brown"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Brown"].isSelected)
    }
}
