import Foundation

private var traceFD: Int32 = -1

/// A running log of what the widget process does, so a widget that never loads still leaves evidence.
enum Trace {
    static var file: URL { Store.dir("Logs").appendingPathComponent("_widget-process.txt") }
    static func startApp() { _ = dir; traceFD = open(file.path, O_WRONLY | O_CREAT | O_APPEND, 0o644) }
    private static var dir: URL { Store.dir("Logs") }
    static func start() {
        if let n = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? Int, n > 30_000 { try? FileManager.default.removeItem(at: file) }
        traceFD = open(file.path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        add("--- widget process started, iOS \(ProcessInfo.processInfo.operatingSystemVersionString), group \(Store.group?.name ?? "none")")
        for s in [SIGTRAP, SIGABRT, SIGSEGV, SIGBUS, SIGILL] {
            signal(s) { n in
                let m: StaticString = "CRASHED\n"
                write(traceFD, m.utf8Start, m.utf8CodeUnitCount)
                var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 24)
                backtrace_symbols_fd(&frames, backtrace(&frames, 24), traceFD)
                signal(n, SIG_DFL); raise(n)
            }
        }
    }
    static func add(_ s: String) {
        guard traceFD >= 0 else { return }
        let line = "\(Date.now.formatted(date: .omitted, time: .standard))  \(s)  [\(os_proc_available_memory() / 1_048_576) MB free]\n"
        line.withCString { _ = write(traceFD, $0, strlen($0)) }
    }
    static func read() -> String { (try? String(contentsOf: file, encoding: .utf8)) ?? "The widget process has not started yet." }
}

/// Widgets A to D each show a script picked inside the app, so they don't need the Edit Widget menu.
enum Slots {
    static let all = ["A", "B", "C", "D"]
    private static var file: URL { Store.root.appendingPathComponent("slots.json") }
    static func read() -> [String: String] { (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))) ?? [:] }
    static func set(_ slot: String, _ script: String?) {
        var s = read(); s[slot] = script
        _ = Store.dir("Logs")
        try? JSONEncoder().encode(s).write(to: file, options: .atomic)
    }
}
