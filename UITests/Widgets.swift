import XCTest

/// Adds real widgets to the simulator's Home Screen and photographs them.
final class WidgetTests: XCTestCase {
    let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/shots/\(n).png")) }
    func tree(_ n: String) { try? home.debugDescription.write(toFile: "/tmp/shots/\(n).txt", atomically: true, encoding: .utf8) }
    func tap(_ labels: [String], _ n: String) -> Bool {
        for l in labels { let b = home.buttons[l]; if b.waitForExistence(timeout: 4) { b.tap(); return true } }
        tree("missing-\(n)"); shot("missing-\(n)"); return false
    }

    func add(_ n: String, pages: Int) {
        XCUIDevice.shared.press(.home); sleep(2)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.74)).press(forDuration: 2.5); sleep(2)
        guard tap(["Edit"], "edit-\(n)"), tap(["Add Widget"], "add-\(n)") else { return }
        sleep(4)
        let search = home.searchFields.firstMatch
        if search.waitForExistence(timeout: 8) { search.tap(); sleep(1); if home.buttons["Continue"].exists { home.buttons["Continue"].tap() }; search.typeText("WidgetPad"); sleep(4) }
        shot("\(n)-1-search"); tree("\(n)-search")
        let found = home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'WidgetPad' AND NOT (label CONTAINS 'Runner')")).allElementsBoundByIndex.filter { $0.isHittable }
        found.last?.tap(); sleep(4)
        for _ in 0..<pages { home.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.55)).press(forDuration: 0.05, thenDragTo: home.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.55))); usleep(700_000) }
        sleep(4); shot("\(n)-2-gallery"); tree("\(n)-gallery")
        home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).allElementsBoundByIndex.last { $0.isHittable }?.tap(); sleep(3)
        XCUIDevice.shared.press(.home); sleep(15); shot("\(n)-3-home"); tree("\(n)-home")
    }

    func testWidgets() throws {
        continueAfterFailure = true
        XCUIApplication().launch(); sleep(3)
        add("a", pages: 2)
        let pad = XCUIApplication(), cal = XCUIApplication(bundleIdentifier: "com.apple.mobilecal"), maps = XCUIApplication(bundleIdentifier: "com.apple.Maps")
        var notes = ""
        func tapTest(_ n: String, _ y: Double, _ other: XCUIApplication) {
            pad.terminate(); other.terminate(); XCUIDevice.shared.press(.home); sleep(3)
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: y)).tap()
            let ok = other.wait(for: .runningForeground, timeout: 12)
            notes += "\(n): opened=\(ok) widgetpadRan=\(pad.state != .notRunning)\n"; shot("tap-\(n)")
        }
        tapTest("direct-area", 0.165, cal); tapTest("direct-rest", 0.43, maps)
        FileManager.default.createFile(atPath: "/tmp/WidgetPad/links-through-app", contents: Data())
        pad.launch(); sleep(8)
        tapTest("viaapp-area", 0.165, cal); tapTest("viaapp-rest", 0.43, maps)
        try notes.write(toFile: "/tmp/shots/taps.txt", atomically: true, encoding: .utf8)
        pad.launchArguments = ["-open", "Steps", "-autorun", "YES"]; pad.launch(); sleep(8); shot("health")
    }
}
