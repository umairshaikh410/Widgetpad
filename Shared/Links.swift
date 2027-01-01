import AppIntents
import SwiftUI

/// The ways a widget tap can open a link.
enum TapMethod: String, CaseIterable {
    case intent, system, activity, main, env, workspace, raw, app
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
    func perform() async throws -> some IntentResult & OpensIntent { opened(.intent, url); return .result(opensIntent: OpenURLIntent(url)) }
}
/// The same, but iOS runs it in WidgetPad's own process, in the background.
@available(iOS 18.0, *)
struct OpenLinkActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Open Link in Background"
    static var isDiscoverable = false
    @Parameter(title: "URL") var url: URL
    init() {}
    init(url: URL) { self.url = url }
    func perform() async throws -> some IntentResult & OpensIntent { opened(.activity, url); return .result(opensIntent: OpenURLIntent(url)) }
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
    func perform() async throws -> some IntentResult & OpensIntent { opened(.main, url); return .result(opensIntent: OpenURLIntent(url)) }
}
#endif
@available(iOS 18.0, *)
struct OpenLinkEnvIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Link with Environment"
    static var isDiscoverable = false
    @Parameter(title: "URL") var url: URL
    init() {}
    init(url: URL) { self.url = url }
    @MainActor func perform() async throws -> some IntentResult { opened(.env, url); EnvironmentValues().openURL(url); return .result() }
}
@available(iOS 18.0, *)
struct OpenLinkWorkspaceIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Link with Workspace"
    static var isDiscoverable = false
    @Parameter(title: "URL") var url: URL
    init() {}
    init(url: URL) { self.url = url }
    func perform() async throws -> some IntentResult {
        opened(.workspace, url)
        if let c = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type, let w = c.perform(NSSelectorFromString("defaultWorkspace"))?.takeUnretainedValue() as? NSObject {
            let s = NSSelectorFromString("openURL:")
            if let m = w.method(for: s), w.responds(to: s) {
                typealias F = @convention(c) (NSObject, Selector, NSURL) -> Bool
                Trace.add("workspace result \(unsafeBitCast(m, to: F.self)(w, s, url as NSURL))")
            }
        }
        return .result()
    }
}

enum Links {
    private static var file: URL { Store.root.appendingPathComponent("tap-method") }
    static var method: TapMethod {
        get { (try? String(contentsOf: file, encoding: .utf8)).flatMap { TapMethod(rawValue: $0) } ?? .intent }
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

struct TapArea<Content: View>: View {
    let url: URL
    var forced: TapMethod?
    @Environment(\.tapMethod) private var chosen
    @ViewBuilder var content: Content
    private var label: some View { content.contentShape(Rectangle()) }
    var body: some View {
        if #available(iOS 18.0, *) {
            switch forced ?? chosen {
            case .intent: Button(intent: OpenLinkIntent(url: url)) { label }.buttonStyle(.plain)
            case .system: Button(intent: OpenURLIntent(url)) { label }.buttonStyle(.plain)
            case .activity: Button(intent: OpenLinkActivityIntent(url: url)) { label }.buttonStyle(.plain)
            case .main:
                #if IOS27SDK
                if #available(iOS 27.0, *) { Button(intent: OpenLinkMainIntent(url: url)) { label }.buttonStyle(.plain) } else { link }
                #else
                link
                #endif
            case .env: Button(intent: OpenLinkEnvIntent(url: url)) { label }.buttonStyle(.plain)
            case .workspace: Button(intent: OpenLinkWorkspaceIntent(url: url)) { label }.buttonStyle(.plain)
            case .raw: Link(destination: url) { content }
            case .app: link
            }
        } else { link }
    }
    private var link: some View { Link(destination: Links.wrap(url)) { content } }
}
