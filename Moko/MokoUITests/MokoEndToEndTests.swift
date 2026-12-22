import XCTest

/// Walks a fresh install from the splash to the main tabs, then visits the screens changed on 2026-12-20.
/// Every step saves a screenshot and the visible labels, so a person can check the run afterwards.
final class MokoEndToEndTests: XCTestCase {
    private let app = XCUIApplication()
    private var shot = 0

    override func setUp() {
        continueAfterFailure = true
    }

    func testFreshInstallEndToEnd() {
        app.launch()
        snap("splash")
        onboardToTabs()
        tourMainScreens()
    }

    // MARK: Onboarding

    private func onboardToTabs() {
        XCTAssertTrue(app.buttons["Let's go"].waitForExistence(timeout: 15), "Intro splash has Let's go")
        snap("intro")
        app.buttons["Let's go"].tap()

        var answeredYes = false
        for _ in 0..<60 {
            sleep(1)
            if app.buttons["Overview"].exists { break }
            snap("onboarding")

            let name = app.textFields["Your name"]
            if name.exists, (name.value as? String ?? "").isEmpty || (name.value as? String) == "Your name" {
                name.tap()
                name.typeText("Tess")
            }
            // Alternate answers so both strengths and growth areas get data.
            if app.buttons["That's me"].exists {
                app.buttons[answeredYes ? "That's not me" : "That's me"].tap()
                answeredYes.toggle()
                continue
            }
            // The persona step needs one pick in each group before Continue turns on.
            let preferNot = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Prefer not to say'"))
            if preferNot.count > 0, app.staticTexts["What fills your days right now?"].exists {
                for index in 0..<preferNot.count { preferNot.element(boundBy: index).tap() }
            }
            if tapFirst(["Skip for now", "Not now", "Continue", "Next", "Get started", "Let's start", "Start", "Done", "Allow", "OK"]) { continue }
            XCTFail("Stuck in onboarding: no known control on screen")
            break
        }
        XCTAssertTrue(app.buttons["Overview"].waitForExistence(timeout: 10), "Reached the main tabs after Skip for now")
        snap("overview")
    }

    // MARK: Main screens

    private func tourMainScreens() {
        // Scroll the Overview so the scroll effect is in a captured frame.
        app.swipeUp()
        snap("overview-scrolled")
        app.swipeDown()

        if tapFirst(["Insights"], kinds: [app.buttons, app.staticTexts]) {
            sleep(2); snap("insights-explainer")
            // First visit shows the radar explainer; close it before checking the screen.
            tapFirst(["Continue"]); sleep(1)
            snap("insights")
            app.swipeUp(); snap("insights-scrolled")
            app.swipeUp(); snap("insights-scrolled-2")
            goBack()
        }
        let progress = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Progress'")).firstMatch
        if progress.exists { progress.tap()
            sleep(2); snap("progress")
            goBack()
        }

        snap("after-progress")
        openTab("Relax")
        sleep(2); snap("relax")
        let box = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Box Breathing'")).firstMatch
        if box.exists { box.tap()
            sleep(2); snap("box-breathing")
            goBack()
        }
        app.swipeUp(); snap("relax-scrolled")
        app.swipeDown()
        let breathing = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Breathing'")).firstMatch
        if breathing.exists { breathing.tap()
            sleep(2); snap("breathing")
            goBack()
        }

        openTab("Overview")
        sleep(1)
        // The round avatar at the top left opens Profile.
        let avatar = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'profile' OR label == 'TE' OR label == 'T'")).firstMatch
        if avatar.exists { avatar.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.1)).tap() }
        sleep(2); snap("profile")
        for _ in 0..<4 { app.swipeUp(); snap("profile-scrolled") }
        if tapFirst(["View all achievements", "View all"], kinds: [app.buttons, app.staticTexts]) {
            sleep(2); snap("badges")
            for _ in 0..<6 { app.swipeUp(); snap("badges-scrolled") }
        }
    }

    // MARK: Helpers

    /// The tab bar shrinks to one button after scrolling; tapping it brings the tabs back.
    private func openTab(_ name: String) {
        if !app.buttons[name].exists { app.buttons["Overview"].tap(); sleep(1) }
        app.swipeDown(); sleep(1)
        XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 5), "\(name) tab is reachable")
        app.buttons[name].tap()
    }

    @discardableResult
    private func tapFirst(_ labels: [String], kinds: [XCUIElementQuery]? = nil) -> Bool {
        for label in labels {
            for query in kinds ?? [app.buttons] {
                let element = query[label]
                if element.exists, element.isHittable {
                    element.tap()
                    return true
                }
            }
        }
        return false
    }

    private func goBack() {
        if tapFirst(["Back", "Close", "Done", "Not now", "xmark", "Dismiss"]) { sleep(1); return }
        let close = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Close'")).firstMatch
        if close.exists, close.isHittable { close.tap(); sleep(1); return }
        let navBack = app.navigationBars.buttons.firstMatch
        if navBack.exists { navBack.tap() } else { app.swipeDown(velocity: .fast) }
        sleep(1)
    }

    /// Saves a screenshot and the labels on screen under a numbered name.
    private func snap(_ name: String) {
        shot += 1
        let id = String(format: "%03d-%@", shot, name)
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = id
        image.lifetime = .keepAlways
        add(image)
        let labels = (app.buttons.allElementsBoundByIndex.map { "B: \($0.label)" }
            + app.staticTexts.allElementsBoundByIndex.map { "T: \($0.label)" })
            .joined(separator: "\n")
        let text = XCTAttachment(string: labels)
        text.name = id + "-labels"
        text.lifetime = .keepAlways
        add(text)
    }
}
