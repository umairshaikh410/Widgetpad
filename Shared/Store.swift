import Foundation

/// Where scripts live. Uses the first App Group the signing profile really grants, so the app and widget share files.
enum Store {
    static let group: (name: String, url: URL)? = {
        var dir = Bundle.main.bundleURL
        if dir.pathExtension == "appex" { dir = dir.deletingLastPathComponent().deletingLastPathComponent() }
        guard let raw = try? Data(contentsOf: dir.appendingPathComponent("embedded.mobileprovision")),
              let a = raw.range(of: Data("<?xml".utf8)),
              let b = raw.range(of: Data("</plist>".utf8), options: .backwards),
              a.lowerBound < b.upperBound,
              let plist = try? PropertyListSerialization.propertyList(from: raw.subdata(in: a.lowerBound..<b.upperBound), format: nil) as? [String: Any],
              let ent = plist["Entitlements"] as? [String: Any],
              let groups = ent["com.apple.security.application-groups"] as? [String] else { return nil }
        for g in groups.sorted() {
            if let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) {
                return (g, u.appendingPathComponent("WidgetPad", isDirectory: true))
            }
        }
        return nil
    }()

    static var root: URL {
        #if targetEnvironment(simulator)
        return URL(fileURLWithPath: "/tmp/WidgetPad")  // simulators have no signing profile, so tests share this folder
        #else
        return shared
        #endif
    }
    private static var shared: URL { group?.url ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("WidgetPad") }

    static func dir(_ name: String) -> URL {
        let u = root.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        return u
    }

    static func scripts() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir("Scripts"), includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "js" }.map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    static func clean(_ name: String) -> String {
        name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func file(_ name: String) -> URL { dir("Scripts").appendingPathComponent(clean(name) + ".js") }
    static func read(_ name: String) -> String? { try? String(contentsOf: file(name), encoding: .utf8) }
    static func write(_ name: String, _ text: String) throws { try text.write(to: file(name), atomically: true, encoding: .utf8) }
    static func delete(_ name: String) { try? FileManager.default.removeItem(at: file(name)) }
    static func rename(_ old: String, _ new: String) throws { try FileManager.default.moveItem(at: file(old), to: file(new)) }
    static func unusedName(_ base: String) -> String {
        var name = clean(base).isEmpty ? "Script" : clean(base), n = 2
        let start = name
        while FileManager.default.fileExists(atPath: file(name).path) { name = "\(start) \(n)"; n += 1 }
        return name
    }

    static func saveWidgetLog(_ name: String, _ text: String) {
        try? text.write(to: dir("Logs").appendingPathComponent(clean(name) + ".txt"), atomically: true, encoding: .utf8)
    }
    static func widgetLog(_ name: String) -> String? { try? String(contentsOf: dir("Logs").appendingPathComponent(clean(name) + ".txt"), encoding: .utf8) }
}
