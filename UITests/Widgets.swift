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
            for l in ["Open", "Allow While Using App", "Allow", "OK", "Don’t Allow"] where a.buttons[l].exists { a.buttons[l].tap(); sleep(1); break }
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
        if padRunning { pad.launch(); sleep(2) } else { pad.terminate() }
        other.terminate(); XCUIDevice.shared.press(.home); sleep(2)
        guard let e = find(tile) else { note("\(tag): TILE NOT FOUND"); tree("missing-\(tile)"); shot("missing-\(tile)"); return }
        trace(tag); e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        var padSeen = false, ok = false; let end = Date().addingTimeInterval(8)
        while Date() < end { if pad.state == .runningForeground { padSeen = true }; if other.state == .runningForeground { ok = true; break } }
        note("\(tag): opened=\(ok) widgetpadShown=\(padSeen)")
        if !ok { shot("fail-\(tag)") }
    }

    func testWidgets() throws {
        continueAfterFailure = true
        pad.launch(); sleep(3)
        add("a", pages: 2)
        let links = ["cal": "com.apple.mobilecal", "health": "com.apple.Health", "web": "com.apple.mobilesafari"]
        for m in ["intent", "system", "activity", "main", "env", "workspace", "raw", "app"] {
            tapTest("\(m)-cal", links["cal"]!); tapTest("\(m)-health", links["health"]!)
            if ["intent", "system", "activity", "main"].contains(m) { tapTest("\(m)-web", links["web"]!); tapTest("\(m)-cal", links["cal"]!, padRunning: true) }
        }
        add("picker", pages: 17)
    }
}
