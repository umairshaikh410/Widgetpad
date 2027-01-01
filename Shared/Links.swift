import AppIntents
import SwiftUI

/// Opens a link from a widget without bringing WidgetPad to the front.
@available(iOS 18.0, *)
struct OpenLinkIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Link"
    static var openAppWhenRun = false
    static var isDiscoverable = false
    @Parameter(title: "URL") var url: URL
    init() {}
    init(url: URL) { self.url = url }
    func perform() async throws -> some IntentResult & OpensIntent { .result(opensIntent: OpenURLIntent(url)) }
}

enum Links {
    /// On: the other app opens straight away. Off: the tap goes through WidgetPad, which works with every certificate.
    static var direct: Bool {
        get { !FileManager.default.fileExists(atPath: flag.path) }
        set {
            if newValue { try? FileManager.default.removeItem(at: flag) } else { _ = Store.dir("Logs"); FileManager.default.createFile(atPath: flag.path, contents: Data()) }
        }
    }
    private static var flag: URL { Store.root.appendingPathComponent("links-through-app") }

    static func wrap(_ u: URL) -> URL {
        var c = URLComponents(); c.scheme = "widgetpad"; c.host = "open"; c.queryItems = [URLQueryItem(name: "url", value: u.absoluteString)]
        return c.url ?? u
    }
    static func unwrap(_ u: URL) -> URL? {
        guard u.scheme == "widgetpad" else { return u }
        return URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "url" }?.value.flatMap { URL(string: $0) }
    }
}

private struct DirectKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var directLinks: Bool { get { self[DirectKey.self] } set { self[DirectKey.self] = newValue } } }

struct TapArea<Content: View>: View {
    let url: URL
    @Environment(\.directLinks) private var direct
    @ViewBuilder var content: Content
    var body: some View {
        if #available(iOS 18.0, *), direct { Button(intent: OpenLinkIntent(url: url)) { content.contentShape(Rectangle()) }.buttonStyle(.plain) }
        else { Link(destination: Links.wrap(url)) { content } }
    }
}
