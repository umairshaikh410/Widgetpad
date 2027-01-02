import AppIntents
import SwiftUI

/// The ways a widget tap can open a link.
/// `direct` and `background` run inside WidgetPad's own process without showing it, `widget` runs inside the widget,
/// and `app` shows WidgetPad for a moment before passing the link on.
enum TapMethod: String, CaseIterable {
    case direct, background, widget, app
    var title: String {
        switch self { case .direct: "Direct"; case .background: "Direct 2"; case .widget: "Direct 3"; case .app: "Through WidgetPad" }
    }
}

private func opened(_ how: TapMethod, _ url: URL) { Trace.add("tap \(how.rawValue) \(url.scheme ?? ""): running in \(Bundle.main.bundleURL.pathExtension == "appex" ? "widget" : "app")") }

/// Hands the link to iOS, which opens the other app itself.
@available(iOS 18.0, *)
struct OpenLinkIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Link"
    static var openAppWhenRun = false
    static var isDiscoverable = false
    @Parameter(title: "URL") var url: URL
    init() {}
    init(url: URL) { self.url = url }
    func perform() async throws -> some IntentResult & OpensIntent { opened(.widget, url); return .result(opensIntent: OpenURLIntent(url)) }
}
/// The same, but iOS runs it in WidgetPad's own process, in the background.
@available(iOS 18.0, *)
struct OpenLinkActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Open Link in Background"
    static var isDiscoverable = false
    @Parameter(title: "URL") var url: URL
    init() {}
    init(url: URL) { self.url = url }
    func perform() async throws -> some IntentResult & OpensIntent { opened(.background, url); return .result(opensIntent: OpenURLIntent(url)) }
}
#if IOS27SDK
@available(iOS 27.0, *)
struct OpenLinkMainIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Link from App"
    static var isDiscoverable = false
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    @Parameter(title: "URL") var url: URL
    init() {}
    init(url: URL) { self.url = url }
    func perform() async throws -> some IntentResult & OpensIntent { opened(.direct, url); return .result(opensIntent: OpenURLIntent(url)) }
}
#endif
enum Links {
    private static var file: URL { Store.root.appendingPathComponent("tap-method") }
    static var method: TapMethod {
        get { (try? String(contentsOf: file, encoding: .utf8)).flatMap { TapMethod(rawValue: $0) } ?? .direct }
        set { _ = Store.dir("Logs"); try? newValue.rawValue.write(to: file, atomically: true, encoding: .utf8) }
    }
    static func wrap(_ u: URL) -> URL {
        var c = URLComponents(); c.scheme = "widgetpad"; c.host = "open"; c.queryItems = [URLQueryItem(name: "url", value: u.absoluteString)]
        return c.url ?? u
    }
    static func unwrap(_ u: URL) -> URL? {
        guard u.scheme == "widgetpad" else { return u }
        return URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "url" }?.value.flatMap { URL(string: $0) }
    }
}

private struct MethodKey: EnvironmentKey { static let defaultValue = TapMethod.app }
extension EnvironmentValues { var tapMethod: TapMethod { get { self[MethodKey.self] } set { self[MethodKey.self] = newValue } } }

/// What the person chose for each app slot in Edit Widget. The values are `SystemShortcut`, which only exists on iOS 27.
struct AppSlots { var chosen: [Int: Any] = [:] }
private struct SlotsKey: EnvironmentKey { static let defaultValue = AppSlots() }
extension EnvironmentValues { var appSlots: AppSlots { get { self[SlotsKey.self] } set { self[SlotsKey.self] = newValue } } }

/// An area that opens the app or shortcut in a slot, or its link when the slot is empty.
struct SlotArea<Content: View>: View {
    let slot: Int
    let url: URL?
    var forced: TapMethod?
    @Environment(\.appSlots) private var slots
    @ViewBuilder var content: Content
    var body: some View {
        #if IOS27SDK
        if #available(iOS 27.0, *), let s = slots.chosen[slot] as? SystemShortcut {
            Button(intent: RunSystemShortcutIntent(shortcut: s)) { content.contentShape(Rectangle()) }.buttonStyle(.plain)
        } else { fallback }
        #else
        fallback
        #endif
    }
    @ViewBuilder private var fallback: some View { if let url { TapArea(url: url, forced: forced) { content } } else { content } }
}

struct TapArea<Content: View>: View {
    let url: URL
    var forced: TapMethod?
    @Environment(\.tapMethod) private var chosen
    @ViewBuilder var content: Content
    /// iOS ignores Settings links that come straight from a widget, so those always pass through WidgetPad.
    private var how: TapMethod { forced ?? (["app-prefs", "prefs"].contains(url.scheme?.lowercased() ?? "") ? .app : chosen) }
    private var label: some View { content.contentShape(Rectangle()) }
    var body: some View {
        if #available(iOS 18.0, *) {
            switch how {
            case .direct:
                #if IOS27SDK
                if #available(iOS 27.0, *) { Button(intent: OpenLinkMainIntent(url: url)) { label }.buttonStyle(.plain) } else { background }
                #else
                background
                #endif
            case .background: background
            case .widget: Button(intent: OpenLinkIntent(url: url)) { label }.buttonStyle(.plain)
            case .app: link
            }
        } else { link }
    }
    @available(iOS 18.0, *) private var background: some View { Button(intent: OpenLinkActivityIntent(url: url)) { label }.buttonStyle(.plain) }
    private var link: some View { Link(destination: Links.wrap(url)) { content } }
}
