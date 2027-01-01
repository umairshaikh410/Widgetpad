import XCTest

/// Adds real widgets to the simulator's Home Screen and photographs them.
final class WidgetTests: XCTestCase {
    let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/shots/\(n).png")) }
    func tree(_ n: String) { try? home.debugDescription.write(toFile: "/tmp/shots/\(n).txt", atomically: true, encoding: .utf8) }

    func testWidgets() throws {
        let app = XCUIApplication(); app.launch(); sleep(3); shot("1-list")
        XCUIDevice.shared.press(.home); sleep(2); home.swipeLeft(); sleep(1)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.5); sleep(2)
        let edit = home.buttons["Edit"]
        if edit.waitForExistence(timeout: 5) { edit.tap() } else { tree("t1"); shot("x1") }
        let add = home.buttons["Add Widget"]
        if add.waitForExistence(timeout: 5) { add.tap() } else { tree("t2"); shot("x2") }
        sleep(4)
        let search = home.searchFields.firstMatch
        if search.waitForExistence(timeout: 8) { search.tap(); search.typeText("WidgetPad"); sleep(4) } else { tree("t3") }
        shot("2-search"); tree("t4")
        let cell = home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'WidgetPad' AND elementType != 1")).allElementsBoundByIndex.last { $0.isHittable }
        cell?.tap(); sleep(4); shot("3-gallery")
        home.swipeLeft(); sleep(1); home.swipeLeft(); sleep(3); shot("4-gallery-large"); tree("t5")
        let put = home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).allElementsBoundByIndex.last { $0.isHittable }
        put?.tap(); sleep(3)
        XCUIDevice.shared.press(.home); sleep(20); shot("5-home"); tree("t6")
    }
}
