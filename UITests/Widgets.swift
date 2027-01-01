import XCTest

/// Adds real widgets to the simulator's Home Screen, taps them and records which app comes up.
final class WidgetTests: XCTestCase {
    let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let pad = XCUIApplication()
    var notes = ""
    func note(_ s: String) { notes += s + "\n"; try? notes.write(toFile: "/tmp/shots/taps.txt", atomically: true, encoding: .utf8) }
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/shots/\(n).png")) }
    func tree(_ n: String) { try? home.debugDescription.write(toFile: "/tmp/shots/\(n).txt", atomically: true, encoding: .utf8) }
    func trace(_ s: String) { if let h = FileHandle(forWritingAtPath: "/tmp/WidgetPad/Logs/_widget-process.txt") { h.seekToEndOfFile(); h.write(Data("=== \(s)\n".utf8)); try? h.close() } }
    func tap(_ labels: [String], _ n: String) -> Bool {
        for l in labels { let b = home.buttons[l]; if b.waitForExistence(timeout: 4) { b.tap(); return true } }
        tree("missing-\(n)"); shot("missing-\(n)"); return false
    }
    func clearAlerts() {
        for _ in 0..<3 {
            let a = home.alerts.firstMatch; guard a.exists else { return }
            note("  alert: \(a.label)")
            for l in ["Open", "Continue", "Allow While Using App", "Allow", "OK", "Don’t Allow"] where a.buttons[l].firstMatch.exists { a.buttons[l].firstMatch.tap(); sleep(1); break }
        }
    }

    func add(_ n: String, pages: Int) {
        XCUIDevice.shared.press(.home); sleep(2); clearAlerts()
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.74)).press(forDuration: 2.5); sleep(2)
        guard tap(["Edit"], "edit-\(n)"), tap(["Add Widget"], "add-\(n)") else { return }
        sleep(4)
        let search = home.searchFields.firstMatch
        if search.waitForExistence(timeout: 8) { search.tap(); sleep(1); if home.buttons["Continue"].exists { home.buttons["Continue"].tap() }; search.typeText("WidgetPad"); sleep(4) }
        let found = home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'WidgetPad' AND NOT (label CONTAINS 'Runner')")).allElementsBoundByIndex.filter { $0.isHittable }
        found.last?.tap(); sleep(4)
        for _ in 0..<pages { home.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.55)).press(forDuration: 0.05, thenDragTo: home.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.55))); usleep(700_000) }
        sleep(3); shot("\(n)-2-gallery")
        home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).allElementsBoundByIndex.last { $0.isHittable }?.tap(); sleep(3)
        XCUIDevice.shared.press(.home); sleep(15); shot("\(n)-3-home"); tree("\(n)-home")
    }

    /// Finds a widget tile on whichever Home Screen page holds it.
    func find(_ tile: String) -> XCUIElement? {
        clearAlerts()
        for turn in 0..<4 {
            let e = home.descendants(matching: .any).matching(NSPredicate(format: "label == %@", tile)).allElementsBoundByIndex.first { $0.isHittable }
            if let e { return e }
            if turn == 0 { XCUIDevice.shared.press(.home); sleep(2) } else { home.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.78)).press(forDuration: 0.05, thenDragTo: home.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.78))); sleep(2) }
        }
        return nil
    }

    func tapTest(_ tile: String, _ expect: String, padRunning: Bool = false) {
        let other = XCUIApplication(bundleIdentifier: expect), tag = tile + (padRunning ? " (app open behind)" : "")
        trace("setting up \(tag)")
        if padRunning { pad.launch(); sleep(4) } else { pad.terminate() }
        other.terminate(); XCUIDevice.shared.press(.home); sleep(3)
        guard let e = find(tile) else { note("\(tag): TILE NOT FOUND"); tree("missing-\(tag)"); shot("missing-\(tag)"); return }
        trace(tag); let start = Date(); e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        var padSeen = false, ok = false
        while Date().timeIntervalSince(start) < 25 { if pad.state == .runningForeground { padSeen = true }; if XCUIApplication(bundleIdentifier: expect).state == .runningForeground { ok = true; break } }
        let secs = Int(Date().timeIntervalSince(start)); if ok { sleep(3) }
        trace("end \(tag)")
        note("\(tag): opened=\(ok) widgetpadShown=\(padSeen) after \(secs)s"); shot((ok ? "ok-" : "fail-") + tag)
    }
    func ready(_ tile: String) { for _ in 0..<12 { if find(tile) != nil { return }; sleep(5) }; note("\(tile) never appeared") }

    func allowHealth(_ wait: Double) -> Bool {
        let any = pad.descendants(matching: .any)
        let all = any.matching(NSPredicate(format: "label BEGINSWITH 'Select All' OR label == 'Turn On All'")).firstMatch
        guard all.waitForExistence(timeout: wait) else { return false }
        all.tap(); sleep(4); shot("s-1-permission"); try? pad.debugDescription.write(toFile: "/tmp/shots/health-tree.txt", atomically: true, encoding: .utf8)
        for _ in 0..<3 {
            let b = pad.buttons.matching(NSPredicate(format: "label IN {'Allow', 'Done', 'Continue', 'Share', 'Next', 'Allow Access'}")).allElementsBoundByIndex.last { $0.isHittable }
            let wide = pad.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.width > 200 && !$0.label.hasPrefix("Select") && !$0.label.hasPrefix("Deselect") && !$0.label.hasPrefix("Don") }.max { $0.frame.minY < $1.frame.minY }
            guard let t = b ?? wide else { break }
            note("  health button: \(t.label)"); t.tap(); sleep(4)
            if !pad.staticTexts["Health Access"].exists { break }
        }
        return true
    }

    func testWidgets() throws {
        continueAfterFailure = true
        let mode = ProcessInfo.processInfo.environment["MODE"] ?? "apps"
        pad.launch(); sleep(5)
        if mode == "steps" {
            pad.terminate(); pad.launchArguments = ["-seedsteps", "YES"]; pad.launch()
            if !allowHealth(90) { note("no Health sheet"); shot("s-1-nosheet"); pad.terminate(); pad.launch(); note("second try: \(allowHealth(90))") }
            sleep(6)
            pad.terminate(); pad.launchArguments = ["-open", "Steps", "-autorun", "YES"]; pad.launch()
            if allowHealth(20) { note("asked again in the script") }
            sleep(12); shot("s-2-preview")
            pad.terminate(); pad.launchArguments = ["-open", "Step File", "-autorun", "YES"]; pad.launch(); sleep(15); shot("s-2b-stepfile")
            pad.terminate(); pad.launchArguments = []; pad.launch(); sleep(4)
            pad.buttons["Settings and Help"].firstMatch.tap(); sleep(3); shot("s-3-settings")
            pad.buttons["Add Tap Test Script"].firstMatch.tap(); sleep(1); pad.terminate()
            pad.launchArguments = ["-open", "Tap Test", "-autorun", "YES"]; pad.launch(); sleep(15); shot("s-4-taptest")
            pad.terminate(); pad.launchArguments = []; pad.launch(); sleep(4)
            add("steps", pages: 0); sleep(45); shot("s-5-widget")
            return
        }
        if mode == "picker" { add("picker", pages: 17); for i in 1...4 { sleep(30); shot("picker-4-after\(i * 30)s") }; tree("picker-later"); return }
        add("a", pages: 2)
        if mode == "settings" {
            ready("direct 1")
            for t in ["direct 1", "direct 2", "background 1", "widget 1", "app 1", "app 2"] { tapTest(t, "com.apple.Preferences") }
            return
        }
        if mode == "compare" {
            ready("direct-cal")
            for m in ["widget", "direct", "background", "app"] { tapTest("\(m)-cal", "com.apple.mobilecal"); tapTest("\(m)-health", "com.apple.Health") }
            for m in ["direct", "background", "widget"] { tapTest("\(m)-cal", "com.apple.mobilecal", padRunning: true) }
        } else {
            ready("open Calendar")
            for (n, id) in [("Maps", "com.apple.Maps"), ("Photos", "com.apple.mobileslideshow"), ("Files", "com.apple.DocumentsApp"), ("Settings", "com.apple.Preferences"), ("Shortcuts", "com.apple.shortcuts"), ("Fitness", "com.apple.Fitness"), ("Messages", "com.apple.MobileSMS"), ("News", "com.apple.news"), ("background", "com.apple.mobilesafari"), ("Calendar", "com.apple.mobilecal")] { tapTest("open \(n)", id) }
        }
    }
}
