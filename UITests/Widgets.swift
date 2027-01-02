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
        clearAlerts(); XCUIDevice.shared.press(.home); sleep(3); clearAlerts(); XCUIDevice.shared.press(.home); sleep(2)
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

    func seeded() -> Bool { (try? String(contentsOfFile: "/tmp/WidgetPad/Logs/_widget-process.txt", encoding: .utf8))?.contains("seed: saved") ?? false }
    func at(_ x: Double, _ y: Double) -> XCUICoordinate { home.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    /// Works by position, because element lookups time out on the Health permission sheet.
    func allowHealth() {
        for n in 1...5 where !seeded() {
            pad.terminate(); pad.launchArguments = ["-seedsteps", "YES"]; pad.launch(); sleep(10); clearAlerts(); sleep(15); clearAlerts(); shot("h\(n)-1")
            if pad.staticTexts["Health Access"].waitForExistence(timeout: 30) { at(0.28, 0.491).tap() } else { note("no sheet yet"); continue }; sleep(3); shot("h\(n)-2")
            for _ in 0..<4 { at(0.06, 0.85).press(forDuration: 0.05, thenDragTo: at(0.06, 0.15)); sleep(1) }
            sleep(2); shot("h\(n)-3")
            let go = pad.buttons["Continue"].firstMatch
            if go.waitForExistence(timeout: 12) { go.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
            sleep(5); at(0.5, 0.69).tap(); sleep(3); shot("h\(n)-3b"); at(0.5, 0.855).tap()
            sleep(8); shot("h\(n)-4"); note("health try \(n): saved=\(seeded())")
        }
    }

    func visible(_ p: String) -> XCUIElement? { home.descendants(matching: .any).matching(NSPredicate(format: p)).allElementsBoundByIndex.first { $0.isHittable } }
    /// The button on the same line as a label in the Edit Widget sheet.
    func row(_ label: String) -> XCUIElement? {
        guard let t = home.staticTexts.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.first(where: { $0.isHittable }) else { return nil }
        let y = t.frame.midY
        return home.buttons.allElementsBoundByIndex.first { $0.isHittable && abs($0.frame.midY - y) < 14 && $0.frame.minX > t.frame.minX }
    }
    func choose(_ name: String, _ want: String, _ n: Int) {
        guard let b = row(name) else { note("no row \(name)"); shot("c\(n)-norow"); tree("c\(n)-norow"); return }
        b.tap(); sleep(12); shot("c\(n)-1-list"); tree("c\(n)-list")
        if name != "Script" {
            guard let o = visible("label BEGINSWITH 'Open App'") else { note("no Open App tile"); return }
            o.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(12); shot("c\(n)-2-apps"); tree("c\(n)-apps")
            if let f = home.searchFields.allElementsBoundByIndex.last(where: { $0.isHittable }) { f.tap(); sleep(2); f.typeText(want); sleep(8); shot("c\(n)-3-search"); tree("c\(n)-search") }
        }
        if name == "Script" {
            let hit = visible("label == '\(want)'"); note("Script: found \(want) = \(hit != nil)"); hit?.tap()
        } else { at(0.3, 0.187).tap() }
        sleep(10); shot("c\(n)-4-after"); tree("c\(n)-after")
        for l in ["Done", "Add", "Choose"] where name != "Script" && row("App 1") == nil { if let d = visible("label == '\(l)'") { note("  tapped \(l)"); d.tap(); sleep(6); shot("c\(n)-5-done") } }
    }

    func testWidgets() throws {
        continueAfterFailure = true
        let mode = ProcessInfo.processInfo.environment["MODE"] ?? "apps"
        pad.launch(); sleep(5)
        if mode == "steps" {
            allowHealth()
            pad.terminate(); pad.launchArguments = ["-open", "Steps", "-autorun", "YES"]; pad.launch()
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
        if mode == "weather" {
            add("weather", pages: 27); sleep(20); clearAlerts(); shot("w-1")
            func big() -> XCUIElement? { home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'WidgetPad' AND NOT (label CONTAINS 'Runner')")).allElementsBoundByIndex.first { $0.isHittable && $0.frame.height > 300 } }
            var w = big(); for _ in 0..<3 where w == nil { at(0.9, 0.78).press(forDuration: 0.05, thenDragTo: at(0.1, 0.78)); sleep(3); w = big() }
            guard let w else { note("widget not found"); shot("w-none"); tree("w-none"); return }
            w.press(forDuration: 1.6); sleep(3); home.buttons["Edit Widget"].firstMatch.tap(); sleep(30)
            choose("Script", "Weather Cal Apps", 1); choose("App 3", "Settings", 2); shot("w-2-filled")
            XCUIDevice.shared.press(.home); sleep(45); shot("w-3-home"); tree("w-home")
            for (i, n) in [(2, "Settings slot"), (5, "Photos link"), (2, "Settings slot again")] {
                pad.terminate(); XCUIDevice.shared.press(.home); sleep(4); clearAlerts()
                guard let b = big() else { note("\(n): widget not on screen"); shot("w-lost-\(i)"); continue }
                let f = b.frame, k = 350.0 / 364.0, side = (f.width - 350) / 2, wid = 364 * k - 56 * k
                let x = side + 28 * k + 16 * k + Double(i) * (wid - 32 * k) / 7
                note("\(n): widget \(f)"); trace(n)
                b.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: 364 * 0 + Double(w.frame.height) - 44 * k)).tap()
                for j in 0..<6 { usleep(700_000); shot("w-4-\(n)-\(j)") }; sleep(12); shot("w-5-\(n)-end"); trace("end \(n)")
            }
            return
        }
        if mode == "slots" {
            add("slots", pages: 21); sleep(40); shot("slots-4")
            guard let w = visible("label CONTAINS 'WidgetPad' AND NOT (label CONTAINS 'Runner')") else { note("widget not found"); return }
            w.press(forDuration: 1.6); sleep(3); home.buttons["Edit Widget"].firstMatch.tap(); sleep(30); shot("slots-5-edit"); tree("slots-edit")
            choose("Script", "Slot Test", 1); choose("App 1", "Settings", 2); choose("App 2", "Reminders", 3)
            shot("slots-6-filled"); XCUIDevice.shared.press(.home); sleep(30); shot("slots-7-home"); tree("slots-home")
            tapTest("slot one", "com.apple.Preferences"); tapTest("slot two", "com.apple.reminders"); tapTest("link cal", "com.apple.mobilecal")
            return
        }
        if mode.hasPrefix("picker") {
            add("picker", pages: 17); sleep(60); shot("picker-4-later"); tree("picker-later")
            let w = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'WidgetPad' AND NOT (label CONTAINS 'Runner')")).allElementsBoundByIndex.first { $0.isHittable && $0.frame.height > 120 }
            guard let w else { note("widget not found"); return }
            w.press(forDuration: 1.6); sleep(3); shot("picker-5-menu"); tree("picker-menu")
            let e = home.buttons["Edit Widget"].firstMatch
            note("Edit Widget offered: \(e.exists)")
            if e.exists { e.tap(); sleep(15); shot("picker-6-edit"); tree("picker-edit") }
            let c = home.descendants(matching: .any).matching(NSPredicate(format: "label == 'Choose'")).firstMatch
            note("Choose row: \(c.exists)")
            if c.exists { c.tap(); sleep(12); shot("picker-7-list"); tree("picker-list") }
            return
        }
        add("a", pages: 2)
        if mode == "settings" {
            ready("direct 1")
            for t in ["app 1", "direct 1", "app 2", "direct 2"] { tapTest(t, "com.apple.Preferences") }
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
