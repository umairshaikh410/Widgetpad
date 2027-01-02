import AppIntents
import SwiftUI
import WidgetKit
@available(iOS 27.0, *) struct A: WidgetConfigurationIntent { static var title: LocalizedStringResource = "A"; @Parameter(title: "Slot 1") var one: SystemShortcut?; @Parameter(title: "Slot 2") var two: SystemShortcut? }
@available(iOS 27.0, *) struct V: View { let s: SystemShortcut; var body: some View { Button(intent: RunSystemShortcutIntent(shortcut: s)) { Text("x") } } }
